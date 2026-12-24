import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show formatarNumeroBr;
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/filtro_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';

/// Quantos gastos cabem em uma página do extrato.
const gastosPorPagina = 100;

/// **Extrato**: os gastos do período, com as somas e os filtros.
class ExtratoNaTela extends ParteDosGastos {
  final DateTime hoje;
  final ExtratoDeGastos extrato;

  /// Todos os tipos de gasto, para o filtro.
  final List<ContaDespesa> tipos;
  final List<PessoaEquipe> pessoas;
  final Set<int> comRecibo;
  final int pagina;

  const ExtratoNaTela({
    required this.hoje,
    required this.extrato,
    required this.tipos,
    required this.pessoas,
    required this.comRecibo,
    this.pagina = 1,
  });

  @override
  String get aba => 'extrato';

  FiltroGastos get _filtro => extrato.filtro;

  String _link(Map<String, String?> mais, {String? ancora}) => linkDosGastos(
    'extrato',
    mais: {...parametrosDoFiltro(_filtro), ...mais},
    ancora: ancora,
  );

  String _baixar(String caminho) => esc(
    Uri(
      path: caminho,
      queryParameters: {
        for (final MapEntry(:key, :value) in parametrosDoFiltro(
          _filtro,
        ).entries)
          if (value != null && value.isNotEmpty) key: value,
      },
    ),
  );

  @override
  void desenhar(StringBuffer buffer) {
    buffer.writeln('<div class="cc-stack">');
    _periodo(buffer);
    if (extrato.vazio) {
      escreverVazio(
        buffer,
        titulo:
            'Nenhum gasto em ${mesesPorExtenso(_filtro.de, _filtro.ate)}'
            '${_filtro.soOPeriodo ? '' : ' com esse filtro'}',
        textoHtml:
            'Escolha outro período ou lance em '
            '<a href="${linkDosGastos('lancar')}">Lançar gasto</a>.',
      );
      buffer.writeln('</div>');
      return;
    }
    _totais(buffer);
    _semExplicacao(buffer);
    _porTipo(buffer);
    _lista(buffer);
    _ninguemLancou(buffer);
    _naoSaoGasto(buffer);
    buffer.writeln(
      '<p class="cc-no-print"><a href="${linkDosGastos('extrato', mais: {'ano': '${_filtro.ate.ano}'})}">Comparar os meses de ${_filtro.ate.ano}</a></p></div>',
    );
  }

  void _periodo(StringBuffer buffer) {
    final f = _filtro;
    final meses = mesesDoFiltro(f);
    final prontos = periodosDoExtrato(hoje);
    buffer.writeln('<section class="cc-no-print" aria-label="Período">');
    escreverPeriodos(buffer, prontos, escolhido: meses, link: _link);
    final aberto = !f.soOPeriodo || !prontos.any((p) => p.meses == meses);
    buffer.writeln('''
<details class="cc-abrir cc-mais-filtros"${aberto ? ' open' : ''}>
  <summary>Outro período, tipo, funcionário ou pagamento</summary>
  <form method="get" action="/" class="cc-filtros">
    <input type="hidden" name="aba" value="despesas">
    <input type="hidden" name="ver" value="extrato">
    ${camposDosMeses(meses, id: 'ex')}''');
    _selecao(
      buffer,
      'ex_conta',
      'conta',
      'Tipo de gasto',
      'Todos',
      tipos,
      valor: (t) => t.nome,
      texto: (t) => t.nome,
      escolhida: f.conta,
    );
    _selecao(
      buffer,
      'ex_pessoa',
      'pessoa_id',
      'Funcionário',
      'Todos',
      pessoas,
      valor: (p) => p.id,
      texto: (p) => p.nome,
      escolhida: f.idPessoa,
    );
    _selecao(
      buffer,
      'ex_forma',
      'forma',
      'Como pagou',
      'Qualquer um',
      FormaPagamento.values,
      valor: (p) => p.texto,
      texto: (p) => p.texto,
      escolhida: f.forma?.texto,
    );
    _selecao(
      buffer,
      'ex_situacao',
      'situacao',
      'Situação',
      'Todas',
      SituacaoNoExtrato.values,
      valor: (s) => s.codigo,
      texto: (s) => s.texto,
      escolhida: f.situacao?.codigo,
    );
    buffer.writeln('''
    <div class="cc-field">
      <label class="cc-label" for="ex_texto">Palavra</label>
      <input id="ex_texto" class="cc-input" type="search" name="texto" value="${esc(f.texto)}" placeholder="Ex.: diesel">
    </div>
    <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
    <a class="cc-btn cc-btn--texto" href="${linkDosGastos('extrato')}">Limpar</a>
  </form>
</details>
</section>''');
  }

