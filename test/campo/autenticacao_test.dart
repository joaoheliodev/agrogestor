import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:test/test.dart';

import 'ajuda_campo.dart';

void main() {
  late AmbienteCampo a;
  setUp(() async => a = await AmbienteCampo.criar());

  test('entra com o PIN certo e a sessão devolve o usuário', () async {
    final sessao = await a.auth.entrar(a.trabalhador.id!, '123456');
    final u = await a.auth.usuarioDaSessao(sessao);
    expect(u?.nome, 'Zé');
  });

  test('PIN errado é recusado com mensagem para a tela', () {
    expect(
      a.auth.entrar(a.trabalhador.id!, '9999'),
      throwsA(isA<AcessoNegadoException>()),
    );
  });

  test('bloqueia depois de 5 erros e libera depois de 15 minutos', () async {
    for (var i = 0; i < 5; i++) {
      await expectLater(
        a.auth.entrar(a.trabalhador.id!, '0000'),
        throwsA(isA<AcessoNegadoException>()),
      );
    }
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456'),
      throwsA(
        isA<AcessoNegadoException>().having(
          (e) => e.mensagem,
          'mensagem',
          contains('bloqueado'),
        ),
      ),
    );
    a.agora = a.agora.add(const Duration(minutes: 16));
    expect(await a.auth.entrar(a.trabalhador.id!, '123456'), isNotEmpty);
  });

  test('limita tentativas erradas do mesmo aparelho', () async {
    for (var i = 0; i < Autenticacao.errosPorEndereco; i++) {
      await expectLater(
        a.auth.entrar(999, '0000', origem: '10.0.0.9'),
        throwsA(isA<AcessoNegadoException>()),
      );
    }
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456', origem: '10.0.0.9'),
      throwsA(isA<AcessoNegadoException>()),
    );
    expect(
      await a.auth.entrar(a.trabalhador.id!, '123456', origem: '10.0.0.10'),
      isNotEmpty,
    );
  });

  test('sessão alterada, vencida ou de usuário desativado não vale', () async {
    final sessao = await a.auth.entrar(a.trabalhador.id!, '123456');
    final partes = sessao.split('.');
    expect(partes, hasLength(5));
    // Troca o número do usuário e mantém a assinatura antiga.
    final trocada = [a.admin.id, ...partes.skip(1)].join('.');
    expect(await a.auth.usuarioDaSessao(trocada), isNull);
    // Duas entradas no mesmo segundo dão sessões diferentes.
    expect(await a.auth.entrar(a.trabalhador.id!, '123456'), isNot(sessao));
    expect(await a.auth.usuarioDaSessao('lixo'), isNull);

    a.trabalhador.ativo = false;
    await a.campo.salvarUsuario(a.trabalhador);
    expect(await a.auth.usuarioDaSessao(sessao), isNull);

    a.trabalhador.ativo = true;
    await a.campo.salvarUsuario(a.trabalhador);
    a.agora = a.agora.add(const Duration(days: 31));
    expect(await a.auth.usuarioDaSessao(sessao), isNull);
  });

  test('PIN precisa ter 4 a 6 números e senha 8 letras', () {
    expect(
      () => Autenticacao.validarSegredo(PapelUsuario.trabalhador, '12'),
      throwsA(isA<DadoInvalidoException>()),
    );
    expect(
      () => Autenticacao.validarSegredo(PapelUsuario.trabalhador, 'abcd'),
      throwsA(isA<DadoInvalidoException>()),
    );
    expect(
      () => Autenticacao.validarSegredo(PapelUsuario.administrador, 'curta'),
      throwsA(isA<DadoInvalidoException>()),
    );
  });

  test('não deixa criar dois usuários com o mesmo nome', () {
    expect(
      a.auth.criarUsuario(
        nome: 'zé',
        papel: PapelUsuario.trabalhador,
        segredo: '654321',
      ),
      throwsA(isA<DadoInvalidoException>()),
    );
  });

  Future<void> errar5() async {
    for (var i = 0; i < 5; i++) {
      await expectLater(
        a.auth.entrar(a.trabalhador.id!, '000000'),
        throwsA(isA<AcessoNegadoException>()),
      );
    }
  }

  test('cada bloqueio seguido dura o dobro e o 5º trava', () async {
    var duracao = Autenticacao.tempoDeBloqueio;
    for (var b = 1; b <= 4; b++) {
      await errar5();
      expect(a.trabalhador.bloqueios, b);
      expect(a.trabalhador.bloqueadoAte, a.agora.add(duracao));
      a.agora = a.trabalhador.bloqueadoAte!.add(const Duration(seconds: 1));
      duracao *= 2;
    }
    expect(await a.auth.usuariosComAlerta(), hasLength(1));
    await errar5();
    expect(Autenticacao.travado(a.trabalhador), isTrue);
    a.agora = a.agora.add(const Duration(days: 365));
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456'),
      throwsA(
        isA<AcessoNegadoException>().having(
          (e) => e.mensagem,
          'mensagem',
          contains('administrador'),
        ),
      ),
    );
    await a.auth.trocarSegredo(a.trabalhador, '246810');
    expect(await a.auth.entrar(a.trabalhador.id!, '246810'), isNotEmpty);
    expect(a.trabalhador.bloqueios, 0);
  });

  test('acesso certo zera os bloqueios seguidos', () async {
    await errar5();
    a.agora = a.agora.add(const Duration(minutes: 16));
    await a.auth.entrar(a.trabalhador.id!, '123456');
    expect(a.trabalhador.bloqueios, 0);
    expect(await a.auth.usuariosComAlerta(), isEmpty);
  });

  test('PIN de 4 números não serve mais para usuário novo', () {
    expect(
      () => Autenticacao.validarSegredo(PapelUsuario.trabalhador, '1234'),
      throwsA(isA<DadoInvalidoException>()),
    );
  });

  test('trocar o PIN derruba todas as sessões abertas', () async {
    final s1 = await a.auth.entrar(a.trabalhador.id!, '123456');
    final s2 = await a.auth.entrar(a.trabalhador.id!, '123456');
    await a.auth.trocarSegredo(a.trabalhador, '654321');
    expect(await a.auth.usuarioDaSessao(s1), isNull);
    expect(await a.auth.usuarioDaSessao(s2), isNull);
    final nova = await a.auth.entrar(a.trabalhador.id!, '654321');
    expect(await a.auth.usuarioDaSessao(nova), isNotNull);
  });
}
