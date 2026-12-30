/// O que **Lançar** e a aprovação da colheita do celular têm igual. A conta ao
/// vivo é a mesma nas duas (`form[data-colheita]` no `ui-shell.js`).
library;

import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';

/// Um talhão da lista. Leva junto o peso e o valor do alqueire dele, em
/// `dia:peso:valor`, do mais novo para o mais antigo.
String opcaoDeTalhao(
  Talhao talhao,
  Iterable<MedidaAlqueire> medidas, {
  required bool escolhido,
}) {
  final dele = [
    for (final m in medidas)
      if (m.talhaoId == talhao.id)
        '${dataIso(m.valeDesde)}:${m.pesoKg ?? ''}:${m.valor ?? ''}',
  ].join(' ');
  return '<option value="${talhao.id}"${escolhido ? ' selected' : ''} '
      'data-medidas="$dele">${esc(talhao.nome)} (${esc(talhao.area.nome)})</option>';
}

/// A escolha entre alqueires e quilos da balança.
void escreverEmQueMedida(StringBuffer buffer, {required bool emQuilos}) {
  buffer.writeln('''
<fieldset class="cc-area-group">
  <legend class="cc-area-group__legend">Os números são</legend>
  <div class="cc-check-grid cc-check-grid--curto">
    <label class="cc-check-card"><input type="radio" name="em" value="alqueires"${emQuilos ? '' : ' checked'}><span>Alqueires</span></label>
    <label class="cc-check-card"><input type="radio" name="em" value="quilos"${emQuilos ? ' checked' : ''}><span>Quilos da balança</span></label>
  </div>
</fieldset>''');
}

String nomeDaMedida({required bool emQuilos}) =>
    emQuilos ? 'Quilos' : 'Alqueires';

/// Quanto uma pessoa colheu e, em quilos, quantos alqueires isso dá.
String campoDoQuanto(
  String id, {
  required String nome,
  double? quanto,
  double? emAlqueires,
  bool soClt = false,
}) =>
    '<input id="$id" class="cc-input cc-input--numero" type="text" '
    'inputmode="decimal" name="$nome" autocomplete="off" '
    'value="${quanto == null ? '' : quantidadeBr(quanto, 2)}" data-quanto${soClt ? ' data-so-clt' : ''}>'
    '<small data-em-alqueires${emAlqueires == null ? ' hidden' : ''}>'
    '${emAlqueires == null ? '' : '${quantidadeBr(emAlqueires, 2)} alq.'}</small>';

/// "1 alqueire deste talhão: 34 kg, R$ 32,00", com o que já se sabe.
String medidaDoTalhaoHtml(MedidaDoDia medida) {
  final sabe = [
    if (medida.pesoKg case final peso?) '${quantidadeBr(peso, 2)} kg',
    if (medida.valor case final valor?) reais(valor),
  ];
  return '<p class="cc-selection-summary" data-medida-do-dia${sabe.isEmpty ? ' hidden' : ''}>'
      '1 alqueire deste talhão: ${esc(sabe.join(', '))}</p>';
}

/// O aviso de que a conta ainda não fecha. [podeAssim] diz que dá para seguir
/// mesmo assim: "Pode salvar assim".
String faltaMedidaHtml(String podeAssim, {List<String> falta = const []}) =>
    '<p class="cc-abaixo" data-falta-medida${falta.isEmpty ? ' hidden' : ''}>'
    'Falta o <span data-o-que-falta>${falta.join(' e o ')}</span> do alqueire '
    'deste talhão. $podeAssim: a conta sai quando você preencher em '
    '<a href="${linkDaColheita('medidas')}">Peso e valor</a>.</p>';
