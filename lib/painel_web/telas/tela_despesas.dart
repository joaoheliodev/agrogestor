import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    hide dataIso;
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// As partes da tela **Despesas**, na ordem em que aparecem.
const partesDasDespesas = <({String codigo, String texto})>[
  (codigo: 'pagar', texto: 'A pagar'),
  (codigo: 'mes', texto: 'Contas do mês'),
  (codigo: 'ano', texto: 'Ano'),
  (codigo: 'contas', texto: 'Cadastro de contas'),
  (codigo: 'planilha', texto: 'Planilha'),
];

/// Dados já carregados para desenhar a tela **Despesas** (`/?aba=despesas`).
class DadosTelaDespesas {
  final DateTime hoje;
  final DadosDespesas dados;
  final Competencia mesSelecionado;
  final int anoSelecionado;

  /// A parte escolhida: um dos códigos de [partesDasDespesas].
  final String? ver;

  /// A conta escolhida em "A pagar", para o formulário de pagamento já abrir
  /// com o nome e o valor que falta.
  final String? contaParaPagar;
  final PreviaImportacaoDespesas? previaImportacao;
  final String? previaToken;
  final String? avisoConfirmacao;
  final String? formularioAviso;
  final Map<String, String> valoresForm;

  const DadosTelaDespesas({
    required this.hoje,
    required this.dados,
    required this.mesSelecionado,
    required this.anoSelecionado,
    this.ver,
    this.contaParaPagar,
    this.previaImportacao,
    this.previaToken,
    this.avisoConfirmacao,
    this.formularioAviso,
    this.valoresForm = const {},
  });

  /// O que foi digitado no [formulario] quando o sistema pediu para conferir.
  Map<String, String> digitado(String formulario) =>
      formularioAviso == formulario ? valoresForm : const {};

  /// A parte aberta. Quando há algo esperando resposta (um arquivo para
  /// conferir, um valor para confirmar), abre onde ele está.
  String get parte {
    if (previaImportacao != null) {
      return 'planilha';
    }
    return switch (formularioAviso) {
      'dar-baixa' => 'pagar',
      'lancar-conta' || 'lancar-pagamento' => 'mes',
      _ =>
        partesDasDespesas.any((p) => p.codigo == ver)
            ? ver!
            : dados.contas.isEmpty
            ? 'contas'
            : 'pagar',
    };
  }

  String link(String parte, {Map<String, String?> mais = const {}}) =>
      linkDaAba(
        'despesas',
        parametros: {
          'ver': parte,
          'mes': mesSelecionado.iso,
          'ano': '$anoSelecionado',
          ...mais,
        },
      );
}

/// **Despesas** (`/?aba=despesas`): contas, pagamentos e cheques, uma parte
/// de cada vez.
void renderizarAbaDespesas(StringBuffer buffer, DadosTelaDespesas tela) {
  final parte = tela.parte;
  escreverAbas(
    buffer,
    rotulo: 'Partes das despesas',
    abas: [
      for (final p in partesDasDespesas)
        (href: tela.link(p.codigo), texto: p.texto, atual: p.codigo == parte),
    ],
  );
  buffer.writeln('<div class="cc-stack">');
  if (tela.dados.vazio && tela.previaImportacao == null) {
    escreverVazio(
      buffer,
      titulo: 'Ainda está vazio',
      textoHtml:
          'Cadastre a primeira conta em <a href="${tela.link('contas')}">Cadastro '
          'de contas</a>, ou traga o que já existe na sua '
          '<a href="${tela.link('planilha')}">planilha</a>.',
    );
  }
  final aviso = tela.avisoConfirmacao;
  if (aviso != null && aviso.isNotEmpty) {
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo: 'Confira antes de salvar',
      detalheHtml:
          '${esc(aviso)} Se estiver certo, marque "Conferi, pode salvar" e envie de novo.',
    );
  }
  switch (parte) {
    case 'mes':
      _doMes(buffer, tela);
    case 'ano':
      _doAno(buffer, tela);
    case 'contas':
      _cadastro(buffer, tela);
    case 'planilha':
      _planilha(buffer, tela);
      _conferir(buffer, tela);
    default:
      if (!tela.dados.vazio) {
        _aVencer(buffer, tela);
        _cheques(buffer, tela);
        _pontosParaConferir(buffer, tela);
      }
  }
  buffer.writeln('</div>');
}

