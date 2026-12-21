import 'dart:convert';

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/logica/safra_cafe.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/servicos/consulta_servicos.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

const _htmlEsc = HtmlEscape();
String _esc(Object? valor) => _htmlEsc.convert(valor?.toString() ?? '');

/// Dados já carregados para renderizar a aba **Serviços** (`/?aba=servicos`).
class DadosTelaServicos {
  final FiltroServicos filtro;
  final DateTime hoje;
  final List<Operacao> operacoes;
  final List<Talhao> talhoes;
  final List<PessoaEquipe> pessoas;
  final List<ProducaoPorPessoa> porPessoa;
  final List<ItemAndamentoTalhao> andamentoTalhoes;
  final List<TotalSemana> porSemana;
  final List<Servico> servicos;
  final Map<int, PessoaEquipe> pessoasPorId;
  final Map<int, Talhao> talhoesPorId;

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
  });
}

/// Renderiza a aba **Serviços** com filtros, produção por pessoa, andamento
/// por talhão, total por semana, lista de serviços aprovados, exportação CSV
/// e botão de imprimir.
void renderizarAbaServicos(StringBuffer buffer, DadosTelaServicos tela) {
  final f = tela.filtro;
  final paramsBase = queryDeFiltroServicos(f);
  final csvUri = Uri(
    path: '/exportar/servicos.csv',
    queryParameters: paramsBase,
  );
  final semana = periodoEstaSemana(tela.hoje);
  final mes = periodoEsteMes(tela.hoje);
  final safra = periodoSafraAtual(tela.hoje);

  String hrefAtalho(DateTime de, DateTime ate) {
    final p = <String, String>{
      'aba': 'servicos',
      ...paramsBase,
      'de': dataIso(de),
      'ate': dataIso(ate),
    };
    return _esc(Uri(path: '/', queryParameters: p).toString());
  }

  bool periodoAtivo(DateTime de, DateTime ate) =>
      f.de != null &&
      f.ate != null &&
      dataIso(f.de!) == dataIso(de) &&
      dataIso(f.ate!) == dataIso(ate);

  final opsPorId = {
    for (final o in tela.operacoes)
      if (o.id != null) o.id!: o,
  };
  final operacaoFiltrada = f.operacaoId != null
      ? opsPorId[f.operacaoId!]
      : null;

  buffer.writeln('<div class="cc-stack">');

  // Filtros e ações rápidas
  buffer.writeln(
    '<section class="cc-tile cc-no-print" aria-label="Filtros de serviços">',
  );
  buffer.writeln(
    '<div class="cc-table-header--linha" style="margin-bottom:1rem;">'
    '<div>'
    '<h2 class="cc-section-title" style="margin:0;">Filtros</h2>'
    '<p class="cc-section-subtitle" style="margin:0.25rem 0 0;">'
    'Período selecionado: <span class="cc-tabular">${_esc(f.de != null ? formatarData(f.de!) : 'início')}</span>'
    ' até <span class="cc-tabular">${_esc(f.ate != null ? formatarData(f.ate!) : 'hoje')}</span>.'
    '</p>'
    '</div>'
    '<div class="cc-help-actions" style="margin:0;">'
    '<a class="cds--btn cds--btn--secondary cc-btn-sm cc-btn-nowrap" href="${_esc(csvUri.toString())}">Salvar cópia (CSV)</a>'
    '<button type="button" class="cds--btn cds--btn--tertiary cc-btn-sm cc-btn-nowrap" data-imprimir-pagina>Imprimir</button>'
    '</div>'
    '</div>',
  );

  buffer.writeln(
    '<div class="cc-chip-list" role="group" aria-label="Atalhos de período">'
    '<a class="cc-chip-btn cc-chip-link" '
    'aria-current="${periodoAtivo(semana.de, semana.ate) ? 'true' : 'false'}" '
    'href="${hrefAtalho(semana.de, semana.ate)}">Esta semana</a>'
    '<a class="cc-chip-btn cc-chip-link" '
    'aria-current="${periodoAtivo(mes.de, mes.ate) ? 'true' : 'false'}" '
    'href="${hrefAtalho(mes.de, mes.ate)}">Este mês</a>'
    '<a class="cc-chip-btn cc-chip-link" '
    'aria-current="${periodoAtivo(safra.de, safra.ate) ? 'true' : 'false'}" '
    'href="${hrefAtalho(safra.de, safra.ate)}">Safra</a>'
    '</div>',
  );

  buffer.writeln('<form method="get" action="/" id="form-filtro-servicos">');
  buffer.writeln('<input type="hidden" name="aba" value="servicos">');
  buffer.writeln('<div class="cc-form-grid">');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="srv_de">De</label>'
    '<input id="srv_de" class="cc-input cc-tabular" type="date" name="de" '
    'value="${_esc(f.de != null ? dataIso(f.de!) : '')}">'
    '</div>',
  );
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="srv_ate">Até</label>'
    '<input id="srv_ate" class="cc-input cc-tabular" type="date" name="ate" '
    'value="${_esc(f.ate != null ? dataIso(f.ate!) : '')}">'
    '</div>',
  );
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="srv_categoria">Categoria</label>'
    '<select id="srv_categoria" class="cc-select" name="categoria">'
    '<option value="">Todas</option>',
  );
  for (final cat in categoriasDeServico) {
    final sel = f.categoria == cat ? ' selected' : '';
    buffer.writeln('<option value="${_esc(cat)}"$sel>${_esc(cat)}</option>');
  }
  buffer.writeln('</select></div>');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="srv_operacao">Serviço</label>'
    '<select id="srv_operacao" class="cc-select" name="operacao_id">'
    '<option value="">Todos</option>',
  );
  for (final op in tela.operacoes) {
    final sel = f.operacaoId == op.id ? ' selected' : '';
    buffer.writeln(
      '<option value="${op.id}"$sel>${_esc(op.descricao)}</option>',
    );
  }
  buffer.writeln('</select></div>');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="srv_talhao">Talhão</label>'
    '<select id="srv_talhao" class="cc-select" name="talhao_id">'
    '<option value="">Todos</option>',
  );
  for (final t in tela.talhoes) {
    final sel = f.talhaoId == t.id ? ' selected' : '';
    buffer.writeln(
      '<option value="${t.id}"$sel>${_esc(t.area.nome)} / ${_esc(t.nome)}</option>',
    );
  }
  buffer.writeln('</select></div>');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="srv_pessoa">Pessoa</label>'
    '<select id="srv_pessoa" class="cc-select" name="pessoa_id">'
    '<option value="">Todas</option>',
  );
  for (final p in tela.pessoas) {
    final sel = f.pessoaId == p.id ? ' selected' : '';
    buffer.writeln('<option value="${p.id}"$sel>${_esc(p.nome)}</option>');
  }
  buffer.writeln('</select></div>');

  buffer.writeln('</div>');
  buffer.writeln(
    '<div class="cc-actions-row">'
    '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Filtrar serviços</button>'
    '<a class="cds--btn cds--btn--ghost cc-btn" href="/?aba=servicos">Limpar filtros</a>'
    '</div>',
  );
  buffer.writeln('</form></section>');

  // Resumo rápido (sem dinheiro!)
  final totalServicos = tela.servicos.length;
  final totalSemQuantidade = tela.servicos
      .where((s) => s.totalProducao == null)
      .length;
  final diasUnicos = {
    for (final s in tela.servicos)
      DateTime(s.data.year, s.data.month, s.data.day),
  }.length;
  buffer.writeln(
    '<section class="cc-kpi-grid" aria-label="Resumo dos serviços">',
  );
  buffer.writeln(
    '<article class="cc-tile cc-kpi-tile cc-kpi-tile--teal">'
    '<div class="cc-kpi-label">Serviços aprovados</div>'
    '<div class="cc-kpi-value cc-num">$totalServicos</div>'
    '<div class="cc-kpi-helper">No período e filtros escolhidos</div>'
    '</article>',
  );
  buffer.writeln(
    '<article class="cc-tile cc-kpi-tile cc-kpi-tile--green">'
    '<div class="cc-kpi-label">Dias com serviço</div>'
    '<div class="cc-kpi-value cc-num">$diasUnicos</div>'
    '<div class="cc-kpi-helper">Datas distintas registradas</div>'
    '</article>',
  );
  buffer.writeln(
    '<article class="cc-tile cc-kpi-tile cc-kpi-tile--cyan">'
    '<div class="cc-kpi-label">Pessoas envolvidas</div>'
    '<div class="cc-kpi-value cc-num">${tela.porPessoa.map((p) => p.pessoa.id).toSet().length}</div>'
    '<div class="cc-kpi-helper">Com produção ou presença</div>'
    '</article>',
  );
  buffer.writeln(
    '<article class="cc-tile cc-kpi-tile cc-kpi-tile--yellow">'
    '<div class="cc-kpi-label">Sem quantidade</div>'
    '<div class="cc-kpi-value cc-num">$totalSemQuantidade</div>'
    '<div class="cc-kpi-helper">Lançamentos sem contagem individual</div>'
    '</article>',
  );
  buffer.writeln('</section>');

  // 1. Por pessoa
  buffer.writeln(
    '<section id="sec-servicos-pessoa" class="cds--data-table-container cc-table-card" '
    'aria-labelledby="titulo-servicos-pessoa">',
  );
  buffer.writeln(
    '<div class="cc-table-header">'
    '<h2 id="titulo-servicos-pessoa">Por pessoa</h2>'
    '<p>Total feito na medida, dias trabalhados e lançamentos sem quantidade informada.</p>'
    '</div>',
  );
  if (tela.porPessoa.isEmpty) {
    buffer.writeln(
      '<div class="cc-empty-state">'
      '<p class="cc-empty-state__title">Nenhum serviço aprovado para mostrar por pessoa</p>'
      '<p class="cc-empty-state__desc">Aprove um serviço do celular ou mude o período do filtro.</p>'
      '</div>',
    );
  } else {
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra">',
    );
    buffer.writeln(
      '<thead><tr>'
      '<th>Pessoa</th>'
      '<th>Serviço / medida</th>'
      '<th class="cc-num">Total na medida</th>'
      '<th class="cc-num">Dias trabalhados</th>'
      '<th class="cc-num">Sem quantidade</th>'
      '</tr></thead><tbody>',
    );
    for (final p in tela.porPessoa) {
      final rotuloServicoMedida = [
        if (operacaoFiltrada != null) operacaoFiltrada.descricao,
        if (p.unidade != null) p.unidade!,
      ].join(' · ');
      final semTotal = p.unidade == null || p.semQuantidade >= p.servicos;
      final totalTexto = semTotal
          ? '—'
          : '${formatarNumeroBr(p.total)} ${p.unidade}';
      buffer.writeln(
        '<tr>'
        '<td><strong>${_esc(p.pessoa.nome)}</strong>'
        '<div class="cc-subtext">${_esc(rotuloVinculo(p.pessoa.vinculo))}</div></td>'
        '<td>${_esc(rotuloServicoMedida.isEmpty ? '—' : rotuloServicoMedida)}</td>'
        '<td class="cc-num">${_esc(totalTexto)}</td>'
        '<td class="cc-num">${p.dias}</td>'
        '<td class="cc-num">${p.semQuantidade}</td>'
        '</tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }
  buffer.writeln('</section>');

  // 2. Por talhão (com barra de andamento quando plantas != null)
  buffer.writeln(
    '<section id="sec-servicos-talhao" class="cds--data-table-container cc-table-card" '
    'aria-labelledby="titulo-servicos-talhao">',
  );
  final subtituloTalhao = operacaoFiltrada != null
      ? 'Acumulado da safra ${safraDeCafe(f.de ?? tela.hoje)} em cada talhão e barra de andamento quando a medida é plantas, mudas ou covas.'
      : 'Total feito no período em cada talhão e barra de andamento quando a medida é plantas, mudas ou covas.';
  buffer.writeln(
    '<div class="cc-table-header">'
    '<h2 id="titulo-servicos-talhao">Por talhão</h2>'
    '<p>${_esc(subtituloTalhao)}</p>'
    '</div>',
  );
  if (tela.andamentoTalhoes.isEmpty) {
    buffer.writeln(
      '<div class="cc-empty-state">'
      '<p class="cc-empty-state__title">Nenhum andamento por talhão neste filtro</p>'
      '<p class="cc-empty-state__desc">Escolha um serviço ou período com serviços aprovados.</p>'
      '</div>',
    );
  } else {
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra">',
    );
    buffer.writeln(
      '<thead><tr>'
      '<th>Talhão</th>'
      '<th>Serviço</th>'
      '<th class="cc-num">Total feito</th>'
      '<th>Andamento</th>'
      '</tr></thead><tbody>',
    );
    for (final item in tela.andamentoTalhoes) {
      final un = item.unidade;
      final feitoTexto = !item.temQuantidade
          ? 'Sem contagem'
          : (un == null
                ? '—'
                : (item.feito == 0 && !item.mostrarBarra
                      ? '—'
                      : '${formatarNumeroBr(item.feito)} $un'));
      final andamentoHtml = item.mostrarBarra && item.percentual != null
          ? _barraAndamentoHtml(
              feito: item.feito,
              plantas: item.plantas!,
              unidade: un!,
              percentual: item.percentual!,
            )
          : '<span class="cc-subtext">${item.temQuantidade ? '—' : 'Sem contagem'}</span>';
      buffer.writeln(
        '<tr>'
        '<td><strong>${_esc(item.talhao.area.nome)} / ${_esc(item.talhao.nome)}</strong></td>'
        '<td>${_esc(item.operacao.descricao)}</td>'
        '<td class="cc-num">${_esc(feitoTexto)}</td>'
        '<td class="cc-progress-cell">$andamentoHtml</td>'
        '</tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }
  buffer.writeln('</section>');

  // 3. Por semana
  buffer.writeln(
    '<section id="sec-servicos-semana" class="cds--data-table-container cc-table-card" '
    'aria-labelledby="titulo-servicos-semana">',
  );
  buffer.writeln(
    '<div class="cc-table-header">'
    '<h2 id="titulo-servicos-semana">Por semana</h2>'
    '<p>Soma produzida por semana (iniciando na segunda-feira).</p>'
    '</div>',
  );
  if (tela.porSemana.isEmpty) {
    buffer.writeln(
      '<div class="cc-empty-state">'
      '<p class="cc-empty-state__title">Sem produção semanal no filtro</p>'
      '<p class="cc-empty-state__desc">Quando houver serviços com quantidade informada, o resumo por semana aparece aqui.</p>'
      '</div>',
    );
  } else {
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra">',
    );
    buffer.writeln(
      '<thead><tr>'
      '<th>Semana (segunda-feira)</th>'
      '<th>Medida</th>'
      '<th class="cc-num">Total</th>'
      '</tr></thead><tbody>',
    );
    for (final sem in tela.porSemana) {
      final un = sem.unidade ?? '—';
      buffer.writeln(
        '<tr>'
        '<td class="cc-tabular">${_esc(formatarData(sem.semana))}</td>'
        '<td>${_esc(un)}</td>'
        '<td class="cc-num">${_esc(formatarNumeroBr(sem.total))}${sem.unidade == null ? '' : ' ${_esc(sem.unidade)}'}</td>'
        '</tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }
  buffer.writeln('</section>');

  // 4. Lista de serviços aprovados
  buffer.writeln(
    '<section id="sec-servicos-lista" class="cds--data-table-container cc-table-card" '
    'aria-labelledby="titulo-servicos-lista">',
  );
  buffer.writeln(
    '<div class="cc-table-header">'
    '<h2 id="titulo-servicos-lista">Serviços aprovados</h2>'
    '<p>Lista completa dos serviços aprovados neste filtro.</p>'
    '</div>',
  );
  if (tela.servicos.isEmpty) {
    buffer.writeln(
      '<div class="cc-empty-state">'
      '<p class="cc-empty-state__title">Nenhum serviço aprovado encontrado</p>'
      '<p class="cc-empty-state__desc">Ajuste o período ou aprove um lançamento na aba Aprovações.</p>'
      '</div>',
    );
  } else {
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra">',
    );
    buffer.writeln(
      '<thead><tr>'
      '<th>Dia</th>'
      '<th>Serviço</th>'
      '<th>Categoria</th>'
      '<th>Talhão</th>'
      '<th>Pessoas</th>'
      '<th class="cc-num">Total</th>'
      '<th>Aplicação</th>'
      '</tr></thead><tbody>',
    );
    for (final s in tela.servicos) {
      final talhoesTexto = [
        for (final tid in s.talhaoIds)
          tela.talhoesPorId[tid] != null
              ? '${tela.talhoesPorId[tid]!.area.nome} / ${tela.talhoesPorId[tid]!.nome}'
              : '#$tid',
      ].join(', ');
      final pessoasTexto = [
        for (final p in s.pessoas)
          () {
            final nome =
                tela.pessoasPorId[p.pessoaId]?.nome ?? 'Pessoa #${p.pessoaId}';
            if (p.quantidade == null) return nome;
            return '$nome (${formatarNumeroBr(p.quantidade!)})';
          }(),
      ].join(', ');
      final un = s.unidadeProducao ?? s.operacao.unidadeProducao;
      final totalTexto = s.totalProducao == null
          ? '—'
          : '${formatarNumeroBr(s.totalProducao!)}${un == null ? '' : ' $un'}';
      final aplicacaoHtml = s.aplicacaoId != null
          ? '<a href="/?aba=historico#app-${s.aplicacaoId}">Aplicação #${s.aplicacaoId}</a>'
          : '<span class="cc-subtext">—</span>';
      buffer.writeln(
        '<tr>'
        '<td class="cc-tabular">${_esc(formatarData(s.data))}</td>'
        '<td><strong>${_esc(s.operacao.descricao)}</strong></td>'
        '<td>${_esc(s.operacao.categoria)}</td>'
        '<td>${_esc(talhoesTexto)}</td>'
        '<td>${_esc(pessoasTexto.isEmpty ? '—' : pessoasTexto)}</td>'
        '<td class="cc-num">${_esc(totalTexto)}</td>'
        '<td>$aplicacaoHtml</td>'
        '</tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }
  buffer.writeln('</section>');

  buffer.writeln('</div>');
}

String _barraAndamentoHtml({
  required double feito,
  required int plantas,
  required String unidade,
  required double percentual,
}) {
  final pctInt = percentual.round();
  final largura = percentual.clamp(0.0, 100.0).toStringAsFixed(1);
  final rotulo =
      '${formatarNumeroBr(feito)} de ${formatarNumeroBr(plantas, maximoCasas: 0)} $unidade, $pctInt%';
  return '<div class="cc-progress">'
      '<div class="cc-progress__track" role="progressbar" '
      'aria-valuenow="$pctInt" aria-valuemin="0" aria-valuemax="100" '
      'aria-label="${_esc(rotulo)}">'
      '<div class="cc-progress__fill" style="width:$largura%"></div>'
      '</div>'
      '<span class="cc-progress__text cc-tabular">${_esc(rotulo)}</span>'
      '</div>';
}
