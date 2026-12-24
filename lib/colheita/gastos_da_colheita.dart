import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';

/// Um pagamento da colheita como ele aparece nos gastos da fazenda.
typedef GastoDaColheita = ({
  PagamentoColheita pagamento,
  String descricao,
  String quemRecebeu,
});

/// O que a colheita precisa dos gastos da fazenda: cada pagamento dela vira um
/// gasto, com a origem apontando para o pagamento.
abstract interface class GastosDaColheita {
  /// O que [lancar] perguntaria sobre os [gastos] (cheque com número repetido,
  /// por exemplo), sem gravar nada. Os pagamentos ainda não têm número.
  Future<List<String>> conferir(List<GastoDaColheita> gastos);

  /// Lança os [gastos], todos ou nenhum. Lança `ValorForaDoComumException`
  /// quando algum parece engano: aí quem chamou pergunta e repete com
  /// [confirmado].
  Future<void> lancar(
    List<GastoDaColheita> gastos, {
    required String por,
    bool confirmado = false,
  });

  /// Tira dos gastos os pagamentos [pagamentoIds] que estiverem lá, todos ou
  /// nenhum. Lança `DadoInvalidoException` quando o banco já descontou o cheque
  /// ou o gasto já foi conferido no extrato.
  Future<void> cancelar(Iterable<int> pagamentoIds, {required String por});

  /// Pagamentos da colheita que estão nos gastos.
  Future<Set<int>> lancados();
}
