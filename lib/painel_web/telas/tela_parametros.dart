import 'dart:convert';

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';

const _htmlEsc = HtmlEscape();
String _esc(Object? valor) => _htmlEsc.convert(valor?.toString() ?? '');

/// Dados da aba **Parâmetros**.
class DadosTelaParametros {
  final ParametrosOperacionais parametros;
  final String origem;

  const DadosTelaParametros({required this.parametros, required this.origem});
}

/// Renderiza a aba **Parâmetros da Fazenda** com explicação simples de cada
/// valor (mesmos textos do terminal) e formulário de alteração.
void renderizarAbaParametros(StringBuffer buffer, DadosTelaParametros tela) {
  final p = tela.parametros;
  final tolerancia = formatarCompacto(p.toleranciaSobredosePercentual);
  final chuva = formatarCompacto(p.limiteChuvaHoras);
  final fator = formatarCompacto(p.fatorCompra, 4);

  buffer.writeln(
    '<section class="cc-kpi-grid" aria-label="Parâmetros em uso">',
  );
  buffer.writeln(
    '<article class="cc-kpi">'
    '<p class="cc-kpi-label">Tolerância de sobredose</p>'
    '<p class="cc-kpi-value cc-mono">${_esc(tolerancia)}%</p>'
    '<p class="cc-kpi-helper">Excesso aceito acima da dose prevista (quem define é o agrônomo).</p>'
    '</article>',
  );
  buffer.writeln(
    '<article class="cc-kpi">'
    '<p class="cc-kpi-label">Limite da chuva</p>'
    '<p class="cc-kpi-value cc-mono">${_esc(chuva)} h</p>'
    '<p class="cc-kpi-helper">Reaplicar se chover em menos de ${_esc(chuva)} h depois de aplicar.</p>'
    '</article>',
  );
  buffer.writeln(
    '<article class="cc-kpi">'
    '<p class="cc-kpi-label">Fator de compra</p>'
    '<p class="cc-kpi-value cc-mono">${_esc(fator)}</p>'
    '<p class="cc-kpi-helper">Multiplica a quantidade a comprar (ex.: 0,95 compra 5% a menos).</p>'
    '</article>',
  );
  buffer.writeln('</section>');

  buffer.writeln('<section class="cc-tile" style="max-width:44rem;">');
  buffer.writeln('<h2 class="cc-section-title">Alterar parâmetros</h2>');
  buffer.writeln(
    '<p class="cc-section-subtitle">O que você salvar aqui passa a valer na '
    'hora (sem reiniciar), inclusive ao aprovar lançamentos do celular. '
    'Guardado em: ${_esc(tela.origem)}.</p>',
  );
  buffer.writeln('''
    <form method="post" action="/acao/parametros/salvar">
      <div class="cc-field">
        <label class="cds--label" for="par_tolerancia">Tolerância de sobredose (%)</label>
        <input id="par_tolerancia" class="cc-input cc-mono" type="text" name="tolerancia" inputmode="decimal" value="${_esc(tolerancia)}" required>
        <p class="cds--form__helper-text">Só um exemplo inicial (10%): quem define o valor aceitável é o agrônomo. Zero significa nenhum excesso.</p>
      </div>
      <div class="cc-field">
        <label class="cds--label" for="par_chuva">Limite da chuva (horas)</label>
        <input id="par_chuva" class="cc-input cc-mono" type="text" name="limite_chuva" inputmode="decimal" value="${_esc(chuva)}" required>
        <p class="cds--form__helper-text">Se chover em menos horas que isso após aplicar, o sistema marca como reaplicação por chuva.</p>
      </div>
      <div class="cc-field">
        <label class="cds--label" for="par_fator">Fator de compra</label>
        <input id="par_fator" class="cc-input cc-mono" type="text" name="fator_compra" inputmode="decimal" value="${_esc(fator)}" required>
        <p class="cds--form__helper-text">0,95 significa comprar 5% a menos que o cálculo bruto. Precisa ser maior que zero.</p>
      </div>
      <button type="submit" class="cds--btn cds--btn--primary cc-btn">Salvar parâmetros</button>
    </form>
  ''');
  buffer.writeln('</section>');
}
