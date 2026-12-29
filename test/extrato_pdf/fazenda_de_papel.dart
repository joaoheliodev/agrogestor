import 'package:caderno_fazenda/despesas/modelos_despesas.dart';

/// Os gastos de uma fazenda inventada, montados direto na memória para testar
/// o extrato da dona. "Hoje" é 24/12/2026.
class FazendaDePapel {
  static final hoje = DateTime(2026, 12, 24);
  static const dez = Competencia(2026, 12);
  static const nov = Competencia(2026, 11);

  final dados = DadosDespesas();

  /// Lança um gasto já pago em Pix, ou do jeito que [forma] disser. Com
  /// [forma] null ele fica por pagar.
  ContaDoMes gastou(
    Competencia mes,
    String conta,
    double valor, {
    int dia = 10,
    String descricao = '',
    List<int> pessoas = const [],
    bool naoIdentificado = false,
    String explicacao = '',
    DateTime? vencimento,
    FormaPagamento? forma = FormaPagamento.pix,
    String cheque = '',
    String quem = '',
    DateTime? caiu,
    String observacao = '',
    int vezes = 1,
  }) {
    if (dados.conta(conta) == null) {
      dados.contas.add(ContaDespesa(nome: conta));
    }
    final id = dados.contasDoMes.length + 1;
    final gasto = ContaDoMes(
      id: id,
      conta: conta,
      mes: mes,
      numero: id,
      valor: valor,
      descricao: descricao,
      data: DateTime(mes.ano, mes.mes, dia),
      pessoas: dividirEntre(valor, pessoas),
      naoIdentificado: naoIdentificado,
      explicacao: explicacao,
      explicadoPor: explicacao.isEmpty ? '' : 'Ciclana',
      vencimento: vencimento,
      observacao: observacao,
    );
    dados.contasDoMes.add(gasto);
    for (var i = 0; forma != null && i < vezes; i++) {
      dados.pagamentos.add(
        Pagamento(
          id: dados.pagamentos.length + 1,
          conta: conta,
          mesDaConta: mes,
          numeroDaConta: id,
          forma: forma,
          valor: valor / vezes,
          data: gasto.data,
          numeroCheque: cheque,
          quemRecebeu: quem,
          dataDesconto: caiu,
        ),
      );
    }
    return gasto;
  }

  /// O mesmo gasto em cada um dos meses [de] até [ate].
  void todoMes(Competencia de, Competencia ate, String conta, double valor) {
    for (final mes in mesesEntre(de, ate)) {
      gastou(mes, conta, valor);
    }
  }

  void combinou(
    String conta,
    double valor, {
    Competencia aPartirDe = const Competencia(2026, 1),
    int? dia,
  }) => dados.valoresFixos.add(
    ValorFixo(
      conta: conta,
      aPartirDe: aPartirDe,
      valor: valor,
      diaVencimento: dia,
    ),
  );

  void saiuDoBanco(
    DateTime dia,
    double valor,
    String historico, {
    String explicacao = '',
  }) => dados.saidasDoBanco.add(
    SaidaDoBanco(
      id: dados.saidasDoBanco.length + 1,
      data: dia,
      valor: valor,
      historico: historico,
      chave: 'saida-${dados.saidasDoBanco.length}',
      explicacao: explicacao,
      importadoEm: dia,
    ),
  );

  void temNoBanco(DateTime dia, double valor) =>
      dados.saldos.add(SaldoDoBanco(data: dia, valor: valor));
}
