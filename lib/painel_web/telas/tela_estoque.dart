import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/contagem_do_galpao.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';

/// **Estoque** (`/?aba=estoque`): o saldo de cada produto, com o que falta em
/// cima, e o formulário para anotar o que chegou ou contar o que tem.
void renderizarAbaEstoque(StringBuffer buffer, DadosTelaPainel dados) {
  final itens = dados.estoque!.itens;
  if (itens.isEmpty) {
    escreverVazio(
      buffer,
      titulo: 'Nenhum produto cadastrado ainda',
      textoHtml: 'O saldo aparece aqui depois que você cadastra o produto.',
      acaoHtml:
          '<a class="cc-btn cc-btn--principal" href="${linkDaAba('cadastros', parametros: const {'ver': 'produtos'})}">Cadastrar produto</a>',
    );
    return;
  }
  final contando = dados.contagensDoProduto != null;
  buffer.writeln('<div class="cc-grid-2 cc-grid-lista">');
  _saldo(buffer, itens, dados.hoje!, contando: contando);
  if (contando) {
    escreverContagem(buffer, dados);
  } else {
    _formularioEntrada(buffer, dados);
  }
  buffer.writeln('</div>');
}

bool _pedeAtencao(ItemEstoqueInsumo item) => switch (item.situacao) {
  SituacaoEstoque.disponivel || SituacaoEstoque.semUso => false,
  SituacaoEstoque.estoqueBaixo ||
  SituacaoEstoque.faltaRepor ||
  SituacaoEstoque.semEntradaInformada => true,
};

void _saldo(
  StringBuffer buffer,
  List<ItemEstoqueInsumo> itens,
  DateTime hoje, {
  required bool contando,
}) {
  final atencao = itens.where(_pedeAtencao).length;
  buffer.writeln('''
<section aria-label="Saldo dos produtos">
  <div class="cc-stock-toolbar cc-no-print">
    <div class="cc-field">
      <label class="cc-label" for="filtro_texto_estoque">Buscar produto</label>
      <input id="filtro_texto_estoque" class="cc-input" type="search" data-filtra="tabela_estoque">
    </div>
    <div class="cc-chip-list" role="group" aria-label="Mostrar">
      <button type="button" class="cc-chip-btn" data-filtro-estoque="todos" aria-pressed="true">Todos (${itens.length})</button>
      <button type="button" class="cc-chip-btn" data-filtro-estoque="alerta" aria-pressed="false">Faltando ou acabando ($atencao)</button>
    </div>
  </div>
  <div class="cc-table-scroll">
  <table class="cc-tabela cc-tabela--fichas" id="tabela_estoque">
    <thead><tr>
      <th>Produto</th>
      <th class="cc-num">Saldo</th>
      <th class="cc-num">Planejado</th>
      <th class="cc-num">Comprar</th>
      <th class="cc-no-print"><span class="cc-so-leitor">Contar ou anotar entrada</span></th>
    </tr></thead><tbody>''');
  for (final item in itens) {
    _linha(buffer, item, hoje, contando: contando);
  }
  buffer.writeln('''
    </tbody></table></div>
  <p class="cc-abaixo" data-sem-resultado="tabela_estoque" hidden>Nenhum produto com esse nome.</p>
  <p class="cc-subtext cc-abaixo">Saldo é o que entrou menos o que foi aplicado. Depois de uma contagem, ele parte do que foi contado. Planejado é a dose anotada que ainda não foi aplicada. Estoque baixo é quando sobra menos de 20% do que a fazenda comprou ou usou nos últimos 12 meses.</p>
</section>''');
}

/// De onde vem o saldo, em letra pequena.
String _deOndeVem(ItemEstoqueInsumo item, DateTime hoje) {
  final entrou = formatarNumeroBr(item.entradasFisicas);
  final usou = formatarNumeroBr(item.consumoAplicado);
  final contagem = item.contagem;
  if (contagem == null) {
    return 'entrou $entrou, usou $usou';
  }
  final data = formatarData(contagem.dia);
  final dia = contagem.dia.year == hoje.year ? data.substring(0, 5) : data;
  return item.entradasFisicas == 0 && item.consumoAplicado == 0
      ? 'contado em $dia'
      : 'contado em $dia: ${formatarNumeroBr(contagem.quantidade)}; '
            'depois entrou $entrou, usou $usou';
}

