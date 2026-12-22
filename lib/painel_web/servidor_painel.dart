import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/ajuda/agente_deepseek.dart';
import 'package:caderno_fazenda/ajuda/perfil_ajuda.dart';
import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/segredo.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_repository_mysql.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/aplicador_fabrica.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/compras_repository.dart';
import 'package:caderno_fazenda/notas/painel/servidor_compras.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_correcoes.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_despesas.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_equipe.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_folha.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_parametros.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_upload_csv.dart';
import 'package:caderno_fazenda/painel_web/app_instalavel.dart';
import 'package:caderno_fazenda/painel_web/ativos_carbon.dart';
import 'package:caderno_fazenda/painel_web/paginas_entrada.dart';
import 'package:caderno_fazenda/painel_web/paginas_painel.dart';
import 'package:caderno_fazenda/painel_web/protecao_pedidos.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_correcoes.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_despesas.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_folha.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_inicio.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_parametros.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_servicos.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/aplicacao_service.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/services/dose_informada.dart';
import 'package:caderno_fazenda/services/manutencao_service.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/parametros_repository.dart';
import 'package:caderno_fazenda/services/parametros_repository_mysql.dart';
import 'package:caderno_fazenda/services/talhao_service.dart';
import 'package:caderno_fazenda/servicos/consulta_servicos.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// Servidor HTTP local para o Painel Web Rural (sem dependências externas).
class _FormularioGrandeDemais implements Exception {
  const _FormularioGrandeDemais();
}

class ServidorPainel {
  /// Limite máximo para formulários `application/x-www-form-urlencoded` (256 KB).
  static const int tamanhoMaximoFormulario = 256 * 1024;

  /// Horário civil de Brasília (UTC-3, sem horário de verão).
  static DateTime _agoraBrasilia() {
    final b = DateTime.now().toUtc().subtract(const Duration(hours: 3));
    return DateTime(b.year, b.month, b.day, b.hour, b.minute, b.second);
  }

  final ResultadoInicializacaoBanco statusBanco;
  ParametrosOperacionais _parametros;

  /// Parâmetros operacionais atualmente em uso (atualiza sem reiniciar).
  ParametrosOperacionais get parametros => _parametros;

  /// O painel de compras e notas fiscais, servido em `/compras/`.
  final ServidorCompras _compras;

  /// Agente de ajuda (DeepSeek) do perfil administrador (compartilhado com
  /// `/campo/` e `/campo/aprovacoes`).
  final AgenteAjuda _agenteAjuda;
  late final DespesasRepository _despesasRepo;
  late final DespesasService _despesasService;
  late final AcoesDespesas _acoesDespesas;
  late final ParametrosRepository _parametrosRepo;
  late final AcoesParametros _acoesParametros;
  late final AcoesCorrecoes _acoesCorrecoes;
  late final AcoesEquipe _acoesEquipe;
  late final AcoesFolha _acoesFolha;
  late final CampoRepository _campoRepo;
  late final Autenticacao _autenticacaoCampo;
  late final AprovacaoService _aprovacaoCampo;
  late final ServidorCampo _servidorCampo;
  HttpServer? _servidor;

  /// Endereços públicos do site (ex.: `fazenda.duckdns.org`). Com algum,
  /// o painel está **online**: pede a senha de administrador, o cookie só
  /// viaja no HTTPS e as telas viram app instalável.
  final Set<String> dominios;

  /// APK assinado deste site, para o `/.well-known/assetlinks.json`.
  final ConfiguracaoApk? apk;

  /// `true` quando o painel está na internet (veja [dominios]).
  bool get online => dominios.isNotEmpty;

  /// Nome do administrador que é o dono (`SYSTEMAGRO_DONO`). Só ele cuida
  /// dos administradores e vê a folha (e só online).
  final String? dono;

  /// Sem [compras], as compras ficam em memória (testes e demonstração).
  /// Opcionalmente recebe [campo] e [chaveSessaoCampo] para compartilhar o
  /// registro pelo celular (`/campo/`) no mesmo servidor.
  /// Sem [despesas], usa MySQL quando `statusBanco.conexao != null` e memória
  /// nos demais casos.
  ///
  /// [folha] é o banco da folha de pagamento: só é usado online e só pelo
  /// [dono]. Sem ele, a aba Folha explica [motivoFolhaDesligada].
  ServidorPainel(
    this.statusBanco, {
    ParametrosOperacionais? parametros,
    ParametrosRepository? parametrosRepo,
    ComprasRepository? compras,
    DespesasRepository? despesas,
    CampoRepository? campo,
    String? chaveSessaoCampo,
    AgenteAjuda? agenteAjuda,
    Set<String> dominios = const {},
    this.apk,
    String? dono,
    FolhaRepository? folha,
    String? motivoFolhaDesligada,
  }) : dono = (dono?.trim().isEmpty ?? true) ? null : dono!.trim(),
       dominios = {for (final d in dominios) d.trim().toLowerCase()},
       _parametros = parametros ?? parametrosPadraoFazenda(),
       _compras = ServidorCompras(compras ?? ComprasRepositoryMemoria()),
       _agenteAjuda = agenteAjuda ?? AgenteAjuda.semChave() {
    _despesasRepo =
        despesas ??
        (statusBanco.conexao != null
            ? DespesasRepositoryMysql(statusBanco.conexao!)
            : DespesasRepositoryMemoria());
    _despesasService = DespesasService(_despesasRepo);
    _acoesDespesas = AcoesDespesas(_despesasService, _repos.auditoria);
    _parametrosRepo =
        parametrosRepo ??
        escolherRepositorioDeParametros(
          statusBanco.conexao,
          padrao: _parametros,
        );
    _acoesParametros = AcoesParametros(
      _parametrosRepo,
      _repos.auditoria,
      aoAtualizar: (novos) => _parametros = novos,
    );
    _acoesCorrecoes = AcoesCorrecoes(_repos, parametros: () => this.parametros);
    _campoRepo = campo ?? CampoRepositoryMemoria();
    _autenticacaoCampo = Autenticacao(
      _campoRepo,
      chaveAssinatura: chaveSessaoCampo ?? textoAleatorio(),
    );
    _acoesEquipe = AcoesEquipe(
      _autenticacaoCampo,
      _campoRepo,
      _repos.auditoria,
      dono: this.dono,
    );
    _acoesFolha = AcoesFolha(
      online ? folha : null,
      motivoDesligada: motivoFolhaDesligada,
    );
    _aprovacaoCampo = AprovacaoService(
      _campoRepo,
      _repos,
      parametros: () => this.parametros,
    );
    _servidorCampo = ServidorCampo(
      _repos,
      _campoRepo,
      _autenticacaoCampo,
      _aprovacaoCampo,
      agenteAjuda: _agenteAjuda,
      cookieSeguro: online,
      ajustarPagina: online ? comAppInstalavel : null,
    );
  }

  Repositorios get _repos => statusBanco.repositorios;

  /// Repositório de usuários e lançamentos do campo conectado em `/campo/`.
  CampoRepository get campo => _campoRepo;

  /// Autenticação dos usuários do campo conectado em `/campo/`.
  Autenticacao get autenticacaoCampo => _autenticacaoCampo;

  /// Porta em que o servidor está ouvindo após [iniciar].
  int? get porta => _servidor?.port;

  /// Endereço local completo após [iniciar].
  String? get url =>
      _servidor == null ? null : 'http://127.0.0.1:${_servidor!.port}/';

  /// Sobe o servidor HTTP na porta informada (`0` usa porta livre automática).
  Future<void> iniciar({int porta = 8080, String? endereco}) async {
    try {
      _parametros = await _parametrosRepo.carregar();
    } catch (erro, pilha) {
      // Se um banco antigo ainda não rodou banco/parametros.sql, segue com o
      // padrão sem derrubar o painel e registra no log para diagnóstico.
      RegistroErros.registrar('painel carregar parametros', erro, pilha);
    }
    final host = endereco ?? InternetAddress.loopbackIPv4.address;
    _soLocal =
        InternetAddress.tryParse(host)?.isLoopback ?? host == 'localhost';
    final servidor = await HttpServer.bind(host, porta);
    // Toda resposta sai com no-store; só os arquivos fixos (CSS, ícones,
    // service worker) trocam por outro valor. A Cloudflare, na frente do
    // site, guarda por conta própria o que termina em .csv, .js, .png etc. e
    // vem sem esse aviso, e entregaria a planilha das compras a quem não tem
    // login.
    servidor.defaultResponseHeaders.set('Cache-Control', 'no-store');
    _servidor = servidor;
    unawaited(_atender(servidor));
  }

  /// Encerra o servidor HTTP.
  Future<void> fechar() async {
    await _servidor?.close(force: true);
    _servidor = null;
  }

  Future<void> _atender(HttpServer servidor) async {
    await for (final req in servidor) {
      try {
        await _tratarRequisicao(req);
      } catch (erro, pilha) {
        // Um pedido que deu errado fora das telas não pode derrubar o
        // painel inteiro (o laço parava e ninguém mais era atendido).
        RegistroErros.registrar('painel ${req.uri.path}', erro, pilha);
        try {
          req.response.statusCode = HttpStatus.internalServerError;
          await req.response.close();
        } catch (_) {
          // A resposta já tinha começado ou a conexão caiu.
        }
      }
    }
  }

  /// Escutando só no próprio computador (o normal): aí o painel também
  /// recusa endereço que não seja 127.0.0.1/localhost.
  bool _soLocal = true;

