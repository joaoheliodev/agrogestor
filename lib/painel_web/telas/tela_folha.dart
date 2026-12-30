import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/folha/consultas_folha.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_folha.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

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

/// Dados da tela **Folha**.
class DadosTelaFolha {
  final EstadoTelaFolha estado;
  final String? motivoDesligada;
  final String? dono;
  final DadosFolha? dados;
  final String? mesPedido;
  final String? anoPedido;
  final String? funcionarioPedido;

  /// A parte escolhida: `mes`, `ano`, `pessoa` ou `planilha`.
  final String? ver;
  final PreviaFolha? previa;
  final String? previaToken;

  const DadosTelaFolha({
    required this.estado,
    this.motivoDesligada,
    this.dono,
    this.dados,
    this.mesPedido,
    this.anoPedido,
    this.funcionarioPedido,
    this.ver,
    this.previa,
    this.previaToken,
  });
}

/// **Folha** (`/?aba=folha`): só o dono, com a senha pedida de novo.
void renderizarAbaFolha(StringBuffer buffer, DadosTelaFolha tela) {
  switch (tela.estado) {
    case EstadoTelaFolha.soOnline:
      escreverVazio(
        buffer,
        titulo: 'A folha não abre no painel do computador',
        textoHtml:
            'A folha tem salários e só abre pelo endereço do SystemAgro na '
            'internet, entrando como o dono.',
      );
    case EstadoTelaFolha.soDono:
      final dono = tela.dono?.trim() ?? '';
      escreverVazio(
        buffer,
        titulo: 'Só o dono vê a folha',
        textoHtml: dono.isEmpty
            ? 'O servidor ainda não sabe quem é o dono. Quem instalou o '
                  'sistema precisa pôr o nome em <code>SYSTEMAGRO_DONO</code>.'
            : 'A folha tem salários e fica só com ${esc(dono)}.',
      );
    case EstadoTelaFolha.desligada:
      escreverVazio(
        buffer,
        titulo: 'A folha não está ligada neste servidor',
        textoHtml: esc(
          tela.motivoDesligada ??
              'Falta ligar o banco da folha. Quem instalou o sistema faz isso '
                  'no servidor.',
        ),
      );
    case EstadoTelaFolha.fechada:
      escreverSenhaDaFolha(
        buffer,
        motivo:
            'A folha tem salários. Ela fecha sozinha depois de 10 minutos '
            'parada.',
        botao: 'Abrir a folha',
      );
    case EstadoTelaFolha.aberta:
      _folhaAberta(buffer, tela);
  }
}

/// O dono digita a senha de novo antes de ver qualquer salário. Com
/// [camposDoLugar], volta para o perfil de onde saiu.
void escreverSenhaDaFolha(
  StringBuffer buffer, {
  required String motivo,
  required String botao,
  String camposDoLugar = '',
}) {
  buffer.writeln('''
<section class="cc-ficha cc-ficha--estreita" id="sec-abrir-folha">
  <h2 class="cc-section-title">Digite sua senha de novo</h2>
  <p class="cc-section-subtitle">${esc(motivo)}</p>
  <form method="post" action="/acao/folha/abrir">
    $camposDoLugar
    <div class="cc-field">
      <label class="cc-label" for="folha_senha">Sua senha</label>
      <input id="folha_senha" class="cc-input" type="password" name="senha" autocomplete="current-password" required autofocus>
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">${esc(botao)}</button>
  </form>
</section>''');
}

const _partes = <({String codigo, String texto})>[
  (codigo: 'mes', texto: 'Pagar o mês'),
  (codigo: 'ano', texto: 'Resumo do ano'),
  (codigo: 'pessoa', texto: 'Uma pessoa'),
  (codigo: 'planilha', texto: 'Planilha'),
];

