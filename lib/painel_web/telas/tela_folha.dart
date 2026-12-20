import 'dart:convert';

import 'package:caderno_fazenda/folha/consultas_folha.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_folha.dart';

const _htmlEsc = HtmlEscape();
String _esc(Object? valor) => _htmlEsc.convert(valor?.toString() ?? '');

/// Em que pé está a folha para quem abriu a aba.
enum EstadoTelaFolha {
  /// Painel no computador, sem login: a folha fica no terminal.
  soOnline,

  /// Logado, mas não é o dono (ou o servidor não sabe quem é o dono).
  soDono,

  /// O servidor não tem o banco da folha.
  desligada,

  /// É o dono, mas precisa digitar a senha de novo.
  fechada,

  /// É o dono e digitou a senha há pouco.
  aberta,
}

/// Dados da aba **Folha**.
class DadosTelaFolha {
  final EstadoTelaFolha estado;
  final String? motivoDesligada;
  final String? dono;
  final DadosFolha? dados;
  final String origem;
  final String? mesPedido;
  final String? anoPedido;
  final String? funcionarioPedido;
  final PreviaFolha? previa;
  final String? previaToken;

  const DadosTelaFolha({
    required this.estado,
    this.motivoDesligada,
    this.dono,
    this.dados,
    this.origem = '',
    this.mesPedido,
    this.anoPedido,
    this.funcionarioPedido,
    this.previa,
    this.previaToken,
  });
}

/// Renderiza a aba **Folha de pagamento** (só o dono).
void renderizarAbaFolha(StringBuffer buffer, DadosTelaFolha tela) {
  switch (tela.estado) {
    case EstadoTelaFolha.soOnline:
      _aviso(
        buffer,
        'A folha não abre no painel do computador',
        'Sem login, qualquer pessoa no computador veria os salários. Use o '
            'painel online (só o dono, com senha) ou o Caderno no terminal.',
      );
    case EstadoTelaFolha.soDono:
      final dono = tela.dono?.trim() ?? '';
      _aviso(
        buffer,
        'Só o dono vê a folha',
        dono.isEmpty
            ? 'O servidor ainda não sabe quem é o dono: coloque '
                  'SYSTEMAGRO_DONO no .env do servidor.'
            : 'A folha tem salários e fica só com $dono.',
      );
    case EstadoTelaFolha.desligada:
      _aviso(
        buffer,
        'A folha não está ligada neste servidor',
        tela.motivoDesligada ??
            'Falta o banco da folha: rode banco/folha.sql e preencha '
                'DB_FOLHA_USER e DB_FOLHA_PASSWORD no .env do servidor.',
      );
    case EstadoTelaFolha.fechada:
      _formularioAbrir(buffer);
    case EstadoTelaFolha.aberta:
      _folhaAberta(buffer, tela);
  }
}

void _aviso(StringBuffer buffer, String titulo, String texto) {
  buffer.writeln('<section class="cc-tile" style="max-width:44rem;">');
  buffer.writeln('<h2 class="cc-section-title">${_esc(titulo)}</h2>');
  buffer.writeln('<p class="cc-section-subtitle">${_esc(texto)}</p>');
  buffer.writeln('</section>');
}

void _formularioAbrir(StringBuffer buffer) {
  buffer.writeln('''
<section class="cc-tile" style="max-width:32rem;" id="sec-abrir-folha">
  <h2 class="cc-section-title">Digite sua senha de novo</h2>
  <p class="cc-section-subtitle">A folha tem salários. Ela abre por 10 minutos
  e fecha sozinha se ficar parada.</p>
  <form method="post" action="/acao/folha/abrir">
    <div class="cc-field">
      <label class="cds--label" for="folha_senha">Sua senha</label>
      <input id="folha_senha" class="cc-input" type="password" name="senha"
        autocomplete="current-password" required autofocus>
    </div>
    <button type="submit" class="cds--btn cds--btn--primary cc-btn">Abrir a folha</button>
  </form>
</section>''');
}