  Future<void> _tratarRequisicao(HttpRequest req) async {
    final recusa = motivoParaRecusarPedido(
      metodo: req.method,
      soLocal: _soLocal,
      dominios: dominios,
      host: req.headers.value(HttpHeaders.hostHeader),
      origem: req.headers.value('origin'),
      secFetchSite: req.headers.value('sec-fetch-site'),
    );
    if (recusa != null) {
      // Sem gravar em logs/erros.log: uma página de outro site aberta no
      // navegador podia encher o disco mandando pedidos sem parar.
      await req.drain<void>().catchError((_) {});
      await _enviarHtml(
        req,
        '<p>Pedido recusado: o painel só aceita o que é feito na própria tela '
        'do painel.</p>',
        status: HttpStatus.forbidden,
      );
      return;
    }
    if (online && await tentarServirAppInstalavel(req, apk: apk)) {
      return;
    }
    if (await tentarServirAtivoCarbon(req, req.uri.path)) {
      return;
    }
    if (req.uri.path == '/campo' || req.uri.path.startsWith('/campo/')) {
      await _servidorCampo.atender(req, prefixo: '/campo');
      return;
    }
    UsuarioCampo? admin;
    if (online) {
      admin = await _conferirAcessoOnline(req);
      if (admin == null) {
        return;
      }
    }
    if (req.uri.path == '/compras' || req.uri.path.startsWith('/compras/')) {
      await _compras.atender(req, prefixo: '/compras');
      return;
    }
    if (req.uri.path == '/aprovacoes') {
      await _redirecionar(req, aba: 'aprovacoes');
      return;
    }
    if (req.uri.path == '/api/ajuda/info' && req.method == 'GET') {
      await _enviarJson(req, {
        'ativo': _agenteAjuda.ativo,
        'perfil': PerfilAjuda.administrador.codigo,
        'faq': [
          for (final f in PerfilAjuda.administrador.faqOffline) f.toJson(),
        ],
      });
      return;
    }
    if (req.uri.path == '/api/ajuda' && req.method == 'POST') {
      await _tratarAjudaJson(req);
      return;
    }
    if (req.method == 'GET' && req.uri.path == '/exportar/servicos.csv') {
      final filtro = lerFiltroServicos(
        req.uri.queryParameters,
        hoje: _agoraBrasilia(),
      );
      final consultaServicos = ConsultaServicos.dosRepositorios(_repos);
      final servicos = await consultaServicos.listar(filtro);
      final talhoesPorId = {
        for (final t in await _repos.talhoes.listarTodos())
          if (t.id != null) t.id!: t,
      };
      final pessoasPorId = {
        for (final p in await _repos.pessoas.listar())
          if (p.id != null) p.id!: p,
      };
      final csv = gerarCsvServicos(
        servicos: servicos,
        talhoesPorId: talhoesPorId,
        pessoasPorId: pessoasPorId,
      );
      req.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType('text', 'csv', charset: 'utf-8')
        ..headers.set(
          'Content-Disposition',
          'attachment; filename="servicos.csv"',
        )
        ..headers.set('X-Content-Type-Options', 'nosniff')
        ..headers.set('Cache-Control', 'no-store')
        ..write(csv);
      await req.response.close();
      return;
    }
    if (req.method == 'GET' && req.uri.path.startsWith('/exportar/despesas/')) {
      final arquivo = req.uri.path.substring('/exportar/despesas/'.length);
      final exp = await _acoesDespesas.exportarCsv(arquivo);
      if (exp == null) {
        await _enviarHtml(
          req,
          '<p>Arquivo não encontrado.</p>',
          status: HttpStatus.notFound,
        );
        return;
      }
      req.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType('text', 'csv', charset: 'utf-8')
        ..headers.set(
          'Content-Disposition',
          'attachment; filename="${exp.nome}"',
        )
        ..headers.set('X-Content-Type-Options', 'nosniff')
        ..headers.set('Cache-Control', 'no-store')
        ..write(exp.csv);
      await req.response.close();
      return;
    }
    if (req.method == 'POST' &&
        req.uri.path == '/acao/despesas/importar-previa') {
      try {
        final arquivos = await lerUploadCsv(req);
        final res = await _acoesDespesas.prepararImportacao(arquivos);
        await _redirecionar(
          req,
          aba: 'despesas',
          extra: {if (res.previaToken != null) 'previa': res.previaToken!},
          ancora: res.focoSecao,
        );
      } on SystemAgroException catch (erro) {
        await _redirecionar(req, aba: 'despesas', erro: erro.mensagem);
      } on FormatException catch (erro) {
        await _redirecionar(req, aba: 'despesas', erro: erro.message);
      } catch (erro, pilha) {
        RegistroErros.registrar('painel upload csv despesas', erro, pilha);
        await _redirecionar(
          req,
          aba: 'despesas',
          erro: 'Não foi possível ler os arquivos CSV. O detalhe ficou em logs/erros.log.',
        );
      }
      return;
    }
    if (req.method == 'POST' && req.uri.path == '/acao/folha/importar-previa') {
      await _tratarUploadFolha(req, admin);
      return;
    }
    try {
      if (req.method == 'POST') {
        final Map<String, List<String>> formulario;
        try {
          formulario = await _lerFormulario(req);
        } on _FormularioGrandeDemais {
          await _enviarHtml(
            req,
            '<p>Pedido grande demais. Reduza o texto enviado e tente de novo. '
            '<a href="/">Voltar ao início</a></p>',
            status: HttpStatus.requestEntityTooLarge,
          );
          return;
        }
        await _tratarPost(req, formulario, admin);
        return;
      }

      final q = req.uri.queryParameters;
      final aba = _abaValida(q['aba']);
      final dados = await _carregarDadosTela(
        abaAtiva: aba,
        mensagemOk: q['ok'],
        mensagemErro: q['erro'],
        filtroSafra: q['safra'],
        filtroAreaId: int.tryParse(q['area_id'] ?? ''),
        filtroTalhaoId: int.tryParse(q['talhao_id'] ?? ''),
        filtroInsumoId: int.tryParse(q['insumo_id'] ?? ''),
        filtroApenasAlertas: q['alertas'] == '1',
        filtroSituacaoCampo: q['situacao'],
        logado: admin,
        sessao: _cookieSessao(req),
        queryParams: q,
      );
      await _enviarHtml(req, renderizarPaginaPainel(dados));
    } catch (erro, pilha) {
      // O detalhe vai para logs/erros.log; a tela não mostra texto do erro
      // (pode ter dado digitado pelo usuário ou detalhe do banco).
      RegistroErros.registrar('painel GET ${req.uri.path}', erro, pilha);
      await _enviarHtml(
        req,
        '<p>Erro interno ao montar a tela. O detalhe ficou em logs/erros.log. '
        '<a href="/">Voltar ao início</a></p>',
        status: HttpStatus.internalServerError,
      );
    }
  }

