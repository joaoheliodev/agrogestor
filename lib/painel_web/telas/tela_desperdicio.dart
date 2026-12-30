import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/galpao/contagem_galpao.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';

String _n(double valor) => formatarNumeroBr(valor);

/// Quantidade que passou do pedido: vazia quando não passou, ou passou tão
/// pouco que apareceria como 0.
String _aMais(double valor, String medida) =>
    _passou(valor) ? '<strong>${_n(valor)} $medida</strong>' : '';

bool _passou(double valor) => valor > 0 && _n(valor) != '0';

/// **Desperdício** (`/?aba=desperdicio`): o que saiu do galpão a mais do que
/// o agrônomo pediu, por produto, talhão e equipamento.
void renderizarAbaDesperdicio(StringBuffer buffer, DadosTelaPainel dados) {
  final rel = dados.desperdicio!;
  buffer.writeln('''
<div class="cc-stack">
<form method="get" action="/" class="cc-filtros cc-no-print">
  <input type="hidden" name="aba" value="desperdicio">
  ${campoSafra(dados, id: 'd_safra')}
  <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
</form>''');

  final faltas = rel.faltasNaContagem;
  if (rel.totaisGerais.isEmpty &&
      rel.reaplicacoesPorImprevisto.isEmpty &&
      faltas.isEmpty) {
    escreverVazio(
      buffer,
      titulo: 'Ainda não dá para medir o desperdício',
      textoHtml:
          'A conta usa a dose aplicada de verdade. Informe a dose no '
          '<a href="/?aba=historico">Histórico</a> ou escolha outra safra.',
    );
    buffer.writeln('</div>');
    return;
  }

  final reaplicacoes = rel.reaplicacoesPorImprevisto.values.fold<int>(
    0,
    (a, b) => a + b,
  );
  buffer.writeln('<dl class="cc-resumo">');
  for (final t in rel.totaisGerais.values) {
    final u = esc(t.unidade.split('/').first);
    buffer.writeln(
      '<div><dt>A mais em ${u == 'L' ? 'líquidos' : 'sólidos'}</dt>'
      '<dd${_passou(t.volumeDesperdicado) ? ' class="cc-ruim"' : ''}>${_n(t.volumeDesperdicado)} $u'
      '<small>${formatarNumero(t.percentual, 1)}% acima do pedido, de ${_n(t.totalRealizado)} $u aplicados</small></dd></div>',
    );
  }
  if (reaplicacoes > 0) {
    buffer.writeln(
      '<div><dt>Reaplicações</dt><dd>$reaplicacoes<small>por chuva ou outro imprevisto</small></dd></div>',
    );
  }
  if (faltas.isNotEmpty) {
    final quanto = [
      for (final medida in const ['L', 'kg'])
        if (faltas.where((f) => f.contagem.medida == medida) case final delas
            when delas.isNotEmpty)
          '${_n(delas.fold(0, (soma, f) => soma + f.faltou))} $medida',
    ];
    buffer.writeln(
      '<div><dt>Faltou na contagem</dt><dd class="cc-ruim">${quanto.join(' e ')}'
      '<small>em ${faltas.length} ${plural(faltas.length, 'contagem', 'contagens')} do galpão</small></dd></div>',
    );
  }
  buffer.writeln('</dl>');

  _porProduto(buffer, rel);
  _porTalhao(buffer, rel);
  _porEquipamentoEMotivo(buffer, rel);
  _naContagem(buffer, faltas, dados.insumos);
  buffer.writeln('</div>');
}

