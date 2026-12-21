import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../campo/ajuda_campo.dart';

void main() {
  late Directory pasta;
  late String caminhoOriginal;

  setUp(() {
    pasta = Directory.systemTemp.createTempSync('rastro_login_test_');
    caminhoOriginal = RegistroSeguranca.caminho;
    RegistroSeguranca.caminho = '${pasta.path}/seguranca.log';
  });

  tearDown(() {
    RegistroSeguranca.caminho = caminhoOriginal;
    if (pasta.existsSync()) {
      pasta.deleteSync(recursive: true);
    }
  });

  List<Map<String, dynamic>> lerEventos() {
    final arq = File(RegistroSeguranca.caminho);
    if (!arq.existsSync()) return const [];
    return [
      for (final linha in arq.readAsLinesSync())
        if (linha.trim().isNotEmpty) jsonDecode(linha) as Map<String, dynamic>,
    ];
  }

  String lerTextoBruto() {
    final arq = File(RegistroSeguranca.caminho);
    return arq.existsSync() ? arq.readAsStringSync() : '';
  }

  test(
    'login_ok grava aparelho_conhecido false e depois true (celular)',
    () async {
      final a = await AmbienteCampo.criar();

      final r1 = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/entrar',
          corpo: jsonEncode({
            'usuarioId': a.trabalhador.id,
            'segredo': '123456',
          }),
          origem: '203.0.113.10',
        ),
      );
      expect(r1.status, 200);
      expect(r1.novoAparelho, isNotNull);

      final r2 = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/entrar',
          corpo: jsonEncode({
            'usuarioId': a.trabalhador.id,
            'segredo': '123456',
          }),
          origem: '203.0.113.11',
          aparelho: r1.novoAparelho,
        ),
      );
      expect(r2.status, 200);

      final logins = lerEventos()
          .where((e) => e['evento'] == 'login_ok')
          .toList();
      expect(logins, hasLength(2));
      expect(logins[0]['aparelho_conhecido'], isFalse);
      expect(logins[1]['aparelho_conhecido'], isTrue);
    },
  );

  test(
    'injeção em usuarioId ou PIN grava formato_invalido sem vazar payload',
    () async {
      final a = await AmbienteCampo.criar();

      final rId = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/entrar',
          corpo: jsonEncode({'usuarioId': '1 OR 1=1', 'segredo': 'x'}),
          origem: '198.51.100.50',
        ),
      );
      expect(rId.status, 400);

      final rPin = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/entrar',
          corpo: jsonEncode({
            'usuarioId': a.trabalhador.id,
            'segredo': "777777' UNION SELECT segredo_hash -- ",
          }),
          origem: '198.51.100.50',
        ),
      );
      expect(rPin.status, 401);

      // Senha errada de administrador com letras continua como pin_errado.
      await expectLater(
        a.auth.entrar(
          a.admin.id!,
          'senha-com-letras!',
          origem: '198.51.100.50',
        ),
        throwsA(anything),
      );

      final bruto = lerTextoBruto();
      expect(bruto, isNot(contains('OR 1=1')));
      expect(bruto, isNot(contains('UNION SELECT')));
      expect(bruto, isNot(contains('segredo_hash')));
      expect(bruto, isNot(contains('senha-com-letras!')));

      final falhas = lerEventos()
          .where((e) => e['evento'] == 'login_falhou')
          .toList();
      expect(falhas, hasLength(3));
      expect(falhas[0]['motivo'], 'formato_invalido');
      expect(falhas[1]['motivo'], 'formato_invalido');
      expect(falhas[2]['motivo'], 'pin_errado');
    },
  );

  test('painel /entrar grava aparelho_conhecido e formato_invalido sem vazar payload', () async {
    final repos = Repositorios.memoria(avisoOffline: 'teste');
    final statusBanco = ResultadoInicializacaoBanco(
      repositorios: repos,
      modo: ModoConexaoBanco.mysqlOfflineFallback,
      mensagemStatus: 'teste',
      instrucaoReconexao: '',
    );
    final painel = ServidorPainel(
      statusBanco,
      chaveSessaoCampo: 'chave-de-teste-com-16-letras',
      dominios: {'painel.exemplo'},
    );
    final admin = await painel.autenticacaoCampo.criarUsuario(
      nome: 'Admin Painel Teste',
      papel: PapelUsuario.administrador,
      segredo: 'senha-admin-123',
    );
    await painel.iniciar(porta: 0);
    final cliente = HttpClient();
    try {
      final base = Uri.parse(painel.url!);
      Future<HttpClientResponse> postEntrar(
        String body, {
        String? aparelho,
      }) async {
        final req = await cliente.postUrl(base.resolve('/entrar'));
        req.followRedirects = false;
        req.headers.set(HttpHeaders.hostHeader, 'painel.exemplo');
        req.headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
        );
        if (aparelho != null) {
          req.headers.set(
            HttpHeaders.cookieHeader,
            '$cookieAparelho=$aparelho',
          );
        }
        req.write(body);
        return req.close();
      }

      // Tentativa de injeção no usuario_id
      final rInj = await postEntrar(
        'usuario_id=${Uri.encodeQueryComponent("1' OR '1'='1")}&senha=abc',
      );
      await rInj.drain<void>();
      expect(rInj.statusCode, HttpStatus.unauthorized);

      // Primeiro login: aparelho_conhecido = false
      final r1 = await postEntrar(
        'usuario_id=${admin.id}&senha=senha-admin-123',
      );
      await r1.drain<void>();
      expect(r1.statusCode, HttpStatus.seeOther);
      final cookieLinha = r1.headers[HttpHeaders.setCookieHeader]!.firstWhere(
        (l) => l.startsWith('$cookieAparelho='),
      );
      final valorAp = cookieLinha
          .split(';')
          .first
          .split('=')
          .sublist(1)
          .join('=');

      // Segundo login com cookie: aparelho_conhecido = true
      final r2 = await postEntrar(
        'usuario_id=${admin.id}&senha=senha-admin-123',
        aparelho: valorAp,
      );
      await r2.drain<void>();
      expect(r2.statusCode, HttpStatus.seeOther);

      expect(lerTextoBruto(), isNot(contains("1' OR '1'='1")));
      expect(lerTextoBruto(), isNot(contains('senha-admin-123')));

      final eventos = lerEventos();
      final falha = eventos.firstWhere((e) => e['evento'] == 'login_falhou');
      expect(falha['motivo'], 'formato_invalido');
      final logins = eventos.where((e) => e['evento'] == 'login_ok').toList();
      expect(logins, hasLength(2));
      expect(logins[0]['aparelho_conhecido'], isFalse);
      expect(logins[1]['aparelho_conhecido'], isTrue);
    } finally {
      cliente.close(force: true);
      await painel.fechar();
    }
  });
}