void _folhaAberta(StringBuffer buffer, DadosTelaFolha tela) {
  final dados = tela.dados ?? DadosFolha();
  buffer.writeln('''
<form method="post" action="/acao/folha/fechar" class="cc-linha-de-aviso cc-no-print">
  <p>A folha fecha sozinha 10 minutos depois do último clique.</p>
  <button type="submit" class="cc-btn cc-btn--secundario cc-btn-sm">Fechar a folha</button>
</form>''');

  if (dados.lancamentos.isEmpty && tela.previa == null) {
    escreverVazio(
      buffer,
      titulo: 'A folha ainda está vazia',
      textoHtml: 'Traga a aba da folha da sua planilha para começar.',
    );
    _importar(buffer);
    return;
  }

  final meses = dados.meses;
  final mesPedido = Competencia.ler(tela.mesPedido ?? '');
  final mes = mesPedido != null && meses.contains(mesPedido)
      ? mesPedido
      : meses.lastOrNull ?? tela.previa!.novos.meses.last;
  final anos = {
    for (final l in dados.lancamentos) l.mes.ano,
    for (final o in dados.ocorrencias) o.mes.ano,
  }.toList()..sort();
  final anoPedido = int.tryParse(tela.anoPedido ?? '');
  final ano = anoPedido != null && anos.contains(anoPedido)
      ? anoPedido
      : mes.ano;
  // Com um arquivo para conferir, abre onde ele está.
  final ver = tela.previa != null
      ? 'planilha'
      : _partes.any((p) => p.codigo == tela.ver)
      ? tela.ver!
      : 'mes';

  escreverAbas(
    buffer,
    rotulo: 'Partes da folha',
    abas: [
      for (final p in _partes)
        (
          href: linkDaAba(
            'folha',
            parametros: {'ver': p.codigo, 'mes': mes.iso, 'ano': '$ano'},
          ),
          texto: p.texto,
          atual: p.codigo == ver,
        ),
    ],
  );
  buffer.writeln('<div class="cc-stack">');
  switch (ver) {
    case 'ano':
      _seletor(buffer, 'ano', 'Ano', 'ver', 'ano', [
        for (final a in anos.reversed) ('$a', '$a', a == ano),
      ]);
      _anoPorMes(buffer, dados, ano);
      _anoPorFuncionario(buffer, dados, ano);
      _ocorrencias(buffer, dados, ano);
    case 'pessoa':
      _historico(buffer, dados, anos, ano, tela.funcionarioPedido);
    case 'planilha':
      if (tela.previa != null) {
        _previa(buffer, tela.previa!, tela.previaToken!);
      } else {
        _importar(buffer);
      }
      _conferir(buffer, dados);
    default:
      _seletor(buffer, 'mes', 'Mês', 'ver', 'mes', [
        for (final m in meses.reversed) (m.iso, m.curto, m == mes),
      ]);
      final resumo = resumoDoMes(dados, mes);
      _resumoDoMes(buffer, resumo);
      _aPagar(buffer, dados, mes);
      _contaDoMes(buffer, resumo);
  }
  buffer.writeln('</div>');
}

/// Um filtro de um campo só (mês ou ano).
void _seletor(
  StringBuffer buffer,
  String nome,
  String rotulo,
  String ocultoNome,
  String ocultoValor,
  List<(String valor, String texto, bool escolhido)> opcoes,
) {
  buffer.writeln('''
<form method="get" action="/" class="cc-filtros cc-no-print">
  <input type="hidden" name="aba" value="folha">
  <input type="hidden" name="$ocultoNome" value="$ocultoValor">
  <div class="cc-field">
    <label class="cc-label" for="folha_$nome">$rotulo</label>
    <select id="folha_$nome" class="cc-select" name="$nome">''');
  for (final (valor, texto, escolhido) in opcoes) {
    buffer.writeln(
      '<option value="$valor"${escolhido ? ' selected' : ''}>${esc(texto)}</option>',
    );
  }
  buffer.writeln('''
    </select>
  </div>
  <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
</form>''');
}

