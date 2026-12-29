import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/logica/safra_cafe.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/servicos/consulta_servicos.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// Medidas que permitem mostrar a barra de andamento contra o número de plantas
/// (pés) cadastradas no talhão.
const Set<String> unidadesDeAndamentoPorPlantas = {'plantas', 'mudas', 'covas'};

/// Formata um número no padrão brasileiro com separador de milhar (`.`) e
/// vírgula decimal (`,`): `1200` -> `1.200`, `2.5` -> `2,5`, `8400` -> `8.400`.
String formatarNumeroBr(num valor, {int maximoCasas = 2}) {
  final negativo = valor < 0;
  final abs = valor.abs();
  final fixo = abs.toStringAsFixed(maximoCasas);
  var partes = fixo.split('.');
  var inteiro = partes[0];
  var decimal = partes.length > 1 ? partes[1] : '';
  if (decimal.isNotEmpty) {
    decimal = decimal.replaceFirst(RegExp(r'0+$'), '');
  }
  final comMilhar = StringBuffer();
  for (var i = 0; i < inteiro.length; i++) {
    final posDireita = inteiro.length - i;
    if (i > 0 && posDireita % 3 == 0) {
      comMilhar.write('.');
    }
    comMilhar.write(inteiro[i]);
  }
  final sinal = negativo && (comMilhar.toString() != '0' || decimal.isNotEmpty)
      ? '-'
      : '';
  return decimal.isEmpty ? '$sinal$comMilhar' : '$sinal$comMilhar,$decimal';
}

/// Data em formato ISO (`AAAA-MM-DD`) para campos `<input type="date">` e URLs.
String dataIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Lê uma data ISO (`AAAA-MM-DD`), devolvendo `null` se for inválida ou vazia.
DateTime? lerDataIsoOpcional(String? bruto) {
  if (bruto == null) return null;
  final limpo = bruto.trim();
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(limpo);
  if (m == null) return null;
  final ano = int.parse(m.group(1)!);
  final mes = int.parse(m.group(2)!);
  final dia = int.parse(m.group(3)!);
  final data = DateTime(ano, mes, dia);
  if (data.year != ano || data.month != mes || data.day != dia) {
    return null;
  }
  return data;
}

/// Segunda-feira da semana de [d] (sem horário).
DateTime inicioDaSemana(DateTime d) {
  final dia = DateTime(d.year, d.month, d.day);
  return dia.subtract(Duration(days: dia.weekday - DateTime.monday));
}

/// Domingo da semana de [d] (sem horário).
DateTime fimDaSemana(DateTime d) =>
    inicioDaSemana(d).add(const Duration(days: 6));

/// Período da semana atual (segunda a domingo).
({DateTime de, DateTime ate}) periodoEstaSemana(DateTime hoje) =>
    (de: inicioDaSemana(hoje), ate: fimDaSemana(hoje));

/// Período do mês atual (dia 1 ao último dia).
({DateTime de, DateTime ate}) periodoEsteMes(DateTime hoje) => (
  de: DateTime(hoje.year, hoje.month, 1),
  ate: DateTime(hoje.year, hoje.month + 1, 0),
);

/// Período da safra cafeeira em curso (julho a junho).
({DateTime de, DateTime ate}) periodoSafraAtual(DateTime hoje) {
  final periodo = periodoDaSafra(safraDeCafe(hoje));
  if (periodo != null) {
    return (de: periodo.inicio, ate: periodo.fim);
  }
  return (de: DateTime(hoje.year, 1, 1), ate: DateTime(hoje.year, 12, 31));
}

/// Monta o [FiltroServicos] a partir dos parâmetros da URL.
/// Sem `de`/`ate` válidos, usa **esta semana** (segunda a domingo) como padrão.
FiltroServicos lerFiltroServicos(
  Map<String, String> q, {
  required DateTime hoje,
}) {
  final semana = periodoEstaSemana(hoje);
  var de = lerDataIsoOpcional(q['de']) ?? semana.de;
  var ate = lerDataIsoOpcional(q['ate']) ?? semana.ate;
  if (de.isAfter(ate)) {
    final tmp = de;
    de = ate;
    ate = tmp;
  }
  final opId = int.tryParse(q['operacao_id'] ?? '');
  final talhaoId = int.tryParse(q['talhao_id'] ?? '');
  final pessoaId = int.tryParse(q['pessoa_id'] ?? '');
  final catRaw = q['categoria']?.trim();
  final categoria =
      (catRaw != null &&
          catRaw.isNotEmpty &&
          categoriasDeServico.contains(catRaw))
      ? catRaw
      : null;

  return FiltroServicos(
    de: de,
    ate: ate,
    operacaoId: (opId != null && opId > 0) ? opId : null,
    talhaoId: (talhaoId != null && talhaoId > 0) ? talhaoId : null,
    pessoaId: (pessoaId != null && pessoaId > 0) ? pessoaId : null,
    categoria: categoria,
  );
}

