import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/validacoes.dart';

/// Medidas da receita: o produto (L, mL, kg ou g) para cada 1.000 ou cada 100
/// litros de calda.
const medidasDeReceita = [
  'L/1000L',
  'mL/1000L',
  'kg/1000L',
  'g/1000L',
  'L/100L',
  'mL/100L',
  'kg/100L',
  'g/100L',
];

/// A receita de um produto, do jeito que o agrônomo passa: quanto vai em cada
/// 1.000 ou em cada 100 litros de calda (ex.: 5 L a cada 1.000 L).
class Receita {
  /// Quanto de produto, na [unidade].
  final double quantidade;

  /// Uma de [medidasDeReceita].
  final String medida;

  /// Cria a receita. Lança [DadoInvalidoException] se a quantidade não couber
  /// no banco ou se a [medida] não for uma das conhecidas.
  Receita(this.quantidade, this.medida) {
    if (!quantidade.isFinite || quantidade <= 0) {
      throw DadoInvalidoException('receita', 'deve ser maior que zero');
    }
    cabeNaColuna(quantidade, 'receita', casas: 3, maximo: 9999999.999);
    if (!medidasDeReceita.contains(medida)) {
      throw DadoInvalidoException(
        'medida da receita',
        'use uma das medidas da lista',
      );
    }
  }

  /// `null` quando o funcionário não escreveu a receita.
  static Receita? ouNula(double? quantidade, String? medida) =>
      quantidade == null ? null : Receita(quantidade, medida ?? '');

  /// A medida do produto: L, mL, kg ou g.
  String get unidade => medida.split('/').first;

  /// Os litros de calda da receita: 1.000 ou 100.
  int get litros => medida.endsWith('/100L') ? 100 : 1000;

  /// `true` se o produto é medido em L ou mL; `false` se é em kg ou g.
  bool get liquido => unidade == 'L' || unidade == 'mL';

  /// Quanto produto vai em [calda] litros, em L (líquido) ou kg (sólido).
  double para(double calda) {
    final base = unidade == 'mL' || unidade == 'g'
        ? quantidade / 1000
        : quantidade;
    return base * calda / litros;
  }
}
