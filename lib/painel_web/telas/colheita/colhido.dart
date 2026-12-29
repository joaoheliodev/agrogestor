import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show periodoEstaSemana, periodoEsteMes;
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/lancar_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';

/// Quantos lançamentos cabem em cada página da lista.
const lancamentosPorPagina = 30;

/// **Colhido**: quanto a fazenda colheu no período, por talhão e por pessoa, e
/// os lançamentos de cada dia.
class Colhido extends ParteDaColheita {
  final DateTime hoje;
  final FiltroColheita filtro;

  /// Anos com colheita, do mais novo para o mais antigo.
  final List<int> anos;
  final TotalColheita total;
  final Map<int, TotalColheita> porTalhao;
  final Map<int, TotalColheita> porPessoa;

  /// Adiantamento que falta descontar de cada pessoa.
  final Map<int, double> adiantado;
  final List<LancamentoColhido> lancamentos;
  final int totalDeLancamentos;
  final int pagina;
  final Map<int, Talhao> talhoes;
  final Map<int, PessoaEquipe> pessoas;

  const Colhido({
    required this.hoje,
    required this.filtro,
    required this.anos,
    required this.total,
    required this.porTalhao,
    required this.porPessoa,
    this.adiantado = const {},
    required this.lancamentos,
    required this.totalDeLancamentos,
    required this.pagina,
    required this.talhoes,
    required this.pessoas,
  });

  @override
  String get aba => 'colhido';

  Map<String, String?> get _filtroNoEndereco => {
    'de': filtro.de == null ? null : dataIso(filtro.de!),
    'ate': filtro.ate == null ? null : dataIso(filtro.ate!),
    'talhao_id': filtro.talhaoId?.toString(),
    'pessoa_id': filtro.pessoaId?.toString(),
  };

  @override
  String? get linkDaPlanilha => total.vazio
      ? null
      : esc(
          Uri(
            path: '/exportar/colheita.csv',
            queryParameters: {
              for (final MapEntry(:key, :value) in _filtroNoEndereco.entries)
                key: ?value,
            },
          ),
        );

  @override
  void desenhar(StringBuffer buffer) {
    buffer.writeln('<div class="cc-stack">');
    _periodo(buffer);
    if (total.vazio) {
      escreverVazio(
        buffer,
        titulo: 'Nenhuma colheita neste período',
        textoHtml:
            'Escolha outro período ou lance a colheita em '
            '<a href="${linkDaColheita('lancar')}">Lançar</a>.',
      );
      buffer.writeln('</div>');
      return;
    }
    _totais(buffer);
    escreverFaltaMedida(
      buffer,
      [
        for (final MapEntry(key: id, value: t) in porTalhao.entries)
          if (t.semPeso > 0 || t.semValor > 0) _nomeDoTalhao(id),
      ]..sort(),
    );
    _porTalhao(buffer);
    _porPessoa(buffer);
    _lista(buffer);
    buffer.writeln('</div>');
  }

