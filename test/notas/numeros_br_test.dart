import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:test/test.dart';

void main() {
  group('lerValorBr', () {
    test('lê dinheiro com R\$, milhar e vírgula', () {
      expect(lerValorBr('R\$ 1.833,19'), 1833.19);
      expect(lerValorBr('R\$ 35.055,53'), 35055.53);
      expect(lerValorBr('25,11'), 25.11);
    });
    test('ponto com três dígitos é milhar; outro ponto é decimal', () {
      expect(lerValorBr('4.000'), 4000);
      expect(lerValorBr('1.250.000'), 1250000);
      expect(lerValorBr('12.5'), 12.5);
    });
    test('texto que não é número dá null', () {
      expect(lerValorBr(''), isNull);
      expect(lerValorBr('abc'), isNull);
      expect(lerValorBr(null), isNull);
    });
  });

  group('lerDataBr', () {
    test('lê dd/mm/aaaa e aaaa-mm-dd', () {
      expect(lerDataBr('10/08/2026'), DateTime(2026, 8, 10));
      expect(lerDataBr('2026-11-10T09:30:00-03:00'), DateTime(2026, 11, 10));
      expect(lerDataBr('5/3/26'), DateTime(2026, 3, 5));
    });
    test('data impossível dá null', () {
      expect(lerDataBr('31/02/2026'), isNull);
      expect(lerDataBr('ontem'), isNull);
    });
  });

  test('formata reais, quantidade e percentual', () {
    expect(reais(867530.24), 'R\$ 867.530,24');
    expect(reais(0.5), 'R\$ 0,50');
    expect(reais(-10), '-R\$ 10,00');
    expect(reais(1e307), 'R\$ —');
    expect(quantidadeBr(4000), '4.000');
    expect(quantidadeBr(25.11), '25,11');
    expect(quantidadeParaPlanilha(4000), '4000');
    expect(quantidadeParaPlanilha(37.95), '37,95');
    expect(percentualComSinal(9.2), '+9,2%');
    expect(percentualComSinal(-1), '-1,0%');
    expect(percentualComSinal(0.01), '0,0%');
    expect(mesCurto(2026, 8), 'ago/2026');
  });
}
