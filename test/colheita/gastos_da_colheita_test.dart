import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/gastos_da_colheita_despesas.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import 'cenario_colheita.dart';
import 'regras_da_colheita.dart' show pergunta, recusa;

/// A colheita ligada aos gastos de verdade (em memória), e não aos de mentira
/// das outras regras.
void main() {
  late CenarioColheita c;
  late DespesasService despesas;
  late ColheitaService colheita;

  setUp(() async {
    c = await CenarioColheita.criar(Repositorios.memoria());
    DateTime agora() => DateTime.utc(c.ano, 7, 20, 15);
    despesas = DespesasService(DespesasRepositoryMemoria(), agora: agora);
    colheita = ColheitaService(
      c.repos,
      gastos: ColheitaNosGastos(despesas),
      agora: agora,
    );
    await c.medida(c.baixada, valor: 30);
    await c.lancar({c.ana: 10, c.bento: 4}, data: c.dia(6, 1));
  });

  Future<PagamentoColheita> acertar(
    int pessoaId,
    ComoPagou como, {
    bool confirmado = false,
  }) => colheita.fecharAcerto(
    pessoaId: pessoaId,
    dias: {c.dia(6, 1)},
    data: c.dia(6, 10),
    como: como,
    por: 'Secretária',
    confirmado: confirmado,
  );

  ComoPagou cheque(String numero, {DateTime? bomPara}) => ComoPagou(
    forma: FormaPagamentoColheita.cheque,
    cheque: ChequeColheita(
      numero: numero,
      banco: 'Banco Teste',
      bomPara: bomPara ?? c.dia(7, 30),
    ),
  );

  test(
    'o acerto vira um gasto da pessoa, com o cheque esperando o banco',
    () async {
      final pago = await acertar(c.ana.id!, cheque('000123'));

      final dados = await despesas.carregar();
      final gasto = dados.contasDoMes.single;
      expect(gasto.conta, 'Colheita');
      expect(gasto.valor, 300);
      expect(gasto.data, c.dia(6, 10));
      expect(gasto.descricao, 'Colheita: Ana, 10 alqueires (01/06/${c.ano})');
      expect(gasto.pessoas.single.idPessoa, c.ana.id);
      expect(gasto.lancadoPor, 'Secretária');
      final pagamento = dados.pagamentos.single;
      expect(pagamento.numeroCheque, '000123');
      expect(pagamento.chequeBanco, 'Banco Teste');
      expect(pagamento.bomPara, c.dia(7, 30));
      expect(pagamento.quemRecebeu, 'Ana');
      expect(pagamento.chequeAguardando, isTrue);
      expect(await colheita.foraDosGastos([pago]), isEmpty);
    },
  );

  test('a chave Pix não vai para os gastos', () async {
    await acertar(
      c.ana.id!,
      const ComoPagou(
        forma: FormaPagamentoColheita.pix,
        chavePix: 'ana@example.com',
      ),
    );
    final dados = await despesas.carregar();
    final gasto = dados.contasDoMes.single;
    final pagamento = dados.pagamentos.single;
    expect(pagamento.forma, FormaPagamento.pix);
    expect(
      [
        gasto.descricao,
        gasto.observacao,
        pagamento.observacao,
        pagamento.quemRecebeu,
      ].join(' '),
      isNot(contains('example.com')),
    );
  });

  test(
    'cheque com número repetido pergunta, e sem o sim nada fica pago',
    () async {
      await acertar(c.ana.id!, cheque('000123'));

      await expectLater(
        acertar(c.bento.id!, cheque('000123')),
        pergunta('000123'),
      );
      expect((await colheita.conta(c.bento.id!)).dias, hasLength(1));
      expect((await despesas.carregar()).contasDoMes, hasLength(1));

      await acertar(c.bento.id!, cheque('000123'), confirmado: true);
      expect((await colheita.conta(c.bento.id!)).dias, isEmpty);
      expect((await despesas.carregar()).contasDoMes, hasLength(2));
    },
  );

  test('desfazer tira dos gastos', () async {
    final pago = await acertar(c.ana.id!, cheque('000123'));
    await colheita.desfazer([pago.id!], por: 'Secretária');

    final dados = await despesas.carregar();
    expect(dados.contasDoMes, isEmpty);
    expect(dados.pagamentos, isEmpty);
    expect((await colheita.conta(c.ana.id!)).dias, hasLength(1));
  });

  test('cheque que o banco já descontou não deixa desfazer', () async {
    final pago = await acertar(c.ana.id!, cheque('000123'));
    await despesas.darBaixaCheque(
      idPagamento: (await despesas.carregar()).pagamentos.single.id!,
      diaDesconto: c.dia(6, 20),
      por: 'Secretária',
    );

    await expectLater(
      colheita.desfazer([pago.id!], por: 'Secretária'),
      recusa('já foi descontado'),
    );
    expect(
      (await colheita.recibos([pago.id!])).single.pagamento.desfeito,
      isFalse,
    );
    expect((await colheita.conta(c.ana.id!)).dias, isEmpty);
  });

  group('a turma de uma vez', () {
    /// Fecha o acerto da Ana e do Bento, com um cheque para cada.
    Future<List<PagamentoColheita>> acertarTurma(
      String daAna,
      String doBento, {
      DateTime? bomPara,
      bool confirmado = false,
    }) async => colheita.fecharTurma(
      await c.turma({
        c.ana: cheque(daAna, bomPara: bomPara),
        c.bento: cheque(doBento, bomPara: bomPara),
      }),
      de: c.dia(1, 1),
      ate: c.dia(12, 31),
      data: c.dia(6, 10),
      por: 'Secretária',
      confirmado: confirmado,
    );

    Future<void> ninguemRecebeu() async {
      expect(await c.repos.colheita.contarPagamentos(), 0);
      final dados = await despesas.carregar();
      expect(dados.contasDoMes, isEmpty);
      expect(dados.pagamentos, isEmpty);
    }

    test('cada pessoa vira um gasto, com o cheque dela', () async {
      final pagos = await acertarTurma('000101', '000102');

      final dados = await despesas.carregar();
      expect(
        {for (final g in dados.contasDoMes) g.pessoas.single.idPessoa: g.valor},
        {c.ana.id: 300, c.bento.id: 120},
      );
      expect(
        {for (final p in dados.pagamentos) p.quemRecebeu: p.numeroCheque},
        {'Ana': '000101', 'Bento': '000102'},
      );
      expect(await colheita.foraDosGastos(pagos), isEmpty);
    });

    test('a mesma folha para duas pessoas pergunta antes de gravar', () async {
      await expectLater(
        acertarTurma('000101', '000101'),
        pergunta('Já existe cheque com o nº 000101'),
      );
      await ninguemRecebeu();

      await acertarTurma('000101', '000101', confirmado: true);
      expect((await despesas.carregar()).contasDoMes, hasLength(2));
    });

    test('o aviso que vale para todos aparece uma vez só', () async {
      await expectLater(
        acertarTurma('000101', '000102', bomPara: c.dia(6, 1)),
        throwsA(
          isA<ValorForaDoComumException>().having(
            (e) => 'antes da entrega do cheque'.allMatches(e.mensagem),
            'vezes que o aviso aparece',
            hasLength(1),
          ),
        ),
      );
      await ninguemRecebeu();
    });

    test('desfazer tira todos dos gastos, ou nenhum', () async {
      final pagos = await acertarTurma('000101', '000102');
      final ids = [for (final p in pagos) p.id!];
      final [umCheque, _] = (await despesas.carregar()).pagamentos;
      await despesas.darBaixaCheque(
        idPagamento: umCheque.id!,
        diaDesconto: c.dia(6, 20),
        por: 'Secretária',
      );

      await expectLater(
        colheita.desfazer(ids, por: 'Secretária'),
        recusa('já foi descontado'),
      );
      expect(
        (await colheita.recibos(ids)).any((r) => r.pagamento.desfeito),
        isFalse,
      );
      expect((await despesas.carregar()).contasDoMes, hasLength(2));

      await despesas.desfazerBaixa(umCheque.id!);
      await colheita.desfazer(ids, por: 'Secretária');
      expect((await despesas.carregar()).contasDoMes, isEmpty);
      expect((await colheita.conta(c.ana.id!)).dias, hasLength(1));
      expect((await colheita.conta(c.bento.id!)).dias, hasLength(1));
    });
  });
}
