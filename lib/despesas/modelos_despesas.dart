/// Os dados da planilha "Controle de despesas da fazenda" dentro do Caderno.
///
/// A planilha tem três abas que guardam dados (o resto é fórmula):
/// - "Cadastro de contas": cada tipo de despesa (Aluguel, Combustível...);
/// - "Contas do mês": quanto cada conta custou em cada mês e quando vence;
/// - "Pagamentos": cada pagamento feito (cheque, pix, boleto...).
///
/// As colunas "(automático)" da planilha não são guardadas: o Caderno calcula
/// tudo de novo (ver `consultas_despesas.dart`), do mesmo jeito que as
/// fórmulas, para não existirem dois valores diferentes para a mesma coisa.
library;

import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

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

/// As formas de pagamento da aba "Formas de pagamento".
enum FormaPagamento {
  boleto('Boleto'),
  debitoAutomatico('Débito automático'),
  transferencia('Transferência'),
  pix('Pix'),
  cheque('Cheque');

  final String texto;

  const FormaPagamento(this.texto);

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
    if (t.startsWith('DEBITO')) {
      return debitoAutomatico;
    }
    if (t == 'TED' || t == 'DOC' || t.startsWith('TRANSF')) {
      return transferencia;
    }
    return null;
  }
}

/// Um mês de referência (competência), como `2026-10`.
class Competencia implements Comparable<Competencia> {
  final int ano;
  final int mes;

  const Competencia(this.ano, this.mes);

  /// O mês de uma data.
  Competencia.de(DateTime data) : this(data.year, data.month);

  static const List<String> _abreviados = [
    'JAN',
    'FEV',
    'MAR',
    'ABR',
    'MAI',
    'JUN',
    'JUL',
    'AGO',
    'SET',
    'OUT',
    'NOV',
    'DEZ',
  ];

  /// Lê o mês como aparece na planilha: `out./2026`, `out/2026`,
  /// `outubro de 2026`, `2026-10`, `10/2026` ou uma data `01/10/2026`.
  static Competencia? ler(String texto) {
    final limpo = texto.trim();
    if (limpo.isEmpty) {
      return null;
    }
    final iso = RegExp(r'^(\d{4})-(\d{1,2})$').firstMatch(limpo);
    if (iso != null) {
      return _valida(int.parse(iso.group(1)!), int.parse(iso.group(2)!));
    }
    final br = RegExp(r'^(\d{1,2})/(\d{4})$').firstMatch(limpo);
    if (br != null) {
      return _valida(int.parse(br.group(2)!), int.parse(br.group(1)!));
    }
    final data = lerDataBr(limpo);
    if (data != null) {
      return Competencia.de(data);
    }
    final palavras = normalizar(limpo)
        .split(' ')
        .where((p) => p != 'DE')
        .toList();
    if (palavras.length == 2 && palavras[0].length >= 3) {
      final indice = _abreviados.indexOf(palavras[0].substring(0, 3));
      final ano = int.tryParse(palavras[1]);
      if (indice >= 0 && ano != null) {
        return _valida(ano, indice + 1);
      }
    }
    return null;
  }

  static Competencia? _valida(int ano, int mes) {
    if (mes < 1 || mes > 12 || ano < 1900 || ano > 2999) {
      return null;
    }
    return Competencia(ano, mes);
  }

  /// `2026-10`, o formato da chave "Conta | 2026-10" da planilha.
  String get iso => '$ano-${mes.toString().padLeft(2, '0')}';

  /// `out./2026`, como a planilha mostra.
  String get curto => '${nomesDosMeses[mes - 1].substring(0, 3)}./$ano';

  /// `outubro de 2026`.
  String get porExtenso => '${nomesDosMeses[mes - 1]} de $ano';

  Competencia get seguinte =>
      mes == 12 ? Competencia(ano + 1, 1) : Competencia(ano, mes + 1);

  Competencia get anterior =>
      mes == 1 ? Competencia(ano - 1, 12) : Competencia(ano, mes - 1);

  bool contem(DateTime data) => data.year == ano && data.month == mes;

  @override
  int compareTo(Competencia outra) =>
      ano != outra.ano ? ano.compareTo(outra.ano) : mes.compareTo(outra.mes);

  @override
  bool operator ==(Object other) =>
      other is Competencia && other.ano == ano && other.mes == mes;

  @override
  int get hashCode => ano * 100 + mes;

  @override
  String toString() => iso;
}

/// Uma linha do "Cadastro de contas".
class ContaDespesa {
  final String nome;
  final TipoConta tipo;
  final bool emUso;
  final String observacao;

  const ContaDespesa({
    required this.nome,
    this.tipo = TipoConta.variavel,
    this.emUso = true,
    this.observacao = '',
  });

  ContaDespesa copiar({
    String? nome,
    TipoConta? tipo,
    bool? emUso,
    String? observacao,
  }) {
    return ContaDespesa(
      nome: nome ?? this.nome,
      tipo: tipo ?? this.tipo,
      emUso: emUso ?? this.emUso,
      observacao: observacao ?? this.observacao,
    );
  }
}

/// Uma linha de "Contas do mês": o que a [conta] custou no [mes].
class ContaDoMes {
  final String conta;
  final Competencia mes;
  final double valor;
  final DateTime? vencimento;
  final String observacao;

  const ContaDoMes({
    required this.conta,
    required this.mes,
    required this.valor,
    this.vencimento,
    this.observacao = '',
  });