  static void _selecao<T>(
    StringBuffer buffer,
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

  /// "Extrato de dezembro de 2026, só Combustível, de Fulano".
  String get _titulo {
    final f = _filtro;
    final pessoa = pessoas.where((p) => p.id == f.idPessoa).firstOrNull;
    return [
      'Extrato de ${mesesPorExtenso(f.de, f.ate)}',
      if (f.conta != null) 'só ${f.conta}',
      if (pessoa != null) 'de ${pessoa.nome}',
      if (f.forma != null) 'pago em ${f.forma!.texto}',
      if (f.situacao != null) f.situacao!.texto.toLowerCase(),
      if (f.texto.isNotEmpty) 'com "${f.texto}"',
    ].join(', ');
  }

  void _totais(StringBuffer buffer) {
    final e = extrato;
    final daPessoa = _filtro.idPessoa != null;
    buffer.writeln(
      '''
<section aria-labelledby="titulo-extrato">
  <div class="cc-table-header cc-table-header--linha">
    <h2 id="titulo-extrato">${esc(_titulo)}</h2>
    <div class="cc-row-actions cc-no-print">
      ${_filtro.soOPeriodo ? '<a class="cc-btn cc-btn--principal" href="${_baixar('/exportar/extrato-da-fazenda.pdf')}">PDF para a dona da fazenda</a>' : ''}
      <a class="cc-btn cc-btn--secundario" href="${_baixar('/exportar/gastos.pdf')}">PDF desta lista</a>
      <a class="cc-btn cc-btn--secundario" href="${_baixar('/exportar/gastos.csv')}">Planilha</a>
    </div>
  </div>
  <dl class="cc-resumo">
    <div><dt>${daPessoa ? 'Parte dele no total' : 'Total de gastos'}</dt><dd>${esc(reais(e.total))}<small>${contar(e.gastos.length, 'gasto', 'gastos')}</small></dd></div>''',
    );
    if (!daPessoa) {
      buffer.writeln(
        '<div><dt>Já pago</dt><dd>${esc(reais(e.pago))}</dd></div>',
      );
      if (e.chequesPorCair > 0) {
        buffer.writeln(
          '<div><dt>Cheques que não caíram</dt><dd>${esc(reais(e.chequesPorCair))}</dd></div>',
        );
      }
      if (e.faltaPagar > 0) {
        buffer.writeln(
          '<div><dt>Falta pagar</dt><dd>${esc(reais(e.faltaPagar))}</dd></div>',
        );
      }
    }
    buffer.writeln('</dl></section>');
  }

  void _semExplicacao(StringBuffer buffer) {
    final gastos = extrato.semExplicacao;
    final saidas = extrato.semLancamento;
    if (gastos.isEmpty && saidas.isEmpty) {
      return;
    }
    final dosGastos = centavos(gastos.fold(0.0, (s, g) => s + g.valor));
    final dasSaidas = centavos(saidas.fold(0.0, (s, x) => s + x.falta));
    escreverAviso(
      buffer,
      tom: Tom.erro,
      titulo: contar(
        gastos.length + saidas.length,
        'pagamento que ninguém explicou',
        'pagamentos que ninguém explicou',
      ),
      detalheHtml: [
        if (gastos.isNotEmpty)
          '${esc(reais(dosGastos))} foram lançados sem saber o que é.',
        if (saidas.isNotEmpty)
          '${esc(reais(dasSaidas))} saíram do banco e ninguém lançou: não '
              'estão no total.',
        '<a href="${linkDosGastos('resolver')}">Explicar</a>',
      ].join(' '),
    );
  }

  void _porTipo(StringBuffer buffer) {
    final tipos = extrato.porTipo;
    if (tipos.length < 2) {
      return;
    }
    buffer.writeln(
      '''
<section aria-labelledby="titulo-por-tipo">
  <div class="cc-table-header"><h2 id="titulo-por-tipo">Em que o dinheiro foi</h2></div>''',
    );
    escreverBarras(
      buffer,
      rotulo: 'Tipo',
      linhas: [for (final t in tipos) (nome: t.conta, valor: t.valor)],
      link: (conta) => _link({'conta': conta}),
      embaixo: _porcento,
    );
    buffer.writeln('</section>');
  }

  String _porcento(double valor) {
    final total = extrato.total;
    if (total <= 0) {
      return '';
    }
    final parte = valor / total * 100;
    return parte < 1 ? 'menos de 1%' : '${parte.round()}%';
  }

  void _lista(StringBuffer buffer) {
    final gastos = extrato.gastos;
    if (gastos.isEmpty) {
      return;
    }
    final paginas = (gastos.length / gastosPorPagina).ceil();
    final atual = pagina.clamp(1, paginas);
    final nomes = {for (final p in pessoas) p.id!: p.nome};
    buffer.writeln(
      '''
<section id="sec-gastos" aria-labelledby="titulo-lista">
  <div class="cc-table-header"><h2 id="titulo-lista">Gasto por gasto</h2></div>
  <div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr>
    <th>Dia</th><th>O que foi</th><th>Pagamento</th><th class="cc-num">Valor</th></tr></thead><tbody>''',
    );
    for (final g
        in gastos.skip((atual - 1) * gastosPorPagina).take(gastosPorPagina)) {
      _linha(buffer, g, nomes);
    }
    buffer.writeln('</tbody></table></div>');
    escreverPaginas(
      buffer,
      pagina: atual,
      totalPaginas: paginas,
      anterior: 'Voltar',
      proxima: 'Continuar',
      link: (p) => _link({'pagina': '$p'}, ancora: 'sec-gastos'),
    );
    buffer.writeln('</section>');
  }

  void _linha(StringBuffer buffer, GastoNoExtrato g, Map<int, String> nomes) {
    final gasto = g.gasto;
    final deQuem = [
      for (final p in gasto.pessoas) nomes[p.idPessoa] ?? 'alguém que saiu',
    ];
    final outroMes = !gasto.mes.contem(gasto.dia);
    final detalhes = [
      if (gasto.semExplicacao) ' ${etiqueta('Ninguém explicou', Tom.erro)}',
      if (deQuem.isNotEmpty)
        '<small>De ${esc(nomesResumidos(deQuem, limite: 4))}</small>',
      if (gasto.observacao.isNotEmpty)
        '<small>${esc(gasto.observacao)}</small>',
      if (comRecibo.contains(gasto.id)) '<small>Com recibo</small>',
    ].join();
    buffer.writeln(
      '<tr><td data-rotulo="Dia">${gasto.data == null && gasto.vencimento == null ? esc(gasto.mes.curto) : formatarData(gasto.dia)}'
      '${outroMes ? '<small>de ${esc(gasto.mes.curto)}</small>' : ''}</td>'
      '<td>${tituloDoGasto(gasto)}$detalhes</td>'
      '<td>${_pagamento(g)}</td>'
      '<td class="cc-num"><strong>${esc(reais(g.valor))}</strong>'
      '${g.valor < gasto.valor ? '<small>de ${esc(reais(gasto.valor))}</small>' : ''}</td></tr>',
    );
  }

  static String _pagamento(GastoNoExtrato g) {
    final varios = g.pagamentos.length > 1;
    return [
      for (final p in g.pagamentos)
        '<div>${esc(p.eCheque && p.dataDesconto == null ? 'Cheque ${p.numeroCheque.isEmpty ? 'sem número' : p.numeroCheque}' : descreverPagamento(p))}'
            '${varios ? ', ${esc(reais(p.valor))}' : ''}'
            '${p.chequeAguardando ? ' ${etiqueta('Não caiu', Tom.pendente)}' : ''}'
            '${p.quemRecebeu.isEmpty ? '' : '<small>Para ${esc(p.quemRecebeu)}</small>'}</div>',
      if (g.falta > 0)
        etiqueta(
          g.pagamentos.isEmpty
              ? g.situacao.estado == EstadoConta.vencida
                    ? 'Venceu, falta pagar'
                    : 'Falta pagar'
              : 'Falta ${reais(g.falta)}',
          g.situacao.estado == EstadoConta.vencida ? Tom.erro : Tom.pendente,
        ),
    ].join();
  }

  /// As saídas do banco que ninguém lançou: uma lista só delas, porque não
  /// entram na soma da lista de cima.
  void _ninguemLancou(StringBuffer buffer) {
    final saidas = extrato.semLancamento;
    if (saidas.isEmpty) {
      return;
    }
    buffer.writeln(
      '''
<section aria-labelledby="titulo-ninguem-lancou">
  <div class="cc-table-header"><h2 id="titulo-ninguem-lancou">Saiu do banco e ninguém lançou</h2>
  <p>Não está no total, porque ninguém disse o que foi.</p></div>
  <div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr>
    <th>Dia</th><th>O que o banco escreveu</th><th class="cc-num">Valor</th></tr></thead><tbody>''',
    );
    for (final s in saidas) {
      buffer.writeln(
        '<tr><td data-rotulo="Dia">${formatarData(s.saida.data)}</td>'
        '<td><a href="${linkDosGastos('banco', mais: {'saida': '${s.saida.id}'})}">${esc(s.saida.historico.isEmpty ? 'Nada' : s.saida.historico)}</a></td>'
        '<td class="cc-num"><strong>${esc(reais(s.falta))}</strong>'
        '${s.falta < s.saida.valor ? '<small>de ${esc(reais(s.saida.valor))}</small>' : ''}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div></section>');
  }

  void _naoSaoGasto(StringBuffer buffer) {
    final lista = extrato.naoSaoGasto;
    if (lista.isEmpty) {
      return;
    }
    buffer.writeln(
      '<details class="cc-abrir"><summary>Saiu do banco e não é gasto (${lista.length})</summary><div>',
    );
    escreverSaidasExplicadas(buffer, lista);
    buffer.writeln('</div></details>');
  }
}

/// O que saiu do banco e alguém explicou que não é gasto da fazenda.
void escreverSaidasExplicadas(
  StringBuffer buffer,
  List<SituacaoDaSaida> lista, {
  bool podeVoltar = false,
}) {
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr>'
    '<th>Dia</th><th>Por que não é gasto</th><th class="cc-num">Valor</th>'
    '${podeVoltar ? '<th class="cc-no-print"><span class="cc-so-leitor">Desfazer</span></th>' : ''}</tr></thead><tbody>',
  );
  for (final s in lista) {
    final saida = s.saida;
    buffer.writeln(
      '<tr><td data-rotulo="Dia">${formatarData(saida.data)}</td>'
      '<td>${esc(saida.explicacao)}<small>${esc(saida.historico)}${saida.explicadoPor.isEmpty ? '' : ', por ${esc(saida.explicadoPor)}'}</small></td>'
      '<td class="cc-num">${esc(reais(saida.valor))}</td>'
      '${podeVoltar ? '<td class="cc-no-print"><form method="post" action="/acao/gastos/saida-voltar">${campoVolta('banco')}<input type="hidden" name="id_saida" value="${saida.id}"><button type="submit" class="cc-btn cc-btn--texto cc-btn-sm">É gasto, desfazer</button></form></td>' : ''}</tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
}

/// **Extrato**, os meses de um ano lado a lado.
class ComparativoNaTela extends ParteDosGastos {
  final Comparativo comparativo;

  /// Os anos que têm pagamento, para escolher.
  final List<int> anos;

  const ComparativoNaTela({required this.comparativo, required this.anos});

  @override
  String get aba => 'extrato';

  @override
  void desenhar(StringBuffer buffer) {
    final c = comparativo;
    final usados = [
      for (var i = 0; i < 12; i++)
        if (c.total.meses[i] > 0) i,
    ];
    buffer.writeln(
      '<div class="cc-stack"><div class="cc-no-print">'
      '<p class="cc-antes"><a href="${linkDosGastos('extrato')}">Voltar para o extrato</a></p>'
      '<div class="cc-chip-list" role="group" aria-label="Ano">',
    );
    for (final ano in anos) {
      buffer.writeln(
        '<a class="cc-chip-btn" href="${linkDosGastos('extrato', mais: {'ano': '$ano'})}"${ano == c.ano ? ' aria-current="true"' : ''}>$ano</a>',
      );
    }
    buffer.writeln('</div></div>');
    if (usados.isEmpty) {
      escreverVazio(buffer, titulo: 'Nada foi pago em ${c.ano}');
      buffer.writeln('</div>');
      return;
    }
    buffer.writeln('''
<section aria-labelledby="titulo-ano">
  <div class="cc-table-header">
    <h2 id="titulo-ano">Em ${c.ano} saíram ${esc(reais(c.total.total))}</h2>
    <p>Cada pagamento conta no mês em que o dinheiro saiu, e o cheque no mês em que caiu.${c.chequesSemDesconto > 0 ? ' Fora da conta: ${esc(reais(c.chequesSemDesconto))} em cheques que ainda não caíram.' : ''}</p>
  </div>''');
    _tabela(buffer, 'Tipo de gasto', c.porConta, usados);
    buffer.writeln(
      '''
</section>
<section aria-labelledby="titulo-ano-fixos">
  <div class="cc-table-header"><h2 id="titulo-ano-fixos">O que vem todo mês e o resto</h2></div>''',
    );
    _tabela(buffer, 'Gastos', c.porTipo, usados, nome: _fixosOuNao);
    buffer.writeln('</section></div>');
  }

  static String _fixosOuNao(String tipo) => switch (TipoConta.ler(tipo)) {
    TipoConta.fixa => 'Fixos',
    TipoConta.variavel => 'Outros',
    null => tipo,
  };

  void _tabela(
    StringBuffer buffer,
    String rotulo,
    List<LinhaComparativo> linhas,
    List<int> usados, {
    String Function(String nome)? nome,
  }) {
    // Sem os centavos: num ano inteiro eles só atrapalham a leitura.
    String valor(double v) =>
        v == 0 ? '' : formatarNumeroBr(v.roundToDouble(), maximoCasas: 0);
    String linha(LinhaComparativo l) => [
      '<tr><td>${esc(nome == null ? l.nome : nome(l.nome))}</td>',
      for (final i in usados) '<td class="cc-num">${valor(l.meses[i])}</td>',
      '<td class="cc-num"><strong>${valor(l.total)}</strong></td></tr>',
    ].join();
    buffer
      ..write(
        '<div class="cc-table-scroll"><table class="cc-tabela"><thead><tr><th>$rotulo</th>',
      )
      ..writeAll([
        for (final i in usados)
          '<th class="cc-num">${nomesDosMeses[i].substring(0, 3)}</th>',
      ])
      ..writeln('<th class="cc-num">Total</th></tr></thead><tbody>')
      ..writeAll(linhas.where((l) => l.total > 0).map(linha), '\n')
      ..writeln(
        '</tbody><tfoot>${linha(comparativo.total)}</tfoot></table></div>',
      );
  }
}
