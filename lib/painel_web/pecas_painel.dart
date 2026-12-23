/// Peças de HTML usadas por mais de uma tela do painel.
library;

import 'dart:convert';

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';

const _htmlEscape = HtmlEscape();

/// Texto pronto para entrar no HTML.
String esc(Object? valor) => _htmlEscape.convert(valor?.toString() ?? '');

/// O tom de um aviso ou etiqueta. A cor quer dizer sempre a mesma coisa:
/// verde deu certo, amarelo está pendente, vermelho está errado ou em falta.
enum Tom {
  neutro('info', ''),
  certo('success', ''),
  pendente('warning', ' cc-tag--pendente'),
  erro('error', ' cc-tag--erro');

  const Tom(this._aviso, this._etiqueta);

  final String _aviso;
  final String _etiqueta;
}

/// Etiqueta curta, só para o que foge do normal. O que está em ordem não
/// ganha etiqueta: numa lista em que toda linha diz "Ativo", nada se destaca.
String etiqueta(String texto, [Tom tom = Tom.neutro]) =>
    '<span class="cc-tag${tom._etiqueta}">${esc(texto)}</span>';

/// Um aviso no alto da tela ou dentro de uma seção.
void escreverAviso(
  StringBuffer buffer, {
  required Tom tom,
  required String titulo,
  String detalheHtml = '',
}) {
  final icone = switch (tom) {
    Tom.neutro => iconeInfo,
    Tom.certo => iconeSucesso,
    Tom.pendente => iconeAlerta,
    Tom.erro => iconeErro,
  };
  buffer.writeln('''
  <div class="cc-aviso cc-aviso--${tom._aviso}" role="${tom == Tom.erro ? 'alert' : 'status'}">
    $icone
    <div>
      <p class="cc-aviso__titulo">${esc(titulo)}</p>
      ${detalheHtml.isEmpty ? '' : '<p class="cc-aviso__detalhe">$detalheHtml</p>'}
    </div>
  </div>''');
}

/// Lista vazia: diz o que falta e como começar.
void escreverVazio(
  StringBuffer buffer, {
  required String titulo,
  String textoHtml = '',
  String acaoHtml = '',
}) {
  buffer.writeln('''
  <div class="cc-empty-state">
    <h2 class="cc-empty-state__title">${esc(titulo)}</h2>
    ${textoHtml.isEmpty ? '' : '<p class="cc-empty-state__desc">$textoHtml</p>'}
    $acaoHtml
  </div>''');
}

/// Endereço de uma aba do painel, já escapado para o HTML. Parâmetro nulo ou
/// vazio fica de fora.
String linkDaAba(
  String aba, {
  Map<String, String?> parametros = const {},
  String? ancora,
}) {
  final uri = Uri(
    path: '/',
    queryParameters: {
      'aba': aba,
      for (final MapEntry(:key, :value) in parametros.entries)
        if (value != null && value.isNotEmpty) key: value,
    },
    fragment: ancora,
  );
  return esc(uri.toString());
}

/// Endereço de uma aplicação no Histórico.
String linkDaAplicacao(int? id) =>
    linkDaAba('historico', parametros: {'aplicacao_id': '$id'});

/// Anterior e próxima, quando a lista não cabe numa página só.
void escreverPaginas(
  StringBuffer buffer, {
  required int pagina,
  required int totalPaginas,
  required String Function(int pagina) link,
  String anterior = 'Mais novas',
  String proxima = 'Mais antigas',
}) {
  if (totalPaginas <= 1) {
    return;
  }
  buffer.writeln('<nav class="cc-paginas" aria-label="Páginas">');
  if (pagina > 1) {
    buffer.writeln(
      '<a class="cc-btn cc-btn--secundario cc-btn-sm" href="${link(pagina - 1)}">$anterior</a>',
    );
  }
  buffer.writeln('<span>Página $pagina de $totalPaginas</span>');
  if (pagina < totalPaginas) {
    buffer.writeln(
      '<a class="cc-btn cc-btn--secundario cc-btn-sm" href="${link(pagina + 1)}">$proxima</a>',
    );
  }
  buffer.writeln('</nav>');
}

/// Abas dentro de uma tela (ex.: os cadastros por tipo).
void escreverAbas(
  StringBuffer buffer, {
  required String rotulo,
  required Iterable<({String href, String texto, bool atual})> abas,
}) {
  buffer
    ..writeln('<nav class="cc-tabs-bar" aria-label="${esc(rotulo)}">')
    ..writeln('<ul class="cc-tabs-nav">');
  for (final aba in abas) {
    buffer.writeln(
      '<li><a class="cc-tabs-link" href="${aba.href}"'
      '${aba.atual ? ' aria-current="page"' : ''}>${esc(aba.texto)}</a></li>',
    );
  }
  buffer.writeln('</ul></nav>');
}

/// As opções de um `<select>`, com a [escolhida] marcada.
void escreverOpcoes<T>(
  StringBuffer buffer,
  Iterable<T> itens, {
  required Object? Function(T item) valor,
  required String Function(T item) texto,
  Object? escolhida,
}) {
  for (final item in itens) {
    final v = valor(item);
    buffer.writeln(
      '<option value="${esc(v)}"${v == escolhida ? ' selected' : ''}>${esc(texto(item))}</option>',
    );
  }
}

