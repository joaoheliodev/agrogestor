import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/util/um_por_vez.dart';

/// Carrega, muda e grava os gastos, um pedido por vez.
///
/// Quem confere ("já existe esse cheque?") e depois grava precisa terminar
/// antes do outro começar. Por isso tudo o que muda os gastos passa pelo mesmo
/// [GravadorDespesas]: o lançamento, os fixos e o extrato do banco.
class GravadorDespesas {
  final DespesasRepository _repo;
  final DateTime Function() _relogio;
  final _fila = UmPorVez();

  GravadorDespesas(this._repo, {DateTime Function()? agora})
    : _relogio = agora ?? DateTime.now;

  /// Agora, sem os milissegundos: o banco guarda só até o segundo.
  DateTime agora() {
    final a = _relogio();
    return DateTime(a.year, a.month, a.day, a.hour, a.minute, a.second);
  }

  /// O dia de hoje, sem a hora.
  DateTime get hoje {
    final a = agora();
    return DateTime(a.year, a.month, a.day);
  }

  String get origem => _repo.origem;

  Future<DadosDespesas> carregar() => _repo.carregar();

  /// Entrega para [mudar] uma cópia dos dados de agora, grava só o que mudou e
  /// devolve como ficou. Se [mudar] lançar um erro, nada é gravado.
  ///
  /// [por] é quem está mudando, para o histórico.
  Future<DadosDespesas> mudar(
    String por,
    void Function(DadosDespesas dados) mudar,
  ) => _fila.fazer(() async {
    final antes = await _repo.carregar();
    final dados = antes.copiar();
    mudar(dados);
    return _repo.gravar(dados, antes: antes, por: por);
  });
}