  Future<void> _tratarPost(
    HttpRequest req,
    Map<String, List<String>> form,
    UsuarioCampo? admin,
  ) async {
    final caminho = req.uri.path;
    // Quem fez, para o log de segurança: online é o administrador logado.
    final por = admin?.nome ?? 'painel do escritório';
    var abaDestino = 'aplicar';
    try {
      switch (caminho) {
        case '/acao/parametros/salvar':
          abaDestino = 'parametros';
          final ok = await _acoesParametros.salvar(
            form,
            atuais: parametros,
            por: por,
          );
          await _redirecionar(req, aba: 'parametros', ok: ok);

        case '/acao/correcoes/previa':
          abaDestino = 'correcoes';
          final r = await _acoesCorrecoes.prepararPrevia(form);
          if (r.token == null) {
            await _redirecionar(req, aba: 'correcoes', ok: r.aviso);
          } else {
            await _redirecionar(
              req,
              aba: 'correcoes',
              extra: {'previa': r.token!},
            );
          }

        case '/acao/correcoes/confirmar':
          abaDestino = 'correcoes';
          final ok = await _acoesCorrecoes.confirmarPrevia(form, por: por);
          await _redirecionar(req, aba: 'correcoes', ok: ok);

        case '/acao/correcoes/excluir':
          abaDestino = 'correcoes';
          final ok = await _acoesCorrecoes.excluir(form, por: por);
          await _redirecionar(req, aba: 'correcoes', ok: ok);

        case '/acao/despesas/dar-baixa':
        case '/acao/despesas/lancar-conta':
        case '/acao/despesas/lancar-pagamento':
        case '/acao/despesas/cadastrar-conta':
        case '/acao/despesas/alternar-conta':
        case '/acao/despesas/importar-confirmar':
          abaDestino = 'despesas';
          final res = await switch (caminho) {
            '/acao/despesas/dar-baixa' => _acoesDespesas.darBaixa(
              form,
              por: por,
            ),
            '/acao/despesas/lancar-conta' => _acoesDespesas.lancarConta(
              form,
              por: por,
            ),
            '/acao/despesas/lancar-pagamento' => _acoesDespesas.lancarPagamento(
              form,
              por: por,
            ),
            '/acao/despesas/cadastrar-conta' => _acoesDespesas.cadastrarConta(
              form,
              por: por,
            ),
            '/acao/despesas/alternar-conta' => _acoesDespesas.alternarConta(
              form,
              por: por,
            ),
            _ => _acoesDespesas.confirmarImportacao(form, por: por),
          };
          if (res.avisoConfirmacao != null) {
            final token = _acoesDespesas.guardarAviso(res);
            await _redirecionar(
              req,
              aba: 'despesas',
              extra: {'aviso': token},
              ancora: res.focoSecao,
            );
          } else {
            await _redirecionar(req, aba: 'despesas', ok: res.ok);
          }

        case '/acao/equipe/nova-pessoa':
          final voltar = _campoOpcional(form, 'voltar') == 'aprovacoes'
              ? 'aprovacoes'
              : 'equipe';
          abaDestino = voltar;
          final nome = _campo(form, 'nome');
          final vinculo = VinculoPessoa.deCodigo(
            _campoOpcional(form, 'vinculo') ?? 'fixo',
          );
          final existente = await _repos.pessoas.buscarPorNome(nome);
          if (existente != null) {
            throw FormatException('Já existe "${existente.nome}" na equipe.');
          }
          final salva = await _repos.pessoas.salvar(
            PessoaEquipe(nome: nome, vinculo: vinculo),
          );
          _repos.auditoria.registrar(
            tabela: 'pessoa_equipe',
            chaveRegistro: '${salva.id}',
            acao: 'CADASTRO',
            resumo: 'Pessoa ${salva.nome} (${salva.vinculo.codigo})',
            origem: por,
          );
          await _redirecionar(
            req,
            aba: voltar,
            ok: 'Pessoa "${salva.nome}" acrescentada na equipe!',
            ancora: voltar == 'equipe' ? 'sec-pessoas-equipe' : null,
          );

        case '/acao/equipe/alternar-pessoa':
          abaDestino = 'equipe';
          final pessoaId = _campoInteiro(form, 'pessoa_id', 'pessoa');
          final pessoa = await _repos.pessoas.buscarPorId(pessoaId);
          if (pessoa == null) {
            throw const FormatException('Pessoa não encontrada.');
          }
          pessoa.ativo = !pessoa.ativo;
          await _repos.pessoas.salvar(pessoa);
          _repos.auditoria.registrar(
            tabela: 'pessoa_equipe',
            chaveRegistro: '${pessoa.id}',
            acao: 'ALTERACAO',
            resumo:
                '${pessoa.ativo ? 'Reativada' : 'Desativada'}: ${pessoa.nome}',
            origem: por,
          );
          await _redirecionar(
            req,
            aba: 'equipe',
            ok: '"${pessoa.nome}" ${pessoa.ativo ? 'reativada' : 'desativada'} na equipe!',
            ancora: 'sec-pessoas-equipe',
          );

        case '/acao/equipe/alternar-trabalhador':
          abaDestino = 'equipe';
          final ok = await _acoesEquipe.alternarTrabalhador(
            form,
            admin: admin,
            origem: _origemDoPedido(req),
          );
          await _redirecionar(
            req,
            aba: 'equipe',
            ok: ok,
            ancora: 'sec-trabalhadores',
          );

        case '/acao/equipe/minha-senha':
          abaDestino = 'equipe';
          if (admin == null) {
            throw const FormatException(
              'No computador, sem login, a senha se troca pelo terminal.',
            );
          }
          final aparelho = _cookieAparelho(req);
          final resultado = await _acoesEquipe.trocarMinhaSenha(
            form,
            admin: admin,
            origem: _origemDoPedido(req),
            aparelho: aparelho,
          );
          // A folha aberta era da sessão antiga: fecha junto.
          _acoesFolha.fechar(_cookieSessao(req));
          req.response.headers.add(
            HttpHeaders.setCookieHeader,
            textoDoCookieDeSessao(resultado.sessaoNova!, seguro: online),
          );
          // Senha nova deixa o aparelho desconhecido: lembra de novo.
          final aparelhoNovo = _autenticacaoCampo.aparelhoDepoisDeEntrar(
            resultado.sessaoNova!,
            aparelho,
          );
          if (aparelhoNovo != null) {
            req.response.headers.add(
              HttpHeaders.setCookieHeader,
              textoDoCookieDeAparelho(aparelhoNovo, seguro: online),
            );
          }
          await _redirecionar(req, aba: 'equipe', ok: resultado.mensagem);

        case '/acao/equipe/novo-administrador':
        case '/acao/equipe/senha-administrador':
        case '/acao/equipe/alternar-administrador':
          abaDestino = 'equipe';
          final origem = _origemDoPedido(req);
          final aparelho = _cookieAparelho(req);
          final ok = await switch (caminho) {
            '/acao/equipe/novo-administrador' => _acoesEquipe.novoAdministrador(
              form,
              logado: online ? admin : null,
              origem: origem,
              aparelho: aparelho,
            ),
            '/acao/equipe/senha-administrador' =>
              _acoesEquipe.trocarSenhaAdministrador(
                form,
                logado: online ? admin : null,
                origem: origem,
                aparelho: aparelho,
              ),
            _ => _acoesEquipe.alternarAdministrador(
              form,
              logado: online ? admin : null,
              origem: origem,
              aparelho: aparelho,
            ),
          };
          await _redirecionar(
            req,
            aba: 'equipe',
            ok: ok,
            ancora: 'sec-administradores',
          );

        case '/acao/folha/abrir':
          abaDestino = 'folha';
          await _abrirFolha(req, form, admin);
          await _redirecionar(req, aba: 'folha');

        case '/acao/folha/fechar':
          _acoesFolha.fechar(_cookieSessao(req));
          await _redirecionar(req, aba: 'folha', ok: 'Folha fechada.');

        case '/acao/folha/importar-confirmar':
          abaDestino = 'folha';
          final sessao = _cookieSessao(req);
          final problema = _problemaParaMexerNaFolha(admin, sessao);
          if (problema != null) {
            throw FormatException(problema);
          }
          final String ok;
          try {
            ok = await _acoesFolha.confirmarImportacao(
              form['previa']?.firstOrNull,
              sessao: sessao!,
              aoImportar: (linhas) {
                RegistroSeguranca.registrar(
                  'folha_importada',
                  motivo: 'linhas:$linhas',
                  usuarioId: admin?.id,
                  usuario: admin?.nome,
                  papel: PapelUsuario.administrador.codigo,
                  ip: _origemDoPedido(req),
                );
              },
            );
          } on FormatException {
            rethrow;
          } catch (erro) {
            // Só o tipo do erro vai para o log: a mensagem do banco pode ter
            // um nome ou um valor da folha.
            RegistroErros.registrar(
              'painel folha gravar',
              erro.runtimeType.toString(),
              null,
            );
            throw const FormatException(
              'Não foi possível gravar a folha agora. Nada foi mudado; tente '
              'de novo em alguns minutos.',
            );
          }
          await _redirecionar(req, aba: 'folha', ok: ok);

        case '/acao/exemplo':
          if (online) {
            throw const FormatException(
              'Online não se carregam dados de exemplo: iriam para o banco da '
              'fazenda.',
            );
          }
          await garantirDadosExemplo(_repos);
          await _garantirUsuariosExemploCampo();
          await _redirecionar(
            req,
            aba: 'aplicar',
            ok: 'Dados de exemplo carregados com sucesso!',
          );

        case '/acao/aprovar-campo':
          abaDestino = 'aprovacoes';
          final mensagem = await _acaoAprovarCampo(form, admin);
          await _redirecionar(req, aba: 'aprovacoes', ok: mensagem);

        case '/acao/recusar-campo':
          abaDestino = 'aprovacoes';
          final mensagem = await _acaoRecusarCampo(form, admin);
          await _redirecionar(req, aba: 'aprovacoes', ok: mensagem);

        case '/acao/cadastro-trabalhador':
          abaDestino = 'cadastros';
          final nome = _campo(form, 'nome');
          final pin = _campo(form, 'pin');
          final trabalhador = await _autenticacaoCampo.criarUsuario(
            nome: nome,
            papel: PapelUsuario.trabalhador,
            segredo: pin,
            por: por,
            porId: admin?.id,
            origem: _origemDoPedido(req),
          );
          _repos.auditoria.registrar(
            tabela: 'usuario_campo',
            chaveRegistro: '${trabalhador.id}',
            acao: 'CADASTRO',
            resumo: 'Trabalhador ${trabalhador.nome}',
          );
          try {
            await garantirPessoaDoLogin(
              _repos.pessoas,
              usuarioCampoId: trabalhador.id!,
              nome: trabalhador.nome,
            );
          } catch (erro, pilha) {
            // O trabalhador já foi criado; o celular liga na próxima abertura.
            RegistroErros.registrar(
              'ligar trabalhador #${trabalhador.id} na equipe',
              erro,
              pilha,
            );
          }
          await _redirecionar(
            req,
            aba: 'cadastros',
            ok: 'Trabalhador "${trabalhador.nome}" cadastrado para o celular!',
          );

        case '/acao/trocar-pin-trabalhador':
          abaDestino = 'cadastros';
          final usuarioId = _campoInteiro(form, 'usuario_id', 'trabalhador');
          final pin = _campo(form, 'pin');
          final alvo = await _campoRepo.buscarUsuario(usuarioId);
          if (alvo == null || alvo.administrador) {
            throw const FormatException('Escolha um trabalhador válido.');
          }
          await _autenticacaoCampo.trocarSegredo(
            alvo,
            pin,
            por: por,
            porId: admin?.id,
            origem: _origemDoPedido(req),
          );
          _repos.auditoria.registrar(
            tabela: 'usuario_campo',
            chaveRegistro: '${alvo.id}',
            acao: 'ALTERACAO',
            resumo: 'PIN de ${alvo.nome} trocado via Painel Web',
          );
          await _redirecionar(
            req,
            aba: 'cadastros',
            ok: 'PIN de "${alvo.nome}" trocado! O trabalhador já pode entrar no celular.',
          );

        case '/acao/aplicar':
          abaDestino = 'aplicar';
          final mensagem = await _acaoRegistrarAplicacao(form);
          await _redirecionar(req, aba: 'historico', ok: mensagem);

        case '/acao/entrada-estoque':
          abaDestino = 'estoque';
          final mensagem = await _acaoEntradaEstoque(form);
          await _redirecionar(req, aba: 'estoque', ok: mensagem);

        case '/acao/informar-dose':
          abaDestino = 'historico';
          final mensagem = await _acaoInformarDose(form);
          await _redirecionar(req, aba: 'historico', ok: mensagem);

        case '/acao/cadastro-area':
          abaDestino = 'cadastros';
          final nome = _campo(form, 'nome');
          final existente = await _repos.areas.buscarPorNome(nome);
          if (existente != null) {
            await _redirecionar(
              req,
              aba: 'cadastros',
              erro: 'Já existe a área "${existente.nome}".',
            );
            return;
          }
          final salva = await _repos.areas.salvar(Area(nome: nome));
          _repos.auditoria.registrar(
            tabela: 'area',
            chaveRegistro: '${salva.id}',
            acao: 'CADASTRO',
            resumo: 'Área ${salva.nome}',
          );
          await _redirecionar(
            req,
            aba: 'cadastros',
            ok: 'Área "${salva.nome}" cadastrada!',
          );

        case '/acao/cadastro-talhao':
          abaDestino = 'cadastros';
          final areaId = _campoInteiro(form, 'area_id', 'área');
          final hectares = _campoNumero(form, 'hectares', 'hectares');
          final plantas = _campoInteiroOpcionalBr(
            form,
            'plantas',
            'quantas plantas',
          );
          final talhao = await TalhaoService(_repos.areas, _repos.talhoes)
              .cadastrar(
                areaId: areaId,
                nome: _campo(form, 'nome'),
                hectares: hectares,
                plantas: plantas,
                confirmado: _campoOpcional(form, 'confirmado') == 'sim',
              );
          final resumoPlantas = talhao.plantas == null
              ? ''
              : ' (${talhao.plantas} plantas)';
          _repos.auditoria.registrar(
            tabela: 'talhao',
            chaveRegistro: '${talhao.id}',
            acao: 'CADASTRO',
            resumo: 'Talhão ${talhao.nome}$resumoPlantas',
            origem: por,
          );
          await _redirecionar(
            req,
            aba: 'cadastros',
            ok: 'Talhão "${talhao.nome}" cadastrado!',
          );

        case '/acao/cadastro-insumo':
          abaDestino = 'cadastros';
          final marca = _campoOpcional(form, 'marca');
          final insumo = await _repos.insumos.salvar(
            Insumo(
              nome: _campo(form, 'nome'),
              tipo: _campo(form, 'tipo'),
              marca: marca,
            ),
          );
          _repos.auditoria.registrar(
            tabela: 'insumo',
            chaveRegistro: '${insumo.id}',
            acao: 'CADASTRO',
            resumo: 'Insumo ${insumo.nome}',
          );
          await _redirecionar(
            req,
            aba: 'cadastros',
            ok: 'Produto "${insumo.nome}" cadastrado!',
          );

        case '/acao/cadastro-aplicador':
          abaDestino = 'cadastros';
          final aplicador = criarAplicador(
            _campo(form, 'tipo'),
            modelo: _campoOpcional(form, 'modelo'),
            capacidadeMaximaL: _campoNumeroOpcional(form, 'litros', 'litros'),
            capacidadeMaximaKg: _campoNumeroOpcional(form, 'kg', 'kg'),
          );
          final salvo = await _repos.aplicadores.salvar(aplicador);
          await _redirecionar(
            req,
            aba: 'cadastros',
            ok: 'Equipamento cadastrado: ${salvo.descreverCapacidade()}',
          );

        case '/acao/cadastro-operacao':
          abaDestino = 'cadastros';
          final desc = _campo(form, 'descricao');
          final existente = await _repos.operacoes.buscarPorDescricao(desc);
          if (existente != null) {
            await _redirecionar(
              req,
              aba: 'cadastros',
              erro: 'Já existe a operação "${existente.descricao}".',
            );
            return;
          }
          final temPerfil = _campoOpcional(form, 'tem_perfil') == '1';
          final categoria = _campoOpcional(form, 'categoria') ?? 'Aplicação';
          final usaInsumo = temPerfil
              ? (form['usa_insumo']?.contains('sim') ?? false)
              : true;
          final equipamento = UsoEquipamento.deCodigo(
            _campoOpcional(form, 'equipamento') ?? 'obrigatorio',
          );
          final unidadeProducao = _campoOpcional(form, 'unidade_producao');
          final salva = await _repos.operacoes.salvar(
            Operacao(
              descricao: desc,
              categoria: categoria,
              usaInsumo: usaInsumo,
              equipamento: equipamento,
              unidadeProducao: unidadeProducao,
            ),
          );
          _repos.auditoria.registrar(
            tabela: 'operacao',
            chaveRegistro: '${salva.id}',
            acao: 'CADASTRO',
            resumo:
                'Serviço ${salva.descricao} (${salva.categoria}, '
                '${salva.usaInsumo ? 'usa produto' : 'sem produto'}, '
                'equip: ${salva.equipamento.codigo}'
                '${salva.unidadeProducao == null ? '' : ', medida: ${salva.unidadeProducao}'})',
            origem: por,
          );
          await _redirecionar(
            req,
            aba: 'cadastros',
            ok: 'Serviço "${salva.descricao}" cadastrado!',
            ancora: 'sec-cad-operacoes',
          );

        case '/acao/alternar-operacao':
          abaDestino = 'cadastros';
          final opId = _campoInteiro(form, 'operacao_id', 'serviço');
          final op = await _repos.operacoes.exigirPorId(opId, 'operação');
          op.ativo = !op.ativo;
          await _repos.operacoes.salvar(op);
          _repos.auditoria.registrar(
            tabela: 'operacao',
            chaveRegistro: '${op.id}',
            acao: 'ALTERACAO',
            resumo: '${op.ativo ? 'Reativado' : 'Desativado'}: ${op.descricao}',
            origem: por,
          );
          await _redirecionar(
            req,
            aba: 'cadastros',
            ok: 'Serviço "${op.descricao}" ${op.ativo ? 'reativado' : 'desativado'}!',
            ancora: 'sec-cad-operacoes',
          );

        default:
          await _redirecionar(req, aba: 'aplicar');
      }
    } on ValorForaDoComumException catch (erro) {
      final dica = abaDestino == 'aprovacoes'
          ? ' Se está certo, marque "Conferi" e aprove de novo.'
          : ' Se está certo, marque "Conferi" e salve de novo.';
      await _redirecionar(req, aba: abaDestino, erro: '${erro.mensagem}.$dica');
    } on SystemAgroException catch (erro) {
      await _redirecionar(req, aba: abaDestino, erro: erro.mensagem);
    } on FormatException catch (erro) {
      await _redirecionar(req, aba: abaDestino, erro: erro.message);
    }
  }

