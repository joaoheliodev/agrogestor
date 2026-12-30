import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/preco/gasto_por_talhao.dart';
import 'package:caderno_fazenda/preco/preco_insumo.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';

/// Dados da tela **Preço**.
class DadosTelaPreco {
  /// O que foi aplicado em cada talhão, na safra e na área escolhidas.
  final List<ConsumoTalhaoSafra> consumo;
  final Map<ProdutoEMedida, double> precos;

  /// Todos os produtos, com a medida de cada um que já entrou ou foi usado.
  final List<ItemEstoqueInsumo> estoque;

  const DadosTelaPreco({
    required this.consumo,
    required this.precos,
    required this.estoque,
  });
}

/// O campo do preço de um produto. Sem [unidade], a pessoa ainda vai escolher
/// a medida.
String campoDoPreco(int insumoId, [UnidadeDose? unidade]) =>
    ['preco', insumoId, ?unidade?.medida].join('_');

/// O preço com pelo menos os centavos: `45,90`, `1.250,00`, `2,345`.
String escreverPreco(double preco) {
  final curto = quantidadeBr(preco, casasDoPreco);
  return switch (curto.split(',')) {
    [final inteiro] => '$inteiro,00',
    [_, final casas] when casas.length < 2 => '${curto}0',
    _ => curto,
  };
}

/// Uma linha do formulário de preços. [unidade] é nula quando o produto ainda
/// não entrou nem foi usado.
typedef _Linha = ({
  Insumo insumo,
  UnidadeDose? unidade,
  double? preco,
  double usou,
  double custou,
});

/// **Preço** (`/?aba=preco`): o preço por litro ou por quilo de cada produto e
/// quanto cada talhão gastou, em reais. É opcional: nada mais no sistema
/// depende dela.
void renderizarAbaPreco(StringBuffer buffer, DadosTelaPainel dados) {
  final tela = dados.preco!;
  if (tela.estoque.isEmpty) {
    escreverVazio(
      buffer,
      titulo: 'Nenhum produto cadastrado ainda',
      textoHtml: 'O preço é de cada produto: cadastre o primeiro.',
      acaoHtml:
          '<a class="cc-btn cc-btn--principal" href="${linkDaAba('cadastros', parametros: const {'ver': 'produtos'})}">Cadastrar produto</a>',
    );
    return;
  }
  final gastos = gastoPorTalhao(tela.consumo, tela.precos);
  buffer.writeln('<div class="cc-stack">');
  _filtros(buffer, dados);
  buffer.writeln('<div class="cc-grid-2 cc-grid-lista">');
  _gastos(buffer, gastos);
  _formulario(
    buffer,
    _linhas(tela, gastos),
    pedirConferencia: dados.pedirConferencia,
  );
  buffer.writeln('</div></div>');
}

void _filtros(StringBuffer buffer, DadosTelaPainel dados) {
  buffer.writeln('''
<form method="get" action="/" class="cc-filtros cc-no-print">
  <input type="hidden" name="aba" value="preco">
  ${campoSafra(dados, id: 'pr_safra')}
  <div class="cc-field">
    <label class="cc-label" for="pr_area">Área da fazenda</label>
    <select id="pr_area" class="cc-select" name="area_id">
      <option value="">Todas</option>''');
  escreverOpcoes(
    buffer,
    dados.areas,
    valor: (a) => a.id,
    texto: (a) => a.nome,
    escolhida: dados.filtroAreaId,
  );
  buffer.writeln('''
    </select>
  </div>
  <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
</form>''');
}

// ------------------------------------------------------- gasto de cada talhão

