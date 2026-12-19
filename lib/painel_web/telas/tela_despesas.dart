import 'dart:convert';

import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/cabecalho_carbon.dart';

const _htmlEsc = HtmlEscape();
String _esc(Object? valor) => _htmlEsc.convert(valor?.toString() ?? '');

/// Dados já calculados para renderizar a aba **Despesas**.
class DadosTelaDespesas {
  final String origem;
  final DateTime hoje;
  final DadosDespesas dados;
  final Competencia mesSelecionado;
  final int anoSelecionado;
  final PreviaImportacaoDespesas? previaImportacao;
  final String? previaToken;
  final String? avisoConfirmacao;
  final String? formularioAviso;
  final Map<String, String> valoresForm;

  const DadosTelaDespesas({
    required this.origem,
    required this.hoje,
    required this.dados,
    required this.mesSelecionado,
    required this.anoSelecionado,
    this.previaImportacao,
    this.previaToken,
    this.avisoConfirmacao,
    this.formularioAviso,
    this.valoresForm = const {},
  });
}

/// Renderiza a aba **Despesas e cheques** com visual IBM Carbon.
void renderizarAbaDespesas(StringBuffer buffer, DadosTelaDespesas tela) {
  final dados = tela.dados;
  final hoje = tela.hoje;
  final cheques = chequesAguardando(dados, hoje);
  final totalCheques = cheques.fold(0.0, (s, c) => s + c.pagamento.valor);
  final listaVenc = vencimentos(dados, hoje);
  final atrasadas = listaVenc.where((v) => v.atrasada).toList();
  final vencemLogo = listaVenc.where((v) => !v.atrasada).toList();
  final problemas = conferirDespesas(dados, hoje);
  final contasAtivas = dados.contas.where((c) => c.emUso).toList()
    ..sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));

  // 1. Cartões de resumo no topo (_dica do terminal).
  buffer.writeln(
    '<section class="cc-kpi-grid" aria-label="Resumo de despesas">',
  );
  _kpi(
    buffer,
    'Cheques aguardando',
    '${cheques.length}',
    cheques.isEmpty ? 'Todos já caíram' : reais(totalCheques),
    destaque: cheques.any((c) => c.muitoTempo),
  );
  _kpi(
    buffer,
    'Contas atrasadas',
    '${atrasadas.length}',
    atrasadas.isEmpty ? 'Nada atrasado' : 'Precisa pagar',
    destaque: atrasadas.isNotEmpty,
  );
  _kpi(
    buffer,
    'Vencem em até 7 dias',
    '${vencemLogo.length}',
    vencemLogo.isEmpty ? 'Nada vencendo logo' : 'Atenção ao prazo',
  );
  _kpi(
    buffer,
    'Pontos para conferir',
    '${problemas.length}',
    problemas.isEmpty ? 'Tudo certo' : 'Veja em Conferir erros',
    destaque: problemas.isNotEmpty,
  );
  buffer.writeln('</section>');

  if (dados.vazio) {
    buffer.writeln(
      '<section class="cc-tile" style="margin-bottom:1.5rem;">'
      '<h2 class="cc-section-title">Ainda está vazio</h2>'
      '<p class="cc-section-subtitle">Comece cadastrando uma conta ou trazendo os arquivos CSV da planilha do Google logo abaixo. Dados em: ${_esc(tela.origem)}.</p>'
      '</section>',
    );
  }

  // Aviso de confirmação pendente (ValorForaDoComumException).
  if (tela.avisoConfirmacao != null && tela.avisoConfirmacao!.isNotEmpty) {
    buffer.writeln(
      '<div class="cds--inline-notification cds--inline-notification--warning" role="alert" style="margin-bottom:1.25rem;max-width:none;">'
      '<div class="cds--inline-notification__details">'
      '$iconeCarbonAlerta'
      '<div class="cds--inline-notification__text-wrapper">'
      '<p class="cds--inline-notification__title">Confira antes de salvar</p>'
      '<p class="cds--inline-notification__subtitle">${_esc(tela.avisoConfirmacao)} Marque "Conferi, pode salvar" no formulário abaixo e envie de novo.</p>'
      '</div></div></div>',
    );
  }

  // 2. Cheques aguardando desconto + Dar baixa.
  buffer.writeln(
    '<section id="sec-cheques" class="cc-tile" style="margin-bottom:1.5rem;">',
  );
  buffer.writeln(
    '<h2 class="cc-section-title">Cheques aguardando desconto</h2>',
  );
  buffer.writeln(
    '<p class="cc-section-subtitle">Hoje: ${dataBr(hoje)}. Do mais antigo para o mais novo. '
    '<strong>!</strong> = mais de $diasChequeAtencao dias · '
    '<strong>!!</strong> = mais de $diasChequeMuitoTempo dias.</p>',
  );
  if (cheques.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Nenhum cheque aguardando: todos já caíram.</p>',
    );
  } else {
    final parados = cheques.where((c) => c.muitoTempo).length;
    if (parados > 0) {
      buffer.writeln(
        '<p class="cc-alert-explain" role="status">$parados cheque(s) com mais de '
        '$diasChequeMuitoTempo dias. Vale conferir no extrato se já caiu antes ou se foi perdido.</p>',
      );
    }
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--compact">'
      '<thead><tr>'
      '<th>Alerta</th><th>Nº</th><th>Entregue</th><th class="cc-num">Dias</th>'
      '<th class="cc-num">Valor</th><th>Quem recebeu</th><th>Conta</th>'
      '<th class="cc-no-print">Dar baixa</th>'
      '</tr></thead><tbody>',
    );
    final avisoBaixa = tela.formularioAviso == 'dar-baixa';
    final assinaturaAviso = avisoBaixa ? tela.valoresForm['assinatura'] : null;
    for (final c in cheques) {
      final p = c.pagamento;
      final ass = assinaturaDoCheque(p);
      final alerta = c.muitoTempo
          ? '<span class="cds--tag cds--tag--sm cds--tag--red"><span class="cds--tag__label">!!</span></span>'
          : c.atencao
          ? '<span class="cds--tag cds--tag--sm cds--tag--warm-gray"><span class="cds--tag__label">!</span></span>'
          : '—';
      final esteAviso = avisoBaixa && assinaturaAviso == ass;
      final diaPadrao = esteAviso
          ? (tela.valoresForm['dia_desconto'] ?? dataBr(hoje))
          : dataBr(hoje);
      final extratoPadrao = esteAviso
          ? (tela.valoresForm['valor_extrato'] ?? '')
          : '';
      buffer.writeln('<tr>');
      buffer.writeln('<td>$alerta</td>');
      buffer.writeln('<td class="cc-mono">${_esc(p.numeroCheque)}</td>');
      buffer.writeln(
        '<td class="cc-mono">${p.data == null ? '-' : dataBr(p.data!)}</td>',
      );
      buffer.writeln('<td class="cc-num">${c.dias ?? '-'}</td>');
      buffer.writeln('<td class="cc-num">${_esc(reais(p.valor))}</td>');
      buffer.writeln('<td>${_esc(p.quemRecebeu)}</td>');
      buffer.writeln('<td>${_esc(p.conta)}</td>');
      buffer.writeln('<td class="cc-no-print">');
      buffer.writeln(
        '<form method="post" action="/acao/despesas/dar-baixa" class="cc-inline-baixa">',
      );
      buffer.writeln(
        '<input type="hidden" name="assinatura" value="${_esc(ass)}">',
      );
      buffer.writeln(
        '<input class="cc-input cc-mono" type="text" name="dia_desconto" '
        'value="${_esc(diaPadrao)}" placeholder="dd/mm/aaaa" '
        'aria-label="Dia em que o cheque ${_esc(p.numeroCheque)} caiu" required>',
      );
      buffer.writeln(
        '<input class="cc-input cc-mono" type="text" name="valor_extrato" '
        'value="${_esc(extratoPadrao)}" placeholder="Extrato (opcional)" '
        'aria-label="Valor no extrato (opcional)">',
      );
      if (esteAviso) {
        buffer.writeln(
          '<label class="cc-check-item"><input type="checkbox" name="confirmado" value="sim"> '
          '<span>Conferi, pode salvar</span></label>',
        );
      }
      buffer.writeln(
        '<button type="submit" class="cds--btn cds--btn--primary cc-btn-sm">Dar baixa</button>',
      );
      buffer.writeln('</form></td></tr>');
    }
    buffer.writeln('</tbody></table></div>');
    buffer.writeln(
      '<p class="cc-subtext" style="margin-top:0.75rem;"><strong>Total aguardando:</strong> '
      '${_esc(reais(totalCheques))} em ${cheques.length} cheque(s).</p>',
    );
  }
  buffer.writeln('</section>');

  // 3. Contas atrasadas e vencendo nos próximos 7 dias.
  buffer.writeln('<section class="cc-tile" style="margin-bottom:1.5rem;">');
  buffer.writeln(
    '<h2 class="cc-section-title">Contas atrasadas e vencendo nos próximos 7 dias</h2>',
  );
  if (listaVenc.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Nada atrasado e nada vencendo nos próximos 7 dias.</p>',
    );
  } else {
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--compact">'
      '<thead><tr><th>Conta</th><th>Mês</th><th>Vence</th>'
      '<th class="cc-num">Falta pagar</th><th>Quando</th></tr></thead><tbody>',
    );
    for (final v in listaVenc) {
      final d = v.diasParaVencer;
      final quando = d < 0
          ? 'venceu há ${-d} dia(s)'
          : d == 0
          ? 'vence HOJE'
          : 'vence em $d dia(s)';
      buffer.writeln(
        '<tr><td>${_esc(v.situacao.conta.conta)}</td>'
        '<td>${_esc(v.situacao.conta.mes.curto)}</td>'
        '<td class="cc-mono">${dataBr(v.situacao.conta.vencimento!)}</td>'
        '<td class="cc-num">${_esc(reais(v.situacao.falta))}</td>'
        '<td>${_esc(quando)}</td></tr>',
      );
    }
    final somaVenc = listaVenc.fold(0.0, (s, v) => s + v.situacao.falta);
    buffer.writeln('</tbody></table></div>');
    buffer.writeln(
      '<p class="cc-subtext" style="margin-top:0.75rem;"><strong>Total:</strong> '
      '${_esc(reais(somaVenc))}</p>',
    );
  }
  buffer.writeln('</section>');

  // 4. Despesas do mês.
  final meses = mesesComContas(dados);
  final mesSel = tela.mesSelecionado;
  final contasMes = despesasDoMes(dados, mesSel, hoje);
  buffer.writeln('<section class="cc-tile" style="margin-bottom:1.5rem;">');
  buffer.writeln('<div class="cc-help-head">');
  buffer.writeln(
    '<h2 class="cc-section-title">Despesas de ${_esc(mesSel.porExtenso)}</h2>',
  );
  buffer.writeln(
    '<form method="get" action="/" class="cc-filter-inline cc-no-print">'
    '<input type="hidden" name="aba" value="despesas">'
    '<input type="hidden" name="ano" value="${tela.anoSelecionado}">'
    '<label class="cds--label" for="desp_mes_filtro">Mês</label>'
    '<input id="desp_mes_filtro" class="cc-input cc-mono" type="month" name="mes" value="${_esc(mesSel.iso)}">'
    '<button type="submit" class="cds--btn cds--btn--tertiary cc-btn-sm">Ver mês</button>'
    '</form>',
  );
  buffer.writeln('</div>');
  if (meses.isNotEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Meses com contas: ${_esc(meses.map((m) => m.curto).join(', '))}</p>',
    );
  }
  if (contasMes.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Nenhuma conta lançada em ${_esc(mesSel.porExtenso)}.</p>',
    );
  } else {
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--compact">'
      '<thead><tr><th>Conta</th><th>Tipo</th><th class="cc-num">Valor</th>'
      '<th class="cc-num">Pago</th><th class="cc-num">Falta</th>'
      '<th>Vence</th><th>Situação</th></tr></thead><tbody>',
    );
    for (final s in contasMes) {
      buffer.writeln(
        '<tr><td>${_esc(s.conta.conta)}</td>'
        '<td>${_esc(s.tipo?.texto ?? '?')}</td>'
        '<td class="cc-num">${_esc(reais(s.conta.valor))}</td>'
        '<td class="cc-num">${_esc(reais(s.pago))}</td>'
        '<td class="cc-num">${_esc(reais(s.falta))}</td>'
        '<td class="cc-mono">${s.conta.vencimento == null ? '-' : dataBr(s.conta.vencimento!)}</td>'
        '<td>${_esc(s.estado.texto)}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
    final tot = contasMes.fold(0.0, (s, c) => s + c.conta.valor);
    final pag = contasMes.fold(0.0, (s, c) => s + c.pago);
    final fal = contasMes.fold(0.0, (s, c) => s + c.falta);
    buffer.writeln(
      '<p class="cc-subtext" style="margin-top:0.75rem;">'
      '<strong>Total das contas:</strong> ${_esc(reais(tot))} · '
      '<strong>Já pago:</strong> ${_esc(reais(pag))} · '
      '<strong>Falta pagar:</strong> ${_esc(reais(fal))}</p>',
    );
    final chqMes = [
      for (final s in contasMes)
        for (final p in dados.pagamentosDe(s.conta))
          if (p.chequeAguardando) p,
    ];
    if (chqMes.isNotEmpty) {
      final somaChq = chqMes.fold(0.0, (s, p) => s + p.valor);
      buffer.writeln(
        '<p class="cc-subtext">Desse pago, ${_esc(reais(somaChq))} são cheques que '
        'ainda não caíram (${chqMes.length}).</p>',
      );
    }
  }
  buffer.writeln('</section>');

  // 5. Lançar conta do mês e Lançar pagamento ou cheque.
  buffer.writeln(
    '<div class="cc-two-col cc-no-print" style="margin-bottom:1.5rem;">',
  );
  _renderFormLancarConta(buffer, tela, contasAtivas, mesSel);
  _renderFormLancarPagamento(buffer, tela, contasAtivas, mesSel);
  buffer.writeln('</div>');

  // 6. Comparativo mês a mês.
  final comp = comparativoDoAno(dados, tela.anoSelecionado);
  final usados = [
    for (var i = 0; i < 12; i++)
      if (comp.total.meses[i] > 0) i,
  ];
  buffer.writeln('<section class="cc-tile" style="margin-bottom:1.5rem;">');
  buffer.writeln('<div class="cc-help-head">');
  buffer.writeln(
    '<h2 class="cc-section-title">Comparativo mês a mês (${tela.anoSelecionado})</h2>',
  );
  buffer.writeln(
    '<form method="get" action="/" class="cc-filter-inline cc-no-print">'
    '<input type="hidden" name="aba" value="despesas">'
    '<input type="hidden" name="mes" value="${_esc(mesSel.iso)}">'
    '<label class="cds--label" for="desp_ano_filtro">Ano</label>'
    '<input id="desp_ano_filtro" class="cc-input cc-mono" type="number" name="ano" min="1900" max="2999" value="${tela.anoSelecionado}">'
    '<button type="submit" class="cds--btn cds--btn--tertiary cc-btn-sm">Ver ano</button>'
    '</form>',
  );
  buffer.writeln('</div>');
  buffer.writeln(
    '<p class="cc-section-subtitle">Pelo mês em que o dinheiro saiu do banco. '
    'Cheque só entra no mês em que foi descontado.</p>',
  );
  if (usados.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Nada saiu do banco em ${tela.anoSelecionado} (pelo que está lançado).</p>',
    );
  } else {
    _renderTabelaComparativo(
      buffer,
      'Por conta',
      'Conta',
      [...comp.porConta, comp.total],
      usados,
      tela.anoSelecionado,
    );
    _renderTabelaComparativo(
      buffer,
      'Por tipo',
      'Tipo',
      [...comp.porTipo, comp.total],
      usados,
      tela.anoSelecionado,
    );
    buffer.writeln(
      '<p class="cc-subtext"><strong>Total do ano:</strong> ${_esc(reais(comp.total.total))}</p>',
    );
  }
  if (comp.chequesSemDesconto > 0) {
    buffer.writeln(
      '<p class="cc-subtext">Fora da conta: ${_esc(reais(comp.chequesSemDesconto))} '
      'em cheques que ainda não caíram.</p>',
    );
  }
  buffer.writeln('</section>');

  // 7. Cadastro de contas.
  buffer.writeln('<section class="cc-tile" style="margin-bottom:1.5rem;">');
  buffer.writeln('<h2 class="cc-section-title">Cadastro de contas</h2>');
  buffer.writeln(
    '<p class="cc-section-subtitle">Agrupe por tipo de gasto (Combustível, Compras, Energia...), '
    'não uma conta para cada pessoa ou loja.</p>',
  );
  if (dados.contas.isNotEmpty) {
    final ordenadas = [...dados.contas]
      ..sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));
    buffer.writeln('<div class="cc-table-scroll" style="margin-bottom:1rem;">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--compact">'
      '<thead><tr><th>Conta</th><th>Tipo</th><th>Em uso</th><th>Observação</th>'
      '<th class="cc-no-print">Ação</th></tr></thead><tbody>',
    );
    for (final c in ordenadas) {
      buffer.writeln(
        '<tr><td>${_esc(c.nome)}</td><td>${_esc(c.tipo.texto)}</td>'
        '<td>${c.emUso ? 'Sim' : 'Não'}</td>'
        '<td>${_esc(c.observacao)}</td>'
        '<td class="cc-no-print">'
        '<form method="post" action="/acao/despesas/alternar-conta">'
        '<input type="hidden" name="nome" value="${_esc(c.nome)}">'
        '<input type="hidden" name="em_uso" value="${c.emUso ? '0' : '1'}">'
        '<button type="submit" class="cds--btn cds--btn--tertiary cc-btn-sm">'
        '${c.emUso ? 'Marcar fora de uso' : 'Reativar'}'
        '</button></form></td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }
  buffer.writeln('''
    <form method="post" action="/acao/despesas/cadastrar-conta" class="cc-no-print cc-form-grid">
      <div class="cc-field">
        <label class="cds--label" for="desp_cad_nome">Nome da conta</label>
        <input id="desp_cad_nome" class="cc-input" type="text" name="nome" maxlength="80" placeholder="Ex.: Energia, Combustível" required>
      </div>
      <div class="cc-field">
        <label class="cds--label" for="desp_cad_tipo">Tipo</label>
        <select id="desp_cad_tipo" class="cc-select" name="tipo">
          <option value="Fixa">Fixa</option>
          <option value="Variável" selected>Variável</option>
        </select>
      </div>
      <div class="cc-field">
        <label class="cds--label" for="desp_cad_obs">Observação (opcional)</label>
        <input id="desp_cad_obs" class="cc-input" type="text" name="observacao" maxlength="255">
      </div>
      <div class="cc-field">
        <button type="submit" class="cds--btn cds--btn--primary cc-btn">Cadastrar conta</button>
      </div>
    </form>
  ''');
  buffer.writeln('</section>');

  // 8. Trazer/salvar planilha CSV.
  buffer.writeln(
    '<section id="sec-importar" class="cc-tile cc-no-print" style="margin-bottom:1.5rem;">',
  );
  buffer.writeln('<h2 class="cc-section-title">Planilha do Google (CSV)</h2>');
  buffer.writeln(
    '<p class="cc-section-subtitle">Envie um ou mais arquivos CSV das abas '
    '"Cadastro de contas", "Contas do mês" e "Pagamentos" (limite de 2 MB). '
    'O painel descobre sozinho de qual aba é cada arquivo e mostra o que vai mudar antes de gravar.</p>',
  );
  final previa = tela.previaImportacao;
  if (previa != null && tela.previaToken != null) {
    buffer.writeln(
      '<div class="cds--inline-notification cds--inline-notification--info" style="margin-bottom:1rem;max-width:none;">'
      '<div class="cds--inline-notification__details">$iconeCarbonInfo'
      '<div class="cds--inline-notification__text-wrapper">'
      '<p class="cds--inline-notification__title">Confira o que vai mudar antes de confirmar</p>'
      '<p class="cds--inline-notification__subtitle">Nada foi gravado ainda.</p>'
      '</div></div></div>',
    );
    buffer.writeln('<div class="cc-table-scroll" style="margin-bottom:1rem;">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--compact">'
      '<thead><tr><th>Aba</th><th class="cc-num">Hoje</th>'
      '<th class="cc-num">No CSV</th><th class="cc-num">Novos</th>'
      '<th class="cc-num">Alterados</th><th>Avisos</th></tr></thead><tbody>',
    );
    for (final r in previa.resumos) {
      buffer.writeln(
        '<tr><td>${_esc(r.aba.titulo)}</td>'
        '<td class="cc-num">${r.atuais}</td>'
        '<td class="cc-num">${r.naPlanilha}</td>'
        '<td class="cc-num">${r.novos}</td>'
        '<td class="cc-num">${r.alterados}</td>'
        '<td>${r.avisos.isEmpty ? 'Nenhum' : _esc('${r.avisos.length} linha(s)')}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
    for (final r in previa.resumos.where((x) => x.avisos.isNotEmpty)) {
      buffer.writeln('<ul class="cc-alert-explain">');
      for (final a in r.avisos.take(15)) {
        buffer.writeln('<li>${_esc(a)}</li>');
      }
      if (r.avisos.length > 15) {
        buffer.writeln('<li>...e mais ${r.avisos.length - 15} aviso(s).</li>');
      }
      buffer.writeln('</ul>');
    }
    if (previa.abasMantidas.isNotEmpty) {
      buffer.writeln(
        '<p class="cc-subtext">Continua como está: ${_esc(previa.abasMantidas.join(', '))}.</p>',
      );
    }
    buffer.writeln(
      '<div class="cc-help-actions">'
      '<form method="post" action="/acao/despesas/importar-confirmar">'
      '<input type="hidden" name="token" value="${_esc(tela.previaToken)}">'
      '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Confirmar e trazer planilha</button>'
      '</form>'
      '<a class="cds--btn cds--btn--secondary cc-btn" href="/?aba=despesas">Cancelar</a>'
      '</div>',
    );
  } else {
    buffer.writeln('''
      <form method="post" action="/acao/despesas/importar-previa" enctype="multipart/form-data" class="cc-form-grid">
        <div class="cc-field">
          <label class="cds--label" for="desp_csv_arquivos">Arquivos CSV da planilha</label>
          <input id="desp_csv_arquivos" class="cc-input" type="file" name="arquivos" accept=".csv,text/csv" multiple required>
        </div>
        <div class="cc-field">
          <button type="submit" class="cds--btn cds--btn--primary cc-btn">Conferir arquivos CSV</button>
        </div>
      </form>
    ''');
  }
  buffer.writeln(
    '<div style="margin-top:1rem;padding-top:1rem;border-top:1px solid var(--cds-border-subtle-01,#e0e0e0);">'
    '<p class="cc-subtext" style="margin-bottom:0.5rem;"><strong>Salvar uma cópia para a planilha (download CSV):</strong></p>'
    '<div class="cc-help-actions">'
    '<a class="cds--btn cds--btn--tertiary cc-btn-sm" href="/exportar/despesas/cadastro_de_contas.csv">Cadastro de contas.csv</a>'
    '<a class="cds--btn cds--btn--tertiary cc-btn-sm" href="/exportar/despesas/contas_do_mes.csv">Contas do mês.csv</a>'
    '<a class="cds--btn cds--btn--tertiary cc-btn-sm" href="/exportar/despesas/pagamentos.csv">Pagamentos.csv</a>'
    '</div></div>',
  );
  buffer.writeln('</section>');

  // 9. Conferir erros.
  buffer.writeln('<section class="cc-tile">');
  buffer.writeln('<h2 class="cc-section-title">Conferir erros</h2>');
  if (problemas.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Nada de errado em ${dados.contasDoMes.length} conta(s) do mês e '
      '${dados.pagamentos.length} pagamento(s).</p>',
    );
  } else {
    for (final tipo in TipoProblemaDespesa.values) {
      final lista = problemas.where((p) => p.tipo == tipo).toList();
      if (lista.isEmpty) {
        continue;
      }
      buffer.writeln(
        '<h3 class="cc-section-title" style="font-size:1rem;margin-top:0.75rem;">'
        '${_esc(tipo.titulo)} (${lista.length})</h3>',
      );
      buffer.writeln('<ul class="cc-alert-explain">');
      for (final p in lista) {
        buffer.writeln('<li>${_esc(p.texto)}</li>');
      }
      buffer.writeln('</ul>');
    }
  }
  buffer.writeln('</section>');
}

void _renderFormLancarConta(
  StringBuffer buffer,
  DadosTelaDespesas tela,
  List<ContaDespesa> contasAtivas,
  Competencia mesSel,
) {
  final aviso = tela.formularioAviso == 'lancar-conta';
  final v = aviso ? tela.valoresForm : const <String, String>{};
  buffer.writeln('<section id="sec-lancar-conta" class="cc-tile">');
  buffer.writeln('<h2 class="cc-section-title">Lançar conta do mês</h2>');
  if (contasAtivas.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Cadastre pelo menos uma conta em uso abaixo antes de lançar.</p></section>',
    );
    return;
  }
  buffer.writeln('<form method="post" action="/acao/despesas/lancar-conta">');
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="lc_conta">Conta</label>'
    '<select id="lc_conta" class="cc-select" name="conta" required>',
  );
  for (final c in contasAtivas) {
    final sel = v['conta'] == c.nome ? ' selected' : '';
    buffer.writeln(
      '<option value="${_esc(c.nome)}"$sel>${_esc(c.nome)}</option>',
    );
  }
  buffer.writeln('</select></div>');
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="lc_mes">Mês (mês/ano)</label>'
    '<input id="lc_mes" class="cc-input cc-mono" type="text" name="mes" value="${_esc(v['mes'] ?? mesSel.iso)}" placeholder="11/2026 ou 2026-11" required></div>',
  );
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="lc_valor">Valor da conta (R\$)</label>'
    '<input id="lc_valor" class="cc-input cc-mono" type="text" name="valor" inputmode="decimal" value="${_esc(v['valor'] ?? '')}" placeholder="Ex.: 1.250,00" required></div>',
  );
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="lc_venc">Vence em (opcional)</label>'
    '<input id="lc_venc" class="cc-input cc-mono" type="text" name="vencimento" value="${_esc(v['vencimento'] ?? '')}" placeholder="dd/mm/aaaa"></div>',
  );
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="lc_obs">Observação (opcional)</label>'
    '<input id="lc_obs" class="cc-input" type="text" name="observacao" maxlength="255" value="${_esc(v['observacao'] ?? '')}"></div>',
  );
  if (aviso) {
    buffer.writeln(
      '<div class="cc-field"><label class="cc-check-item">'
      '<input type="checkbox" name="confirmado" value="sim"> '
      '<span>Conferi, pode salvar</span></label></div>',
    );
  }
  buffer.writeln(
    '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Salvar conta do mês</button>',
  );
  buffer.writeln('</form></section>');
}

