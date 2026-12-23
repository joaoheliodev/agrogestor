/// Trazer a planilha do Google sem perder o que foi lançado no sistema.
///
/// A planilha manda no que veio dela ([OrigemGasto.planilha]): atualiza, põe o
/// que falta e tira o que não está mais lá. O gasto digitado em "Lançar
/// gasto", ou que veio da colheita, fica como está.
library;

import 'package:caderno_fazenda/despesas/linhas_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/planilha_despesas_csv.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';

/// Quantas linhas de uma aba entram, mudam e saem.
class MudancaDaAba {
  final int novas;
  final int alteradas;

  /// O que estava aqui, veio da planilha e não está mais nela.
  final List<String> saem;

  const MudancaDaAba(this.novas, this.alteradas, this.saem);
}

/// Como os dados ficam depois de trazer a planilha.
class PlanilhaJuntada {
  final DadosDespesas dados;
  final Map<AbaDespesas, MudancaDaAba> mudancas;

  /// Quantos gastos foram lançados aqui e a planilha não mexe.
  final int gastosDoSistema;

  const PlanilhaJuntada(this.dados, this.mudancas, this.gastosDoSistema);
}

bool _daPlanilha(ContaDoMes? gasto) => gasto?.origem?.daPlanilha ?? false;

/// Junta as abas [lidas] aos dados [atuais]. Aba que não foi lida fica como
/// está.
PlanilhaJuntada juntarPlanilha(
  DadosDespesas atuais,
  Map<AbaDespesas, LeituraDespesas> lidas,
) {
  final indice = IndiceDespesas(atuais);
  final mudancas = <AbaDespesas, MudancaDaAba>{};

  var gastos = atuais.contasDoMes;
  final lidosDoMes = lidas[AbaDespesas.contasDoMes];
  if (lidosDoMes != null) {
    final (juntos, mudanca) = _juntarGastos(
      atuais,
      lidosDoMes.contasDoMes,
      indice,
    );
    gastos = juntos;
    mudancas[AbaDespesas.contasDoMes] = mudanca;
  }

  // O gasto que saiu leva os pagamentos dele.
  final ficaram = {
    for (final g in gastos) indice.chave(g.conta, g.mes, g.numero),
  };
  var pagamentos = atuais.pagamentos;
  final lidosPagamentos = lidas[AbaDespesas.pagamentos];
  if (lidosPagamentos != null) {
    final (juntos, mudanca) = _juntarPagamentos(
      atuais,
      lidosPagamentos.pagamentos,
      gastos,
      indice,
    );
    pagamentos = juntos;
    mudancas[AbaDespesas.pagamentos] = mudanca;
  } else if (lidosDoMes != null) {
    bool fica(Pagamento p) =>
        !_daPlanilha(indice.gastoDe(p)) ||
        ficaram.contains(indice.chave(p.conta, p.mesDaConta, p.numeroDaConta));
    pagamentos = [
      for (final p in atuais.pagamentos)
        if (fica(p)) p,
    ];
    final saem = [
      for (final p in atuais.pagamentos)
        if (!fica(p)) _descreverPagamento(p),
    ];
    if (saem.isNotEmpty) {
      mudancas[AbaDespesas.pagamentos] = MudancaDaAba(0, 0, saem);
    }
  }

  var contas = atuais.contas;
  final lidasContas = lidas[AbaDespesas.cadastro];
  if (lidasContas != null) {
    final emUso = {
      for (final g in gastos) indice.nome(g.conta),
      for (final f in atuais.valoresFixos) indice.nome(f.conta),
      for (final e in atuais.explicacoesFixos) indice.nome(e.conta),
    };
    final (juntas, mudanca) = _juntarContas(
      atuais.contas,
      lidasContas.contas,
      emUso,
      indice,
    );
    contas = juntas;
    mudancas[AbaDespesas.cadastro] = mudanca;
  }

  return PlanilhaJuntada(
    DadosDespesas(
      contas: contas,
      contasDoMes: gastos,
      pagamentos: pagamentos,
      valoresFixos: atuais.valoresFixos,
      explicacoesFixos: atuais.explicacoesFixos,
      saidasDoBanco: atuais.saidasDoBanco,
      saldos: atuais.saldos,
    ),
    mudancas,
    atuais.contasDoMes.where((g) => !_daPlanilha(g)).length,
  );
}

bool _iguais(Linha a, Linha b) => a.entries.every((e) => b[e.key] == e.value);

(List<ContaDoMes>, MudancaDaAba) _juntarGastos(
  DadosDespesas atuais,
  List<ContaDoMes> daPlanilha,
  IndiceDespesas indice,
) {
  final antigos = <(String, Competencia), List<ContaDoMes>>{};
  final ultimoNumero = <(String, Competencia), int>{};
  for (final g in atuais.contasDoMes) {
    final k = (indice.nome(g.conta), g.mes);
    if (_daPlanilha(g)) {
      (antigos[k] ??= []).add(g);
    }
    if (g.numero > (ultimoNumero[k] ?? 0)) {
      ultimoNumero[k] = g.numero;
    }
  }
  final juntos = [
    for (final g in atuais.contasDoMes)
      if (!_daPlanilha(g)) g,
  ];
  var novas = 0;
  var alteradas = 0;
  for (final linha in daPlanilha) {
    final k = (indice.nome(linha.conta), linha.mes);
    final fila = antigos[k];
    if (fila == null || fila.isEmpty) {
      final numero = (ultimoNumero[k] ?? 0) + 1;
      ultimoNumero[k] = numero;
      juntos.add(linha.copiar(numero: numero, origem: OrigemGasto.planilha));
      novas++;
      continue;
    }
    // Fica o que só o sistema tem: descrição, dia, funcionários, explicação.
    final antigo = fila.removeAt(0);
    final novo = ContaDoMes(
      id: antigo.id,
      conta: antigo.conta,
      mes: antigo.mes,
      numero: antigo.numero,
      valor: linha.valor,
      vencimento: linha.vencimento,
      observacao: linha.observacao,
      descricao: antigo.descricao,
      data: antigo.data,
      pessoas: dividirEntre(linha.valor, antigo.pessoas.map((p) => p.idPessoa)),
      naoIdentificado: antigo.naoIdentificado,
      explicacao: antigo.explicacao,
      explicadoPor: antigo.explicadoPor,
      explicadoEm: antigo.explicadoEm,
      origem: antigo.origem,
      lancadoPor: antigo.lancadoPor,
      lancadoEm: antigo.lancadoEm,
    );
    final igual = _iguais(colunasDoGasto(antigo), colunasDoGasto(novo));
    juntos.add(igual ? antigo : novo);
    alteradas += igual ? 0 : 1;
  }
  return (
    juntos,
    MudancaDaAba(novas, alteradas, [
      for (final fila in antigos.values)
        for (final g in fila) '${g.chave}, ${reais(g.valor)}',
    ]),
  );
}