/// Parâmetros de query string correspondentes a [filtro] (para links e CSV).
Map<String, String> queryDeFiltroServicos(FiltroServicos filtro) => {
  if (filtro.de != null) 'de': dataIso(filtro.de!),
  if (filtro.ate != null) 'ate': dataIso(filtro.ate!),
  if (filtro.categoria != null) 'categoria': filtro.categoria!,
  if (filtro.operacaoId != null) 'operacao_id': '${filtro.operacaoId}',
  if (filtro.talhaoId != null) 'talhao_id': '${filtro.talhaoId}',
  if (filtro.pessoaId != null) 'pessoa_id': '${filtro.pessoaId}',
};

/// Rótulo amigável do uso de equipamento.
String rotuloEquipamento(UsoEquipamento eq) => switch (eq) {
  UsoEquipamento.obrigatorio => 'Obrigatório',
  UsoEquipamento.opcional => 'Opcional',
  UsoEquipamento.nao => 'Não usa',
};

/// Rótulo amigável do vínculo da pessoa da equipe.
String rotuloVinculo(VinculoPessoa v) => switch (v) {
  VinculoPessoa.fixo => 'Fixo',
  VinculoPessoa.diarista => 'Diarista',
  VinculoPessoa.empreita => 'Empreita',
  VinculoPessoa.temporario => 'Temporário',
};

/// Uma linha de andamento por talhão (vinculando o serviço/operação à medida).
class ItemAndamentoTalhao {
  final Operacao operacao;
  final Talhao talhao;
  final String? unidade;
  final int? plantas;
  final double feito;
  final double? percentual;
  final bool temQuantidade;

  const ItemAndamentoTalhao({
    required this.operacao,
    required this.talhao,
    required this.unidade,
    required this.plantas,
    required this.feito,
    required this.percentual,
    this.temQuantidade = true,
  });

  /// `true` quando faz sentido mostrar a barra de andamento contra `plantas`.
  bool get mostrarBarra =>
      temQuantidade &&
      plantas != null &&
      plantas! > 0 &&
      unidade != null &&
      unidadesDeAndamentoPorPlantas.contains(unidade);
}

/// Calcula as linhas de andamento por talhão a partir de [ConsultaServicos].
///
/// - Quando [filtro.operacaoId] está preenchido, usa
///   [ConsultaServicos.andamentoPorTalhao] na safra do período.
/// - Sem operação específica, consolida os serviços já filtrados por
///   `(operação, talhão)` para exibir progresso mesmo na visão geral.
Future<List<ItemAndamentoTalhao>> calcularAndamentoTalhoes({
  required ConsultaServicos consulta,
  required List<Servico> servicosFiltrados,
  required List<Operacao> operacoes,
  required Map<int, Talhao> talhoesPorId,
  required FiltroServicos filtro,
  required DateTime hoje,
}) async {
  final opsPorId = {
    for (final o in operacoes)
      if (o.id != null) o.id!: o,
  };

  if (filtro.operacaoId != null) {
    final op = opsPorId[filtro.operacaoId!];
    if (op != null && op.id != null) {
      final safra = safraDeCafe(filtro.de ?? hoje);
      final lista = await consulta.andamentoPorTalhao(
        operacaoId: op.id!,
        safra: safra,
      );
      return [
        for (final item in lista)
          if (filtro.talhaoId == null || item.talhao.id == filtro.talhaoId)
            ItemAndamentoTalhao(
              operacao: op,
              talhao: item.talhao,
              unidade: op.unidadeProducao,
              plantas: item.plantas,
              feito: item.feito,
              percentual: item.percentual,
            ),
      ];
    }
  }

  final acumulado =
      <({int opId, int talhaoId, String? unidade}), _AcumuloTalhao>{};
  for (final s in servicosFiltrados) {
    final opId = s.operacao.id;
    if (opId == null) continue;
    final unidade = s.unidadeProducao ?? s.operacao.unidadeProducao;
    final total = s.totalProducao;
    // Serviços em múltiplos talhões sem quantidade individual não entram no
    // andamento unitário de um único talhão.
    if (s.talhaoIds.length == 1) {
      final tid = s.talhaoIds.single;
      if (filtro.talhaoId != null && tid != filtro.talhaoId) continue;
      final chave = (opId: opId, talhaoId: tid, unidade: unidade);
      final acc = acumulado.putIfAbsent(
        chave,
        () => _AcumuloTalhao(operacao: s.operacao),
      );
      acc.servicos++;
      if (total != null) {
        acc.feito += total;
        acc.temQuantidade = true;
      }
    } else if (total == null) {
      for (final tid in s.talhaoIds) {
        if (filtro.talhaoId != null && tid != filtro.talhaoId) continue;
        final chave = (opId: opId, talhaoId: tid, unidade: unidade);
        final acc = acumulado.putIfAbsent(
          chave,
          () => _AcumuloTalhao(operacao: s.operacao),
        );
        acc.servicos++;
      }
    }
  }

  final itens = <ItemAndamentoTalhao>[];
  for (final e in acumulado.entries) {
    final talhao = talhoesPorId[e.key.talhaoId];
    if (talhao == null) continue;
    final plantas = talhao.plantas;
    final unidade = e.key.unidade;
    final temQuantidade = e.value.temQuantidade;
    final podePercentual =
        temQuantidade &&
        plantas != null &&
        plantas > 0 &&
        unidade != null &&
        unidadesDeAndamentoPorPlantas.contains(unidade);
    final feito = e.value.feito;
    itens.add(
      ItemAndamentoTalhao(
        operacao: e.value.operacao,
        talhao: talhao,
        unidade: unidade,
        plantas: plantas,
        feito: feito,
        percentual: podePercentual ? (feito * 100 / plantas) : null,
        temQuantidade: temQuantidade,
      ),
    );
  }
  itens.sort((a, b) {
    final porTalhao = a.talhao.nome.toLowerCase().compareTo(
      b.talhao.nome.toLowerCase(),
    );
    if (porTalhao != 0) return porTalhao;
    return a.operacao.descricao.toLowerCase().compareTo(
      b.operacao.descricao.toLowerCase(),
    );
  });
  return itens;
}

