import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';

/// Persistência dos insumos (tabela `insumo`).
///
/// Não aceita dois insumos com o mesmo nome e o mesmo tipo (sem diferenciar
/// maiúsculas): `salvar` lança a exceção de [insumoRepetido]. O mesmo nome
/// com tipos diferentes é aceito (produto de mais de um tipo).
abstract interface class InsumoRepository implements Repository<Insumo> {
  /// Lista os insumos de um tipo (ex.: Herbicida), sem diferenciar maiúsculas
  /// de minúsculas, em ordem crescente de id.
  Future<List<Insumo>> listarPorTipo(String tipo);
}

/// Erro de insumo já cadastrado, com o nome e o id do que já existe.
DadoInvalidoException insumoRepetido(Insumo existente) {
  return DadoInvalidoException(
    'insumo',
    'já existe "${existente.nome}" (${existente.tipo}) com o id ${existente.id}',
  );
}