void _abrirSecao(
  StringBuffer buffer,
  String id,
  String titulo, {
  String apoioHtml = '',
  String classe = '',
}) {
  buffer.writeln(
    '<section id="$id" aria-labelledby="titulo-$id"${classe.isEmpty ? '' : ' class="$classe"'}>'
    '<div class="cc-table-header"><h2 id="titulo-$id">${esc(titulo)}</h2>'
    '${apoioHtml.isEmpty ? '' : '<p>$apoioHtml</p>'}</div>',
  );
}

// ------------------------------------------------------------------ A pagar

/// Contas mostradas de uma vez em A pagar. Quem deixou anos sem marcar o
/// pagamento ainda abre a tela depressa.
const int _maximoAPagar = 100;

void _aVencer(StringBuffer buffer, DadosTelaDespesas tela) {
  final lista = vencimentos(tela.dados, tela.hoje);
  final atrasadas = lista.where((v) => v.atrasada).length;
  _abrirSecao(
    buffer,
    'sec-vencimentos',
    lista.isEmpty
        ? 'Contas a vencer'
        : atrasadas == 0
        ? '${lista.length} ${plural(lista.length, 'conta vence', 'contas vencem')} nos próximos 7 dias'
        : '${formatarNumeroBr(atrasadas)} ${plural(atrasadas, 'conta atrasada', 'contas atrasadas')}'
              '${lista.length > atrasadas ? ' e ${lista.length - atrasadas} para os próximos 7 dias' : ''}',
  );
  if (lista.isEmpty) {
    buffer.writeln(
      '<p>Nada atrasado e nada vencendo nos próximos 7 dias.</p></section>',
    );
    return;
  }
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela"><thead><tr>'
    '<th>Conta</th><th>Vence</th><th class="cc-num">Falta pagar</th>'
    '<th class="cc-no-print"><span class="cc-so-leitor">Pagar</span></th>'
    '</tr></thead><tbody>',
  );
  for (final v in lista.take(_maximoAPagar)) {
    final conta = v.situacao.conta;
    final d = v.diasParaVencer;
    final quando = d < 0
        ? etiqueta(
            'atrasada ${formatarNumeroBr(-d)} ${plural(-d, 'dia', 'dias')}',
            Tom.erro,
          )
        : d == 0
        ? etiqueta('vence hoje', Tom.pendente)
        : 'em $d ${plural(d, 'dia', 'dias')}';
    final pagar = tela.link(
      'mes',
      mais: {'mes': conta.mes.iso, 'pagar': conta.conta},
    );
    buffer.writeln(
      '<tr><td><strong>${esc(conta.conta)}</strong><small>${esc(conta.mes.curto)}</small></td>'
      '<td>${dataBr(conta.vencimento!)} $quando</td>'
      '<td class="cc-num">${esc(reais(v.situacao.falta))}</td>'
      '<td class="cc-no-print"><a href="$pagar#sec-lancar-pagamento">Lançar pagamento</a></td></tr>',
    );
  }
  final total = lista.fold(0.0, (s, v) => s + v.situacao.falta);
  buffer.writeln(
    '</tbody><tfoot><tr><td colspan="2">Total</td>'
    '<td class="cc-num">${esc(reais(total))}</td><td class="cc-no-print"></td></tr></tfoot>'
    '</table></div>',
  );
  if (lista.length > _maximoAPagar) {
    buffer.writeln(
      '<p class="cc-abaixo">Estas são as $_maximoAPagar mais antigas. O total conta todas, '
      'e as outras aparecem conforme você paga estas ou em Contas do mês.</p>',
    );
  }
  buffer.writeln('</section>');
}

