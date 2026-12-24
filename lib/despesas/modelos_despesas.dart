/// Os gastos da fazenda: cada tipo de gasto, cada gasto e cada pagamento.
///
/// Nasceu da planilha "Controle de despesas da fazenda", e os nomes seguem os
/// dela:
/// - "Cadastro de contas": cada tipo de gasto (Aluguel, Combustível...);
/// - "Contas do mês": cada gasto. Na planilha era uma linha por conta e mês;
///   no sistema o mesmo tipo pode ter vários gastos no mês;
/// - "Pagamentos": cada pagamento feito (cheque, pix, boleto...).
///
/// O que dá para calcular (situação, falta pagar, dias com o cheque...) não é
/// guardado: `consultas_despesas.dart` faz a conta na hora, para não existirem
/// dois valores diferentes para a mesma coisa.
library;

import 'package:caderno_fazenda/despesas/competencia.dart';
import 'package:caderno_fazenda/despesas/modelos_gastos.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

export 'package:caderno_fazenda/despesas/competencia.dart';
export 'package:caderno_fazenda/despesas/modelos_gastos.dart';

/// Conta fixa (todo mês igual, como aluguel) ou variável.
enum TipoConta {
  fixa('Fixa'),
  variavel('Variável');

  final String texto;

  const TipoConta(this.texto);

  /// Lê "Fixa" ou "Variável" (sem ligar para acento e maiúscula).
  static TipoConta? ler(String texto) {
    final t = normalizar(texto);
    for (final tipo in values) {
      if (normalizar(tipo.texto) == t) {
        return tipo;
      }
    }
    return null;
  }
}

/// As formas de pagamento.
enum FormaPagamento {
  boleto('Boleto'),
  debitoAutomatico('Débito automático'),
  transferencia('Transferência'),
  pix('Pix'),
  cheque('Cheque'),
  dinheiro('Dinheiro'),
  cartao('Cartão');

  final String texto;

  const FormaPagamento(this.texto);

  /// Aparece no extrato do banco no dia do pagamento. Dinheiro não aparece, e
  /// cartão só aparece depois, junto com o resto da fatura.
  bool get saiNoExtrato => this != dinheiro && this != cartao;

  /// Lê a forma como está escrita na planilha. Aceita "debito", "TED"...
  static FormaPagamento? ler(String texto) {
    final t = normalizar(texto);
    if (t.isEmpty) {
      return null;
    }
    for (final forma in values) {
      if (normalizar(forma.texto) == t) {
        return forma;
      }
    }
    if (t.startsWith('CARTAO')) {
      return cartao;
    }
    if (t.startsWith('DEBITO')) {
      return debitoAutomatico;
    }
    if (t == 'TED' || t == 'DOC' || t.startsWith('TRANSF')) {
      return transferencia;
    }
    return null;
  }
}

/// Um tipo de gasto (uma linha do "Cadastro de contas").
class ContaDespesa {
  final int? id;
  final String nome;
  final TipoConta tipo;
  final bool emUso;
  final String observacao;

  const ContaDespesa({
    this.id,
    required this.nome,
    this.tipo = TipoConta.variavel,
    this.emUso = true,
    this.observacao = '',
  });

  ContaDespesa copiar({
    int? id,
    String? nome,
    TipoConta? tipo,
    bool? emUso,
    String? observacao,
  }) {
    return ContaDespesa(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      tipo: tipo ?? this.tipo,
      emUso: emUso ?? this.emUso,
      observacao: observacao ?? this.observacao,
    );
  }
}

/// Um gasto: o que foi, de que tipo ([conta]), de qual [mes] e quanto custou.
class ContaDoMes {
  final int? id;
  final String conta;
  final Competencia mes;

  /// 1, 2, 3...: diferencia os gastos do mesmo tipo no mesmo mês.
  final int numero;
  final double valor;
  final DateTime? vencimento;
  final String observacao;

  /// O que foi comprado ou pago ("200 litros de diesel"). Vazio no que veio
  /// da planilha, que só tinha o tipo.
  final String descricao;

  /// O dia do gasto. Null no que veio da planilha, que só tinha o mês.
  final DateTime? data;

  /// Os funcionários a quem o gasto se refere, com a parte de cada um.
  final List<PessoaDoGasto> pessoas;

  /// Foi lançado sem ninguém saber o que é. Enquanto não tiver [explicacao],
  /// aparece como aviso nas telas e no extrato.
  final bool naoIdentificado;
  final String explicacao;
  final String explicadoPor;
  final DateTime? explicadoEm;

  /// Null no que foi digitado em "Lançar gasto".
  final OrigemGasto? origem;
  final String lancadoPor;
  final DateTime? lancadoEm;

