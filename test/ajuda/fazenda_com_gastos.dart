import 'package:caderno_fazenda/despesas/banco_service.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/fixos_service.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';

import 'extrato_exemplo.dart';

const _quem = 'Secretária de teste';

/// Um ano de gastos de uma fazenda inventada, para ver as telas e o PDF
/// cheios: gastos fixos (um veio diferente, um ninguém lançou), gastos de
/// funcionário, cheques, contas por pagar, pagamentos sem explicação e um
/// extrato do banco.
///
/// [pessoas] são os números de pelo menos quatro funcionários.
Future<void> lancarUmAnoDeGastos(
  DespesasService gastos, {
  required List<int> pessoas,
}) async {
  final hoje = gastos.gravador.hoje;
  final esteMes = Competencia.de(hoje);
  DateTime ha(int dias) => DateTime(hoje.year, hoje.month, hoje.day - dias);

  final meses = [esteMes];
  while (meses.length < 13) {
    meses.add(meses.last.anterior);
  }
  final fixos = FixosService(gastos.gravador);
  for (final (nome, valor, dia, variacao) in const [
    ('Energia', 820.0, 10, 120.0),
    ('Arrendamento', 1500.0, 5, 0.0),
    ('Contador', 650.0, 15, 0.0),
    ('Internet e telefone', 189.9, 20, 0.0),
  ]) {
    await fixos.definir(
      conta: nome,
      contaNova: true,
      valor: valor,
      diaVencimento: dia,
      variacao: variacao,
      aPartirDe: meses.last,
      por: _quem,
    );
  }

  Future<ContaDoMes> lancar(NovoGasto g) async =>
      (await gastos.lancarGasto(g, por: _quem, confirmado: true)).gasto;

  Future<void> gasto(
    String conta,
    String descricao,
    double valor,
    DateTime dia, {
    FormaPagamento forma = FormaPagamento.pix,
    List<int> de = const [],
    String para = '',
  }) async {
    if (dia.isAfter(hoje)) {
      return;
    }
    await lancar(
      NovoGasto(
        conta: conta,
        contaNova: true,
        descricao: descricao,
        valor: valor,
        data: dia,
        forma: forma,
        pessoas: de,
        quemRecebeu: para,
      ),
    );
  }

  final [um, dois, tres, quatro, ...] = pessoas;
  for (final (i, mes) in meses.reversed.indexed) {
    DateTime em(int dia) => DateTime(mes.ano, mes.mes, dia);
    final passado = mes == esteMes.anterior;
    await gasto('Arrendamento', '', 1500, em(5));
    await gasto(
      'Energia',
      '',
      passado ? 1312.4 : 780.0 + (i % 5) * 31.7,
      em(10),
      forma: FormaPagamento.debitoAutomatico,
    );
    if (!passado) {
      await gasto('Contador', '', 650, em(15), forma: FormaPagamento.boleto);
    }
    await gasto('Internet e telefone', '', 189.9, em(20));
    for (final (dia, litros) in [(3, 180 + i * 7), (17, 210 + i * 4)]) {
      await gasto(
        'Combustível',
        '$litros litros de diesel',
        centavos(litros * 6.19),
        em(dia),
        para: 'Posto do trevo',
      );
    }
    if (i % 3 == 1) {
      await gasto(
        'Peças e oficina',
        'Conserto do pulverizador',
        640.0 + i * 85,
        em(12),
        forma: FormaPagamento.dinheiro,
        para: 'Oficina exemplo',
      );
    }
    if (i.isEven) {
      await gasto(
        'Remédio e consulta',
        'Farmácia',
        86.5 + i * 9,
        em(8),
        de: [um],
      );
    } else {
      await gasto('Transporte', 'Passagem de ônibus', 124, em(9), de: [dois]);
    }
    if (i % 4 == 0) {
      await gasto(
        'EPI e uniforme',
        'Botas e luvas',
        418,
        em(14),
        de: [um, dois, tres, quatro],
      );
    }
    if (i % 6 == 3) {
      await gasto('Adubo', '8 toneladas de 20-05-20', 16480, em(6));
    }
  }

  // O adubo deste mês foi em cheque, em duas partes que ninguém descontou.
  final adubo = await lancar(
    NovoGasto(
      conta: 'Adubo',
      descricao: '10 toneladas de 20-05-20',
      valor: 21350,
      data: ha(20),
    ),
  );
  for (final (numero, valor, dias) in const [
    ('000131', 10675.0, 10),
    ('000132', 10675.0, 40),
  ]) {
    await gastos.pagarGasto(
      adubo.id!,
      NovoPagamento(
        forma: FormaPagamento.cheque,
        valor: valor,
        data: ha(20),
        numeroCheque: numero,
        chequeBanco: 'Banco do Brasil',
        bomPara: ha(20 - dias),
        quemRecebeu: 'Cooperativa exemplo',
      ),
      por: _quem,
    );
  }
  for (final (numero, conta, descricao, valor, dias, para) in const [
    (
      '000118',
      'Frete',
      'Frete do café até a cooperativa',
      1240.0,
      160,
      'Caminhoneiro exemplo',
    ),
    (
      '000127',
      'Peças e oficina',
      'Pneu do trator',
      2890.0,
      34,
      'Borracharia exemplo',
    ),
    (
      '000130',
      'Defensivo',
      '20 litros de fungicida',
      3180.0,
      12,
      'Cooperativa exemplo',
    ),
  ]) {
    await lancar(
      NovoGasto(
        conta: conta,
        contaNova: true,
        descricao: descricao,
        valor: valor,
        data: ha(dias),
        forma: FormaPagamento.cheque,
        numeroCheque: numero,
        chequeBanco: 'Banco do Brasil',
        quemRecebeu: para,
      ),
    );
  }

  // Duas contas por pagar: uma passou do dia, a outra vence logo.
  for (final (conta, descricao, valor, vence) in [
    ('Imposto', 'ITR, segunda parcela', 742.3, ha(5)),
    ('Peças e oficina', 'Revisão da colheitadeira', 1980.0, ha(-4)),
  ]) {
    await lancar(
      NovoGasto(
        conta: conta,
        contaNova: true,
        descricao: descricao,
        valor: valor,
        data: ha(15),
        vencimento: vence,
      ),
    );
  }

  // Ninguém sabe o que foi: um já foi explicado, o outro não.
  await lancar(
    NovoGasto(
      conta: 'Não identificado',
      contaNova: true,
      naoIdentificado: true,
      valor: 385,
      data: ha(9),
      forma: FormaPagamento.pix,
    ),
  );
  await lancar(
    NovoGasto(
      conta: 'Não identificado',
      naoIdentificado: true,
      explicacao: 'Era o conserto da bomba d\'água',
      valor: 260,
      data: ha(18),
      forma: FormaPagamento.pix,
    ),
  );

  final banco = BancoService(gastos.gravador);
  String dia(int dias) => dataIso(ha(dias)).replaceAll('-', '');
  await banco.guardar(
    banco.ler(
      extratoDeTeste(
        [
          (dia(18), '-260.00', 'PIX ENVIADO BOMBA', documento: ''),
          (dia(12), '-3180.00', 'CHEQUE COMPENSADO', documento: '000130'),
          (dia(9), '-385.00', 'PIX ENVIADO FULANO', documento: ''),
          (dia(6), '-540.00', 'PIX ENVIADO MERCADO EXEMPLO', documento: ''),
          (dia(4), '-2000.00', 'TRANSFERENCIA POUPANCA', documento: ''),
          (dia(2), '-96.40', 'TARIFA PACOTE DE SERVICOS', documento: ''),
        ],
        saldo: '27480.55',
        diaDoSaldo: dia(1),
      ),
    ),
    por: _quem,
  );
  final poupanca = (await gastos.carregar()).saidasDoBanco.firstWhere(
    (s) => s.valor == 2000,
  );
  await banco.explicar(poupanca.id!, 'Foi guardado na poupança', por: _quem);
}
