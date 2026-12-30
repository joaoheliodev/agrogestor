import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/ajuda/agente_deepseek.dart';
import 'package:caderno_fazenda/ajuda/perfil_ajuda.dart';
import 'package:caderno_fazenda/balanca/balanca_service.dart';
import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/fotos_campo.dart';
import 'package:caderno_fazenda/campo/fotos_campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/receita.dart';
import 'package:caderno_fazenda/campo/segredo.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/gastos_da_colheita_despesas.dart';
import 'package:caderno_fazenda/copia/copia_banco.dart';
import 'package:caderno_fazenda/copia/registro_copias.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_repository_mysql.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/despesas/recibos_repository_mysql.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/aplicador_fabrica.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/logica/safra_cafe.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/notas/compras_repository.dart';
import 'package:caderno_fazenda/notas/painel/servidor_compras.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_balanca.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_colheita.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_correcoes.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_equipe.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_estoque.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_folha.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_gastos.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_guardado.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_parametros.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_perfil.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_pessoas.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_preco.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/acoes/em_espera.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_upload_csv.dart';
import 'package:caderno_fazenda/painel_web/app_instalavel.dart';
import 'package:caderno_fazenda/painel_web/arquivos_dos_gastos.dart';
import 'package:caderno_fazenda/painel_web/ativos_painel.dart';
import 'package:caderno_fazenda/painel_web/carregador_colheita.dart';
import 'package:caderno_fazenda/painel_web/carregador_gastos.dart';
import 'package:caderno_fazenda/painel_web/carregador_telas.dart';
import 'package:caderno_fazenda/painel_web/moldura_painel.dart'
    show ContextoMenu;
import 'package:caderno_fazenda/painel_web/paginas_entrada.dart';
import 'package:caderno_fazenda/painel_web/paginas_painel.dart';
import 'package:caderno_fazenda/painel_web/protecao_pedidos.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/aprovar_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/folha_do_recibo.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart'
    show linkDosRecibos;
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/aplicacao_service.dart';
import 'package:caderno_fazenda/services/dose_informada.dart';
import 'package:caderno_fazenda/services/manutencao_service.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/parametros_repository.dart';
import 'package:caderno_fazenda/services/parametros_repository_mysql.dart';
import 'package:caderno_fazenda/services/talhao_service.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/servicos/consulta_servicos.dart';
import 'package:caderno_fazenda/util/um_por_vez.dart';

class _FormularioGrandeDemais implements Exception {
  const _FormularioGrandeDemais();
}

/// Servidor do painel (sem dependências externas), no computador do
/// escritório ou na internet atrás do Caddy.
///
/// As telas são abertas ao mesmo tempo por quem pedir; o que grava passa por
/// uma fila só ([_gravacoes]), porque quase toda gravação confere algo antes.
class ServidorPainel {
  /// Limite máximo para formulários `application/x-www-form-urlencoded` (256 KB).
  static const int tamanhoMaximoFormulario = 256 * 1024;

  /// Quanto tempo quem manda um formulário tem para terminar de mandar.
  static const tempoParaReceber = Duration(minutes: 1);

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
  late final RecibosRepository _recibos;
  late final AcoesGastos _acoesGastos;
  late final ArquivosDosGastos _arquivosDosGastos;
  late final ColheitaService _colheita;
  late final AcoesBalanca _acoesBalanca;
  late final AcoesColheita _acoesColheita;
  late final ParametrosRepository _parametrosRepo;
  late final AcoesParametros _acoesParametros;
  late final AcoesEstoque _acoesEstoque;
  late final AcoesPreco _acoesPreco;
  late final AcoesCorrecoes _acoesCorrecoes;
  late final AcoesEquipe _acoesEquipe;
  late final AcoesPessoas _acoesPessoas;
  late final AcoesPerfil _acoesPerfil;
  late final AcoesFolha _acoesFolha;
  late final GuardadoNoComputador? _guardado;
  late final AcoesGuardado? _acoesGuardado;
  late final CampoRepository _campoRepo;
  late final FotosCampoRepository _fotosCampo;
  late final Autenticacao _autenticacaoCampo;
  late final AprovacaoService _aprovacaoCampo;
  late final ServidorCampo _servidorCampo;
  late final CarregadorDeTelas _telas;
  final _gravacoes = UmPorVez();
  final RegistroCopias _copias;

  /// Abre uma conexão só para a cópia dos dados: ela lê o banco inteiro e não
  /// pode segurar a conexão das telas. Sem ela, usa a das telas.
  final Future<ConexaoMysql> Function()? abrirConexaoDaCopia;
  HttpServer? _servidor;

  /// Endereços públicos do site (ex.: `fazenda.duckdns.org`). Com algum,
  /// o painel está **online**: pede a senha de administrador, o cookie só
  /// viaja no HTTPS e as telas viram app instalável.
  final Set<String> dominios;

  /// APK assinado deste site, para o `/.well-known/assetlinks.json`.
  final ConfiguracaoApk? apk;

  bool _temAdministradorCadastrado = false;

  /// `true` quando o painel está na internet (veja [dominios]).
  bool get online => dominios.isNotEmpty;

  /// `true` quando o painel exige senha de administrador agora: sempre online,
  /// ou no computador quando está conectado ao MySQL e já existe pelo menos um
  /// administrador ativo. Depois de achar o primeiro, não consulta mais o
  /// banco a cada pedido.
  Future<bool> pedeSenha() async {
    if (online) {
      return true;
    }
    if (!statusBanco.conectadoAoBanco) {
      return false;
    }
    if (_temAdministradorCadastrado) {
      return true;
    }
    return _temAdministradorCadastrado = (await _administradores()).isNotEmpty;
  }

  /// A senha do painel em palavras, para o recado do terminal.
  Future<String> situacaoDaSenha() async {
    if (!online && !statusBanco.conectadoAoBanco) {
      return 'desligada, sem banco de dados';
    }
    try {
      return await pedeSenha()
          ? 'ligada'
          : 'desligada até existir um administrador';
    } on Exception {
      return 'ligada assim que o banco responder';
    }
  }

  /// Nome do administrador que é o dono (`SYSTEMAGRO_DONO`). Só ele cuida
  /// dos administradores e vê a folha (e só online).
  final String? dono;

