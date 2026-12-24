import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/dose_invalida_exception.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';

/// Um insumo usado numa aplicação, com a dose prevista e a dose realizada.
///
/// É a classe de associação entre `Aplicacao` e [Insumo] (relação N:N): uma
/// aplicação mistura vários insumos, e cada um tem a sua dose. As doses já
/// estão na base do banco: L/ha para produto líquido e kg/ha para sólido.
///
/// A dose realizada pode ficar vazia até a aplicação ser feita, e entra depois
/// por [registrarDoseRealizada].
class AplicacaoInsumo {
  /// Insumo aplicado.
  final Insumo insumo;

  /// Unidade das duas doses (`L/ha` ou `kg/ha`).
  final UnidadeDose unidade;

  /// Dose que o cálculo indicava; sempre maior que zero.
  final double dosePrevista;

  double? _doseRealizada;

  /// Cria o item. Lança [DoseInvalidaException] se [dosePrevista] não for
  /// maior que zero ou se [doseRealizada] for negativa.
  AplicacaoInsumo({
    required this.insumo,
    required this.unidade,
    required this.dosePrevista,
    double? doseRealizada,
  }) {
    if (!dosePrevista.isFinite || dosePrevista <= 0) {
      throw DoseInvalidaException(dosePrevista, unidade.texto);
    }
    if (doseRealizada != null) {
      registrarDoseRealizada(doseRealizada);
    }
  }

  /// Dose realmente aplicada; nula enquanto não foi informada.
  double? get doseRealizada => _doseRealizada;

  /// Guarda a dose realmente aplicada.
  ///
  /// Lança [DoseInvalidaException] se [dose] for negativa, infinita ou NaN.
  void registrarDoseRealizada(double dose) {
    if (!dose.isFinite || dose < 0) {
      throw DoseInvalidaException(dose, unidade.texto);
    }
    _doseRealizada = dose;
  }

  /// Remove a dose realizada informada (usado para restaurar o estado anterior
  /// em caso de falha de persistência).
  void limparDoseRealizada() {
    _doseRealizada = null;
  }

  /// Maior dose que cabe no banco (`DECIMAL(10,3)`).
  static const double _doseMaxima = 9999999.999;

  /// Recusa a [dose] (já em [unidade]) que o banco não consegue guardar.
  ///
  /// O banco guarda três casas, ou seja, 1 mL ou 1 g por hectare. Uma dose
  /// menor que a metade disso virava zero ao gravar, e as telas que leem as
  /// aplicações deixavam de abrir. Quase sempre é a unidade errada: 0,4 mL/ha
  /// no lugar de 0,4 L/ha. Zero de verdade (nada aplicado) continua valendo.
  static void conferirSeCabeNoBanco(
    double dose,
    UnidadeDose unidade,
    String campo,
  ) {
    if (dose > 0 && (dose * 1000).round() == 0) {
      final (pequena, grande) = switch (unidade) {
        UnidadeDose.litrosPorHectare => ('mL', 'litros'),
        UnidadeDose.quilosPorHectare => ('g', 'quilos'),
      };
      throw DadoInvalidoException(
        campo,
        'dá menos de 1 $pequena por hectare; confira se não era em $grande',
      );
    }
    if (dose > _doseMaxima) {
      throw DadoInvalidoException(campo, 'número grande demais');
    }
  }
}
