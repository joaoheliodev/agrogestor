/// Quanto cada funcionário custou além do salário, e a média por mês.
library;

import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';

/// Os gastos de um funcionário num período.
class ResumoDaPessoa {
  final PessoaEquipe pessoa;

  /// Os meses do período em que a média faz sentido: não conta o que veio
  /// antes de a fazenda anotar gasto de funcionário, nem mês que não chegou.
  final int meses;

  /// A soma, sem os acertos da colheita.
  final double total;

  /// Os acertos da colheita: são o pagamento pelo café colhido, não um gasto a
  /// mais. Ficam fora da soma e da média.
  final double colheita;

  /// Quanto foi em cada tipo de gasto, do maior para o menor.
  final List<({String conta, double valor})> porTipo;

  const ResumoDaPessoa({
    required this.pessoa,
    required this.meses,
    required this.total,
    required this.colheita,
    required this.porTipo,
  });

  double get mediaPorMes => meses == 0 ? 0 : centavos(total / meses);
}

/// Os gastos de todos os funcionários num período.
class GastosPorPessoa {
  final Competencia de;
  final Competencia ate;

  /// Só quem teve gasto ou acerto, do que custou mais para o que custou menos.
  final List<ResumoDaPessoa> pessoas;

  const GastosPorPessoa({
    required this.de,
    required this.ate,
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

int _mesesEntre(Competencia de, Competencia ate) {
  final n = (ate.ano - de.ano) * 12 + ate.mes - de.mes + 1;
  return n < 0 ? 0 : n;
}

Competencia _maior(Competencia a, Competencia b) => a.compareTo(b) >= 0 ? a : b;

Competencia _menor(Competencia a, Competencia b) => a.compareTo(b) <= 0 ? a : b;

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
    final meses = _mesesEntre(inicio, fim);
    resumos.add(
      ResumoDaPessoa(
        pessoa: p,
        // Gasto já lançado para o mês que vem ainda conta como um mês.
        meses: meses == 0 ? 1 : meses,
        total: total,
        colheita: acertos,
        porTipo: [
          for (final e in (tipos[p.id] ?? const <String, double>{}).entries)
            (conta: e.key, valor: centavos(e.value)),
        ]..sort((a, b) => b.valor.compareTo(a.valor)),
      ),
    );
  }
  resumos.sort((a, b) {
    final porTotal = b.total.compareTo(a.total);
    return porTotal != 0
        ? porTotal
        : a.pessoa.nome.toLowerCase().compareTo(b.pessoa.nome.toLowerCase());
  });
  return GastosPorPessoa(de: de, ate: ate, pessoas: resumos);
}
