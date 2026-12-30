import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

/// Repositório do campo que conta chamadas e permite simular banco fora do ar.
class _CampoObservado implements CampoRepository {
  final CampoRepository _base;
  int chamadasListarUsuarios = 0;
  int chamadasBuscarUsuario = 0;
  Object? erroListarUsuarios;
  Object? erroBuscarUsuario;
  int? falharBuscarNaChamada;

  _CampoObservado(this._base);

  @override
  String get origem => _base.origem;

  @override
  Future<UsuarioCampo> salvarUsuario(UsuarioCampo usuario) =>
      _base.salvarUsuario(usuario);

  @override
  Future<UsuarioCampo?> buscarUsuario(int id) async {
    chamadasBuscarUsuario++;
    final erro = erroBuscarUsuario;
    if (erro != null &&
        (falharBuscarNaChamada == null ||
            chamadasBuscarUsuario == falharBuscarNaChamada)) {
      throw erro;
    }
    return _base.buscarUsuario(id);
  }

  @override
  Future<List<UsuarioCampo>> listarUsuarios() async {
    chamadasListarUsuarios++;
    final erro = erroListarUsuarios;
    if (erro != null) {
      throw erro;
    }
    return _base.listarUsuarios();
  }

  @override
  Future<LancamentoCampo> inserirLancamento(LancamentoCampo lancamento) =>
      _base.inserirLancamento(lancamento);

  @override
  Future<LancamentoCampo?> buscarLancamento(int id) =>
      _base.buscarLancamento(id);

  @override
  Future<List<LancamentoCampo>> listarLancamentos({
    SituacaoLancamento? situacao,
    int? usuarioId,
    int limite = 200,
    int pular = 0,
    bool maisAntigosPrimeiro = false,
  }) => _base.listarLancamentos(
    situacao: situacao,
    usuarioId: usuarioId,
    limite: limite,
    pular: pular,
    maisAntigosPrimeiro: maisAntigosPrimeiro,
  );

  @override
  Future<ContagemLancamentos> contarPorSituacao() => _base.contarPorSituacao();

  @override
  Future<bool> reservarDecisao(
    int id,
    SituacaoLancamento nova, {
    required int decididoPor,
    required DateTime decididoEm,
    String? motivoRecusa,
  }) => _base.reservarDecisao(
    id,
    nova,
    decididoPor: decididoPor,
    decididoEm: decididoEm,
    motivoRecusa: motivoRecusa,
  );

  @override
  Future<void> voltarParaPendente(int id) => _base.voltarParaPendente(id);

  @override
  Future<void> salvarDecisao(LancamentoCampo lancamento) =>
      _base.salvarDecisao(lancamento);
}

typedef _Resposta = ({
  int status,
  String corpo,
  String? location,
  List<String> cookies,
});

Future<_Resposta> _pedir(
  HttpClient cliente,
  String metodo,
  Uri uri, {
  String? form,
  String? json,
  String? sessao,
  String? aparelho,
}) async {
  final req = await cliente.openUrl(metodo, uri);
  req.followRedirects = false;
  final cookies = [
    if (sessao != null) '$cookieSessao=$sessao',
    if (aparelho != null) '$cookieAparelho=$aparelho',
  ];
  if (cookies.isNotEmpty) {
    req.headers.set(HttpHeaders.cookieHeader, cookies.join('; '));
  }
  if (form != null) {
    req.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
      charset: 'utf-8',
    );
    req.write(form);
  }
  if (json != null) {
    req.headers.contentType = ContentType.json;
    req.write(json);
  }
  final res = await req.close();
  final bytes = <int>[for (final pedaco in await res.toList()) ...pedaco];
  return (
    status: res.statusCode,
    corpo: utf8.decode(bytes, allowMalformed: true),
    location: res.headers.value(HttpHeaders.locationHeader),
    cookies: res.headers[HttpHeaders.setCookieHeader] ?? const <String>[],
  );
}

