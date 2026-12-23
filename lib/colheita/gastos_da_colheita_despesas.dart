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
  Future<void> lancar(
    PagamentoColheita pagamento, {
    required String descricao,
    required String quemRecebeu,
    required String por,
    bool confirmado = false,
  }) => _despesas.lancarGasto(
    NovoGasto(
      conta: tipo,
      descricao: descricao,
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
      quemRecebeu: quemRecebeu,
      origem: OrigemGasto(_origem, pagamento.id),
    ),
    por: por,
    confirmado: confirmado,
  );

  @override
  Future<void> cancelar(int pagamentoId, {required String por}) => _despesas
      .cancelarGastoDaOrigem(OrigemGasto(_origem, pagamentoId), por: por);

  @override
  Future<Set<int>> lancados() async =>
      (await _despesas.gastosDaOrigem(_origem)).keys.toSet();
}
