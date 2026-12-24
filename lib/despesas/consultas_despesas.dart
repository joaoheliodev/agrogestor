/// As contas que a planilha de despesas faz com fórmulas, feitas em Dart.
///
/// Nada aqui grava: são funções que recebem os [DadosDespesas] e devolvem o
/// que as telas mostram (situação de cada conta, cheques parados, comparativo
/// mês a mês, conferência de erros).
library;

import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Dias de cheque parado a partir dos quais a tela chama atenção.
const int diasChequeAtencao = 30;

/// Dias de cheque parado a partir dos quais a tela avisa que é muito tempo.
const int diasChequeMuitoTempo = 60;

/// A diferença abaixo disso (meio centavo) conta como zero.
const double _tolerancia = 0.005;

/// Dias inteiros entre duas datas (sem ligar para o horário).
int diasEntre(DateTime de, DateTime ate) {
  final a = DateTime.utc(de.year, de.month, de.day);
  final b = DateTime.utc(ate.year, ate.month, ate.day);
  return b.difference(a).inDays;
}

/// Como está o pagamento de um gasto.
enum EstadoConta {
  paga('Paga'),
  pagaAMais('Paga a mais'),
  parcial('Paga em parte'),
  vencida('Vencida'),
  aberta('Em aberto');

  final String texto;

  const EstadoConta(this.texto);
}

/// Um gasto com o que já foi pago dele e o que falta.
class SituacaoConta {
  final ContaDoMes conta;
  final TipoConta? tipo;
  final double pago;
  final EstadoConta estado;

  /// O que a aba mostra em "Aviso", ou vazio se está tudo certo.
  final String aviso;

  const SituacaoConta(
    this.conta,
    this.tipo,
    this.pago,
    this.estado,
    this.aviso,
  );

  /// Quanto falta pagar (nunca negativo).
  double get falta {
    final f = conta.valor - pago;
    return f > _tolerancia ? centavos(f) : 0;
  }
}

/// Calcula "Já pago", "Falta pagar", "Situação" e "Aviso" de uma conta.
SituacaoConta situacaoDaConta(
  DadosDespesas dados,
  ContaDoMes conta,
  DateTime hoje,
) => _situacao(IndiceDespesas(dados), conta, hoje);

SituacaoConta _situacao(
  IndiceDespesas indice,
  ContaDoMes conta,
  DateTime hoje,
) {
  final cadastro = indice.conta(conta.conta);
  final pago = centavos(indice.pago(conta));
  final diferenca = conta.valor - pago;
  final EstadoConta estado;
  if (diferenca.abs() <= _tolerancia) {
    estado = EstadoConta.paga;
  } else if (diferenca < 0) {
    estado = EstadoConta.pagaAMais;
  } else if (conta.vencimento != null &&
      diasEntre(conta.vencimento!, hoje) > 0) {
    estado = EstadoConta.vencida;
  } else if (pago > _tolerancia) {
    estado = EstadoConta.parcial;
  } else {
    estado = EstadoConta.aberta;
  }
  final avisos = <String>[
    if (cadastro == null) 'conta fora do cadastro',
    if (estado == EstadoConta.pagaAMais)
      'pagamentos passam a conta em ${reais(-diferenca)}',
  ];
  return SituacaoConta(conta, cadastro?.tipo, pago, estado, avisos.join('; '));
}

/// A situação de todos os gastos, na ordem em que estão em [dados].
///
/// Quem já montou o [indice] passa junto, para não montar de novo.
List<SituacaoConta> situacaoDeTodos(
  DadosDespesas dados,
  DateTime hoje, {
  IndiceDespesas? indice,
}) {
  final i = indice ?? IndiceDespesas(dados);
  return [for (final g in dados.contasDoMes) _situacao(i, g, hoje)];
}

/// A situação de todos os gastos de um mês, na ordem do nome da conta.
List<SituacaoConta> despesasDoMes(
  DadosDespesas dados,
  Competencia mes,
  DateTime hoje,
) {
  final indice = IndiceDespesas(dados);
  final contas = [
    for (final c in dados.contasDoMes)
      if (c.mes == mes) _situacao(indice, c, hoje),
  ];
  contas.sort((a, b) {
    final porConta = indice
        .nome(a.conta.conta)
        .compareTo(indice.nome(b.conta.conta));
    return porConta != 0 ? porConta : a.conta.numero.compareTo(b.conta.numero);
  });
  return contas;
}