void _folhaAberta(StringBuffer buffer, DadosTelaFolha tela) {
  final dados = tela.dados ?? DadosFolha();
  buffer.writeln(
    '<section class="cc-tile cc-no-print" style="display:flex;flex-wrap:wrap;'
    'gap:0.75rem;align-items:center;justify-content:space-between">',
  );
  buffer.writeln(
    '<p class="cc-subtext" style="margin:0">Folha aberta. Fecha sozinha 10 '
    'minutos depois do último clique. Não mande estes dados a ninguém. '
    'Guardada em: ${_esc(tela.origem)}.</p>',
  );
  buffer.writeln(
    '<form method="post" action="/acao/folha/fechar" style="margin:0">'
    '<button type="submit" class="cds--btn cds--btn--secondary cc-btn-sm">'
    'Fechar a folha</button></form>',
  );
  buffer.writeln('</section>');

  if (tela.previa != null) {
    _previa(buffer, tela.previa!, tela.previaToken!);
  }

  if (dados.lancamentos.isEmpty) {
    _aviso(
      buffer,
      'A folha ainda está vazia',
      'Traga a aba "Folha 2026" da planilha (arquivo .csv) no fim da página.',
    );
    _importar(buffer);
    return;
  }

  final meses = dados.meses;
  final mesPedido = Competencia.ler(tela.mesPedido ?? '');
  final mes = mesPedido != null && meses.contains(mesPedido)
      ? mesPedido
      : meses.last;
  final anos = {
    for (final l in dados.lancamentos) l.mes.ano,
    for (final o in dados.ocorrencias) o.mes.ano,
  }.toList()..sort();
  final anoPedido = int.tryParse(tela.anoPedido ?? '');
  final ano = anoPedido != null && anos.contains(anoPedido)
      ? anoPedido
      : mes.ano;

  _seletores(buffer, meses, mes, anos, ano);
  _resumoDoMes(buffer, resumoDoMes(dados, mes));
  _aPagar(buffer, dados, mes);
  _anoPorMes(buffer, dados, ano);
  _anoPorFuncionario(buffer, dados, ano);
  _historico(buffer, dados, ano, tela.funcionarioPedido, mes);
  _ocorrencias(buffer, dados, ano);
  _conferir(buffer, dados);
  _importar(buffer);
}

void _seletores(
  StringBuffer buffer,
  List<Competencia> meses,
  Competencia mes,
  List<int> anos,
  int ano,
) {
  buffer.writeln(
    '<section class="cc-tile cc-no-print"><form method="get" action="/" '
    'style="display:flex;flex-wrap:wrap;gap:1rem;align-items:flex-end">',
  );
  buffer.writeln('<input type="hidden" name="aba" value="folha">');
  buffer.writeln(
    '<div class="cc-field" style="margin:0"><label class="cds--label" for="folha_mes">Mês</label>'
    '<select id="folha_mes" class="cc-select" name="mes">',
  );
  for (final m in meses.reversed) {
    final sel = m == mes ? ' selected' : '';
    buffer.writeln('<option value="${m.iso}"$sel>${_esc(m.curto)}</option>');
  }
  buffer.writeln('</select></div>');
  buffer.writeln(
    '<div class="cc-field" style="margin:0"><label class="cds--label" for="folha_ano">Ano dos resumos</label>'
    '<select id="folha_ano" class="cc-select" name="ano">',
  );
  for (final a in anos.reversed) {
    final sel = a == ano ? ' selected' : '';
    buffer.writeln('<option value="$a"$sel>$a</option>');
  }
  buffer.writeln('</select></div>');
  buffer.writeln(
    '<button type="submit" class="cds--btn cds--btn--tertiary cc-btn-sm">Ver</button>',
  );
  buffer.writeln('</form></section>');
}