void _renderFormLancarPagamento(
  StringBuffer buffer,
  DadosTelaDespesas tela,
  List<ContaDespesa> contasAtivas,
  Competencia mesSel,
) {
  final aviso = tela.formularioAviso == 'lancar-pagamento';
  final v = aviso ? tela.valoresForm : const <String, String>{};
  buffer.writeln('<section id="sec-lancar-pagamento" class="cc-tile">');
  buffer.writeln(
    '<h2 class="cc-section-title">Lançar pagamento ou cheque</h2>',
  );
  if (contasAtivas.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Cadastre pelo menos uma conta em uso abaixo antes de lançar.</p></section>',
    );
    return;
  }
  buffer.writeln(
    '<form method="post" action="/acao/despesas/lancar-pagamento" id="form_lancar_pagamento">',
  );
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="lp_conta">Conta</label>'
    '<select id="lp_conta" class="cc-select" name="conta" required>',
  );
  for (final c in contasAtivas) {
    final sel = v['conta'] == c.nome ? ' selected' : '';
    buffer.writeln(
      '<option value="${_esc(c.nome)}"$sel>${_esc(c.nome)}</option>',
    );
  }
  buffer.writeln('</select></div>');
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="lp_forma">Como pagou?</label>'
    '<select id="lp_forma" class="cc-select" name="forma" required>',
  );
  for (final f in FormaPagamento.values) {
    final sel = v['forma'] == f.texto ? ' selected' : '';
    buffer.writeln(
      '<option value="${_esc(f.texto)}"$sel>${_esc(f.texto)}</option>',
    );
  }
  buffer.writeln('</select></div>');
  buffer.writeln(
    '<div class="cc-field" data-so-cheque><label class="cds--label" for="lp_num_cheque">Nº do cheque</label>'
    '<input id="lp_num_cheque" class="cc-input cc-mono" type="text" name="numero_cheque" maxlength="20" value="${_esc(v['numero_cheque'] ?? '')}" placeholder="Ex.: 000123"></div>',
  );
  buffer.writeln(
    '<div class="cc-field" data-so-cheque><label class="cds--label" for="lp_quem">Quem recebeu o cheque</label>'
    '<input id="lp_quem" class="cc-input" type="text" name="quem_recebeu" maxlength="120" value="${_esc(v['quem_recebeu'] ?? '')}"></div>',
  );
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="lp_valor">Valor pago (R\$)</label>'
    '<input id="lp_valor" class="cc-input cc-mono" type="text" name="valor" inputmode="decimal" value="${_esc(v['valor'] ?? '')}" placeholder="Ex.: 500,00" required></div>',
  );
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="lp_data">Data do pagamento (ou entrega do cheque)</label>'
    '<input id="lp_data" class="cc-input cc-mono" type="text" name="data" value="${_esc(v['data'] ?? dataBr(tela.hoje))}" placeholder="dd/mm/aaaa" required></div>',
  );
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="lp_mes">Esse pagamento é da conta de qual mês?</label>'
    '<input id="lp_mes" class="cc-input cc-mono" type="text" name="mes" value="${_esc(v['mes'] ?? mesSel.iso)}" placeholder="11/2026 ou 2026-11"></div>',
  );
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="lp_obs">Observação (opcional)</label>'
    '<input id="lp_obs" class="cc-input" type="text" name="observacao" maxlength="255" value="${_esc(v['observacao'] ?? '')}"></div>',
  );
  if (aviso) {
    buffer.writeln(
      '<div class="cc-field"><label class="cc-check-item">'
      '<input type="checkbox" name="confirmado" value="sim"> '
      '<span>Conferi, pode salvar</span></label></div>',
    );
  }
  buffer.writeln(
    '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Registrar pagamento</button>',
  );
  buffer.writeln('</form></section>');
}