void _cheques(StringBuffer buffer, DadosTelaDespesas tela) {
  final cheques = chequesAguardando(tela.dados, tela.hoje);
  _abrirSecao(
    buffer,
    'sec-cheques',
    cheques.isEmpty
        ? 'Cheques'
        : '${cheques.length} ${plural(cheques.length, 'cheque ainda não caiu', 'cheques ainda não caíram')}',
    apoioHtml: cheques.any((c) => c.muitoTempo)
        ? 'Os que passam de $diasChequeMuitoTempo dias merecem uma olhada no extrato: podem já ter caído ou ter se perdido.'
        : '',
  );
  if (cheques.isEmpty) {
    buffer.writeln(
      '<p>Nenhum cheque esperando: todos já caíram.</p></section>',
    );
    return;
  }
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela"><thead><tr>'
    '<th>Cheque</th><th>Entregue</th><th>Quem recebeu</th>'
    '<th class="cc-num">Valor</th><th class="cc-no-print">Quando cair</th>'
    '</tr></thead><tbody>',
  );
  final digitado = tela.digitado('dar-baixa');
  for (final c in cheques) {
    final p = c.pagamento;
    final assinatura = assinaturaDoCheque(p);
    final conferindo = digitado['assinatura'] == assinatura;
    final dias = c.dias;
    final tempo = dias == null
        ? ''
        : c.muitoTempo
        ? ' ${etiqueta('$dias dias', Tom.erro)}'
        : c.atencao
        ? ' ${etiqueta('$dias dias', Tom.pendente)}'
        : ' <span class="cc-subtext">$dias ${plural(dias, 'dia', 'dias')}</span>';
    buffer.writeln('''
<tr><td><strong>${esc(p.numeroCheque)}</strong><small>${esc(p.conta)}</small></td>
<td>${p.data == null ? 'Sem data' : dataBr(p.data!)}$tempo</td>
<td>${esc(p.quemRecebeu)}</td>
<td class="cc-num">${esc(reais(p.valor))}</td>
<td class="cc-no-print"><details class="cc-na-linha"${conferindo ? ' open' : ''}>
<summary aria-label="Dar baixa no cheque ${esc(p.numeroCheque)}">Dar baixa</summary>
<form method="post" action="/acao/despesas/dar-baixa">
  <input type="hidden" name="assinatura" value="${esc(assinatura)}">
  <label class="cc-field"><span class="cc-label">Caiu no dia</span>
  <input class="cc-input" type="date" name="dia_desconto" value="${esc(_iso(digitado, 'dia_desconto', conferindo) ?? dataIso(tela.hoje))}" required></label>
  <label class="cc-field"><span class="cc-label">Valor no extrato (se for outro)</span>
  <input class="cc-input" type="text" inputmode="decimal" name="valor_extrato" value="${conferindo ? esc(digitado['valor_extrato']) : ''}"></label>
  ${caixaConferi(mostrar: conferindo, texto: 'Conferi, pode salvar')}
  <button type="submit" class="cc-btn cc-btn--principal cc-btn-sm">Dar baixa</button>
</form></details></td></tr>''');
  }
  final total = cheques.fold(0.0, (s, c) => s + c.pagamento.valor);
  buffer.writeln(
    '</tbody><tfoot><tr><td colspan="3">Total</td>'
    '<td class="cc-num">${esc(reais(total))}</td><td class="cc-no-print"></td></tr></tfoot>'
    '</table></div></section>',
  );
}

/// A data digitada, no formato que o campo de data do navegador entende.
String? _iso(Map<String, String> digitado, String campo, [bool usar = true]) {
  final data = usar ? lerDataBr(digitado[campo]) : null;
  return data == null ? null : dataIso(data);
}

void _pontosParaConferir(StringBuffer buffer, DadosTelaDespesas tela) {
  final total = conferirDespesas(tela.dados, tela.hoje).length;
  if (total == 0) {
    return;
  }
  buffer.writeln(
    '<p class="cc-no-print"><a href="${tela.link('planilha')}#sec-conferir">'
    '$total ${plural(total, 'lançamento para conferir', 'lançamentos para conferir')}</a>: '
    'cheque repetido, conta fora do cadastro, data faltando.</p>',
  );
}

// ------------------------------------------------------------ Contas do mês