(List<Pagamento>, MudancaDaAba) _juntarPagamentos(
  DadosDespesas atuais,
  List<Pagamento> daPlanilha,
  List<ContaDoMes> gastos,
  IndiceDespesas indice,
) {
  final numeroNaPlanilha = <(String, Competencia), int>{};
  final ultimoNumero = <(String, Competencia), int>{};
  for (final g in gastos) {
    final k = (indice.nome(g.conta), g.mes);
    if (_daPlanilha(g)) {
      numeroNaPlanilha.putIfAbsent(k, () => g.numero);
    }
    if (g.numero > (ultimoNumero[k] ?? 0)) {
      ultimoNumero[k] = g.numero;
    }
  }
  Object identidade(Pagamento p) => (
    indice.nome(p.conta),
    p.mesDaConta,
    p.forma,
    (p.valor * 100).round(),
    p.data == null ? null : dataIso(p.data!),
    p.numeroCheque.trim(),
  );

  final juntos = <Pagamento>[];
  final antigos = <Object, List<Pagamento>>{};
  for (final p in atuais.pagamentos) {
    if (_daPlanilha(indice.gastoDe(p))) {
      (antigos[identidade(p)] ??= []).add(p);
    } else {
      juntos.add(p);
    }
  }
  var novos = 0;
  var alterados = 0;
  for (final linha in daPlanilha) {
    final k = (indice.nome(linha.conta), linha.mesDaConta);
    // Sem o gasto na planilha, aponta para um número que não existe: melhor
    // aparecer como erro do que virar pagamento de um gasto lançado aqui.
    final numero = numeroNaPlanilha[k] ?? (ultimoNumero[k] ?? 0) + 1;
    final fila = antigos[identidade(linha)];
    if (fila == null || fila.isEmpty) {
      juntos.add(linha.copiar(numeroDaConta: numero));
      novos++;
      continue;
    }
    // Fica o que só o sistema sabe: a baixa pelo extrato e o banco do cheque.
    final antigo = fila.removeAt(0);
    final novo = Pagamento(
      id: antigo.id,
      conta: antigo.conta,
      mesDaConta: antigo.mesDaConta,
      numeroDaConta: numero,
      forma: antigo.forma,
      valor: antigo.valor,
      data: antigo.data,
      numeroCheque: antigo.numeroCheque,
      chequeBanco: antigo.chequeBanco,
      bomPara: antigo.bomPara,
      quemRecebeu: linha.quemRecebeu.isEmpty
          ? antigo.quemRecebeu
          : linha.quemRecebeu,
      dataDesconto: linha.dataDesconto ?? antigo.dataDesconto,
      observacao: linha.observacao.isEmpty
          ? antigo.observacao
          : linha.observacao,
      saidaDoBanco: antigo.saidaDoBanco,
    );
    final igual =
        novo.numeroDaConta == antigo.numeroDaConta &&
        _iguais(colunasDoPagamento(antigo), colunasDoPagamento(novo));
    juntos.add(igual ? antigo : novo);
    alterados += igual ? 0 : 1;
  }
  return (
    juntos,
    MudancaDaAba(novos, alterados, [
      for (final fila in antigos.values)
        for (final p in fila) _descreverPagamento(p),
    ]),
  );
}

String _descreverPagamento(Pagamento p) =>
    '${p.eCheque ? 'cheque ${p.numeroCheque}' : p.forma.texto} de '
    '${reais(p.valor)} em ${p.chave}';

(List<ContaDespesa>, MudancaDaAba) _juntarContas(
  List<ContaDespesa> atuais,
  List<ContaDespesa> daPlanilha,
  Set<String> emUso,
  IndiceDespesas indice,
) {
  final antigas = {for (final c in atuais) indice.nome(c.nome): c};
  final juntas = <ContaDespesa>[];
  var novas = 0;
  var alteradas = 0;
  for (final linha in daPlanilha) {
    final antiga = antigas.remove(indice.nome(linha.nome));
    if (antiga == null) {
      juntas.add(linha);
      novas++;
      continue;
    }
    final nova = linha.copiar(id: antiga.id);
    final igual = _iguais(colunasDaConta(antiga), colunasDaConta(nova));
    juntas.add(igual ? antiga : nova);
    alteradas += igual ? 0 : 1;
  }
  final saem = <String>[];
  for (final MapEntry(key: nome, value: conta) in antigas.entries) {
    if (emUso.contains(nome)) {
      juntas.add(conta);
    } else {
      saem.add(conta.nome);
    }
  }
  return (juntas, MudancaDaAba(novas, alteradas, saem));
}
