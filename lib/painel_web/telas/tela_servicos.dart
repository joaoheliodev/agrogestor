import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/logica/safra_cafe.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/servicos/consulta_servicos.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// Quantos serviços cabem em cada página da lista.
const servicosPorPagina = 50;

/// Dados já carregados para desenhar a tela **Serviços** (`/?aba=servicos`).
class DadosTelaServicos {
  final FiltroServicos filtro;
  final DateTime hoje;
  final List<Operacao> operacoes;
  final List<Talhao> talhoes;
  final List<PessoaEquipe> pessoas;
  final List<ProducaoPorPessoa> porPessoa;
  final List<ItemAndamentoTalhao> andamentoTalhoes;
  final List<TotalSemana> porSemana;

  /// Todos os serviços do filtro, do mais novo para o mais antigo.
  final List<Servico> servicos;
  final Map<int, PessoaEquipe> pessoasPorId;
  final Map<int, Talhao> talhoesPorId;
  final int pagina;

  const DadosTelaServicos({
    required this.filtro,
    required this.hoje,
    required this.operacoes,
    required this.talhoes,
    required this.pessoas,
    required this.porPessoa,
    required this.andamentoTalhoes,
    required this.porSemana,
    required this.servicos,
    required this.pessoasPorId,
    required this.talhoesPorId,
    this.pagina = 1,
  });

  /// O mesmo filtro, em planilha.
  String get linkDaPlanilha => esc(
    Uri(
      path: '/exportar/servicos.csv',
      queryParameters: queryDeFiltroServicos(filtro),
    ),
  );
}

/// O que a equipe fez no período: quanto de cada talhão, quanto cada pessoa
/// e a lista dos serviços aprovados.
void renderizarAbaServicos(StringBuffer buffer, DadosTelaServicos tela) {
  buffer.writeln('<div class="cc-stack">');
  _periodo(buffer, tela);
  if (tela.servicos.isEmpty) {
    escreverVazio(
      buffer,
      titulo: 'Nenhum serviço aprovado neste período',
      textoHtml:
          'Escolha outro período ou confira o que chegou do celular em '
          '<a href="/?aba=aprovacoes">Aprovações</a>.',
    );
    // Com um serviço escolhido, o andamento é da safra toda: pode ter o que
    // mostrar mesmo sem nada no período.
    if (tela.andamentoTalhoes.isNotEmpty) {
      _porTalhao(buffer, tela);
    }
    buffer.writeln('</div>');
    return;
  }
  _emUmaFrase(buffer, tela);
  buffer.writeln('<div class="cc-grid-2">');
  _porTalhao(buffer, tela);
  buffer.writeln('<div class="cc-stack">');
  _porPessoa(buffer, tela);
  _porSemana(buffer, tela);
  buffer.writeln('</div></div>');
  _lista(buffer, tela);
  buffer.writeln('</div>');
}