void _doMes(StringBuffer buffer, DadosTelaDespesas tela) {
  final mes = tela.mesSelecionado;
  final ativas = tela.dados.contas.where((c) => c.emUso).toList()
    ..sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));
  buffer.writeln('''
<form method="get" action="/" class="cc-filtros cc-no-print">
  <input type="hidden" name="aba" value="despesas">
  <input type="hidden" name="ver" value="mes">
  <div class="cc-field">
    <label class="cc-label" for="desp_mes_filtro">Mês</label>
    <input id="desp_mes_filtro" class="cc-input" type="month" name="mes" value="${mes.iso}">
  </div>
  <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
</form>''');
  _tabelaDoMes(buffer, tela);
  if (ativas.isEmpty) {
    escreverVazio(
      buffer,
      titulo: 'Cadastre uma conta para começar a lançar',
      acaoHtml:
          '<a class="cc-btn cc-btn--principal" href="${tela.link('contas')}">Cadastrar conta</a>',
    );
    return;
  }
  buffer.writeln('<div class="cc-grid-2 cc-no-print">');
  _formularioPagamento(buffer, tela, ativas);
  _formularioConta(buffer, tela, ativas);
  buffer.writeln('</div>');
}

void _tabelaDoMes(StringBuffer buffer, DadosTelaDespesas tela) {
  final mes = tela.mesSelecionado;
  final contas = despesasDoMes(tela.dados, mes, tela.hoje);
  _abrirSecao(buffer, 'sec-contas-do-mes', 'Contas de ${mes.porExtenso}');
  if (contas.isEmpty) {
    buffer.writeln('<p>Nenhuma conta lançada neste mês.</p></section>');
    return;
  }
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela"><thead><tr>'
    '<th>Conta</th><th>Vence</th><th class="cc-num">Valor</th>'
    '<th class="cc-num">Pago</th><th class="cc-num">Falta</th>'
    '</tr></thead><tbody>',
  );
  for (final s in contas) {
    final situacao = switch (s.estado) {
      EstadoConta.vencida => ' ${etiqueta(s.estado.texto, Tom.erro)}',
      EstadoConta.pagaAMais => ' ${etiqueta(s.estado.texto, Tom.pendente)}',
      EstadoConta.paga || EstadoConta.parcial || EstadoConta.aberta => '',
    };
    final vence = s.conta.vencimento;
    buffer.writeln(
      '<tr><td><strong>${esc(s.conta.conta)}</strong>$situacao'
      '<small>${esc(s.tipo?.texto ?? 'Fora do cadastro')}</small></td>'
      '<td>${vence == null ? '' : dataBr(vence)}</td>'
      '<td class="cc-num">${esc(reais(s.conta.valor))}</td>'
      '<td class="cc-num">${esc(reais(s.pago))}</td>'
      '<td class="cc-num">${s.falta == 0 ? '' : esc(reais(s.falta))}</td></tr>',
    );
  }
  double soma(double Function(SituacaoConta) f) =>
      contas.fold(0.0, (total, s) => total + f(s));
  buffer.writeln(
    '</tbody><tfoot><tr><td colspan="2">Total</td>'
    '<td class="cc-num">${esc(reais(soma((s) => s.conta.valor)))}</td>'
    '<td class="cc-num">${esc(reais(soma((s) => s.pago)))}</td>'
    '<td class="cc-num">${esc(reais(soma((s) => s.falta)))}</td></tr></tfoot></table></div>',
  );
  final cheques = [
    for (final s in contas)
      for (final p in tela.dados.pagamentosDe(s.conta))
        if (p.chequeAguardando) p.valor,
  ];
  if (cheques.isNotEmpty) {
    buffer.writeln(
      '<p class="cc-subtext cc-abaixo">Do que está pago, '
      '${esc(reais(cheques.fold(0.0, (a, b) => a + b)))} são cheques que ainda não caíram.</p>',
    );
  }
  buffer.writeln('</section>');
}

void _campoConta(
  StringBuffer buffer,
  String id,
  List<ContaDespesa> ativas,
  String? escolhida,
) {
  buffer.writeln(
    '<div class="cc-field"><label class="cc-label" for="$id">Conta</label>'
    '<select id="$id" class="cc-select" name="conta" required>',
  );
  escreverOpcoes(
    buffer,
    ativas,
    valor: (c) => c.nome,
    texto: (c) => c.nome,
    escolhida: escolhida,
  );
  buffer.writeln('</select></div>');
}