  /// Sem [compras], as compras ficam em memória (testes e demonstração).
  /// Opcionalmente recebe [campo] e [chaveSessaoCampo] para compartilhar o
  /// registro pelo celular (`/campo/`) no mesmo servidor.
  /// Sem [despesas] e [recibos], usa MySQL quando `statusBanco.conexao != null`
  /// e memória nos demais casos.
  ///
  /// [folha] é o banco da folha de pagamento: só é usado online e só pelo
  /// [dono]. Sem ele, a aba Folha explica [motivoFolhaDesligada].
  ServidorPainel(
    this.statusBanco, {
    ParametrosOperacionais? parametros,
    ParametrosRepository? parametrosRepo,
    ComprasRepository? compras,
    DespesasRepository? despesas,
    RecibosRepository? recibos,
    CampoRepository? campo,
    FotosCampoRepository? fotosCampo,
    String? chaveSessaoCampo,
    AgenteAjuda? agenteAjuda,
    Set<String> dominios = const {},
    this.apk,
    String? dono,
    FolhaRepository? folha,
    String? motivoFolhaDesligada,
    PastasGuardadas? pastasGuardadas,
    RegistroCopias? copias,
    this.abrirConexaoDaCopia,
  }) : dono = (dono?.trim().isEmpty ?? true) ? null : dono!.trim(),
       dominios = {for (final d in dominios) d.trim().toLowerCase()},
       _copias =
           copias ??
           (statusBanco.conexao == null
               ? RegistroCopiasMemoria()
               : RegistroCopiasMysql(statusBanco.conexao!)),
       _parametros = parametros ?? parametrosPadraoFazenda(),
       _compras = ServidorCompras(
         compras ?? ComprasRepositoryMemoria(),
         ajustarPagina: dominios.isEmpty ? null : comAppInstalavel,
       ),
       _agenteAjuda = agenteAjuda ?? AgenteAjuda.semChave() {
    final conexao = statusBanco.conexao;
    final gastos = DespesasService(
      despesas ??
          (conexao == null
              ? DespesasRepositoryMemoria()
              : DespesasRepositoryMysql(conexao)),
      agora: _agoraBrasilia,
    );
    _recibos =
        recibos ??
        (conexao == null
            ? RecibosRepositoryMemoria()
            : RecibosRepositoryMysql(conexao));
    final envios = EnviosEmEspera();
    _acoesGastos = AcoesGastos(gastos, _recibos, envios, _repos.auditoria);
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
    _acoesEstoque = AcoesEstoque(_repos, agora: _agoraBrasilia);
    _acoesPreco = AcoesPreco(_repos);
    _campoRepo =
        campo ??
        (conexao == null
            ? CampoRepositoryMemoria()
            : CampoRepositoryMysql(conexao));
    _fotosCampo =
        fotosCampo ??
        (conexao == null
            ? FotosCampoRepositoryMemoria(_campoRepo)
            : FotosCampoRepositoryMysql(conexao));
    _colheita = ColheitaService(_repos, gastos: ColheitaNosGastos(gastos));
    final balanca = BalancaService(_repos);
    final arquivosDaBalanca = EmEspera<ArquivoParaConferir>(maximo: 5);
    _acoesBalanca = AcoesBalanca(balanca, _repos.auditoria, arquivosDaBalanca);
    _acoesColheita = AcoesColheita(
      _colheita,
      _repos,
      _campoRepo,
      _acoesBalanca,
    );
    _arquivosDosGastos = ArquivosDosGastos(
      gastos,
      _recibos,
      _repos.pessoas,
      _colheita,
    );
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
    _acoesPessoas = AcoesPessoas(
      _repos,
      _campoRepo,
      _autenticacaoCampo,
      agora: _agoraBrasilia,
    );
    _acoesFolha = AcoesFolha(
      online ? folha : null,
      motivoDesligada: motivoFolhaDesligada,
    );
    _acoesPerfil = AcoesPerfil(_repos, _acoesFolha, agora: _agoraBrasilia);
    final guardado =
        !online && statusBanco.conectadoAoBanco && pastasGuardadas != null
        ? GuardadoNoComputador(
            pastas: pastasGuardadas,
            gravadorDespesas: gastos.gravador,
            compras: _compras.compras,
            aoGravarNotas: _compras.limparCache,
            agora: _agoraBrasilia,
          )
        : null;
    _guardado = guardado;
    _acoesGuardado = guardado == null ? null : AcoesGuardado(guardado);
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
      fotos: _fotosCampo,
      agenteAjuda: _agenteAjuda,
      cookieSeguro: online,
      ajustarPagina: online ? comAppInstalavel : null,
      loginDoAdministrador: (online || statusBanco.conectadoAoBanco)
          ? '/entrar'
          : '/',
    );
    _telas = CarregadorDeTelas(
      statusBanco: statusBanco,
      parametros: () => this.parametros,
      campo: _campoRepo,
      fotosCampo: _fotosCampo,
      aprovacao: _aprovacaoCampo,
      colheita: CarregadorColheita(
        _repos,
        _colheita,
        balanca,
        arquivosDaBalanca,
      ),
      gastos: CarregadorGastos(gastos, _recibos, envios),
      acoesCorrecoes: _acoesCorrecoes,
      acoesFolha: _acoesFolha,
      copias: _copias,
      guardado: _guardado,
      online: online,
      dono: this.dono,
      ajudaAtiva: _agenteAjuda.ativo,
      agora: _agoraBrasilia,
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
    servidor.listen((req) => unawaited(_atender(req)));
  }

  /// Encerra o servidor HTTP.
  Future<void> fechar() async {
    await _servidor?.close(force: true);
    _servidor = null;
  }

  Future<void> _atender(HttpRequest req) async {
    try {
      await _tratarRequisicao(req);
    } catch (erro, pilha) {
      // Um pedido que deu errado fora das telas não pode derrubar o painel.
      RegistroErros.registrar('painel ${req.uri.path}', erro, pilha);
      try {
        req.response.statusCode = HttpStatus.internalServerError;
        await req.response.close();
      } catch (_) {
        // A resposta já tinha começado ou a conexão caiu.
      }
    }
  }

  /// Escutando só no próprio computador (o normal): aí o painel também
  /// recusa endereço que não seja 127.0.0.1/localhost.
  bool _soLocal = true;