void _linha(
  StringBuffer buffer,
  ItemEstoqueInsumo item,
  DateTime hoje, {
  required bool contando,
}) {
  final alerta = _pedeAtencao(item);
  final insumo = item.insumo;
  final busca = '${insumo.nome} ${insumo.tipo} ${insumo.marca ?? ''}';
  final aviso = switch (item.situacao) {
    SituacaoEstoque.disponivel => '',
    SituacaoEstoque.faltaRepor => ' ${etiqueta(item.situacao.texto, Tom.erro)}',
    SituacaoEstoque.estoqueBaixo || SituacaoEstoque.semEntradaInformada =>
      ' ${etiqueta(item.situacao.texto, Tom.pendente)}',
    SituacaoEstoque.semUso => ' ${etiqueta(item.situacao.texto)}',
  };
  buffer.writeln(
    '<tr data-busca="${esc(busca)}"${alerta ? ' data-alerta="1"' : ''}>'
    '<td><strong>${esc(insumo.nome)}</strong>$aviso'
    '<small>${esc([insumo.tipo, ?insumo.marca].join(', '))}</small></td>',
  );
  if (item.unidadeBase == null) {
    final semConversao = item.entradasNaoConvertidas > 0
        ? 'Entrou em medida que não vira L nem kg (${formatarCompacto(item.entradasNaoConvertidas)})'
        : 'Ainda sem entrada e sem aplicação';
    buffer.writeln('<td colspan="3" class="cc-subtext">$semConversao</td>');
  } else {
    final u = esc(item.medida);
    final ruim = item.situacao == SituacaoEstoque.faltaRepor;
    buffer
      ..writeln(
        '<td class="cc-num" data-rotulo="Saldo"><strong${ruim ? ' class="cc-ruim"' : ''}>${formatarNumeroBr(item.saldoAtual)} $u</strong>'
        '<small>${_deOndeVem(item, hoje)}</small></td>',
      )
      ..writeln(
        item.reservadoPendente == 0
            ? '<td class="cc-num cc-subtext" data-rotulo="Planejado">0</td>'
            : '<td class="cc-num" data-rotulo="Planejado">${formatarNumeroBr(item.reservadoPendente)} $u</td>',
      )
      ..writeln(
        '<td class="cc-num" data-rotulo="Comprar">${item.sugestaoReposicao > 0 ? '${formatarNumeroBr(item.sugestaoReposicao)} $u' : ''}</td>',
      );
  }
  final medida = item.medida == 'kg' ? 'kg' : 'L';
  final nome = esc(insumo.nome);
  // Contando, o formulário de entrada não está na tela: o link vai até ele.
  final entrada = contando
      ? '<a class="cc-btn-nowrap" href="${linkDaAba('estoque', parametros: {'insumo_id': '${insumo.id}', 'medida': medida}, ancora: 'secao_entrada_galpao')}" '
            'aria-label="Anotar entrada de $nome">Anotar entrada</a>'
      : '<button type="button" class="cc-btn cc-btn--texto cc-btn-sm cc-btn-nowrap" '
            'data-preencher-estoque-id="${insumo.id}" data-preencher-estoque-un="$medida" '
            'aria-label="Anotar entrada de $nome">Anotar entrada</button>';
  buffer.writeln(
    '<td class="cc-no-print"><div class="cc-row-actions">'
    '<a href="${linkDeContar(insumo.id, medida)}" aria-label="Contar $nome">Contar</a> '
    '$entrada</div></td></tr>',
  );
}

void _formularioEntrada(StringBuffer buffer, DadosTelaPainel dados) {
  buffer.writeln('''
<section class="cc-ficha cc-no-print cc-grudado" id="secao_entrada_galpao">
  <h2 class="cc-section-title">Anotar entrada no galpão</h2>
  <form method="post" action="/acao/entrada-estoque" data-rascunho>
    <div class="cc-field">
      <label class="cc-label" for="est_insumo">Produto que chegou</label>
      <select id="est_insumo" class="cc-select" name="insumo_id" required>''');
  escreverOpcoes(
    buffer,
    dados.insumos,
    valor: (i) => i.id,
    texto: descreverInsumo,
    escolhida: dados.filtroInsumoId,
  );
  buffer.writeln('''
      </select>
    </div>
    <div class="cc-form-grid cc-form-grid--curto">
      <div class="cc-field">
        <label class="cc-label" for="est_qtd">Quantidade</label>
        <input id="est_qtd" class="cc-input" type="text" inputmode="decimal" name="quantidade" placeholder="Ex.: 20" required>
      </div>
      <div class="cc-field">
        <label class="cc-label" for="est_un">Medida</label>
        <select id="est_un" class="cc-select" name="unidade">''');
  escreverOpcoes(
    buffer,
    medidasDoGalpao,
    valor: (u) => u,
    texto: (u) => u,
    escolhida: dados.filtroMedida,
  );
  buffer.writeln('''
        </select>
      </div>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="est_obs">Observação (opcional)</label>
      <input id="est_obs" class="cc-input" type="text" name="observacao" placeholder="Ex.: compra da cooperativa">
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Anotar entrada</button>
  </form>
</section>''');
}
