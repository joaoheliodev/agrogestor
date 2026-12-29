import 'package:caderno_fazenda/despesas/conferencias.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/folha/consultas_folha.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:test/test.dart';

/// Despesas, cheques e folha com os dados tortos que aparecem com os anos:
/// conta paga a mais, cheque repetido, mês duplicado, centavos que não
/// fecham, virada de ano.
void main() {
  const out = Competencia(2026, 10);
  final hoje = DateTime(2026, 12, 12);

  DadosDespesas dados({List<ContaDoMes>? meses, List<Pagamento>? pagamentos}) =>
      DadosDespesas(
        contas: const [
          ContaDespesa(nome: 'Energia'),
          ContaDespesa(nome: 'Óleo diesel'),
        ],
        contasDoMes:
            meses ??
            [const ContaDoMes(conta: 'Energia', mes: out, valor: 100.10)],
        pagamentos: pagamentos ?? [],
      );

  Pagamento pix(double valor, {String conta = 'Energia'}) => Pagamento(
    conta: conta,
    mesDaConta: out,
    forma: FormaPagamento.pix,
    valor: valor,
    data: DateTime(2026, 10, 5),
  );

  Pagamento cheque(
    String numero, {
    double valor = 10,
    DateTime? data,
    DateTime? desconto,
  }) => Pagamento(
    conta: 'Energia',
    mesDaConta: out,
    forma: FormaPagamento.cheque,
    valor: valor,
    data: data ?? DateTime(2026, 10, 5),
    numeroCheque: numero,
    dataDesconto: desconto,
  );

  EstadoConta estado(DadosDespesas d) =>
      situacaoDaConta(d, d.contasDoMes.first, hoje).estado;

  group('situação da conta', () {
    test('três pagamentos que somam com erro de ponto flutuante = Paga', () {
      // 100,10 = 33,37 + 33,37 + 33,36: em double a soma não dá exato.
      final d = dados(pagamentos: [pix(33.37), pix(33.37), pix(33.36)]);
      expect(estado(d), EstadoConta.paga);
    });
    test('mil pagamentos de 0,1 numa conta de 100 = Paga', () {
      final d = dados(
        meses: [const ContaDoMes(conta: 'Energia', mes: out, valor: 100)],
        pagamentos: [for (var i = 0; i < 1000; i++) pix(0.1)],
      );
      expect(estado(d), EstadoConta.paga);
    });
    test('pago um centavo a mais = Paga a mais, com aviso', () {
      final d = dados(pagamentos: [pix(100.11)]);
      final s = situacaoDaConta(d, d.contasDoMes.first, hoje);
      expect(s.estado, EstadoConta.pagaAMais);
      expect(s.aviso, contains('0,01'));
      expect(s.falta, 0);
    });
    test('conta de valor zero sem pagamento = Paga', () {
      final d = dados(
        meses: [const ContaDoMes(conta: 'Energia', mes: out, valor: 0)],
      );
      expect(estado(d), EstadoConta.paga);
    });
    test('vencida ontem e sem pagamento = Vencida', () {
      final d = dados(
        meses: [
          ContaDoMes(
            conta: 'Energia',
            mes: out,
            valor: 50,
            vencimento: DateTime(2026, 12, 11),
          ),
        ],
      );
      expect(estado(d), EstadoConta.vencida);
    });
    test('vence hoje = ainda não vencida', () {
      final d = dados(
        meses: [
          ContaDoMes(
            conta: 'Energia',
            mes: out,
            valor: 50,
            vencimento: DateTime(2026, 12, 12, 23, 59),
          ),
        ],
      );
      expect(estado(d), EstadoConta.aberta);
    });
    test('nome da conta com outra caixa e sem acento ainda casa', () {
      final d = DadosDespesas(
        contas: const [ContaDespesa(nome: 'Óleo diesel')],
        contasDoMes: const [
          ContaDoMes(conta: 'OLEO DIESEL', mes: out, valor: 10),
        ],
        pagamentos: [pix(10, conta: ' óleo  Diesel ')],
      );
      expect(estado(d), EstadoConta.paga);
      expect(conferirDespesas(d, hoje), isEmpty);
    });
  });

  group('dias entre datas', () {
    test('não depende do horário nem do horário de verão', () {
      expect(diasEntre(DateTime(2018, 11, 3, 23), DateTime(2018, 11, 4, 1)), 1);
      expect(diasEntre(DateTime(2018, 2, 17), DateTime(2018, 2, 18)), 1);
    });
    test('virada de ano e ano bissexto', () {
      expect(diasEntre(DateTime(2026, 12, 31), DateTime(2027, 1, 1)), 1);
      expect(diasEntre(DateTime(2028, 2, 28), DateTime(2028, 3, 1)), 2);
    });
    test('ao contrário dá negativo', () {
      expect(diasEntre(DateTime(2026, 1, 2), DateTime(2026, 1, 1)), -1);
    });
  });

  group('conferência de cheques', () {
    List<TipoProblemaDespesa> tipos(DadosDespesas d) => [
      for (final p in conferirDespesas(d, hoje)) p.tipo,
    ];
    test('número repetido é apontado', () {
      final d = dados(pagamentos: [cheque('000123'), cheque('000123')]);
      expect(tipos(d), contains(TipoProblemaDespesa.chequeRepetido));
    });
    test('"123" e "000123" são o mesmo cheque', () {
      final d = dados(pagamentos: [cheque('123'), cheque('000123')]);
      expect(tipos(d), contains(TipoProblemaDespesa.chequeRepetido));
    });
    test('cheque sem número é apontado', () {
      expect(
        tipos(dados(pagamentos: [cheque('   ')])),
        contains(TipoProblemaDespesa.chequeSemNumero),
      );
    });
    test('descontado antes de entregue é apontado', () {
      final d = dados(
        pagamentos: [
          cheque(
            '1',
            data: DateTime(2026, 10, 10),
            desconto: DateTime(2026, 10, 1),
          ),
        ],
      );
      expect(tipos(d), contains(TipoProblemaDespesa.descontoAntes));
    });
    test('cheque parado há meses é apontado', () {
      final d = dados(pagamentos: [cheque('1', data: DateTime(2026, 1, 1))]);
      expect(tipos(d), contains(TipoProblemaDespesa.chequeParado));
    });
    test('pré-datado (entregue no futuro) não vira "parado" negativo', () {
      final d = dados(pagamentos: [cheque('1', data: DateTime(2027, 2, 1))]);
      expect(diasComCheque(d.pagamentos.single, hoje), lessThan(0));
      expect(tipos(d), isNot(contains(TipoProblemaDespesa.chequeParado)));
    });
    test('pagamento com data muito no futuro (2062) é apontado', () {
      final p = Pagamento(
        conta: 'Energia',
        mesDaConta: out,
        forma: FormaPagamento.pix,
        valor: 10,
        data: DateTime(2062, 10, 5),
      );
      expect(conferirDespesas(dados(pagamentos: [p]), hoje), isNotEmpty);
    });
  });

  group('antes de gravar no MySQL', () {
    test('pagamento sem conta do mês é barrado com explicação', () {
      final d = dados(
        pagamentos: [
          Pagamento(
            conta: 'Energia',
            mesDaConta: const Competencia(2026, 11),
            forma: FormaPagamento.pix,
            valor: 1,
          ),
        ],
      );
      expect(ligacoesQueFaltam(d), isNotEmpty);
    });
    test('conta repetida no cadastro com outra caixa é barrada', () {
      final d = DadosDespesas(
        contas: const [
          ContaDespesa(nome: 'Energia'),
          ContaDespesa(nome: 'ENERGIA'),
        ],
      );
      expect(ligacoesQueFaltam(d), isNotEmpty);
    });
    test('mesma conta duas vezes no mesmo mês é barrada', () {
      final d = dados(
        meses: const [
          ContaDoMes(conta: 'Energia', mes: out, valor: 1),
          ContaDoMes(conta: 'energia', mes: out, valor: 2),
        ],
      );
      expect(ligacoesQueFaltam(d), isNotEmpty);
    });
  });

  group('folha', () {
    const jan = Competencia(2026, 1);
    LancamentoFolha l(
      String nome, {
      Competencia mes = jan,
      double bruto = 2000,
      double desc = 200,
      double liq = 1800,
    }) => LancamentoFolha(
      mes: mes,
      funcionario: nome,
      proventos: bruto,
      totalDescontos: desc,
      liquido: liq,
    );

    test('líquido que não fecha é apontado', () {
      final p = conferirFolha(
        DadosFolha(lancamentos: [l('Fulano', liq: 1700)]),
      );
      expect(p.map((x) => x.tipo), contains(TipoProblemaFolha.liquidoNaoBate));
    });
    test('diferença de 1 centavo não é apontada', () {
      final p = conferirFolha(
        DadosFolha(
          lancamentos: [l('Fulano', bruto: 1621.33, desc: 121.6, liq: 1499.73)],
          guias: const [GuiasDoMes(mes: jan)],
        ),
      );
      expect(p, isEmpty);
    });
    test('funcionário repetido no mês é apontado', () {
      for (final (nome, outro) in [
        ('Fulano', 'FULANO '),
        ('Strauß', 'Strauss'),
        ('Mª Inventada', 'Ma Inventada'),
        ('Andr\u00e9', 'Andre\u0301'),
      ]) {
        final folha = DadosFolha(lancamentos: [l(nome), l(outro)]);
        expect(
          conferirFolha(folha).map((x) => x.tipo),
          contains(TipoProblemaFolha.funcionarioRepetido),
          reason: '$nome e $outro',
        );
        expect(ligacoesDaFolhaQueFaltam(folha), hasLength(1));
      }
    });
    test('trazer o mesmo mês de novo troca, não duplica', () {
      final base = DadosFolha(lancamentos: [l('Fulano')]);
      final duas = base.juntar(DadosFolha(lancamentos: [l('Fulano')]));
      expect(duas.lancamentos, hasLength(1));
      final tres = duas.juntar(DadosFolha(lancamentos: [l('Fulano')]));
      expect(tres.lancamentos, hasLength(1));
    });
    test('trazer um mês antigo depois de um novo mantém os dois, em ordem', () {
      final dez = DadosFolha(
        lancamentos: [l('Fulano', mes: const Competencia(2026, 12))],
      );
      final junto = dez.juntar(DadosFolha(lancamentos: [l('Fulano')]));
      expect(junto.meses, [jan, const Competencia(2026, 12)]);
    });
    test('virada de ano: dez/2025 e jan/2026 ficam em anos diferentes', () {
      final d = DadosFolha(
        lancamentos: [
          l('Fulano', mes: const Competencia(2025, 12)),
          l('Fulano'),
        ],
      );
      expect(resumoDoAno(d, 2026), hasLength(1));
      expect(resumoDoAno(d, 2025), hasLength(1));
    });
    test('funcionário repetido no mês é barrado antes de gravar no MySQL', () {
      final d = DadosFolha(lancamentos: [l('Fulano'), l('Fulano')]);
      expect(ligacoesDaFolhaQueFaltam(d), isNotEmpty);
    });
  });
}