/// A caixa "Conferi": só aparece depois que o servidor achou um valor fora do
/// comum e pediu para a pessoa olhar de novo.
String caixaConferi({required bool mostrar, required String texto}) => mostrar
    ? '<label class="cc-check-card cc-conferi">'
          '<input type="checkbox" name="confirmado" value="sim">'
          '<span>${esc(texto)}</span></label>'
    : '';

/// Largura da barra em porcento, com um mínimo para o valor pequeno aparecer.
double larguraPercentual(double valor, double maximo) {
  if (maximo <= 0 || valor <= 0) {
    return 0;
  }
  return (valor / maximo * 100).clamp(2.0, 100.0);
}

/// O andamento de um serviço no talhão, desenhado como uma rua de café: cada
/// ponto é um pé, cheio quando já foi feito. O texto ao lado traz a conta.
String ruaDeCafe({required double percentual, required String rotulo}) {
  final largura = percentual.clamp(0.0, 100.0).toStringAsFixed(1);
  return '<span class="cc-rua" style="--feito:$largura%" role="progressbar" '
      'aria-valuenow="${percentual.round()}" aria-valuemin="0" '
      'aria-valuemax="100" aria-label="${esc(rotulo)}"></span>'
      '<span class="cc-linha-2">${esc(rotulo)}</span>';
}

/// Quanto foi feito num talhão: a rua de café quando dá para comparar com as
/// plantas do talhão; só o total quando não dá.
String andamentoHtml(ItemAndamentoTalhao item) {
  final unidade = item.unidade;
  final percentual = item.percentual;
  if (item.mostrarBarra && percentual != null) {
    return ruaDeCafe(
      percentual: percentual,
      rotulo:
          '${formatarNumeroBr(item.feito)} de '
          '${formatarNumeroBr(item.plantas!, maximoCasas: 0)} $unidade, '
          '${percentual.round()}%',
    );
  }
  if (!item.temQuantidade || unidade == null || item.feito == 0) {
    return '<span class="cc-subtext">Sem quantidade anotada</span>';
  }
  return '${formatarNumeroBr(item.feito)} ${esc(unidade)}';
}

/// "Chico1, Chico2 e mais 3": os nomes sem tomar a linha inteira.
String nomesResumidos(Iterable<String> nomes, {int limite = 3}) {
  final lista = nomes.toList();
  if (lista.length <= limite) {
    return lista.join(', ');
  }
  return '${lista.take(limite).join(', ')} e mais ${lista.length - limite}';
}

/// Os talhões para marcar, agrupados pela área em que ficam.
///
/// Com [filtravel], o `ui-shell.js` mostra só os da área escolhida e soma os
/// hectares marcados.
void escreverTalhoesPorArea(
  StringBuffer buffer,
  List<Talhao> talhoes, {
  required Set<int> marcados,
  required String nomeCampo,
  bool filtravel = false,
}) {
  final grupos = <String, ({int? areaId, List<Talhao> itens})>{};
  for (final t in talhoes) {
    final chave = '${t.area.id ?? t.area.nome}';
    grupos
        .putIfAbsent(chave, () => (areaId: t.area.id, itens: []))
        .itens
        .add(t);
  }
  for (final grupo in grupos.values) {
    final attr = filtravel && grupo.areaId != null
        ? ' data-area-group="${grupo.areaId}"'
        : '';
    buffer
      ..writeln('<fieldset class="cc-area-group"$attr>')
      ..writeln(
        '<legend class="cc-area-group__legend">${esc(grupo.itens.first.area.nome)}</legend>',
      )
      ..writeln('<div class="cc-check-grid">');
    for (final t in grupo.itens) {
      final checked = marcados.contains(t.id) ? ' checked' : '';
      final attrHa = filtravel
          ? ' data-talhao-nome="${esc(t.area.nome)} / ${esc(t.nome)}" '
                'data-talhao-ha="${t.hectares}"'
          : '';
      buffer.writeln(
        '<label class="cc-check-card">'
        '<input type="checkbox" name="$nomeCampo" value="${t.id}"$checked$attrHa>'
        '<span>${esc(t.nome)} (${formatarNumero(t.hectares)} ha)</span>'
        '</label>',
      );
    }
    buffer.writeln('</div></fieldset>');
  }
}

const String iconeAlerta =
    '<svg class="cc-aviso__icone" width="22" height="22" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">'
    '<path d="M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm-.8 4h1.6v6.5H9.2V5zm.8 10.5c-.6 0-1.1-.5-1.1-1.1s.5-1.1 1.1-1.1 1.1.5 1.1 1.1-.5 1.1-1.1 1.1z"/>'
    '</svg>';

const String iconeSucesso =
    '<svg class="cc-aviso__icone" width="22" height="22" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">'
    '<path d="M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm-1.4 13L4.4 9.8l1.1-1.1 3.1 3.1 6-6 1.1 1.1-7.1 7.1z"/>'
    '</svg>';

const String iconeErro =
    '<svg class="cc-aviso__icone" width="22" height="22" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">'
    '<path d="M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm3.5 11.4l-1.1 1.1L10 11.1l-2.4 2.4-1.1-1.1L8.9 10 6.5 7.6l1.1-1.1L10 8.9l2.4-2.4 1.1 1.1L11.1 10l2.4 2.4z"/>'
    '</svg>';

const String iconeInfo =
    '<svg class="cc-aviso__icone" width="22" height="22" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">'
    '<path d="M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm-.8 4h1.6v1.8H9.2V5zm0 3.5h1.6V15H9.2V8.5z"/>'
    '</svg>';
