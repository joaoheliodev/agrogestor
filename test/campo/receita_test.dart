import 'package:caderno_fazenda/campo/receita.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:test/test.dart';

void main() {
  test('dá quanto produto vai em tantos litros de calda', () {
    for (final (quantidade, medida, calda, certo) in [
      (5.0, 'L/1000L', 2000.0, 10.0),
      (5.0, 'L/100L', 2000.0, 100.0),
      (500.0, 'mL/1000L', 3000.0, 1.5),
      (250.0, 'mL/100L', 400.0, 1.0),
      (2.0, 'kg/1000L', 500.0, 1.0),
      (300.0, 'g/100L', 1000.0, 3.0),
    ]) {
      expect(
        Receita(quantidade, medida).para(calda),
        closeTo(certo, 1e-9),
        reason: '$quantidade $medida em $calda L',
      );
    }
  });

  test('sabe se o produto é líquido', () {
    for (final medida in medidasDeReceita) {
      final receita = Receita(1, medida);
      expect(receita.liquido, medida.startsWith(RegExp('m?L/')));
      expect(receita.litros, medida.endsWith('1000L') ? 1000 : 100);
    }
  });

  test('é escrita como se fala', () {
    expect(descreverReceita(Receita(5, 'L/1000L')), '5 L a cada 1.000 L');
    expect(descreverReceita(Receita(2.5, 'g/100L')), '2,5 g a cada 100 L');
  });

  test('sem número não há receita', () {
    expect(Receita.ouNula(null, 'L/1000L'), isNull);
    expect(Receita.ouNula(null, null), isNull);
  });

  test('recusa número e medida que não servem', () {
    for (final (quantidade, medida) in [
      (0.0, 'L/1000L'),
      (-5.0, 'L/1000L'),
      (double.nan, 'L/1000L'),
      (1e12, 'L/1000L'),
      (0.0001, 'L/1000L'),
      (5.0, 'L/500L'),
      (5.0, 'L/ha'),
      (5.0, null),
    ]) {
      expect(
        () => Receita.ouNula(quantidade, medida),
        throwsA(isA<DadoInvalidoException>()),
        reason: '$quantidade $medida',
      );
    }
  });
}