void _formularioConta(
  StringBuffer buffer,
  DadosTelaDespesas tela,
  List<ContaDespesa> ativas,
) {
  final v = tela.digitado('lancar-conta');
  buffer.writeln('''
<section id="sec-lancar-conta" class="cc-ficha">
  <h2 class="cc-section-title">Lançar conta do mês</h2>
  <form method="post" action="/acao/despesas/lancar-conta" data-rascunho>''');
  _campoConta(buffer, 'lc_conta', ativas, v['conta']);
  buffer.writeln('''
    <div class="cc-form-grid cc-form-grid--curto">
      <div class="cc-field">
        <label class="cc-label" for="lc_mes">Mês da conta</label>
        <input id="lc_mes" class="cc-input" type="month" name="mes" value="${esc(v['mes'] ?? tela.mesSelecionado.iso)}" required>
      </div>
      <div class="cc-field">
        <label class="cc-label" for="lc_valor">Valor (R\$)</label>
        <input id="lc_valor" class="cc-input" type="text" name="valor" inputmode="decimal" value="${esc(v['valor'])}" placeholder="Ex.: 1.250,00" required>
      </div>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="lc_venc">Vence em (opcional)</label>
      <input id="lc_venc" class="cc-input" type="date" name="vencimento" value="${esc(_iso(v, 'vencimento'))}">
    </div>
    <div class="cc-field">
      <label class="cc-label" for="lc_obs">Observação (opcional)</label>
      <input id="lc_obs" class="cc-input" type="text" name="observacao" maxlength="255" value="${esc(v['observacao'])}">
    </div>
    ${caixaConferi(mostrar: v.isNotEmpty, texto: 'Conferi, pode salvar')}
    <button type="submit" class="cc-btn cc-btn--secundario">Salvar conta do mês</button>
  </form>
</section>''');
}

void _formularioPagamento(
  StringBuffer buffer,
  DadosTelaDespesas tela,
  List<ContaDespesa> ativas,
) {
  final digitado = tela.digitado('lancar-pagamento');
  final escolhida = tela.contaParaPagar;
  final aberta = escolhida == null
      ? null
      : tela.dados.contaDoMes(escolhida, tela.mesSelecionado);
  final v = digitado.isNotEmpty || aberta == null
      ? digitado
      : {
          'conta': tela.dados.conta(aberta.conta)?.nome ?? aberta.conta,
          'valor': formatarNumeroBr(
            situacaoDaConta(tela.dados, aberta, tela.hoje).falta,
          ),
        };
  buffer.writeln(
    '''
<section id="sec-lancar-pagamento" class="cc-ficha">
  <h2 class="cc-section-title">Lançar pagamento ou cheque</h2>
  <form method="post" action="/acao/despesas/lancar-pagamento" id="form_lancar_pagamento" data-rascunho>''',
  );
  _campoConta(buffer, 'lp_conta', ativas, v['conta']);
  buffer.writeln('''
    <div class="cc-field">
      <label class="cc-label" for="lp_forma">Como pagou</label>
      <select id="lp_forma" class="cc-select" name="forma" required>''');
  escreverOpcoes(
    buffer,
    FormaPagamento.values,
    valor: (f) => f.texto,
    texto: (f) => f.texto,
    escolhida: v['forma'],
  );
  buffer.writeln('''
      </select>
    </div>
    <div class="cc-form-grid cc-form-grid--curto">
      <div class="cc-field" data-so-cheque>
        <label class="cc-label" for="lp_num_cheque">Número do cheque</label>
        <input id="lp_num_cheque" class="cc-input" type="text" name="numero_cheque" maxlength="20" value="${esc(v['numero_cheque'])}" placeholder="Ex.: 000123">
      </div>
      <div class="cc-field" data-so-cheque>
        <label class="cc-label" for="lp_quem">Quem recebeu o cheque</label>
        <input id="lp_quem" class="cc-input" type="text" name="quem_recebeu" maxlength="120" value="${esc(v['quem_recebeu'])}">
      </div>
    </div>
    <div class="cc-form-grid cc-form-grid--curto">
      <div class="cc-field">
        <label class="cc-label" for="lp_valor">Valor pago (R\$)</label>
        <input id="lp_valor" class="cc-input" type="text" name="valor" inputmode="decimal" value="${esc(v['valor'])}" placeholder="Ex.: 500,00" required>
      </div>
      <div class="cc-field">
        <label class="cc-label" for="lp_data">Dia em que pagou</label>
        <input id="lp_data" class="cc-input" type="date" name="data" value="${esc(_iso(v, 'data') ?? dataIso(tela.hoje))}" required>
      </div>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="lp_mes">Conta de qual mês</label>
      <input id="lp_mes" class="cc-input" type="month" name="mes" value="${esc(v['mes'] ?? tela.mesSelecionado.iso)}">
    </div>
    <div class="cc-field">
      <label class="cc-label" for="lp_obs">Observação (opcional)</label>
      <input id="lp_obs" class="cc-input" type="text" name="observacao" maxlength="255" value="${esc(v['observacao'])}">
    </div>
    ${caixaConferi(mostrar: digitado.isNotEmpty, texto: 'Conferi, pode salvar')}
    <button type="submit" class="cc-btn cc-btn--principal">Registrar pagamento</button>
  </form>
</section>''');
}

