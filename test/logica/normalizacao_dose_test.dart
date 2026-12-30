import 'package:caderno_fazenda/logica/calculos_calda.dart';
import 'package:caderno_fazenda/logica/normalizacao_dose.dart';
import 'package:test/test.dart';

void main() {
  test('escreverDose: até três casas e, na dose pequena, as que faltam', () {
    expect(
      {
        for (final v in [
          0.0, 0.3, 0.345, 1.25, 2.0, 300.0, 1234.5, //
          0.1, 0.0999, 0.075188, 0.01244, 0.001, 0.0004, 0.000425, 0.000001,
        ])
          v: escreverDose(v),
      },
      {
        0.0: '0',
        0.3: '0,3',
        0.345: '0,345',
        1.25: '1,25',
        2.0: '2',
        300.0: '300',
        1234.5: '1234,5',
        0.1: '0,1',
        0.0999: '0,0999',
        0.075188: '0,0752',
        0.01244: '0,0124',
        0.001: '0,001',
        0.0004: '0,0004',
        0.000425: '0,000425',
        0.000001: '0,000001',
      },
    );
  });

  test('mesmaDose: só o arredondamento de quem escreveu a pedida', () {
    // 2 L em 26,6 ha, com 0,075 L/ha no pedido.
    expect(mesmaDose(0.075, 0.075188), isTrue);
    expect(mesmaDose(0.3, 0.3), isTrue);
    expect(mesmaDose(0.3, 0.302), isFalse);
    expect(mesmaDose(0.3, 0), isFalse);
    expect(mesmaDose(0.0004, 0.0005), isFalse);
  });

  group('normalizarDoseInformada - produto liquido', () {
    test('L/ha fica como esta', () {
      var dose = normalizarDoseInformada(2, 'L/ha', 20);

      expect(dose.valor, closeTo(2, 1e-9));
      expect(dose.unidade, 'L/ha');
    });

    test('mL/ha vira L/ha', () {
      var dose = normalizarDoseInformada(500, 'mL/ha', 20);

      expect(dose.valor, closeTo(0.5, 1e-9));
      expect(dose.unidade, 'L/ha');
    });

    test('L/1000L usa a taxa de aplicacao', () {
      var dose = normalizarDoseInformada(2, 'L/1000L', 20);

      expect(dose.valor, closeTo(0.04, 1e-9));
      expect(dose.unidade, 'L/ha');
    });

    test('L/100L usa a taxa de aplicacao', () {
      var dose = normalizarDoseInformada(2, 'L/100L', 20);

      expect(dose.valor, closeTo(0.4, 1e-9));
      expect(dose.unidade, 'L/ha');
    });

    test('ignora maiusculas e espacos nas pontas', () {
      var dose = normalizarDoseInformada(500, ' ML/HA ', 20);

      expect(dose.valor, closeTo(0.5, 1e-9));
      expect(dose.unidade, 'L/ha');
    });
  });

  group('normalizarDoseInformada - produto solido', () {
    test('kg/ha fica como esta', () {
      var dose = normalizarDoseInformada(2, 'kg/ha', 20);

      expect(dose.valor, closeTo(2, 1e-9));
      expect(dose.unidade, 'kg/ha');
    });

    test('g/ha vira kg/ha', () {
      var dose = normalizarDoseInformada(500, 'g/ha', 20);

      expect(dose.valor, closeTo(0.5, 1e-9));
      expect(dose.unidade, 'kg/ha');
    });

    test('ignora maiusculas e espacos nas pontas', () {
      var dose = normalizarDoseInformada(500, ' G/HA ', 20);

      expect(dose.valor, closeTo(0.5, 1e-9));
      expect(dose.unidade, 'kg/ha');
    });
  });

  group('normalizarDoseInformada - erros', () {
    test('unidade desconhecida lanca UnidadeDesconhecidaException', () {
      expect(
        () => normalizarDoseInformada(1, 'caixa/ha', 20),
        throwsA(isA<UnidadeDesconhecidaException>()),
      );
    });

    test('kg/1000L e g/1000L continuam pendentes e sao recusadas', () {
      for (var unidade in ['kg/1000L', 'g/1000L']) {
        expect(
          () => normalizarDoseInformada(1, unidade, 20),
          throwsA(isA<UnidadeDesconhecidaException>()),
        );
      }
    });

    test('dose negativa lanca CaldaException', () {
      expect(
        () => normalizarDoseInformada(-1, 'L/ha', 20),
        throwsA(isA<CaldaException>()),
      );
      expect(
        () => normalizarDoseInformada(-1, 'kg/ha', 20),
        throwsA(isA<CaldaException>()),
      );
    });

    test('taxa zero lanca CaldaException para produto liquido', () {
      expect(
        () => normalizarDoseInformada(1, 'L/ha', 0),
        throwsA(isA<CaldaException>()),
      );
    });
  });
}