void _resumoDoMes(StringBuffer buffer, ResumoMesFolha r) {
  final titulo = primeiraMaiuscula(r.mes.porExtenso);
  buffer.writeln(
    '<section class="cc-kpi-grid" aria-label="Resumo de ${_esc(titulo)}">',
  );
  buffer.writeln(
    _kpi(
      'A pagar no fechamento',
      reais(r.aPagarNoFechamento),
      'Líquido dos holerites + rescisões.',
    ),
  );
  buffer.writeln(
    _kpi(
      'Pagar salários até',
      dataBr(r.pagarSalariosAte),
      '5º dia útil (feriado não é descontado: se cair num, pague antes).',
    ),
  );
  buffer.writeln(
    _kpi(
      'Vencimento INSS e FGTS',
      dataBr(r.vencimentoGuias),
      'Dia 20 do mês seguinte (antes, se cair no fim de semana).',
    ),
  );
  buffer.writeln(
    _kpi(
      'Custo total do mês',
      reais(r.custoTotal),
      'Bruto sem afastamento do INSS + FGTS + INSS da empresa.',
    ),
  );
  buffer.writeln('</section>');

  final linhas = <(String, String)>[
    ('Funcionários na folha', '${r.funcionarios}'),
    ('Proventos (bruto)', reais(r.proventos)),
    ('Adiantamentos já pagos', reais(r.adiantamentos)),
    ('Líquido dos holerites', reais(r.liquido)),
    ('Rescisões a pagar', reais(r.rescisoes)),
    ('INSS descontado dos funcionários', reais(r.inssDescontado)),
    if (r.guias != null) ...[
      ('Guia do INSS (total)', reais(r.guias!.guiaInss)),
      ('INSS da empresa', reais(r.inssEmpresa!)),
      ('FGTS do mês', reais(r.fgts)),
      if (r.guias!.fgtsRescisorio > 0)
        ('FGTS rescisório', reais(r.guias!.fgtsRescisorio)),
    ],
  ];
  buffer.writeln('<section class="cc-tile" id="sec-resumo-mes">');
  buffer.writeln('<h2 class="cc-section-title">Resumo de ${_esc(titulo)}</h2>');
  if (r.guias == null) {
    buffer.writeln(
      '<p class="cc-alert-explain" role="status">As guias de INSS e FGTS '
      'deste mês não vieram na planilha.</p>',
    );
  }
  buffer.writeln('<div class="cc-table-scroll">');
  buffer.writeln(
    '<table class="cds--data-table cds--data-table--compact"><tbody>',
  );
  for (final (rotulo, valor) in linhas) {
    buffer.writeln(
      '<tr><td>${_esc(rotulo)}</td><td class="cc-num">${_esc(valor)}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div></section>');
}

String _kpi(String rotulo, String valor, String ajuda) =>
    '<article class="cc-kpi"><p class="cc-kpi-label">${_esc(rotulo)}</p>'
    '<p class="cc-kpi-value cc-mono">${_esc(valor)}</p>'
    '<p class="cc-kpi-helper">${_esc(ajuda)}</p></article>';

List<LancamentoFolha> _ordenados(Iterable<LancamentoFolha> lista) =>
    lista.toList()..sort(
      (a, b) => normalizar(a.funcionario).compareTo(normalizar(b.funcionario)),
    );

void _tabela(
  StringBuffer buffer,
  List<String> cabecalho,
  List<List<String>> linhas, {
  Set<int> aDireita = const {},
  List<String>? total,
}) {
  buffer.writeln('<div class="cc-table-scroll">');
  buffer.write(
    '<table class="cds--data-table cds--data-table--compact"><thead><tr>',
  );
  for (var i = 0; i < cabecalho.length; i++) {
    final classe = aDireita.contains(i) ? ' class="cc-num"' : '';
    buffer.write('<th$classe>${_esc(cabecalho[i])}</th>');
  }
  buffer.writeln('</tr></thead><tbody>');
  for (final linha in [...linhas, ?total]) {
    final negrito = identical(linha, total) ? ' style="font-weight:600"' : '';
    buffer.write('<tr$negrito>');
    for (var i = 0; i < linha.length; i++) {
      final classe = aDireita.contains(i) ? ' class="cc-num"' : '';
      buffer.write('<td$classe>${_esc(linha[i])}</td>');
    }
    buffer.writeln('</tr>');
  }
  buffer.writeln('</tbody></table></div>');
}

void _aPagar(StringBuffer buffer, DadosFolha dados, Competencia mes) {
  final lista = _ordenados(dados.doMes(mes));
  buffer.writeln('<section class="cc-tile" id="sec-a-pagar">');
  buffer.writeln(
    '<h2 class="cc-section-title">Quanto pagar a cada um em ${_esc(mes.curto)}</h2>',
  );
  buffer.writeln(
    '<p class="cc-section-subtitle">Os adiantamentos já foram pagos e já '
    'estão descontados do líquido.</p>',
  );
  final total = lista.fold(0.0, (s, l) => s + l.aPagarNoFechamento);
  // "A pagar" logo depois do nome: no celular é a coluna que aparece sem
  // rolar a tabela.
  _tabela(
    buffer,
    ['Funcionário', 'A pagar', 'Líquido', 'Rescisão', 'Adiantamentos já pagos'],
    [
      for (final l in lista)
        [
          l.funcionario,
          reais(l.aPagarNoFechamento),
          reais(l.liquido),
          l.rescisao == 0 ? '-' : reais(l.rescisao),
          l.adiantamentos == 0 ? '-' : reais(l.adiantamentos),
        ],
    ],
    aDireita: {1, 2, 3, 4},
    total: ['Total', reais(centavos(total)), '', '', ''],
  );
  buffer.writeln('</section>');
}

void _anoPorMes(StringBuffer buffer, DadosFolha dados, int ano) {
  final resumos = resumoDoAno(dados, ano);
  buffer.writeln('<section class="cc-tile" id="sec-ano-mes">');
  buffer.writeln('<h2 class="cc-section-title">$ano mês a mês</h2>');
  if (resumos.isEmpty) {
    buffer.writeln('<p class="cc-subtext">Nenhum mês de $ano na folha.</p>');
    buffer.writeln('</section>');
    return;
  }
  _tabela(
    buffer,
    ['Mês', 'Pessoas', 'Bruto', 'Líquido', 'A pagar', 'Custo'],
    [
      for (final r in resumos)
        [
          r.mes.curto,
          '${r.funcionarios}',
          reais(r.proventos),
          reais(r.liquido),
          reais(r.aPagarNoFechamento),
          reais(r.custoTotal),
        ],
    ],
    aDireita: {1, 2, 3, 4, 5},
    total: [
      'Total',
      '',
      reais(centavos(resumos.fold(0.0, (s, r) => s + r.proventos))),
      reais(centavos(resumos.fold(0.0, (s, r) => s + r.liquido))),
      reais(centavos(resumos.fold(0.0, (s, r) => s + r.aPagarNoFechamento))),
      reais(centavos(resumos.fold(0.0, (s, r) => s + r.custoTotal))),
    ],
  );
  buffer.writeln('</section>');
}

void _anoPorFuncionario(StringBuffer buffer, DadosFolha dados, int ano) {
  final lista = resumoPorFuncionario(dados, ano);
  buffer.writeln('<section class="cc-tile" id="sec-ano-funcionario">');
  buffer.writeln('<h2 class="cc-section-title">$ano por funcionário</h2>');
  if (lista.isEmpty) {
    buffer.writeln('<p class="cc-subtext">Ninguém na folha em $ano.</p>');
    buffer.writeln('</section>');
    return;
  }
  _tabela(
    buffer,
    [
      'Funcionário',
      'Meses',
      'Bruto',
      'Total recebido',
      'Custo',
      'Dias de falta',
    ],
    [
      for (final r in lista)
        [
          r.funcionario,
          '${r.meses}',
          reais(r.proventos),
          reais(r.totalRecebido),
          reais(r.custo),
          r.diasFalta == 0 ? '-' : '${r.diasFalta}',
        ],
    ],
    aDireita: {1, 2, 3, 4, 5},
  );
  buffer.writeln('</section>');
}

void _historico(
  StringBuffer buffer,
  DadosFolha dados,
  int ano,
  String? pedido,
  Competencia mes,
) {
  final nomes = dados.funcionarios;
  // O nome não vai no endereço (fica no histórico do navegador e nos logs
  // do servidor): vai a posição dele na lista.
  final indice = int.tryParse(pedido ?? '');
  final escolhido = indice != null && indice >= 0 && indice < nomes.length
      ? nomes[indice]
      : null;
  buffer.writeln('<section class="cc-tile" id="sec-historico">');
  buffer.writeln(
    '<h2 class="cc-section-title">Histórico de um funcionário em $ano</h2>',
  );
  buffer.writeln(
    '<form method="get" action="/" class="cc-no-print" '
    'style="display:flex;flex-wrap:wrap;gap:1rem;align-items:flex-end;margin-bottom:1rem">',
  );
  buffer.writeln('<input type="hidden" name="aba" value="folha">');
  buffer.writeln('<input type="hidden" name="mes" value="${mes.iso}">');
  buffer.writeln('<input type="hidden" name="ano" value="$ano">');
  buffer.writeln(
    '<div class="cc-field" style="margin:0"><label class="cds--label" for="folha_func">Funcionário</label>'
    '<select id="folha_func" class="cc-select" name="func">',
  );
  buffer.writeln('<option value="">(escolha)</option>');
  for (var i = 0; i < nomes.length; i++) {
    final sel = nomes[i] == escolhido ? ' selected' : '';
    buffer.writeln('<option value="$i"$sel>${_esc(nomes[i])}</option>');
  }
  buffer.writeln('</select></div>');
  buffer.writeln(
    '<button type="submit" class="cds--btn cds--btn--tertiary cc-btn-sm">Ver histórico</button>',
  );
  buffer.writeln('</form>');
  if (escolhido != null) {
    final lista = historicoDoFuncionario(dados, escolhido, ano);
    if (lista.isEmpty) {
      buffer.writeln(
        '<p class="cc-subtext">${_esc(escolhido)} não está na folha de $ano.</p>',
      );
    } else {
      _tabela(
        buffer,
        [
          'Mês',
          'Bruto',
          'Adiantamentos',
          'Líquido',
          'Rescisão',
          'Faltas',
          'Ocorrência',
        ],
        [
          for (final l in lista)
            [
              l.mes.curto,
              reais(l.proventos),
              l.adiantamentos == 0 ? '-' : reais(l.adiantamentos),
              reais(l.liquido),
              l.rescisao == 0 ? '-' : reais(l.rescisao),
              l.diasFalta == 0 ? '-' : '${l.diasFalta} dia(s)',
              l.ocorrencia.isEmpty ? '-' : l.ocorrencia,
            ],
        ],
        aDireita: {1, 2, 3, 4},
      );
    }
  }
  buffer.writeln('</section>');
}

void _ocorrencias(StringBuffer buffer, DadosFolha dados, int ano) {
  final lista = [
    for (final o in dados.ocorrencias)
      if (o.mes.ano == ano) o,
  ];
  buffer.writeln('<section class="cc-tile" id="sec-ocorrencias">');
  buffer.writeln(
    '<h2 class="cc-section-title">Ocorrências de $ano (férias, afastamentos, demissões)</h2>',
  );
  if (lista.isEmpty) {
    buffer.writeln('<p class="cc-subtext">Nenhuma ocorrência em $ano.</p>');
  } else {
    _tabela(
      buffer,
      ['Mês', 'Funcionário', 'Ocorrência'],
      [
        for (final o in lista) [o.mes.curto, o.funcionario, o.texto],
      ],
    );
  }
  buffer.writeln('</section>');
}

void _conferir(StringBuffer buffer, DadosFolha dados) {
  final problemas = conferirFolha(dados);
  buffer.writeln('<section class="cc-tile" id="sec-conferir-folha">');
  buffer.writeln('<h2 class="cc-section-title">Conferir erros</h2>');
  if (problemas.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Nada de errado em ${dados.lancamentos.length} lançamentos.</p>',
    );
    buffer.writeln('</section>');
    return;
  }
  for (final tipo in TipoProblemaFolha.values) {
    final lista = problemas.where((p) => p.tipo == tipo).toList();
    if (lista.isEmpty) {
      continue;
    }
    buffer.writeln(
      '<h3 class="cc-section-title" style="font-size:1rem">${_esc(tipo.titulo)} (${lista.length})</h3>',
    );
    buffer.writeln('<ul class="cc-cad-list">');
    for (final p in lista) {
      buffer.writeln('<li class="cc-cad-item">${_esc(p.texto)}</li>');
    }
    buffer.writeln('</ul>');
  }
  buffer.writeln('</section>');
}