void _periodo(StringBuffer buffer, DadosTelaServicos tela) {
  final f = tela.filtro;
  final base = queryDeFiltroServicos(f);
  final outros = [f.categoria, f.operacaoId, f.talhaoId, f.pessoaId];
  final periodos = [
    (texto: 'Esta semana', periodo: periodoEstaSemana(tela.hoje)),
    (texto: 'Este mês', periodo: periodoEsteMes(tela.hoje)),
    (texto: 'Esta safra', periodo: periodoSafraAtual(tela.hoje)),
  ];
  bool ehEste(({DateTime de, DateTime ate}) p) =>
      f.de != null &&
      f.ate != null &&
      dataIso(f.de!) == dataIso(p.de) &&
      dataIso(f.ate!) == dataIso(p.ate);
  final escolhido = periodos.any((p) => ehEste(p.periodo));

  buffer.writeln(
    '<section class="cc-no-print" aria-label="Período">'
    '<div class="cc-chip-list" role="group" aria-label="Período pronto">',
  );
  for (final p in periodos) {
    final link = linkDaAba(
      'servicos',
      parametros: {
        ...base,
        'de': dataIso(p.periodo.de),
        'ate': dataIso(p.periodo.ate),
      },
    );
    buffer.writeln(
      '<a class="cc-chip-btn" href="$link"${ehEste(p.periodo) ? ' aria-current="true"' : ''}>${p.texto}</a>',
    );
  }
  buffer.writeln('''
</div>
<details class="cc-abrir cc-mais-filtros"${!escolhido || outros.any((v) => v != null) ? ' open' : ''}>
  <summary>Outro período, serviço, talhão ou pessoa</summary>
  <form method="get" action="/" id="form-filtro-servicos" class="cc-filtros">
    <input type="hidden" name="aba" value="servicos">
    <div class="cc-field">
      <label class="cc-label" for="srv_de">De</label>
      <input id="srv_de" class="cc-input" type="date" name="de" value="${f.de == null ? '' : dataIso(f.de!)}">
    </div>
    <div class="cc-field">
      <label class="cc-label" for="srv_ate">Até</label>
      <input id="srv_ate" class="cc-input" type="date" name="ate" value="${f.ate == null ? '' : dataIso(f.ate!)}">
    </div>''');
  void selecao<T>(
    String id,
    String nome,
    String rotulo,
    String todos,
    Iterable<T> itens, {
    required Object? Function(T) valor,
    required String Function(T) texto,
    required Object? escolhida,
  }) {
    buffer.writeln(
      '<div class="cc-field"><label class="cc-label" for="$id">$rotulo</label>'
      '<select id="$id" class="cc-select" name="$nome"><option value="">$todos</option>',
    );
    escreverOpcoes(
      buffer,
      itens,
      valor: valor,
      texto: texto,
      escolhida: escolhida,
    );
    buffer.writeln('</select></div>');
  }

  selecao(
    'srv_operacao',
    'operacao_id',
    'Serviço',
    'Todos',
    tela.operacoes,
    valor: (o) => o.id,
    texto: (o) => o.descricao,
    escolhida: f.operacaoId,
  );
  selecao(
    'srv_categoria',
    'categoria',
    'Categoria',
    'Todas',
    categoriasDeServico,
    valor: (c) => c,
    texto: (c) => c,
    escolhida: f.categoria,
  );
  selecao(
    'srv_talhao',
    'talhao_id',
    'Talhão',
    'Todos',
    tela.talhoes,
    valor: (t) => t.id,
    texto: (t) => '${t.nome} (${t.area.nome})',
    escolhida: f.talhaoId,
  );
  selecao(
    'srv_pessoa',
    'pessoa_id',
    'Pessoa',
    'Todas',
    tela.pessoas,
    valor: (p) => p.id,
    texto: (p) => p.nome,
    escolhida: f.pessoaId,
  );
  buffer.writeln('''
    <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
    <a class="cc-btn cc-btn--texto" href="/?aba=servicos">Limpar</a>
  </form>
</details>
</section>''');
}

void _emUmaFrase(StringBuffer buffer, DadosTelaServicos tela) {
  final f = tela.filtro;
  final servicos = tela.servicos.length;
  final dias = {
    for (final s in tela.servicos)
      DateTime(s.data.year, s.data.month, s.data.day),
  }.length;
  final pessoas = tela.porPessoa.map((p) => p.pessoa.id).toSet().length;
  buffer.writeln(
    '<p class="cc-frase">${_dataOu(f.de, 'Do começo')} a ${_dataOu(f.ate, 'hoje')}: '
    '<strong>${formatarNumeroBr(servicos)} ${plural(servicos, 'serviço aprovado', 'serviços aprovados')}</strong> '
    'em $dias ${plural(dias, 'dia', 'dias')}, '
    '${pessoas == 0 ? 'sem equipe anotada' : 'com $pessoas ${plural(pessoas, 'pessoa', 'pessoas')}'}.</p>',
  );
}

String _dataOu(DateTime? data, String senao) =>
    data == null ? senao : formatarData(data);

void _porTalhao(StringBuffer buffer, DadosTelaServicos tela) {
  final daSafra = tela.filtro.operacaoId != null;
  buffer.writeln('''
<section aria-labelledby="titulo-servicos-talhao" id="sec-servicos-talhao">
  <div class="cc-table-header">
    <h2 id="titulo-servicos-talhao">Por talhão</h2>
    ${daSafra ? '<p>Somado desde o começo da safra ${safraDeCafe(tela.filtro.de ?? tela.hoje)}.</p>' : ''}
  </div>''');
  if (tela.andamentoTalhoes.isEmpty) {
    buffer.writeln('<p>Nenhum talhão com quantidade anotada.</p></section>');
    return;
  }
  final variosServicos =
      tela.andamentoTalhoes.map((i) => i.operacao.id).toSet().length > 1;
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr><th>Talhão</th>'
    '${variosServicos ? '<th>Serviço</th>' : ''}<th>Feito</th></tr></thead><tbody>',
  );
  for (final item in tela.andamentoTalhoes) {
    buffer.writeln(
      '<tr><td><strong>${esc(item.talhao.nome)}</strong><small>${esc(item.talhao.area.nome)}</small></td>'
      '${variosServicos ? '<td>${esc(item.operacao.descricao)}</td>' : ''}'
      '<td class="cc-progress-cell">${andamentoHtml(item)}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div></section>');
}