  Future<String> _acaoRegistrarAplicacao(Map<String, List<String>> form) async {
    final operacaoId = _campoInteiro(form, 'operacao_id', 'operação');
    final aplicadorIds = <int>{
      for (final raw in form['aplicador_ids'] ?? const <String>[])
        if (int.tryParse(raw) != null) int.parse(raw),
      if (int.tryParse(form['aplicador_id']?.firstOrNull ?? '') != null)
        int.parse(form['aplicador_id']!.first),
    }.toList();
    if (aplicadorIds.isEmpty) {
      throw const FormatException('Marque pelo menos um equipamento.');
    }
    final aplicadores = <Aplicador>[
      for (final id in aplicadorIds)
        await _repos.aplicadores.exigirPorId(id, 'equipamento'),
    ];
    final insumoId = _campoInteiro(form, 'insumo_id', 'produto');
    final talhaoIds = [
      for (final raw in form['talhao_ids'] ?? const <String>[])
        if (int.tryParse(raw) != null) int.parse(raw),
    ];
    if (talhaoIds.isEmpty) {
      throw const FormatException('Marque pelo menos um talhão.');
    }

    final dataTexto = _campoOpcional(form, 'data');
    final data = dataTexto == null
        ? _agoraBrasilia()
        : DateTime.parse(dataTexto);
    final taxa = _campoNumero(form, 'taxa', 'taxa de calda');
    final dosePrevista = _campoNumero(form, 'dose_prevista', 'dose prevista');
    final doseRealizada = _campoNumeroOpcional(
      form,
      'dose_realizada',
      'dose aplicada',
    );
    final horasChuva = _campoNumeroOpcional(
      form,
      'horas_chuva',
      'horas até a chuva',
    );
    final motivoTexto = _campoOpcional(form, 'motivo');
    final motivo = motivoTexto == null
        ? null
        : MotivoReaplicacao.deCodigo(motivoTexto);
    final observacaoBase = _campoOpcional(form, 'observacao');
    final observacao = _observacaoComEquipamentos(aplicadores, observacaoBase);
    final unidade = _campo(form, 'unidade');
    final confirmado = _campoOpcional(form, 'confirmado') == 'sim';

    final servico = AplicacaoService(
      _repos.operacoes,
      _repos.aplicadores,
      _repos.talhoes,
      _repos.insumos,
      _repos.aplicacoes,
      parametros,
    );

    final resultado = await servico.registrar(
      data: data,
      operacaoId: operacaoId,
      aplicadorId: aplicadorIds.first,
      talhaoIds: talhaoIds,
      doses: [
        DoseInformada(
          insumoId: insumoId,
          dosePrevista: dosePrevista,
          doseRealizada: doseRealizada,
          unidade: unidade,
        ),
      ],
      taxaLitrosPorHa: taxa,
      horasAteChuva: horasChuva,
      motivoReaplicacao: motivo,
      observacao: observacao,
      confirmado: confirmado,
    );
    _repos.auditoria.registrar(
      tabela: 'aplicacao',
      chaveRegistro: '${resultado.aplicacao.id}',
      acao: 'CADASTRO',
      resumo: 'Aplicação #${resultado.aplicacao.id} via Painel Web',
    );
    return 'Aplicação #${resultado.aplicacao.id} salva com sucesso!';
  }

  Future<String> _acaoEntradaEstoque(Map<String, List<String>> form) async {
    final insumoId = _campoInteiro(form, 'insumo_id', 'produto');
    final quantidade = _campoNumero(form, 'quantidade', 'quantidade');
    final unidade = _campo(form, 'unidade');
    final obs = _campoOpcional(form, 'observacao');

    final entrada = await ConsultaFazendaService(_repos, () => parametros)
        .registrarEntradaGalpao(
          insumoId: insumoId,
          quantidade: quantidade,
          unidade: unidade,
          observacao: obs,
        );
    final medida = entrada.unidadeBase.split('/').first;
    return 'Entrada registrada no galpão: +${entrada.quantidadeBase.toStringAsFixed(2)} $medida.';
  }

  Future<String> _acaoInformarDose(Map<String, List<String>> form) async {
    final aplicacaoId = _campoInteiro(form, 'aplicacao_id', 'aplicação');
    final insumoId = _campoInteiro(form, 'insumo_id', 'produto');
    final dose = _campoNumero(form, 'dose_realizada', 'dose aplicada');
    final atual = await _repos.aplicacoes.buscarPorId(aplicacaoId);
    if (atual == null) {
      throw const FormatException('Aplicação não encontrada.');
    }
    final manutencao = ManutencaoService(
      _repos.areas,
      _repos.talhoes,
      _repos.insumos,
      _repos.aplicadores,
      _repos.operacoes,
      _repos.aplicacoes,
    );
    await manutencao.corrigirAplicacao(
      aplicacaoId,
      data: atual.data,
      observacao: atual.observacao,
      horasAteChuva: atual.horasAteChuva,
      motivoReaplicacao: atual.motivoReaplicacao,
      dosesRealizadas: {insumoId: dose},
    );
    return 'Dose aplicada da aplicação #$aplicacaoId atualizada!';
  }

