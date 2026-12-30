import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/ajuda/agente_deepseek.dart';
import 'package:caderno_fazenda/ajuda/perfil_ajuda.dart';
import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/fotos_campo.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/campo/web/arquivos_web.dart';
import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logica/limites_de_bom_senso.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/aplicador_fabrica.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/painel_web/ativos_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/talhao_service.dart';
import 'package:caderno_fazenda/util/um_por_vez.dart';

/// Nome do cookie que guarda a sessão.
const cookieSessao = 'campo_sessao';

/// Nome do cookie que lembra em quem já entrou neste aparelho (ver
/// [Autenticacao.aparelhoDepoisDeEntrar]). Fica mesmo depois de sair.
const cookieAparelho = 'campo_aparelho';

/// Tamanho máximo do corpo de um pedido (64 KB): um lançamento tem bem
/// menos que isso.
const tamanhoMaximoPedido = 64 * 1024;

/// Um pedido HTTP já lido, sem depender de `dart:io` (assim os testes
/// chamam [ServidorCampo.responder] sem abrir porta).
class PedidoCampo {
  final String metodo;
  final String caminho;
  final Map<String, String> parametros;
  final String corpo;

  /// Corpo binário (usado apenas no envio de fotos).
  final Uint8List? corpoBytes;
  final String? sessao;

  /// Cookie de aparelho (quem já entrou neste aparelho), ou null.
  final String? aparelho;

  /// Endereço de quem pediu (IP), para limitar tentativas de PIN.
  final String origem;

  /// `Content-Type` do pedido.
  final String? tipoConteudo;

  const PedidoCampo(
    this.metodo,
    this.caminho, {
    this.parametros = const {},
    this.corpo = '',
    this.corpoBytes,
    this.sessao,
    this.aparelho,
    this.origem = '',
    this.tipoConteudo = 'application/json',
  });
}

/// A resposta do servidor antes de virar HTTP.
class RespostaCampo {
  final int status;

  /// Corpo em JSON (para `/api/...`).
  final Object? json;

  /// Corpo de texto (páginas, CSS, JavaScript).
  final String? texto;

  /// Corpo binário (fotos servidas ao administrador).
  final Uint8List? bytes;
  final ContentType? tipo;

  /// Valor novo do cookie de sessão: texto = entrar; vazio = sair.
  final String? novaSessao;

  /// Valor novo do cookie de aparelho (depois de entrar), ou null.
  final String? novoAparelho;

  /// Arquivo com a versão no nome: o aparelho pode guardar para sempre.
  final bool paraSempre;

  const RespostaCampo(
    this.status, {
    this.json,
    this.texto,
    this.bytes,
    this.tipo,
    this.novaSessao,
    this.novoAparelho,
    this.paraSempre = false,
  });

  /// Resposta JSON com status 200.
  const RespostaCampo.ok(Object? dados) : this(200, json: dados);

  /// Resposta de erro com mensagem para a tela.
  RespostaCampo.erro(int status, String mensagem)
    : this(status, json: {'erro': mensagem});
}

/// Servidor do registro pelo celular: a tela do trabalhador (`/`), a tela
/// de aprovações (`/aprovacoes`) e a API em JSON (`/api/...`).
///
/// É separado do painel da fazenda de propósito: é este servidor que vai
/// para a internet (atrás do Caddy, com HTTPS), e ele só sabe receber
/// lançamentos e mostrar a fila. O painel completo continua só no
/// computador do administrador.
class ServidorCampo {
  final Repositorios _repos;
  final CampoRepository campo;
  final FotosCampoRepository fotos;
  final Autenticacao autenticacao;
  final AprovacaoService aprovacao;

  /// Agente de ajuda (DeepSeek) usado em `/api/ajuda` (perfil trabalhador)
  /// e `/api/admin/ajuda` (perfil administrador).
  final AgenteAjuda agenteAjuda;

  /// `true` quando o servidor está atrás do HTTPS (Caddy): o cookie ganha a
  /// marca `Secure` e só viaja criptografado.
  final bool cookieSeguro;

  /// Domínios aceitos no cabeçalho `Host` quando o servidor roda isolado.
  final Set<String> dominiosAceitos;

  /// Ajuste nas páginas antes de enviar (o painel online usa para ligar as
  /// telas ao app instalável). Sem ele, as páginas vão como estão.
  final String Function(String html)? ajustarPagina;

  /// Para onde "Administrador" leva na tela de entrar do funcionário: a fila
  /// de aprovações deste servidor ou o login do painel.
  final String loginDoAdministrador;

  HttpServer? _servidor;
  bool _soLocal = false;

  ServidorCampo(
    this._repos,
    this.campo,
    this.autenticacao,
    this.aprovacao, {
    FotosCampoRepository? fotosCampo,
    this.cookieSeguro = false,
    this.dominiosAceitos = const {},
    this.ajustarPagina,
    this.loginDoAdministrador = 'aprovacoes',
    AgenteAjuda? agenteAjuda,
  }) : fotos =
           fotosCampo ??
           FotosCampoRepositoryMemoria(
             campo is CampoRepositoryMemoria ? campo : null,
           ),
       agenteAjuda = agenteAjuda ?? AgenteAjuda.semChave();

  /// Porta em que o servidor está ouvindo, depois de [iniciar].
  int? get porta => _servidor?.port;

  /// Sobe o servidor. Por padrão só aceita conexões do próprio computador;
  /// passe `0.0.0.0` em [endereco] para testar pelo celular no mesmo Wi-Fi.
  Future<void> iniciar({
    int porta = 8090,
    String endereco = '127.0.0.1',
  }) async {
    final limpo = endereco.trim().toLowerCase();
    _soLocal = limpo == '127.0.0.1' || limpo == 'localhost' || limpo == '::1';
    _servidor = await HttpServer.bind(endereco, porta);
    unawaited(_servidor!.forEach(atender));
  }

  /// Encerra o servidor.
  Future<void> fechar() async {
    await _servidor?.close(force: true);
    _servidor = null;
  }