void _renderTabelaComparativo(
  StringBuffer buffer,
  String titulo,
  String rotuloColuna,
  List<LinhaComparativo> linhas,
  List<int> usados,
  int ano,
) {
  buffer.writeln(
    '<h3 class="cc-section-title" style="font-size:1rem;margin-top:0.75rem;">${_esc(titulo)}</h3>',
  );
  buffer.writeln(
    '<div class="cc-table-scroll" style="margin-bottom:0.75rem;">',
  );
  buffer.writeln(
    '<table class="cds--data-table cds--data-table--compact"><thead><tr>',
  );
  buffer.writeln('<th>${_esc(rotuloColuna)}</th>');
  for (final i in usados) {
    buffer.writeln(
      '<th class="cc-num">${_esc(mesCurto(ano, i + 1).substring(0, 3))}</th>',
    );
  }
  buffer.writeln('<th class="cc-num">Total</th></tr></thead><tbody>');
  for (final linha in linhas.where((l) => l.total > 0)) {
    buffer.writeln('<tr><td>${_esc(linha.nome)}</td>');
    for (final i in usados) {
      buffer.writeln(
        '<td class="cc-num">${_esc(linha.meses[i] == 0 ? '-' : _curtoReais(linha.meses[i]))}</td>',
      );
    }
    buffer.writeln(
      '<td class="cc-num"><strong>${_esc(_curtoReais(linha.total))}</strong></td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
}

String _curtoReais(double v) => v.round().toString();

void _kpi(
  StringBuffer buffer,
  String rotulo,
  String valor,
  String helper, {
  bool destaque = false,
}) {
  final classe = destaque ? ' cc-kpi--alert' : '';
  buffer.writeln(
    '<article class="cc-kpi$classe">'
    '<p class="cc-kpi-label">${_esc(rotulo)}</p>'
    '<p class="cc-kpi-value cc-mono">${_esc(valor)}</p>'
    '<p class="cc-kpi-helper">${_esc(helper)}</p>'
    '</article>',
  );
}
