import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/pendencias.dart';
import 'package:test/test.dart';

void main() {
  final hoje = DateTime(2026, 12, 23);
  const nov = Competencia(2026, 11);
  const dez = Competencia(2026, 12);

  ContaDoMes gasto(
    int id,
    String conta,
    double valor, {
    Competencia mes = dez,
    int dia = 10,
    String descricao = '',
    List<int> pessoas = const [],
    bool naoIdentificado = false,
    String explicacao = '',
    DateTime? vencimento,
  }) => ContaDoMes(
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
    vencimento: vencimento,
    lancadoEm: DateTime(mes.ano, mes.mes, dia),
  );

  Pagamento pago(
    ContaDoMes gasto,
    FormaPagamento forma,
    double valor, {
    String cheque = '',
    String quem = '',
    DateTime? caiu,
    DateTime? em,
  }) => Pagamento(
    id: 100 + gasto.id! * 10 + forma.index,
    conta: gasto.conta,
    mesDaConta: gasto.mes,
    numeroDaConta: gasto.numero,
    forma: forma,
    valor: valor,
    data: em ?? gasto.data,
    numeroCheque: cheque,
    quemRecebeu: quem,
    dataDesconto: caiu,
  );

  SaidaDoBanco saida(int id, double valor, {String explicacao = ''}) =>
      SaidaDoBanco(
        id: id,
        data: DateTime(2026, 12, 9),
        valor: valor,
        historico: 'Pix - Enviado',
        chave: 'chave-$id',
        explicacao: explicacao,
        importadoEm: DateTime(2026, 12, 20),
      );

  final diesel = gasto(1, 'Diesel', 300, descricao: 'Óleo do trator', dia: 12);
  final uniforme = gasto(2, 'Uniforme', 90, pessoas: [7, 8], dia: 3);
  final sumido = gasto(3, 'Outros', 45, naoIdentificado: true);
  final contado = gasto(
    4,
    'Outros',
    20,
    naoIdentificado: true,
    explicacao: 'era a vacina do cachorro',
  );
  final energia = gasto(
    5,
    'Energia',
    500,
    mes: nov,
    vencimento: DateTime(2026, 12, 20),
  );
  final dados = DadosDespesas(
    contas: const [
      ContaDespesa(nome: 'Diesel'),
      ContaDespesa(nome: 'Uniforme'),
      ContaDespesa(nome: 'Outros'),
      ContaDespesa(nome: 'Energia'),
    ],
    contasDoMes: [diesel, uniforme, sumido, contado, energia],
    pagamentos: [
      pago(diesel, FormaPagamento.cheque, 200, cheque: '850', quem: 'Posto'),
      pago(uniforme, FormaPagamento.pix, 90, quem: 'Loja da Praça'),
      pago(sumido, FormaPagamento.dinheiro, 45),
      pago(contado, FormaPagamento.dinheiro, 20),
    ],
    saidasDoBanco: [
      saida(1, 77),
      saida(2, 1000, explicacao: 'poupança'),
    ],
  );

  ExtratoDeGastos extrato({
    Competencia de = dez,
    Competencia ate = dez,
    String? conta,
    int? idPessoa,
    FormaPagamento? forma,
    SituacaoNoExtrato? situacao,
    String texto = '',
    Set<int> comRecibo = const {},
  }) => montarExtrato(
    dados,
    FiltroGastos(
      de: de,
      ate: ate,
      conta: conta,
      idPessoa: idPessoa,
      forma: forma,
      situacao: situacao,
      texto: texto,
    ),
    hoje: hoje,
    comRecibo: comRecibo,
  );

  List<int?> ids(ExtratoDeGastos e) => [for (final g in e.gastos) g.gasto.id];

  group('extrato', () {
    test('o mês todo, em ordem de dia, com as somas que fecham', () {
      final e = extrato();
      expect(ids(e), [2, 3, 4, 1]);
      expect(e.total, 455);
      expect(e.faltaPagar, 100);
      expect(e.chequesPorCair, 200);
      expect(e.pago, 155);
      expect(e.semExplicacao.map((g) => g.gasto.id), [3]);
      // Fora da soma: ainda não se sabe se é gasto.
      expect(e.semLancamento.single.saida.valor, 77);
      expect(e.naoSaoGasto.single.saida.valor, 1000);
      expect(e.porTipo.map((t) => (t.conta, t.valor, t.quantos)), [
        ('Diesel', 300, 1),
        ('Uniforme', 90, 1),
        ('Outros', 65, 2),
      ]);
    });

    test('separa por mês, tipo, forma e situação', () {
      expect(ids(extrato(de: nov)), [5, 2, 3, 4, 1]);
      expect(ids(extrato(conta: 'outros')), [3, 4]);
      expect(ids(extrato(forma: FormaPagamento.pix)), [2]);
      final falta = SituacaoNoExtrato.deCodigo('falta-pagar');
      expect(ids(extrato(situacao: falta)), [1]);
      expect(ids(extrato(situacao: SituacaoNoExtrato.chequePorCair)), [1]);
      expect(
        ids(extrato(situacao: SituacaoNoExtrato.semRecibo, comRecibo: {2, 3})),
        [4, 1],
      );
      expect(SituacaoNoExtrato.deCodigo('outra'), isNull);
    });

    test('funcionário: a soma é a parte dele', () {
      final e = extrato(idPessoa: 8);
      expect(ids(e), [2]);
      expect(e.total, 45);
      expect(e.semLancamento, isEmpty);
    });

    test('procura sem ligar para acento, em tudo o que foi escrito', () {
      expect(ids(extrato(texto: 'oleo')), [1]);
      expect(ids(extrato(texto: 'praca')), [2]);
      expect(ids(extrato(texto: '850')), [1]);
      expect(ids(extrato(texto: 'cachorro')), [4]);
      expect(extrato(texto: 'nada disso').vazio, isTrue);
    });

    test('sem explicação junta o que saiu do banco e ninguém lançou', () {
      final e = extrato(situacao: SituacaoNoExtrato.semExplicacao);
      expect(ids(e), [3]);
      expect(e.semLancamento, hasLength(1));
      expect(e.naoSaoGasto, isEmpty);
    });

    test('descreve o pagamento em uma frase', () {
      expect(dados.pagamentos.map(descreverPagamento).take(2), [
        'Cheque 850 de 12/12/2026, ainda não caiu',
        'Pix em 03/12/2026',
      ]);
      expect(
        descreverPagamento(
          pago(
            diesel,
            FormaPagamento.cheque,
            1,
            cheque: '9',
            caiu: DateTime(2026, 12, 14),
          ),
        ),
        'Cheque 9, caiu em 14/12/2026',
      );
    });
  });

  group('pendências', () {
    test('junta o que pede uma decisão e deixa de fora o que está certo', () {
      final p = pendenciasDosGastos(dados, hoje);
      expect(p.semExplicacao.map((g) => g.id), [3]);
      expect(p.saidas.single.saida.valor, 77);
      expect(p.atrasadas.single.situacao.conta.id, 5);
      expect(p.chequesParados, isEmpty);
      expect(p.total, 3);
      expect(p.nada, isFalse);
    });

    test('conta que ainda vai vencer aparece, mas não é problema', () {
      final p = pendenciasDosGastos(
        DadosDespesas(
          contas: const [ContaDespesa(nome: 'Energia')],
          contasDoMes: [
            gasto(1, 'Energia', 100, vencimento: DateTime(2026, 12, 28)),
            gasto(2, 'Energia', 100, vencimento: DateTime(2027, 1, 28)),
          ],
        ),
        hoje,
      );
      expect(p.aPagar.single.situacao.conta.id, 1);
      expect((p.total, p.nada), (0, false));
    });

    test('cheque de dois meses parado aparece uma vez só', () {
      final velho = gasto(1, 'Diesel', 100, mes: const Competencia(2026, 10));
      final p = pendenciasDosGastos(
        DadosDespesas(
          contas: const [ContaDespesa(nome: 'Diesel')],
          contasDoMes: [velho],
          pagamentos: [pago(velho, FormaPagamento.cheque, 100, cheque: '1')],
        ),
        hoje,
      );
      expect(p.chequesParados, hasLength(1));
      expect(p.paraConferir, isEmpty);
      expect(p.total, 1);
    });

    test('tudo em dia: nada para resolver', () {
      expect(pendenciasDosGastos(DadosDespesas(), hoje).nada, isTrue);
    });
  });

  test('fixo que vence logo avisa sem contar como problema', () {
    final p = pendenciasDosGastos(
      DadosDespesas(
        contas: const [ContaDespesa(nome: 'Energia', tipo: TipoConta.fixa)],
        valoresFixos: [
          const ValorFixo(
            conta: 'Energia',
            aPartirDe: dez,
            valor: 500,
            diaVencimento: 27,
          ),
        ],
      ),
      hoje,
    );
    expect(p.fixosChegando.single.estado, EstadoFixo.esperado);
    expect(p.total, 0);
    expect(p.nada, isFalse);
  });
}