// --------------------------------------------------------------------- Ano

void _doAno(StringBuffer buffer, DadosTelaDespesas tela) {
  final ano = tela.anoSelecionado;
  final comp = comparativoDoAno(tela.dados, ano);
  final usados = [
    for (var i = 0; i < 12; i++)
      if (comp.total.meses[i] > 0) i,
  ];
  buffer.writeln('''
<form method="get" action="/" class="cc-filtros cc-no-print">
  <input type="hidden" name="aba" value="despesas">
  <input type="hidden" name="ver" value="ano">
  <div class="cc-field">
    <label class="cc-label" for="desp_ano_filtro">Ano</label>
    <input id="desp_ano_filtro" class="cc-input" type="number" name="ano" min="1900" max="2999" value="$ano">
  </div>
  <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
</form>''');
  _abrirSecao(
    buffer,
    'sec-ano',
    usados.isEmpty
        ? 'Nada saiu do banco em $ano'
        : 'Em $ano saíram ${reais(comp.total.total)}',
    apoioHtml:
        'Cada pagamento conta no mês em que o dinheiro saiu do banco; o cheque, no mês em que caiu.'
        '${comp.chequesSemDesconto > 0 ? ' Fora da conta: ${esc(reais(comp.chequesSemDesconto))} em cheques que ainda não caíram.' : ''}',
  );
  if (usados.isNotEmpty) {
    _tabelaDoAno(buffer, 'Conta', comp.porConta, comp.total, usados, ano);
    buffer.writeln('</section>');
    _abrirSecao(buffer, 'sec-ano-tipo', 'Fixas e variáveis');
    _tabelaDoAno(buffer, 'Tipo', comp.porTipo, comp.total, usados, ano);
  }
  buffer.writeln('</section>');
}

void _tabelaDoAno(
  StringBuffer buffer,
  String rotulo,
  List<LinhaComparativo> linhas,
  LinhaComparativo total,
  List<int> usados,
  int ano,
) {
  // Sem os centavos: num ano inteiro eles só atrapalham a leitura.
  String valor(double v) =>
      v == 0 ? '' : formatarNumeroBr(v.roundToDouble(), maximoCasas: 0);
  String linha(LinhaComparativo l, String abrir, String fechar) => [
    '<tr><$abrir>${esc(l.nome)}</$fechar>',
    for (final i in usados) '<td class="cc-num">${valor(l.meses[i])}</td>',
    '<td class="cc-num"><strong>${valor(l.total)}</strong></td></tr>',
  ].join();
  buffer
    ..write(
      '<div class="cc-table-scroll"><table class="cc-tabela"><thead><tr><th>$rotulo</th>',
    )
    ..writeAll([
      for (final i in usados)
        '<th class="cc-num">${esc(mesCurto(ano, i + 1).substring(0, 3))}</th>',
    ])
    ..writeln('<th class="cc-num">Total</th></tr></thead><tbody>');
  for (final l in linhas.where((l) => l.total > 0)) {
    buffer.writeln(linha(l, 'td', 'td'));
  }
  buffer.writeln(
    '</tbody><tfoot>${linha(total, 'td', 'td')}</tfoot></table></div>',
  );
}

// ------------------------------------------------------ Cadastro de contas