  const ContaDoMes({
    this.id,
    required this.conta,
    required this.mes,
    this.numero = 1,
    required this.valor,
    this.vencimento,
    this.observacao = '',
    this.descricao = '',
    this.data,
    this.pessoas = const [],
    this.naoIdentificado = false,
    this.explicacao = '',
    this.explicadoPor = '',
    this.explicadoEm,
    this.origem,
    this.lancadoPor = '',
    this.lancadoEm,
  });

  /// A chave da planilha, que a aba "Pagamentos" usa para dizer o que está
  /// pagando: `Drone | 2026-10`.
  String get chave => chaveDaConta(conta, mes);

  /// O que mostrar numa lista: a descrição, ou o tipo quando não há.
  String get titulo => descricao.isEmpty ? conta : descricao;

  /// O dia para pôr em ordem. Sem data, o vencimento; sem ele, o começo do
  /// mês.
  DateTime get dia => data ?? vencimento ?? DateTime(mes.ano, mes.mes);

  /// Ninguém sabe o que foi, e ninguém explicou ainda.
  bool get semExplicacao => naoIdentificado && explicacao.isEmpty;

  ContaDoMes copiar({
    int? id,
    int? numero,
    double? valor,
    DateTime? vencimento,
    String? observacao,
    List<PessoaDoGasto>? pessoas,
    String? explicacao,
    String? explicadoPor,
    DateTime? explicadoEm,
    OrigemGasto? origem,
  }) {
    return ContaDoMes(
      id: id ?? this.id,
      conta: conta,
      mes: mes,
      numero: numero ?? this.numero,
      valor: valor ?? this.valor,
      vencimento: vencimento ?? this.vencimento,
      observacao: observacao ?? this.observacao,
      descricao: descricao,
      data: data,
      pessoas: pessoas ?? this.pessoas,
      naoIdentificado: naoIdentificado,
      explicacao: explicacao ?? this.explicacao,
      explicadoPor: explicadoPor ?? this.explicadoPor,
      explicadoEm: explicadoEm ?? this.explicadoEm,
      origem: origem ?? this.origem,
      lancadoPor: lancadoPor,
      lancadoEm: lancadoEm,
    );
  }
}

/// `Drone | 2026-10`.
String chaveDaConta(String conta, Competencia mes) => '$conta | ${mes.iso}';

/// Separa a chave `Drone | 2026-10` em conta e mês. Null se não tiver o
/// formato certo.
(String, Competencia)? lerChaveDaConta(String chave) {
  final partes = chave.split('|');
  if (partes.length != 2) {
    return null;
  }
  final conta = partes[0].trim();
  final mes = Competencia.ler(partes[1]);
  if (conta.isEmpty || mes == null) {
    return null;
  }
  return (conta, mes);
}

/// Um pagamento de um gasto (uma linha de "Pagamentos").
class Pagamento {
  final int? id;

  /// O gasto que este pagamento paga: conta, mês e número dele.
  final String conta;
  final Competencia mesDaConta;
  final int numeroDaConta;
  final FormaPagamento forma;
  final double valor;

  /// Data do pagamento, ou da entrega do cheque.
  final DateTime? data;

  /// Só para cheque.
  final String numeroCheque;

  /// De qual banco é o cheque. Só para cheque.
  final String chequeBanco;

  /// O dia combinado com quem recebeu para descontar. É só um lembrete: quem
  /// recebeu pode ir ao banco antes ou depois. Só para cheque.
  final DateTime? bomPara;

  /// Quem recebeu (como foi escrito).
  final String quemRecebeu;

  /// Dia em que o cheque foi descontado (saiu do banco). Null enquanto o
  /// cheque está aguardando.
  final DateTime? dataDesconto;
  final String observacao;

  /// A [SaidaDoBanco.chave] do extrato que confere com este pagamento.
  final String? saidaDoBanco;

  const Pagamento({
    this.id,
    required this.conta,
    required this.mesDaConta,
    this.numeroDaConta = 1,
    required this.forma,
    required this.valor,
    this.data,
    this.numeroCheque = '',
    this.chequeBanco = '',
    this.bomPara,
    this.quemRecebeu = '',
    this.dataDesconto,
    this.observacao = '',
    this.saidaDoBanco,
  });

  String get chave => chaveDaConta(conta, mesDaConta);

  bool get eCheque => forma == FormaPagamento.cheque;

  /// Cheque que ainda não caiu na conta.
  bool get chequeAguardando => eCheque && dataDesconto == null;

  /// O dia em que o dinheiro saiu do banco: para cheque, o dia do desconto
  /// (null se ainda não caiu); para o resto, a data do pagamento.
  DateTime? get saiuDoBanco => eCheque ? dataDesconto : data;

  /// Já foi achado no extrato do banco.
  bool get conferidoNoBanco => saidaDoBanco != null;

