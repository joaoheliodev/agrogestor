import 'package:caderno_fazenda/despesas/modelos_despesas.dart';

/// Um de cada: gasto comum, gasto de funcionário, gasto sem explicação, cheque
/// com tudo preenchido, gasto fixo e linha do extrato. Tudo inventado.
///
/// [pessoas] são os números dos funcionários do gasto dividido: no MySQL eles
/// precisam existir em `pessoa_equipe`.
DadosDespesas gastosDeTodoTipo({List<int> pessoas = const [7, 9]}) {
  const dez = Competencia(2026, 12);
  final saida = SaidaDoBanco(
    contaBanco: 'Banco 1, conta 12345-6',
    data: DateTime(2026, 12, 9),
    valor: 350,
    historico: "Cheque D'água \\ compensado",
    documento: '000123',
    chave: 'a' * 40,
    explicacao: '',
    importadoPor: 'Fulano',
    importadoEm: DateTime(2026, 12, 10, 8, 30),
  );
  return DadosDespesas(
    contas: const [
      ContaDespesa(nome: 'Energia', tipo: TipoConta.fixa),
      ContaDespesa(nome: 'Óleo diesel', observacao: 'trator e caminhão'),
      ContaDespesa(nome: 'Uniforme', emUso: false),
    ],
    contasDoMes: [
      ContaDoMes(
        conta: 'Óleo diesel',
        mes: dez,
        valor: 350,
        descricao: '60 litros de diesel',
        data: DateTime(2026, 12, 5),
        vencimento: DateTime(2026, 12, 20),
        lancadoPor: 'Fulano',
        lancadoEm: DateTime(2026, 12, 5, 14, 3, 7),
      ),
      ContaDoMes(
        conta: 'Óleo diesel',
        mes: dez,
        numero: 2,
        valor: 100.01,
        descricao: 'diesel do funcionário',
        data: DateTime(2026, 12, 6),
        pessoas: dividirEntre(100.01, pessoas),
        origem: const OrigemGasto('colheita', 41),
      ),
      ContaDoMes(
        conta: 'Uniforme',
        mes: dez,
        valor: 80,
        data: DateTime(2026, 12, 7),
        naoIdentificado: true,
        explicacao: 'era a bota do Beltrano',
        explicadoPor: 'Ciclana',
        explicadoEm: DateTime(2026, 12, 8),
        observacao: 'conferir',
      ),
    ],
    pagamentos: [
      Pagamento(
        conta: 'Óleo diesel',
        mesDaConta: dez,
        forma: FormaPagamento.cheque,
        valor: 350,
        data: DateTime(2026, 12, 5),
        numeroCheque: '000123',
        chequeBanco: 'Banco do Brasil',
        bomPara: DateTime(2026, 12, 15),
        quemRecebeu: 'Posto exemplo',
        dataDesconto: DateTime(2026, 12, 9),
        saidaDoBanco: saida.chave,
      ),
      Pagamento(
        conta: 'Óleo diesel',
        mesDaConta: dez,
        numeroDaConta: 2,
        forma: FormaPagamento.dinheiro,
        valor: 100.01,
        data: DateTime(2026, 12, 6),
      ),
    ],
    valoresFixos: const [
      ValorFixo(
        conta: 'Energia',
        aPartirDe: Competencia(2026, 10),
        valor: 800,
        diaVencimento: 10,
        variacao: 50.5,
      ),
    ],
    explicacoesFixos: [
      ExplicacaoFixo(
        conta: 'Energia',
        mes: Competencia(2026, 11),
        texto: 'ligou a bomba a mais',
        valorVisto: 950.25,
        por: 'Fulano',
        em: DateTime(2026, 11, 30),
      ),
    ],
    saidasDoBanco: [saida],
    saldos: [
      SaldoDoBanco(
        contaBanco: 'Banco 1, conta 12345-6',
        data: DateTime(2026, 12, 10),
        valor: -15.3,
        doExtrato: true,
        por: 'Fulano',
      ),
    ],
  );
}