/// Os meses que têm alguma conta, do mais antigo para o mais novo.
List<Competencia> mesesComContas(DadosDespesas dados) {
  return {for (final c in dados.contasDoMes) c.mes}.toList()..sort();
}

/// "000123" e "123" são o mesmo cheque: compara sem os zeros da esquerda.
String numeroDoChequeSemZeros(String numero) {
  final sem = numero.trim().replaceFirst(RegExp(r'^0+'), '');
  return sem.isEmpty ? '0' : sem;
}

/// Os pagamentos feitos com a mesma folha de [cheque]: um cheque só pode pagar
/// o diesel e a peça da mesma loja. É a mesma folha quando o número, o banco e
/// o dia da entrega são iguais, e os dois esperam ou caíram no mesmo dia.
List<Pagamento> partesDoCheque(
  Iterable<Pagamento> pagamentos,
  Pagamento cheque,
) {
  if (cheque.numeroCheque.trim().isEmpty) {
    return [cheque];
  }
  final folha = _folha(cheque);
  return [
    for (final p in pagamentos)
      if (p.eCheque &&
          p.dataDesconto == cheque.dataDesconto &&
          _folha(p) == folha)
        p,
  ];
}

(String, String, DateTime?) _folha(Pagamento cheque) => (
  numeroDoChequeSemZeros(cheque.numeroCheque),
  normalizar(cheque.chequeBanco),
  cheque.data,
);

/// Um cheque que ainda não caiu, com há quantos dias foi entregue.
class ChequeAguardando {
  /// O que ele paga: quase sempre um gasto só.
  final List<Pagamento> partes;

  /// Null quando o cheque está sem data de entrega.
  final int? dias;

  const ChequeAguardando(this.partes, this.dias);

  Pagamento get pagamento => partes.first;

  double get valor => centavos(partes.fold(0.0, (soma, p) => soma + p.valor));

  bool get muitoTempo => (dias ?? 0) >= diasChequeMuitoTempo;
  bool get atencao => (dias ?? 0) >= diasChequeAtencao;
}

/// Os cheques aguardando desconto, do mais antigo para o mais novo.
List<ChequeAguardando> chequesAguardando(DadosDespesas dados, DateTime hoje) {
  final folhas = <Object, List<Pagamento>>{};
  for (final p in dados.pagamentos) {
    if (p.chequeAguardando) {
      // Sem número não dá para saber se é a mesma folha.
      final folha = p.numeroCheque.trim().isEmpty ? p : _folha(p);
      (folhas[folha] ??= []).add(p);
    }
  }
  final lista = [
    for (final partes in folhas.values)
      ChequeAguardando(partes, switch (partes.first.data) {
        null => null,
        final entrega => diasEntre(entrega, hoje),
      }),
  ];
  lista.sort((a, b) => (b.dias ?? -1).compareTo(a.dias ?? -1));
  return lista;
}

/// Uma conta que passou do vencimento ou vence logo, e ainda falta pagar.
class Vencimento {
  final SituacaoConta situacao;

  /// Negativo: venceu há tantos dias. Zero: vence hoje.
  final int diasParaVencer;

  const Vencimento(this.situacao, this.diasParaVencer);

  bool get atrasada => diasParaVencer < 0;
}

/// As contas com algo a pagar que venceram ou vencem nos próximos [dias]
/// dias, da mais atrasada para a que vence por último.
List<Vencimento> vencimentos(
  DadosDespesas dados,
  DateTime hoje, {
  int dias = 7,
}) {
  final indice = IndiceDespesas(dados);
  final lista = <Vencimento>[];
  for (final c in dados.contasDoMes) {
    if (c.vencimento == null) {
      continue;
    }
    final s = _situacao(indice, c, hoje);
    final faltam = diasEntre(hoje, c.vencimento!);
    if (s.falta > 0 && faltam <= dias) {
      lista.add(Vencimento(s, faltam));
    }
  }
  lista.sort((a, b) => a.diasParaVencer.compareTo(b.diasParaVencer));
  return lista;
}

/// Uma linha do comparativo: a conta (ou o tipo) e quanto saiu em cada mês.
class LinhaComparativo {
  final String nome;

  /// 12 posições, janeiro a dezembro.
  final List<double> meses;

  LinhaComparativo(this.nome) : meses = List.filled(12, 0);

  double get total => meses.fold(0.0, (a, b) => a + b);
}

/// O comparativo de um ano, como a aba "Comparativo" da planilha.
class Comparativo {
  final int ano;
  final List<LinhaComparativo> porConta;
  final List<LinhaComparativo> porTipo;
  final LinhaComparativo total;