void _porPessoa(StringBuffer buffer, DadosTelaServicos tela) {
  buffer.writeln(
    '''
<section aria-labelledby="titulo-servicos-pessoa" id="sec-servicos-pessoa">
  <div class="cc-table-header"><h2 id="titulo-servicos-pessoa">Por pessoa</h2></div>''',
  );
  if (tela.porPessoa.isEmpty) {
    buffer.writeln(
      '<p>Ninguém da equipe anotado nestes serviços.</p></section>',
    );
    return;
  }
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela"><thead><tr>'
    '<th>Pessoa</th><th class="cc-num">Fez</th><th class="cc-num">Dias</th></tr></thead><tbody>',
  );
  for (final p in tela.porPessoa) {
    final semTotal = p.unidade == null || p.semQuantidade >= p.servicos;
    final fez = semTotal
        ? '<span class="cc-subtext">Sem quantidade</span>'
        : '${formatarNumeroBr(p.total)} ${esc(p.unidade)}'
              '${p.semQuantidade == 0 ? '' : '<small>${p.semQuantidade} ${plural(p.semQuantidade, 'serviço', 'serviços')} sem quantidade</small>'}';
    buffer.writeln(
      '<tr><td><strong>${esc(p.pessoa.nome)}</strong><small>${esc(rotuloVinculo(p.pessoa.vinculo))}</small></td>'
      '<td class="cc-num">$fez</td><td class="cc-num">${p.dias}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div></section>');
}

void _porSemana(StringBuffer buffer, DadosTelaServicos tela) {
  // Uma semana só já está na frase do alto da tela.
  if (tela.porSemana.map((s) => s.semana).toSet().length < 2) {
    return;
  }
  buffer.writeln(
    '''
<section aria-labelledby="titulo-servicos-semana" id="sec-servicos-semana">
  <div class="cc-table-header"><h2 id="titulo-servicos-semana">Por semana</h2></div>
  <div class="cc-table-scroll"><table class="cc-tabela">
    <thead><tr><th>Semana que começa em</th><th class="cc-num">Total</th></tr></thead><tbody>''',
  );
  for (final s in tela.porSemana.reversed) {
    buffer.writeln(
      '<tr><td>${formatarData(s.semana)}</td>'
      '<td class="cc-num">${formatarNumeroBr(s.total)} ${esc(s.unidade)}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div></section>');
}

void _lista(StringBuffer buffer, DadosTelaServicos tela) {
  final paginas = (tela.servicos.length / servicosPorPagina).ceil();
  final pagina = tela.pagina.clamp(1, paginas);
  buffer.writeln(
    '''
<section aria-labelledby="titulo-servicos-lista" id="sec-servicos-lista">
  <div class="cc-table-header"><h2 id="titulo-servicos-lista">Todos os serviços do período</h2></div>
  <div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas">
    <thead><tr><th>Dia</th><th>Serviço</th><th>Talhões</th><th>Quem trabalhou</th><th class="cc-num">Total</th></tr></thead><tbody>''',
  );
  for (final s
      in tela.servicos
          .skip((pagina - 1) * servicosPorPagina)
          .take(servicosPorPagina)) {
    final unidade = s.unidadeProducao ?? s.operacao.unidadeProducao;
    final pessoas = [
      for (final p in s.pessoas)
        '${tela.pessoasPorId[p.pessoaId]?.nome ?? 'Pessoa #${p.pessoaId}'}'
            '${p.quantidade == null ? '' : ' (${formatarNumeroBr(p.quantidade!)})'}',
    ];
    final aplicacao = s.aplicacaoId == null
        ? ''
        : '<small><a href="${linkDaAplicacao(s.aplicacaoId)}">Aplicação #${s.aplicacaoId}</a></small>';
    buffer.writeln(
      '<tr><td>${formatarData(s.data)}</td>'
      '<td><strong>${esc(s.operacao.descricao)}</strong>$aplicacao</td>'
      '<td>${esc([for (final id in s.talhaoIds) tela.talhoesPorId[id]?.nome ?? '#$id'].join(', '))}</td>'
      '<td>${esc(pessoas.join(', '))}</td>'
      '<td class="cc-num">${s.totalProducao == null ? '' : '${formatarNumeroBr(s.totalProducao!)} ${esc(unidade)}'}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
  escreverPaginas(
    buffer,
    pagina: pagina,
    totalPaginas: paginas,
    link: (p) => linkDaAba(
      'servicos',
      parametros: {...queryDeFiltroServicos(tela.filtro), 'pagina': '$p'},
      ancora: 'sec-servicos-lista',
    ),
  );
  buffer.writeln('</section>');
}
