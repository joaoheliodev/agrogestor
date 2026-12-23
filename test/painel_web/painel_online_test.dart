import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/painel_web/app_instalavel.dart';
import 'package:caderno_fazenda/painel_web/ativos_painel.dart';
import 'package:caderno_fazenda/painel_web/paginas_entrada.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

typedef _Resposta = ({
  int status,
  String corpo,
  String? location,
  List<String> cookies,
  ContentType? tipo,
  String? cache,
});

Future<_Resposta> _pedir(
  HttpClient cliente,
  String metodo,
  Uri uri, {
  String? form,
  String? json,
  String? sessao,
  String? aparelho,
  Map<String, String> cabecalhos = const {},
}) async {
  final req = await cliente.openUrl(metodo, uri);
  req.followRedirects = false;
  cabecalhos.forEach(req.headers.set);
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
    tipo: res.headers.contentType,
    cache: res.headers.value(HttpHeaders.cacheControlHeader),
  );
}

/// Valor da sessão no `Set-Cookie`, ou null.
String? _sessaoDe(_Resposta r) => _cookieDe(r, cookieSessao);

/// Valor do cookie [nome] no `Set-Cookie`, ou null.
String? _cookieDe(_Resposta r, String nome) {
  for (final c in r.cookies) {
    if (c.startsWith('$nome=')) {
      final valor = c.substring(nome.length + 1).split(';').first;
      return valor.isEmpty ? null : valor;
    }
  }
  return null;
}

const _impressao =
    'AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89:'
    'AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89';

