import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:test/test.dart';

import 'ajuda_campo.dart';

/// Cookie de aparelho (OWASP): quem chuta PIN pela internet não consegue
/// deixar a pessoa fora do aparelho em que ela já entrou.
void main() {
  late AmbienteCampo a;
  setUp(() async => a = await AmbienteCampo.criar());

  Matcher negado(String trecho) => throwsA(
    isA<AcessoNegadoException>().having(
      (e) => e.mensagem,
      'mensagem',
      contains(trecho),
    ),
  );

  /// Entra com o segredo certo e devolve o cookie de aparelho novo.
  Future<String> lembrar(
    UsuarioCampo u,
    String segredo, {
    String? aparelho,
  }) async {
    final sessao = await a.auth.entrar(u.id!, segredo, aparelho: aparelho);
    return a.auth.aparelhoDepoisDeEntrar(sessao, aparelho)!;
  }

  /// Quem está na internet erra 5 vezes de 5 endereços diferentes e espera
  /// o bloqueio passar, [vezes] vezes.
  Future<void> ataqueDeFora(UsuarioCampo u, int vezes) async {
    for (var b = 0; b < vezes; b++) {
      for (var i = 0; i < Autenticacao.errosParaBloquear; i++) {
        try {
          await a.auth.entrar(
            u.id!,
            '000000',
            origem: '203.0.113.${b * 5 + i}',
          );
        } on AcessoNegadoException {
          // esperado
        }
      }
      final ate = u.bloqueadoAte;
      if (ate != null && ate.isAfter(a.agora)) {
        a.agora = ate.add(const Duration(seconds: 1));
      }
    }
  }

  test('ataque de fora trava a conta, mas o celular de sempre entra', () async {
    final aparelho = await lembrar(a.trabalhador, '123456');
    await ataqueDeFora(a.trabalhador, Autenticacao.bloqueiosParaTravar);
    expect(Autenticacao.travado(a.trabalhador), isTrue);

    // Celular novo (sem o cookie): travado, como antes.
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456'),
      negado('travado'),
    );
    // Celular de sempre: entra.
    final sessao = await a.auth.entrar(
      a.trabalhador.id!,
      '123456',
      aparelho: aparelho,
    );
    expect((await a.auth.usuarioDaSessao(sessao))?.nome, 'Zé');
    // Entrar no aparelho conhecido não destrava a conta para os outros: o
    // administrador ainda vê o alerta e decide trocar o PIN.
    expect(Autenticacao.travado(a.trabalhador), isTrue);
    expect(await a.auth.usuariosComAlerta(), hasLength(1));
  });

  test('bloqueio da conta não vale no aparelho conhecido', () async {
    final aparelho = await lembrar(a.trabalhador, '123456');
    await ataqueDeFora(a.trabalhador, 1);
    a.agora = a.agora.subtract(const Duration(seconds: 2));
    expect(a.trabalhador.bloqueadoAte!.isAfter(a.agora), isTrue);
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456'),
      negado('bloqueado'),
    );
    expect(
      await a.auth.entrar(a.trabalhador.id!, '123456', aparelho: aparelho),
      isNotEmpty,
    );
  });

  test('erros no aparelho conhecido bloqueiam só aquele aparelho', () async {
    final aparelho = await lembrar(a.trabalhador, '123456');
    Future<void> errar5() async {
      for (var i = 0; i < Autenticacao.errosParaBloquear; i++) {
        await expectLater(
          a.auth.entrar(a.trabalhador.id!, '000000', aparelho: aparelho),
          negado('Usuário ou PIN errado'),
        );
      }
    }

    await errar5();
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456', aparelho: aparelho),
      negado('bloqueado neste aparelho'),
    );
    // A conta continua livre: outro aparelho entra.
    expect(a.trabalhador.bloqueadoAte, isNull);
    expect(a.trabalhador.tentativasErradas, 0);
    expect(await a.auth.entrar(a.trabalhador.id!, '123456'), isNotEmpty);

    // Depois de 15 minutos o aparelho volta; o próximo bloqueio dura o dobro.
    a.agora = a.agora.add(const Duration(minutes: 16));
    await errar5();
    a.agora = a.agora.add(const Duration(minutes: 16));
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456', aparelho: aparelho),
      negado('bloqueado neste aparelho'),
    );
    a.agora = a.agora.add(const Duration(minutes: 15));
    expect(
      await a.auth.entrar(a.trabalhador.id!, '123456', aparelho: aparelho),
      isNotEmpty,
    );
    // Acertou: os erros do aparelho zeram.
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '000000', aparelho: aparelho),
      negado('Usuário ou PIN errado'),
    );
    expect(
      await a.auth.entrar(a.trabalhador.id!, '123456', aparelho: aparelho),
      isNotEmpty,
    );
  });

  test('administrador nunca trava e o bloqueio dele para em 1 hora', () async {
    await ataqueDeFora(a.admin, 12);
    expect(a.admin.bloqueios, 12);
    expect(Autenticacao.travado(a.admin), isFalse);
    // O último bloqueio durou no máximo 1 hora.
    expect(
      Autenticacao.duracaoDoProximoBloqueio(a.admin),
      Autenticacao.bloqueioMaximoAdministrador,
    );
    expect(
      await a.auth.entrar(a.admin.id!, 'senha-forte', origem: '198.51.100.7'),
      isNotEmpty,
    );
    expect(a.admin.bloqueios, 0);
  });

  test('administrador no aparelho conhecido respeita teto de 1 hora', () async {
    final aparelho = await lembrar(a.admin, 'senha-forte');
    for (var b = 0; b < 5; b++) {
      for (var i = 0; i < Autenticacao.errosParaBloquear; i++) {
        try {
          await a.auth.entrar(a.admin.id!, 'errada-mesmo', aparelho: aparelho);
        } on AcessoNegadoException {
          // esperado
        }
      }
      // 1h + 1s sempre deve bastar para desbloquear o administrador.
      a.agora = a.agora.add(
        Autenticacao.bloqueioMaximoAdministrador + const Duration(seconds: 1),
      );
    }
    expect(
      await a.auth.entrar(a.admin.id!, 'senha-forte', aparelho: aparelho),
      isNotEmpty,
    );
  });

  test('poda global de erros por IP ao passar de 1000 endereços', () async {
    for (var i = 0; i < 1005; i++) {
      try {
        await a.auth.entrar(
          999,
          '000000',
          origem: '198.51.${i ~/ 256}.${i % 256}',
        );
      } on AcessoNegadoException {
        // esperado
      }
    }
    a.agora = a.agora.add(
      Autenticacao.tempoDeBloqueio + const Duration(seconds: 1),
    );
    await expectLater(
      a.auth.entrar(999, '000000', origem: '203.0.113.250'),
      negado('Usuário ou PIN errado'),
    );
  });

  test('trabalhador continua com bloqueio que dobra', () {
    final u = UsuarioCampo(
      nome: 'Teste',
      papel: PapelUsuario.trabalhador,
      segredoHash: 'x',
    );
    expect(
      Autenticacao.duracaoDoProximoBloqueio(u),
      Autenticacao.tempoDeBloqueio,
    );
    u.bloqueios = 4;
    expect(
      Autenticacao.duracaoDoProximoBloqueio(u),
      Autenticacao.tempoDeBloqueio * 16,
    );
    // Número enorme de bloqueios não estoura a conta.
    u.bloqueios = 1000;
    expect(Autenticacao.duracaoDoProximoBloqueio(u).inDays, greaterThan(600));
  });

  test('trocar o PIN faz o aparelho ser desconhecido de novo', () async {
    final aparelho = await lembrar(a.trabalhador, '123456');
    await a.auth.trocarSegredo(a.trabalhador, '246810');
    a.trabalhador.bloqueadoAte = a.agora.add(const Duration(hours: 1));
    await a.campo.salvarUsuario(a.trabalhador);
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '246810', aparelho: aparelho),
      negado('bloqueado'),
    );
  });

  test('um aparelho lembra várias pessoas, até o limite', () async {
    var aparelho = await lembrar(a.trabalhador, '123456');
    aparelho = await lembrar(a.admin, 'senha-forte', aparelho: aparelho);
    expect(aparelho.split('~'), hasLength(2));

    for (final u in [a.trabalhador, a.admin]) {
      u.bloqueadoAte = a.agora.add(const Duration(hours: 1));
      await a.campo.salvarUsuario(u);
    }
    expect(
      await a.auth.entrar(a.trabalhador.id!, '123456', aparelho: aparelho),
      isNotEmpty,
    );
    expect(
      await a.auth.entrar(a.admin.id!, 'senha-forte', aparelho: aparelho),
      isNotEmpty,
    );

    // Entrar de novo troca o sinal da pessoa, sem repetir.
    final deNovo = a.auth.aparelhoDepoisDeEntrar(
      await a.auth.entrar(a.admin.id!, 'senha-forte', aparelho: aparelho),
      aparelho,
    )!;
    expect(deNovo.split('~'), hasLength(2));

    // Com mais gente que o limite, a mais antiga sai.
    final pessoas = <UsuarioCampo>[];
    for (var i = 0; i < Autenticacao.pessoasPorAparelho; i++) {
      pessoas.add(
        await a.auth.criarUsuario(
          nome: 'Pessoa $i',
          papel: PapelUsuario.trabalhador,
          segredo: '13579$i',
        ),
      );
    }
    var cheio = aparelho;
    for (final p in pessoas) {
      cheio = await lembrar(p, '13579${pessoas.indexOf(p)}', aparelho: cheio);
    }
    expect(cheio.split('~'), hasLength(Autenticacao.pessoasPorAparelho));
    // O trabalhador (o primeiro) foi esquecido; a última pessoa não.
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456', aparelho: cheio),
      negado('bloqueado'),
    );
    expect(
      await a.auth.entrar(
        pessoas.last.id!,
        '13579${pessoas.length - 1}',
        aparelho: cheio,
      ),
      isNotEmpty,
    );
  });

  test('sinal adulterado, de outra pessoa ou vencido não vale', () async {
    final aparelho = await lembrar(a.trabalhador, '123456');
    a.admin.bloqueadoAte = a.agora.add(const Duration(hours: 1));
    await a.campo.salvarUsuario(a.admin);
    a.trabalhador.bloqueadoAte = a.agora.add(const Duration(hours: 1));
    await a.campo.salvarUsuario(a.trabalhador);

    // Sinal do Zé não serve para o administrador.
    await expectLater(
      a.auth.entrar(a.admin.id!, 'senha-forte', aparelho: aparelho),
      negado('bloqueado'),
    );
    // Trocar o número do usuário quebra a assinatura.
    final partes = aparelho.split('.');
    final trocado = [partes[0], '${a.admin.id}', ...partes.skip(2)].join('.');
    await expectLater(
      a.auth.entrar(a.admin.id!, 'senha-forte', aparelho: trocado),
      negado('bloqueado'),
    );
    // Lixo e cookie gigante são ignorados.
    for (final lixo in ['', '~~~', 'a1.1.1.1.x.y', 'x' * 10000]) {
      await expectLater(
        a.auth.entrar(a.trabalhador.id!, '123456', aparelho: lixo),
        negado('bloqueado'),
      );
    }
    // A sessão não serve de sinal de aparelho, e o sinal não serve de sessão.
    final sessao = await a.auth.entrar(
      a.trabalhador.id!,
      '123456',
      aparelho: aparelho,
    );
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456', aparelho: sessao),
      negado('bloqueado'),
    );
    expect(await a.auth.usuarioDaSessao(aparelho), isNull);
    expect(a.auth.aparelhoDepoisDeEntrar(aparelho, null), isNull);
    expect(a.auth.aparelhoDepoisDeEntrar('lixo', aparelho), isNull);

    // Depois de um ano, o aparelho é esquecido.
    a.agora = a.agora.add(const Duration(days: 366));
    a.trabalhador.bloqueadoAte = a.agora.add(const Duration(hours: 1));
    await a.campo.salvarUsuario(a.trabalhador);
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456', aparelho: aparelho),
      negado('bloqueado'),
    );
  });

  test(
    'limite de 20 erros por endereço vale também no aparelho conhecido',
    () async {
      final aparelho = await lembrar(a.trabalhador, '123456');
      for (var i = 0; i < Autenticacao.errosPorEndereco; i++) {
        try {
          await a.auth.entrar(999, '000000', origem: '10.0.0.9');
        } on AcessoNegadoException {
          // esperado
        }
      }
      await expectLater(
        a.auth.entrar(
          a.trabalhador.id!,
          '123456',
          origem: '10.0.0.9',
          aparelho: aparelho,
        ),
        negado('Muitas tentativas erradas'),
      );
    },
  );

  test('confirmar a senha também usa o aparelho conhecido', () async {
    final aparelho = await lembrar(a.admin, 'senha-forte');
    a.admin.bloqueadoAte = a.agora.add(const Duration(hours: 1));
    await a.campo.salvarUsuario(a.admin);
    await expectLater(
      a.auth.confirmarSenha(a.admin.id!, 'senha-forte', motivo: 'teste'),
      negado('bloqueado'),
    );
    final u = await a.auth.confirmarSenha(
      a.admin.id!,
      'senha-forte',
      motivo: 'teste',
      aparelho: aparelho,
    );
    expect(u.nome, 'Chefe');
  });

  group('servidor do celular', () {
    Future<RespostaCampo> entrar(
      UsuarioCampo u,
      String segredo, {
      String? aparelho,
    }) => a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/entrar',
        corpo: jsonEncode({'usuarioId': u.id, 'segredo': segredo}),
        aparelho: aparelho,
      ),
    );

    test(
      'entrar devolve o cookie de aparelho e ele vence o bloqueio',
      () async {
        final primeira = await entrar(a.trabalhador, '123456');
        expect(primeira.status, 200);
        final aparelho = primeira.novoAparelho;
        expect(aparelho, isNotNull);

        a.trabalhador.bloqueadoAte = a.agora.add(const Duration(hours: 1));
        await a.campo.salvarUsuario(a.trabalhador);
        expect((await entrar(a.trabalhador, '123456')).status, 401);
        final segunda = await entrar(
          a.trabalhador,
          '123456',
          aparelho: aparelho,
        );
        expect(segunda.status, 200);
        expect(segunda.novaSessao, isNotNull);
        expect(segunda.novoAparelho, isNot(aparelho));

        // Sair não esquece o aparelho.
        final sair = await a.servidor.responder(
          const PedidoCampo('POST', '/api/sair'),
        );
        expect(sair.novaSessao, '');
        expect(sair.novoAparelho, isNull);
      },
    );

    test('cookie de aparelho é HttpOnly, SameSite=Strict e dura um ano', () {
      final texto = textoDoCookieDeAparelho('a1.x', seguro: true);
      expect(texto, startsWith('$cookieAparelho=a1.x; Path=/; HttpOnly;'));
      expect(texto, contains('SameSite=Strict'));
      expect(texto, contains('Max-Age=31536000'));
      expect(texto, endsWith('; Secure'));
      expect(
        textoDoCookieDeAparelho('a1.x', seguro: false),
        isNot(contains('Secure')),
      );
    });

    test('pelo HTTP: o navegador guarda e devolve o cookie', () async {
      await a.servidor.iniciar(porta: 0);
      addTearDown(a.servidor.fechar);
      final cliente = HttpClient();
      addTearDown(cliente.close);
      Future<HttpClientResponse> post(String? aparelho) async {
        final pedido = await cliente.post(
          '127.0.0.1',
          a.servidor.porta!,
          '/api/entrar',
        );
        pedido.headers.contentType = ContentType.json;
        if (aparelho != null) {
          pedido.cookies.add(Cookie(cookieAparelho, aparelho));
        }
        pedido.write(
          jsonEncode({'usuarioId': a.trabalhador.id, 'segredo': '123456'}),
        );
        return pedido.close();
      }

      final r1 = await post(null);
      await r1.drain<void>();
      expect(r1.statusCode, 200);
      final cookie = r1.cookies.singleWhere((c) => c.name == cookieAparelho);
      expect(cookie.httpOnly, isTrue);

      // Duas pessoas no mesmo cookie (com "~") passam pelo HTTP.
      final sessaoAdmin = await a.auth.entrar(a.admin.id!, 'senha-forte');
      final dois = a.auth.aparelhoDepoisDeEntrar(sessaoAdmin, cookie.value)!;
      expect(dois, contains('~'));
      a.trabalhador.bloqueadoAte = a.agora.add(const Duration(hours: 1));
      await a.campo.salvarUsuario(a.trabalhador);
      final r2 = await post(dois);
      await r2.drain<void>();
      expect(r2.statusCode, 200);
      final r3 = await post(null);
      await r3.drain<void>();
      expect(r3.statusCode, 401);
    });
  });
}
