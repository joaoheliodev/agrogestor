import 'package:caderno_fazenda/notas/valor_por_extenso.dart';
import 'package:test/test.dart';

void main() {
  test('escreve o valor como num recibo', () {
    const esperado = [
      (0.0, 'zero reais'),
      (0.01, 'um centavo'),
      (0.5, 'cinquenta centavos'),
      (1.0, 'um real'),
      (1.01, 'um real e um centavo'),
      (2.0, 'dois reais'),
      (16.0, 'dezesseis reais'),
      (21.0, 'vinte e um reais'),
      (100.0, 'cem reais'),
      (101.0, 'cento e um reais'),
      (350.0, 'trezentos e cinquenta reais'),
      (999.99, 'novecentos e noventa e nove reais e noventa e nove centavos'),
      (1000.0, 'mil reais'),
      (1005.0, 'mil e cinco reais'),
      (1100.0, 'mil e cem reais'),
      (1250.5, 'mil duzentos e cinquenta reais e cinquenta centavos'),
      (2000.0, 'dois mil reais'),
      (2350.0, 'dois mil trezentos e cinquenta reais'),
      (12400.0, 'doze mil e quatrocentos reais'),
      (101021.0, 'cento e um mil e vinte e um reais'),
      (1000000.0, 'um milhão de reais'),
      (1000001.0, 'um milhão e um reais'),
      (1200000.0, 'um milhão e duzentos mil reais'),
      (2000000.0, 'dois milhões de reais'),
      (
        2450300.0,
        'dois milhões quatrocentos e cinquenta mil e trezentos reais',
      ),
      (
        99999999.99,
        'noventa e nove milhões novecentos e noventa e nove mil novecentos '
            'e noventa e nove reais e noventa e nove centavos',
      ),
    ];
    for (final (valor, texto) in esperado) {
      expect(valorPorExtenso(valor), texto, reason: '$valor');
    }
  });
}
