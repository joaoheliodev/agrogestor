import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/drone.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// A calda da aplicação inteira, para quando foi um equipamento só ou ninguém
/// sabe quanto cada um fez.
String campoCaldaUnica({
  required String id,
  required String valor,
  required String exemplo,
}) =>
    '''
<div class="cc-field cc-campo-curto" data-calda-unica>
  <label class="cc-label" for="$id">Calda por hectare (L)</label>
  <input id="$id" class="cc-input" type="text" inputmode="decimal" name="taxa" value="${esc(valor)}" placeholder="$exemplo" required>
</div>''';

/// Quanto cada equipamento fez e a calda dele. Aparece no lugar da
/// [campoCaldaUnica] quando há mais de um marcado (ui-shell.js). Sem
/// JavaScript fica escondido, e vale a calda única.
void escreverDivisaoDosEquipamentos(
  StringBuffer buffer,
  List<Aplicador> aplicadores,
) {
  if (aplicadores.length < 2) {
    return;
  }
  buffer.writeln('''
<fieldset class="cc-area-group" data-divisao hidden>
  <legend class="cc-label">Quanto cada equipamento fez</legend>
  <div class="cc-divisao" data-divisao-tabela>
    <table class="cc-tabela cc-tabela--linhas cc-tabela--fichas">
      <thead><tr><th>Equipamento</th><th>Fez (ha)</th><th data-so-calda>Calda (L/ha)</th><th class="cc-num">Viagens</th></tr></thead>
      <tbody>''');
  for (final a in aplicadores) {
    final nome = esc(a.nome);
    buffer.writeln(
      '<tr data-equipamento="${a.id}" hidden>'
      '<td><strong>$nome</strong></td>'
      '<td data-rotulo="Fez (ha)"><input class="cc-input cc-input--numero" type="text" inputmode="decimal" '
      'name="fez_${a.id}" aria-label="Hectares que fez: $nome" required disabled></td>'
      '<td data-rotulo="Calda (L/ha)" data-so-calda><input class="cc-input cc-input--numero" type="text" inputmode="decimal" '
      'name="calda_${a.id}" aria-label="Calda por hectare: $nome" placeholder="Ex.: ${a is Drone ? 10 : 200}" required disabled></td>'
      '<td class="cc-num" data-rotulo="Viagens" data-viagens></td></tr>',
    );
  }
  buffer.writeln('''
      </tbody>
    </table>
    <p class="cc-ajuda-campo cc-abaixo" data-soma-da-divisao role="status"></p>
  </div>
  <label class="cc-check-card">
    <input type="checkbox" name="sem_divisao" value="sim">
    <span>Não sei quanto cada um fez. Vou pôr uma calda só.</span>
  </label>
</fieldset>''');
}

/// O que o navegador precisa saber de cada equipamento para contar as viagens.
String capacidadeDoEquipamento(Aplicador a) => [
  if (a.capacidadeMaximaL case final litros?) ' data-capacidade-l="$litros"',
  if (a.capacidadeMaximaKg case final quilos?) ' data-capacidade-kg="$quilos"',
].join();