void _cadastro(StringBuffer buffer, DadosTelaDespesas tela) {
  final contas = [...tela.dados.contas]
    ..sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));
  final emUso = contas.where((c) => c.emUso).toList();
  final paradas = contas.where((c) => !c.emUso).toList();
  buffer.writeln('<div class="cc-grid-2 cc-grid-lista"><div class="cc-stack">');
  if (emUso.isNotEmpty) {
    buffer.writeln(
      '<section aria-label="Contas em uso"><div class="cc-table-scroll"><table class="cc-tabela">'
      '<thead><tr><th>Conta</th><th>Tipo</th><th class="cc-no-print">'
      '<span class="cc-so-leitor">Tirar de uso</span></th></tr></thead><tbody>',
    );
    for (final c in emUso) {
      _linhaDoCadastro(buffer, c);
    }
    buffer.writeln('</tbody></table></div></section>');
  } else {
    escreverVazio(buffer, titulo: 'Nenhuma conta em uso');
  }
  if (paradas.isNotEmpty) {
    buffer.writeln(
      '<details class="cc-abrir"><summary>${paradas.length} fora de uso</summary>'
      '<div class="cc-table-scroll"><table class="cc-tabela"><tbody>',
    );
    for (final c in paradas) {
      _linhaDoCadastro(buffer, c);
    }
    buffer.writeln('</tbody></table></div></details>');
  }
  buffer.writeln('''
</div>
<section class="cc-ficha cc-no-print" id="sec-cadastrar-conta">
  <h2 class="cc-section-title">Cadastrar conta</h2>
  <p class="cc-section-subtitle">Uma por tipo de gasto, e não uma por loja ou pessoa.</p>
  <form method="post" action="/acao/despesas/cadastrar-conta" data-rascunho>
    <div class="cc-field">
      <label class="cc-label" for="desp_cad_nome">Nome da conta</label>
      <input id="desp_cad_nome" class="cc-input" type="text" name="nome" maxlength="80" placeholder="Ex.: Energia, Combustível" required>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="desp_cad_tipo">Tipo</label>
      <select id="desp_cad_tipo" class="cc-select" name="tipo">''');
  escreverOpcoes(
    buffer,
    TipoConta.values,
    valor: (t) => t.texto,
    texto: (t) => switch (t) {
      TipoConta.fixa => 'Fixa (vem todo mês)',
      TipoConta.variavel => 'Variável',
    },
    escolhida: TipoConta.variavel.texto,
  );
  buffer.writeln('''
      </select>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="desp_cad_obs">Observação (opcional)</label>
      <input id="desp_cad_obs" class="cc-input" type="text" name="observacao" maxlength="255">
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Cadastrar conta</button>
  </form>
</section></div>''');
}

void _linhaDoCadastro(StringBuffer buffer, ContaDespesa c) {
  buffer.writeln(
    '<tr><td><strong>${esc(c.nome)}</strong>'
    '${c.observacao.isEmpty ? '' : '<small>${esc(c.observacao)}</small>'}</td>'
    '<td>${esc(c.tipo.texto)}</td><td class="cc-no-print">'
    '<form method="post" action="/acao/despesas/alternar-conta">'
    '<input type="hidden" name="nome" value="${esc(c.nome)}">'
    '<input type="hidden" name="em_uso" value="${c.emUso ? '0' : '1'}">'
    '<button type="submit" class="cc-btn cc-btn--texto cc-btn-sm">${c.emUso ? 'Tirar de uso' : 'Voltar a usar'}</button>'
    '</form></td></tr>',
  );
}

// ---------------------------------------------------------------- Planilha

