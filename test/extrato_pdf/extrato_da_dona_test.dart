import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/extrato_pdf/extrato_da_dona.dart';
import 'package:test/test.dart';

import 'fazenda_de_papel.dart';

const _dez = FazendaDePapel.dez;
const _nov = FazendaDePapel.nov;
const _jan = Competencia(2026, 1);

void main() {
  late FazendaDePapel fazenda;

  setUp(() => fazenda = FazendaDePapel());

  ExtratoDaDona extrato(
    Competencia de, [
    Competencia? ate,
    List<PessoaEquipe> equipe = const [],
  ]) => montarExtratoDaDona(
    fazenda.dados,
    de: de,
    ate: ate ?? de,
    hoje: FazendaDePapel.hoje,
    equipe: equipe,
  );

  Assunto? assunto(ExtratoDaDona e, String titulo) =>
      e.assuntos.where((a) => a.titulo == titulo).firstOrNull;

  /// "certo: Nenhum."
  String? sobre(ExtratoDaDona e, String titulo) => switch (assunto(e, titulo)) {
    null => null,
    final a => '${a.sinal.name}: ${a.frase}',
  };

  group('o resumo', () {
    test('do mês que ainda não acabou só diz o que já dá para dizer', () {
      fazenda
        ..gastou(_nov, 'Energia', 800)
        ..gastou(_nov, 'Adubo', 200)
        ..gastou(_dez, 'Energia', 800)
        ..gastou(_dez, 'Adubo', 700);
      final e = extrato(_dez);
      expect(e.periodo, 'Dezembro de 2026, até o dia 24');
      expect(e.emAndamento, isTrue);
      expect(e.resumo, [
        'Em dezembro de 2026, até o dia 24, a fazenda gastou R\$ 1.500,00.',
        'Já são R\$ 500,00 a mais que em novembro inteiro, principalmente por '
            'causa de Adubo.',
      ]);

      fazenda.gastou(_nov, 'Frete', 900);
      expect(
        extrato(_dez).resumo.last,
        'Novembro inteiro deu R\$ 1.900,00.',
        reason: 'gastar menos pode ser só porque falta uma semana',
      );
    });

    test('do mês fechado compara com o mês antes dele', () {
      const out = Competencia(2026, 10);
      fazenda
        ..gastou(out, 'Frete', 1000)
        ..gastou(out, 'Energia', 500)
        ..gastou(_nov, 'Energia', 500);
      expect(extrato(_nov).resumo, [
        'Em novembro de 2026 a fazenda gastou R\$ 500,00.',
        'São R\$ 1.000,00 a menos que em outubro. O que mais diminuiu foi '
            'Frete.',
      ]);

      fazenda
        ..gastou(_nov, 'Peças', 600)
        ..gastou(_nov, 'Óleo', 450)
        ..gastou(_nov, 'Diesel', 440);
      expect(
        extrato(_nov).resumo.last,
        'São R\$ 490,00 a mais que em outubro, principalmente por causa de '
        'Peças.',
      );

      fazenda
        ..gastou(_nov, 'Óleo', 200)
        ..gastou(_nov, 'Diesel', 200)
        ..gastou(_nov, 'Muda', 640)
        ..gastou(_nov, 'Frete', 1000);
      expect(
        extrato(_nov).resumo.last,
        'São R\$ 2.530,00 a mais que em outubro. O que mais aumentou foi '
        'Óleo: R\$ 650,00 a mais.',
        reason: 'nenhum tipo sozinho explica a metade do aumento',
      );
    });

    test('perto do mês antes é quase o mesmo; sem mês antes não compara', () {
      const out = Competencia(2026, 10);
      fazenda
        ..gastou(out, 'Energia', 1000)
        ..gastou(_nov, 'Energia', 1040);
      expect(
        extrato(_nov).resumo.last,
        'É quase o mesmo que em outubro, que deu R\$ 1.000,00.',
      );
      expect(extrato(out).resumo, hasLength(1));
    });

    test('janeiro é comparado com dezembro do outro ano', () {
      const dezembroPassado = Competencia(2025, 12);
      fazenda
        ..gastou(dezembroPassado, 'Energia', 100)
        ..gastou(_jan, 'Energia', 300);
      expect(
        extrato(_jan).resumo.last,
        contains('a mais que em dezembro de 2025'),
      );
    });

    test('de vários meses diz a média e o mês que mais gastou', () {
      fazenda
        ..todoMes(_jan, const Competencia(2026, 10), 'Energia', 100)
        ..gastou(const Competencia(2026, 3), 'Adubo', 900);
      final e = extrato(_jan, const Competencia(2026, 10));
      expect(e.resumo, [
        'De janeiro a outubro de 2026 a fazenda gastou R\$ 1.900,00.',
        'Dá R\$ 190,00 por mês, em média. O mês que mais gastou foi março, com '
            'R\$ 1.000,00.',
      ]);
      expect(assunto(e, 'Quanto gastou'), isNull);
    });

    test('um ano só é comparado com o outro se os dois foram lançados', () {
      const jan25 = Competencia(2025, 1);
      const nov25 = Competencia(2025, 11);
      fazenda
        ..todoMes(jan25, nov25, 'Energia', 100)
        ..todoMes(_jan, _nov, 'Energia', 150);
      final e = extrato(_jan, _nov);
      expect(
        e.resumo.last,
        'São R\$ 550,00 a mais que no mesmo tempo de 2025, principalmente por '
        'causa de Energia.',
      );
      expect(
        sobre(e, 'Quanto gastou'),
        'atencao: 50% acima do ano anterior. O mesmo tempo de 2025 deu '
        'R\$ 1.100,00.',
      );

      // Dezembro de 2025 sem nada lançado: não dá para comparar o ano todo.
      fazenda.gastou(_dez, 'Energia', 150);
      final ano = extrato(_jan, _dez);
      expect(ano.periodo, 'Janeiro até 24 de dezembro de 2026');
      expect(ano.resumo, hasLength(2));
      expect(assunto(ano, 'Quanto gastou'), isNull);
    });

    test('sem nenhum gasto avisa, em vez de dizer que está tudo certo', () {
      final e = extrato(_dez);
      expect(e.resumo, [
        'Em dezembro de 2026, até o dia 24, nenhum gasto foi lançado.',
      ]);
      expect(assunto(e, 'Quanto gastou')?.sinal, Sinal.atencao);
      expect(e.tituloDosAssuntos, '1 assunto para prestar atenção');
    });

    test('mês que ainda não chegou', () {
      const jan27 = Competencia(2027, 1);
      fazenda.gastou(_nov, 'Energia', 100);
      expect(extrato(jan27).resumo, ['Janeiro de 2027 ainda não começou.']);
      fazenda.gastou(jan27, 'Imposto', 350, forma: null);
      final e = extrato(jan27);
      expect(e.resumo, [
        'Janeiro de 2027 ainda não começou. Já tem R\$ 350,00 lançados.',
      ]);
      expect(assunto(e, 'Quanto gastou'), isNull);
    });

    test('diz que o salário não está na conta, a não ser que esteja', () {
      fazenda.gastou(_dez, 'Energia', 100);
      expect(extrato(_dez).semSalario, isTrue);
      fazenda.gastou(_dez, 'Funcionários', 900, descricao: 'Salários de dez.');
      expect(extrato(_dez).semSalario, isFalse);
    });
  });

  group('quanto gastou', () {
    test('o normal é a média dos meses de antes, e precisa de três', () {
      fazenda
        ..gastou(const Competencia(2026, 9), 'Energia', 900)
        ..gastou(const Competencia(2026, 10), 'Energia', 1100)
        ..gastou(_nov, 'Energia', 1200);
      expect(assunto(extrato(_nov), 'Quanto gastou'), isNull);

      fazenda.gastou(const Competencia(2026, 8), 'Energia', 1000);
      expect(
        sobre(extrato(_nov), 'Quanto gastou'),
        'atencao: 20% acima do normal. Nos 3 meses antes, a média foi '
        'R\$ 1.000,00 por mês.',
        reason: 'os meses de antes do primeiro lançamento não contam',
      );
    });

    test('muito acima do normal vai em palavras, não em porcentagem', () {
      fazenda.todoMes(_jan, const Competencia(2026, 10), 'Energia', 100);
      String? com(double valor) {
        fazenda.gastou(_nov, 'Adubo', valor);
        return assunto(extrato(_nov), 'Quanto gastou')?.frase.split('.').first;
      }

      expect(com(105), 'Perto do normal');
      expect(com(95), '100% acima do normal');
      expect(com(10), 'Mais que o dobro do normal');
      expect(com(100), 'Mais que o triplo do normal');
    });

    test('abaixo do normal e mês no meio', () {
      fazenda.todoMes(_jan, const Competencia(2026, 10), 'Energia', 100);
      fazenda
        ..gastou(_nov, 'Energia', 60)
        ..gastou(_dez, 'Energia', 40);
      expect(
        sobre(extrato(_nov), 'Quanto gastou'),
        startsWith('certo: 40% abaixo do normal.'),
      );
      expect(
        sobre(extrato(_dez), 'Quanto gastou'),
        startsWith('certo: Até agora, não passou do normal.'),
      );
    });
  });

  group('pagamentos sem explicação', () {
    test('os lançados e os que só o banco sabe', () {
      fazenda.gastou(_dez, 'Energia', 100);
      expect(
        sobre(extrato(_dez), 'Pagamentos sem explicação'),
        'certo: Nenhum.',
      );
      fazenda
        ..gastou(_dez, 'Não identificado', 385, naoIdentificado: true)
        ..gastou(
          _dez,
          'Não identificado',
          260,
          naoIdentificado: true,
          explicacao: 'Conserto da bomba',
        )
        ..saiuDoBanco(DateTime(2026, 12, 9), 40, 'PIX ENVIADO')
        ..saiuDoBanco(DateTime(2026, 11, 9), 70, 'PIX DE NOVEMBRO')
        ..saiuDoBanco(
          DateTime(2026, 12, 9),
          500,
          'TRANSFERENCIA',
          explicacao: 'Foi para a poupança',
        );
      final e = extrato(_dez);
      expect(
        sobre(e, 'Pagamentos sem explicação'),
        'resolver: R\$ 425,00 em 2 pagamentos que ninguém sabe o que foram.',
      );
      expect(e.explicados.map((g) => g.gasto.explicacao), [
        'Conserto da bomba',
      ]);
      expect(e.extrato.naoSaoGasto.single.saida.valor, 500);
      expect(e.extrato.total, 745, reason: 'o que ninguém lançou fica fora');
    });
  });

  group('gastos de todo mês', () {
    test('certo, diferente, faltando e explicado', () {
      fazenda
        ..combinou('Energia', 800)
        ..combinou('Aluguel', 1000)
        ..gastou(_nov, 'Energia', 800)
        ..gastou(_nov, 'Aluguel', 1000);
      expect(
        sobre(extrato(_nov), 'Gastos de todo mês'),
        'certo: Todos vieram como combinado.',
      );

      fazenda.gastou(_dez, 'Energia', 950);
      expect(
        sobre(extrato(_dez), 'Gastos de todo mês'),
        'atencao: Energia veio diferente do combinado. Ninguém explicou por '
        'quê.',
        reason: 'o aluguel ainda pode chegar até o fim do mês',
      );
      expect(
        sobre(extrato(const Competencia(2026, 10)), 'Gastos de todo mês'),
        'atencao: Aluguel e Energia não foram lançados. Ninguém explicou por '
        'quê.',
      );

      fazenda.dados.explicacoesFixos.add(
        const ExplicacaoFixo(
          conta: 'Energia',
          mes: _dez,
          texto: 'Usou mais o secador',
          valorVisto: 950,
          por: 'Ciclana',
        ),
      );
      expect(
        sobre(extrato(_dez), 'Gastos de todo mês'),
        'certo: 1 veio diferente, com explicação. 1 ainda não chegou.',
      );
    });

    test('em vários meses diz de qual mês é cada um', () {
      fazenda
        ..combinou('Energia', 800, aPartirDe: const Competencia(2026, 10))
        ..gastou(const Competencia(2026, 10), 'Energia', 900)
        ..gastou(_nov, 'Energia', 800);
      expect(
        sobre(extrato(const Competencia(2026, 10), _nov), 'Gastos de todo mês'),
        startsWith('atencao: Energia de outubro veio diferente do combinado.'),
      );
    });

    test('sem gasto fixo não tem o assunto', () {
      fazenda.gastou(_dez, 'Energia', 1);
      expect(assunto(extrato(_dez), 'Gastos de todo mês'), isNull);
    });
  });

  group('contas para pagar', () {
    test('o que já venceu e o que ainda não', () {
      fazenda.gastou(_dez, 'Energia', 1);
      expect(sobre(extrato(_dez), 'Contas para pagar'), 'certo: Nenhuma.');

      fazenda.gastou(
        _dez,
        'Peças',
        200,
        vencimento: DateTime(2026, 12, 30),
        forma: null,
      );
      expect(
        sobre(extrato(_dez), 'Contas para pagar'),
        'certo: Faltam R\$ 200,00, e nada está vencido.',
      );

      fazenda.gastou(
        _nov,
        'Imposto',
        742.3,
        descricao: 'ITR',
        vencimento: DateTime(2026, 11, 20),
        forma: null,
      );
      final e = extrato(_dez);
      expect(
        sobre(e, 'Contas para pagar'),
        'resolver: R\$ 742,30 já venceu: ITR. Faltam mais R\$ 200,00 que ainda '
        'não venceram.',
        reason: 'a de novembro continua aberta, mesmo olhando dezembro',
      );
      expect(e.aPagar.map((s) => s.conta.titulo), ['ITR', 'Peças']);
    });

    test('num período antigo só valem as contas dele', () {
      const mar = Competencia(2026, 3);
      fazenda
        ..gastou(mar, 'Energia', 1)
        ..gastou(
          _nov,
          'Imposto',
          90,
          vencimento: DateTime(2026, 11, 20),
          forma: null,
        );
      expect(sobre(extrato(mar), 'Contas para pagar'), 'certo: Nenhuma.');
      expect(extrato(mar).saldo, isNull);
    });
  });

  group('cheques e dinheiro no banco', () {
    void cheque(String numero, double valor, {required int dia, int mes = 12}) {
      fazenda.gastou(
        Competencia(2026, mes),
        'Peças',
        valor,
        dia: dia,
        forma: FormaPagamento.cheque,
        cheque: numero,
      );
    }

    test('cheque parado há muito tempo pede atenção', () {
      cheque('1', 100, dia: 20);
      expect(
        sobre(extrato(_dez), 'Cheques'),
        'certo: 1 cheque ainda não foi descontado: R\$ 100,00.',
      );
      cheque('2', 50, dia: 2, mes: 9);
      expect(
        sobre(extrato(_dez), 'Cheques'),
        'atencao: 2 cheques ainda não foram descontados: R\$ 150,00. 1 está '
        'parado há mais de 60 dias.',
      );
      const set = Competencia(2026, 9);
      expect(
        sobre(extrato(set), 'Cheques'),
        'atencao: 1 cheque ainda não foi descontado: R\$ 50,00. Está parado há '
        'mais de 60 dias.',
        reason: 'num período antigo só entram os cheques dele',
      );
    });

    test('o saldo cobre os cheques, ou não', () {
      cheque('1', 400, dia: 20);
      expect(
        sobre(extrato(_dez), 'Dinheiro no banco'),
        startsWith('atencao: Ninguém anotou o saldo do banco.'),
      );

      fazenda.temNoBanco(DateTime(2026, 12, 23), 1000);
      expect(
        sobre(extrato(_dez), 'Dinheiro no banco'),
        'certo: No dia 23/12/2026 tinha R\$ 1.000,00. Tirando R\$ 400,00 em '
        'cheques por descontar, sobram R\$ 600,00.',
      );

      cheque('2', 700, dia: 21);
      fazenda.gastou(_dez, 'Energia', 50, dia: 24);
      final e = extrato(_dez);
      expect(
        sobre(e, 'Dinheiro no banco'),
        'resolver: No dia 23/12/2026 tinha R\$ 1.000,00. Tirando R\$ 50,00 '
        'pagos depois disso e R\$ 1.100,00 em cheques por descontar, faltam '
        'R\$ 150,00.',
      );
      expect(e.tituloDosAssuntos, '1 assunto para resolver');
    });

    test('saldo antigo pede atenção', () {
      fazenda
        ..gastou(_dez, 'Energia', 1, dia: 2)
        ..temNoBanco(DateTime(2026, 12, 3), 1000);
      expect(
        sobre(extrato(_dez), 'Dinheiro no banco'),
        'atencao: No dia 03/12/2026 tinha R\$ 1.000,00. Esse saldo já é '
        'antigo.',
      );
    });
  });

  group('os gráficos', () {
    test('os tipos menores vão juntos e a soma continua a mesma', () {
      for (var i = 1; i <= 14; i++) {
        fazenda.gastou(_dez, 'Tipo $i', i * 10.0);
      }
      final e = extrato(_dez);
      expect(e.tipos, hasLength(10));
      expect(e.tipos.first.nome, 'Tipo 14');
      expect(e.tipos.last, (nome: 'Outros 5 tipos', valor: 150.0));
      expect(e.tipos.fold(0.0, (s, t) => s + t.valor), e.extrato.total);
    });

    test('mês a mês mostra os doze até o período, sem os vazios do começo', () {
      fazenda
        ..gastou(const Competencia(2025, 6), 'Energia', 1)
        ..todoMes(const Competencia(2026, 2), _nov, 'Energia', 100);
      final e = extrato(_nov);
      expect(e.porAno, isFalse);
      expect(e.tempo.map((t) => t.nome), [
        'fev/26',
        'mar',
        'abr',
        'mai',
        'jun',
        'jul',
        'ago',
        'set',
        'out',
        'nov',
      ]);
      expect(e.tempo.where((t) => t.doPeriodo).single.nome, 'nov');
      expect(e.media, 100);
    });

    test('com mais de doze meses, cada coluna é um ano', () {
      fazenda
        ..todoMes(
          const Competencia(2025, 1),
          const Competencia(2025, 12),
          'A',
          1,
        )
        ..todoMes(_jan, _dez, 'A', 2);
      final e = extrato(const Competencia(2023, 1), _dez);
      expect(e.porAno, isTrue);
      expect(e.tempo, [
        (nome: '2025', valor: 12.0, doPeriodo: true),
        (nome: '2026', valor: 24.0, doPeriodo: true),
      ]);
      expect(e.media, isNull);
      expect(
        extrato(const Competencia(2025, 7), _dez).tempo.first.nome,
        '2025, 6 meses',
      );
      expect(
        extrato(_jan, _dez).porAno,
        isFalse,
        reason: 'doze meses certos ainda são mês a mês',
      );
    });
  });

  test('gasto de funcionário: o do mês e a média do ano', () {
    final equipe = [
      PessoaEquipe(id: 1, nome: 'Fulano'),
      PessoaEquipe(id: 2, nome: 'Beltrano'),
      PessoaEquipe(id: 3, nome: 'Ciclana'),
    ];
    fazenda
      ..todoMes(_jan, _nov, 'Energia', 10)
      ..gastou(_jan, 'Farmácia', 120, pessoas: [1])
      ..gastou(_dez, 'Botas', 100, pessoas: [1, 2]);
    final e = extrato(_dez, null, equipe);
    expect(e.funcionarios.map((p) => (p.pessoa.nome, p.total)), [
      ('Beltrano', 50),
      ('Fulano', 50),
    ]);
    expect(e.mediaPorPessoa.desde, _jan);
    expect(
      e.mediaPorPessoa.pessoas.map((p) => (p.pessoa.nome, p.mediaPorMes)),
      [('Fulano', 14.17), ('Beltrano', 4.17)],
    );
    expect(
      extrato(_nov, _dez, equipe).mediaPorPessoa.daPessoa(1)?.mediaPorMes,
      25,
      reason: 'em vários meses a média é a deles mesmos',
    );
  });
}