void _gastos(StringBuffer buffer, List<GastoDoTalhao> gastos) {
  buffer.writeln('<section aria-label="Quanto cada talhão gastou">');
  if (gastos.isEmpty) {
    escreverVazio(
      buffer,
      titulo: 'Nenhuma aplicação nesta escolha',
      textoHtml:
          'O gasto de cada talhão aparece aqui quando houver produto aplicado. '
          'Os preços já podem ser escritos.',
    );
    buffer.writeln('</section>');
    return;
  }
  final semPreco = {
    for (final g in gastos)
      for (final insumo in g.semPreco) insumo.id: insumo.nome,
  }.values.toList();
  final algumPreco = gastos.any((g) => g.temAlgumPreco);
  if (semPreco.isNotEmpty) {
    buffer.writeln('<div class="cc-avisos">');
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo: algumPreco
          ? 'Falta o preço de ${semPreco.length} ${plural(semPreco.length, 'produto', 'produtos')}'
          : 'Escreva o preço dos produtos para ver o gasto',
      detalheHtml:
          '${esc(nomesResumidos(semPreco))}. '
          '<a class="cc-no-print" href="#precos">Escrever o preço</a>',
    );
    buffer.writeln('</div>');
  }

  final variasSafras = gastos.any(
    (g) => g.consumo.safra != gastos.first.consumo.safra,
  );
  final maior = gastos.map((g) => g.total).reduce((a, b) => a > b ? a : b);
  final total = centavos(gastos.fold(0.0, (soma, g) => soma + g.total));
  buffer.writeln('''
  <div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas">
    <thead><tr>
      ${variasSafras ? '<th>Safra</th>' : ''}
      <th>Talhão</th>
      <th class="cc-num">Gasto</th>
      <th>Produtos</th>
    </tr></thead><tbody>''');
  for (final g in gastos) {
    final talhao = g.consumo.talhao;
    buffer.writeln(
      '<tr>${variasSafras ? '<td data-rotulo="Safra">${esc(g.consumo.safra)}</td>' : ''}'
      '<td><strong>${esc(talhao.nome)}</strong>'
      '<small>${esc(talhao.area.nome)}, ${formatarNumeroBr(talhao.hectares)} ha</small></td>'
      '${_gasto(g, maior)}'
      '<td>${_produtos(g)}</td></tr>',
    );
  }
  buffer.writeln('</tbody>');
  if (algumPreco) {
    buffer.writeln('''
    <tfoot><tr>
      <th${variasSafras ? ' colspan="2"' : ''}>Total</th>
      <td class="cc-num"><strong>${esc(reais(total))}</strong></td>
      <td>${semPreco.isEmpty ? '' : 'sem os produtos que estão sem preço'}</td>
    </tr></tfoot>''');
  }
  buffer.writeln('''
  </table></div>
  <p class="cc-subtext cc-abaixo">A conta é a quantidade aplicada no talhão vezes o preço. Só entra a dose que já foi aplicada.</p>
</section>''');
}

String _gasto(GastoDoTalhao g, double maior) {
  if (!g.temAlgumPreco) {
    return '<td class="cc-num cc-subtext" data-rotulo="Gasto">sem preço</td>';
  }
  final largura = larguraPercentual(g.total, maior).toStringAsFixed(1);
  final faltam = g.semPreco.length;
  return '<td class="cc-num" data-rotulo="Gasto"><strong>${esc(reais(g.total))}</strong>'
      '<small>${esc(reais(g.porHectare))} por ha</small>'
      '${faltam == 0 ? '' : '<small>${plural(faltam, 'falta 1 preço', 'faltam $faltam preços')}</small>'}'
      '<span class="cc-table-bar-track"><span class="cc-table-bar-fill" style="width:$largura%"></span></span></td>';
}

String _produtos(GastoDoTalhao g) {
  final linhas = [
    for (final (:uso, :valor) in g.produtos)
      '${esc(uso.insumo.nome)}: ${formatarNumeroBr(uso.quantidadeAplicada)} '
          '${uso.unidade.medida}, '
          '${valor == null ? 'sem preço' : esc(reais(valor))}',
  ];
  return linhas.length <= 3
      ? linhas.join('<br>')
      : '<details><summary>${linhas.length} produtos</summary>${linhas.join('<br>')}</details>';
}

// ---------------------------------------------------------- preço dos produtos

/// Uma linha para cada produto e medida, em ordem de nome.
List<_Linha> _linhas(DadosTelaPreco tela, List<GastoDoTalhao> gastos) {
  final somas = <ProdutoEMedida, ({double usou, double custou})>{};
  for (final g in gastos) {
    for (final (:uso, :valor) in g.produtos) {
      somas.update(
        (insumoId: uso.insumo.id!, unidade: uso.unidade),
        (s) => (
          usou: s.usou + uso.quantidadeAplicada,
          custou: s.custou + (valor ?? 0),
        ),
        ifAbsent: () => (usou: uso.quantidadeAplicada, custou: valor ?? 0),
      );
    }
  }
  final medidas = <int, Set<UnidadeDose>>{
    for (final item in tela.estoque) item.insumo.id!: {},
  };
  for (final item in tela.estoque) {
    if (item.unidadeBase case final base?) {
      medidas[item.insumo.id!]!.add(UnidadeDose.deTexto(base));
    }
  }
  for (final p in tela.precos.keys) {
    medidas[p.insumoId]?.add(p.unidade);
  }
  final insumos = {
    for (final item in tela.estoque) item.insumo.id!: item.insumo,
  };
  _Linha linha(int id, UnidadeDose? unidade) {
    final produto = unidade == null ? null : (insumoId: id, unidade: unidade);
    final soma = somas[produto];
    return (
      insumo: insumos[id]!,
      unidade: unidade,
      preco: tela.precos[produto],
      usou: soma?.usou ?? 0,
      custou: soma?.custou ?? 0,
    );
  }

  return [
    for (final MapEntry(key: id, value: unidades) in medidas.entries)
      if (unidades.isEmpty)
        linha(id, null)
      else
        for (final unidade in unidades) linha(id, unidade),
  ]..sort(
    (a, b) =>
        a.insumo.nome.toLowerCase().compareTo(b.insumo.nome.toLowerCase()),
  );
}