  Future<String> _acaoAprovarCampo(
    Map<String, List<String>> form,
    UsuarioCampo? logado,
  ) async {
    final id = _campoInteiro(form, 'lancamento_id', 'lançamento');
    final operacaoTexto = _campoOpcional(form, 'operacao_id');
    final operacaoId = operacaoTexto == null
        ? null
        : int.tryParse(operacaoTexto);
    if (operacaoTexto != null && (operacaoId == null || operacaoId <= 0)) {
      throw const FormatException('Escolha um trabalho válido.');
    }
    final lancamentoAtual = await _campoRepo.buscarLancamento(id);
    final operacaoIdEfetivo = operacaoId ?? lancamentoAtual?.operacaoId;
    if (lancamentoAtual != null && operacaoIdEfetivo == null) {
      throw const FormatException(
        'Escolha o trabalho no cadastro antes de aprovar.',
      );
    }
    final operacaoEfetiva = operacaoIdEfetivo != null
        ? await _repos.operacoes.buscarPorId(operacaoIdEfetivo)
        : null;
    final itemCount =
        int.tryParse(_campoOpcional(form, 'item_count') ?? '') ?? 0;
    final precisaInsumo =
        operacaoEfetiva?.usaInsumo ??
        (itemCount > 0 || (lancamentoAtual?.itens.isNotEmpty ?? false));
    final taxa = precisaInsumo
        ? _campoNumero(form, 'taxa', 'calda por hectare')
        : _campoNumeroOpcional(form, 'taxa', 'calda por hectare');

    final talhaoIds = [
      for (final raw in form['talhao_ids'] ?? const <String>[])
        if (int.tryParse(raw) != null) int.parse(raw),
    ];
    if (talhaoIds.isEmpty) {
      throw const FormatException('Marque pelo menos um talhão.');
    }
    final aplicadorIds = [
      for (final raw in form['aplicador_ids'] ?? const <String>[])
        if (int.tryParse(raw) != null) int.parse(raw),
    ];
    final exigeEquipamento =
        precisaInsumo ||
        operacaoEfetiva?.equipamento == UsoEquipamento.obrigatorio;
    if (exigeEquipamento && aplicadorIds.isEmpty) {
      throw const FormatException('Marque pelo menos um equipamento.');
    }

    final itens = <ItemLancamento>[];
    final previstas = <int, double>{};
    if (precisaInsumo || itemCount > 0) {
      for (var i = 0; i < itemCount; i++) {
        final insumoId = int.tryParse(
          _campoOpcional(form, 'item_insumo_$i') ?? '',
        );
        if (insumoId == null || insumoId <= 0) {
          throw const FormatException(
            'Escolha no cadastro todos os produtos antes de aprovar.',
          );
        }
        final qtd = _campoNumero(form, 'item_qtd_$i', 'quantidade ${i + 1}');
        final unidade = _campo(form, 'item_un_$i');
        final prev = _campoNumeroOpcional(
          form,
          'item_prevista_$i',
          'dose prevista ${i + 1}',
        );
        itens.add(
          ItemLancamento(insumoId: insumoId, quantidade: qtd, unidade: unidade),
        );
        if (prev != null) {
          previstas[insumoId] = prev;
        }
      }
    }

    final pessoaCount =
        int.tryParse(_campoOpcional(form, 'pessoa_count') ?? '') ?? 0;
    List<PessoaLancamento>? pessoas;
    if (pessoaCount > 0) {
      pessoas = <PessoaLancamento>[];
      for (var i = 0; i < pessoaCount; i++) {
        final pessoaId = int.tryParse(
          _campoOpcional(form, 'pessoa_id_$i') ?? '',
        );
        if (pessoaId == null || pessoaId <= 0) {
          throw const FormatException(
            'Escolha na equipe ou cadastre todas as pessoas antes de aprovar.',
          );
        }
        final qtd = _campoNumeroOpcional(
          form,
          'pessoa_qtd_$i',
          'quantidade da pessoa ${i + 1}',
        );
        pessoas.add(PessoaLancamento(pessoaId: pessoaId, quantidade: qtd));
      }
    }

    final admin = logado ?? await _obterAdminCampo();
    final resultado = await _aprovacaoCampo.aprovar(
      id,
      admin,
      taxaLitrosPorHa: taxa,
      dosesPrevistas: previstas,
      correcao: CorrecaoLancamento(
        operacaoId: operacaoId,
        talhaoIds: talhaoIds,
        aplicadorIds: aplicadorIds,
        pessoas: pessoas,
        itens: precisaInsumo ? (itens.isEmpty ? null : itens) : const [],
      ),
      confirmado: _campoOpcional(form, 'confirmado') == 'sim',
    );
    return resultado.aplicacao != null
        ? 'Lançamento #$id aprovado! Virou a aplicação #${resultado.aplicacao!.id}.'
        : 'Lançamento #$id aprovado! Serviço #${resultado.servico.id}.';
  }

  Future<String> _acaoRecusarCampo(
    Map<String, List<String>> form,
    UsuarioCampo? logado,
  ) async {
    final id = _campoInteiro(form, 'lancamento_id', 'lançamento');
    final motivo = _campo(form, 'motivo');
    final admin = logado ?? await _obterAdminCampo();
    await _aprovacaoCampo.recusar(id, admin, motivo);
    return 'Lançamento #$id recusado.';
  }

  /// Online, só o administrador logado passa daqui. Devolve o administrador
  /// ou `null` depois de já ter respondido (página de entrada, formulário de
  /// senha, redirecionamento ou recusa).
  Future<UsuarioCampo?> _conferirAcessoOnline(HttpRequest req) async {
    final caminho = req.uri.path;
    final UsuarioCampo? usuario;
    try {
      usuario = await _autenticacaoCampo.usuarioDaSessao(_cookieSessao(req));
    } catch (erro, pilha) {
      RegistroErros.registrar('painel sessão $caminho', erro, pilha);
      await req.drain<void>().catchError((_) {});
      await _enviarHtml(
        req,
        '<p>O servidor está sem o banco agora. Tente de novo em alguns '
        'minutos. <a href="/">Voltar</a></p>',
        status: HttpStatus.serviceUnavailable,
      );
      return null;
    }
    if (caminho == '/entrar') {
      await _tratarEntrar(req, usuario);
      return null;
    }
    if (caminho == '/sair') {
      await req.drain<void>().catchError((_) {});
      _acoesFolha.fechar(_cookieSessao(req));
      req.response.statusCode = HttpStatus.seeOther;
      req.response.headers
        ..add(
          HttpHeaders.setCookieHeader,
          textoDoCookieDeSessao('', seguro: online),
        )
        ..set(HttpHeaders.locationHeader, '/');
      await req.response.close();
      return null;
    }
    if (usuario != null && usuario.administrador) {
      return usuario;
    }
    await req.drain<void>().catchError((_) {});
    if (req.method == 'GET' && caminho == '/') {
      if (usuario != null) {
        // Trabalhador logado: o app dele é o caderno do campo.
        req.response.statusCode = HttpStatus.seeOther;
        req.response.headers.set(HttpHeaders.locationHeader, '/campo/');
        await req.response.close();
        return null;
      }
      if (req.uri.query.isEmpty) {
        await _enviarHtml(req, renderizarPaginaEntrada(), jaTemApp: true);
        return null;
      }
    }
    if (req.method == 'GET' || req.method == 'HEAD') {
      req.response.statusCode = HttpStatus.seeOther;
      req.response.headers.set(HttpHeaders.locationHeader, '/entrar');
      await req.response.close();
      return null;
    }
    if (caminho.startsWith('/api/')) {
      await _enviarJson(req, {
        'erro': 'Entre de novo com a sua senha.',
      }, status: HttpStatus.unauthorized);
      return null;
    }
    await _enviarHtml(
      req,
      '<p>A sua sessão acabou e nada foi gravado. '
      '<a href="/entrar">Entre de novo com a sua senha</a>.</p>',
      status: HttpStatus.unauthorized,
    );
    return null;
  }

  /// Formulário de senha do administrador (`GET`) e a tentativa (`POST`).
  Future<void> _tratarEntrar(HttpRequest req, UsuarioCampo? usuario) async {
    if (req.method != 'POST') {
      await req.drain<void>().catchError((_) {});
      if (usuario != null && usuario.administrador) {
        req.response.statusCode = HttpStatus.seeOther;
        req.response.headers.set(HttpHeaders.locationHeader, '/');
        await req.response.close();
        return;
      }
      await _enviarHtml(
        req,
        renderizarPaginaLogin(administradores: await _administradores()),
        jaTemApp: true,
      );
      return;
    }
    final Map<String, List<String>> form;
    try {
      form = await _lerFormulario(req);
    } on _FormularioGrandeDemais {
      await _enviarHtml(
        req,
        '<p>Pedido grande demais. <a href="/entrar">Voltar</a></p>',
        status: HttpStatus.requestEntityTooLarge,
        jaTemApp: true,
      );
      return;
    }
    final rawId = _campoOpcional(form, 'usuario_id');
    final id = int.tryParse(rawId ?? '');
    final senha = form['senha']?.firstOrNull ?? '';
    Future<void> recusar(String mensagem) async => _enviarHtml(
      req,
      renderizarPaginaLogin(
        administradores: await _administradores(),
        erro: mensagem,
        escolhido: id,
      ),
      status: HttpStatus.unauthorized,
      jaTemApp: true,
    );
    if (id == null) {
      if (rawId != null && rawId.trim().isNotEmpty) {
        RegistroSeguranca.registrar(
          'login_falhou',
          motivo: 'formato_invalido',
          papel: PapelUsuario.administrador.codigo,
          ip: _origemDoPedido(req),
        );
      }
      await recusar('Escolha o seu nome.');
      return;
    }
    final alvo = await _campoRepo.buscarUsuario(id);
    if (alvo == null || !alvo.administrador) {
      // Trabalhador não entra no painel, nem com o PIN certo (e o PIN não é
      // conferido aqui, para este formulário não virar um jeito de chutar).
      await recusar('Nome ou senha errados.');
      return;
    }
    final aparelho = _cookieAparelho(req);
    final String sessao;
    try {
      sessao = await _autenticacaoCampo.entrar(
        id,
        senha,
        origem: _origemDoPedido(req),
        aparelho: aparelho,
      );
    } on AcessoNegadoException catch (erro) {
      await recusar(mensagemDeLoginDoPainel(erro.mensagem));
      return;
    }
    req.response.statusCode = HttpStatus.seeOther;
    req.response.headers
      ..add(
        HttpHeaders.setCookieHeader,
        textoDoCookieDeSessao(sessao, seguro: online),
      )
      ..set(HttpHeaders.locationHeader, '/');
    final aparelhoNovo = _autenticacaoCampo.aparelhoDepoisDeEntrar(
      sessao,
      aparelho,
    );
    if (aparelhoNovo != null) {
      req.response.headers.add(
        HttpHeaders.setCookieHeader,
        textoDoCookieDeAparelho(aparelhoNovo, seguro: online),
      );
    }
    await req.response.close();
  }

