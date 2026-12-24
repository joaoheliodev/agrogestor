/// Quanto cada funcionário custou além do salário, e a média por mês.
library;

import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';

/// Os gastos de um funcionário num período.
class ResumoDaPessoa {
  final PessoaEquipe pessoa;

  /// A soma, sem os acertos da colheita.
  final double total;

  /// Os acertos da colheita: são o pagamento pelo café colhido, não um gasto a
  /// mais. Ficam fora da soma e da média.
  final double colheita;

  /// Quanto foi em cada tipo de gasto, do maior para o menor.
  final List<({String conta, double valor})> porTipo;

  /// Quanto foi em cada mês que conta para a média, do mais antigo para o mais
  /// novo, com zero no mês sem gasto. Não conta o que veio antes de a fazenda
  /// anotar gasto de funcionário, nem mês que não chegou, nem o tempo em que o
  /// temporário não estava aqui.
  final List<({Competencia mes, double valor})> porMes;

  const ResumoDaPessoa({
    required this.pessoa,
    required this.total,
    required this.colheita,
    required this.porTipo,
    required this.porMes,
  });

  double get mediaPorMes =>
      porMes.isEmpty ? 0 : centavos(total / porMes.length);
}

/// Os gastos de todos os funcionários num período.
class GastosPorPessoa {
  final Competencia de;
  final Competencia ate;

  /// O primeiro mês que conta para a média. Vem depois de [de] quando a fazenda
  /// só começou a anotar gasto de funcionário no meio do período.
  final Competencia desde;

  /// Só quem teve gasto ou acerto, do que custou mais para o que custou menos.
  final List<ResumoDaPessoa> pessoas;

  const GastosPorPessoa({
    required this.de,
    required this.ate,
    required this.desde,
    required this.pessoas,
  });

  double get total => centavos(pessoas.fold(0.0, (s, p) => s + p.total));

  Iterable<ResumoDaPessoa> get _comGasto => pessoas.where((p) => p.total > 0);

  /// Quantos funcionários tiveram gasto no período.
  int get quantosComGasto => _comGasto.length;

  /// A média por mês de quem teve gasto.
  double get mediaPorFuncionario => quantosComGasto == 0
      ? 0
      : centavos(
          _comGasto.fold(0.0, (s, p) => s + p.mediaPorMes) / quantosComGasto,
        );

  ResumoDaPessoa? daPessoa(int id) =>
      pessoas.where((p) => p.pessoa.id == id).firstOrNull;
}

Competencia _maior(Competencia a, Competencia b) => a.compareTo(b) >= 0 ? a : b;

Competencia _menor(Competencia a, Competencia b) => a.compareTo(b) <= 0 ? a : b;

/// Os meses, entre [inicio] e [fim], que contam para a média de [pessoa].
List<Competencia> _mesesDaMedia(
  PessoaEquipe pessoa,
  Competencia inicio,
  Competencia fim,
  Iterable<Competencia> comGasto,
) {
  final chegou = pessoa.dataEntrada;
  final saiu = pessoa.dataSaida;
  final de = chegou == null ? inicio : _maior(inicio, Competencia.de(chegou));
  final ate = saiu == null ? fim : _menor(fim, Competencia.de(saiu));
  return {
    ...mesesEntre(de, ate),
    // O gasto fora desse tempo também conta o mês dele: a safra passada de quem
    // voltou, a conta já lançada para o mês que vem.
    ...comGasto,
  }.toList()..sort((a, b) => a.compareTo(b));
}

/// Soma os gastos de cada um de [pessoas] entre os meses [de] e [ate].
GastosPorPessoa gastosPorPessoa(
  DadosDespesas dados,
  List<PessoaEquipe> pessoas, {
  required Competencia de,
  required Competencia ate,
  required DateTime hoje,
}) {
  final soma = <int, double>{};
  final colheita = <int, double>{};
  final tipos = <int, Map<String, double>>{};
  final meses = <int, Map<Competencia, double>>{};
  final indice = IndiceDespesas(dados);
  Competencia? primeiroMes;
  for (final g in dados.contasDoMes) {
    if (g.pessoas.isEmpty) {
      continue;
    }
    final daColheita = g.origem?.daColheita ?? false;
    if (!daColheita) {
      primeiroMes = primeiroMes == null ? g.mes : _menor(primeiroMes, g.mes);
    }
    if (g.mes.compareTo(de) < 0 || g.mes.compareTo(ate) > 0) {
      continue;
    }
    final conta = indice.conta(g.conta)?.nome ?? g.conta;
    for (final p in g.pessoas) {
      if (daColheita) {
        colheita[p.idPessoa] = (colheita[p.idPessoa] ?? 0) + p.valor;
        continue;
      }
      soma[p.idPessoa] = (soma[p.idPessoa] ?? 0) + p.valor;
      final t = tipos[p.idPessoa] ??= {};
      t[conta] = (t[conta] ?? 0) + p.valor;
      final m = meses[p.idPessoa] ??= {};
      m[g.mes] = (m[g.mes] ?? 0) + p.valor;
    }
  }
  final inicio = _maior(de, primeiroMes ?? de);
  final fim = _menor(ate, Competencia.de(hoje));

  final resumos = <ResumoDaPessoa>[];
  for (final p in pessoas) {
    final total = centavos(soma[p.id] ?? 0);
    final acertos = centavos(colheita[p.id] ?? 0);
    if (total <= 0 && acertos <= 0) {
      continue;
    }
    final porMes = meses[p.id] ?? const <Competencia, double>{};
    resumos.add(
      ResumoDaPessoa(
        pessoa: p,
        total: total,
        colheita: acertos,
        porTipo: [
          for (final e in (tipos[p.id] ?? const <String, double>{}).entries)
            (conta: e.key, valor: centavos(e.value)),
        ]..sort((a, b) => b.valor.compareTo(a.valor)),
        porMes: [
          for (final m in _mesesDaMedia(p, inicio, fim, porMes.keys))
            (mes: m, valor: centavos(porMes[m] ?? 0)),
        ],
      ),
    );
  }
  resumos.sort((a, b) {
    final porTotal = b.total.compareTo(a.total);
    return porTotal != 0
        ? porTotal
        : a.pessoa.nome.toLowerCase().compareTo(b.pessoa.nome.toLowerCase());
  });
  return GastosPorPessoa(de: de, ate: ate, desde: inicio, pessoas: resumos);
}