  /// A chave que a aba "Pagamentos" usa para dizer o que está pagando:
  /// `Drone | 2026-10`.
  String get chave => chaveDaConta(conta, mes);

  ContaDoMes copiar({double? valor, DateTime? vencimento, String? observacao}) {
    return ContaDoMes(
      conta: conta,
      mes: mes,
      valor: valor ?? this.valor,
      vencimento: vencimento ?? this.vencimento,
      observacao: observacao ?? this.observacao,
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

/// Uma linha de "Pagamentos".
class Pagamento {
  /// A conta e o mês que este pagamento paga.
  final String conta;
  final Competencia mesDaConta;
  final FormaPagamento forma;
  final double valor;

  /// Data do pagamento, ou da entrega do cheque.
  final DateTime? data;

  /// Só para cheque.
  final String numeroCheque;

  /// Quem recebeu o cheque (como foi escrito).
  final String quemRecebeu;

  /// Dia em que o cheque foi descontado (saiu do banco). Null enquanto o
  /// cheque está aguardando.
  final DateTime? dataDesconto;
  final String observacao;

  const Pagamento({
    required this.conta,
    required this.mesDaConta,
    required this.forma,
    required this.valor,
    this.data,
    this.numeroCheque = '',
    this.quemRecebeu = '',
    this.dataDesconto,
    this.observacao = '',
  });

  String get chave => chaveDaConta(conta, mesDaConta);

  bool get eCheque => forma == FormaPagamento.cheque;

  /// Cheque que ainda não caiu na conta.
  bool get chequeAguardando => eCheque && dataDesconto == null;

  /// O dia em que o dinheiro saiu do banco: para cheque, o dia do desconto
  /// (null se ainda não caiu); para o resto, a data do pagamento.
  DateTime? get saiuDoBanco => eCheque ? dataDesconto : data;

  /// O mesmo pagamento com o dia do desconto preenchido.
  Pagamento descontadoEm(DateTime? dia) {
    return Pagamento(
      conta: conta,
      mesDaConta: mesDaConta,
      forma: forma,
      valor: valor,
      data: data,
      numeroCheque: numeroCheque,
      quemRecebeu: quemRecebeu,
      dataDesconto: dia,
      observacao: observacao,
    );
  }
}

/// Tudo o que a planilha de despesas guarda, de uma vez.
class DadosDespesas {
  final List<ContaDespesa> contas;
  final List<ContaDoMes> contasDoMes;
  final List<Pagamento> pagamentos;

  DadosDespesas({
    List<ContaDespesa>? contas,
    List<ContaDoMes>? contasDoMes,
    List<Pagamento>? pagamentos,
  }) : contas = contas ?? [],
       contasDoMes = contasDoMes ?? [],
       pagamentos = pagamentos ?? [];

  bool get vazio => contas.isEmpty && contasDoMes.isEmpty && pagamentos.isEmpty;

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

  /// A linha de "Contas do mês" dessa conta nesse mês.
  ContaDoMes? contaDoMes(String conta, Competencia mes) {
    final n = normalizar(conta);
    for (final c in contasDoMes) {
      if (c.mes == mes && normalizar(c.conta) == n) {
        return c;
      }
    }
    return null;
  }

  /// Os pagamentos de uma linha de "Contas do mês".
  List<Pagamento> pagamentosDe(ContaDoMes conta) {
    final n = normalizar(conta.conta);
    return [
      for (final p in pagamentos)
        if (p.mesDaConta == conta.mes && normalizar(p.conta) == n) p,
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

  /// Cópia independente (as listas novas podem ser alteradas à vontade).
  DadosDespesas copiar() {
    return DadosDespesas(
      contas: List.of(contas),
      contasDoMes: List.of(contasDoMes),
      pagamentos: List.of(pagamentos),
    );
  }
}

/// A mesma conta no mesmo mês, sem ligar para acento e maiúscula.
typedef ChaveContaMes = (String conta, Competencia mes);

/// As buscas de [DadosDespesas] já respondidas, para quem passa por todas as
/// linhas: procurando uma a uma, a tela "A pagar" levava 4 segundos com dez
/// anos de pagamentos.
///
/// É uma foto das listas. Se elas mudarem, faça outro índice.
class IndiceDespesas {
  final _contas = <String, ContaDespesa>{};
  final _contasDoMes = <ChaveContaMes, ContaDoMes>{};
  final _pago = <ChaveContaMes, double>{};
  final _nomes = <String, String>{};

  IndiceDespesas(DadosDespesas dados) {
    for (final c in dados.contas) {
      _contas.putIfAbsent(_nome(c.nome), () => c);
    }
    for (final c in dados.contasDoMes) {
      _contasDoMes.putIfAbsent(chave(c.conta, c.mes), () => c);
    }
    for (final p in dados.pagamentos) {
      final k = chave(p.conta, p.mesDaConta);
      _pago[k] = (_pago[k] ?? 0) + p.valor;
    }
  }

  String _nome(String nome) => _nomes[nome] ??= normalizar(nome);

  ChaveContaMes chave(String conta, Competencia mes) => (_nome(conta), mes);

  /// Como [DadosDespesas.conta].
  ContaDespesa? conta(String nome) => _contas[_nome(nome)];

  /// Como [DadosDespesas.contaDoMes].
  ContaDoMes? contaDoMes(String conta, Competencia mes) =>
      _contasDoMes[chave(conta, mes)];

  /// A soma dos pagamentos dessa conta nesse mês.
  double pago(ContaDoMes conta) => _pago[chave(conta.conta, conta.mes)] ?? 0;
}