void main() {
  late ServidorPainel servidor;
  late HttpClient cliente;
  late Repositorios repos;
  late Uri base;
  late UsuarioCampo admin;
  late UsuarioCampo trabalhador;

  setUp(() async {
    repos = Repositorios.memoria(avisoOffline: 'teste');
    final statusBanco = ResultadoInicializacaoBanco(
      repositorios: repos,
      modo: ModoConexaoBanco.mysqlOfflineFallback,
      mensagemStatus: 'teste',
      instrucaoReconexao: '',
    );
    servidor = ServidorPainel(
      statusBanco,
      chaveSessaoCampo: 'chave-de-teste-com-16-letras',
      dominios: {'Fazenda.Example.com'},
      apk: const ConfiguracaoApk(
        pacote: 'br.com.systemagro.app',
        impressoes: [_impressao],
      ),
    );
    admin = await servidor.autenticacaoCampo.criarUsuario(
      nome: 'Administradora Teste',
      papel: PapelUsuario.administrador,
      segredo: 'senha-forte-1',
    );
    trabalhador = await servidor.autenticacaoCampo.criarUsuario(
      nome: 'Fulano Teste',
      papel: PapelUsuario.trabalhador,
      segredo: '123456',
    );
    await servidor.iniciar(porta: 0);
    base = Uri.parse(servidor.url!);
    cliente = HttpClient();
  });

  tearDown(() async {
    cliente.close(force: true);
    await servidor.fechar();
  });

  Future<String> entrarComoAdmin() async {
    final r = await _pedir(
      cliente,
      'POST',
      base.resolve('/entrar'),
      form: 'usuario_id=${admin.id}&senha=senha-forte-1',
    );
    expect(r.status, HttpStatus.seeOther, reason: r.corpo);
    return _sessaoDe(r)!;
  }

  group('sem login', () {
    test('a raiz dá as boas-vindas, ligada ao app instalável', () async {
      final r = await _pedir(cliente, 'GET', base);
      expect(r.status, HttpStatus.ok);
      expect(
        r.corpo,
        contains('>Bem-vindo ao sistema AgroGestor</h1>'),
        reason: 'o texto que o dono pediu',
      );
      expect(r.corpo, contains('>Iniciar</a>'));
      expect(r.corpo, contains('rel="manifest"'));
      expect(r.corpo, contains('/registrar-sw.js'));
      // Uma vez só (a página já vem com as tags).
      expect('rel="manifest"'.allMatches(r.corpo).length, 1);
      expect(r.corpo, isNot(contains('Nova aplicação')));
    });

    test('Iniciar abre o login de quem costuma usar aquele aparelho', () async {
      final iniciar = RegExp(r'href="([^"]+)">Iniciar</a>');
      final telas = {
        'Mozilla/5.0 (X11; Linux x86_64) Firefox/145.0': '/entrar',
        'Mozilla/5.0 (Linux; Android 15; Pixel 7) Chrome/143.0 Mobile':
            '/campo/',
        'Mozilla/5.0 (iPhone; CPU iPhone OS 19_0 like Mac OS X)': '/campo/',
      };
      for (final MapEntry(key: aparelho, value: login) in telas.entries) {
        final r = await _pedir(
          cliente,
          'GET',
          base,
          cabecalhos: {HttpHeaders.userAgentHeader: aparelho},
        );
        expect(iniciar.firstMatch(r.corpo)?.group(1), login, reason: aparelho);
      }

      // Quem caiu no login errado troca com um toque.
      final administrador = await _pedir(
        cliente,
        'GET',
        base.resolve('/entrar'),
      );
      expect(
        administrador.corpo,
        contains('<a href="/campo/">Funcionário</a>'),
      );
      final funcionario = await _pedir(cliente, 'GET', base.resolve('/campo/'));
      expect(
        funcionario.corpo,
        contains('<a href="/entrar">Administrador</a>'),
      );
    });

    test('telas do painel mandam para a senha', () async {
      for (final caminho in [
        '/?aba=aplicar',
        '/?aba=estoque',
        '/?aba=cadastros',
        '/compras/',
        '/aprovacoes',
      ]) {
        final r = await _pedir(cliente, 'GET', base.resolve(caminho));
        expect(r.status, HttpStatus.seeOther, reason: caminho);
        expect(r.location, '/entrar', reason: caminho);
      }
    });

    test('ação sem login é recusada e nada é gravado', () async {
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/cadastro-area'),
        form: 'nome=Area+Invasora',
      );
      expect(r.status, HttpStatus.unauthorized);
      expect(await repos.areas.buscarPorNome('Area Invasora'), isNull);

      final ajuda = await _pedir(
        cliente,
        'POST',
        base.resolve('/api/ajuda'),
        json: '{"pergunta":"oi"}',
      );
      expect(ajuda.status, HttpStatus.unauthorized);
    });

    test('o formulário de senha lista só administradores', () async {
      final r = await _pedir(cliente, 'GET', base.resolve('/entrar'));
      expect(r.status, HttpStatus.ok);
      expect(r.corpo, contains('Administradora Teste'));
      expect(r.corpo, isNot(contains('Fulano Teste')));
      expect(r.corpo, contains('type="password"'));
    });
  });

  group('entrar', () {
    test('senha errada não entra e não dá cookie', () async {
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/entrar'),
        form: 'usuario_id=${admin.id}&senha=errada-123',
      );
      expect(r.status, HttpStatus.unauthorized);
      expect(r.corpo, contains('Nome ou senha errados.'));
      expect(_sessaoDe(r), isNull);
    });

    test('trabalhador não entra no painel nem com o PIN certo', () async {
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/entrar'),
        form: 'usuario_id=${trabalhador.id}&senha=123456',
      );
      expect(r.status, HttpStatus.unauthorized);
      expect(r.corpo, contains('Nome ou senha errados.'));
      expect(_sessaoDe(r), isNull);
    });

    test('sem escolher o nome pede o nome', () async {
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/entrar'),
        form: 'usuario_id=&senha=senha-forte-1',
      );
      expect(r.status, HttpStatus.unauthorized);
      expect(r.corpo, contains('Escolha o seu nome.'));
    });

    test('senha certa dá cookie seguro de 12 horas', () async {
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/entrar'),
        form: 'usuario_id=${admin.id}&senha=senha-forte-1',
      );
      expect(r.status, HttpStatus.seeOther);
      expect(r.location, '/');
      expect(r.cookies, hasLength(2));
      final cookie = r.cookies.singleWhere(
        (c) => c.startsWith('$cookieSessao='),
      );
      expect(cookie, contains('HttpOnly'));
      expect(cookie, contains('SameSite=Strict'));
      expect(cookie, contains('Secure'));
      expect(cookie, contains('Path=/'));
      final maxAge = int.parse(
        RegExp(r'Max-Age=(\d+)').firstMatch(cookie)!.group(1)!,
      );
      expect(maxAge, inInclusiveRange(12 * 3600 - 60, 12 * 3600));

      // O navegador passa a ser conhecido (cookie de aparelho, um ano).
      final aparelho = r.cookies.singleWhere(
        (c) => c.startsWith('$cookieAparelho='),
      );
      expect(aparelho, contains('HttpOnly'));
      expect(aparelho, contains('SameSite=Strict'));
      expect(aparelho, contains('Secure'));
      expect(aparelho, contains('Max-Age=31536000'));
    });

    test(
      'navegador conhecido entra com a conta bloqueada por chutes',
      () async {
        final primeira = await _pedir(
          cliente,
          'POST',
          base.resolve('/entrar'),
          form: 'usuario_id=${admin.id}&senha=senha-forte-1',
        );
        final aparelho = _cookieDe(primeira, cookieAparelho)!;
        // Alguém de fora erra a senha até bloquear a conta.
        for (var i = 0; i < Autenticacao.errosParaBloquear; i++) {
          await _pedir(
            cliente,
            'POST',
            base.resolve('/entrar'),
            form: 'usuario_id=${admin.id}&senha=errada-$i-xx',
          );
        }
        final semCookie = await _pedir(
          cliente,
          'POST',
          base.resolve('/entrar'),
          form: 'usuario_id=${admin.id}&senha=senha-forte-1',
        );
        expect(semCookie.status, HttpStatus.unauthorized);
        expect(semCookie.corpo, contains('errar a senha'));
        final comCookie = await _pedir(
          cliente,
          'POST',
          base.resolve('/entrar'),
          form: 'usuario_id=${admin.id}&senha=senha-forte-1',
          aparelho: aparelho,
        );
        expect(comCookie.status, HttpStatus.seeOther, reason: comCookie.corpo);
        expect(_sessaoDe(comCookie), isNotNull);
      },
    );

    test('cinco senhas erradas bloqueiam com mensagem de senha', () async {
      _Resposta? ultima;
      for (var i = 0; i < Autenticacao.errosParaBloquear + 1; i++) {
        ultima = await _pedir(
          cliente,
          'POST',
          base.resolve('/entrar'),
          form: 'usuario_id=${admin.id}&senha=errada-$i-xx',
        );
      }
      final aviso = RegExp(r'<p class="porta__erro"[^>]*>(.*?)</p>')
          .firstMatch(ultima!.corpo)!
          .group(1)!;
      expect(aviso, contains('errar a senha'));
      expect(aviso, isNot(contains('PIN')));
    });
  });

  group('logado como administrador', () {
    test('vê o painel com o nome e o botão de sair', () async {
      final sessao = await entrarComoAdmin();
      final r = await _pedir(cliente, 'GET', base, sessao: sessao);
      expect(r.status, HttpStatus.ok);
      expect(r.corpo, contains('Nova aplicação'));
      expect(r.corpo, contains('Administradora Teste'));
      expect(r.corpo, contains('action="/sair"'));
      expect(r.corpo, contains('rel="manifest"'));
    });

    test('grava cadastro', () async {
      final sessao = await entrarComoAdmin();
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/cadastro-area'),
        form: 'nome=Area+Nova',
        sessao: sessao,
      );
      expect(r.status, HttpStatus.seeOther);
      expect(r.location, contains('ok='));
      expect(await repos.areas.buscarPorNome('Area Nova'), isNotNull);
    });

    test('/entrar já logado volta para o painel', () async {
      final sessao = await entrarComoAdmin();
      final r = await _pedir(
        cliente,
        'GET',
        base.resolve('/entrar'),
        sessao: sessao,
      );
      expect(r.status, HttpStatus.seeOther);
      expect(r.location, '/');
    });

    test('sair apaga o cookie', () async {
      final sessao = await entrarComoAdmin();
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/sair'),
        sessao: sessao,
      );
      expect(r.status, HttpStatus.seeOther);
      expect(r.cookies.single, contains('Max-Age=0'));
      expect(_sessaoDe(r), isNull);
    });

    test('a sessão do administrador vence em 12 horas', () async {
      final repo = CampoRepositoryMemoria();
      var agora = DateTime(2026, 12, 20, 8);
      final auth = Autenticacao(
        repo,
        chaveAssinatura: 'chave-de-teste-com-16-letras',
        agora: () => agora,
        voltas: 10,
      );
      final chefe = await auth.criarUsuario(
        nome: 'Chefe Teste',
        papel: PapelUsuario.administrador,
        segredo: 'senha-forte-2',
      );
      final peao = await auth.criarUsuario(
        nome: 'Beltrano Teste',
        papel: PapelUsuario.trabalhador,
        segredo: '654321',
      );
      final sChefe = await auth.entrar(chefe.id!, 'senha-forte-2');
      final sPeao = await auth.entrar(peao.id!, '654321');
      agora = agora.add(const Duration(hours: 11));
      expect(await auth.usuarioDaSessao(sChefe), isNotNull);
      agora = agora.add(const Duration(hours: 2));
      expect(await auth.usuarioDaSessao(sChefe), isNull);
      expect(await auth.usuarioDaSessao(sPeao), isNotNull);
      expect(
        Autenticacao.segundosParaVencer(sPeao, agora),
        Autenticacao.duracaoDaSessao.inSeconds - 13 * 3600,
      );
    });
  });

  group('trabalhador logado', () {
    test('a raiz leva ao caderno do campo e o painel pede senha', () async {
      final login = await _pedir(
        cliente,
        'POST',
        base.resolve('/campo/api/entrar'),
        json: jsonEncode({'usuarioId': trabalhador.id, 'segredo': '123456'}),
      );
      expect(login.status, HttpStatus.ok);
      expect(login.cookies, hasLength(2));
      for (final cookie in login.cookies) {
        expect(cookie, contains('Secure'));
      }
      final sessao = _sessaoDe(login)!;

      final raiz = await _pedir(cliente, 'GET', base, sessao: sessao);
      expect(raiz.status, HttpStatus.seeOther);
      expect(raiz.location, '/campo/');

      // Aba do painel: o trabalhador volta para o caderno dele.
      final aba = await _pedir(
        cliente,
        'GET',
        base.resolve('/?aba=cadastros'),
        sessao: sessao,
      );
      expect(aba.status, HttpStatus.seeOther);
      expect(aba.location, '/campo/');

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
        form: 'nome=Area+Do+Peao',
        sessao: sessao,
      );
      expect(acao.status, HttpStatus.unauthorized);
      expect(await repos.areas.buscarPorNome('Area Do Peao'), isNull);
    });
  });

  group('endereço e outro site', () {
    test('aceita o domínio e recusa outro endereço', () async {
      final certo = await _pedir(
        cliente,
        'GET',
        base.resolve('/entrar'),
        cabecalhos: {'host': 'fazenda.example.com'},
      );
      expect(certo.status, HttpStatus.ok);
      final errado = await _pedir(
        cliente,
        'GET',
        base.resolve('/entrar'),
        cabecalhos: {'host': 'golpe.example.net'},
      );
      expect(errado.status, HttpStatus.forbidden);
    });

    test('com dois domínios (novo e antigo), os dois abrem o site', () async {
      final doisEnderecos = ServidorPainel(
        ResultadoInicializacaoBanco(
          repositorios: Repositorios.memoria(avisoOffline: 'teste'),
          modo: ModoConexaoBanco.mysqlOfflineFallback,
          mensagemStatus: 'teste',
          instrucaoReconexao: '',
        ),
        chaveSessaoCampo: 'chave-de-teste-com-16-letras',
        dominios: {'fazenda.example.com', 'antigo.duckdns.org'},
        apk: const ConfiguracaoApk(
          pacote: 'br.com.systemagro.app',
          impressoes: [_impressao],
        ),
      );
      await doisEnderecos.iniciar(porta: 0);
      final outro = Uri.parse(doisEnderecos.url!);
      try {
        for (final host in ['fazenda.example.com', 'antigo.duckdns.org']) {
          for (final caminho in [
            '/entrar',
            '/campo/',
            '/.well-known/assetlinks.json',
          ]) {
            final r = await _pedir(
              cliente,
              'GET',
              outro.resolve(caminho),
              cabecalhos: {'host': host},
            );
            expect(r.status, HttpStatus.ok, reason: '$host$caminho');
          }
        }
        final golpe = await _pedir(
          cliente,
          'GET',
          outro.resolve('/entrar'),
          cabecalhos: {'host': 'golpe.example.net'},
        );
        expect(golpe.status, HttpStatus.forbidden);
        // Um endereço do site não manda formulário para o outro.
        final cruzado = await _pedir(
          cliente,
          'POST',
          outro.resolve('/entrar'),
          form: 'usuario_id=1&senha=qualquer',
          cabecalhos: {
            'host': 'fazenda.example.com',
            'origin': 'https://antigo.duckdns.org',
          },
        );
        expect(cruzado.status, HttpStatus.forbidden);
      } finally {
        await doisEnderecos.fechar();
      }
    });

    test('formulário de senha vindo de outro site é recusado', () async {
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/entrar'),
        form: 'usuario_id=${admin.id}&senha=senha-forte-1',
        cabecalhos: {
          'host': 'fazenda.example.com',
          'origin': 'https://golpe.example.net',
        },
      );
      expect(r.status, HttpStatus.forbidden);
      expect(_sessaoDe(r), isNull);
    });

    test('formulário do próprio site passa', () async {
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/entrar'),
        form: 'usuario_id=${admin.id}&senha=senha-forte-1',
        cabecalhos: {
          'host': 'fazenda.example.com',
          'origin': 'https://fazenda.example.com',
          'sec-fetch-site': 'same-origin',
        },
      );
      expect(r.status, HttpStatus.seeOther);
    });
  });

  // A Cloudflare guarda sozinha o que termina em .csv, .css, .js etc. e vem
  // sem Cache-Control, e entrega a quem pedir, com ou sem login.
  group('o que fica guardado no caminho (Cloudflare)', () {
    test('nada com dados da fazenda pode ser guardado', () async {
      final sessao = await entrarComoAdmin();
      for (final caminho in [
        '/',
        '/entrar',
        '/compras',
        '/compras/',
        '/compras/api/exportar.csv',
        '/compras/api/resumo',
        '/compras/nao-existe.css',
        '/exportar/servicos.csv',
        '/exportar/despesas/nao-existe.csv',
        '/nao-existe.js',
        '/campo/',
        '/campo/nao-existe.png',
      ]) {
        final r = await _pedir(
          cliente,
          'GET',
          base.resolve(caminho),
          sessao: sessao,
        );
        expect(r.cache, 'no-store', reason: '$caminho (${r.status})');
      }
      final csv = await _pedir(
        cliente,
        'GET',
        base.resolve('/compras/api/exportar.csv'),
        sessao: sessao,
      );
      expect(csv.status, HttpStatus.ok);
      expect(csv.tipo?.mimeType, 'text/csv');
    });

    test('arquivo fixo vem com aviso para conferir se mudou', () async {
      for (final caminho in ['/assets/painel.css', '/campo/campo.css']) {
        final css = await _pedir(cliente, 'GET', base.resolve(caminho));
        expect(css.status, HttpStatus.ok, reason: caminho);
        expect(
          css.cache,
          anyOf('public, max-age=0, must-revalidate', 'no-store'),
          reason: caminho,
        );
      }
      final sw = await _pedir(cliente, 'GET', base.resolve('/sw.js'));
      expect(sw.cache, 'no-cache');
    });

    test('com a versão no nome fica guardado; versão velha não', () async {
      final celular = await _pedir(cliente, 'GET', base.resolve('/campo/'));
      final enderecos = [
        enderecoDoAtivo('painel.css'),
        enderecoDoAtivo('entrada.css'),
        for (final m in RegExp(
          r'(?:href|src)="((?:campo|celular)\.[0-9a-f]{8}\.(?:css|js))"',
        ).allMatches(celular.corpo))
          '/campo/${m.group(1)}',
      ];
      expect(enderecos, hasLength(4));
      for (final endereco in enderecos) {
        final r = await _pedir(cliente, 'GET', base.resolve(endereco));
        expect(r.status, HttpStatus.ok, reason: endereco);
        expect(
          r.cache,
          'public, max-age=31536000, immutable',
          reason: endereco,
        );
        // Quem ainda tem a página de antes recebe o arquivo de agora, mas ele
        // não pode ser guardado com o nome antigo.
        final velho = endereco.replaceFirst(
          RegExp(r'\.[0-9a-f]{8}\.'),
          '.00000000.',
        );
        final v = await _pedir(cliente, 'GET', base.resolve(velho));
        expect(v.status, HttpStatus.ok, reason: velho);
        expect(v.cache, 'no-store', reason: velho);
        expect(v.corpo, r.corpo, reason: velho);
      }
    });
  });

  group('app instalável', () {
    test('manifesto, ícones, service worker e página sem conexão', () async {
      final m = await _pedir(
        cliente,
        'GET',
        base.resolve('/manifest.webmanifest'),
      );
      expect(m.status, HttpStatus.ok);
      expect(m.tipo?.mimeType, 'application/manifest+json');
      final manifesto = jsonDecode(m.corpo) as Map<String, dynamic>;
      expect(manifesto['start_url'], '/');
      expect(manifesto['display'], 'standalone');
      final icones = (manifesto['icons'] as List).cast<Map<String, dynamic>>();
      expect(icones.any((i) => i['purpose'] == 'maskable'), isTrue);
      for (final icone in icones) {
        final r = await _pedir(
          cliente,
          'GET',
          base.resolve(icone['src'] as String),
        );
        expect(r.status, HttpStatus.ok, reason: icone['src'] as String);
        expect(r.tipo?.mimeType, 'image/png');
      }

      final sw = await _pedir(cliente, 'GET', base.resolve('/sw.js'));
      expect(sw.status, HttpStatus.ok);
      expect(sw.corpo, contains(versaoDoApp));
      expect(sw.corpo, contains('"/campo/"'));
      expect(sw.corpo, isNot(contains('__VERSAO__')));

      final semSinal = await _pedir(cliente, 'GET', base.resolve('/offline'));
      expect(semSinal.status, HttpStatus.ok);
      expect(semSinal.corpo, contains('Sem conexão'));
    });

    test('tudo o que o service worker guarda existe sem login', () async {
      for (final caminho in arquivosGuardadosNoAparelho) {
        final r = await _pedir(cliente, 'GET', base.resolve(caminho));
        expect(r.status, HttpStatus.ok, reason: caminho);
      }
    });

    test('as telas do campo vêm ligadas ao app instalável', () async {
      final r = await _pedir(cliente, 'GET', base.resolve('/campo/'));
      expect(r.status, HttpStatus.ok);
      expect(r.corpo, contains('rel="manifest"'));
      expect(r.corpo, contains('/registrar-sw.js'));
    });

    test('assetlinks.json prova que o APK é deste site', () async {
      final r = await _pedir(
        cliente,
        'GET',
        base.resolve('/.well-known/assetlinks.json'),
      );
      expect(r.status, HttpStatus.ok);
      final lista = jsonDecode(r.corpo) as List;
      final alvo = (lista.single as Map)['target'] as Map;
      expect(alvo['package_name'], 'br.com.systemagro.app');
      expect(alvo['sha256_cert_fingerprints'], [_impressao]);
    });
  });

  group('ConfiguracaoApk.deValores', () {
    test('lê pacote e impressões', () {
      final apk = ConfiguracaoApk.deValores({
        'APK_PACOTE': 'br.com.systemagro.app',
        'APK_SHA256': '${_impressao.toLowerCase()}, $_impressao',
      });
      expect(apk, isNotNull);
      expect(apk!.impressoes, [_impressao, _impressao]);
    });

    test('recusa formato errado', () {
      expect(ConfiguracaoApk.deValores({}), isNull);
      expect(
        ConfiguracaoApk.deValores({
          'APK_PACOTE': 'semponto',
          'APK_SHA256': _impressao,
        }),
        isNull,
      );
      expect(
        ConfiguracaoApk.deValores({
          'APK_PACOTE': 'br.com.systemagro.app',
          'APK_SHA256': 'AB:CD',
        }),
        isNull,
      );
    });
  });

  test('mensagens do login falam em senha', () {
    expect(
      mensagemDeLoginDoPainel('Usuário ou PIN errado.'),
      'Nome ou senha errados.',
    );
    expect(
      mensagemDeLoginDoPainel(
        'Acesso travado por muitos PINs errados. Peça ao administrador '
        'um PIN novo.',
      ),
      contains('senhas erradas'),
    );
  });
}
