import 'package:caderno_fazenda/despesas/gastos_por_pessoa.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/saldo_livre.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:test/test.dart';

void main() {
  final hoje = DateTime(2026, 12, 15);
  const jan = Competencia(2026, 1);
  const out = Competencia(2026, 10);
  const nov = Competencia(2026, 11);
  const dez = Competencia(2026, 12);

  group('gastos por funcionário', () {
    final fulano = PessoaEquipe(id: 1, nome: 'Fulano');
    final beltrano = PessoaEquipe(id: 2, nome: 'Beltrano');
    final ciclana = PessoaEquipe(id: 3, nome: 'Ciclana');
    final pessoas = [fulano, beltrano, ciclana];

    ContaDoMes gasto(
      String conta,
      Competencia mes,
      double valor,
      List<int> ids, {
      OrigemGasto? origem,
    }) => ContaDoMes(
      conta: conta,
      mes: mes,
      valor: valor,
      pessoas: dividirEntre(valor, ids),
      origem: origem,
    );

    final dados = DadosDespesas(
      contas: const [
        ContaDespesa(nome: 'Uniforme'),
        ContaDespesa(nome: 'Remédio'),
        ContaDespesa(nome: 'Colheita'),
        ContaDespesa(nome: 'Diesel'),
      ],
      contasDoMes: [
        // Antes de alguém anotar gasto de funcionário.
        gasto('Diesel', jan, 5000, const []),
        gasto('Uniforme', out, 300, [1, 2]),
        gasto('uniforme', nov, 60, [1]),
        gasto('Remédio', nov, 90, [1]),
        gasto('Colheita', nov, 2000, [
          2,
        ], origem: const OrigemGasto(OrigemGasto.colheita, 9)),
      ],
    );

    test('soma, média e tipos de cada um', () {
      final r = gastosPorPessoa(dados, pessoas, de: jan, ate: dez, hoje: hoje);
      expect(r.pessoas.map((p) => p.pessoa.nome), ['Fulano', 'Beltrano']);
      final f = r.daPessoa(1)!;
      expect(f.total, 300);
      // De outubro, quando começou a anotação, até dezembro.
      expect(f.porMes, [
        (mes: out, valor: 150.0),
        (mes: nov, valor: 150.0),
        (mes: dez, valor: 0.0),
      ]);
      expect(f.mediaPorMes, 100);
      expect(f.porTipo, [
        (conta: 'Uniforme', valor: 210.0),
        (conta: 'Remédio', valor: 90.0),
      ]);
      expect(r.daPessoa(3), isNull);
    });

    test('acerto da colheita fica à parte da média', () {
      final r = gastosPorPessoa(dados, pessoas, de: jan, ate: dez, hoje: hoje);
      final b = r.daPessoa(2)!;
      expect((b.total, b.colheita, b.mediaPorMes), (150, 2000, 50));
      expect((r.total, r.quantosComGasto), (450, 2));
      expect(r.mediaPorFuncionario, 75);
    });

    test('o temporário só conta os meses em que estava na fazenda', () {
      const ago = Competencia(2026, 8);
      final temporario = PessoaEquipe(
        id: 4,
        nome: 'Sicrano',
        dataEntrada: DateTime(2026, 9, 20),
        dataSaida: DateTime(2026, 10, 5),
      );
      ResumoDaPessoa doTemporario(List<ContaDoMes> gastos) => gastosPorPessoa(
        DadosDespesas(contasDoMes: gastos),
        [temporario, fulano],
        de: jan,
        ate: dez,
        hoje: hoje,
      ).daPessoa(4)!;

      // A fazenda anota desde janeiro; ele ficou em setembro e outubro.
      final s = doTemporario([
        gasto('Uniforme', jan, 100, [1]),
        gasto('Uniforme', out, 80, [4]),
      ]);
      expect(s.porMes.map((m) => m.valor), [0, 80]);
      expect(s.mediaPorMes, 40);

      // O que foi gasto antes de ele chegar também conta o mês dele.
      final voltou = doTemporario([
        gasto('Uniforme', ago, 60, [4]),
        gasto('Uniforme', out, 60, [4]),
      ]);
      expect(voltou.porMes.map((m) => m.mes.mes), [8, 9, 10]);
      expect(voltou.mediaPorMes, 40);
    });

    test('um mês só, e mês que ainda não chegou', () {
      final r = gastosPorPessoa(dados, pessoas, de: nov, ate: nov, hoje: hoje);
      expect(r.daPessoa(1)!.mediaPorMes, 150);
      expect(r.daPessoa(2)!.total, 0);
      final futuro = DadosDespesas(
        contasDoMes: [
          gasto('Uniforme', const Competencia(2027, 1), 80, [1]),
        ],
      );
      final f = gastosPorPessoa(
        futuro,
        pessoas,
        de: const Competencia(2027, 1),
        ate: const Competencia(2027, 1),
        hoje: hoje,
      );
      expect(f.daPessoa(1)!.mediaPorMes, 80);
    });

    test('sem gasto de funcionário a média é zero', () {
      final r = gastosPorPessoa(
        DadosDespesas(),
        pessoas,
        de: jan,
        ate: dez,
        hoje: hoje,
      );
      expect(r.pessoas, isEmpty);
      expect((r.mediaPorFuncionario, r.total), (0, 0));
    });
  });

  group('saldo livre', () {
    Pagamento pagamento(
      FormaPagamento forma,
      double valor,
      DateTime data, {
      DateTime? desconto,
      String? saida,
    }) => Pagamento(
      conta: 'Diesel',
      mesDaConta: dez,
      forma: forma,
      valor: valor,
      data: data,
      numeroCheque: forma == FormaPagamento.cheque ? '1' : '',
      dataDesconto: desconto,
      saidaDoBanco: saida,
    );
    SaldoDoBanco saldo(double valor, DateTime dia, [String conta = '']) =>
        SaldoDoBanco(contaBanco: conta, data: dia, valor: valor);

    test('desconta os cheques e o que saiu depois do saldo', () {
      final s = saldoLivre(
        DadosDespesas(
          saldos: [
            saldo(9000, DateTime(2026, 11, 1)),
            saldo(5000, DateTime(2026, 12, 10)),
          ],
          pagamentos: [
            pagamento(FormaPagamento.cheque, 1000, DateTime(2026, 10, 1)),
            pagamento(FormaPagamento.cheque, 500, DateTime(2026, 12, 14)),
            // Já estava no saldo.
            pagamento(FormaPagamento.pix, 70, DateTime(2026, 12, 10)),
            pagamento(FormaPagamento.pix, 80, DateTime(2026, 12, 11)),
            pagamento(
              FormaPagamento.cheque,
              90,
              DateTime(2026, 12, 1),
              desconto: DateTime(2026, 12, 12),
            ),
            // Não passam pela conta, já conferido, ou ainda não chegou o dia.
            pagamento(FormaPagamento.dinheiro, 33, DateTime(2026, 12, 12)),
            pagamento(FormaPagamento.cartao, 44, DateTime(2026, 12, 12)),
            pagamento(
              FormaPagamento.pix,
              55,
              DateTime(2026, 12, 12),
              saida: 'x',
            ),
            pagamento(FormaPagamento.boleto, 66, DateTime(2026, 12, 20)),
          ],
        ),
        hoje,
      );
      expect((s.saldo, s.dia), (5000, DateTime(2026, 12, 10)));
      expect((s.cheques, s.quantosCheques), (1500, 2));
      expect(s.saiuDepois, 170);
      expect(s.livre, 3330);
      expect((s.faltaDinheiro, s.saldoVelho), (false, false));
    });

    test('soma o último saldo de cada conta e avisa quando falta', () {
      final s = saldoLivre(
        DadosDespesas(
          saldos: [
            saldo(300, DateTime(2026, 12, 1), 'Banco A'),
            saldo(200, DateTime(2026, 11, 20), 'Banco B'),
            saldo(900, DateTime(2026, 10, 1), 'Banco B'),
          ],
          pagamentos: [
            pagamento(FormaPagamento.cheque, 700, DateTime(2026, 11, 1)),
          ],
        ),
        hoje,
      );
      expect((s.saldo, s.livre, s.faltaDinheiro), (500, -200, true));
      expect((s.diasDoSaldo, s.saldoVelho), (14, true));
    });

    test('sem saldo, só o total dos cheques', () {
      final s = saldoLivre(
        DadosDespesas(
          pagamentos: [
            pagamento(FormaPagamento.cheque, 700, DateTime(2026, 11, 1)),
          ],
        ),
        hoje,
      );
      expect((s.saldo, s.livre, s.cheques), (null, null, 700));
      expect((s.faltaDinheiro, s.saldoVelho), (false, false));
    });
  });
}
