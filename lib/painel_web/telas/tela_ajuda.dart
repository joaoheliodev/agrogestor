import 'package:caderno_fazenda/ajuda/perfil_ajuda.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// **Ajuda** (`/?aba=ajuda`): as perguntas mais comuns e o ajudante, que
/// responde pelo manual do administrador.
void renderizarAbaAjuda(StringBuffer buffer, DadosTelaPainel dados) {
  buffer.writeln('''
<div class="cc-help-grid">
<section aria-labelledby="titulo-faq-admin">
  <div class="cc-table-header"><h2 id="titulo-faq-admin">Perguntas comuns</h2></div>
  <div>''');
  for (final item in PerfilAjuda.administrador.faqOffline) {
    buffer.writeln(
      '<details class="cc-help-faq__item">'
      '<summary class="cc-help-faq__q">${esc(item.pergunta)}</summary>'
      '<p class="cc-help-faq__a">${esc(item.resposta)}</p>'
      '</details>',
    );
  }
  buffer.writeln('''
  </div>
</section>
<section class="cc-ficha cc-no-print" aria-labelledby="titulo-chat-admin">
  <h2 id="titulo-chat-admin" class="cc-section-title">Pergunte ao ajudante</h2>
  <p class="cc-section-subtitle">${dados.ajudaAtiva ? 'Ele responde pelo manual do administrador.' : 'Sem o assistente ligado, ele procura a resposta nas perguntas comuns.'} Não escreva senha, PIN, salário nem CPF.</p>
  <div id="painel-ajuda-conversa" class="cc-help-chat" aria-live="polite"></div>
  <form id="form-painel-ajuda">
    <div class="cc-field">
      <label class="cc-label" for="painel-ajuda-pergunta">Sua dúvida</label>
      <textarea id="painel-ajuda-pergunta" class="cc-input" maxlength="500" rows="3" placeholder="Ex.: como libero um funcionário travado por PIN errado?"></textarea>
    </div>
    <div class="cc-help-actions">
      <button type="submit" id="painel-ajuda-enviar" class="cc-btn cc-btn--principal">Perguntar</button>
      <button type="button" id="painel-ajuda-limpar" class="cc-btn cc-btn--texto">Limpar conversa</button>
    </div>
  </form>
</section>
</div>''');
}
