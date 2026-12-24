import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/entidade.dart';

/// Quanto pesa e quanto vale 1 alqueire de café de um talhão a partir de um
/// dia (tabela `talhao_alqueire`).
///
/// Cada mudança é uma linha nova: o que foi colhido antes de [valeDesde]
/// continua com a conta antiga. Quando só um dos dois muda, o outro fica nulo
/// e segue valendo o que já estava.
class MedidaAlqueire extends Entidade {
  final int talhaoId;

  /// Primeiro dia em que esta medida vale.
  final DateTime valeDesde;

  /// Peso de 1 alqueire em quilos, ou `null` se não mudou neste dia.
  final double? pesoKg;

  /// Valor pago por 1 alqueire em reais, ou `null` se não mudou neste dia.
  final double? valor;

  MedidaAlqueire({
    required this.talhaoId,
    required DateTime valeDesde,
    this.pesoKg,
    this.valor,
    super.id,
  }) : valeDesde = DateTime(valeDesde.year, valeDesde.month, valeDesde.day) {
    if (talhaoId <= 0) {
      throw DadoInvalidoException('talhão', 'escolha o talhão');
    }
    if (pesoKg == null && valor == null) {
      throw DadoInvalidoException(
        'alqueire',
        'preencha o peso ou o valor do alqueire',
      );
    }
    _conferir(pesoKg, 'peso do alqueire', 9999.99);
    _conferir(valor, 'valor do alqueire', 99999999.99);
  }

  static void _conferir(double? numero, String campo, double maximo) {
    if (numero == null) {
      return;
    }
    if (!numero.isFinite || numero < 0.01) {
      throw DadoInvalidoException(campo, 'deve ser maior que zero');
    }
    if (numero > maximo) {
      throw DadoInvalidoException(campo, 'número grande demais');
    }
  }
}

/// Peso e valor de 1 alqueire de um talhão em um dia.
class MedidaDoDia {
  final double? pesoKg;
  final double? valor;

  const MedidaDoDia({this.pesoKg, this.valor});

  /// Peso e valor em vigor no [dia] para o talhão [talhaoId]: de cada um, o
  /// último anotado até aquele dia.
  factory MedidaDoDia.em(
    Iterable<MedidaAlqueire> medidas,
    int talhaoId,
    DateTime dia,
  ) {
    MedidaAlqueire? peso;
    MedidaAlqueire? valor;
    for (final m in medidas) {
      if (m.talhaoId != talhaoId || m.valeDesde.isAfter(dia)) {
        continue;
      }
      if (m.pesoKg != null &&
          (peso == null || m.valeDesde.isAfter(peso.valeDesde))) {
        peso = m;
      }
      if (m.valor != null &&
          (valor == null || m.valeDesde.isAfter(valor.valeDesde))) {
        valor = m;
      }
    }
    return MedidaDoDia(pesoKg: peso?.pesoKg, valor: valor?.valor);
  }

  /// Quantos alqueires dão [quilos], ou `null` enquanto falta o peso.
  double? alqueiresDe(double quilos) {
    final peso = pesoKg;
    return peso == null ? null : alqueiresDosQuilos(quilos, peso);
  }

  /// Quanto valem [alqueires], ou `null` enquanto falta o valor.
  double? valorDe(double alqueires) {
    final cada = valor;
    return cada == null ? null : valorDosAlqueires(alqueires, cada);
  }
}