  /// Atende um pedido HTTP direto ou montado sob um [prefixo] (ex.: `/campo`).
  Future<void> atender(HttpRequest req, {String prefixo = ''}) async {
    final resposta = req.response;
    _cabecalhosDeSeguranca(resposta.headers);
    try {
      var caminho = req.uri.path;
      if (prefixo.isNotEmpty && caminho == prefixo) {
        resposta.statusCode = HttpStatus.movedPermanently;
        resposta.headers.set(HttpHeaders.locationHeader, '$prefixo/');
        await resposta.close();
        return;
      }
      if (prefixo.isNotEmpty && caminho.startsWith(prefixo)) {
        caminho = caminho.substring(prefixo.length);
      }
      if (!_mesmaOrigem(req, validarHost: prefixo.isEmpty)) {
        await _escrever(
          resposta,
          RespostaCampo.erro(403, 'Pedido de outro site recusado.'),
        );
        return;
      }
      if (await tentarServirAtivo(req, caminho)) {
        return;
      }
      String corpo = '';
      Uint8List? corpoBytes;
      if (req.method == 'POST' && caminho == '/api/lancamentos/foto') {
        corpoBytes = await _lerCorpoBytes(req, tamanhoMaximoFotoCampo);
        if (corpoBytes == null) {
          await _escrever(
            resposta,
            RespostaCampo.erro(
              413,
              'A foto é grande demais. O máximo são 3 MB.',
            ),
          );
          return;
        }
      } else {
        final lido = await _lerCorpo(req);
        if (lido == null) {
          await _escrever(
            resposta,
            RespostaCampo.erro(413, 'Pedido grande demais.'),
          );
          return;
        }
        corpo = lido;
      }
      final pedido = PedidoCampo(
        req.method,
        caminho,
        parametros: req.uri.queryParameters,
        corpo: corpo,
        corpoBytes: corpoBytes,
        sessao: lerCookieDoPedido(req, cookieSessao),
        aparelho: lerCookieDoPedido(req, cookieAparelho),
        origem: _origem(req),
        tipoConteudo: req.headers.contentType?.mimeType,
      );
      await _escrever(resposta, await responder(pedido));
    } catch (erro) {
      stderr.writeln('Erro no servidor do celular: $erro');
      await _escrever(resposta, RespostaCampo.erro(500, 'Algo deu errado.'));
    }
  }

  /// Responde a um pedido. Separado do HTTP para dar para testar.
  Future<RespostaCampo> responder(PedidoCampo p) async {
    if (p.metodo == 'GET') {
      final arquivo = arquivoWeb(
        p.caminho,
        administrador: loginDoAdministrador,
      );
      if (arquivo != null) {
        final ajuste = ajustarPagina;
        final pagina = arquivo.tipo == ContentType.html && ajuste != null;
        return RespostaCampo(
          200,
          texto: pagina ? ajuste(arquivo.conteudo) : arquivo.conteudo,
          tipo: arquivo.tipo,
          paraSempre: arquivo.paraSempre,
        );
      }
    }
    if (!p.caminho.startsWith('/api/')) {
      return RespostaCampo.erro(404, 'Página não encontrada.');
    }
    final envioFoto =
        p.metodo == 'POST' && p.caminho == '/api/lancamentos/foto';
    if (p.metodo == 'POST' &&
        !envioFoto &&
        p.tipoConteudo != 'application/json') {
      return RespostaCampo.erro(415, 'Envie os dados em JSON.');
    }
    try {
      return await _api(p);
    } on AcessoNegadoException catch (e) {
      return RespostaCampo.erro(401, e.mensagem);
    } on ValorForaDoComumException catch (e) {
      // 409: dá para gravar assim mesmo, mandando de novo com
      // "confirmado": true. A tela pergunta antes.
      return RespostaCampo(409, json: {'erro': e.frase, 'confirmar': true});
    } on DadoInvalidoException catch (e) {
      return RespostaCampo.erro(400, e.frase);
    } on PersistenciaException catch (e) {
      if (falhaDeConexaoComBanco(e)) {
        // 503: o celular guarda o lançamento na fila e manda sozinho
        // depois. Com 400 ele marcaria como recusado e pararia de tentar.
        return RespostaCampo.erro(
          503,
          p.caminho == '/api/lancamentos'
              ? 'O servidor está sem o banco agora. O que você anotou fica '
                    'guardado no celular e vai sozinho depois.'
              : semConexaoComOBanco,
        );
      }
      return RespostaCampo.erro(400, fraseNaTela(e));
    } on SystemAgroException catch (e) {
      return RespostaCampo.erro(400, e.mensagem);
    } on FormatException catch (e) {
      return RespostaCampo.erro(400, 'Dados com formato errado: ${e.message}');
    } on TypeError {
      return RespostaCampo.erro(400, 'Dados com formato errado.');
    }
  }

  Future<RespostaCampo> _api(PedidoCampo p) async {
    final rota = (p.metodo, p.caminho);
    switch (rota) {
      case ('GET', '/api/pessoas'):
        return RespostaCampo.ok([
          for (final u in await campo.listarUsuarios())
            if (u.ativo) {'id': u.id, 'nome': u.nome, 'papel': u.papel.codigo},
        ]);
      case ('POST', '/api/entrar'):
        final dados = _objeto(p.corpo);
        final int usuarioId;
        try {
          usuarioId = _inteiro(dados['usuarioId'], 'usuário');
        } on FormatException {
          final bruto = dados['usuarioId'];
          if (bruto != null && bruto.toString().trim().isNotEmpty) {
            RegistroSeguranca.registrar(
              'login_falhou',
              motivo: 'formato_invalido',
              ip: p.origem,
            );
          }
          rethrow;
        }
        final sessao = await autenticacao.entrar(
          usuarioId,
          (dados['segredo'] ?? '').toString(),
          origem: p.origem,
          aparelho: p.aparelho,
        );
        final usuario = (await autenticacao.usuarioDaSessao(sessao))!;
        return RespostaCampo(
          200,
          json: _usuario(usuario),
          novaSessao: sessao,
          novoAparelho: autenticacao.aparelhoDepoisDeEntrar(sessao, p.aparelho),
        );
      case ('POST', '/api/sair'):
        return const RespostaCampo(200, json: {'ok': true}, novaSessao: '');
    }

    final usuario = await autenticacao.usuarioDaSessao(p.sessao);
    if (usuario == null) {
      return RespostaCampo.erro(401, 'Entre de novo com seu nome e PIN.');
    }

    switch (rota) {
      case ('GET', '/api/eu'):
        return RespostaCampo.ok(_usuario(usuario));
      case ('GET', '/api/cadastro'):
        return RespostaCampo.ok(await _cadastro(usuario));
      case ('POST', '/api/lancamentos'):
        final l = await aprovacao.receber(
          _lancamento(_objeto(p.corpo), usuario),
        );
        return RespostaCampo.ok({
          'id': l.id,
          'codigo': l.codigo,
          'situacao': l.situacao.codigo,
        });
      case ('POST', '/api/lancamentos/foto'):
        final codigo = p.parametros['codigo']?.trim() ?? '';
        if (codigo.isEmpty || codigo.length > 64) {
          return RespostaCampo.erro(404, 'Foto não encontrada.');
        }
        final bytes = p.corpoBytes ?? Uint8List(0);
        if (bytes.length > tamanhoMaximoFotoCampo) {
          return RespostaCampo.erro(
            413,
            'A foto é grande demais. O máximo são 3 MB.',
          );
        }
        final foto = await fotos.gravarConteudo(
          codigo: codigo,
          usuarioId: usuario.id!,
          bytes: bytes,
        );
        if (foto == null) {
          return RespostaCampo.erro(404, 'Foto não encontrada.');
        }
        return RespostaCampo.ok(foto.toJson());
      case ('GET', '/api/lancamentos/meus'):
        final lista = await campo.listarLancamentos(
          usuarioId: usuario.id,
          limite: 50,
        );
        if (lista.isEmpty) {
          return const RespostaCampo.ok([]);
        }
        final operacoesPorId = {
          for (final o in await _repos.operacoes.listarTodos())
            if (o.id != null) o.id!: o,
        };
        final pessoasPorId = {
          for (final pe in await _repos.pessoas.listar())
            if (pe.id != null) pe.id!: pe,
        };
        final fotosPorLanc = await fotos.listarPorLancamentos([
          for (final l in lista)
            if (l.id != null) l.id!,
        ]);
        return RespostaCampo.ok([
          for (final l in lista)
            _resumo(
              l,
              operacoesPorId: operacoesPorId,
              pessoasPorId: pessoasPorId,
              fotos: fotosPorLanc[l.id] ?? const [],
            ),
        ]);
      case ('GET', '/api/ajuda/info'):
        // Rota do celular: entrega SEMPRE apenas o perfil do trabalhador.
        return RespostaCampo.ok({
          'ativo': agenteAjuda.ativo,
          'perfil': PerfilAjuda.trabalhador.codigo,
          'faq': [
            for (final f in PerfilAjuda.trabalhador.faqOffline) f.toJson(),
          ],
        });
      case ('POST', '/api/ajuda'):
        // Mesmo que um administrador abra a tela `/`, esta rota responde
        // somente com o manual do trabalhador rural.
        return _responderAjuda(
          p,
          perfil: PerfilAjuda.trabalhador,
          chaveUsuario: 'trab-${usuario.id ?? usuario.nome.hashCode}',
        );
    }

    if (!p.caminho.startsWith('/api/admin/')) {
      return RespostaCampo.erro(404, 'Endereço da API não existe.');
    }
    if (!usuario.administrador) {
      return RespostaCampo.erro(403, 'Só o administrador pode fazer isso.');
    }
    return _apiAdmin(p, usuario);
  }