  Future<void> _tratarRequisicao(HttpRequest req) async {
    final caminho = req.uri.path;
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
      await _enviarAviso(
        req,
        status: HttpStatus.forbidden,
        titulo: 'Pedido recusado',
        texto: 'O sistema só aceita o que é feito nas próprias telas.',
      );
      return;
    }
    if (online && await tentarServirAppInstalavel(req, apk: apk)) {
      return;
    }
    if (await tentarServirAtivo(req, caminho)) {
      return;
    }
    if (caminho == '/campo' || caminho.startsWith('/campo/')) {
      await _servidorCampo.atender(req, prefixo: '/campo');
      return;
    }
    final bool exigeSenha;
    try {
      exigeSenha = await pedeSenha();
    } catch (erro, pilha) {
      RegistroErros.registrar('painel conferir acesso $caminho', erro, pilha);
      await req.drain<void>().catchError((_) {});
      await _enviarSemBanco(req);
      return;
    }
    UsuarioCampo? admin;
    if (exigeSenha) {
      admin = await _conferirAcesso(req);
      if (admin == null) {
        return;
      }
    } else if (caminho == '/entrar' || caminho == '/sair') {
      // Sem senha ativa (ex.: banco sem administrador ainda), o link
      // "Administrador" de /campo/ cai direto no painel.
      await req.drain<void>().catchError((_) {});
      await _irPara(req, '/');
      return;
    }
    if (caminho == '/compras' || caminho.startsWith('/compras/')) {
      await _compras.atender(
        req,
        prefixo: '/compras',
        menu: () => _menu(admin),
      );
      return;
    }
    if (caminho == '/api/ajuda' && req.method == 'POST') {
      await _tratarAjudaJson(req);
      return;
    }
    try {
      if (req.method == 'POST') {
        await _receber(req, admin);
      } else {
        await _mostrar(req, admin);
      }
    } catch (erro, pilha) {
      // O detalhe vai para logs/erros.log; a tela não mostra texto do erro
      // (pode ter dado digitado pelo usuário ou detalhe do banco).
      RegistroErros.registrar('painel ${req.method} $caminho', erro, pilha);
      final semBanco =
          erro is PersistenciaException && falhaDeConexaoComBanco(erro);
      await _enviarAviso(
        req,
        status: semBanco
            ? HttpStatus.serviceUnavailable
            : HttpStatus.internalServerError,
        titulo: semBanco
            ? 'O sistema está sem conexão com o banco'
            : 'Não deu para abrir esta tela',
        texto: semBanco
            ? 'O que já estava guardado continua lá. Espere um minuto e tente '
                  'de novo; se continuar, avise quem cuida do sistema.'
            : 'O problema ficou anotado. Tente de novo; se continuar, avise '
                  'quem cuida do sistema.',
        link: (href: '/', texto: 'Voltar ao início'),
      );
    }
  }

  /// Os pedidos que só mostram: as telas e as planilhas para baixar.
  Future<void> _mostrar(HttpRequest req, UsuarioCampo? admin) async {
    final q = req.uri.queryParameters;
    switch (req.uri.path) {
      case '/':
        if (q['aba'] == 'guardado' && _guardado == null) {
          await _enviarNaoExiste(req);
          return;
        }
        await _enviarHtml(
          req,
          renderizarPaginaPainel(
            await _telas.carregar(
              _abaValida(q['aba']),
              q,
              logado: admin,
              sessao: _cookieSessao(req),
            ),
          ),
        );
      case '/aprovacoes':
        await _redirecionar(req, aba: 'aprovacoes');
      case '/aprovacoes/foto':
        await _mostrarFotoDoCampo(req);
      case '/api/ajuda/info':
        await _enviarJson(req, {
          'ativo': _agenteAjuda.ativo,
          'perfil': PerfilAjuda.administrador.codigo,
          'faq': [
            for (final f in PerfilAjuda.administrador.faqOffline) f.toJson(),
          ],
        });
      case '/estoque/contagem':
        await _enviarJson(
          req,
          await _acoesEstoque.previa(req.uri.queryParametersAll),
        );
      case '/exportar/servicos.csv':
        await _enviarArquivo(
          req,
          nome: 'servicos.csv',
          tipo: ContentType('text', 'csv', charset: 'utf-8'),
          bytes: utf8.encode(await _planilhaDeServicos(q)),
        );
      case '/exportar/colheita.csv':
        await _enviarArquivo(
          req,
          nome: 'colheita.csv',
          tipo: ContentType('text', 'csv', charset: 'utf-8'),
          bytes: utf8.encode(await _planilhaDaColheita(q)),
        );
      case '/colheita/recibo':
        await _mostrarRecibosDaColheita(req, admin);
      case '/gastos/recibo':
        await _mostrarFotoDoRecibo(req);
      case '/equipe/atestado':
        await _mostrarAtestado(req);
      case final caminho when caminho.startsWith('/exportar/'):
        final arquivo = await _arquivosDosGastos.montar(caminho, q);
        if (arquivo == null) {
          await _enviarNaoExiste(req);
          return;
        }
        await _enviarArquivo(
          req,
          nome: arquivo.nome,
          tipo: arquivo.tipo,
          bytes: arquivo.bytes,
          // O PDF abre na tela, com o botão de imprimir e o de guardar.
          baixar: arquivo.tipo.mimeType != 'application/pdf',
        );
      default:
        await _enviarNaoExiste(req);
    }
  }

  Future<String> _planilhaDeServicos(Map<String, String> q) async {
    final servicos = await ConsultaServicos.dosRepositorios(_repos)
        .listar(lerFiltroServicos(q, hoje: _agoraBrasilia()));
    return gerarCsvServicos(
      servicos: servicos,
      talhoesPorId: {
        for (final t in await _repos.talhoes.listarTodos())
          if (t.id != null) t.id!: t,
      },
      pessoasPorId: {
        for (final p in await _repos.pessoas.listar())
          if (p.id != null) p.id!: p,
      },
    );
  }

  Future<String> _planilhaDaColheita(Map<String, String> q) async {
    final anos = await _repos.colheita.anos();
    final linhas = await _repos.colheita.linhas(
      lerFiltroColheita(
        q,
        anoPadrao: anos.firstOrNull ?? _agoraBrasilia().year,
      ),
    );
    final pagamentos = await _repos.colheita.pagamentos(
      limite: await _repos.colheita.contarPagamentos(),
    );
    return gerarCsvColheita(
      linhas,
      talhoes: {
        for (final t in await _repos.talhoes.listarTodos())
          t.id!: '${t.area.nome} / ${t.nome}',
      },
      pessoas: {for (final p in await _repos.pessoas.listar()) p.id!: p.nome},
      pagoEm: {for (final p in pagamentos) p.id!: p.data},
    );
  }

  Future<void> _mostrarRecibosDaColheita(
    HttpRequest req,
    UsuarioCampo? admin,
  ) async {
    final q = req.uri.queryParameters;
    final recibos = await _colheita.recibos({
      for (final id in (q['id'] ?? '').split(',')) ?int.tryParse(id),
    });
    if (recibos.isEmpty) {
      await _enviarNaoExiste(req);
      return;
    }
    await _enviarHtml(
      req,
      renderizarRecibos(
        recibos,
        talhoes: {for (final t in await _repos.talhoes.listarTodos()) t.id!: t},
        menu: await _menu(admin),
        fazenda: parametros.nomeFazenda,
        acabouDeFechar: q['novo'] == '1',
      ),
    );
  }

  /// A foto de uma anotação do celular, aberta no próprio navegador.
  Future<void> _mostrarFotoDoCampo(HttpRequest req) async {
    final id = int.tryParse(req.uri.queryParameters['id'] ?? '');
    final imagem = id == null ? null : await _fotosCampo.imagem(id);
    if (imagem == null) {
      await _enviarNaoExiste(req);
      return;
    }
    final formato = formatoDaFoto(imagem)!;
    await _enviarArquivo(
      req,
      nome: 'foto-$id.${formato.extensao}',
      tipo: ContentType.parse(formato.mime),
      bytes: imagem,
      baixar: false,
    );
  }

  /// A foto (ou o PDF) do recibo de um gasto, aberta no próprio navegador.
  Future<void> _mostrarFotoDoRecibo(HttpRequest req) async {
    final id = int.tryParse(req.uri.queryParameters['id'] ?? '');
    final recibo = id == null ? null : await _recibos.comId(id);
    final foto = recibo == null ? null : await _recibos.conteudo(recibo);
    if (recibo == null || foto == null) {
      await _enviarNaoExiste(req);
      return;
    }
    await _enviarArquivo(
      req,
      nome: 'recibo-${recibo.id}.${recibo.formato.extensao}',
      tipo: ContentType.parse(recibo.formato.mime),
      bytes: foto,
      baixar: false,
    );
  }

  /// A foto (ou o PDF) de um atestado, aberta no próprio navegador.
  Future<void> _mostrarAtestado(HttpRequest req) async {
    final id = int.tryParse(req.uri.queryParameters['id'] ?? '');
    final atestado = id == null ? null : await _repos.atestados.buscarPorId(id);
    final formato = atestado?.papel;
    final papel = formato == null
        ? null
        : await _repos.atestados.papel(atestado!);
    if (formato == null || papel == null) {
      await _enviarNaoExiste(req);
      return;
    }
    await _enviarArquivo(
      req,
      nome: 'atestado-$id.${formato.extensao}',
      tipo: ContentType.parse(formato.mime),
      bytes: papel,
      baixar: false,
    );
  }

  /// O que o menu mostra nas telas que não passam por [CarregadorDeTelas].
  Future<ContextoMenu> _menu(UsuarioCampo? admin) async => (
    usuarioLogado: admin?.nome,
    pendentesCampo: await _telas.pendentesDoCampo(),
    mostrarFolha: online && ehDonoDaFazenda(admin, dono),
  );

  /// Os pedidos que gravam. O que a pessoa mandou é lido antes de entrar na
  /// fila, para uma internet lenta não segurar quem já terminou de mandar.
  Future<void> _receber(HttpRequest req, UsuarioCampo? admin) async {
    switch (req.uri.path) {
      case final caminho when caminho.startsWith(_acaoDosGastos):
        await _receberGastos(req, admin);
      case '${_acaoDaColheita}balanca-previa':
        await _receberBalanca(req);
      case '${_acaoDaEquipe}atestado':
        await _receberAtestado(req, admin);
      case '/acao/folha/importar-previa':
        await _tratarUploadFolha(req, admin);
      case '/acao/copia':
        await req.drain<void>().timeout(tempoParaReceber);
        await _baixarCopia(req, admin);
      case '/acao/guardado/mandar' || '/acao/guardado/guardar-arquivos'
          when _guardado == null:
        await req.drain<void>().catchError((_) {});
        await _enviarNaoExiste(req);
      default:
        final Map<String, List<String>> formulario;
        try {
          formulario = await _lerFormulario(req);
        } on _FormularioGrandeDemais {
          await _enviarTextoGrandeDemais(req);
          return;
        }
        final deAprovacoes = formulario['voltar']?.firstOrNull == 'aprovacoes';
        final tratar = switch (req.uri.path) {
          final p when p.startsWith(_acaoDaColheita) => _tratarColheita,
          final p when p.startsWith(_acaoDaEquipe) && !deAprovacoes =>
            _tratarEquipe,
          _ => _tratarPost,
        };
        await _gravacoes.fazer(() => tratar(req, formulario, admin));
    }
  }

  static const _acaoDosGastos = '/acao/gastos/';

  /// O que a tela Gastos grava. Com foto ou extrato, o envio chega em partes.
  Future<void> _receberGastos(HttpRequest req, UsuarioCampo? admin) async {
    final acao = req.uri.path.substring(_acaoDosGastos.length);
    final FormularioEnviado envio;
    try {
      envio = req.headers.contentType?.mimeType == 'multipart/form-data'
          ? await _acoesGastos.lerArquivos(req, acao)
          : (campos: await _lerFormulario(req), arquivos: const []);
    } on _FormularioGrandeDemais {
      await _enviarTextoGrandeDemais(req);
      return;
    } on FormatException catch (erro) {
      await _irPara(
        req,
        AcoesGastos.semOEnvio(acao, req.uri.queryParameters, erro.message),
      );
      return;
    }
    await _irPara(
      req,
      await _gravacoes.fazer(
        () => _acoesGastos.responder(
          acao,
          envio,
          por: admin?.nome ?? 'painel do escritório',
        ),
      ),
    );
  }

  /// Lê o arquivo da balança e abre a tela de conferir. Ainda não grava nada.
  Future<void> _receberBalanca(HttpRequest req) async {
    try {
      final senha = await _acoesBalanca.receber(req);
      await _redirecionar(
        req,
        aba: 'colheita',
        extra: {'ver': 'balanca', 'previa': senha},
      );
    } on FormatException catch (erro) {
      await _redirecionar(
        req,
        aba: 'colheita',
        erro: erro.message,
        extra: const {'ver': 'balanca'},
      );
    }
  }

  /// O atestado chega em partes, por causa da foto do papel.
  Future<void> _receberAtestado(HttpRequest req, UsuarioCampo? admin) async {
    final FormularioEnviado envio;
    try {
      envio = await _acoesPerfil.lerAtestado(req);
    } on FormatException catch (erro) {
      await _irParaEquipe(
        req,
        AcoesPerfil.lugarDe(req.uri.queryParametersAll),
        erro: erro.message,
      );
      return;
    }
    await _gravacoes.fazer(
      () => _gravarEquipe(
        req,
        () => _acoesPerfil.guardarAtestado(envio, _quemMandou(req, admin)),
        aoDarErrado: AcoesPerfil.lugarDe(envio.campos),
        // O navegador não devolve o arquivo para o campo.
        dica: envio.arquivos.isEmpty ? null : 'Escolha a foto de novo.',
      ),
    );
  }

  /// Monta o arquivo com tudo o que está no banco e manda para baixar.
  Future<void> _baixarCopia(HttpRequest req, UsuarioCampo? admin) async {
    final principal = statusBanco.conexao;
    if (principal == null) {
      await _redirecionar(
        req,
        aba: 'copia',
        erro:
            'O sistema está aberto sem o banco de dados: não há o que copiar.',
      );
      return;
    }
    final CopiaPronta copia;
    ConexaoMysql? propria;
    try {
      propria = await abrirConexaoDaCopia?.call();
      copia = await copiarBanco(propria ?? principal, agora: _agoraBrasilia());
      await _copias.anotar((
        feitaEm: copia.feitaEm,
        feitaPor: admin?.nome,
        linhas: copia.linhas,
      ));
      _repos.auditoria.registrar(
        tabela: 'copia_dados',
        chaveRegistro: copia.nome,
        acao: 'COPIA',
        resumo: 'Cópia dos dados baixada (${copia.linhas} linhas)',
        origem: admin?.nome ?? 'painel do escritório',
      );
    } catch (erro, pilha) {
      RegistroErros.registrar('painel cópia dos dados', erro, pilha);
      await _redirecionar(
        req,
        aba: 'copia',
        erro: 'Não deu para montar a cópia agora. Tente de novo daqui a pouco.',
      );
      return;
    } finally {
      await propria?.fechar();
    }
    await _enviarArquivo(
      req,
      nome: copia.nome,
      tipo: ContentType('application', 'zip'),
      bytes: copia.zip,
    );
  }

  static const _acaoDaColheita = '/acao/colheita/';

  Future<void> _tratarColheita(
    HttpRequest req,
    Map<String, List<String>> form,
    UsuarioCampo? admin,
  ) async {
    final acao = req.uri.path.substring(_acaoDaColheita.length);
    final parte = _acoesColheita.aoDarErrado(acao, form);
    Future<void> voltar(String erro, {String? conferir}) => _redirecionar(
      req,
      aba: 'colheita',
      erro: erro,
      extra: {...parte, 'conferir': ?conferir},
    );
    try {
      final depois = await _acoesColheita.fazer(
        acao,
        form,
        por: admin?.nome ?? 'painel do escritório',
        criadoPor: admin?.id,
      );
      if (depois == null) {
        await _redirecionar(req, aba: 'colheita');
        return;
      }
      if (depois.recibos.isNotEmpty) {
        await _irPara(req, '${linkDosRecibos(depois.recibos)}&novo=1');
        return;
      }
      await _redirecionar(
        req,
        aba: 'colheita',
        ok: depois.ok,
        extra: depois.lugar,
      );
    } on ValorForaDoComumException catch (erro) {
      await voltar(
        '${comPonto(erro.frase)} Se está certo, marque "Conferi" e salve de '
        'novo.',
        conferir: acao == 'adiantar' ? 'adiantamento' : '1',
      );
    } on DadoInvalidoException catch (erro) {
      await voltar(comPonto(erro.frase));
    } on SystemAgroException catch (erro) {
      await voltar(fraseNaTela(erro));
    } on FormatException catch (erro) {
      await voltar(erro.message);
    }
  }

  static const _acaoDaEquipe = '/acao/equipe/';

  QuemMandou _quemMandou(HttpRequest req, UsuarioCampo? admin) =>
      (admin: admin, origem: _origemDoPedido(req));

  Future<void> _irParaEquipe(
    HttpRequest req,
    Map<String, String> lugar, {
    String? ok,
    String? erro,
  }) => _redirecionar(
    req,
    aba: 'equipe',
    ok: ok,
    erro: erro,
    extra: lugar,
    comFiltros: false,
  );

  /// Grava e volta para onde a ação disser, ou para [aoDarErrado]. A [dica] vai
  /// depois do que deu errado.
  Future<void> _gravarEquipe(
    HttpRequest req,
    Future<DepoisDaPessoa> Function() gravar, {
    required Map<String, String> aoDarErrado,
    String? dica,
  }) async {
    Future<void> recusar(String erro, {bool conferir = false}) => _irParaEquipe(
      req,
      {...aoDarErrado, if (conferir) 'conferir': '1'},
      erro: [erro, ?dica].join(' '),
    );
    try {
      final depois = await gravar();
      await _irParaEquipe(req, depois.lugar, ok: depois.ok);
    } on ValorForaDoComumException catch (erro) {
      await recusar(
        '${comPonto(erro.frase)} Se está certo, marque "Conferi" e salve de '
        'novo.',
        conferir: true,
      );
    } on DadoInvalidoException catch (erro) {
      await recusar(comPonto(erro.frase));
    } on SystemAgroException catch (erro) {
      await recusar(fraseNaTela(erro));
    } on FormatException catch (erro) {
      await recusar(erro.message);
    }
  }

  /// O que a tela Equipe grava sobre as pessoas. O login e a senha ficam em
  /// [_tratarPost].
  Future<void> _tratarEquipe(
    HttpRequest req,
    Map<String, List<String>> form,
    UsuarioCampo? admin,
  ) async {
    final quem = _quemMandou(req, admin);
    const pessoas = {'ver': 'pessoas'};
    const temporarios = {'ver': 'temporarios'};
    final (gravar, aoDarErrado) = switch (req.uri.path.substring(
      _acaoDaEquipe.length,
    )) {
      'nova-pessoa' => (_acoesPessoas.cadastrar, pessoas),
      'mudar-pessoa' => (
        _acoesPessoas.mudar,
        {...pessoas, 'pessoa_id': ?_campoOpcional(form, 'pessoa_id')},
      ),
      'alternar-pessoa' => (_acoesPessoas.alternar, pessoas),
      'marcadas' => (_acoesPessoas.comAsMarcadas, pessoas),
      'dar-acesso' => (
        _acoesPessoas.darAcesso,
        {...pessoas, 'dar': AcoesPessoas.quemVaiGanharPin(form)},
      ),
      'chegada' => (_acoesPessoas.chegaram, temporarios),
      'saida' => (_acoesPessoas.sairam, temporarios),
      'voltou' => (_acoesPessoas.voltou, temporarios),
      'dias' => (
        _acoesPerfil.marcarODia,
        {'ver': 'dias', 'dia': ?_campoOpcional(form, 'dia')},
      ),
      'marcar-dias' => (_acoesPerfil.marcarDias, AcoesPerfil.lugarDe(form)),
      'tirar-atestado' => (
        _acoesPerfil.tirarAtestado,
        AcoesPerfil.lugarDe(form),
      ),
      'salario' => (
        _acoesPerfil.salvarSalario,
        AcoesPerfil.lugarDe(form, parte: 'salario'),
      ),
      'tirar-salario' => (
        _acoesPerfil.tirarSalario,
        AcoesPerfil.lugarDe(form, parte: 'salario'),
      ),
      _ => (null, pessoas),
    };
    if (gravar == null) {
      await _tratarPost(req, form, admin);
      return;
    }
    await _gravarEquipe(req, () {
      if (aoDarErrado['parte'] == 'salario') {
        final problema = _problemaParaMexerNaFolha(admin, _cookieSessao(req));
        if (problema != null) {
          throw FormatException(problema);
        }
      }
      return gravar(form, quem);
    }, aoDarErrado: aoDarErrado);
  }

  Future<void> _tratarPost(
    HttpRequest req,
    Map<String, List<String>> form,
    UsuarioCampo? admin,
  ) async {
    final caminho = req.uri.path;
    // Quem fez, para o log de segurança: online é o administrador logado.
    final por = admin?.nome ?? 'painel do escritório';
    // Para onde voltar se não der certo: a tela e a parte dela onde estava o
    // formulário.
    var abaDestino = 'inicio';
    var parte = const <String, String>{};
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
          parte = {
            'tipo': ?_campoOpcional(form, 'tipo'),
            'id': ?_campoOpcional(form, 'id'),
          };
          final r = await _acoesCorrecoes.prepararPrevia(form);
          await _redirecionar(
            req,
            aba: 'correcoes',
            ok: r.aviso,
            extra: {...parte, 'previa': ?r.token},
          );

        case '/acao/correcoes/confirmar':
          abaDestino = 'correcoes';
          final token = _campoOpcional(form, 'token');
          final previa = _acoesCorrecoes.buscarPrevia(token);
          parte = {'tipo': ?previa?.tipo.codigo, 'previa': ?token};
          final ok = await _acoesCorrecoes.confirmarPrevia(form, por: por);
          await _redirecionar(
            req,
            aba: 'correcoes',
            ok: ok,
            extra: {'tipo': ?previa?.tipo.codigo},
          );

        case '/acao/correcoes/excluir':
          abaDestino = 'correcoes';
          parte = {'tipo': ?_campoOpcional(form, 'tipo')};
          final ok = await _acoesCorrecoes.excluir(form, por: por);
          await _redirecionar(req, aba: 'correcoes', ok: ok, extra: parte);

        // Em Aprovações dá para cadastrar quem falta sem sair da tela.
        case '/acao/equipe/nova-pessoa':
          abaDestino = 'aprovacoes';
          final depois = await _acoesPessoas.cadastrar(
            form,
            _quemMandou(req, admin),
            rapido: true,
          );
          await _redirecionar(req, aba: 'aprovacoes', ok: depois.ok);

        case '/acao/equipe/alternar-trabalhador':
          abaDestino = 'equipe';
          parte = const {'ver': 'celular'};
          final ok = await _acoesEquipe.alternarTrabalhador(
            form,
            admin: admin,
            origem: _origemDoPedido(req),
          );
          await _redirecionar(req, aba: 'equipe', ok: ok, extra: parte);

        case '/acao/equipe/minha-senha':
          abaDestino = 'equipe';
          parte = const {'ver': 'senha'};
          if (admin == null) {
            throw const FormatException(
              'A senha só se troca depois de entrar com ela.',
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
          await _redirecionar(
            req,
            aba: 'equipe',
            ok: resultado.mensagem,
            extra: parte,
          );

        case '/acao/equipe/novo-administrador':
        case '/acao/equipe/senha-administrador':
        case '/acao/equipe/alternar-administrador':
          abaDestino = 'equipe';
          parte = const {'ver': 'administradores'};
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
          await _redirecionar(req, aba: 'equipe', ok: ok, extra: parte);

        case '/acao/folha/abrir' || '/acao/folha/fechar':
          // O salário do perfil abre com a mesma senha, e volta para lá.
          final doPerfil = form.containsKey('pessoa_id');
          final abrir = caminho == '/acao/folha/abrir';
          abaDestino = doPerfil ? 'equipe' : 'folha';
          parte = doPerfil
              ? AcoesPerfil.lugarDe(form, parte: 'salario')
              : const {};
          if (abrir) {
            await _abrirFolha(req, form, admin);
          } else {
            _acoesFolha.fechar(_cookieSessao(req));
          }
          await _redirecionar(
            req,
            aba: abaDestino,
            ok: abrir ? null : 'Folha fechada.',
            extra: abrir || !doPerfil ? parte : AcoesPerfil.lugarDe(form),
          );

        case '/acao/folha/importar-confirmar':
          abaDestino = 'folha';
          parte = const {'ver': 'planilha'};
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
          await _redirecionar(req, aba: 'folha', ok: ok, extra: parte);

        case '/acao/exemplo':
          if (online || statusBanco.conectadoAoBanco) {
            throw FormatException(
              online
                  ? 'Online não se carregam dados de exemplo: iriam para o banco '
                        'da fazenda.'
                  : 'Com o banco de dados ligado não se carregam dados de '
                        'exemplo: iriam para o banco da fazenda.',
            );
          }
          await garantirDadosExemplo(_repos);
          await _garantirUsuariosExemploCampo();
          await _redirecionar(
            req,
            aba: 'inicio',
            ok: 'Dados de exemplo carregados.',
          );

        case '/acao/guardado/mandar':
          abaDestino = 'guardado';
          final r = await _acoesGuardado!.mandar(form, por: por);
          await _redirecionar(req, aba: 'guardado', ok: r.ok, erro: r.erro);

        case '/acao/guardado/guardar-arquivos':
          abaDestino = 'guardado';
          final r = await _acoesGuardado!.guardarArquivos();
          await _redirecionar(req, aba: 'guardado', ok: r.ok, erro: r.erro);

        case '/acao/aprovar-campo':
          abaDestino = 'aprovacoes';
          final mensagem = await _acaoAprovarCampo(form, admin);
          await _redirecionar(req, aba: 'aprovacoes', ok: mensagem);

        case '/acao/recusar-campo':
          abaDestino = 'aprovacoes';
          final mensagem = await _acaoRecusarCampo(form, admin);
          await _redirecionar(req, aba: 'aprovacoes', ok: mensagem);

        case '/acao/cadastro-trabalhador':
          abaDestino = 'equipe';
          parte = const {'ver': 'celular'};
          final depois = await _acoesPessoas.novoTrabalhador(
            form,
            _quemMandou(req, admin),
          );
          await _redirecionar(req, aba: 'equipe', ok: depois.ok, extra: parte);

        case '/acao/trocar-pin-trabalhador':
          abaDestino = 'equipe';
          parte = const {'ver': 'celular'};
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
            resumo: 'PIN de ${alvo.nome} trocado',
            origem: por,
          );
          await _redirecionar(
            req,
            aba: 'equipe',
            ok: 'PIN de "${alvo.nome}" trocado. O antigo parou de valer.',
            extra: parte,
          );

        case '/acao/aplicar':
          abaDestino = 'aplicar';
          final salva = await _acaoRegistrarAplicacao(form, por: por);
          await _redirecionar(
            req,
            aba: 'historico',
            ok: 'Aplicação #${salva.id} salva.',
            extra: {'safra': safraDeCafe(salva.data)},
          );

        case '/acao/entrada-estoque':
          abaDestino = 'estoque';
          final mensagem = await _acaoEntradaEstoque(form);
          await _redirecionar(req, aba: 'estoque', ok: mensagem);

        case '/acao/contar-estoque':
          abaDestino = 'estoque';
          parte = _contandoNoGalpao(form);
          final mensagem = await _acoesEstoque.contar(form, por: por);
          await _redirecionar(req, aba: 'estoque', ok: mensagem);

        case '/acao/desfazer-contagem':
          abaDestino = 'estoque';
          parte = _contandoNoGalpao(form);
          final mensagem = await _acoesEstoque.desfazer(form, por: por);
          await _redirecionar(req, aba: 'estoque', ok: mensagem, extra: parte);

        case '/acao/precos':
          abaDestino = 'preco';
          final mensagem = await _acoesPreco.salvar(form, por: por);
          await _redirecionar(req, aba: 'preco', ok: mensagem);

        case '/acao/informar-dose':
          abaDestino = 'historico';
          final mensagem = await _acaoInformarDose(form);
          await _redirecionar(req, aba: 'historico', ok: mensagem);

        case '/acao/cadastro-area':
          abaDestino = 'cadastros';
          parte = const {'ver': 'areas'};
          final nome = _campo(form, 'nome');
          final existente = await _repos.areas.buscarPorNome(nome);
          if (existente != null) {
            throw FormatException('Já existe a área "${existente.nome}".');
          }
          final salva = await _repos.areas.salvar(Area(nome: nome));
          _repos.auditoria.registrar(
            tabela: 'area',
            chaveRegistro: '${salva.id}',
            acao: 'CADASTRO',
            resumo: 'Área ${salva.nome}',
            origem: por,
          );
          await _redirecionar(
            req,
            aba: 'cadastros',
            ok: 'Área "${salva.nome}" cadastrada.',
            extra: parte,
          );

        case '/acao/cadastro-talhao':
          abaDestino = 'cadastros';
          parte = const {'ver': 'talhoes'};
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
            ok: 'Talhão "${talhao.nome}" cadastrado.',
            extra: parte,
          );

        case '/acao/cadastro-insumo':
          abaDestino = 'cadastros';
          parte = const {'ver': 'produtos'};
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
            origem: por,
          );
          await _redirecionar(
            req,
            aba: 'cadastros',
            ok: 'Produto "${insumo.nome}" cadastrado.',
            extra: parte,
          );

        case '/acao/cadastro-aplicador':
          abaDestino = 'cadastros';
          parte = const {'ver': 'equipamentos'};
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
            ok: 'Equipamento cadastrado: ${salvo.descreverCapacidade()}.',
            extra: parte,
          );

        case '/acao/cadastro-operacao':
          abaDestino = 'cadastros';
          parte = const {'ver': 'servicos'};
          final desc = _campo(form, 'descricao');
          final existente = await _repos.operacoes.buscarPorDescricao(desc);
          if (existente != null) {
            throw FormatException(
              'Já existe o serviço "${existente.descricao}".',
            );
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
            ok: 'Serviço "${salva.descricao}" cadastrado.',
            extra: parte,
          );

        case '/acao/alternar-operacao':
          abaDestino = 'cadastros';
          parte = const {'ver': 'servicos'};
          final opId = _campoInteiro(form, 'operacao_id', 'serviço');
          final op = await _repos.operacoes.exigirPorId(opId, 'serviço');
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
            ok: op.ativo
                ? '"${op.descricao}" voltou para a lista de serviços.'
                : '"${op.descricao}" saiu da lista de serviços. O que já foi '
                      'anotado continua guardado.',
            extra: parte,
          );

        default:
          await _redirecionar(req, aba: 'inicio');
      }
    } on ValorForaDoComumException catch (erro) {
      // A tela volta com o que foi digitado e, agora, com a caixa "Conferi".
      final lancamento = abaDestino == 'aprovacoes'
          ? _campoOpcional(form, 'lancamento_id')
          : null;
      await _redirecionar(
        req,
        aba: abaDestino,
        erro:
            '${erro.frase}. Se está certo, '
            '${switch (abaDestino) {
              // No Histórico a dose é um campo só, sem lugar para a caixa.
              'historico' => 'toque em "Corrigir" nessa aplicação e confirme lá',
              'aprovacoes' => 'marque "Conferi" e aprove de novo',
              _ => 'marque "Conferi" e salve de novo',
            }}.',
        extra: {...parte, 'conferir': lancamento ?? '1'},
        ancora: lancamento == null ? null : 'lancamento-$lancamento',
      );
    } on SystemAgroException catch (erro) {
      await _redirecionar(
        req,
        aba: abaDestino,
        erro: erro is DadoInvalidoException
            ? '${erro.frase}.'
            : fraseNaTela(erro),
        extra: parte,
      );
    } on FormatException catch (erro) {
      await _redirecionar(
        req,
        aba: abaDestino,
        erro: erro.message,
        extra: parte,
      );
    }
  }

  Future<Aplicacao> _acaoRegistrarAplicacao(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final operacaoId = _campoInteiro(form, 'operacao_id', 'serviço');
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
    final data = dataTexto == null ? _agoraBrasilia() : lerDataIso(dataTexto);
    final divisao = _divisao(form, aplicadorIds);
    final calda = _campoNumeroOpcional(form, 'calda_total', 'total de calda');
    // A tela aberta desde antes manda a calda já por hectare.
    final taxa = _campoNumeroOpcional(form, 'taxa', 'calda por hectare');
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
    final observacao = divisao.isEmpty
        ? _observacaoComEquipamentos(aplicadores, observacaoBase)
        : observacaoBase;
    final unidade = _campoOpcional(form, 'unidade');
    if (unidade == null) {
      throw const FormatException(
        'Escolha a medida da dose: mL, L, g ou kg por hectare.',
      );
    }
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
      caldaTotalL: calda,
      taxaLitrosPorHa: taxa,
      divisao: divisao,
      horasAteChuva: horasChuva,
      motivoReaplicacao: motivo,
      observacao: observacao,
      confirmado: confirmado,
    );
    _repos.auditoria.registrar(
      tabela: 'aplicacao',
      chaveRegistro: '${resultado.aplicacao.id}',
      acao: 'CADASTRO',
      resumo: 'Aplicação #${resultado.aplicacao.id}',
      origem: por,
    );
    return resultado.aplicacao;
  }

  /// O endereço que volta para o produto que a pessoa estava contando.
  Map<String, String> _contandoNoGalpao(Map<String, List<String>> form) => {
    'contar': '1',
    'insumo_id': _campo(form, 'insumo_id'),
    'medida': ?_campoOpcional(form, 'unidade'),
  };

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
          data: _agoraBrasilia(),
          observacao: obs,
        );
    final medida = entrada.unidadeBase.split('/').first;
    return 'Entrada no galpão: ${formatarCompacto(entrada.quantidadeBase, 3)} $medida.';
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
      caldaTotalL: atual.caldaTotalL,
      dosesRealizadas: {insumoId: dose},
    );
    return 'Dose da aplicação #$aplicacaoId salva.';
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
    final divisao = precisaInsumo
        ? _divisao(form, aplicadorIds)
        : const <ParteDoEquipamento>[];
    // Por hectare só chega da tela que ficou aberta desde antes de a pergunta
    // virar o total.
    final taxa = _campoNumeroOpcional(form, 'taxa', 'calda por hectare');
    // Quem diz se falta é a aprovação: produto em quilos não vai em calda.
    final calda = _campoNumeroOpcional(form, 'calda_total', 'total de calda');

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
        final unidade = _campo(form, 'item_un_$i', 'medida ${i + 1}');
        final prev = _campoNumeroOpcional(
          form,
          'item_prevista_$i',
          'dose prevista ${i + 1}',
        );
        itens.add(
          ItemLancamento(
            insumoId: insumoId,
            quantidade: qtd,
            unidade: unidade,
            receita: Receita.ouNula(
              _campoNumeroOpcional(form, 'item_receita_$i', 'receita ${i + 1}'),
              _campoOpcional(form, 'item_receita_medida_$i'),
            ),
          ),
        );
        if (prev != null) {
          previstas[insumoId] = prev;
        }
      }
    }

    final pessoaCount =
        int.tryParse(_campoOpcional(form, 'pessoa_count') ?? '') ?? 0;
    final colheita = operacaoEfetiva?.colheita ?? false;
    final dia = lerDataIsoOpcional(_campoOpcional(form, 'data'));
    if (dia == null && form.containsKey('data')) {
      throw const FormatException('Preencha o dia.');
    }
    List<PessoaLancamento>? pessoas;
    if (colheita && lancamentoAtual != null && pessoaCount > 0) {
      pessoas = await _quemColheu(form, lancamentoAtual);
    } else if (pessoaCount > 0) {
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
      caldaTotalL: calda,
      taxaLitrosPorHa: taxa,
      dosesPrevistas: previstas,
      correcao: CorrecaoLancamento(
        data: dia,
        operacaoId: operacaoId,
        talhaoIds: talhaoIds,
        aplicadorIds: aplicadorIds,
        pessoas: pessoas,
        itens: precisaInsumo ? (itens.isEmpty ? null : itens) : const [],
        divisao: divisao,
      ),
      confirmado: _campoOpcional(form, 'confirmado') == 'sim',
    );
    if (resultado.aplicacao case final aplicacao?) {
      return 'Anotação aprovada: virou a aplicação #${aplicacao.id}.';
    }
    return 'Anotação aprovada: já ${colheita ? 'está na Colheita' : 'conta em Serviços'}.';
  }

  /// Quanto cada um colheu, como a secretária deixou em Aprovações. Quem veio
  /// escrito à mão segue só com o nome quando é para entrar na equipe.
  Future<List<PessoaLancamento>> _quemColheu(
    Map<String, List<String>> form,
    LancamentoCampo lancamento,
  ) async {
    final emQuilos = _campoOpcional(form, 'em') == 'quilos';
    final nomes = {for (final p in await _repos.pessoas.listar()) p.id: p.nome};
    final pessoas = <PessoaLancamento>[];
    for (final (i, veio) in lancamento.pessoas.indexed) {
      final quem = _campoOpcional(form, 'pessoa_id_$i');
      if (quem == QuemVeioDeFora.tirar) {
        continue;
      }
      final comEsseNome = quem == QuemVeioDeFora.comEsseNome;
      final id = comEsseNome ? null : int.tryParse(quem ?? '');
      final nome = veio.nomeOutro ?? nomes[veio.pessoaId] ?? 'uma pessoa';
      if (id == null && !(comEsseNome && veio.nomeOutro != null)) {
        throw FormatException('Escolha quem é $nome.');
      }
      final digitado = _campoNumeroOpcional(form, 'pessoa_qtd_$i', nome);
      // Zero é o mesmo que deixar em branco: não colheu.
      final quanto = digitado == 0 ? null : digitado;
      pessoas.add(
        PessoaLancamento(
          pessoaId: id,
          nomeOutro: comEsseNome ? veio.nomeOutro : null,
          quantidade: emQuilos ? null : quanto,
          pesoKg: emQuilos ? quanto : null,
        ),
      );
    }
    return pessoas;
  }

  Future<String> _acaoRecusarCampo(
    Map<String, List<String>> form,
    UsuarioCampo? logado,
  ) async {
    final id = _campoInteiro(form, 'lancamento_id', 'lançamento');
    final motivo = _campo(form, 'motivo');
    final admin = logado ?? await _obterAdminCampo();
    await _aprovacaoCampo.recusar(id, admin, motivo);
    return 'Anotação recusada. O funcionário vê o motivo no celular.';
  }

  /// Com senha ([pedeSenha]), só o administrador logado passa daqui. Devolve o
  /// administrador ou `null` depois de já ter respondido (página de entrada,
  /// formulário de senha, redirecionamento ou recusa).
  Future<UsuarioCampo?> _conferirAcesso(HttpRequest req) async {
    final caminho = req.uri.path;
    final UsuarioCampo? usuario;
    try {
      usuario = await _autenticacaoCampo.usuarioDaSessao(_cookieSessao(req));
    } catch (erro, pilha) {
      RegistroErros.registrar('painel sessão $caminho', erro, pilha);
      await req.drain<void>().catchError((_) {});
      await _enviarSemBanco(req);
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
        await _enviarHtml(
          req,
          renderizarPaginaEntrada(
            noCelular: _noCelular(req),
            appInstalavel: online,
          ),
          jaTemApp: true,
        );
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
    await _enviarAviso(
      req,
      status: HttpStatus.unauthorized,
      titulo: 'A sua sessão acabou',
      texto: 'Nada foi salvo. Entre de novo com a sua senha e repita.',
      link: (href: '/entrar', texto: 'Entrar'),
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
      final List<UsuarioCampo> admins;
      try {
        admins = await _administradores();
      } catch (erro, pilha) {
        RegistroErros.registrar('painel entrar listar', erro, pilha);
        await _enviarSemBanco(req);
        return;
      }
      await _enviarHtml(
        req,
        renderizarPaginaLogin(administradores: admins, appInstalavel: online),
        jaTemApp: true,
      );
      return;
    }
    final Map<String, List<String>> form;
    try {
      form = await _lerFormulario(req);
    } on _FormularioGrandeDemais {
      await _enviarAviso(
        req,
        status: HttpStatus.requestEntityTooLarge,
        titulo: 'Texto grande demais',
        texto: 'Volte e digite só a sua senha.',
        link: (href: '/entrar', texto: 'Voltar'),
      );
      return;
    }
    final rawId = _campoOpcional(form, 'usuario_id');
    final id = int.tryParse(rawId ?? '');
    final senha = form['senha']?.firstOrNull ?? '';
    Future<void> recusar(String mensagem) async {
      final List<UsuarioCampo> admins;
      try {
        admins = await _administradores();
      } catch (erro, pilha) {
        RegistroErros.registrar('painel entrar recusar', erro, pilha);
        await _enviarSemBanco(req);
        return;
      }
      await _enviarHtml(
        req,
        renderizarPaginaLogin(
          administradores: admins,
          erro: mensagem,
          escolhido: id,
          appInstalavel: online,
        ),
        status: HttpStatus.unauthorized,
        jaTemApp: true,
      );
    }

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
    final UsuarioCampo? alvo;
    try {
      alvo = await _campoRepo.buscarUsuario(id);
    } catch (erro, pilha) {
      RegistroErros.registrar('painel entrar buscar', erro, pilha);
      await _enviarSemBanco(req);
      return;
    }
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
    } catch (erro, pilha) {
      RegistroErros.registrar('painel entrar autenticar', erro, pilha);
      await _enviarSemBanco(req);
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

  /// Quem entra no painel com senha.
  Future<List<UsuarioCampo>> _administradores() async => [
    for (final u in await _campoRepo.listarUsuarios())
      if (u.administrador && u.ativo && !_soAssinaPeloPainel(u)) u,
  ];

  /// O administrador que o painel aberto cria para assinar as aprovações
  /// ([_obterAdminCampo]). A senha dele é sorteada e ninguém sabe: se ele
  /// contasse, a primeira aprovação trancaria o painel. Passa a contar quando
  /// alguém troca a senha dele.
  static bool _soAssinaPeloPainel(UsuarioCampo u) =>
      u.nome == _nomeDoPainel && u.versaoSessao == 1;

  static const _nomeDoPainel = 'Administrador do Painel';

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
      nome: _nomeDoPainel,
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

  /// Quanto cada equipamento marcado fez, quando foram vários. Vazia quando a
  /// pessoa não sabe, ou quando o formulário só tem a calda única.
  List<ParteDoEquipamento> _divisao(
    Map<String, List<String>> form,
    List<int> aplicadorIds,
  ) {
    final ids = aplicadorIds.toSet();
    final preenchido = [
      for (final id in ids) ...[
        _campoOpcional(form, 'fez_$id'),
        _campoOpcional(form, 'calda_$id'),
        _campoOpcional(form, 'litros_$id'),
      ],
    ].nonNulls.isNotEmpty;
    if (ids.length < 2 ||
        !preenchido ||
        _campoOpcional(form, 'sem_divisao') == 'sim') {
      return const [];
    }
    return [
      for (final id in ids)
        parteDoEquipamento(
          id,
          hectares:
              _campoNumeroOpcional(
                form,
                'fez_$id',
                'hectares de cada equipamento',
              ) ??
              (throw const FormatException(
                'Escreva quantos hectares cada equipamento fez.',
              )),
          litros: _campoNumeroOpcional(
            form,
            'litros_$id',
            'calda de cada equipamento',
          ),
          taxa: _campoNumeroOpcional(
            form,
            'calda_$id',
            'calda de cada equipamento',
          ),
        ),
    ];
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
    const parte = {'ver': 'planilha'};
    try {
      final arquivos = await lerUploadCsv(req);
      final token = await _acoesFolha.prepararImportacao(
        arquivos,
        sessao: sessao!,
      );
      await _redirecionar(
        req,
        aba: 'folha',
        extra: {...parte, 'previa': token},
        ancora: 'sec-previa-folha',
      );
    } on FormatException catch (erro) {
      await _redirecionar(req, aba: 'folha', erro: erro.message, extra: parte);
    } on SystemAgroException catch (erro) {
      await _redirecionar(
        req,
        aba: 'folha',
        erro: fraseNaTela(erro),
        extra: parte,
      );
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
        erro: 'Não deu para ler o arquivo da folha.',
        extra: parte,
      );
    }
  }

  static String _abaValida(String? aba) =>
      abasDoPainel.contains(aba) ? aba! : 'inicio';

  Future<Map<String, List<String>>> _lerFormulario(HttpRequest req) async {
    final bytes = BytesBuilder(copy: false);
    await for (final pedaco in req.timeout(tempoParaReceber)) {
      if (bytes.length + pedaco.length > tamanhoMaximoFormulario) {
        throw const _FormularioGrandeDemais();
      }
      bytes.add(pedaco);
    }
    final corpo = utf8.decode(bytes.takeBytes(), allowMalformed: true);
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

  String _campo(Map<String, List<String>> form, String nome, [String? rotulo]) {
    final valor = form[nome]?.firstOrNull?.trim() ?? '';
    if (valor.isEmpty) {
      throw FormatException('Preencha o campo "${rotulo ?? nome}".');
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
    final valor = int.tryParse(_campo(form, nome, rotulo));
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
    final valor = lerNumero(_campo(form, nome, rotulo));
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
    await for (final pedaco in req.timeout(tempoParaReceber)) {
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
    porCabecalhosDePagina(req.response.headers);
    req.response.write(online && !jaTemApp ? comAppInstalavel(html) : html);
    await req.response.close();
  }

  Future<void> _enviarSemBanco(HttpRequest req) => _enviarAviso(
    req,
    status: HttpStatus.serviceUnavailable,
    titulo: 'O sistema está sem o banco de dados',
    texto: 'Costuma voltar sozinho em alguns minutos.',
    link: (href: '/', texto: 'Tentar de novo'),
  );

  /// Uma página só com um recado e, se couber, para onde ir.
  Future<void> _enviarAviso(
    HttpRequest req, {
    required int status,
    required String titulo,
    required String texto,
    ({String href, String texto})? link,
  }) => _enviarHtml(
    req,
    renderizarPaginaAviso(
      titulo: titulo,
      texto: texto,
      link: link,
      appInstalavel: online,
    ),
    status: status,
    jaTemApp: true,
  );

  Future<void> _enviarTextoGrandeDemais(HttpRequest req) => _enviarAviso(
    req,
    status: HttpStatus.requestEntityTooLarge,
    titulo: 'Texto grande demais',
    texto: 'Nada foi salvo. Volte, encurte o texto e tente de novo.',
    link: (href: '/', texto: 'Voltar ao início'),
  );

  Future<void> _enviarNaoExiste(HttpRequest req) => _enviarAviso(
    req,
    status: HttpStatus.notFound,
    titulo: 'Esta página não existe',
    texto: 'O endereço pode ter mudado.',
    link: (href: '/', texto: 'Ir para o início'),
  );

  /// Com [baixar] em `false`, o navegador abre o arquivo em vez de guardar.
  Future<void> _enviarArquivo(
    HttpRequest req, {
    required String nome,
    required ContentType tipo,
    required List<int> bytes,
    bool baixar = true,
  }) async {
    req.response.headers
      ..contentType = tipo
      ..contentLength = bytes.length
      ..set(
        'Content-Disposition',
        '${baixar ? 'attachment' : 'inline'}; filename="$nome"',
      )
      ..set('X-Content-Type-Options', 'nosniff')
      ..set('Cache-Control', 'no-store');
    if (req.method != 'HEAD') {
      req.response.add(bytes);
    }
    await req.response.close();
  }

  Future<void> _redirecionar(
    HttpRequest req, {
    required String aba,
    String? ok,
    String? erro,
    Map<String, String> extra = const {},
    String? ancora,
    bool comFiltros = true,
  }) async {
    final destino = Uri(
      path: '/',
      queryParameters: {
        for (final MapEntry(:key, :value) in {
          if (comFiltros) ..._lugarNaTela(req, aba),
          ...extra,
          'aba': aba,
          'ok': ?ok,
          'erro': ?erro,
        }.entries)
          key: _curto(value),
      },
      fragment: ancora,
    );
    await _irPara(req, destino.toString());
  }

  Future<void> _irPara(HttpRequest req, String endereco) async {
    req.response.statusCode = HttpStatus.seeOther;
    req.response.headers.set(HttpHeaders.locationHeader, endereco);
    await req.response.close();
  }

  /// O recado e o lugar da tela repetem o que foi digitado: um texto colado por
  /// engano não pode ir inteiro no endereço da página.
  static String _curto(String texto) =>
      texto.length <= 500 ? texto : '${texto.substring(0, 499)}…';

  /// Os filtros e a página da lista de onde o pedido saiu, para a pessoa
  /// voltar ao mesmo lugar depois de salvar.
  static Map<String, String> _lugarNaTela(HttpRequest req, String aba) {
    const fica = {
      'ver',
      'pagina',
      'safra',
      'area_id',
      'talhao_id',
      'insumo_id',
      'medida',
      'alertas',
      'situacao',
      'tipo',
      'mes',
      'ano',
      'pessoa_id',
      'pagamento',
    };
    try {
      final origem = Uri.parse(
        req.headers.value(HttpHeaders.refererHeader) ?? '',
      );
      if (origem.path != '/' || origem.queryParameters['aba'] != aba) {
        return const {};
      }
      return {
        for (final MapEntry(:key, :value) in origem.queryParameters.entries)
          if (fica.contains(key)) key: value,
      };
    } on FormatException {
      return const {};
    } on ArgumentError {
      // Um "%" solto no endereço de onde veio.
      return const {};
    }
  }

  static bool _noCelular(HttpRequest req) =>
      RegExp('Mobi|Android|iPhone|iPad')
          .hasMatch(req.headers.value(HttpHeaders.userAgentHeader) ?? '');
}
