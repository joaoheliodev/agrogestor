import 'package:caderno_fazenda/logica/normalizacao_dose.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';

/// **Talhão e safra** (`/?aba=consumo`): quanto de produto foi para cada
/// talhão em cada safra.
void renderizarAbaConsumo(StringBuffer buffer, DadosTelaPainel dados) {
  final itens = dados.consumoTalhaoSafra!;
  buffer.writeln('<div class="cc-stack">');
  buffer.writeln('''
<form method="get" action="/" class="cc-filtros cc-no-print">
  <input type="hidden" name="aba" value="consumo">
  ${campoSafra(dados, id: 'f_safra')}
  <div class="cc-field">
    <label class="cc-label" for="f_area">Área da fazenda</label>
    <select id="f_area" class="cc-select" name="area_id">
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

  if (itens.isEmpty) {
    escreverVazio(
      buffer,
      titulo: 'Nenhuma aplicação nesta escolha',
      textoHtml: 'Escolha outra safra ou outra área.',
    );
    buffer.writeln('</div>');
    return;
  }

  var maiorL = 0.0;
  var maiorKg = 0.0;
  var totalL = 0.0;
  var totalKg = 0.0;
  var aplicacoes = 0;
  for (final c in itens) {
    if (c.totalAplicadoLitros > maiorL) maiorL = c.totalAplicadoLitros;
    if (c.totalAplicadoKg > maiorKg) maiorKg = c.totalAplicadoKg;
    totalL += c.totalAplicadoLitros;
    totalKg += c.totalAplicadoKg;
    aplicacoes += c.quantidadeAplicacoes;
  }
  final variasSafras = itens.any((c) => c.safra != itens.first.safra);

  buffer.writeln('''
<section aria-label="Quanto foi aplicado em cada talhão">
  <div class="cc-table-scroll"><table class="cc-tabela">
    <thead><tr>
      ${variasSafras ? '<th>Safra</th>' : ''}
      <th>Talhão</th>
      <th class="cc-num">Aplicações</th>
      <th class="cc-num">Líquidos</th>
      <th class="cc-num">Sólidos</th>
      <th>Produtos</th>
    </tr></thead><tbody>''');
  for (final c in itens) {
    buffer.writeln(
      '<tr>${variasSafras ? '<td>${esc(c.safra)}</td>' : ''}'
      '<td><strong>${esc(c.talhao.nome)}</strong>'
      '<small>${esc(c.talhao.area.nome)}, ${formatarNumeroBr(c.talhao.hectares)} ha</small></td>'
      '<td class="cc-num">${c.quantidadeAplicacoes}</td>'
      '${_volume(c.totalAplicadoLitros, c.mediaLitrosPorHa, 'L', maiorL)}'
      '${_volume(c.totalAplicadoKg, c.mediaKgPorHa, 'kg', maiorKg)}'
      '<td>${_produtos(c)}</td></tr>',
    );
  }
  buffer.writeln('''
    </tbody><tfoot><tr>
      <th${variasSafras ? ' colspan="2"' : ''}>Total</th>
      <td class="cc-num">${formatarNumeroBr(aplicacoes)}</td>
      <td class="cc-num">${formatarNumeroBr(totalL)} L</td>
      <td class="cc-num">${formatarNumeroBr(totalKg)} kg</td>
      <td></td>
    </tr></tfoot></table></div>
  <p class="cc-subtext cc-abaixo">Uma aplicação em dois talhões conta uma vez em cada um. Só entra a dose que já foi aplicada.</p>
</section>
</div>''');
}

String _volume(double total, double porHa, String medida, double maior) {
  if (total == 0) {
    return '<td class="cc-num cc-subtext">0</td>';
  }
  final largura = larguraPercentual(total, maior).toStringAsFixed(1);
  return '<td class="cc-num">${formatarNumeroBr(total)} $medida'
      '<small>${escreverDose(porHa)} $medida/ha</small>'
      '<span class="cc-table-bar-track"><span class="cc-table-bar-fill" style="width:$largura%"></span></span></td>';
}

String _produtos(ConsumoTalhaoSafra c) {
  final linhas = [
    for (final i in c.insumos)
      if (i.quantidadeAplicada > 0)
        '${esc(i.insumo.nome)}: ${formatarNumeroBr(i.quantidadeAplicada)} ${i.unidade.texto.split('/').first}',
  ];
  if (linhas.length <= 3) {
    return linhas.join('<br>');
  }
  return '<details><summary>${linhas.length} produtos</summary>${linhas.join('<br>')}</details>';
}