  /// O mesmo pagamento com o dia do desconto preenchido.
  Pagamento descontadoEm(DateTime? dia) =>
      _com(dataDesconto: dia, saidaDoBanco: saidaDoBanco);

  /// O mesmo pagamento ligado à linha [chave] do extrato (null desliga). Para
  /// cheque, [dia] é quando o banco descontou.
  Pagamento conferidoCom(String? chave, {DateTime? dia}) => _com(
    dataDesconto: eCheque ? dia ?? dataDesconto : null,
    saidaDoBanco: chave,
  );

  Pagamento comValor(double valor) => _com(
    valor: valor,
    dataDesconto: dataDesconto,
    saidaDoBanco: saidaDoBanco,
  );

  Pagamento copiar({
    int? id,
    String? conta,
    Competencia? mesDaConta,
    int? numeroDaConta,
  }) => _com(
    id: id,
    conta: conta,
    mesDaConta: mesDaConta,
    numeroDaConta: numeroDaConta,
    dataDesconto: dataDesconto,
    saidaDoBanco: saidaDoBanco,
  );

  Pagamento _com({
    int? id,
    String? conta,
    Competencia? mesDaConta,
    int? numeroDaConta,
    double? valor,
    required DateTime? dataDesconto,
    required String? saidaDoBanco,
  }) => Pagamento(
    id: id ?? this.id,
    conta: conta ?? this.conta,
    mesDaConta: mesDaConta ?? this.mesDaConta,
    numeroDaConta: numeroDaConta ?? this.numeroDaConta,
    forma: forma,
    valor: valor ?? this.valor,
    data: data,
    numeroCheque: numeroCheque,
    chequeBanco: chequeBanco,
    bomPara: bomPara,
    quemRecebeu: quemRecebeu,
    dataDesconto: dataDesconto,
    observacao: observacao,
    saidaDoBanco: saidaDoBanco,
  );
}

/// Tudo o que o controle de gastos guarda, de uma vez.
class DadosDespesas {
  final List<ContaDespesa> contas;
  final List<ContaDoMes> contasDoMes;
  final List<Pagamento> pagamentos;
  final List<ValorFixo> valoresFixos;
  final List<ExplicacaoFixo> explicacoesFixos;
  final List<SaidaDoBanco> saidasDoBanco;
  final List<SaldoDoBanco> saldos;

  /// Veio de [paraLer]: nenhuma lista muda.
  final bool _soLeitura;
  late final _indicePronto = IndiceDespesas(this);

  DadosDespesas({
    List<ContaDespesa>? contas,
    List<ContaDoMes>? contasDoMes,
    List<Pagamento>? pagamentos,
    List<ValorFixo>? valoresFixos,
    List<ExplicacaoFixo>? explicacoesFixos,
    List<SaidaDoBanco>? saidasDoBanco,
    List<SaldoDoBanco>? saldos,
  }) : _soLeitura = false,
       contas = contas ?? [],
       contasDoMes = contasDoMes ?? [],
       pagamentos = pagamentos ?? [],
       valoresFixos = valoresFixos ?? [],
       explicacoesFixos = explicacoesFixos ?? [],
       saidasDoBanco = saidasDoBanco ?? [],
       saldos = saldos ?? [];

  DadosDespesas._paraLer(DadosDespesas d)
    : _soLeitura = true,
      contas = _travada(d.contas, (c) => c.id),
      contasDoMes = _travada(d.contasDoMes, (g) => g.id),
      pagamentos = _travada(d.pagamentos, (p) => p.id),
      valoresFixos = _travada(d.valoresFixos, (f) => f.id),
      explicacoesFixos = _travada(d.explicacoesFixos, (e) => e.id),
      saidasDoBanco = _travada(d.saidasDoBanco, (s) => s.id),
      saldos = _travada(d.saldos, (s) => s.id);

  static List<T> _travada<T>(List<T> linhas, int? Function(T) id) =>
      List.unmodifiable([...linhas]..sort((a, b) => id(a)!.compareTo(id(b)!)));

  /// As buscas já respondidas. No que é só para ler elas são montadas uma vez
  /// e servem para todas as telas; no que ainda pode mudar, a cada pedido.
  IndiceDespesas get indice =>
      _soLeitura ? _indicePronto : IndiceDespesas(this);

  bool get vazio =>
      contas.isEmpty &&
      contasDoMes.isEmpty &&
      pagamentos.isEmpty &&
      saidasDoBanco.isEmpty;