  Future<RespostaCampo> _responderAjuda(
    PedidoCampo p, {
    required PerfilAjuda perfil,
    required String chaveUsuario,
  }) async {
    final dados = _objeto(p.corpo);
    final pergunta = (dados['pergunta'] ?? '').toString();
    final historico = AgenteAjuda.lerHistoricoJson(dados['historico']);
    final r = await agenteAjuda.responder(
      perfil: perfil,
      pergunta: pergunta,
      chaveUsuario: chaveUsuario,
      historico: historico,
    );
    return RespostaCampo.ok({...r.toJson(), 'perfil': perfil.codigo});
  }

  Future<RespostaCampo> _apiAdmin(PedidoCampo p, UsuarioCampo admin) async {
    if (p.metodo == 'GET' && p.caminho == '/api/admin/ajuda/info') {
      return RespostaCampo.ok({
        'ativo': agenteAjuda.ativo,
        'perfil': PerfilAjuda.administrador.codigo,
        'faq': [
          for (final f in PerfilAjuda.administrador.faqOffline) f.toJson(),
        ],
      });
    }
    if (p.metodo == 'POST' && p.caminho == '/api/admin/ajuda') {
      return _responderAjuda(
        p,
        perfil: PerfilAjuda.administrador,
        chaveUsuario: 'admin-${admin.id ?? admin.nome.hashCode}',
      );
    }
    if (p.metodo == 'GET' && p.caminho == '/api/admin/alertas') {
      return RespostaCampo.ok([
        for (final u in await autenticacao.usuariosComAlerta())
          {
            'id': u.id,
            'nome': u.nome,
            'bloqueios': u.bloqueios,
            'travado': Autenticacao.travado(u),
          },
      ]);
    }
    if (p.metodo == 'GET' && p.caminho == '/api/admin/lancamentos') {
      final codigo = p.parametros['situacao'] ?? 'pendente';
      final situacao = codigo == 'todos'
          ? null
          : SituacaoLancamento.deCodigo(codigo);
      // Pendentes: os mais antigos primeiro, para nenhum ficar esquecido
      // atrás dos novos quando a fila passa do limite.
      final lista = await campo.listarLancamentos(
        situacao: situacao,
        maisAntigosPrimeiro: situacao == SituacaoLancamento.pendente,
      );
      final nomes = {
        for (final u in await campo.listarUsuarios()) u.id: u.nome,
      };
      if (lista.isEmpty) {
        return const RespostaCampo.ok([]);
      }
      final talhoesPorId = {
        for (final t in await _repos.talhoes.listarTodos())
          if (t.id != null) t.id!: t,
      };
      final aplicadoresPorId = {
        for (final a in await _repos.aplicadores.listarTodos())
          if (a.id != null) a.id!: a,
      };
      final operacoesPorId = {
        for (final o in await _repos.operacoes.listarTodos())
          if (o.id != null) o.id!: o,
      };
      final pessoasPorId = {
        for (final pe in await _repos.pessoas.listar())
          if (pe.id != null) pe.id!: pe,
      };
      final medidas = await _repos.colheita.listarMedidas();
      final aprovadosIds = [
        for (final l in lista)
          if (l.situacao == SituacaoLancamento.aprovado && l.id != null) l.id!,
      ];
      final servicoIdPorLanc = aprovadosIds.isEmpty
          ? const <int, int>{}
          : await _repos.servicos.buscarIdsPorLancamentos(aprovadosIds);
      final fotosPorLanc = await fotos.listarPorLancamentos([
        for (final l in lista)
          if (l.id != null) l.id!,
      ]);
      return RespostaCampo.ok([
        for (final l in lista)
          await _detalhe(
            l,
            nomes[l.usuarioId],
            talhoesPorId: talhoesPorId,
            aplicadoresPorId: aplicadoresPorId,
            operacoesPorId: operacoesPorId,
            pessoasPorId: pessoasPorId,
            medidas: medidas,
            servicoId: l.id == null ? null : servicoIdPorLanc[l.id],
            fotos: fotosPorLanc[l.id] ?? const [],
          ),
      ]);
    }
    final fotoMatch = RegExp(r'^/api/admin/fotos/(\d+)$').firstMatch(p.caminho);
    if (p.metodo == 'GET' && fotoMatch != null) {
      final id = int.tryParse(fotoMatch.group(1)!);
      final foto = id == null || id <= 0 ? null : await fotos.buscarPorId(id);
      final bytes = foto == null ? null : await fotos.lerConteudo(foto.id);
      final formato = bytes == null ? null : FormatoRecibo.dosBytes(bytes);
      if (foto == null || bytes == null || formato == null || !formato.imagem) {
        return RespostaCampo.erro(404, 'Foto não encontrada.');
      }
      return RespostaCampo(
        200,
        bytes: bytes,
        tipo: ContentType.parse(formato.mime),
      );
    }
    if (p.metodo == 'POST' && p.caminho.startsWith('/api/admin/cadastros/')) {
      return _cadastros.fazer(() => _cadastrarAdmin(p, admin));
    }
    final acao = RegExp(
      r'^/api/admin/lancamentos/(\d+)/(aprovar|recusar|conferir)$',
    ).firstMatch(p.caminho);
    if (p.metodo != 'POST' || acao == null) {
      return RespostaCampo.erro(404, 'Endereço da API não existe.');
    }
    final id = int.parse(acao.group(1)!);
    final dados = _objeto(p.corpo);
    switch (acao.group(2)) {
      case 'recusar':
        final l = await aprovacao.recusar(
          id,
          admin,
          (dados['motivo'] ?? '').toString(),
        );
        return RespostaCampo.ok(_resumo(l));
      case 'conferir':
        final l = await campo.buscarLancamento(id);
        if (l == null) {
          return RespostaCampo.erro(404, 'Lançamento $id não existe.');
        }
        final s = await aprovacao.sugerir(l, correcao: _correcao(dados));
        return RespostaCampo.ok(_sugestao(s));
      default:
        final previstas = <int, double>{};
        final mapa = dados['dosesPrevistas'];
        if (mapa is Map) {
          mapa.forEach((chave, valor) {
            final n = _numeroOuNulo(valor, 'dose prevista');
            if (n != null) {
              previstas[int.parse(chave.toString())] = n;
            }
          });
        }
        final r = await aprovacao.aprovar(
          id,
          admin,
          taxaLitrosPorHa: _numeroOuNulo(dados['taxa'], 'calda por hectare'),
          dosesPrevistas: previstas,
          correcao: _correcao(dados),
          confirmado: dados['confirmado'] == true,
        );
        return RespostaCampo.ok({
          'id': id,
          'situacao': 'aprovado',
          'servicoId': r.servico.id,
          'aplicacaoId': r.aplicacao?.id,
        });
    }
  }