void _resumoDoMes(StringBuffer buffer, ResumoMesFolha r) {
  final mes = primeiraMaiuscula(r.mes.porExtenso);
  buffer.writeln('''
<section aria-labelledby="titulo-folha-mes" id="sec-resumo-mes">
  <div class="cc-table-header"><h2 id="titulo-folha-mes">${esc(mes)}</h2></div>
  <dl class="cc-resumo">
    <div><dt>A pagar no fechamento</dt><dd>${esc(reais(r.aPagarNoFechamento))}</dd></div>
    <div><dt>Pagar salários até</dt><dd>${dataBr(r.pagarSalariosAte)}</dd></div>
    <div><dt>INSS e FGTS vencem</dt><dd>${dataBr(r.vencimentoGuias)}</dd></div>
    <div><dt>Custo do mês</dt><dd>${esc(reais(r.custoTotal))}</dd></div>
  </dl>
  <p class="cc-subtext cc-abaixo">O prazo do salário é o 5º dia útil e não conta feriado: se cair num, pague antes.</p>
</section>''');
}

void _contaDoMes(StringBuffer buffer, ResumoMesFolha r) {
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
  buffer.writeln('''
<details class="cc-abrir">
  <summary>De onde vêm os números do mês</summary>
  <div>
    <p class="cc-antes">A pagar é o líquido dos holerites mais as rescisões. O custo é o bruto (sem o que o INSS paga no afastamento) mais FGTS e INSS da empresa.</p>
    ${r.guias == null ? '<p class="cc-antes">${etiqueta('Faltam as guias', Tom.pendente)} As guias de INSS e FGTS deste mês não vieram na planilha.</p>' : ''}
    <table class="cc-tabela cc-tabela--estreita"><tbody>''');
  for (final (rotulo, valor) in linhas) {
    buffer.writeln(
      '<tr><td>${esc(rotulo)}</td><td class="cc-num">${esc(valor)}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div></details>');
}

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
  String celula(int i, String tag, String texto) =>
      '<$tag${aDireita.contains(i) ? ' class="cc-num"' : ''}>${esc(texto)}</$tag>';
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela"><thead><tr>',
  );
  for (final (i, texto) in cabecalho.indexed) {
    buffer.write(celula(i, 'th', texto));
  }
  buffer.writeln('</tr></thead><tbody>');
  for (final linha in linhas) {
    buffer.write('<tr>');
    for (final (i, texto) in linha.indexed) {
      buffer.write(celula(i, 'td', texto));
    }
    buffer.writeln('</tr>');
  }
  buffer.writeln('</tbody>');
  if (total != null) {
    buffer.write('<tfoot><tr>');
    for (final (i, texto) in total.indexed) {
      buffer.write(celula(i, 'td', texto));
    }
    buffer.writeln('</tr></tfoot>');
  }
  buffer.writeln('</table></div>');
}

/// Abre uma seção com título. Quem chama fecha com `</section>`.
void _secao(StringBuffer buffer, String id, String titulo, [String? apoio]) {
  buffer.writeln(
    '<section id="$id" aria-labelledby="titulo-$id"><div class="cc-table-header">'
    '<h2 id="titulo-$id">${esc(titulo)}</h2>'
    '${apoio == null ? '' : '<p>${esc(apoio)}</p>'}</div>',
  );
}

String _ouVazio(double valor) => valor == 0 ? '' : reais(valor);

void _aPagar(StringBuffer buffer, DadosFolha dados, Competencia mes) {
  final lista = _ordenados(dados.doMes(mes));
  _secao(
    buffer,
    'sec-a-pagar',
    'Quanto pagar a cada um',
    'O adiantamento já foi pago e já está descontado do líquido.',
  );
  final total = lista.fold(0.0, (s, l) => s + l.aPagarNoFechamento);
  // "A pagar" logo depois do nome: no celular é a coluna que aparece sem
  // rolar a tabela.
  _tabela(
    buffer,
    ['Funcionário', 'A pagar', 'Líquido', 'Rescisão', 'Adiantamento'],
    [
      for (final l in lista)
        [
          l.funcionario,
          reais(l.aPagarNoFechamento),
          reais(l.liquido),
          _ouVazio(l.rescisao),
          _ouVazio(l.adiantamentos),
        ],
    ],
    aDireita: {1, 2, 3, 4},
    total: ['Total', reais(centavos(total)), '', '', ''],
  );
  buffer.writeln('</section>');
}

