import 'package:caderno_fazenda/colheita/gastos_da_colheita.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';

/// Os pagamentos da colheita dentro dos gastos da fazenda: cada um vira um
/// gasto do tipo Colheita, já pago, com o cheque e a pessoa que recebeu.
class ColheitaNosGastos implements GastosDaColheita {
  /// O tipo de gasto em que os pagamentos entram.
  static const tipo = 'Colheita';

  static const _origem = 'colheita';

  final DespesasService _despesas;

  const ColheitaNosGastos(this._despesas);

  @override
  Future<List<String>> conferir(List<GastoDaColheita> gastos) =>
      _despesas.conferirGastos([for (final g in gastos) _novoGasto(g)]);

  @override
  Future<void> lancar(
    List<GastoDaColheita> gastos, {
    required String por,
    bool confirmado = false,
  }) => _despesas.lancarGastos(
    [for (final g in gastos) _novoGasto(g)],
    por: por,
    confirmado: confirmado,
  );

  static NovoGasto _novoGasto(GastoDaColheita g) {
    final pagamento = g.pagamento;
    return NovoGasto(
      conta: tipo,
      descricao: g.descricao,
      valor: pagamento.valor,
      data: pagamento.data,
      pessoas: [pagamento.pessoaId],
      forma: switch (pagamento.forma) {
        FormaPagamentoColheita.pix => FormaPagamento.pix,
        FormaPagamentoColheita.cheque => FormaPagamento.cheque,
        FormaPagamentoColheita.dinheiro => FormaPagamento.dinheiro,
        FormaPagamentoColheita.transferencia => FormaPagamento.transferencia,
        null => null,
      },
      numeroCheque: pagamento.cheque?.numero ?? '',
      chequeBanco: pagamento.cheque?.banco ?? '',
      bomPara: pagamento.cheque?.bomPara,
      quemRecebeu: g.quemRecebeu,
      origem: OrigemGasto(_origem, pagamento.id),
    );
  }

  @override
  Future<void> cancelar(Iterable<int> pagamentoIds, {required String por}) =>
      _despesas.cancelarGastosDaOrigem([
        for (final id in pagamentoIds) OrigemGasto(_origem, id),
      ], por: por);

  @override
  Future<Set<int>> lancados() async =>
      (await _despesas.gastosDaOrigem(_origem)).keys.toSet();
}