  /// Cadastros um de cada vez. Cada cadastro confere "já existe?" e depois
  /// grava; com duas abas do administrador mandando o mesmo nome juntas, as
  /// duas passavam pela conferência e a área ficava duplicada (a tabela area
  /// não tem nome único no banco).
  final _cadastros = UmPorVez();

  Future<RespostaCampo> _cadastrarAdmin(
    PedidoCampo p,
    UsuarioCampo admin,
  ) async {
    final dados = _objeto(p.corpo);
    switch (p.caminho) {
      case '/api/admin/cadastros/area':
        final nova = Area(nome: (dados['nome'] ?? '').toString());
        final existente = await _repos.areas.buscarPorNome(nova.nome);
        if (existente != null) {
          throw DadoInvalidoException(
            'área',
            'já existe a área "${existente.nome}"',
          );
        }
        final salva = await _repos.areas.salvar(nova);
        _repos.auditoria.registrar(
          tabela: 'area',
          chaveRegistro: '${salva.id}',
          acao: 'CADASTRO',
          resumo: 'Área ${salva.nome} (por ${admin.nome})',
        );
        return RespostaCampo.ok({'id': salva.id, 'nome': salva.nome});

      case '/api/admin/cadastros/talhao':
        final areaId = _inteiro(dados['areaId'], 'área');
        final nome = (dados['nome'] ?? '').toString();
        final hectares = _numero(dados['hectares'], 'hectares');
        final plantas =
            dados['plantas'] == null ||
                (dados['plantas'] is String &&
                    (dados['plantas'] as String).trim().isEmpty)
            ? null
            : _inteiro(dados['plantas'], 'plantas');
        final talhao = await TalhaoService(_repos.areas, _repos.talhoes)
            .cadastrar(
              areaId: areaId,
              nome: nome,
              hectares: hectares,
              plantas: plantas,
              confirmado: dados['confirmado'] == true,
            );
        _repos.auditoria.registrar(
          tabela: 'talhao',
          chaveRegistro: '${talhao.id}',
          acao: 'CADASTRO',
          resumo:
              'Talhão ${talhao.nome} em ${talhao.area.nome} (por ${admin.nome})',
        );
        return RespostaCampo.ok({
          'id': talhao.id,
          'nome': talhao.nome,
          'hectares': talhao.hectares,
          'plantas': talhao.plantas,
          'areaId': talhao.area.id,
          'area': talhao.area.nome,
        });

      case '/api/admin/cadastros/operacao':
        final texto = (dados['nome'] ?? dados['descricao'] ?? '').toString();
        final categoria = _textoOuNulo(dados['categoria']) ?? 'Aplicação';
        final usaInsumo = dados['usaInsumo'] is bool
            ? dados['usaInsumo'] as bool
            : true;
        final equipCodigo = _textoOuNulo(dados['equipamento']);
        final equipamento = equipCodigo == null
            ? (usaInsumo ? UsoEquipamento.obrigatorio : UsoEquipamento.nao)
            : UsoEquipamento.deCodigo(equipCodigo);
        final unidadeProducao = _textoOuNulo(dados['unidadeProducao']);
        final nova = Operacao(
          descricao: texto,
          categoria: categoria,
          usaInsumo: usaInsumo,
          equipamento: equipamento,
          unidadeProducao: unidadeProducao,
        );
        final existente = await _repos.operacoes.buscarPorDescricao(
          nova.descricao,
        );
        if (existente != null) {
          throw DadoInvalidoException(
            'trabalho',
            'já existe "${existente.descricao}"',
          );
        }
        final salva = await _repos.operacoes.salvar(nova);
        _repos.auditoria.registrar(
          tabela: 'operacao',
          chaveRegistro: '${salva.id}',
          acao: 'CADASTRO',
          resumo: 'Operação ${salva.descricao} (por ${admin.nome})',
        );
        return RespostaCampo.ok({
          'id': salva.id,
          'nome': salva.descricao,
          'categoria': salva.categoria,
          'usaInsumo': salva.usaInsumo,
          'equipamento': salva.equipamento.codigo,
          'unidadeProducao': salva.unidadeProducao,
        });

      case '/api/admin/cadastros/pessoa':
        final nome = _textoOuNulo(dados['nome'])?.trim() ?? '';
        final vinculoTexto = _textoOuNulo(dados['vinculo']) ?? 'fixo';
        final vinculo = VinculoPessoa.deCodigo(vinculoTexto);
        final nova = PessoaEquipe(
          nome: nome,
          vinculo: vinculo,
          dataEntrada: vinculo == VinculoPessoa.temporario
              ? hojeEmBrasilia()
              : null,
        );
        final existente = await _repos.pessoas.buscarPorNome(nova.nome);
        if (existente != null) {
          throw DadoInvalidoException(
            'pessoa',
            'já existe "${existente.nome}" na equipe',
          );
        }
        final salva = await _repos.pessoas.salvar(nova);
        _repos.auditoria.registrar(
          tabela: 'pessoa_equipe',
          chaveRegistro: '${salva.id}',
          acao: 'CADASTRO',
          resumo: 'Pessoa ${salva.nome} (por ${admin.nome})',
        );
        return RespostaCampo.ok({
          'id': salva.id,
          'nome': salva.nome,
          'vinculo': salva.vinculo.codigo,
        });

      case '/api/admin/cadastros/aplicador':
        final tipo = (dados['tipo'] ?? '').toString();
        final modelo = (dados['modelo'] ?? '').toString().trim();
        if (modelo.isEmpty) {
          throw DadoInvalidoException(
            'modelo do equipamento',
            'informe o modelo ou identificação',
          );
        }
        final litros = _numeroOuNulo(
          dados['capacidadeLitros'],
          'capacidade em litros',
        );
        final kg = _numeroOuNulo(dados['capacidadeKg'], 'capacidade em kg');
        final aplicador = criarAplicador(
          tipo,
          modelo: modelo,
          capacidadeMaximaL: litros,
          capacidadeMaximaKg: kg,
        );
        final salvo = await _repos.aplicadores.salvar(aplicador);
        _repos.auditoria.registrar(
          tabela: 'aplicador',
          chaveRegistro: '${salvo.id}',
          acao: 'CADASTRO',
          resumo: 'Equipamento ${nomeDoAplicador(salvo)} (por ${admin.nome})',
        );
        return RespostaCampo.ok({
          'id': salvo.id,
          'nome': nomeDoAplicador(salvo),
        });

      case '/api/admin/cadastros/insumo':
        final novo = Insumo(
          nome: (dados['nome'] ?? '').toString(),
          tipo: (dados['tipo'] ?? '').toString(),
          marca: dados['marca']?.toString(),
        );
        final existentes = await _repos.insumos.listarTodos();
        if (existentes.any(
          (i) => i.nome.toLowerCase() == novo.nome.toLowerCase(),
        )) {
          throw DadoInvalidoException(
            'produto',
            'já existe o produto "${novo.nome}"',
          );
        }
        final salvo = await _repos.insumos.salvar(novo);
        _repos.auditoria.registrar(
          tabela: 'insumo',
          chaveRegistro: '${salvo.id}',
          acao: 'CADASTRO',
          resumo: 'Insumo ${salvo.nome} (por ${admin.nome})',
        );
        return RespostaCampo.ok({
          'id': salvo.id,
          'nome': salvo.nome,
          'tipo': salvo.tipo,
          'marca': salvo.marca,
        });

      case '/api/admin/cadastros/trabalhador':
        final nome = (dados['nome'] ?? '').toString().trim();
        if (nome.isEmpty) {
          throw DadoInvalidoException('nome', 'informe o nome do trabalhador');
        }
        final pin = (dados['pin'] ?? '').toString().trim();
        final usuario = await autenticacao.criarUsuario(
          nome: nome,
          papel: PapelUsuario.trabalhador,
          segredo: pin,
          por: admin.nome,
          porId: admin.id,
          origem: p.origem,
        );
        _repos.auditoria.registrar(
          tabela: 'usuario_campo',
          chaveRegistro: '${usuario.id}',
          acao: 'CADASTRO',
          resumo: 'Trabalhador ${usuario.nome} (por ${admin.nome})',
        );
        await _ligarNaEquipe(usuario);
        return RespostaCampo.ok(_usuario(usuario));

      case '/api/admin/cadastros/trocar-pin':
        final alvo = await campo.buscarUsuario(
          _inteiro(dados['usuarioId'], 'trabalhador'),
        );
        if (alvo == null || alvo.administrador) {
          throw DadoInvalidoException('trabalhador', 'escolha um trabalhador');
        }
        await autenticacao.trocarSegredo(
          alvo,
          (dados['pin'] ?? '').toString().trim(),
          por: admin.nome,
          porId: admin.id,
          origem: p.origem,
        );
        _repos.auditoria.registrar(
          tabela: 'usuario_campo',
          chaveRegistro: '${alvo.id}',
          acao: 'ALTERACAO',
          resumo: 'PIN de ${alvo.nome} trocado (por ${admin.nome})',
        );
        return RespostaCampo.ok(_usuario(alvo));

      default:
        return RespostaCampo.erro(404, 'Endereço da API não existe.');
    }
  }