String? _cookieDe(_Resposta r, String nome) {
  for (final c in r.cookies) {
    if (c.startsWith('$nome=')) {
      final valor = c.substring(nome.length + 1).split(';').first;
      return valor.isEmpty ? null : valor;
    }
  }
  return null;
}

String _f(Map<String, String> campos) => campos.entries
    .map(
      (e) =>
          '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
    )
    .join('&');

void main() {
  late Directory pastaLogs;
  late String caminhoSegurancaAnterior;
  late String caminhoErrosAnterior;

  setUpAll(() {
    pastaLogs = Directory.systemTemp.createTempSync('painel_local_senha_');
    caminhoSegurancaAnterior = RegistroSeguranca.caminho;
    caminhoErrosAnterior = RegistroErros.caminho;
    RegistroSeguranca.caminho = '${pastaLogs.path}/seguranca.log';
    RegistroErros.caminho = '${pastaLogs.path}/erros.log';
  });

  tearDownAll(() {
    RegistroSeguranca.caminho = caminhoSegurancaAnterior;
    RegistroErros.caminho = caminhoErrosAnterior;
    pastaLogs.deleteSync(recursive: true);
  });

  late Repositorios repos;
  late _CampoObservado campo;
  late ServidorPainel servidor;
  late HttpClient cliente;
  late Uri base;
  late FolhaRepositoryMemoria folha;

  Future<void> subir({
    ModoConexaoBanco modo = ModoConexaoBanco.mysqlConectado,
    String? dono = 'Administradora Teste',
    bool comFolha = true,
  }) async {
    repos = Repositorios.memoria();
    campo = _CampoObservado(CampoRepositoryMemoria());
    folha = FolhaRepositoryMemoria(
      DadosFolha(
        lancamentos: [
          const LancamentoFolha(
            mes: Competencia(2026, 11),
            funcionario: 'Funcionário Exemplo Um',
            salarioBase: 2500,
            proventos: 2500,
            totalDescontos: 200,
            liquido: 2300,
          ),
        ],
      ),
    );
    servidor = ServidorPainel(
      ResultadoInicializacaoBanco(
        repositorios: repos,
        modo: modo,
        mensagemStatus: 'teste',
      ),
      campo: campo,
      chaveSessaoCampo: 'chave-local-teste-16-letras',
      dono: dono,
      folha: comFolha ? folha : null,
    );
    await servidor.iniciar(porta: 0);
    base = Uri.parse(servidor.url!);
    cliente = HttpClient();
  }

  Future<UsuarioCampo> criarAdmin({
    String nome = 'Administradora Teste',
    String senha = 'senha-forte-1',
  }) => servidor.autenticacaoCampo.criarUsuario(
    nome: nome,
    papel: PapelUsuario.administrador,
    segredo: senha,
  );

  Future<UsuarioCampo> criarTrabalhador({
    String nome = 'Trabalhador Teste',
    String pin = '123456',
  }) => servidor.autenticacaoCampo.criarUsuario(
    nome: nome,
    papel: PapelUsuario.trabalhador,
    segredo: pin,
  );

  Future<String> entrarAdmin(UsuarioCampo admin, String senha) async {
    final r = await _pedir(
      cliente,
      'POST',
      base.resolve('/entrar'),
      form: _f({'usuario_id': '${admin.id}', 'senha': senha}),
    );
    expect(r.status, HttpStatus.seeOther, reason: r.corpo);
    return _cookieDe(r, cookieSessao)!;
  }

  tearDown(() async {
    cliente.close(force: true);
    await servidor.fechar();
  });

  group('com banco conectado', () {
    setUp(() => subir());

    test('sem administrador continua aberto; ao criar o primeiro passa a pedir senha', () async {
      final aberto = await _pedir(cliente, 'GET', base);
      expect(aberto.status, HttpStatus.ok);
      expect(aberto.corpo, contains('Nova aplicação'));
      expect(aberto.corpo, isNot(contains('Carregar dados de exemplo')));

      final exemplo = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/exemplo'),
        form: '',
      );
      expect(exemplo.status, HttpStatus.seeOther);
      expect(
        Uri.parse(exemplo.location!).queryParameters['erro'],
        contains('banco de dados ligado'),
      );

      // No /campo/, o link Administrador já aponta para /entrar, mas cai no
      // painel enquanto não existir administrador cadastrado.
      final campoHtml = await _pedir(cliente, 'GET', base.resolve('/campo/'));
      expect(campoHtml.corpo, contains('<a href="/entrar">Administrador</a>'));
      final entrarSemAdmin = await _pedir(
        cliente,
        'GET',
        base.resolve('/entrar'),
      );
      expect(entrarSemAdmin.status, HttpStatus.seeOther);
      expect(entrarSemAdmin.location, '/');

      await criarAdmin();

      final entrada = await _pedir(cliente, 'GET', base);
      expect(entrada.status, HttpStatus.ok);
      expect(entrada.corpo, contains('Bem-vindo ao sistema AgroGestor'));
      expect(entrada.corpo, isNot(contains('manifest.webmanifest')));
      expect(entrada.corpo, isNot(contains('/registrar-sw.js')));

      final aba = await _pedir(cliente, 'GET', base.resolve('/?aba=aplicar'));
      expect(aba.status, HttpStatus.seeOther);
      expect(aba.location, '/entrar');
    });

    test('não consulta listarUsuarios a cada pedido depois de confirmar que há administrador', () async {
      final admin = await criarAdmin();
      final chamadasAposCriar = campo.chamadasListarUsuarios;

      final entrada = await _pedir(cliente, 'GET', base);
      expect(entrada.status, HttpStatus.ok);
      expect(campo.chamadasListarUsuarios, chamadasAposCriar + 1);

      // Segundo pedido sem sessão também não consulta listarUsuarios de novo.
      final segundaEntrada = await _pedir(cliente, 'GET', base);
      expect(segundaEntrada.status, HttpStatus.ok);
      expect(campo.chamadasListarUsuarios, chamadasAposCriar + 1);

      final sessao = await entrarAdmin(admin, 'senha-forte-1');
      final chamadasAntesDasTelas = campo.chamadasListarUsuarios;

      for (final caminho in [
        '/?aba=estoque',
        '/?aba=cadastros',
        '/?aba=parametros',
        '/exportar/servicos.csv',
      ]) {
        final r = await _pedir(
          cliente,
          'GET',
          base.resolve(caminho),
          sessao: sessao,
        );
        expect(r.status, HttpStatus.ok, reason: caminho);
      }
      final post = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/cadastro-area'),
        form: 'nome=Area+Cache',
        sessao: sessao,
      );
      expect(post.status, HttpStatus.seeOther);
      expect(campo.chamadasListarUsuarios, chamadasAntesDasTelas);
    });

    test('fecha todas as rotas do painel sem sessão, deixando /campo/ e /assets/ livres', () async {
      await criarAdmin();

      for (final caminho in [
        '/?aba=aplicar',
        '/?aba=estoque',
        '/?aba=despesas',
        '/?aba=equipe',
        '/?aba=aprovacoes',
        '/?aba=copia',
        '/?aba=colheita',
        '/?aba=servicos',
        '/?aba=cadastros',
        '/?aba=correcoes',
        '/?aba=parametros',
        '/?aba=folha',
        '/aprovacoes',
        '/compras',
        '/compras/',
        '/api/ajuda/info',
        '/exportar/servicos.csv',
        '/exportar/colheita.csv',
        '/exportar/despesas/qualquer.csv',
        '/gastos/recibo?id=1',
        '/colheita/recibo?id=1',
      ]) {
        final r = await _pedir(cliente, 'GET', base.resolve(caminho));
        expect(r.status, HttpStatus.seeOther, reason: caminho);
        expect(r.location, '/entrar', reason: caminho);
      }

      for (final caminho in [
        '/acao/cadastro-area',
        '/acao/copia',
        '/acao/gastos/nova',
        '/acao/colheita/lancar',
        '/acao/folha/abrir',
        '/acao/folha/importar-previa',
        '/acao/folha/importar-confirmar',
      ]) {
        final r = await _pedir(
          cliente,
          'POST',
          base.resolve(caminho),
          form: 'nome=Area+Sem+Login',
        );
        expect(r.status, HttpStatus.unauthorized, reason: caminho);
        expect(r.corpo, isNot(contains('manifest.webmanifest')));
        expect(r.corpo, isNot(contains('/registrar-sw.js')));
      }
      expect(await repos.areas.buscarPorNome('Area Sem Login'), isNull);

      final ajuda = await _pedir(
        cliente,
        'POST',
        base.resolve('/api/ajuda'),
        json: '{"pergunta":"oi"}',
      );
      expect(ajuda.status, HttpStatus.unauthorized);

      final campoRes = await _pedir(cliente, 'GET', base.resolve('/campo/'));
      expect(campoRes.status, HttpStatus.ok);

      final login = await _pedir(cliente, 'GET', base.resolve('/entrar'));
      expect(login.status, HttpStatus.ok);
      expect(login.corpo, isNot(contains('manifest.webmanifest')));
      expect(login.corpo, isNot(contains('/registrar-sw.js')));
      expect(login.corpo, isNot(contains('data-instalar')));

      final css = await _pedir(
        cliente,
        'GET',
        base.resolve('/assets/entrada.css'),
      );
      expect(css.status, HttpStatus.ok);
    });

    test('cookies locais têm HttpOnly e SameSite=Strict, sem Secure; minha senha e sair funcionam', () async {
      final admin = await criarAdmin();
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/entrar'),
        form: _f({'usuario_id': '${admin.id}', 'senha': 'senha-forte-1'}),
      );
      expect(r.status, HttpStatus.seeOther);
      expect(r.cookies, hasLength(2));
      for (final c in r.cookies) {
        expect(c, contains('HttpOnly'));
        expect(c, contains('SameSite=Strict'));
        expect(c, isNot(contains('Secure')));
      }
      final sessao = _cookieDe(r, cookieSessao)!;

      final telaEquipe = await _pedir(
        cliente,
        'GET',
        base.resolve('/?aba=equipe&ver=senha'),
        sessao: sessao,
      );
      expect(telaEquipe.status, HttpStatus.ok);
      expect(telaEquipe.corpo, contains('action="/acao/equipe/minha-senha"'));

      final telaAdmins = await _pedir(
        cliente,
        'GET',
        base.resolve('/?aba=equipe&ver=administradores'),
        sessao: sessao,
      );
      expect(telaAdmins.corpo, isNot(contains('sem login')));
      expect(telaAdmins.corpo, contains('--usuarios'));

      final troca = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/minha-senha'),
        form: _f({
          'senha_atual': 'senha-forte-1',
          'senha_nova': 'senha-nova-123',
          'senha_repetida': 'senha-nova-123',
        }),
        sessao: sessao,
      );
      expect(troca.status, HttpStatus.seeOther);
      expect(
        Uri.parse(troca.location!).queryParameters['ok'],
        contains('Senha trocada'),
      );
      expect(troca.cookies, hasLength(2));
      for (final c in troca.cookies) {
        expect(c, contains('HttpOnly'));
        expect(c, contains('SameSite=Strict'));
        expect(c, isNot(contains('Secure')));
      }
      final sessaoNova = _cookieDe(troca, cookieSessao)!;

      final sair = await _pedir(
        cliente,
        'POST',
        base.resolve('/sair'),
        sessao: sessaoNova,
      );
      expect(sair.status, HttpStatus.seeOther);
      expect(sair.location, '/');
      expect(sair.cookies.single, contains('Max-Age=0'));
      expect(sair.cookies.single, contains('HttpOnly'));
      expect(sair.cookies.single, contains('SameSite=Strict'));
      expect(sair.cookies.single, isNot(contains('Secure')));

      final aposSair = await _pedir(
        cliente,
        'GET',
        base.resolve('/?aba=estoque'),
      );
      expect(aposSair.status, HttpStatus.seeOther);
      expect(aposSair.location, '/entrar');
    });

    test(
      '20 senhas erradas do mesmo endereço bloqueiam por IP e registram no log',
      () async {
        // Cada conta bloqueia após 5 erros (deixando de contar para o limite do
        // endereço); com 4 administradores × 5 erros = 20 erros do mesmo IP.
        final admins = [
          for (var i = 1; i <= 4; i++)
            await criarAdmin(
              nome: 'Admin Limite $i',
              senha: 'senha-forte-$i-xyz',
            ),
        ];
        final log = File(RegistroSeguranca.caminho);
        if (log.existsSync()) {
          log.deleteSync();
        }
        for (final admin in admins) {
          for (var i = 0; i < Autenticacao.errosParaBloquear; i++) {
            final r = await _pedir(
              cliente,
              'POST',
              base.resolve('/entrar'),
              form: _f({
                'usuario_id': '${admin.id}',
                'senha': 'errada-$i-aaaa',
              }),
            );
            expect(r.status, HttpStatus.unauthorized);
          }
        }
        final bloqueado = await _pedir(
          cliente,
          'POST',
          base.resolve('/entrar'),
          form: _f({
            'usuario_id': '${admins.first.id}',
            'senha': 'senha-forte-1-xyz',
          }),
        );
        expect(bloqueado.status, HttpStatus.unauthorized);
        expect(bloqueado.corpo, contains('Muitas tentativas erradas'));
        expect(bloqueado.corpo, isNot(contains('manifest.webmanifest')));
        expect(bloqueado.corpo, isNot(contains('/registrar-sw.js')));
        expect(log.readAsStringSync(), contains('limite_endereco'));
      },
    );

    test('banco fora do ar responde 503 em pedeSenha, sessão, GET /entrar e POST /entrar', () async {
      final falhaBanco = PersistenciaException(
        'listar usuários',
        causa: const SocketException('conexão recusada'),
      );

      // 1. Falha durante pedeSenha() antes de descobrir o primeiro admin.
      campo.erroListarUsuarios = falhaBanco;
      final rPede = await _pedir(cliente, 'GET', base.resolve('/?aba=estoque'));
      expect(rPede.status, HttpStatus.serviceUnavailable);
      expect(rPede.corpo, contains('O sistema está sem o banco de dados'));
      expect(rPede.corpo, isNot(contains('manifest.webmanifest')));
      expect(rPede.corpo, isNot(contains('/registrar-sw.js')));

      // Recupera o banco, cria o admin e ativa o cache.
      campo.erroListarUsuarios = null;
      final admin = await criarAdmin();
      final sessao = await entrarAdmin(admin, 'senha-forte-1');

      // 2. Falha durante usuarioDaSessao (cookie válido).
      campo.erroBuscarUsuario = falhaBanco;
      final rSessao = await _pedir(
        cliente,
        'GET',
        base.resolve('/?aba=estoque'),
        sessao: sessao,
      );
      expect(rSessao.status, HttpStatus.serviceUnavailable);
      expect(rSessao.corpo, contains('O sistema está sem o banco de dados'));

      // 3. Falha durante GET /entrar.
      campo
        ..erroBuscarUsuario = null
        ..erroListarUsuarios = falhaBanco;
      final rGetEntrar = await _pedir(cliente, 'GET', base.resolve('/entrar'));
      expect(rGetEntrar.status, HttpStatus.serviceUnavailable);
      expect(rGetEntrar.corpo, contains('O sistema está sem o banco de dados'));

      // 4. Falha durante POST /entrar ao buscar o usuário.
      campo
        ..erroListarUsuarios = null
        ..erroBuscarUsuario = falhaBanco;
      final rPostBuscar = await _pedir(
        cliente,
        'POST',
        base.resolve('/entrar'),
        form: _f({'usuario_id': '${admin.id}', 'senha': 'senha-forte-1'}),
      );
      expect(rPostBuscar.status, HttpStatus.serviceUnavailable);
      expect(
        rPostBuscar.corpo,
        contains('O sistema está sem o banco de dados'),
      );

      // 5. Falha dentro de autenticacaoCampo.entrar (2ª leitura de usuário).
      campo
        ..erroBuscarUsuario = falhaBanco
        ..falharBuscarNaChamada = campo.chamadasBuscarUsuario + 2;
      final rPostEntrar = await _pedir(
        cliente,
        'POST',
        base.resolve('/entrar'),
        form: _f({'usuario_id': '${admin.id}', 'senha': 'senha-forte-1'}),
      );
      expect(rPostEntrar.status, HttpStatus.serviceUnavailable);
      expect(
        rPostEntrar.corpo,
        contains('O sistema está sem o banco de dados'),
      );

      // 6. Falha dentro de recusar() ao listar administradores.
      campo
        ..erroBuscarUsuario = null
        ..falharBuscarNaChamada = null
        ..erroListarUsuarios = falhaBanco;
      final rPostRecusar = await _pedir(
        cliente,
        'POST',
        base.resolve('/entrar'),
        form: _f({'usuario_id': '', 'senha': 'senha-forte-1'}),
      );
      expect(rPostRecusar.status, HttpStatus.serviceUnavailable);
      expect(
        rPostRecusar.corpo,
        contains('O sistema está sem o banco de dados'),
      );
    });

    test('folha e gestão de administradores seguem fechadas mesmo logado como administrador', () async {
      final admin = await criarAdmin();
      final sessao = await entrarAdmin(admin, 'senha-forte-1');

      final home = await _pedir(cliente, 'GET', base, sessao: sessao);
      expect(home.corpo, isNot(contains('href="/?aba=folha"')));
      expect(home.corpo, contains('Administradora Teste'));
      expect(home.corpo, contains('action="/sair"'));

      final telaFolha = await _pedir(
        cliente,
        'GET',
        base.resolve('/?aba=folha'),
        sessao: sessao,
      );
      expect(telaFolha.status, HttpStatus.ok);
      expect(telaFolha.corpo, contains('não abre no painel do computador'));
      expect(telaFolha.corpo, isNot(contains('Funcionário Exemplo Um')));

      for (final acao in [
        '/acao/folha/abrir',
        '/acao/folha/importar-previa',
        '/acao/folha/importar-confirmar',
      ]) {
        final r = await _pedir(
          cliente,
          'POST',
          base.resolve(acao),
          form: 'senha=senha-forte-1',
          sessao: sessao,
        );
        expect(
          Uri.parse(r.location!).queryParameters['erro'],
          contains('Só o dono'),
          reason: acao,
        );
      }

      final novoAdmin = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/novo-administrador'),
        form: _f({
          'nome': 'Outro Administrador',
          'senha_nova': 'senha-outro-1',
          'senha_repetida': 'senha-outro-1',
          'senha_dono': 'senha-forte-1',
        }),
        sessao: sessao,
      );
      expect(
        Uri.parse(novoAdmin.location!).queryParameters['erro'],
        contains('Só o dono'),
      );
    });

    test(
      'trabalhador logado tentando entrar no painel vai para /campo/',
      () async {
        await criarAdmin();
        final trabalhador = await criarTrabalhador();
        final login = await _pedir(
          cliente,
          'POST',
          base.resolve('/campo/api/entrar'),
          json: jsonEncode({'usuarioId': trabalhador.id, 'segredo': '123456'}),
        );
        expect(login.status, HttpStatus.ok);
        for (final c in login.cookies) {
          expect(c, isNot(contains('Secure')));
        }
        final sessao = _cookieDe(login, cookieSessao)!;

        for (final caminho in ['/', '/?aba=cadastros']) {
          final r = await _pedir(
            cliente,
            'GET',
            base.resolve(caminho),
            sessao: sessao,
          );
          expect(r.status, HttpStatus.seeOther, reason: caminho);
          expect(r.location, '/campo/', reason: caminho);
        }

        final compras = await _pedir(
          cliente,
          'GET',
          base.resolve('/compras/'),
          sessao: sessao,
        );
        expect(compras.status, HttpStatus.seeOther);
        expect(compras.location, '/entrar');

        final acao = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/cadastro-area'),
          form: 'nome=Area+Trabalhador',
          sessao: sessao,
        );
        expect(acao.status, HttpStatus.unauthorized);
        expect(await repos.areas.buscarPorNome('Area Trabalhador'), isNull);
      },
    );

    test('aprovar sem nenhum administrador não tranca o painel', () async {
      final trabalhador = await criarTrabalhador();
      final area = await repos.areas.salvar(Area(nome: 'Sítio'));
      final lancamento = await campo.inserirLancamento(
        LancamentoCampo(
          codigo: 'cel-sem-admin-1',
          usuarioId: trabalhador.id!,
          data: hojeEmBrasilia(),
          areaId: area.id,
          talhaoIds: const [],
          talhaoOutro: 'Perto do rio',
          operacaoId: null,
          operacaoOutro: 'Consertar a cerca',
          pessoas: [PessoaLancamento(nomeOutro: 'Vizinho', pessoaId: null)],
          itens: const [],
          enviadoEm: agoraEmBrasilia(),
        ),
      );
      final recusa = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/recusar-campo'),
        form: _f({
          'lancamento_id': '${lancamento.id}',
          'motivo': 'Foi feito outro dia',
        }),
      );
      expect(Uri.parse(recusa.location!).queryParameters, contains('ok'));

      // Quem assinou foi um administrador com senha sorteada: ele não serve
      // para entrar, então o painel continua aberto.
      final painel = (await campo.listarUsuarios()).singleWhere(
        (u) => u.administrador,
      );
      expect(await servidor.pedeSenha(), isFalse);
      final tela = await _pedir(cliente, 'GET', base.resolve('/?aba=aplicar'));
      expect(tela.status, HttpStatus.ok);

      // Com uma senha que alguém sabe, ele passa a valer.
      await servidor.autenticacaoCampo.trocarSegredo(painel, 'senha-forte-1');
      expect(await servidor.pedeSenha(), isTrue);
      await entrarAdmin(painel, 'senha-forte-1');
    });

    test('auditoria registra o nome do administrador logado em vez de painel do escritório', () async {
      final admin = await criarAdmin(nome: 'Gestora Exemplo');
      final sessao = await entrarAdmin(admin, 'senha-forte-1');

      final area = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/cadastro-area'),
        form: 'nome=Area+Auditada',
        sessao: sessao,
      );
      expect(area.status, HttpStatus.seeOther);
      final registros = repos.auditoria.listar();
      expect(registros, isNotEmpty);
      expect(registros.last.origem, 'Gestora Exemplo');
      expect(registros.last.origem, isNot('painel do escritório'));
    });
  });

  group('em memória', () {
    setUp(() => subir(modo: ModoConexaoBanco.memoriaLocal));

    test('continua aberto mesmo com administradores cadastrados', () async {
      await criarAdmin();
      final home = await _pedir(cliente, 'GET', base);
      expect(home.status, HttpStatus.ok);
      expect(home.corpo, contains('Nova aplicação'));
      expect(home.corpo, isNot(contains('Bem-vindo ao sistema AgroGestor')));

      final campoHtml = await _pedir(cliente, 'GET', base.resolve('/campo/'));
      expect(campoHtml.corpo, contains('<a href="/">Administrador</a>'));

      final entrar = await _pedir(cliente, 'GET', base.resolve('/entrar'));
      expect(entrar.status, HttpStatus.seeOther);
      expect(entrar.location, '/');

      final post = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/cadastro-area'),
        form: 'nome=Area+Memoria',
      );
      expect(post.status, HttpStatus.seeOther);
      expect(await repos.areas.buscarPorNome('Area Memoria'), isNotNull);
    });
  });
}
