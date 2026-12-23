import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';

/// O que a colheita precisa dos gastos da fazenda: cada pagamento dela vira um
/// gasto, com a origem apontando para o pagamento.
abstract interface class GastosDaColheita {
  /// Lança o [pagamento] nos gastos. Pode lançar `ValorForaDoComumException`
  /// (cheque com número repetido, por exemplo): aí quem chamou pergunta e
  /// repete com [confirmado].
  Future<void> lancar(
    PagamentoColheita pagamento, {
    required String descricao,
    required String quemRecebeu,
    required String por,
    bool confirmado = false,
  });

  /// Tira dos gastos o pagamento [pagamentoId], se estiver lá. Lança
  /// `DadoInvalidoException` quando o banco já descontou o cheque ou o gasto
  /// já foi conferido no extrato.
  Future<void> cancelar(int pagamentoId, {required String por});

  /// Pagamentos da colheita que estão nos gastos.
  Future<Set<int>> lancados();
}