  /// Cheques do ano ainda sem desconto: não entram em mês nenhum.
  final double chequesSemDesconto;

  const Comparativo(
    this.ano,
    this.porConta,
    this.porTipo,
    this.total,
    this.chequesSemDesconto,
  );
}

/// Quanto saiu do banco em cada mês do [ano], por conta e por tipo.
///
/// É "por caixa", como a planilha: o pagamento entra no mês em que o
/// dinheiro saiu do banco, e cheque só entra no mês em que foi descontado.
Comparativo comparativoDoAno(DadosDespesas dados, int ano) {
  final porConta = <String, LinhaComparativo>{};
  final porTipo = <String, LinhaComparativo>{};
  for (final c in dados.contas) {
    porConta[normalizar(c.nome)] = LinhaComparativo(c.nome);
  }
  for (final t in TipoConta.values) {
    porTipo[t.texto] = LinhaComparativo(t.texto);
  }
  final total = LinhaComparativo('Total');
  final indice = IndiceDespesas(dados);
  var semDesconto = 0.0;
  for (final p in dados.pagamentos) {
    final saiu = p.saiuDoBanco;
    if (saiu == null) {
      if (p.chequeAguardando && (p.data?.year ?? p.mesDaConta.ano) == ano) {
        semDesconto += p.valor;
      }
      continue;
    }
    if (saiu.year != ano) {
      continue;
    }
    final i = saiu.month - 1;
    final linha = porConta.putIfAbsent(
      normalizar(p.conta),
      () => LinhaComparativo(p.conta),
    );
    linha.meses[i] += p.valor;
    final tipo = indice.conta(p.conta)?.tipo.texto ?? 'Sem cadastro';
    porTipo.putIfAbsent(tipo, () => LinhaComparativo(tipo)).meses[i] += p.valor;
    total.meses[i] += p.valor;
  }
  final contas = porConta.values.toList()
    ..sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));
  return Comparativo(
    ano,
    contas,
    porTipo.values.toList(),
    total,
    centavos(semDesconto),
  );
}

/// O que a coluna "Situação (automático)" de "Pagamentos" mostra.
String situacaoDoPagamento(Pagamento p) {
  if (!p.eCheque) {
    return 'Pago';
  }
  return p.dataDesconto == null
      ? 'Cheque aguardando desconto'
      : 'Cheque descontado';
}

/// Dias com o cheque: da entrega até o desconto, ou até [hoje] se ainda não
/// caiu. Null para o que não é cheque ou cheque sem data.
int? diasComCheque(Pagamento p, DateTime hoje) {
  if (!p.eCheque || p.data == null) {
    return null;
  }
  return diasEntre(p.data!, p.dataDesconto ?? hoje);
}

/// Os tipos de erro que a conferência acha.
enum TipoProblemaDespesa {
  chequeRepetido('Cheque com número repetido'),
  chequeSemNumero('Cheque sem número'),
  numeroSemCheque('Nº de cheque em pagamento que não é cheque'),
  descontoAntes('Cheque descontado antes de ser entregue'),
  semData('Pagamento sem data'),
  semContaDoMes('Pagamento de uma conta que não está em "Contas do mês"'),
  contaForaDoCadastro('Conta que não está no cadastro'),
  contaRepetida('Gasto que parece lançado duas vezes'),
  pagoAMais('Pagamentos maiores que o valor da conta'),
  chequeParado('Cheque há mais de $diasChequeMuitoTempo dias sem desconto'),
  dataNoFuturo(
    'Pagamento com data mais de $diasNoFuturoMaximoPagamento dias à frente',
  );

  final String titulo;

  const TipoProblemaDespesa(this.titulo);
}

/// Um problema achado, com o texto para mostrar.
class ProblemaDespesa {
  final TipoProblemaDespesa tipo;
  final String texto;

  /// O gasto para abrir e corrigir, quando o problema é de um só.
  final int? idGasto;

  const ProblemaDespesa(this.tipo, this.texto, {this.idGasto});
}

String _descreverPagamento(Pagamento p) {
  final data = p.data == null ? 'sem data' : dataBr(p.data!);
  final cheque = p.eCheque ? 'cheque ${p.numeroCheque} ' : '';
  return '$cheque${p.chave}, ${reais(p.valor)}, $data';
}

/// Um pagamento com data mais longe que isso no futuro é quase sempre ano
/// digitado errado (2062 em vez de 2026). Pré-datado de até um ano passa.
const int diasNoFuturoMaximoPagamento = 365;