void _anoPorMes(StringBuffer buffer, DadosFolha dados, int ano) {
  final resumos = resumoDoAno(dados, ano);
  _secao(buffer, 'sec-ano-mes', '$ano mês a mês');
  if (resumos.isEmpty) {
    buffer.writeln('<p>Nenhum mês de $ano na folha.</p></section>');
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
  _secao(buffer, 'sec-ano-funcionario', '$ano por funcionário');
  if (lista.isEmpty) {
    buffer.writeln('<p>Ninguém na folha em $ano.</p></section>');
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
          r.diasFalta == 0 ? '' : '${r.diasFalta}',
        ],
    ],
    aDireita: {1, 2, 3, 4, 5},
  );
  buffer.writeln('</section>');
}

void _historico(
  StringBuffer buffer,
  DadosFolha dados,
  List<int> anos,
  int ano,
  String? pedido,
) {
  final nomes = dados.funcionarios;
  // O nome não vai no endereço (fica no histórico do navegador e nos logs
  // do servidor): vai a posição dele na lista.
  final indice = int.tryParse(pedido ?? '');
  final escolhido = indice != null && indice >= 0 && indice < nomes.length
      ? nomes[indice]
      : null;
  buffer.writeln('''
<form method="get" action="/" class="cc-filtros cc-no-print">
  <input type="hidden" name="aba" value="folha">
  <input type="hidden" name="ver" value="pessoa">
  <div class="cc-field">
    <label class="cc-label" for="folha_func">Funcionário</label>
    <select id="folha_func" class="cc-select" name="func">
      <option value="">Escolha</option>''');
  for (final (i, nome) in nomes.indexed) {
    buffer.writeln(
      '<option value="$i"${nome == escolhido ? ' selected' : ''}>${esc(nome)}</option>',
    );
  }
  buffer.writeln('''
    </select>
  </div>
  <div class="cc-field">
    <label class="cc-label" for="folha_ano">Ano</label>
    <select id="folha_ano" class="cc-select" name="ano">''');
  escreverOpcoes(
    buffer,
    anos.reversed,
    valor: (a) => a,
    texto: (a) => '$a',
    escolhida: ano,
  );
  buffer.writeln('''
    </select>
  </div>
  <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
</form>''');
  if (escolhido == null) {
    return;
  }
  _secao(buffer, 'sec-historico', '$escolhido em $ano');
  final lista = historicoDoFuncionario(dados, escolhido, ano);
  if (lista.isEmpty) {
    buffer.writeln('<p>Não está na folha de $ano.</p></section>');
    return;
  }
  _tabela(
    buffer,
    [
      'Mês',
      'Bruto',
      'Adiantamento',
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
          _ouVazio(l.adiantamentos),
          reais(l.liquido),
          _ouVazio(l.rescisao),
          l.diasFalta == 0
              ? ''
              : '${l.diasFalta} ${plural(l.diasFalta, 'dia', 'dias')}',
          l.ocorrencia,
        ],
    ],
    aDireita: {1, 2, 3, 4},
  );
  buffer.writeln('</section>');
}

void _ocorrencias(StringBuffer buffer, DadosFolha dados, int ano) {
  final lista = [
    for (final o in dados.ocorrencias)
      if (o.mes.ano == ano) o,
  ];
  _secao(buffer, 'sec-ocorrencias', 'Férias, afastamentos e demissões de $ano');
  if (lista.isEmpty) {
    buffer.writeln('<p>Nenhuma ocorrência em $ano.</p>');
  } else {
    _tabela(
      buffer,
      ['Mês', 'Funcionário', 'O que aconteceu'],
      [
        for (final o in lista) [o.mes.curto, o.funcionario, o.texto],
      ],
    );
  }
  buffer.writeln('</section>');
}