  Future<List<UsuarioCampo>> _administradores() async => [
    for (final u in await _campoRepo.listarUsuarios())
      if (u.administrador && u.ativo) u,
  ];

  /// Cookie de aparelho (em quem já entrou neste navegador), ou null.
  static String? _cookieAparelho(HttpRequest req) =>
      lerCookieDoPedido(req, cookieAparelho);

  static String? _cookieSessao(HttpRequest req) {
    try {
      for (final c in req.cookies) {
        if (c.name == cookieSessao) {
          return c.value;
        }
      }
    } on Exception {
      // Cabeçalho Cookie malformado: vale como sem sessão.
    }
    return null;
  }

  /// IP de quem pediu (atrás do Caddy, o que ele repassou).
  static String _origemDoPedido(HttpRequest req) {
    final direto = req.connectionInfo?.remoteAddress;
    return origemDoPedido(
      direto?.address ?? '',
      diretoEhLocal: direto?.isLoopback ?? false,
      repassado: req.headers.value('x-forwarded-for'),
    );
  }

  Future<UsuarioCampo> _obterAdminCampo() async {
    final usuarios = await _campoRepo.listarUsuarios();
    final existente = usuarios
        .where((u) => u.administrador && u.ativo)
        .firstOrNull;
    if (existente != null) {
      return existente;
    }
    return _autenticacaoCampo.criarUsuario(
      nome: 'Administrador do Painel',
      papel: PapelUsuario.administrador,
      segredo: textoAleatorio(),
      por: 'painel do escritório',
    );
  }

  /// Usuários de teste do celular. Só no modo em memória: no MySQL de
  /// verdade um PIN conhecido seria uma porta aberta.
  Future<void> _garantirUsuariosExemploCampo() async {
    if (statusBanco.conexao != null) {
      return;
    }
    final existentes = await _campoRepo.listarUsuarios();
    if (!existentes.any(
      (u) => u.papel == PapelUsuario.trabalhador && u.ativo,
    )) {
      await _autenticacaoCampo.criarUsuario(
        nome: 'Trabalhador de teste',
        papel: PapelUsuario.trabalhador,
        segredo: '123456',
      );
    }
    if (!existentes.any((u) => u.administrador && u.ativo)) {
      await _autenticacaoCampo.criarUsuario(
        nome: 'Administrador de teste',
        papel: PapelUsuario.administrador,
        segredo: 'admin1234',
      );
    }
    // Garante que trabalhadores de exemplo tenham pessoa da equipe vinculada.
    final repos = statusBanco.repositorios;
    for (final u in await _campoRepo.listarUsuarios()) {
      if (u.papel == PapelUsuario.trabalhador && u.ativo && u.id != null) {
        await garantirPessoaDoLogin(
          repos.pessoas,
          usuarioCampoId: u.id!,
          nome: u.nome,
        );
      }
    }
  }

  static String? _observacaoComEquipamentos(
    List<Aplicador> aplicadores,
    String? base,
  ) {
    if (aplicadores.length <= 1) {
      return base;
    }
    final nomes = aplicadores
        .map((a) => a.modelo == null ? a.tipo : '${a.tipo} ${a.modelo}')
        .join(', ');
    final texto = ['Equipamentos: $nomes', ?base].join(' - ');
    return texto.length <= 255 ? texto : '${texto.substring(0, 252)}...';
  }

  Future<DadosTelaPainel> _carregarDadosTela({
    required String abaAtiva,
    String? mensagemOk,
    String? mensagemErro,
    String? filtroSafra,
    int? filtroAreaId,
    int? filtroTalhaoId,
    int? filtroInsumoId,
    bool filtroApenasAlertas = false,
    String? filtroSituacaoCampo,
    UsuarioCampo? logado,
    String? sessao,
    Map<String, String> queryParams = const {},
  }) async {
    final consultas = ConsultaFazendaService(_repos, () => parametros);
    final areas = await _repos.areas.listarTodos();
    final talhoes = await _repos.talhoes.listarTodos();
    final insumos = await _repos.insumos.listarTodos();
    final aplicadores = await _repos.aplicadores.listarTodos();
    final operacoes = await _repos.operacoes.listarTodos();
    final safras = await consultas.listarSafras();
    final usuariosCampo = await _campoRepo.listarUsuarios();
    final trabalhadoresCampo = [
      for (final u in usuariosCampo)
        if (u.papel == PapelUsuario.trabalhador && u.ativo) u,
    ];
    final todosCampo = await _campoRepo.listarLancamentos(limite: 200);
    final situacaoCodigo =
        const {
          'pendente',
          'aprovado',
          'recusado',
          'todos',
        }.contains(filtroSituacaoCampo)
        ? filtroSituacaoCampo!
        : 'pendente';
    final lancamentosFiltrados = situacaoCodigo == 'todos'
        ? todosCampo
        : [
            for (final l in todosCampo)
              if (l.situacao.codigo == situacaoCodigo) l,
          ];
    final talhoesPorId = {
      for (final t in talhoes)
        if (t.id != null) t.id!: t,
    };
    final aplicadoresPorId = {
      for (final a in aplicadores)
        if (a.id != null) a.id!: a,
    };
    final sugestoesCampo = <int, SugestaoAprovacao>{};
    if (abaAtiva == 'aprovacoes') {
      for (final l in lancamentosFiltrados) {
        if (l.id != null) {
          sugestoesCampo[l.id!] = await _aprovacaoCampo.sugerir(
            l,
            talhoesPorId: talhoesPorId,
            aplicadoresPorId: aplicadoresPorId,
          );
        }
      }
    }

    final pendentesCampo = todosCampo
        .where((l) => l.situacao == SituacaoLancamento.pendente)
        .length;
    final estoque = (abaAtiva == 'estoque' || abaAtiva == 'inicio')
        ? await consultas.consultarEstoque()
        : null;
    final historico = (abaAtiva == 'historico' || abaAtiva == 'inicio')
        ? await consultas.consultarHistorico(
            safra: abaAtiva == 'historico' ? filtroSafra : null,
            talhaoId: abaAtiva == 'historico' ? filtroTalhaoId : null,
            insumoId: abaAtiva == 'historico' ? filtroInsumoId : null,
            apenasAlertas: abaAtiva == 'historico' && filtroApenasAlertas,
          )
        : null;
    final precisaPessoas =
        abaAtiva == 'equipe' ||
        abaAtiva == 'servicos' ||
        abaAtiva == 'aprovacoes';
    final pessoasEquipe = precisaPessoas
        ? await _repos.pessoas.listar()
        : const <PessoaEquipe>[];
    final agora = _agoraBrasilia();
    final consultaServicos = ConsultaServicos.dosRepositorios(_repos);
    final servicosSemana = abaAtiva == 'inicio'
        ? await () async {
            final sem = periodoEstaSemana(agora);
            final filtroSem = FiltroServicos(de: sem.de, ate: sem.ate);
            final listaSem = await consultaServicos.listar(filtroSem);
            return calcularAndamentoTalhoes(
              consulta: consultaServicos,
              servicosFiltrados: listaSem,
              operacoes: operacoes,
              talhoesPorId: talhoesPorId,
              filtro: filtroSem,
              hoje: agora,
            );
          }()
        : const <ItemAndamentoTalhao>[];
    final servicosTela = abaAtiva == 'servicos'
        ? await _carregarServicosTela(
            queryParams: queryParams,
            operacoes: operacoes,
            talhoes: talhoes,
            pessoas: pessoasEquipe,
            hoje: agora,
          )
        : null;
    final aprovadosIds = [
      for (final l in lancamentosFiltrados)
        if (l.situacao == SituacaoLancamento.aprovado && l.id != null) l.id!,
    ];
    final servicosPorLancamento =
        (abaAtiva == 'aprovacoes' && aprovadosIds.isNotEmpty)
        ? await _repos.servicos.buscarIdsPorLancamentos(aprovadosIds)
        : const <int, int>{};

    return DadosTelaPainel(
      abaAtiva: abaAtiva,
      usuarioLogado: logado?.nome,
      online: online,
      mostrarFolha: online && ehDonoDaFazenda(logado, dono),
      equipe: abaAtiva == 'equipe'
          ? DadosTelaEquipe(
              usuarios: usuariosCampo,
              logado: logado,
              dono: dono,
              online: online,
              agora: agora,
              pessoas: pessoasEquipe,
            )
          : null,
      folha: abaAtiva == 'folha'
          ? await _carregarFolhaTela(logado, sessao, queryParams)
          : null,
      inicio: abaAtiva == 'inicio'
          ? DadosTelaInicio(
              pendentesCampo: pendentesCampo,
              estoque: estoque!,
              historico: historico!,
              servicosSemana: servicosSemana,
            )
          : null,
      servicosTela: servicosTela,
      pessoasEquipe: pessoasEquipe,
      servicosPorLancamento: servicosPorLancamento,
      statusBanco: statusBanco,
      parametros: parametros,
      mensagemOk: mensagemOk,
      mensagemErro: mensagemErro,
      areas: areas,
      talhoes: talhoes,
      insumos: insumos,
      aplicadores: aplicadores,
      operacoes: operacoes,
      safras: safras,
      trabalhadoresCampo: trabalhadoresCampo,
      alertasPinCampo: await _autenticacaoCampo.usuariosComAlerta(),
      filtroSituacaoCampo: situacaoCodigo,
      lancamentosCampo: lancamentosFiltrados,
      nomesAutoresCampo: {
        for (final u in usuariosCampo)
          if (u.id != null) u.id!: u.nome,
      },
      sugestoesCampo: sugestoesCampo,
      contagemCampo: (
        pendentes: pendentesCampo,
        aprovados: todosCampo
            .where((l) => l.situacao == SituacaoLancamento.aprovado)
            .length,
        recusados: todosCampo
            .where((l) => l.situacao == SituacaoLancamento.recusado)
            .length,
      ),
      filtroSafra: filtroSafra?.trim().isEmpty == true ? null : filtroSafra,
      filtroAreaId: filtroAreaId,
      filtroTalhaoId: filtroTalhaoId,
      filtroInsumoId: filtroInsumoId,
      filtroApenasAlertas: filtroApenasAlertas,
      ajudaAtiva: _agenteAjuda.ativo,
      despesas: abaAtiva == 'despesas'
          ? await _carregarDespesasTela(queryParams)
          : null,
      correcoes: abaAtiva == 'correcoes'
          ? await _carregarCorrecoesTela(queryParams)
          : null,
      parametrosTela: abaAtiva == 'parametros'
          ? DadosTelaParametros(
              parametros: parametros,
              origem: _parametrosRepo.origem,
            )
          : null,
      estoque: abaAtiva == 'estoque' ? estoque : null,
      consumoTalhaoSafra: abaAtiva == 'consumo'
          ? await consultas.consultarConsumoPorTalhaoESafra(
              safra: filtroSafra,
              areaId: filtroAreaId,
            )
          : null,
      desperdicio: abaAtiva == 'desperdicio'
          ? await consultas.consultarDesperdicioDetalhado(safra: filtroSafra)
          : null,
      historico: abaAtiva == 'historico' ? historico : null,
    );
  }