void _porProduto(StringBuffer buffer, RelatorioDesperdicio rel) {
  if (rel.porInsumo.isEmpty) {
    return;
  }
  final maior = rel.porInsumo.fold<double>(
    0,
    (m, d) => d.desperdicado > m ? d.desperdicado : m,
  );
  buffer.writeln(
    '''
<section aria-labelledby="titulo-desp-produto">
  <div class="cc-table-header"><h2 id="titulo-desp-produto">Por produto</h2></div>
  <div class="cc-table-scroll"><table class="cc-tabela">
    <thead><tr><th>Produto</th><th class="cc-num">Pedido</th><th class="cc-num">Aplicado</th>
    <th class="cc-num">A mais</th><th class="cc-num">%</th><th class="cc-table-bar-cell"><span class="cc-so-leitor">Tamanho</span></th></tr></thead><tbody>''',
  );
  for (final d in rel.porInsumo) {
    final u = esc(d.unidade.texto.split('/').first);
    final aviso = d.ocorrenciasCriticas > 0
        ? '<small class="cc-ruim">${d.ocorrenciasCriticas} ${plural(d.ocorrenciasCriticas, 'vez', 'vezes')} acima da tolerância</small>'
        : '';
    final largura = larguraPercentual(d.desperdicado, maior);
    buffer.writeln(
      '<tr><td><strong>${esc(d.insumo.nome)}</strong>$aviso</td>'
      '<td class="cc-num">${_n(d.previsto)} $u</td>'
      '<td class="cc-num">${_n(d.realizado)} $u</td>'
      '<td class="cc-num">${_aMais(d.desperdicado, u)}</td>'
      '<td class="cc-num">${_passou(d.desperdicado) ? '${formatarNumero(d.percentual, 1)}%' : ''}</td>'
      '<td class="cc-table-bar-cell"><span class="cc-table-bar-track"><span class="cc-table-bar-fill cc-fill-3" style="width:${largura.toStringAsFixed(1)}%"></span></span></td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div></section>');
}

void _porTalhao(StringBuffer buffer, RelatorioDesperdicio rel) {
  if (rel.porTalhao.isEmpty) {
    return;
  }
  buffer.writeln(
    '''
<section aria-labelledby="titulo-desp-talhao">
  <div class="cc-table-header"><h2 id="titulo-desp-talhao">Por talhão</h2></div>
  <div class="cc-table-scroll"><table class="cc-tabela">
    <thead><tr><th>Talhão</th>
    <th class="cc-num">Líquido pedido</th><th class="cc-num">Líquido aplicado</th><th class="cc-num">A mais</th>
    <th class="cc-num">Sólido pedido</th><th class="cc-num">Sólido aplicado</th><th class="cc-num">A mais</th></tr></thead><tbody>''',
  );
  for (final t in rel.porTalhao) {
    buffer.writeln(
      '<tr><td><strong>${esc(t.talhao.nome)}</strong>'
      '<small>${esc(t.talhao.area.nome)}, ${formatarNumeroBr(t.talhao.hectares)} ha</small></td>'
      '<td class="cc-num">${_n(t.previstoLitros)} L</td>'
      '<td class="cc-num">${_n(t.realizadoLitros)} L</td>'
      '<td class="cc-num">${_aMais(t.desperdicadoLitros, 'L')}</td>'
      '<td class="cc-num">${_n(t.previstoKg)} kg</td>'
      '<td class="cc-num">${_n(t.realizadoKg)} kg</td>'
      '<td class="cc-num">${_aMais(t.desperdicadoKg, 'kg')}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div></section>');
}

void _porEquipamentoEMotivo(StringBuffer buffer, RelatorioDesperdicio rel) {
  final motivos = [
    for (final m in MotivoReaplicacao.values)
      if ((rel.reaplicacoesPorImprevisto[m] ?? 0) > 0)
        (texto: m.texto, vezes: rel.reaplicacoesPorImprevisto[m]!),
  ];
  if (rel.porEquipamento.isEmpty && motivos.isEmpty) {
    return;
  }
  buffer.writeln('<div class="cc-grid-2">');
  if (rel.porEquipamento.isNotEmpty) {
    buffer.writeln(
      '''
<section aria-labelledby="titulo-desp-equip">
  <div class="cc-table-header"><h2 id="titulo-desp-equip">Por equipamento</h2></div>
  <div class="cc-table-scroll"><table class="cc-tabela">
    <thead><tr><th>Equipamento</th><th class="cc-num">Aplicações</th><th class="cc-num">Líquido a mais</th><th class="cc-num">Sólido a mais</th></tr></thead><tbody>''',
    );
    for (final e in rel.porEquipamento) {
      buffer.writeln(
        '<tr><td><strong>${esc(e.tipo)}</strong></td><td class="cc-num">${e.aplicacoes}</td>'
        '<td class="cc-num">${_aMais(e.desperdicadoLitros, 'L')}</td>'
        '<td class="cc-num">${_aMais(e.desperdicadoKg, 'kg')}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div></section>');
  }
  if (motivos.isNotEmpty) {
    buffer.writeln('''
<section aria-labelledby="titulo-desp-motivo">
  <div class="cc-table-header"><h2 id="titulo-desp-motivo">Por que precisou reaplicar</h2></div>
  <ul class="cc-lista">''');
    for (final m in motivos) {
      buffer.writeln(
        '<li><span>${esc(m.texto)}</span><span class="cc-num">${m.vezes} ${plural(m.vezes, 'vez', 'vezes')}</span></li>',
      );
    }
    buffer.writeln('</ul></section>');
  }
  buffer.writeln('</div>');
}

/// O que faltou quando o galpão foi contado.
void _naContagem(
  StringBuffer buffer,
  List<ContagemConferida> faltas,
  List<Insumo> insumos,
) {
  if (faltas.isEmpty) {
    return;
  }
  final nomes = {for (final i in insumos) i.id: i.nome};
  buffer.writeln(
    '''
<section aria-labelledby="titulo-desp-contagem">
  <div class="cc-table-header"><h2 id="titulo-desp-contagem">Faltou na contagem do galpão</h2></div>
  <div class="cc-table-scroll"><table class="cc-tabela">
    <thead><tr><th>Produto</th><th class="cc-num">O sistema dizia</th><th class="cc-num">Contou</th><th class="cc-num">Faltou</th></tr></thead><tbody>''',
  );
  for (final f in faltas) {
    final c = f.contagem;
    buffer.writeln(
      '<tr><td><strong>${esc(nomes[c.insumoId])}</strong><small>contado em ${formatarData(c.dia)}</small></td>'
      '<td class="cc-num">${_n(f.esperado!)} ${c.medida}</td>'
      '<td class="cc-num">${_n(c.quantidade)} ${c.medida}</td>'
      '<td class="cc-num"><strong>${_n(f.faltou)} ${c.medida}</strong></td></tr>',
    );
  }
  buffer.writeln('''
  </tbody></table></div>
  <p class="cc-subtext cc-abaixo">Pode ser dose maior que a anotada, produto que vazou ou serviço que ninguém anotou. Quando a anotação que faltava chega, a falta some daqui.</p>
</section>''');
}
