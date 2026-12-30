import 'dart:math';

import 'package:caderno_fazenda/logica/calculos_calda.dart';

/// Dose já convertida para a base do banco.
///
/// A base depende do tipo do produto: `L/ha` para líquido e `kg/ha` para
/// sólido. Litros e quilos nunca se misturam.
class DoseNormalizada {
  /// Valor da dose, na [unidade] base.
  final double valor;

  /// Unidade base: `L/ha` (produto líquido) ou `kg/ha` (produto sólido).
  final String unidade;

  /// Cria a dose com o [valor] já convertido para a [unidade] base.
  const DoseNormalizada(this.valor, this.unidade);
}

/// Unidades que medem volume (produto líquido), em minúsculas.
const Set<String> _unidadesDeVolume = {'l/ha', 'ml/ha', 'l/1000l', 'l/100l'};

/// Unidades que medem massa (produto sólido), em minúsculas.
const Set<String> _unidadesDeMassa = {'kg/ha', 'g/ha', 'kg/1000l', 'g/1000l'};

/// Decide se a dose é de produto líquido ou sólido e converte para a base.
///
/// Esta é a decisão "dose em qual unidade? líquido ou sólido?" do fluxo de
/// dados: a ficha de papel traz a dose em unidades variadas, e o banco só
/// aceita `L/ha` e `kg/ha`.
///
/// - Unidade de volume (`L/ha`, `mL/ha`, `L/1000L`, `L/100L`): converte com
///   `normalizarDose` e devolve em `L/ha`.
/// - Unidade de massa (`kg/ha`, `g/ha`): converte com `normalizarDoseMassa` e
///   devolve em `kg/ha`.
/// - Qualquer outra: lança [UnidadeDesconhecidaException].
///
/// Entrada:
/// - [dose]: valor da dose, não negativo.
/// - [unidadeDose]: unidade em que a dose foi anotada.
/// - [taxaLitrosPorHa]: taxa de aplicação, em L/ha. Só é usada na conversão de
///   `L/1000L`; mesmo assim deve ser maior que zero.
///
/// Erros (ficam na família `CaldaException`, e o serviço faz a tradução):
/// - [CaldaException] para dose negativa ou taxa menor ou igual a zero.
/// - [UnidadeDesconhecidaException] para unidade desconhecida. Isso inclui
///   `kg/1000L` e `g/1000L`, que continuam PENDENTES de conferência com o
///   agrônomo (ver `normalizarDoseMassa`).
DoseNormalizada normalizarDoseInformada(
  double dose,
  String unidadeDose,
  double taxaLitrosPorHa,
) {
  final unidade = unidadeDose.toLowerCase().trim();
  if (_unidadesDeVolume.contains(unidade)) {
    final valor = normalizarDose(dose, unidadeDose, taxaLitrosPorHa);
    return DoseNormalizada(valor, 'L/ha');
  }
  if (_unidadesDeMassa.contains(unidade)) {
    final valor = normalizarDoseMassa(dose, unidadeDose);
    return DoseNormalizada(valor, 'kg/ha');
  }
  throw UnidadeDesconhecidaException(unidadeDose);
}

/// A dose em `L/ha` ou `kg/ha` do jeito que se lê: até três casas (`0,3`,
/// `1,25`) e, na dose pequena, as casas que faltam para mostrar três
/// algarismos (`0,0124`, `0,0004`). Assim 0,4 mL não aparece como `0`.
String escreverDose(double valor) {
  final tamanho = valor.abs();
  final casas = tamanho == 0 || tamanho >= 0.1
      ? 3
      : min(6, 2 - (log(tamanho) / ln10).floor());
  final texto = valor.toStringAsFixed(casas).replaceAll(RegExp(r'\.?0+$'), '');
  return texto.replaceAll('.', ',');
}

/// Se a dose aplicada é a pedida. A dose que veio do celular sai de uma
/// divisão (2 L em 26,6 ha), então uma diferença menor que 0,5% é só o
/// arredondamento de quem escreveu a dose pedida.
bool mesmaDose(double pedida, double aplicada) =>
    (aplicada - pedida).abs() <= pedida * 0.005;