  void _periodo(StringBuffer buffer) {
    final f = filtro;
    final semana = periodoEstaSemana(hoje);
    final mes = periodoEsteMes(hoje);
    final periodos = [
      (texto: 'Esta semana', de: semana.de, ate: semana.ate),
      (texto: 'Este mês', de: mes.de, ate: mes.ate),
      for (final ano in {
        hoje.year,
        ...anos.take(3),
      }.toList()..sort((a, b) => b.compareTo(a)))
        (
          texto: 'Colheita de $ano',
          de: DateTime(ano),
          ate: DateTime(ano, 12, 31),
        ),
    ];
    bool ehEste(({String texto, DateTime de, DateTime ate}) p) =>
        f.de == p.de && f.ate == p.ate;
    buffer.writeln(
      '<section class="cc-no-print" aria-label="Período">'
      '<div class="cc-chip-list" role="group" aria-label="Período pronto">',
    );
    for (final p in periodos) {
      final link = linkDaColheita(
        'colhido',
        mais: {
          ..._filtroNoEndereco,
          'de': dataIso(p.de),
          'ate': dataIso(p.ate),
        },
      );
      buffer.writeln(
        '<a class="cc-chip-btn" href="$link"${ehEste(p) ? ' aria-current="true"' : ''}>${p.texto}</a>',
      );
    }
    final aberto =
        !periodos.any(ehEste) || f.talhaoId != null || f.pessoaId != null;
    buffer.writeln(
      '''
</div>
<details class="cc-abrir cc-mais-filtros"${aberto ? ' open' : ''}>
  <summary>Outro período, talhão ou pessoa</summary>
  <form method="get" action="/" class="cc-filtros">
    <input type="hidden" name="aba" value="colheita">
    <input type="hidden" name="ver" value="colhido">
    <div class="cc-field">
      <label class="cc-label" for="cd_de">De</label>
      <input id="cd_de" class="cc-input" type="date" name="de" value="${f.de == null ? '' : dataIso(f.de!)}">
    </div>
    <div class="cc-field">
      <label class="cc-label" for="cd_ate">Até</label>
      <input id="cd_ate" class="cc-input" type="date" name="ate" value="${f.ate == null ? '' : dataIso(f.ate!)}">
    </div>
    <div class="cc-field">
      <label class="cc-label" for="cd_talhao">Talhão</label>
      <select id="cd_talhao" class="cc-select" name="talhao_id"><option value="">Todos</option>''',
    );
    escreverOpcoes(
      buffer,
      talhoes.values,
      valor: (t) => t.id,
      texto: (t) => '${t.nome} (${t.area.nome})',
      escolhida: f.talhaoId,
    );
    buffer.writeln(
      '''
      </select>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="cd_pessoa">Pessoa</label>
      <select id="cd_pessoa" class="cc-select" name="pessoa_id"><option value="">Todas</option>''',
    );
    escreverOpcoes(
      buffer,
      pessoas.values,
      valor: (p) => p.id,
      texto: (p) => p.nome,
      escolhida: f.pessoaId,
    );
    buffer.writeln('''
      </select>
    </div>
    <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
    <a class="cc-btn cc-btn--texto" href="${linkDaColheita('colhido')}">Limpar</a>
  </form>
</details>
</section>''');
  }

  /// O adiantamento não é de um dia nem de um talhão, então não entra na soma
  /// do período: fica escrito embaixo, para bater com a tela Acerto.
  static String _jaAdiantado(double valor) =>
      valor == 0 ? '' : '<small>${esc(reais(valor))} já adiantado</small>';

  double _adiantadoDe(int id) =>
      (porPessoa[id]?.aPagar ?? 0) > 0 ? adiantado[id] ?? 0 : 0;

  void _totais(StringBuffer buffer) {
    buffer.writeln('''
<dl class="cc-resumo">
  <div><dt>Alqueires</dt><dd>${quantidadeBr(total.alqueires, 2)}<small>${quantidadeBr(total.quilos, 0)} kg</small></dd></div>
  <div><dt>Quem colheu</dt><dd>${contar(total.pessoas, 'pessoa', 'pessoas')}<small>em ${contar(total.dias, 'dia', 'dias')}</small></dd></div>
  <div><dt>Valor da colheita</dt><dd>${esc(reais(total.valor))}</dd></div>
  <div><dt>Falta acertar</dt><dd>${esc(reais(total.aPagar))}${_jaAdiantado(somar(porPessoa.keys.map(_adiantadoDe)))}</dd></div>
</dl>''');
  }

  String _nomeDoTalhao(int id) => talhoes[id]?.nome ?? 'Talhão #$id';