void _planilha(StringBuffer buffer, DadosTelaDespesas tela) {
  final previa = tela.previaImportacao;
  if (previa != null && tela.previaToken != null) {
    _previa(buffer, previa, tela.previaToken!);
    return;
  }
  buffer.writeln('''
<div class="cc-grid-2">
<section id="sec-importar" class="cc-ficha cc-no-print">
  <h2 class="cc-section-title">Trazer da planilha</h2>
  <p class="cc-section-subtitle">Baixe do Google Planilhas as abas "Cadastro de contas", "Contas do mês" e "Pagamentos" em .csv e escolha os arquivos aqui. Nada é gravado antes de você conferir.</p>
  <form method="post" action="/acao/despesas/importar-previa" enctype="multipart/form-data">
    <div class="cc-field">
      <label class="cc-label" for="desp_csv_arquivos">Arquivos .csv (até 2 MB)</label>
      <input id="desp_csv_arquivos" class="cc-input" type="file" name="arquivos" accept=".csv,text/csv" multiple required>
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Conferir os arquivos</button>
  </form>
</section>
<section id="sec-levar" class="cc-no-print" aria-labelledby="titulo-levar">
  <div class="cc-table-header"><h2 id="titulo-levar">Levar para a planilha</h2></div>
  <ul class="cc-lista">
    <li><a href="/exportar/despesas/contas_do_mes.csv">Baixar as contas do mês</a></li>
    <li><a href="/exportar/despesas/pagamentos.csv">Baixar os pagamentos</a></li>
    <li><a href="/exportar/despesas/cadastro_de_contas.csv">Baixar o cadastro de contas</a></li>
  </ul>
</section>
</div>''');
}

void _previa(
  StringBuffer buffer,
  PreviaImportacaoDespesas previa,
  String token,
) {
  buffer.writeln(
    '''
<section id="sec-importar" class="cc-ficha">
  <h2 class="cc-section-title">Confira o que vai mudar</h2>
  <p class="cc-section-subtitle">Nada foi gravado ainda.</p>
  <div class="cc-table-scroll"><table class="cc-tabela">
    <thead><tr><th>Aba</th><th class="cc-num">Hoje</th><th class="cc-num">No arquivo</th>
    <th class="cc-num">Novos</th><th class="cc-num">Alterados</th></tr></thead><tbody>''',
  );
  for (final r in previa.resumos) {
    buffer.writeln(
      '<tr><td>${esc(r.aba.titulo)}</td>'
      '<td class="cc-num">${r.atuais}</td><td class="cc-num">${r.naPlanilha}</td>'
      '<td class="cc-num">${r.novos}</td><td class="cc-num">${r.alterados}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
  if (previa.abasMantidas.isNotEmpty) {
    buffer.writeln(
      '<p class="cc-subtext cc-abaixo">Fica como está: ${esc(previa.abasMantidas.join(', '))}.</p>',
    );
  }
  for (final r in previa.resumos.where((x) => x.avisos.isNotEmpty)) {
    final total = r.avisos.length;
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo:
          '${r.aba.titulo}: $total ${plural(total, 'linha com aviso', 'linhas com aviso')}',
      detalheHtml: [
        for (final a in r.avisos.take(15)) esc(a),
        if (total > 15) 'E mais ${total - 15}.',
      ].join('<br>'),
    );
  }
  buffer.writeln('''
  <div class="cc-actions-row cc-abaixo">
    <form method="post" action="/acao/despesas/importar-confirmar">
      <input type="hidden" name="token" value="${esc(token)}">
      <button type="submit" class="cc-btn cc-btn--principal">Confirmar e trazer planilha</button>
    </form>
    <a class="cc-btn cc-btn--secundario" href="${linkDaAba('despesas', parametros: const {'ver': 'planilha'})}">Cancelar</a>
  </div>
</section>''');
}

void _conferir(StringBuffer buffer, DadosTelaDespesas tela) {
  final dados = tela.dados;
  if (dados.vazio) {
    return;
  }
  final problemas = conferirDespesas(dados, tela.hoje);
  _abrirSecao(buffer, 'sec-conferir', 'O que conferir nos lançamentos');
  if (problemas.isEmpty) {
    buffer.writeln(
      '<p>Nada de errado nas contas e nos pagamentos.</p></section>',
    );
    return;
  }
  for (final tipo in TipoProblemaDespesa.values) {
    final lista = problemas.where((p) => p.tipo == tipo).toList();
    if (lista.isEmpty) {
      continue;
    }
    buffer.writeln(
      '<details class="cc-abrir"><summary>${esc(tipo.titulo)} (${lista.length})</summary>'
      '<ul class="cc-lista">',
    );
    for (final p in lista) {
      buffer.writeln('<li>${esc(p.texto)}</li>');
    }
    buffer.writeln('</ul></details>');
  }
  buffer.writeln('</section>');
}