void _conferir(StringBuffer buffer, DadosFolha dados) {
  final problemas = conferirFolha(dados);
  _secao(buffer, 'sec-conferir-folha', 'O que conferir na folha');
  if (problemas.isEmpty) {
    buffer.writeln(
      '<p>Nada de errado em ${dados.lancamentos.length} lançamentos.</p></section>',
    );
    return;
  }
  for (final tipo in TipoProblemaFolha.values) {
    final lista = problemas.where((p) => p.tipo == tipo).toList();
    if (lista.isEmpty) {
      continue;
    }
    buffer.writeln(
      '<h3 class="cc-section-title">${esc(tipo.titulo)} (${lista.length})</h3><ul class="cc-lista cc-antes">',
    );
    for (final p in lista) {
      buffer.writeln('<li>${esc(p.texto)}</li>');
    }
    buffer.writeln('</ul>');
  }
  buffer.writeln('</section>');
}

void _importar(StringBuffer buffer) {
  buffer.writeln('''
<section class="cc-ficha cc-ficha--estreita cc-no-print" id="sec-importar-folha">
  <h2 class="cc-section-title">Trazer a folha da planilha</h2>
  <ol class="cc-passos">
    <li>No Google Planilhas, abra a aba da folha do ano (ex.: "Folha 2026").</li>
    <li>Vá em Arquivo, Fazer download, Valores separados por vírgula (.csv).</li>
    <li>Escolha o arquivo aqui e confira antes de gravar.</li>
  </ol>
  <form method="post" action="/acao/folha/importar-previa" enctype="multipart/form-data">
    <div class="cc-field">
      <label class="cc-label" for="folha_arquivo">Arquivo .csv da folha</label>
      <input id="folha_arquivo" class="cc-input" type="file" name="arquivo" accept=".csv,text/csv" required>
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Conferir o arquivo</button>
  </form>
  <p class="cc-ajuda-campo cc-abaixo">Os meses do arquivo trocam os mesmos meses daqui; os outros ficam como estão. Depois, apague o arquivo baixado: ele tem salários.</p>
</section>''');
}

void _previa(StringBuffer buffer, PreviaFolha p, String token) {
  final meses = p.novos.meses;
  buffer.writeln('''
<section class="cc-ficha" id="sec-previa-folha">
  <h2 class="cc-section-title">Confira antes de gravar</h2>
  <p class="cc-section-subtitle">Arquivo: ${esc(p.nomeArquivo)}. Nada foi gravado ainda.</p>
  <dl class="cc-dl">
    <dt>Meses</dt><dd>${esc(meses.first.curto)} a ${esc(meses.last.curto)}</dd>
    <dt>Funcionários</dt><dd>${p.novos.funcionarios.length}</dd>
    <dt>Lançamentos</dt><dd>${p.novos.lancamentos.length}</dd>
    <dt>Guias do mês</dt><dd>${p.novos.guias.length}</dd>
    <dt>Ocorrências</dt><dd>${p.novos.ocorrencias.length}</dd>
  </dl>''');
  if (p.mesesTrocados.isNotEmpty) {
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo: 'Estes meses já estão na folha e vão ser trocados',
      detalheHtml: esc(p.mesesTrocados.map((m) => m.curto).join(', ')),
    );
  }
  if (p.avisos.isNotEmpty) {
    final total = p.avisos.length;
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo:
          '$total ${plural(total, 'campo com problema. Veja como ele vai ficar', 'campos com problema. Veja como cada um vai ficar')}',
      detalheHtml: [
        for (final a in p.avisos.take(30)) esc(a),
        if (total > 30) 'E mais ${total - 30}.',
      ].join('<br>'),
    );
  }
  buffer.writeln('''
  <div class="cc-actions-row">
    <form method="post" action="/acao/folha/importar-confirmar">
      <input type="hidden" name="previa" value="${esc(token)}">
      <button type="submit" class="cc-btn cc-btn--principal">Conferi, pode gravar</button>
    </form>
    <a class="cc-btn cc-btn--secundario" href="${linkDaAba('folha', parametros: const {'ver': 'planilha'})}">Não, voltar</a>
  </div>
</section>''');
}
