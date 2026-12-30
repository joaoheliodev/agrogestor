import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/drone.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// Os litros de calda da aplicação inteira, para quando foi um equipamento só ou
/// ninguém sabe quanto cada um fez. A calda por hectare aparece embaixo
/// (ui-shell.js), e quem grava faz a conta de novo.
String campoCaldaTotal({required String id, required String valor}) =>
    '''
<div class="cc-field" data-calda-unica>
  <label class="cc-label" for="$id">Total de calda, água mais produto (L)</label>
  <input id="$id" class="cc-input cc-campo-curto" type="text" inputmode="decimal" name="calda_total" value="${esc(valor)}" placeholder="Ex.: 600" aria-describedby="por_ha_$id" required>
  <p id="por_ha_$id" class="cc-ajuda-campo" data-calda-por-ha role="status"></p>
</div>''';

/// Quantos hectares cada equipamento fez e os litros de calda que gastou. A tela
/// mostra quanto dá por hectare. Aparece no lugar do total quando há mais de um
/// marcado (ui-shell.js). Sem JavaScript fica escondido, e vale o total.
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
      <thead><tr><th>Equipamento</th><th>Fez (ha)</th><th data-so-calda>Calda (L)</th><th class="cc-num" data-so-calda>L/ha</th><th class="cc-num">Viagens</th></tr></thead>
      <tbody>''');
  for (final a in aplicadores) {
    final nome = esc(a.nome);
    buffer.writeln(
      '<tr data-equipamento="${a.id}" hidden>'
      '<td><strong>$nome</strong></td>'
      '<td data-rotulo="Fez (ha)"><input class="cc-input cc-input--numero" type="text" inputmode="decimal" '
      'name="fez_${a.id}" aria-label="Hectares que fez: $nome" required disabled></td>'
      '<td data-rotulo="Calda (L)" data-so-calda><input class="cc-input cc-input--numero" type="text" inputmode="decimal" '
      'name="litros_${a.id}" aria-label="Litros de calda: $nome" '
      'placeholder="Ex.: ${a is Drone ? 70 : 600}" required disabled></td>'
      '<td class="cc-num" data-rotulo="L/ha" data-so-calda data-por-ha></td>'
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
    <span data-so-calda>Não sei quanto cada um fez. Vou pôr uma calda só.</span>
    <span data-sem-calda hidden>Não sei quanto cada um fez.</span>
  </label>
</fieldset>''');
}

/// O que o navegador precisa saber de cada equipamento para contar as viagens.
String capacidadeDoEquipamento(Aplicador a) => [
  if (a.capacidadeMaximaL case final litros?) ' data-capacidade-l="$litros"',
  if (a.capacidadeMaximaKg case final quilos?) ' data-capacidade-kg="$quilos"',
].join();
