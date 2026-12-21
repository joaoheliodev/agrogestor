import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/logica/safra_cafe.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/interfaces/talhao_repository.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

export 'package:caderno_fazenda/servicos/servico.dart' show FiltroServicos;

/// Medidas de produção comparáveis à contagem de plantas cadastrada no talhão.
const Set<String> unidadesDeAndamentoPorPlantas = {'plantas', 'mudas', 'covas'};

/// Produção acumulada de uma pessoa da equipe dentro de um filtro.
class ProducaoPorPessoa {
  final PessoaEquipe pessoa;
  final String? unidade;
  final double total;
  final int dias;
  final int servicos;

  /// Quantidade de serviços em que a pessoa entrou sem quantidade informada.
  final int semQuantidade;

  const ProducaoPorPessoa({
    required this.pessoa,
    required this.unidade,
    required this.total,
    required this.dias,
    required this.servicos,
    required this.semQuantidade,
  });
}

/// Andamento acumulado de um serviço em um talhão.
class AndamentoTalhao {
  final Talhao talhao;
  final int? plantas;
  final double feito;
  final double? percentual;

  const AndamentoTalhao({
    required this.talhao,
    required this.plantas,
    required this.feito,
    required this.percentual,
  });
}

/// Total produzido em uma semana (iniciando na segunda-feira).
class TotalSemana {
  final DateTime semana;
  final String? unidade;
  final double total;

  const TotalSemana({
    required this.semana,
    required this.unidade,
    required this.total,
  });
}

/// Consultas consolidadas dos serviços aprovados para o painel e relatórios.
class ConsultaServicos {
  final ServicoRepository _servicos;
  final PessoaEquipeRepository _pessoas;
  final TalhaoRepository _talhoes;

  ConsultaServicos(this._servicos, this._pessoas, this._talhoes);

  factory ConsultaServicos.dosRepositorios(Repositorios repos) {
    return ConsultaServicos(repos.servicos, repos.pessoas, repos.talhoes);
  }

  Future<List<Servico>> listar(FiltroServicos filtro) {
    return _servicos.listar(filtro);
  }

  Future<List<ProducaoPorPessoa>> producaoPorPessoa(
    FiltroServicos filtro,
  ) async {
    final servicos = await _servicos.listar(filtro);
    final pessoasPorId = {
      for (final p in await _pessoas.listar())
        if (p.id != null) p.id!: p,
    };

    final agrupado = <({int pessoaId, String? unidade}), _AcumuloPessoa>{};
    for (final s in servicos) {
      final unidade = s.unidadeProducao ?? s.operacao.unidadeProducao;
      final dia = DateTime(s.data.year, s.data.month, s.data.day);
      for (final sp in s.pessoas) {
        final chave = (pessoaId: sp.pessoaId, unidade: unidade);
        final acc = agrupado.putIfAbsent(chave, _AcumuloPessoa.new);
        acc.servicos++;
        acc.dias.add(dia);
        final q = sp.quantidade;
        if (q == null) {
          acc.semQuantidade++;
        } else {
          acc.total += q;
        }
      }
    }

    final lista = <ProducaoPorPessoa>[];
    for (final e in agrupado.entries) {
      final pessoa = pessoasPorId[e.key.pessoaId];
      if (pessoa == null) continue;
      lista.add(
        ProducaoPorPessoa(
          pessoa: pessoa,
          unidade: e.key.unidade,
          total: e.value.total,
          dias: e.value.dias.length,
          servicos: e.value.servicos,
          semQuantidade: e.value.semQuantidade,
        ),
      );
    }
    lista.sort((a, b) {
      final porNome = a.pessoa.nome.toLowerCase().compareTo(
        b.pessoa.nome.toLowerCase(),
      );
      if (porNome != 0) return porNome;
      return (a.unidade ?? '').compareTo(b.unidade ?? '');
    });
    return lista;
  }

  Future<List<AndamentoTalhao>> andamentoPorTalhao({
    required int operacaoId,
    String? safra,
  }) async {
    DateTime? de;
    DateTime? ate;
    if (safra != null && safra.trim().isNotEmpty) {
      final periodo = periodoDaSafra(safra);
      de = periodo?.inicio;
      ate = periodo?.fim;
    }
    final servicos = await _servicos.listar(
      FiltroServicos(operacaoId: operacaoId, de: de, ate: ate),
    );
    final talhoes = await _talhoes.listarTodos();
    final feitoPorTalhao = <int, double>{};
    String? unidadeDaOperacao;
    for (final s in servicos) {
      final unidadeOperacao = s.operacao.unidadeProducao;
      unidadeDaOperacao ??= unidadeOperacao;
      if (unidadeOperacao == null) continue;
      final unidadeServico = s.unidadeProducao ?? unidadeOperacao;
      if (unidadeServico != unidadeOperacao) continue;
      if (s.talhaoIds.length != 1) continue;
      final total = s.totalProducao;
      if (total == null) continue;
      final tid = s.talhaoIds.single;
      feitoPorTalhao[tid] = (feitoPorTalhao[tid] ?? 0) + total;
    }
    final contaPlantas =
        unidadeDaOperacao != null &&
        unidadesDeAndamentoPorPlantas.contains(unidadeDaOperacao);

    return [
      for (final t in talhoes)
        if (feitoPorTalhao.containsKey(t.id) || t.plantas != null)
          () {
            final feito = feitoPorTalhao[t.id] ?? 0;
            final plantas = t.plantas;
            final pct = (contaPlantas && plantas != null && plantas > 0)
                ? (feito * 100 / plantas)
                : null;
            return AndamentoTalhao(
              talhao: t,
              plantas: plantas,
              feito: feito,
              percentual: pct,
            );
          }(),
    ];
  }

  Future<List<TotalSemana>> porSemana(FiltroServicos filtro) async {
    final servicos = await _servicos.listar(filtro);
    final agrupado = <({DateTime semana, String? unidade}), double>{};
    for (final s in servicos) {
      final total = s.totalProducao;
      if (total == null) continue;
      final unidade = s.unidadeProducao ?? s.operacao.unidadeProducao;
      final segunda = _inicioDaSemana(s.data);
      final chave = (semana: segunda, unidade: unidade);
      agrupado[chave] = (agrupado[chave] ?? 0) + total;
    }
    final lista = [
      for (final e in agrupado.entries)
        TotalSemana(
          semana: e.key.semana,
          unidade: e.key.unidade,
          total: e.value,
        ),
    ];
    lista.sort((a, b) {
      final porSemana = a.semana.compareTo(b.semana);
      if (porSemana != 0) return porSemana;
      return (a.unidade ?? '').compareTo(b.unidade ?? '');
    });
    return lista;
  }

  static DateTime _inicioDaSemana(DateTime d) {
    final dia = DateTime(d.year, d.month, d.day);
    return dia.subtract(Duration(days: dia.weekday - DateTime.monday));
  }
}

class _AcumuloPessoa {
  double total = 0;
  final Set<DateTime> dias = {};
  int servicos = 0;
  int semQuantidade = 0;
}