  // ------------------------------------------------------------------
  // Leitura dos dados enviados
  // ------------------------------------------------------------------

  LancamentoCampo _lancamento(Map<String, dynamic> d, UsuarioCampo autor) {
    final data = lerDataIso((d['data'] ?? '').toString());
    final hoje = hojeEmBrasilia();
    if (data.isAfter(DateTime(hoje.year, hoje.month, hoje.day + 1))) {
      throw const FormatException('a data não pode ser no futuro');
    }
    final temChavePessoas = d.containsKey('pessoas') && d['pessoas'] != null;
    final pessoas = temChavePessoas
        ? _pessoas(d['pessoas'])
        : const <PessoaLancamento>[];
    if (temChavePessoas && pessoas.isEmpty) {
      throw const FormatException('marque ao menos uma pessoa');
    }
    final aplicadorIds = d['aplicadorIds'] != null
        ? _inteiros(d['aplicadorIds'], 'equipamentos')
        : (d['aplicadorId'] == null
              ? <int>[]
              : [_inteiro(d['aplicadorId'], 'equipamento')]);
    return LancamentoCampo(
      codigo: (d['codigo'] ?? '').toString(),
      usuarioId: autor.id!,
      data: data,
      areaId: d['areaId'] == null ? null : _inteiro(d['areaId'], 'área'),
      areaOutro: _textoOuNulo(d['areaOutro']),
      operacaoId: d['operacaoId'] == null
          ? null
          : _inteiro(d['operacaoId'], 'trabalho'),
      operacaoOutro: _textoOuNulo(d['operacaoOutro']),
      aplicadorIds: aplicadorIds,
      aplicadorOutro: _textoOuNulo(d['aplicadorOutro']),
      talhaoIds: d['talhaoIds'] == null
          ? const []
          : _inteiros(d['talhaoIds'], 'talhões'),
      talhaoOutro: _textoOuNulo(d['talhaoOutro']),
      trabalhadorIds: d['trabalhadorIds'] == null
          ? const []
          : _inteiros(d['trabalhadorIds'], 'quem aplicou'),
      trabalhadorOutro: _textoOuNulo(d['trabalhadorOutro']),
      pessoas: pessoas,
      unidadeProducaoOutro: _textoOuNulo(d['unidadeProducaoOutro']),
      itens: _itens(d['itens']),
      codigosFotos: _codigosFotos(d['fotos']),
      tanques: _numeroOuNulo(d['tanques'], 'tanques'),
      horasAteChuva: _numeroOuNulo(d['horasAteChuva'], 'horas até a chuva'),
      observacao: _textoOuNulo(d['observacao']),
      enviadoEm: DateTime.now().toUtc(),
    );
  }