void _formulario(
  StringBuffer buffer,
  List<_Linha> linhas, {
  required bool pedirConferencia,
}) {
  final usados = [
    for (final l in linhas)
      if (l.usou > 0) l,
  ];
  final outros = [
    for (final l in linhas)
      if (l.usou == 0) l,
  ];
  buffer.writeln(
    '''
<section class="cc-ficha cc-no-print" id="precos" aria-labelledby="titulo-precos">
  <h2 id="titulo-precos" class="cc-section-title">Preço dos produtos</h2>
  <form method="post" action="/acao/precos" data-rascunho>
    <p class="cc-antes">Escreva só os que você quiser. O preço vale para todas as aplicações, também as antigas.</p>''',
  );
  if (usados.isEmpty) {
    _tabelaDePrecos(buffer, outros);
  } else {
    _tabelaDePrecos(buffer, usados);
    if (outros.isNotEmpty) {
      buffer.writeln(
        '<details class="cc-abrir"><summary>Outros produtos (${outros.length})</summary><div>',
      );
      _tabelaDePrecos(buffer, outros);
      buffer.writeln('</div></details>');
    }
  }
  buffer.writeln('''
    ${caixaConferi(mostrar: pedirConferencia, texto: 'Conferi, pode salvar')}
    <button type="submit" class="cc-btn cc-btn--principal cc-abaixo">Salvar preços</button>
  </form>
</section>''');
}

void _tabelaDePrecos(StringBuffer buffer, List<_Linha> linhas) {
  buffer.writeln('''
<table class="cc-tabela cc-tabela--linhas"><thead><tr>
  <th>Produto</th><th class="cc-num">Preço (R\$)</th></tr></thead><tbody>''');
  for (final l in linhas) {
    final uso = l.usou == 0
        ? ''
        : '<small>usou ${formatarNumeroBr(l.usou)} ${l.unidade!.medida}</small>'
              '${l.preco == null ? '' : '<small>${esc(reais(centavos(l.custou)))}</small>'}';
    buffer.writeln(
      '<tr><td><strong>${esc(l.insumo.nome)}</strong>$uso</td>'
      '<td class="cc-num">${_campo(l)}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table>');
}

/// O preço que já vale, para mudar. O `era_` diz ao servidor em quais a pessoa
/// mexeu.
String _campo(_Linha l) {
  final id = l.insumo.id!;
  final nome = esc(l.insumo.nome);
  final unidade = l.unidade;
  final campo = campoDoPreco(id, unidade);
  final preco = l.preco;
  final texto = preco == null ? '' : escreverPreco(preco);
  final por = unidade == null ? '' : ', por ${unidade.porExtenso}';
  return '<input type="hidden" name="era_$campo" value="$texto">'
      '<input class="cc-input cc-input--numero" type="text" '
      'inputmode="decimal" name="$campo" value="$texto" autocomplete="off" '
      'aria-label="Preço de $nome$por, em reais">'
      '${unidade == null ? _medida(id, nome) : '<small>por ${unidade.porExtenso}</small>'}';
}

String _medida(int id, String nome) {
  final buffer = StringBuffer(
    '<select class="cc-select cc-medida-do-preco" name="medida_$id" '
    'aria-label="O preço de $nome é por litro ou por quilo">',
  );
  escreverOpcoes(
    buffer,
    UnidadeDose.values,
    valor: (u) => u.medida,
    texto: (u) => 'por ${u.porExtenso}',
  );
  buffer.write('</select>');
  return buffer.toString();
}
