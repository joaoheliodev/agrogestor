import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/validacoes.dart';

/// Quanto um equipamento fez numa aplicação que usou mais de um.
class AplicacaoAplicador {
  final Aplicador aplicador;
  final double hectares;

  /// A calda dele, em L/ha. Nula quando ninguém disse: produto sólido não vai
  /// em calda.
  final double? taxaLitrosPorHa;

  /// Lança `DadoInvalidoException` se os [hectares] ou a calda não forem
  /// maiores que zero ou não couberem no banco.
  AplicacaoAplicador({
    required this.aplicador,
    required double hectares,
    double? taxaLitrosPorHa,
  }) : hectares = _conferir(hectares, 'hectares', aplicador)!,
       taxaLitrosPorHa = _conferir(taxaLitrosPorHa, 'calda', aplicador);

  static double? _conferir(double? valor, String oQue, Aplicador aplicador) {
    final campo = '$oQue de ${aplicador.nome}';
    return cabeNaColuna(
      positivoOuNulo(valor, campo),
      campo,
      casas: 2,
      maximo: 99999999.99,
    );
  }
}
