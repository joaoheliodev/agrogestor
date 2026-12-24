/// Contas da colheita, feitas em centésimos inteiros: somar 0,1 + 0,2 em
/// número com vírgula dá 0,30000000000000004, e dinheiro não pode sobrar nem
/// faltar centavo. O banco usa DECIMAL e chega no mesmo resultado.
library;

import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';

/// [valor] em centésimos inteiros (12,34 vira 1234).
int centesimos(double valor) {
  final vezesCem = valor * 100;
  if (!vezesCem.isFinite) {
    // Trezentos zeros digitados: vezes cem já não cabe num double.
    throw DadoInvalidoException('número', 'grande demais');
  }
  return vezesCem.round();
}

/// Soma valores de até duas casas (reais, alqueires, quilos) sem erro.
double somar(Iterable<double> valores) {
  var total = 0;
  for (final v in valores) {
    total += centesimos(v);
  }
  return total / 100;
}

/// Quanto falta pagar de uma colheita que vale [valor] a quem já recebeu
/// [adiantado]. O adiantamento maior que a colheita não deixa a conta negativa.
double faltaPagar(double valor, double adiantado) {
  final falta = centesimos(valor) - centesimos(adiantado);
  return falta < 0 ? 0 : falta / 100;
}

/// Quanto valem [alqueires] a [valorAlqueire] cada, no centavo mais próximo.
double valorDosAlqueires(double alqueires, double valorAlqueire) {
  final produto = centesimos(alqueires) * centesimos(valorAlqueire);
  return ((produto + 50) ~/ 100) / 100;
}

/// Quantos alqueires dão [quilos] quando 1 alqueire pesa [pesoAlqueire], com
/// duas casas. Nunca zero: quem trouxe café colheu alguma coisa.
double alqueiresDosQuilos(double quilos, double pesoAlqueire) {
  final peso = centesimos(pesoAlqueire);
  final quociente = (centesimos(quilos) * 200 + peso) ~/ (2 * peso);
  return (quociente < 1 ? 1 : quociente) / 100;
}