  static List<String> _codigosFotos(Object? v) {
    if (v == null) {
      return const [];
    }
    if (v is! List) {
      throw const FormatException('lista de fotos inválida');
    }
    return [
      for (final item in v)
        if (item is String)
          item
        else
          throw const FormatException('código de foto inválido'),
    ];
  }

  static String? _textoOuNulo(Object? v) {
    if (v == null) {
      return null;
    }
    if (v is! String) {
      throw const FormatException('esperava texto');
    }
    return v;
  }

  CorrecaoLancamento _correcao(Map<String, dynamic> dados) {
    final c = dados['correcao'];
    if (c is! Map<String, dynamic>) {
      return const CorrecaoLancamento();
    }
    final aplicadorIds = c['aplicadorIds'] != null
        ? _inteiros(c['aplicadorIds'], 'equipamentos')
        : (c['aplicadorId'] == null
              ? null
              : [_inteiro(c['aplicadorId'], 'equipamento')]);
    return CorrecaoLancamento(
      data: c['data'] == null ? null : lerDataIso(c['data'].toString()),
      operacaoId: c['operacaoId'] == null
          ? null
          : _inteiro(c['operacaoId'], 'operação'),
      aplicadorIds: aplicadorIds,
      talhaoIds: c['talhaoIds'] == null
          ? null
          : _inteiros(c['talhaoIds'], 'talhões'),
      pessoas: c['pessoas'] == null ? null : _pessoas(c['pessoas']),
      itens: c['itens'] == null ? null : _itens(c['itens']),
    );
  }

  List<PessoaLancamento> _pessoas(Object? lista) {
    if (lista is! List || lista.length > maximoPessoasLancamento) {
      throw const FormatException('lista de pessoas inválida');
    }
    return [
      for (final raw in lista)
        () {
          if (raw is! Map<String, dynamic>) {
            throw const FormatException('pessoa inválida');
          }
          return PessoaLancamento(
            pessoaId: raw['pessoaId'] == null
                ? null
                : _inteiro(raw['pessoaId'], 'pessoa'),
            nomeOutro: _textoOuNulo(raw['nomeOutro']),
            quantidade: _numeroOuNulo(raw['quantidade'], 'quantidade'),
            pesoKg: _numeroOuNulo(raw['pesoKg'], 'quilos'),
          );
        }(),
    ];
  }

  List<ItemLancamento> _itens(Object? lista) {
    if (lista is! List || lista.length > 20) {
      throw const FormatException('lista de produtos inválida');
    }
    return [
      for (final i in lista.cast<Map<String, dynamic>>())
        ItemLancamento(
          insumoId: i['insumoId'] == null
              ? null
              : _inteiro(i['insumoId'], 'produto'),
          produtoOutro: i['produtoOutro']?.toString(),
          quantidade: _numero(i['quantidade'], 'quantidade'),
          unidade: (i['unidade'] ?? '').toString(),
        ),
    ];
  }

  static Map<String, dynamic> _objeto(String corpo) {
    if (corpo.length > tamanhoMaximoPedido) {
      throw const FormatException('pedido grande demais');
    }
    final dados = jsonDecode(corpo.isEmpty ? '{}' : corpo);
    if (dados is! Map<String, dynamic>) {
      throw const FormatException('esperava um objeto JSON');
    }
    return dados;
  }

  static int _inteiro(Object? v, String campo) {
    final n = v is int ? v : int.tryParse('${v ?? ''}');
    if (n == null || n <= 0) {
      throw FormatException('$campo inválido');
    }
    return n;
  }

  static List<int> _inteiros(Object? v, String campo) {
    if (v is! List || v.length > 50) {
      throw FormatException('$campo inválidos');
    }
    return [for (final x in v) _inteiro(x, campo)];
  }

  static double _numero(Object? v, String campo) {
    final n = _numeroOuNulo(v, campo);
    if (n == null) {
      throw FormatException('informe $campo');
    }
    return n;
  }

  static double? _numeroOuNulo(Object? v, String campo) {
    if (v == null || (v is String && v.trim().isEmpty)) {
      return null;
    }
    final double? n;
    if (v is num) {
      n = v.toDouble();
    } else if (v is String) {
      n = lerNumero(v);
    } else {
      n = null;
    }
    if (n == null || !n.isFinite) {
      throw FormatException('$campo inválido');
    }
    return n;
  }

  /// Liga o trabalhador à equipe (`pessoa_equipe`), para ele aparecer como
  /// "Você" e na lista dos colegas. Se falhar, o celular abre mesmo assim:
  /// o erro vai para o log e a próxima abertura tenta de novo.
  Future<void> _ligarNaEquipe(UsuarioCampo usuario) async {
    final id = usuario.id;
    if (id == null || usuario.administrador || !usuario.ativo) {
      return;
    }
    try {
      await garantirPessoaDoLogin(
        _repos.pessoas,
        usuarioCampoId: id,
        nome: usuario.nome,
      );
    } catch (erro, pilha) {
      RegistroErros.registrar('ligar trabalhador #$id na equipe', erro, pilha);
    }
  }

  // ------------------------------------------------------------------
  // Montagem das respostas
  // ------------------------------------------------------------------

  static Map<String, Object?> _usuario(UsuarioCampo u) => {
    'id': u.id,
    'nome': u.nome,
    'papel': u.papel.codigo,
  };