  void _porTalhao(StringBuffer buffer) {
    final linhas = porTalhao.entries.toList()
      ..sort((a, b) => b.value.alqueires.compareTo(a.value.alqueires));
    buffer.writeln(
      '''
<section aria-labelledby="titulo-colhido-talhao">
  <div class="cc-table-header"><h2 id="titulo-colhido-talhao">Por talhão</h2></div>
  <div class="cc-table-scroll"><table class="cc-tabela"><thead><tr>
    <th>Talhão</th><th class="cc-num">Alqueires</th><th class="cc-num">Quilos</th><th class="cc-num">Valor</th></tr></thead><tbody>''',
    );
    for (final MapEntry(key: id, value: t) in linhas) {
      buffer.writeln(
        '<tr><td><strong>${esc(_nomeDoTalhao(id))}</strong><small>${esc(talhoes[id]?.area.nome)}</small></td>'
        '<td class="cc-num">${t.alqueires == 0 ? '' : quantidadeBr(t.alqueires, 2)}</td>'
        '<td class="cc-num">${t.quilos == 0 ? '' : quantidadeBr(t.quilos, 0)}</td>'
        '<td class="cc-num">${valorDaSoma(t)}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div></section>');
  }

  void _porPessoa(StringBuffer buffer) {
    final linhas = porPessoa.entries.toList()
      ..sort((a, b) => b.value.alqueires.compareTo(a.value.alqueires));
    buffer.writeln(
      '''
<section aria-labelledby="titulo-colhido-pessoa">
  <div class="cc-table-header"><h2 id="titulo-colhido-pessoa">Por pessoa</h2></div>''',
    );
    if (linhas.length > 12) {
      buffer.writeln('''
  <div class="cc-field cc-busca cc-no-print">
    <label class="cc-label" for="busca_colhido">Buscar pessoa</label>
    <input id="busca_colhido" class="cc-input" type="search" data-filtra="tabela_colhido">
  </div>''');
    }
    buffer.writeln(
      '''
  <div class="cc-table-scroll"><table class="cc-tabela" id="tabela_colhido"><thead><tr>
    <th>Pessoa</th><th class="cc-num cc-hide-mobile">Dias</th><th class="cc-num">Alqueires</th><th class="cc-num">Valor</th><th class="cc-num">Falta acertar</th></tr></thead><tbody>''',
    );
    for (final MapEntry(key: id, value: t) in linhas) {
      final nome = pessoas[id]?.nome ?? 'Pessoa #$id';
      buffer.writeln(
        '<tr data-busca="${esc(nome)}"><td><strong>${esc(nome)}</strong></td>'
        '<td class="cc-num cc-hide-mobile">${t.dias}</td>'
        '<td class="cc-num">${t.alqueires == 0 ? '' : quantidadeBr(t.alqueires, 2)}</td>'
        '<td class="cc-num">${t.valor == 0 && t.semValor > 0 ? etiqueta('Falta o valor', Tom.pendente) : esc(reais(t.valor))}</td>'
        '<td class="cc-num">${t.aPagar > 0 ? '<a href="${linkDaColheita('acerto', mais: {'pessoa_id': '$id'})}">${esc(reais(t.aPagar))}</a>${_jaAdiantado(_adiantadoDe(id))}' : ''}</td></tr>',
      );
    }
    buffer.writeln('''
  </tbody></table></div>
  <p class="cc-abaixo" data-sem-resultado="tabela_colhido" hidden>Ninguém com esse nome neste período.</p>
</section>''');
  }

  void _lista(StringBuffer buffer) {
    buffer.writeln(
      '''
<section id="sec-lancamentos" aria-labelledby="titulo-lancamentos">
  <div class="cc-table-header"><h2 id="titulo-lancamentos">Lançamentos</h2></div>''',
    );
    escreverLancamentos(buffer, lancamentos, talhoes: talhoes);
    escreverPaginas(
      buffer,
      pagina: pagina,
      totalPaginas: (totalDeLancamentos / lancamentosPorPagina).ceil(),
      link: (p) => linkDaColheita(
        'colhido',
        mais: {..._filtroNoEndereco, 'pagina': '$p'},
        ancora: 'sec-lancamentos',
      ),
    );
    buffer.writeln('</section>');
  }
}