class _AcumuloTalhao {
  final Operacao operacao;
  double feito = 0;
  bool temQuantidade = false;
  int servicos = 0;

  _AcumuloTalhao({required this.operacao});
}

/// Protege uma célula contra injeção de fórmula em planilhas (CSV injection):
/// se o texto começar com `=`, `+`, `-`, `@`, tab, `\r` ou `\n` (ou espaços
/// seguidos de `=`, `+`, `-`, `@`), prefixa `'`.
String protegerCelulaCsv(String valor) {
  var seguro = valor;
  if (seguro.isNotEmpty) {
    final primeiro = seguro[0];
    final inicioSemEspaco = seguro.trimLeft();
    final primeiroUtil = inicioSemEspaco.isEmpty ? '' : inicioSemEspaco[0];
    final comecaComFormula =
        primeiro == '=' ||
        primeiro == '+' ||
        primeiro == '-' ||
        primeiro == '@' ||
        primeiro == '\t' ||
        primeiro == '\r' ||
        primeiro == '\n' ||
        primeiroUtil == '=' ||
        primeiroUtil == '+' ||
        primeiroUtil == '-' ||
        primeiroUtil == '@';
    if (comecaComFormula) {
      seguro = "'$seguro";
    }
  }
  final precisaAspas =
      seguro.contains(';') ||
      seguro.contains('"') ||
      seguro.contains('\n') ||
      seguro.contains('\r');
  if (precisaAspas) {
    return '"${seguro.replaceAll('"', '""')}"';
  }
  return seguro;
}

/// Gera o CSV de serviços aprovados com BOM UTF-8, separador `;`, números
/// no formato brasileiro e proteção contra CSV injection.
String gerarCsvServicos({
  required List<Servico> servicos,
  required Map<int, Talhao> talhoesPorId,
  required Map<int, PessoaEquipe> pessoasPorId,
}) {
  final buffer = StringBuffer('\uFEFF');
  buffer.writeln(
    'Dia;Serviço;Categoria;Talhões;Pessoas;Total;Medida;Aplicação;Observação',
  );
  for (final s in servicos) {
    final talhoes = [
      for (final tid in s.talhaoIds)
        talhoesPorId[tid] != null
            ? '${talhoesPorId[tid]!.area.nome} / ${talhoesPorId[tid]!.nome}'
            : '#$tid',
    ].join(', ');
    final unidade = s.unidadeProducao ?? s.operacao.unidadeProducao ?? '';
    final pessoas = [
      for (final p in s.pessoas)
        () {
          final nome =
              pessoasPorId[p.pessoaId]?.nome ?? 'Pessoa #${p.pessoaId}';
          if (p.quantidade == null) return nome;
          return '$nome (${formatarNumeroBr(p.quantidade!)})';
        }(),
    ].join(', ');
    final total = s.totalProducao == null
        ? '—'
        : formatarNumeroBr(s.totalProducao!);
    final aplicacao = s.aplicacaoId == null ? '' : '#${s.aplicacaoId}';
    final linha = [
      formatarData(s.data),
      s.operacao.descricao,
      s.operacao.categoria,
      talhoes,
      pessoas,
      total,
      unidade,
      aplicacao,
      s.observacao ?? '',
    ].map(protegerCelulaCsv).join(';');
    buffer.writeln(linha);
  }
  return buffer.toString();
}