  Future<Map<String, Object?>> _cadastro(UsuarioCampo usuario) async {
    if (!usuario.administrador) {
      await _ligarNaEquipe(usuario);
    }
    final medidas = await _repos.colheita.listarMedidas();
    final hoje = hojeEmBrasilia();
    return {
      'areas': [
        for (final a in await _repos.areas.listarTodos())
          {'id': a.id, 'nome': a.nome},
      ],
      'talhoes': [
        for (final t in await _repos.talhoes.listarTodos())
          {
            'id': t.id,
            'nome': t.nome,
            'hectares': t.hectares,
            'plantas': t.plantas,
            'areaId': t.area.id,
            'area': t.area.nome,
            // Só o peso: o valor do alqueire não vai para o celular.
            'kgPorAlqueire': MedidaDoDia.em(medidas, t.id!, hoje).pesoKg,
          },
      ],
      'alqueiresPorDia': alqueiresPorDiaMaximoComum,
      'kgPorAlqueireMinimo': pesoAlqueireMinimoComum,
      'operacoes': [
        for (final o in await _repos.operacoes.listarTodos())
          if (o.ativo)
            {
              'id': o.id,
              'nome': o.descricao,
              'categoria': o.categoria,
              'usaInsumo': o.usaInsumo,
              'equipamento': o.equipamento.codigo,
              'unidadeProducao': o.unidadeProducao,
            },
      ],
      'pessoas': [
        for (final pe in await _repos.pessoas.listar(soAtivas: true))
          {
            'id': pe.id,
            'nome': pe.nome,
            'vinculo': pe.vinculo.codigo,
            'euMesmo':
                pe.usuarioCampoId != null && pe.usuarioCampoId == usuario.id,
          },
      ],
      'aplicadores': [
        for (final a in await _repos.aplicadores.listarTodos())
          {
            'id': a.id,
            'nome': nomeDoAplicador(a),
            'tipo': a.tipo,
            'modelo': a.modelo,
            'capacidadeLitros': a.capacidadeMaximaL,
            'capacidadeKg': a.capacidadeMaximaKg,
          },
      ],
      'insumos': [
        for (final i in await _repos.insumos.listarTodos())
          {'id': i.id, 'nome': i.nome, 'tipo': i.tipo, 'marca': i.marca},
      ],
      'trabalhadores': [
        for (final u in await campo.listarUsuarios())
          if (u.ativo && !u.administrador) {'id': u.id, 'nome': u.nome},
      ],
      'unidades': unidadesDeQuantidade,
      'unidadesProducao': unidadesDeProducao,
      'categoriasServico': categoriasDeServico,
    };
  }

  static Map<String, Object?> _resumo(
    LancamentoCampo l, {
    Map<int, Operacao>? operacoesPorId,
    Map<int, PessoaEquipe>? pessoasPorId,
    List<FotoCampo> fotos = const [],
  }) {
    final op = l.operacaoId == null ? null : operacoesPorId?[l.operacaoId!];
    final unidade = op?.unidadeProducao ?? l.unidadeProducaoOutro;
    return {
      'id': l.id,
      'codigo': l.codigo,
      'data': _dataIso(l.data),
      'situacao': l.situacao.codigo,
      'motivoRecusa': l.motivoRecusa,
      'areaId': l.areaId,
      'areaOutro': l.areaOutro,
      'operacaoId': l.operacaoId,
      'operacaoOutro': l.operacaoOutro,
      'aplicadorId': l.aplicadorId,
      'aplicadorIds': l.aplicadorIds,
      'aplicadorOutro': l.aplicadorOutro,
      'talhaoIds': l.talhaoIds,
      'talhaoOutro': l.talhaoOutro,
      'trabalhadorIds': l.trabalhadorIds,
      'trabalhadorOutro': l.trabalhadorOutro,
      'pessoas': [
        for (final pe in l.pessoas)
          {
            'pessoaId': pe.pessoaId,
            'nome': pe.pessoaId == null
                ? null
                : pessoasPorId?[pe.pessoaId!]?.nome,
            'nomeOutro': pe.nomeOutro,
            'quantidade': pe.quantidade,
            'pesoKg': pe.pesoKg,
          },
      ],
      'unidadeProducao': unidade,
      'totalProducao': l.totalProducao,
      'totalKg': l.totalKg,
      'itens': [for (final i in l.itens) _item(i)],
      // O celular usa estes três para "Corrigir e enviar de novo" sem perder
      // nada do que a pessoa anotou.
      'tanques': l.tanques,
      'horasAteChuva': l.horasAteChuva,
      'observacao': l.observacao,
      'enviadoEm': l.enviadoEm.toUtc().toIso8601String(),
      'fotos': resumoFotosJson(fotos),
    };
  }

  Future<Map<String, Object?>> _detalhe(
    LancamentoCampo l,
    String? autor, {
    Map<int, Talhao>? talhoesPorId,
    Map<int, Aplicador>? aplicadoresPorId,
    Map<int, Operacao>? operacoesPorId,
    Map<int, PessoaEquipe>? pessoasPorId,
    List<MedidaAlqueire>? medidas,
    int? servicoId,
    List<FotoCampo> fotos = const [],
  }) async {
    final op = l.operacaoId == null ? null : operacoesPorId?[l.operacaoId!];
    final perfil = op == null
        ? null
        : {
            'categoria': op.categoria,
            'usaInsumo': op.usaInsumo,
            'equipamento': op.equipamento.codigo,
            'unidadeProducao': op.unidadeProducao,
          };
    return {
      ..._resumo(
        l,
        operacoesPorId: operacoesPorId,
        pessoasPorId: pessoasPorId,
        fotos: fotos,
      ),
      'fotosFaltando': fotos.where((f) => !f.recebida).length,
      'autor': autor,
      'foraDoCadastro': l.foraDoCadastro,
      'perfil': perfil,
      'servicoId': servicoId,
      'aplicacaoId': l.aplicacaoId,
      'sugestao': _sugestao(
        await aprovacao.sugerir(
          l,
          talhoesPorId: talhoesPorId,
          aplicadoresPorId: aplicadoresPorId,
          medidas: medidas,
        ),
      ),
    };
  }

  static Map<String, Object?> _item(ItemLancamento i) => {
    'insumoId': i.insumoId,
    'produtoOutro': i.produtoOutro,
    'quantidade': i.quantidade,
    'unidade': i.unidade,
  };

  static Map<String, Object?> _sugestao(SugestaoAprovacao s) => {
    'areaTotalHa': s.areaTotalHa,
    'taxaSugerida': s.taxaSugeridaLPorHa,
    'doses': [
      for (final d in s.doses)
        {
          'insumoId': d.item.insumoId,
          'produtoOutro': d.item.produtoOutro,
          'dosePorHa': d.dosePorHa,
          'unidade': d.unidade,
        },
    ],
    'alqueire': s.alqueire == null
        ? null
        : {'pesoKg': s.alqueire!.pesoKg, 'valor': s.alqueire!.valor},
  };

  static String _dataIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  // ------------------------------------------------------------------
  // HTTP
  // ------------------------------------------------------------------

  void _cabecalhosDeSeguranca(HttpHeaders h) {
    h
      ..set(
        'Content-Security-Policy',
        "default-src 'self'; img-src 'self' data:; object-src 'none'; "
            "base-uri 'none'; form-action 'self'; frame-ancestors 'none'",
      )
      ..set('X-Content-Type-Options', 'nosniff')
      ..set('Referrer-Policy', 'no-referrer')
      ..set('X-Frame-Options', 'DENY')
      ..set('Cache-Control', 'no-store');
  }