  Future<DadosTelaFolha> _carregarFolhaTela(
    UsuarioCampo? logado,
    String? sessao,
    Map<String, String> q,
  ) async {
    if (!online) {
      return const DadosTelaFolha(estado: EstadoTelaFolha.soOnline);
    }
    if (!ehDonoDaFazenda(logado, dono)) {
      return DadosTelaFolha(estado: EstadoTelaFolha.soDono, dono: dono);
    }
    if (!_acoesFolha.ligada) {
      return DadosTelaFolha(
        estado: EstadoTelaFolha.desligada,
        motivoDesligada: _acoesFolha.motivoDesligada,
      );
    }
    if (!_acoesFolha.aberta(sessao)) {
      return const DadosTelaFolha(estado: EstadoTelaFolha.fechada);
    }
    final token = q['previa'];
    return DadosTelaFolha(
      estado: EstadoTelaFolha.aberta,
      dados: await _acoesFolha.carregar(),
      origem: _acoesFolha.origem,
      mesPedido: q['mes'],
      anoPedido: q['ano'],
      funcionarioPedido: q['func'],
      previa: _acoesFolha.previa(token, sessao),
      previaToken: token,
    );
  }

  /// Confere a senha do dono de novo e abre a folha para esta sessão.
  Future<void> _abrirFolha(
    HttpRequest req,
    Map<String, List<String>> form,
    UsuarioCampo? admin,
  ) async {
    final sessao = _cookieSessao(req);
    if (!online || !ehDonoDaFazenda(admin, dono) || sessao == null) {
      throw const FormatException('Só o dono abre a folha.');
    }
    if (!_acoesFolha.ligada) {
      throw const FormatException('A folha não está ligada neste servidor.');
    }
    try {
      await _autenticacaoCampo.confirmarSenha(
        admin!.id!,
        form['senha']?.firstOrNull ?? '',
        motivo: 'abrir_folha',
        origem: _origemDoPedido(req),
        aparelho: _cookieAparelho(req),
      );
    } on AcessoNegadoException catch (erro) {
      final texto = mensagemDeLoginDoPainel(erro.mensagem);
      throw FormatException(
        texto == 'Nome ou senha errados.'
            ? 'Senha errada. A folha continua fechada.'
            : texto,
      );
    }
    _acoesFolha.abrir(sessao);
  }

  /// O dono com a folha aberta nesta sessão, ou a mensagem do porquê não.
  String? _problemaParaMexerNaFolha(UsuarioCampo? admin, String? sessao) {
    if (!online || !ehDonoDaFazenda(admin, dono)) {
      return 'Só o dono mexe na folha.';
    }
    if (!_acoesFolha.ligada) {
      return 'A folha não está ligada neste servidor.';
    }
    if (!_acoesFolha.aberta(sessao)) {
      return 'A folha fechou (10 minutos parada). Digite a senha de novo.';
    }
    return null;
  }

  /// Envio do CSV da folha (multipart), antes do leitor de formulário comum.
  Future<void> _tratarUploadFolha(HttpRequest req, UsuarioCampo? admin) async {
    final sessao = _cookieSessao(req);
    final problema = _problemaParaMexerNaFolha(admin, sessao);
    if (problema != null) {
      await req.drain<void>().catchError((_) {});
      await _redirecionar(req, aba: 'folha', erro: problema);
      return;
    }
    try {
      final arquivos = await lerUploadCsv(req);
      final token = await _acoesFolha.prepararImportacao(
        arquivos,
        sessao: sessao!,
      );
      await _redirecionar(
        req,
        aba: 'folha',
        extra: {'previa': token},
        ancora: 'sec-previa-folha',
      );
    } on FormatException catch (erro) {
      await _redirecionar(req, aba: 'folha', erro: erro.message);
    } on SystemAgroException catch (erro) {
      await _redirecionar(req, aba: 'folha', erro: erro.mensagem);
    } catch (erro) {
      // Só o tipo do erro vai para o log: a mensagem pode ter um pedaço da
      // planilha (salário, nome).
      RegistroErros.registrar(
        'painel folha importar',
        erro.runtimeType.toString(),
        null,
      );
      await _redirecionar(
        req,
        aba: 'folha',
        erro: 'Não foi possível ler o arquivo da folha.',
      );
    }
  }

  Future<DadosTelaServicos> _carregarServicosTela({
    required Map<String, String> queryParams,
    required List<Operacao> operacoes,
    required List<Talhao> talhoes,
    required List<PessoaEquipe> pessoas,
    required DateTime hoje,
  }) async {
    final filtro = lerFiltroServicos(queryParams, hoje: hoje);
    final consulta = ConsultaServicos.dosRepositorios(_repos);
    final servicos = await consulta.listar(filtro);
    final talhoesPorId = {
      for (final t in talhoes)
        if (t.id != null) t.id!: t,
    };
    final pessoasPorId = {
      for (final p in pessoas)
        if (p.id != null) p.id!: p,
    };
    final porPessoa = _agregarProducaoPorPessoa(servicos, pessoasPorId);
    final porSemana = _agregarPorSemana(servicos);
    final andamento = await calcularAndamentoTalhoes(
      consulta: consulta,
      servicosFiltrados: servicos,
      operacoes: operacoes,
      talhoesPorId: talhoesPorId,
      filtro: filtro,
      hoje: hoje,
    );
    return DadosTelaServicos(
      filtro: filtro,
      hoje: hoje,
      operacoes: operacoes,
      talhoes: talhoes,
      pessoas: pessoas,
      porPessoa: porPessoa,
      andamentoTalhoes: andamento,
      porSemana: porSemana,
      servicos: servicos,
      pessoasPorId: pessoasPorId,
      talhoesPorId: talhoesPorId,
    );
  }

  String _abaValida(String? aba) {
    const abas = {
      'inicio',
      'aplicar',
      'servicos',
      'aprovacoes',
      'estoque',
      'consumo',
      'desperdicio',
      'historico',
      'cadastros',
      'correcoes',
      'despesas',
      'parametros',
      'equipe',
      'folha',
      'ajuda',
    };
    return aba != null && abas.contains(aba) ? aba : 'inicio';
  }

  Future<DadosTelaCorrecoes> _carregarCorrecoesTela(
    Map<String, String> q,
  ) async {
    final tipo = TipoRegistroCorrecao.deCodigo(q['tipo']);
    final id = int.tryParse(q['id'] ?? '');
    final modo = q['acao'];
    final previaToken = q['previa'];
    ConferenciaExclusao? conf;
    if (modo == 'excluir' && tipo != null && id != null && id > 0) {
      conf = await _acoesCorrecoes.conferirExclusao(tipo, id);
    }
    return DadosTelaCorrecoes(
      listas: ListasCorrecoes(
        areas: await _repos.areas.listarTodos(),
        talhoes: await _repos.talhoes.listarTodos(),
        insumos: await _repos.insumos.listarTodos(),
        aplicadores: await _repos.aplicadores.listarTodos(),
        operacoes: await _repos.operacoes.listarTodos(),
        aplicacoes: await _repos.aplicacoes.listarTodos(),
      ),
      limiteChuvaHoras: parametros.limiteChuvaHoras,
      acaoTipo: tipo,
      acaoId: id,
      acaoModo: modo,
      previaToken: previaToken,
      previa: _acoesCorrecoes.buscarPrevia(previaToken),
      conferenciaExclusao: conf,
    );
  }

  Future<DadosTelaDespesas> _carregarDespesasTela(Map<String, String> q) async {
    final agora = _agoraBrasilia();
    final hoje = DateTime(agora.year, agora.month, agora.day);
    final dados = await _despesasService.carregar();
    final mesReq = Competencia.ler(q['mes'] ?? '');
    final mesSel = mesReq ?? Competencia.de(hoje);
    final anoReq = int.tryParse(q['ano'] ?? '');
    final anoSel = (anoReq != null && anoReq >= 1900 && anoReq <= 2999)
        ? anoReq
        : hoje.year;
    final previaToken = q['previa'];
    final aviso = _acoesDespesas.buscarAviso(q['aviso']);
    return DadosTelaDespesas(
      origem: _despesasService.origem,
      hoje: hoje,
      dados: dados,
      mesSelecionado: mesSel,
      anoSelecionado: anoSel,
      previaToken: previaToken,
      previaImportacao: _acoesDespesas.buscarPrevia(previaToken),
      avisoConfirmacao: aviso?.avisoConfirmacao,
      formularioAviso: aviso?.formularioAviso,
      valoresForm: aviso?.valoresForm ?? const {},
    );
  }