  /// As contas do cadastro na ordem do nome.
  List<ContaDespesa> get contasPorNome =>
      [...contas]
        ..sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));

  /// A conta do cadastro com esse nome (sem ligar para acento e maiúscula).
  ContaDespesa? conta(String nome) {
    final n = normalizar(nome);
    for (final c in contas) {
      if (normalizar(c.nome) == n) {
        return c;
      }
    }
    return null;
  }

  /// Os gastos dessa conta nesse mês, do menor número para o maior.
  List<ContaDoMes> gastosDe(String conta, Competencia mes) {
    final n = normalizar(conta);
    return [
      for (final c in contasDoMes)
        if (c.mes == mes && normalizar(c.conta) == n) c,
    ]..sort((a, b) => a.numero.compareTo(b.numero));
  }

  /// O primeiro gasto dessa conta nesse mês (o único, se veio da planilha).
  ContaDoMes? contaDoMes(String conta, Competencia mes) =>
      gastosDe(conta, mes).firstOrNull;

  /// O número do próximo gasto dessa conta nesse mês.
  int proximoNumero(String conta, Competencia mes) =>
      (gastosDe(conta, mes).lastOrNull?.numero ?? 0) + 1;

  /// O gasto com esse [id], ou null se não existir mais.
  ContaDoMes? gastoComId(int id) {
    for (final c in contasDoMes) {
      if (c.id == id) {
        return c;
      }
    }
    return null;
  }

  /// Os pagamentos de um gasto.
  List<Pagamento> pagamentosDe(ContaDoMes conta) {
    final n = normalizar(conta.conta);
    return [
      for (final p in pagamentos)
        if (p.mesDaConta == conta.mes &&
            p.numeroDaConta == conta.numero &&
            normalizar(p.conta) == n)
          p,
    ];
  }

  /// Os cheques com esse número (pode haver mais de um, por engano).
  List<Pagamento> chequesNumero(String numero) {
    final n = numero.trim();
    return [
      for (final p in pagamentos)
        if (p.eCheque && p.numeroCheque.trim() == n) p,
    ];
  }

  /// As mesmas linhas, na ordem em que foram lançadas (a do id) e em listas
  /// que ninguém muda. É como o repositório entrega: a mesma leitura serve
  /// para várias telas. Para mudar, use [copiar].
  DadosDespesas paraLer() => DadosDespesas._paraLer(this);

  /// Cópia independente (as listas novas podem ser alteradas à vontade).
  DadosDespesas copiar() {
    return DadosDespesas(
      contas: List.of(contas),
      contasDoMes: List.of(contasDoMes),
      pagamentos: List.of(pagamentos),
      valoresFixos: List.of(valoresFixos),
      explicacoesFixos: List.of(explicacoesFixos),
      saidasDoBanco: List.of(saidasDoBanco),
      saldos: List.of(saldos),
    );
  }
}

/// Um gasto: a conta (sem ligar para acento e maiúscula), o mês e o número.
typedef ChaveGasto = (String conta, Competencia mes, int numero);

/// As buscas de [DadosDespesas] já respondidas, para quem passa por todas as
/// linhas: procurando uma a uma, a tela "A pagar" levava 4 segundos com dez
/// anos de pagamentos.
///
/// É uma foto das listas: peça por [DadosDespesas.indice], que sabe quando
/// ela ainda vale.
class IndiceDespesas {
  final _contas = <String, ContaDespesa>{};
  final _gastos = <ChaveGasto, ContaDoMes>{};
  final _pagamentos = <ChaveGasto, List<Pagamento>>{};
  final _nomes = <String, String>{};

  IndiceDespesas(DadosDespesas dados) {
    for (final c in dados.contas) {
      _contas.putIfAbsent(nome(c.nome), () => c);
    }
    for (final c in dados.contasDoMes) {
      _gastos.putIfAbsent(chave(c.conta, c.mes, c.numero), () => c);
    }
    for (final p in dados.pagamentos) {
      (_pagamentos[chave(p.conta, p.mesDaConta, p.numeroDaConta)] ??= []).add(
        p,
      );
    }
  }

  /// O [texto] pronto para comparar (sem acento, tudo maiúsculo).
  String nome(String texto) => _nomes[texto] ??= normalizar(texto);

  ChaveGasto chave(String conta, Competencia mes, int numero) =>
      (nome(conta), mes, numero);

  /// Como [DadosDespesas.conta].
  ContaDespesa? conta(String conta) => _contas[nome(conta)];

  /// O gasto que o pagamento [p] paga.
  ContaDoMes? gastoDe(Pagamento p) =>
      _gastos[chave(p.conta, p.mesDaConta, p.numeroDaConta)];

  /// Como [DadosDespesas.pagamentosDe].
  List<Pagamento> pagamentosDe(ContaDoMes gasto) =>
      _pagamentos[chave(gasto.conta, gasto.mes, gasto.numero)] ?? const [];

  /// A soma dos pagamentos desse gasto.
  double pago(ContaDoMes gasto) =>
      pagamentosDe(gasto).fold(0.0, (soma, p) => soma + p.valor);
}
