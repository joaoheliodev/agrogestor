import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';

Map<int, T> _porId<T extends Entidade>(Iterable<T> itens) => {
  for (final item in itens)
    if (item.id != null) item.id!: item,
};

/// Troca os números de um lançamento do celular pelos nomes do cadastro.
///
/// O que o funcionário escreveu por não achar na lista vem entre aspas; o que
/// foi apagado do cadastro depois aparece como `#número`.
class NomesDoCampo {
  final Map<int, Talhao> talhoes;
  final Map<int, Operacao> operacoes;
  final Map<int, Aplicador> aplicadores;
  final Map<int, Insumo> insumos;
  final Map<int, PessoaEquipe> pessoas;

  /// Nome de quem usa o celular, pelo id do usuário.
  final Map<int, String> usuarios;

  NomesDoCampo({
    required Iterable<Talhao> talhoes,
    required Iterable<Operacao> operacoes,
    required Iterable<Aplicador> aplicadores,
    required Iterable<Insumo> insumos,
    required Iterable<PessoaEquipe> pessoas,
    required this.usuarios,
  }) : talhoes = _porId(talhoes),
       operacoes = _porId(operacoes),
       aplicadores = _porId(aplicadores),
       insumos = _porId(insumos),
       pessoas = _porId(pessoas);

  String autor(LancamentoCampo l) =>
      usuarios[l.usuarioId] ?? 'Funcionário #${l.usuarioId}';

  Operacao? operacao(LancamentoCampo l) =>
      l.operacaoId == null ? null : operacoes[l.operacaoId!];

  String trabalho(LancamentoCampo l) {
    final id = l.operacaoId;
    if (id != null) {
      return operacoes[id]?.descricao ?? '#$id';
    }
    return '"${l.operacaoOutro}"';
  }

  List<String> nomesDosTalhoes(LancamentoCampo l) => [
    for (final id in l.talhaoIds) talhoes[id]?.nome ?? '#$id',
    if (l.talhaoOutro != null) '"${l.talhaoOutro}"',
  ];

  List<String> nomesDasAreas(LancamentoCampo l) => {
    for (final id in l.talhaoIds) ?talhoes[id]?.area.nome,
    if (l.areaOutro != null) '"${l.areaOutro}"',
  }.toList();

  List<String> equipamentos(LancamentoCampo l) => [
    for (final id in l.aplicadorIds)
      aplicadores[id]?.descreverCapacidade() ?? '#$id',
    if (l.aplicadorOutro != null) '"${l.aplicadorOutro}"',
  ];

  /// Medida em que o serviço conta produção (plantas, sacas), se conta.
  String? medida(LancamentoCampo l) =>
      operacao(l)?.unidadeProducao ?? l.unidadeProducaoOutro;

  /// Quem trabalhou, com a quantidade de cada um quando foi anotada.
  List<String> quemTrabalhou(LancamentoCampo l) {
    if (l.pessoas.isEmpty) {
      return [
        for (final id in l.trabalhadorIds) usuarios[id] ?? 'Funcionário #$id',
        if (l.trabalhadorOutro != null) '"${l.trabalhadorOutro}"',
      ];
    }
    final un = medida(l);
    return [
      for (final p in l.pessoas)
        [
          p.pessoaId == null
              ? '"${p.nomeOutro}"'
              : pessoas[p.pessoaId!]?.nome ?? 'Pessoa #${p.pessoaId}',
          if (p.quantidade != null)
            [formatarNumeroBr(p.quantidade!), ?un].join(' '),
        ].join(': '),
    ];
  }

  String produto(ItemLancamento item) => item.insumoId == null
      ? '"${item.produtoOutro}"'
      : insumos[item.insumoId!]?.nome ?? '#${item.insumoId}';
}
