import 'package:caderno_fazenda/services/parametros_operacionais.dart';

/// Valores padrão de exemplo quando ainda não há parâmetros salvos no banco.
ParametrosOperacionais parametrosPadraoFazenda() =>
    ParametrosOperacionais(toleranciaSobredosePercentual: 10);

/// Onde os parâmetros operacionais da fazenda ficam guardados.
abstract interface class ParametrosRepository {
  /// Texto curto dizendo onde os parâmetros estão salvos.
  String get origem;

  /// Carrega os parâmetros salvos (ou o padrão, se ainda não houver linha).
  Future<ParametrosOperacionais> carregar();

  /// Grava os novos parâmetros validados.
  Future<void> gravar(ParametrosOperacionais parametros);
}

/// Versão em memória (usada em `--exemplo` e nos testes).
class ParametrosRepositoryMemoria implements ParametrosRepository {
  ParametrosOperacionais _atual;

  ParametrosRepositoryMemoria([ParametrosOperacionais? inicial])
    : _atual = inicial ?? parametrosPadraoFazenda();

  @override
  String get origem => 'memória (some ao fechar)';

  @override
  Future<ParametrosOperacionais> carregar() async => _atual;

  @override
  Future<void> gravar(ParametrosOperacionais parametros) async {
    _atual = parametros;
  }
}