/// O que faz dois gastos parecerem o mesmo lançado duas vezes: tipo, mês, dia,
/// valor e descrição iguais. Na planilha, que só tem uma linha por conta e
/// mês, bastam a conta e o mês.
Object identidadeDoGasto(IndiceDespesas indice, ContaDoMes gasto) =>
    gasto.origem?.daPlanilha ?? false
    ? (indice.nome(gasto.conta), gasto.mes)
    : (
        indice.nome(gasto.conta),
        gasto.mes,
        gasto.data == null ? null : dataIso(gasto.data!),
        (gasto.valor * 100).round(),
        indice.nome(gasto.descricao),
      );

/// Procura os erros que o chat de planilhas mandava perguntar antes de lançar:
/// número de cheque repetido, conta fora do cadastro, data faltando...
///
/// O que é repetido só vale para o que veio da planilha: em "Lançar gasto" a
/// pessoa já respondeu que era outro, e o aviso nunca mais sairia da tela.
List<ProblemaDespesa> conferirDespesas(DadosDespesas dados, DateTime hoje) {
  final problemas = <ProblemaDespesa>[];
  void achou(TipoProblemaDespesa tipo, String texto, {ContaDoMes? gasto}) {
    problemas.add(ProblemaDespesa(tipo, texto, idGasto: gasto?.id));
  }

  final indice = IndiceDespesas(dados);
  final porNumero = <String, List<Pagamento>>{};
  for (final p in dados.pagamentos) {
    final gasto = indice.gastoDe(p);
    final numero = p.numeroCheque.trim();
    if (p.eCheque) {
      if (numero.isEmpty) {
        achou(
          TipoProblemaDespesa.chequeSemNumero,
          _descreverPagamento(p),
          gasto: gasto,
        );
      } else if (gasto?.lancadoEm == null) {
        porNumero.putIfAbsent(numeroDoChequeSemZeros(numero), () => []).add(p);
      }
      if (p.data != null &&
          p.dataDesconto != null &&
          diasEntre(p.data!, p.dataDesconto!) < 0) {
        achou(
          TipoProblemaDespesa.descontoAntes,
          _descreverPagamento(p),
          gasto: gasto,
        );
      }
      final dias = diasComCheque(p, hoje);
      if (p.chequeAguardando && dias != null && dias >= diasChequeMuitoTempo) {
        achou(
          TipoProblemaDespesa.chequeParado,
          '${_descreverPagamento(p)} ($dias dias)',
          gasto: gasto,
        );
      }
    } else if (numero.isNotEmpty) {
      achou(
        TipoProblemaDespesa.numeroSemCheque,
        _descreverPagamento(p),
        gasto: gasto,
      );
    }
    if (p.data == null) {
      achou(TipoProblemaDespesa.semData, _descreverPagamento(p), gasto: gasto);
    } else if (diasEntre(hoje, p.data!) > diasNoFuturoMaximoPagamento) {
      achou(
        TipoProblemaDespesa.dataNoFuturo,
        _descreverPagamento(p),
        gasto: gasto,
      );
    }
    if (gasto == null) {
      achou(TipoProblemaDespesa.semContaDoMes, _descreverPagamento(p));
    }
  }
  for (final e in porNumero.entries) {
    if (e.value.length > 1) {
      achou(
        TipoProblemaDespesa.chequeRepetido,
        'nº ${e.key}: ${e.value.length} lançamentos '
        '(${e.value.map((p) => reais(p.valor)).join(', ')})',
      );
    }
  }
  final vistos = <Object>{};
  for (final c in dados.contasDoMes) {
    if (indice.conta(c.conta) == null) {
      achou(TipoProblemaDespesa.contaForaDoCadastro, c.chave, gasto: c);
    }
    if (c.lancadoEm == null && !vistos.add(identidadeDoGasto(indice, c))) {
      achou(
        TipoProblemaDespesa.contaRepetida,
        '${c.descricao.isEmpty ? '' : '${c.descricao}: '}'
        '${c.chave}, ${reais(c.valor)}',
        gasto: c,
      );
    }
    final s = _situacao(indice, c, hoje);
    if (s.estado == EstadoConta.pagaAMais) {
      achou(
        TipoProblemaDespesa.pagoAMais,
        '${c.chave}: conta ${reais(c.valor)}, pago ${reais(s.pago)}',
        gasto: c,
      );
    }
  }
  return problemas;
}