void _importar(StringBuffer buffer) {
  buffer.writeln('''
<section class="cc-tile cc-no-print" id="sec-importar-folha" style="max-width:44rem;">
  <h2 class="cc-section-title">Trazer a folha da planilha</h2>
  <ol class="cc-subtext" style="padding-left:1.25rem">
    <li>Abra a aba "Folha 2026" (ou "Folha 2025") no Google Planilhas.</li>
    <li>Arquivo &gt; Fazer download &gt; Valores separados por vírgula (.csv).</li>
    <li>Escolha o arquivo abaixo e confira antes de gravar.</li>
  </ol>
  <p class="cc-subtext">Os meses do arquivo trocam os mesmos meses daqui; os
  outros continuam (trazer a 2025 não apaga a 2026). Depois, apague o CSV
  baixado: ele tem salários.</p>
  <form method="post" action="/acao/folha/importar-previa" enctype="multipart/form-data">
    <div class="cc-field">
      <label class="cds--label" for="folha_arquivo">Arquivo .csv da folha</label>
      <input id="folha_arquivo" class="cc-input" type="file" name="arquivo" accept=".csv,text/csv" required>
    </div>
    <button type="submit" class="cds--btn cds--btn--secondary cc-btn">Conferir o arquivo</button>
  </form>
</section>''');
}