  Future<Map<String, List<String>>> _lerFormulario(HttpRequest req) async {
    final bytes = <int>[];
    await for (final pedaco in req) {
      if (bytes.length + pedaco.length > tamanhoMaximoFormulario) {
        throw const _FormularioGrandeDemais();
      }
      bytes.addAll(pedaco);
    }
    final corpo = utf8.decode(bytes, allowMalformed: true);
    return _agruparMultiValores(corpo);
  }

  Map<String, List<String>> _agruparMultiValores(String corpo) {
    final mapa = <String, List<String>>{};
    if (corpo.isEmpty) {
      return mapa;
    }
    for (final parte in corpo.split('&')) {
      final idx = parte.indexOf('=');
      if (idx == -1) {
        continue;
      }
      final chave = Uri.decodeQueryComponent(parte.substring(0, idx));
      final valor = Uri.decodeQueryComponent(parte.substring(idx + 1));
      mapa.putIfAbsent(chave, () => []).add(valor);
    }
    return mapa;
  }

  String _campo(Map<String, List<String>> form, String nome) {
    final valor = form[nome]?.firstOrNull?.trim() ?? '';
    if (valor.isEmpty) {
      throw FormatException('Preencha o campo "$nome".');
    }
    return valor;
  }

  String? _campoOpcional(Map<String, List<String>> form, String nome) {
    final valor = form[nome]?.firstOrNull?.trim();
    return valor == null || valor.isEmpty ? null : valor;
  }

  int _campoInteiro(
    Map<String, List<String>> form,
    String nome,
    String rotulo,
  ) {
    final valor = int.tryParse(_campo(form, nome));
    if (valor == null) {
      throw FormatException('Escolha um valor válido para $rotulo.');
    }
    return valor;
  }

  double _campoNumero(
    Map<String, List<String>> form,
    String nome,
    String rotulo,
  ) {
    final valor = lerNumero(_campo(form, nome));
    if (valor == null) {
      throw FormatException('Número inválido para $rotulo (use 2,8 ou 2.8).');
    }
    return valor;
  }

  double? _campoNumeroOpcional(
    Map<String, List<String>> form,
    String nome,
    String rotulo,
  ) {
    final texto = _campoOpcional(form, nome);
    if (texto == null) {
      return null;
    }
    final valor = lerNumero(texto);
    if (valor == null) {
      throw FormatException('Número inválido para $rotulo (use 2,8 ou 2.8).');
    }
    return valor;
  }

  int? _campoInteiroOpcionalBr(
    Map<String, List<String>> form,
    String nome,
    String rotulo,
  ) {
    final texto = _campoOpcional(form, nome);
    if (texto == null) {
      return null;
    }
    final valor = lerNumero(texto);
    if (valor == null ||
        !valor.isFinite ||
        valor <= 0 ||
        valor != valor.truncateToDouble()) {
      throw FormatException(
        'Use um número inteiro maior que zero para $rotulo (ex.: 8.400).',
      );
    }
    return valor.toInt();
  }

  Future<void> _tratarAjudaJson(HttpRequest req) async {
    final mime = req.headers.contentType?.mimeType;
    if (mime != 'application/json') {
      await req.drain<void>().catchError((_) {});
      await _enviarJson(req, {
        'erro': 'Envie os dados em JSON.',
      }, status: HttpStatus.unsupportedMediaType);
      return;
    }
    final bytes = <int>[];
    await for (final pedaco in req) {
      if (bytes.length + pedaco.length > tamanhoMaximoPedido) {
        await _enviarJson(req, {
          'erro': 'Pedido grande demais.',
        }, status: HttpStatus.requestEntityTooLarge);
        return;
      }
      bytes.addAll(pedaco);
    }
    try {
      final bruto = jsonDecode(utf8.decode(bytes, allowMalformed: true));
      if (bruto is! Map) {
        throw const FormatException('Envie um objeto JSON.');
      }
      final pergunta = (bruto['pergunta'] ?? '').toString();
      final historico = AgenteAjuda.lerHistoricoJson(bruto['historico']);
      // Painel do escritório é exclusivo do administrador: usa sempre o manual
      // de administrador, nunca o do trabalhador.
      final r = await _agenteAjuda.responder(
        perfil: PerfilAjuda.administrador,
        pergunta: pergunta,
        chaveUsuario: 'painel-admin',
        historico: historico,
      );
      await _enviarJson(req, {
        ...r.toJson(),
        'perfil': PerfilAjuda.administrador.codigo,
      });
    } on FormatException catch (e) {
      await _enviarJson(req, {
        'erro': e.message,
      }, status: HttpStatus.badRequest);
    } catch (erro, pilha) {
      RegistroErros.registrar('painel POST /api/ajuda', erro, pilha);
      await _enviarJson(req, {
        'erro': 'Não foi possível consultar o ajudante agora.',
      }, status: HttpStatus.internalServerError);
    }
  }

  Future<void> _enviarJson(
    HttpRequest req,
    Object? dados, {
    int status = HttpStatus.ok,
  }) async {
    req.response.statusCode = status;
    req.response.headers
      ..contentType = ContentType.json
      ..set('X-Content-Type-Options', 'nosniff')
      ..set('X-Frame-Options', 'DENY')
      ..set('Cache-Control', 'no-store');
    req.response.write(jsonEncode(dados));
    await req.response.close();
  }

  Future<void> _enviarHtml(
    HttpRequest req,
    String html, {
    int status = HttpStatus.ok,
    bool jaTemApp = false,
  }) async {
    req.response.statusCode = status;
    req.response.headers
      ..contentType = ContentType.html
      ..set(
        'Content-Security-Policy',
        "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; "
            "img-src 'self' data:; object-src 'none'; base-uri 'none'; "
            "form-action 'self'; frame-ancestors 'none'",
      )
      ..set('X-Content-Type-Options', 'nosniff')
      ..set('X-Frame-Options', 'DENY')
      ..set('Referrer-Policy', 'same-origin')
      // Telas com dados da fazenda não ficam guardadas no navegador.
      ..set('Cache-Control', 'no-store');
    req.response.write(online && !jaTemApp ? comAppInstalavel(html) : html);
    await req.response.close();
  }

  Future<void> _redirecionar(
    HttpRequest req, {
    required String aba,
    String? ok,
    String? erro,
    Map<String, String> extra = const {},
    String? ancora,
  }) async {
    final params = <String, String>{
      'aba': aba,
      'ok': ?ok,
      'erro': ?erro,
      ...extra,
    };
    final destino = Uri(path: '/', queryParameters: params, fragment: ancora);
    req.response.statusCode = HttpStatus.seeOther;
    req.response.headers.set(HttpHeaders.locationHeader, destino.toString());
    await req.response.close();
  }

  static List<ProducaoPorPessoa> _agregarProducaoPorPessoa(
    List<Servico> servicos,
    Map<int, PessoaEquipe> pessoasPorId,
  ) {
    final agrupado =
        <({int pessoaId, String? unidade}), _AcumuloPessoaPainel>{};
    for (final s in servicos) {
      final unidade = s.unidadeProducao ?? s.operacao.unidadeProducao;
      final dia = DateTime(s.data.year, s.data.month, s.data.day);
      for (final sp in s.pessoas) {
        final chave = (pessoaId: sp.pessoaId, unidade: unidade);
        final acc = agrupado.putIfAbsent(chave, _AcumuloPessoaPainel.new);
        acc.servicos++;
        acc.dias.add(dia);
        final q = sp.quantidade;
        if (q == null) {
          acc.semQuantidade++;
        } else {
          acc.total += q;
        }
      }
    }

    final lista = <ProducaoPorPessoa>[];
    for (final e in agrupado.entries) {
      final pessoa = pessoasPorId[e.key.pessoaId];
      if (pessoa == null) continue;
      lista.add(
        ProducaoPorPessoa(
          pessoa: pessoa,
          unidade: e.key.unidade,
          total: e.value.total,
          dias: e.value.dias.length,
          servicos: e.value.servicos,
          semQuantidade: e.value.semQuantidade,
        ),
      );
    }
    lista.sort((a, b) {
      final porNome = a.pessoa.nome.toLowerCase().compareTo(
        b.pessoa.nome.toLowerCase(),
      );
      if (porNome != 0) return porNome;
      return (a.unidade ?? '').compareTo(b.unidade ?? '');
    });
    return lista;
  }

  static List<TotalSemana> _agregarPorSemana(List<Servico> servicos) {
    final agrupado = <({DateTime semana, String? unidade}), double>{};
    for (final s in servicos) {
      final total = s.totalProducao;
      if (total == null) continue;
      final unidade = s.unidadeProducao ?? s.operacao.unidadeProducao;
      final dia = DateTime(s.data.year, s.data.month, s.data.day);
      final segunda = dia.subtract(
        Duration(days: dia.weekday - DateTime.monday),
      );
      final chave = (semana: segunda, unidade: unidade);
      agrupado[chave] = (agrupado[chave] ?? 0) + total;
    }
    final lista = [
      for (final e in agrupado.entries)
        TotalSemana(
          semana: e.key.semana,
          unidade: e.key.unidade,
          total: e.value,
        ),
    ];
    lista.sort((a, b) {
      final porSemana = a.semana.compareTo(b.semana);
      if (porSemana != 0) return porSemana;
      return (a.unidade ?? '').compareTo(b.unidade ?? '');
    });
    return lista;
  }
}

class _AcumuloPessoaPainel {
  double total = 0;
  final Set<DateTime> dias = {};
  int servicos = 0;
  int semQuantidade = 0;
}
