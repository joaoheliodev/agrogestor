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

  test('no IPv6, trocar de IP na mesma rede não foge do limite', () async {
    for (var i = 0; i < Autenticacao.errosPorEndereco; i++) {
      await expectLater(
        a.auth.entrar(
          999,
          '0000',
          origem: '2001:db8:1:2::${(i + 1).toRadixString(16)}',
        ),
        throwsA(isA<AcessoNegadoException>()),
      );
    }
    await expectLater(
      a.auth.entrar(
        a.trabalhador.id!,
        '123456',
        origem: '2001:db8:1:2:aaaa:bbbb:cccc:dddd',
      ),
      throwsA(
        isA<AcessoNegadoException>().having(
          (e) => e.mensagem,
          'mensagem',
          contains('Muitas tentativas'),
        ),
      ),
    );
    // Outra casa (outra rede) continua entrando.
    expect(
      await a.auth.entrar(
        a.trabalhador.id!,
        '123456',
        origem: '2001:db8:1:3::1',
      ),
      isNotEmpty,
    );
  });

  test('enderecoParaContar junta só a rede do IPv6 da internet', () {
    for (final (origem, esperado) in [
      ('177.10.20.30', '177.10.20.30'),
      ('2804:14c:87b1:8e2f:1:2:3:4', '2804:14c:87b1:8e2f::/64'),
      ('2804:14C:87B1:8E2F::9', '2804:14c:87b1:8e2f::/64'),
      ('2606:4700::1', '2606:4700:0:0::/64'),
      // Rede local: todos os aparelhos têm a mesma rede, conta um por um.
      ('fe80::1', 'fe80::1'),
      ('fd00::12', 'fd00::12'),
      ('::1', '::1'),
      ('::ffff:177.10.20.30', '::ffff:177.10.20.30'),
      ('', ''),
      ('não é IP', 'não é IP'),
    ]) {
      expect(Autenticacao.enderecoParaContar(origem), esperado);
    }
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

  test('nome que muda no que a pessoa não vê também é o mesmo', () async {
    Future<void> criar(String nome) => a.auth.criarUsuario(
      nome: nome,
      papel: PapelUsuario.trabalhador,
      segredo: '654321',
    );
    await criar('São José');
    for (final nome in [
      'Sao Jose',
      'SÃO  JOSÉ',
      ' são josé ',
      '\u202eSão Jo\u200bsé',
    ]) {
      await expectLater(
        criar(nome),
        throwsA(
          isA<DadoInvalidoException>().having(
            (e) => e.motivo,
            'motivo',
            'já existe "São José"',
          ),
        ),
      );
    }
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