void _previa(StringBuffer buffer, PreviaFolha p, String token) {
  final meses = p.novos.meses;
  buffer.writeln('<section class="cc-tile" id="sec-previa-folha">');
  buffer.writeln(
    '<h2 class="cc-section-title">Confira antes de gravar: ${_esc(p.nomeArquivo)}</h2>',
  );
  _tabela(
    buffer,
    ['O que veio', 'Quantidade'],
    [
      ['Meses', '${meses.first.curto} a ${meses.last.curto}'],
      ['Lançamentos', '${p.novos.lancamentos.length}'],
      ['Funcionários', '${p.novos.funcionarios.length}'],
      ['Guias do mês', '${p.novos.guias.length}'],
      ['Ocorrências', '${p.novos.ocorrencias.length}'],
    ],
    aDireita: {1},
  );
  if (p.mesesTrocados.isNotEmpty) {
    buffer.writeln(
      '<p class="cc-alert-explain" role="status">Estes meses já estão na folha '
      'e vão ser trocados pelos do arquivo: '
      '${_esc(p.mesesTrocados.map((m) => m.curto).join(', '))}.</p>',
    );
  }
  if (p.avisos.isNotEmpty) {
    buffer.writeln(
      '<p class="cc-alert-explain" role="status">${p.avisos.length} campo(s) '
      'com problema (ficam em branco ou zero):</p>',
    );
    buffer.writeln('<ul class="cc-cad-list">');
    for (final a in p.avisos.take(30)) {
      buffer.writeln('<li class="cc-cad-item">${_esc(a)}</li>');
    }
    if (p.avisos.length > 30) {
      buffer.writeln(
        '<li class="cc-cad-item">e mais ${p.avisos.length - 30}.</li>',
      );
    }
    buffer.writeln('</ul>');
  }
  buffer.writeln(
    '<div style="display:flex;flex-wrap:wrap;gap:0.75rem;margin-top:1rem">',
  );
  buffer.writeln(
    '<form method="post" action="/acao/folha/importar-confirmar" style="margin:0">'
    '<input type="hidden" name="previa" value="${_esc(token)}">'
    '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Conferi, pode gravar</button>'
    '</form>',
  );
  buffer.writeln(
    '<a class="cds--btn cds--btn--secondary cc-btn" href="/?aba=folha">Não, voltar</a>',
  );
  buffer.writeln('</div></section>');
}