  /// Recusa pedido feito por página de outro site ou com `Host` inesperado
  /// (proteção contra CSRF e DNS rebinding, junto com o cookie
  /// `SameSite=Strict` e a exigência de JSON).
  bool _mesmaOrigem(HttpRequest req, {bool validarHost = true}) {
    final host = req.headers.value(HttpHeaders.hostHeader);
    if (validarHost && (_soLocal || dominiosAceitos.isNotEmpty)) {
      final nome = host == null
          ? null
          : Uri.tryParse('http://$host')?.host.toLowerCase();
      final aceitos = {
        ...const {'127.0.0.1', 'localhost', '::1'},
        for (final d in dominiosAceitos) d.toLowerCase(),
      };
      if (nome == null || !aceitos.contains(nome)) {
        return false;
      }
    }
    if (const {'GET', 'HEAD', 'OPTIONS'}.contains(req.method)) {
      return true;
    }
    final secFetchSite = req.headers.value('sec-fetch-site')?.toLowerCase();
    if (secFetchSite != null &&
        secFetchSite != 'same-origin' &&
        secFetchSite != 'none') {
      return false;
    }
    final origem = req.headers.value('origin');
    if (origem == null) {
      return true;
    }
    final uri = Uri.tryParse(origem);
    return uri != null &&
        host != null &&
        uri.authority.toLowerCase() == host.toLowerCase();
  }

  static Future<Uint8List?> _lerCorpoBytes(HttpRequest req, int limite) async {
    if (req.contentLength > limite) {
      await req.drain<void>().catchError((_) {});
      return null;
    }
    final builder = BytesBuilder(copy: false);
    await for (final pedaco in req) {
      if (builder.length + pedaco.length > limite) {
        return null;
      }
      builder.add(pedaco);
    }
    return builder.takeBytes();
  }

  static Future<String?> _lerCorpo(HttpRequest req) async {
    if (req.method != 'POST') {
      return '';
    }
    final bytes = <int>[];
    await for (final pedaco in req) {
      if (bytes.length + pedaco.length > tamanhoMaximoPedido) {
        return null;
      }
      bytes.addAll(pedaco);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  /// IP de quem pediu. Atrás do Caddy (na mesma máquina), vem no cabeçalho
  /// X-Forwarded-For.
  static String _origem(HttpRequest req) {
    final direto = req.connectionInfo?.remoteAddress;
    return origemDoPedido(
      direto?.address ?? '',
      diretoEhLocal: direto?.isLoopback ?? false,
      repassado: req.headers.value('x-forwarded-for'),
    );
  }

  Future<void> _escrever(HttpResponse resposta, RespostaCampo r) async {
    resposta.statusCode = r.status;
    final sessao = r.novaSessao;
    if (sessao != null) {
      resposta.headers.add(
        HttpHeaders.setCookieHeader,
        textoDoCookieDeSessao(sessao, seguro: cookieSeguro),
      );
    }
    final aparelho = r.novoAparelho;
    if (aparelho != null) {
      resposta.headers.add(
        HttpHeaders.setCookieHeader,
        textoDoCookieDeAparelho(aparelho, seguro: cookieSeguro),
      );
    }
    if (r.paraSempre) {
      resposta.headers.set(
        HttpHeaders.cacheControlHeader,
        'public, max-age=31536000, immutable',
      );
    }
    if (r.bytes != null) {
      final bytes = r.bytes!;
      resposta.headers
        ..contentType = r.tipo ?? ContentType.binary
        ..contentLength = bytes.length
        ..set('Content-Disposition', 'inline')
        ..set('X-Content-Type-Options', 'nosniff')
        ..set('Cache-Control', 'no-store');
      resposta.add(bytes);
    } else if (r.texto != null) {
      resposta.headers.contentType = r.tipo ?? ContentType.html;
      resposta.write(r.texto);
    } else {
      resposta.headers.contentType = ContentType.json;
      resposta.write(jsonEncode(r.json));
    }
    await resposta.close();
  }
}

/// Cabeçalho `Set-Cookie` da [sessao] (texto vazio = sair). O cookie vence
/// junto com a sessão (30 dias o trabalhador, 12 horas o administrador),
/// vale para o site todo (`/`, painel e `/campo/`), não é lido por script
/// (`HttpOnly`), não vai em pedido de outro site (`SameSite=Strict`) e, com
/// [seguro] (atrás do HTTPS), só viaja criptografado.
String textoDoCookieDeSessao(String sessao, {required bool seguro}) {
  final segundos = sessao.isEmpty
      ? 0
      : Autenticacao.segundosParaVencer(sessao, DateTime.now()) ??
            Autenticacao.duracaoDaSessao.inSeconds;
  return '$cookieSessao=$sessao; Path=/; HttpOnly; SameSite=Strict; '
      'Max-Age=$segundos${seguro ? '; Secure' : ''}';
}

/// Cabeçalho `Set-Cookie` do cookie de aparelho. Dura um ano
/// ([Autenticacao.duracaoDoAparelho]) e tem as mesmas proteções do cookie
/// de sessão: o celular continua conhecido depois de sair e de a sessão
/// vencer.
String textoDoCookieDeAparelho(String valor, {required bool seguro}) {
  return '$cookieAparelho=$valor; Path=/; HttpOnly; SameSite=Strict; '
      'Max-Age=${Autenticacao.duracaoDoAparelho.inSeconds}'
      '${seguro ? '; Secure' : ''}';
}

/// Valor do cookie [nome] no pedido, ou null. Cabeçalho `Cookie` malformado
/// vale como sem cookie.
String? lerCookieDoPedido(HttpRequest req, String nome) {
  try {
    for (final c in req.cookies) {
      if (c.name == nome) {
        return c.value;
      }
    }
  } on Exception {
    // Cookie malformado (ou de outro programa): ignora.
  }
  return null;
}

/// Nome curto do equipamento para as listas (ex.: "drone DJI T40").
String nomeDoAplicador(Aplicador a) {
  final modelo = a.modelo;
  return modelo == null ? a.tipo : '${a.tipo} $modelo';
}

/// Decide o IP de quem pediu, para o bloqueio por endereço.
///
/// Só acredita no X-Forwarded-For quando a conexão vem da própria máquina
/// (o Caddy na EC2). Quem fala direto com o servidor (no Wi-Fi da fazenda,
/// por exemplo) não consegue inventar outro IP mandando esse cabeçalho. Do
/// cabeçalho, vale o último endereço: é o que o proxy viu.
String origemDoPedido(
  String direto, {
  required bool diretoEhLocal,
  String? repassado,
}) {
  if (diretoEhLocal && repassado != null) {
    final enderecos = [
      for (final parte in repassado.split(','))
        if (parte.trim().isNotEmpty) parte.trim(),
    ];
    if (enderecos.isNotEmpty) {
      return enderecos.last;
    }
  }
  return direto;
}
