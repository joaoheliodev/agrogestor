import 'package:caderno_fazenda/despesas/banco_service.dart';
import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/saldo_livre.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:test/test.dart';

import '../ajuda/extrato_exemplo.dart';

void main() {
  var agora = DateTime(2026, 12, 23, 10, 15, 30, 999);
  late DespesasService despesas;
  late BancoService banco;

  setUp(() {
    agora = DateTime(2026, 12, 23, 10, 15, 30, 999);
    despesas = DespesasService(
      DespesasRepositoryMemoria(
        DadosDespesas(
          contas: const [
            ContaDespesa(nome: 'Adubo'),
            ContaDespesa(nome: 'Diesel'),
            ContaDespesa(nome: 'Energia', tipo: TipoConta.fixa),
          ],
        ),
      ),
      agora: () => agora,
    );
    banco = BancoService(despesas.gravador);
  });

  Future<ResultadoGasto> lancar(
    double valor,
    int dia, {
    String conta = 'Adubo',
    String oQue = 'adubo do talhão',
    FormaPagamento? forma = FormaPagamento.pix,
    String cheque = '',
    String quem = '',
    int? idSaida,
  }) => despesas.lancarGasto(
    NovoGasto(
      conta: conta,
      descricao: oQue,
      valor: valor,
      data: DateTime(2026, 12, dia),
      forma: forma,
      numeroCheque: cheque,
      quemRecebeu: quem,
      idSaida: idSaida,
    ),
    por: 'Ciclana',
    confirmado: true,
  );

  Future<ResultadoDoExtrato> trazer(
    List<LinhaDeTeste> linhas, {
    String? saldo,
  }) async {
    final resultado = await banco.guardar(
      banco.ler(extratoDeTeste(linhas, saldo: saldo)),
      por: 'Ciclana',
    );
    agora = agora.add(const Duration(minutes: 5));
    return resultado;
  }

  Future<List<SituacaoDaSaida>> pendentes() async =>
      saidasPendentes(await despesas.carregar());

  Future<Pagamento> pagamento(int id) async =>
      (await despesas.carregar()).pagamentos.firstWhere((p) => p.id == id);

  Matcher recusa(String trecho) => throwsA(
    isA<DadoInvalidoException>().having(
      (e) => e.motivo,
      'motivo',
      contains(trecho),
    ),
  );

  test('liga o que bate, dá baixa no cheque e mostra o que sobra', () async {
    final pix = await lancar(350, 2);
    final cheque = await lancar(
      1200.5,
      1,
      forma: FormaPagamento.cheque,
      cheque: '850123',
    );
    final cartao = await lancar(80, 5, forma: FormaPagamento.cartao);

    final linhas = <LinhaDeTeste>[
      ('20261203', '-350.00', 'Pix - Enviado', documento: ''),
      ('20261210', '-1200.50', 'Cheque Compensado', documento: '0850123'),
      ('20261205', '-80.00', 'Pagto conta de agua', documento: ''),
    ];
    final previa = await banco.previa(banco.ler(extratoDeTeste(linhas)));
    expect(previa.ligadas, hasLength(2));
    expect((await despesas.carregar()).saidasDoBanco, isEmpty);

    final r = await trazer(linhas);
    expect(r.novas, hasLength(3));
    expect(r.cheques.single.pagamento.id, cheque.pagamento!.id);
    expect(r.pendentes.single.historico, 'Pagto conta de agua');

    expect((await pagamento(pix.pagamento!.id!)).conferidoNoBanco, isTrue);
    final baixado = await pagamento(cheque.pagamento!.id!);
    expect(baixado.dataDesconto, DateTime(2026, 12, 10));
    // A fatura do cartão vem depois, com tudo junto.
    expect((await pagamento(cartao.pagamento!.id!)).conferidoNoBanco, isFalse);
  });

  test('compra no débito bate com o pagamento no cartão', () async {
    await lancar(80, 5, forma: FormaPagamento.cartao);
    final r = await trazer([
      ('20261205', '-80.00', 'Compra com Cartão POSTO', documento: ''),
    ]);
    expect(r.pendentes, isEmpty);
  });

  test('um cheque que pagou dois gastos bate com a linha do banco', () async {
    Future<int> parte(double valor) async => (await lancar(
      valor,
      1,
      forma: FormaPagamento.cheque,
      cheque: '850300',
    )).pagamento!.id!;
    final ids = {await parte(300), await parte(200)};

    final r = await trazer([
      ('20261210', '-500.00', 'Cheque Compensado', documento: '850300'),
    ]);
    expect(r.pendentes, isEmpty);
    expect(r.ligadas.map((l) => l.pagamento.id).toSet(), ids);
    for (final id in ids) {
      expect((await pagamento(id)).dataDesconto, DateTime(2026, 12, 10));
    }
  });

  test('cheque de dois gastos com soma diferente vira sugestão', () async {
    for (final valor in [300.0, 150.0]) {
      await lancar(valor, 1, forma: FormaPagamento.cheque, cheque: '850300');
    }
    await lancar(50, 1, forma: FormaPagamento.cheque, cheque: '850301');
    final r = await trazer([
      ('20261210', '-500.00', 'Cheque Compensado', documento: '850300'),
    ]);
    expect(r.ligadas, isEmpty);
    final dados = await despesas.carregar();
    final sugestoes = sugestoesPara(
      dados,
      saidasPendentes(dados).single,
      DateTime(2026, 12, 23),
    );
    expect(sugestoes.paraSomar.map((p) => p.valor), {300, 150});
  });

  test('valor igual: escolhe pelo nome e depois pelo dia', () async {
    final loja = await lancar(500, 4, quem: 'Agro Fulano');
    final posto = await lancar(500, 5, quem: 'Posto Beltrano');
    final r = await trazer([
      ('20261205', '-500.00', 'Pix - Enviado AGRO FULANO', documento: ''),
      ('20261206', '-500.00', 'Pix - Enviado', documento: ''),
    ]);
    expect(
      {for (final l in r.ligadas) l.saida.data.day: l.pagamento.id},
      {5: loja.pagamento!.id, 6: posto.pagamento!.id},
    );
  });

  test('não liga quando o dia está longe ou o cheque é outro', () async {
    await lancar(500, 1);
    await lancar(700, 1, forma: FormaPagamento.cheque, cheque: '850123');
    final r = await trazer([
      ('20261205', '-500.00', 'Pix - Enviado', documento: ''),
      ('20261205', '-700.00', 'Cheque Compensado', documento: '850999'),
    ]);
    expect(r.ligadas, isEmpty);

    // Os dois aparecem como sugestão, e a pessoa decide.
    final dados = await despesas.carregar();
    for (final s in saidasPendentes(dados)) {
      final sugestoes = sugestoesPara(dados, s, DateTime(2026, 12, 23));
      expect(sugestoes.pagamentos, hasLength(1));
    }
  });

  group('trazer de novo', () {
    const pix = ('20261203', '-100.00', 'Pix - Enviado A', documento: '1');
    const outro = ('20261203', '-100.00', 'Pix - Enviado B', documento: '2');

    test('o mesmo extrato não duplica', () async {
      await trazer([pix, pix, outro]);
      final r = await trazer([pix, pix, outro]);
      expect(r.novas, isEmpty);
      expect(r.repetidas, 3);
      expect((await despesas.carregar()).saidasDoBanco, hasLength(3));
    });

    test('só entra o que faltava', () async {
      await trazer([pix]);
      final r = await trazer([outro, pix, pix]);
      expect(r.novas.map((s) => s.historico), {
        'Pix - Enviado B',
        'Pix - Enviado A',
      });
    });

    test('o banco mudou o texto da linha: continua sendo uma só', () async {
      await trazer([pix]);
      final r = await trazer([
        ('20261203', '-100.00', 'PIX ENVIADO - A 03/12 10:00', documento: ''),
      ]);
      expect(r.novas, isEmpty);
    });
  });

  test('cheque que volta fica em aberto de novo', () async {
    final cheque = await lancar(
      500,
      1,
      forma: FormaPagamento.cheque,
      cheque: '850125',
    );
    const caiu = (
      '20261204',
      '-500.00',
      'Cheque Compensado',
      documento: '850125',
    );
    await trazer([caiu]);
    expect((await pagamento(cheque.pagamento!.id!)).chequeAguardando, isFalse);

    final r = await trazer([
      caiu,
      ('20261206', '500.00', 'Cheque Devolvido', documento: '850125'),
    ]);
    expect(r.voltaram.single.pagamento!.id, cheque.pagamento!.id);
    expect((await pagamento(cheque.pagamento!.id!)).chequeAguardando, isTrue);
    expect((await despesas.carregar()).saidasDoBanco, isEmpty);
  });

  test('desfazer tira as saídas e solta os pagamentos', () async {
    final cheque = await lancar(
      500,
      1,
      forma: FormaPagamento.cheque,
      cheque: '850125',
    );
    await trazer([
      ('20261204', '-500.00', 'Cheque Compensado', documento: '850125'),
      ('20261204', '-90.00', 'Pix - Enviado', documento: ''),
    ], saldo: '700.00');
    var dados = await despesas.carregar();
    expect(dados.saldos.single.valor, 700);
    final trazido = extratosTrazidos(dados).single;
    expect(trazido.em, DateTime(2026, 12, 23, 10, 15, 30));

    final soltos = await banco.desfazer(trazido.em, por: 'Ciclana');
    expect(soltos.single.id, cheque.pagamento!.id);
    dados = await despesas.carregar();
    expect(dados.saidasDoBanco, isEmpty);
    expect(dados.saldos, isEmpty);
    expect(dados.contasDoMes, hasLength(1));
    expect(dados.pagamentos.single.chequeAguardando, isTrue);
    await expectLater(
      banco.desfazer(trazido.em, por: 'Ciclana'),
      recusa('já foi tirado'),
    );
  });

  group('resolver o que ninguém lançou', () {
    late SituacaoDaSaida saida;

    setUp(() async {
      await trazer([
        ('20261210', '-900.00', 'Pagto cartao credito', documento: ''),
      ]);
      saida = (await pendentes()).single;
    });

    test('lançar o gasto a partir da saída', () async {
      final g = await lancar(900, 10, idSaida: saida.saida.id);
      expect(g.pagamento!.saidaDoBanco, saida.saida.chave);
      expect(await pendentes(), isEmpty);
    });

    test('lançar só uma parte: avisa quanto falta', () async {
      await lancar(300, 10, idSaida: saida.saida.id);
      expect((await pendentes()).single.falta, 600);
      await expectLater(
        lancar(700, 10, idSaida: saida.saida.id),
        recusa('com R\$ 300,00 já lançados'),
      );
      await banco.explicar(saida.saida.id!, 'juros do cartão', por: 'Ciclana');
      expect(await pendentes(), isEmpty);
    });

    test('dizer que a fatura pagou várias compras', () async {
      final a = await lancar(500, 1, forma: FormaPagamento.cartao);
      final b = await lancar(400, 3, forma: FormaPagamento.cartao);
      final c = await lancar(200, 3, forma: FormaPagamento.cartao);
      final dados = await despesas.carregar();
      final sugestoes = sugestoesPara(dados, saida, DateTime(2026, 12, 23));
      expect(sugestoes.pagamentos, isEmpty);
      expect(sugestoes.paraSomar, hasLength(3));

      final ids = {a.pagamento!.id!, b.pagamento!.id!};
      await expectLater(
        banco.ligar(saida.saida.id!, {
          ...ids,
          c.pagamento!.id!,
        }, por: 'Ciclana'),
        recusa('aqui são R\$ 1.100,00'),
      );
      final r = await banco.ligar(saida.saida.id!, ids, por: 'Ciclana');
      expect(r.falta, 0);
      expect(await pendentes(), isEmpty);

      await banco.desligar(a.pagamento!.id!, por: 'Ciclana');
      expect((await pendentes()).single.falta, 500);
    });

    test('dizer que não é gasto, e voltar atrás', () async {
      await expectLater(
        banco.explicar(saida.saida.id!, ' ', por: 'Ciclana'),
        throwsA(isA<DadoInvalidoException>()),
      );
      final s = await banco.explicar(
        saida.saida.id!,
        'foi para a poupança',
        por: 'Ciclana',
      );
      expect(s.explicadoPor, 'Ciclana');
      expect(await pendentes(), isEmpty);
      // Quem ainda via a saída na lista não lança por cima.
      await expectLater(
        lancar(900, 10, idSaida: saida.saida.id),
        recusa('já está resolvida'),
      );
      expect((await despesas.carregar()).contasDoMes, isEmpty);
      await banco.tirarExplicacao(saida.saida.id!, por: 'Ciclana');
      expect(await pendentes(), hasLength(1));
      expect((await despesas.carregar()).saidasDoBanco.single.explicadoPor, '');
    });

    test('pagar uma conta que estava em aberto', () async {
      final conta = await lancar(900, 8, forma: null);
      final dados = await despesas.carregar();
      final sugestoes = sugestoesPara(dados, saida, DateTime(2026, 12, 23));
      expect(sugestoes.aPagar.single.id, conta.gasto.id);
      final r = await despesas.pagarGasto(
        conta.gasto.id!,
        NovoPagamento(
          forma: FormaPagamento.boleto,
          data: saida.saida.data,
          idSaida: saida.saida.id,
        ),
        por: 'Ciclana',
      );
      expect(r.pagamento!.conferidoNoBanco, isTrue);
      expect(await pendentes(), isEmpty);
    });

    test('lembra do que foi da outra vez', () async {
      await lancar(900, 10, oQue: 'fatura', idSaida: saida.saida.id);
      await trazer([
        ('20261220', '-333.00', 'Pagto cartao credito', documento: '9'),
      ]);
      final dados = await despesas.carregar();
      final outra = saidasPendentes(dados).single;
      final sugestoes = sugestoesPara(dados, outra, DateTime(2026, 12, 23));
      expect(sugestoes.parecido!.descricao, 'fatura');
    });
  });

  test('gasto lançado depois do extrato se liga sozinho', () async {
    await trazer([
      ('20261210', '-90.00', 'Pix - Enviado', documento: ''),
      ('20261211', '-120.00', 'Cheque Compensado', documento: '850200'),
    ]);
    final pix = await lancar(90, 9);
    expect(pix.pagamento!.conferidoNoBanco, isTrue);
    final cheque = await lancar(
      120,
      2,
      forma: FormaPagamento.cheque,
      cheque: '850200',
    );
    expect(cheque.pagamento!.dataDesconto, DateTime(2026, 12, 11));
    expect(await pendentes(), isEmpty);
  });

  group('a turma da colheita paga no Pix, todos com o mesmo valor', () {
    Future<Map<String, String?>> pagar(List<String> nomes) async {
      await despesas.lancarGastos([
        for (final (i, nome) in nomes.indexed)
          NovoGasto(
            conta: 'Colheita',
            descricao: 'Colheita: $nome, 20 alqueires',
            valor: 640,
            data: DateTime(2026, 12, 22),
            forma: FormaPagamento.pix,
            quemRecebeu: nome,
            origem: OrigemGasto('colheita', i + 1),
          ),
      ], por: 'Ciclana');
      final dados = await despesas.carregar();
      return {
        for (final s in situacaoDasSaidas(dados))
          s.saida.historico: s.pagamentos.singleOrNull?.quemRecebeu,
      };
    }

    test('quem ainda não saiu no banco não pega a saída de outro', () async {
      await trazer([
        ('20261222', '-640.00', 'Pix - Enviado ELZA SOUZA', documento: ''),
      ]);
      expect(await pagar(['Bento Silva', 'Elza Souza']), {
        'Pix - Enviado ELZA SOUZA': 'Elza Souza',
      });
    });

    test('marido e mulher: o primeiro nome separa os dois', () async {
      await trazer([
        ('20261222', '-640.00', 'Pix - Enviado MARIA SOUZA', documento: '1'),
        ('20261223', '-640.00', 'Pix - Enviado JOAO SOUZA', documento: '2'),
      ]);
      expect(await pagar(['João Souza', 'Maria Souza']), {
        'Pix - Enviado MARIA SOUZA': 'Maria Souza',
        'Pix - Enviado JOAO SOUZA': 'João Souza',
      });
    });
  });

  test('o valor corrigido encontra a saída; o desligado não volta', () async {
    await trazer([
      ('20261210', '-512.30', 'Pagamento de Boleto', documento: ''),
    ]);
    final g = await lancar(500, 10, forma: FormaPagamento.boleto);
    expect(g.pagamento!.conferidoNoBanco, isFalse);
    await despesas.mudarGasto(
      g.gasto.id!,
      NovoGasto(
        conta: 'Adubo',
        descricao: 'adubo com juros',
        valor: 512.3,
        data: DateTime(2026, 12, 10),
      ),
      por: 'Ciclana',
    );
    final id = g.pagamento!.id!;
    expect((await pagamento(id)).conferidoNoBanco, isTrue);

    await banco.desligar(id, por: 'Ciclana');
    await despesas.mudarPagamento(
      id,
      NovoPagamento(
        forma: FormaPagamento.boleto,
        data: DateTime(2026, 12, 10),
        quemRecebeu: 'Loja',
      ),
      por: 'Ciclana',
    );
    expect((await pagamento(id)).conferidoNoBanco, isFalse);
  });

  test('mostra o que foi lançado e não apareceu no banco', () async {
    final some = await lancar(444, 5);
    await lancar(555, 22); // o banco ainda pode descontar
    await lancar(66, 5, forma: FormaPagamento.dinheiro);
    await lancar(77, 5, forma: FormaPagamento.cheque, cheque: '1');
    expect(lancadosQueNaoSairam(await despesas.carregar()), isEmpty);
    await trazer([
      ('20261202', '-1.00', 'Tarifa', documento: ''),
      ('20261210', '-2.00', 'Tarifa', documento: ''),
      ('20261220', '-3.00', 'Tarifa', documento: ''),
    ]);
    expect(lancadosQueNaoSairam(await despesas.carregar()).map((p) => p.id), [
      some.pagamento!.id,
    ]);
  });

  test('saldo digitado some quando o extrato diz a conta', () async {
    await banco.anotarSaldoDeHoje(valor: 900, por: 'Ciclana');
    await banco.anotarSaldoDeHoje(valor: 950, por: 'Ciclana');
    var s = saldoLivre(await despesas.carregar(), DateTime(2026, 12, 23));
    expect(s.saldo, 950);
    await trazer([
      ('20261202', '-1.00', 'Tarifa', documento: ''),
    ], saldo: '800.00');
    s = saldoLivre(await despesas.carregar(), DateTime(2026, 12, 23));
    expect(s.saldo, 800);
  });

  test('a mesma conta com e sem acento é uma conta só', () async {
    await banco.anotarSaldoDeHoje(
      contaBanco: 'Cooperativa São José',
      valor: 900,
      por: 'Ciclana',
    );
    await banco.anotarSaldoDeHoje(
      contaBanco: 'COOPERATIVA SAO JOSE',
      valor: 950,
      por: 'Ciclana',
    );
    agora = agora.add(const Duration(days: 1));
    await banco.anotarSaldoDeHoje(
      contaBanco: 'Cooperativa Sao José',
      valor: 700,
      por: 'Ciclana',
    );
    final dados = await despesas.carregar();
    expect([for (final s in dados.saldos) s.valor], [950, 700]);
    expect(saldoLivre(dados, agora).saldo, 700);
  });

  test('compara o número do cheque', () {
    expect(mesmoCheque('850123', '0850123'), isTrue);
    expect(mesmoCheque('850.123', '850123-7'), isTrue);
    expect(mesmoCheque('12', '123'), isFalse);
    expect(mesmoCheque('850123', '850124'), isFalse);
    expect(mesmoCheque('', '0'), isFalse);
  });
}
