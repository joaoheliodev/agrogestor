import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import 'cenario_galpao.dart';

Matcher _recusa(String trecho) => throwsA(
  isA<DadoInvalidoException>().having(
    (e) => e.frase,
    'frase',
    contains(trecho),
  ),
);

Matcher _pergunta(String trecho) => throwsA(
  isA<ValorForaDoComumException>().having(
    (e) => e.frase,
    'frase',
    contains(trecho),
  ),
);

/// As regras da contagem do galpão, iguais na memória e no MySQL.
void regrasDaContagem({
  required Repositorios Function() novos,
  String Function()? sufixo,
}) {
  late CenarioGalpao galpao;

  setUp(() async {
    galpao = await CenarioGalpao.criar(novos(), sufixo: sufixo?.call() ?? '');
  });

  /// Entraram 60 L no dia 1 e foram usados 18 L no dia 10: a conta dá 42 L.
  Future<void> com42Litros() async {
    await galpao.entrou(60, no: 1);
    await galpao.usou(18, no: 10);
  }

  group('o saldo', () {
    test(
      'sem contagem, continua sendo o que entrou menos o que usou',
      () async {
        await com42Litros();
        final item = await galpao.estoque();
        expect(item.saldoAtual, closeTo(42, 1e-9));
        expect(item.contagem, isNull);
        expect(item.entradasFisicas, closeTo(60, 1e-9));
      },
    );

    test('depois da contagem, passa a ser o contado', () async {
      await com42Litros();
      final previa = await galpao.contou(37.5);
      expect(previa.conferida.esperado, closeTo(42, 1e-9));
      expect(previa.conferida.faltou, closeTo(4.5, 1e-9));
      expect(previa.saldo, closeTo(37.5, 1e-9));

      final item = await galpao.estoque();
      expect(item.saldoAtual, closeTo(37.5, 1e-9));
      expect(item.contagem!.quantidade, 37.5);
      expect(item.contagem!.por, 'Secretária Teste');
      expect((item.entradasFisicas, item.consumoAplicado), (0, 0));
    });

    test('e anda com o que entra e o que é usado depois dela', () async {
      await com42Litros();
      await galpao.contou(37.5, no: 12);
      await galpao.entrou(10, no: 13);
      await galpao.usou(5, no: 14);
      final item = await galpao.estoque();
      expect(item.saldoAtual, closeTo(42.5, 1e-9));
      expect(item.entradasFisicas, closeTo(10, 1e-9));
      expect(item.consumoAplicado, closeTo(5, 1e-9));
    });

    test('a contagem de um produto não mexe no outro', () async {
      await com42Litros();
      await galpao.entrou(300, no: 2, produto: galpao.adubo, unidade: 'kg');
      await galpao.contou(37.5);
      expect(
        await galpao.saldo(produto: galpao.adubo, medida: 'kg'),
        closeTo(300, 1e-9),
      );
    });

    test('litro e quilo do mesmo produto são contados à parte', () async {
      await galpao.entrou(20, no: 1);
      await galpao.entrou(50, no: 1, unidade: 'kg');
      await galpao.contou(18);
      expect(await galpao.saldo(), closeTo(18, 1e-9));
      expect(await galpao.saldo(medida: 'kg'), closeTo(50, 1e-9));
    });

    test('contar em mL, g ou tonelada vira a medida do galpão', () async {
      expect((await galpao.contou(7500, unidade: 'mL')).saldo, 7.5);
      expect(
        (await galpao.contou(
          1.2,
          unidade: 'ton',
          produto: galpao.adubo,
        )).contagem.quantidade,
        1200,
      );
      expect(await galpao.saldo(), closeTo(7.5, 1e-9));
      expect(
        await galpao.saldo(produto: galpao.adubo, medida: 'kg'),
        closeTo(1200, 1e-9),
      );
    });

    test('contar zero quer dizer que acabou', () async {
      await com42Litros();
      await galpao.contou(0);
      final item = await galpao.estoque();
      expect(item.saldoAtual, closeTo(0, 1e-9));
      expect(item.situacao, SituacaoEstoque.estoqueBaixo);
    });

    test('produto que nunca entrou nem saiu pode ser contado', () async {
      final previa = await galpao.contou(12);
      expect(previa.conferida.esperado, isNull);
      expect(previa.conferida.faltou, 0);
      expect(await galpao.saldo(), closeTo(12, 1e-9));
    });

    test('conta do sistema negativa: a contagem acerta', () async {
      await galpao.usou(18, no: 10);
      final previa = await galpao.contou(5);
      expect(previa.conferida.esperado, closeTo(-18, 1e-9));
      expect(previa.conferida.faltou, 0);
      expect(await galpao.saldo(), closeTo(5, 1e-9));
    });

    test('o planejado continua descontando do que sobra', () async {
      await com42Litros();
      await galpao.usou(40, no: 19, aplicada: false);
      await galpao.contou(37.5);
      final item = await galpao.estoque();
      expect(item.reservadoPendente, closeTo(40, 1e-9));
      expect(item.saldoAposReservado, closeTo(-2.5, 1e-9));
      expect(item.situacao, SituacaoEstoque.faltaRepor);
    });
  });

  group('no dia da contagem', () {
    test('depois do serviço, o que foi usado nele já saiu', () async {
      await com42Litros();
      await galpao.usou(6, no: 15);
      final previa = await galpao.contou(36, no: 15);
      expect(previa.conferida.bateu, isTrue);
      expect(await galpao.saldo(), closeTo(36, 1e-9));
    });

    test('antes do serviço, o que foi usado nele ainda vai sair', () async {
      await com42Litros();
      await galpao.usou(6, no: 15);
      final previa = await galpao.contou(42, no: 15, antes: true);
      expect(previa.conferida.bateu, isTrue);
      expect(previa.saldo, closeTo(36, 1e-9));
      expect(await galpao.saldo(), closeTo(36, 1e-9));
    });

    test(
      'o que já entrou hoje está na conta, e o que chega depois soma',
      () async {
        await com42Litros();
        await galpao.entrou(8, no: 20);
        for (final antes in [true, false]) {
          final previa = await galpao.contou(49, antes: antes);
          expect(previa.conferida.esperado, closeTo(antes ? 50 : 49, 1e-9));
          expect(previa.conferida.entrouNoDia, antes ? 8 : 0);
          expect(previa.saldo, closeTo(49, 1e-9));
        }
        await galpao.entrou(20, no: 20);
        expect(await galpao.saldo(), closeTo(69, 1e-9));
      },
    );

    test('num dia que passou, o caminhão veio depois do "antes"', () async {
      await com42Litros();
      await galpao.entrou(8, no: 15);
      expect((await galpao.previa(42, no: 15, antes: true)).saldo, 50);
      expect((await galpao.previa(50, no: 15)).saldo, 50);
    });

    test('contar de novo no mesmo dia: vale a última', () async {
      await com42Litros();
      await galpao.contou(37.5);
      final denovo = await galpao.contou(40);
      expect(denovo.conferida.esperado, closeTo(37.5, 1e-9));
      expect(await galpao.saldo(), closeTo(40, 1e-9));
    });

    test('contou de manhã e de novo à tarde: vale a da tarde', () async {
      await com42Litros();
      await galpao.contou(42, no: 15, antes: true);
      await galpao.usou(6, no: 15);
      final tarde = await galpao.contou(34, no: 15);
      expect(tarde.conferida.esperado, closeTo(36, 1e-9));
      expect(tarde.conferida.faltou, closeTo(2, 1e-9));
      expect(await galpao.saldo(), closeTo(34, 1e-9));
    });
  });

  group('anotação atrasada do celular', () {
    test('de antes da contagem não desconta de novo', () async {
      await com42Litros();
      await galpao.contou(37.5);
      expect((await galpao.contagens()).single.faltou, closeTo(4.5, 1e-9));

      await galpao.usou(4.5, no: 18);

      expect(await galpao.saldo(), closeTo(37.5, 1e-9));
      final conferida = (await galpao.contagens()).single;
      expect(conferida.bateu, isTrue, reason: 'a falta estava explicada');
      expect(await galpao.faltas(), isEmpty);
    });

    test('de depois da contagem desconta', () async {
      await com42Litros();
      await galpao.contou(37.5, no: 15);
      await galpao.usou(4.5, no: 18);
      expect(await galpao.saldo(), closeTo(33, 1e-9));
    });
  });

  group('não aceita', () {
    test('dia que ainda não chegou', () async {
      await expectLater(galpao.contou(5, no: 21), _recusa('ainda não chegou'));
    });

    test('dia antes da última contagem', () async {
      await galpao.contou(12, no: 15);
      await expectLater(
        galpao.contou(12, no: 14),
        _recusa('já foi contado depois disso, em 15/12/2026'),
      );
      await expectLater(
        galpao.contou(12, no: 15, antes: true),
        _recusa('já foi contado depois disso'),
      );
    });

    test('quantidade negativa, infinita ou que não cabe', () async {
      await expectLater(galpao.contou(-1), _recusa('menor que zero'));
      await expectLater(
        galpao.contou(double.infinity),
        _recusa('menor que zero'),
      );
      await expectLater(galpao.contou(0.0001), throwsA(isA<Exception>()));
      await expectLater(galpao.contou(1e12), throwsA(isA<Exception>()));
    });

    test('medida sem conversão', () async {
      await expectLater(
        galpao.contou(3, unidade: 'galão'),
        _recusa('use L, mL, kg, g ou ton'),
      );
    });

    test('ano errado', () async {
      await expectLater(
        galpao.contagem.guardar(
          (
            insumoId: galpao.fungicida.id!,
            quantidade: 5,
            unidade: 'L',
            dia: DateTime(206, 12, 20),
            antesDoServico: false,
          ),
          agora: galpao.agora,
          por: 'Secretária Teste',
          confirmado: true,
        ),
        _recusa('confira o ano'),
      );
    });
  });

  group('pergunta antes de guardar', () {
    test('diferença grande demais', () async {
      await com42Litros();
      await expectLater(
        galpao.contou(375, confirmado: false),
        _pergunta('o sistema dizia 42 L e você contou 375 L'),
      );
      expect(await galpao.saldo(), closeTo(42, 1e-9), reason: 'nada mudou');
      await galpao.contou(375);
      expect(await galpao.saldo(), closeTo(375, 1e-9));
    });

    test('dia antigo', () async {
      final antiga = await galpao.contagem.conferir((
        insumoId: galpao.fungicida.id!,
        quantidade: 5,
        unidade: 'L',
        dia: DateTime(2026, 10, 1),
        antesDoServico: false,
      ), agora: galpao.agora);
      expect(antiga.foraDoComum, 'esse dia já faz 80 dias');
    });

    test('o comum passa direto', () async {
      await com42Litros();
      await galpao.contou(30, confirmado: false);
      // Meio litro no fundo do galão não é engano.
      await galpao.entrou(0.6, no: 20, produto: galpao.adubo);
      await galpao.contou(0.1, produto: galpao.adubo, confirmado: false);
    });
  });

  group('desfazer', () {
    test('o saldo volta a ser contado sem ela', () async {
      await com42Litros();
      final id = (await galpao.contou(37.5)).contagem.id!;
      final desfeita = await galpao.contagem.desfazer(
        id,
        insumoId: galpao.fungicida.id!,
        por: 'Secretária Teste',
      );
      expect(desfeita.contagem.quantidade, 37.5);
      expect(await galpao.saldo(), closeTo(42, 1e-9));
      expect(await galpao.contagens(), isEmpty);
    });

    test('a última: a anterior volta a valer', () async {
      await com42Litros();
      await galpao.contou(40, no: 12);
      final ultima = await galpao.contou(30, no: 18);
      await galpao.contagem.desfazer(
        ultima.contagem.id!,
        insumoId: galpao.fungicida.id!,
        por: 'Secretária Teste',
      );
      expect(await galpao.saldo(), closeTo(40, 1e-9));
    });

    test('duas vezes: a segunda avisa', () async {
      final id = (await galpao.contou(12)).contagem.id!;
      Future<void> desfazer() => galpao.contagem.desfazer(
        id,
        insumoId: galpao.fungicida.id!,
        por: 'Secretária Teste',
      );
      await desfazer();
      await expectLater(
        desfazer(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'mensagem',
            'Essa contagem já tinha sido desfeita.',
          ),
        ),
      );
    });

    test('a de outro produto não sai', () async {
      final id = (await galpao.contou(12)).contagem.id!;
      await expectLater(
        galpao.contagem.desfazer(
          id,
          insumoId: galpao.adubo.id!,
          por: 'Secretária Teste',
        ),
        throwsFormatException,
      );
      expect(await galpao.saldo(), closeTo(12, 1e-9));
    });
  });

  test('as contagens vêm da mais nova para a mais antiga', () async {
    await com42Litros();
    await galpao.contou(40, no: 12);
    await galpao.usou(10, no: 14);
    await galpao.contou(30, no: 16);
    await galpao.contou(27, no: 18);
    expect(
      [
        for (final c in await galpao.contagens())
          (c.contagem.dia.day, c.esperado?.round(), c.faltou.round()),
      ],
      [(18, 30, 3), (16, 30, 0), (12, 42, 2)],
    );
  });

  test('o que faltou, no período', () async {
    await com42Litros();
    await galpao.contou(40, no: 12);
    await galpao.contou(37, no: 18);
    await galpao.entrou(9, no: 18, produto: galpao.adubo, unidade: 'kg');
    await galpao.contou(9, no: 19, produto: galpao.adubo, unidade: 'kg');
    expect(await galpao.faltas(), [closeTo(3, 1e-9), closeTo(2, 1e-9)]);
    expect(await galpao.faltas(de: 13), [closeTo(3, 1e-9)]);
    expect(await galpao.faltas(ate: 12), [closeTo(2, 1e-9)]);
    expect(await galpao.faltas(de: 13, ate: 17), isEmpty);
  });

  test('sabe que produto o estoque conta', () async {
    final id = galpao.fungicida.id!;
    expect(await galpao.contagem.temRegistro(id), isFalse);
    await galpao.entrou(5, no: 1);
    expect(await galpao.contagem.temRegistro(id), isTrue);
    await galpao.contou(3, produto: galpao.adubo, unidade: 'kg');
    expect(await galpao.contagem.temRegistro(galpao.adubo.id!), isTrue);
  });

  test('sólido aplicado em kg/ha sai do saldo em quilos', () async {
    await galpao.entrou(500, no: 1, produto: galpao.adubo, unidade: 'kg');
    await galpao.contou(480, no: 5, produto: galpao.adubo, unidade: 'kg');
    await galpao.usou(
      80,
      no: 6,
      produto: galpao.adubo,
      unidade: UnidadeDose.quilosPorHectare,
    );
    expect(
      await galpao.saldo(produto: galpao.adubo, medida: 'kg'),
      closeTo(400, 1e-9),
    );
  });
}
