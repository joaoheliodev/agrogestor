import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';

/// Dados da tela **Parâmetros**.
class DadosTelaParametros {
  final ParametrosOperacionais parametros;

  const DadosTelaParametros({required this.parametros});
}

/// **Parâmetros** (`/?aba=parametros`): o nome da fazenda e os três números que
/// mudam os avisos e a sugestão de compra, com o efeito de cada um.
void renderizarAbaParametros(StringBuffer buffer, DadosTelaParametros tela) {
  final p = tela.parametros;
  buffer.writeln('''
<section class="cc-ficha cc-ficha--estreita" aria-label="Parâmetros da fazenda">
  <form method="post" action="/acao/parametros/salvar" data-rascunho>
    <div class="cc-field">
      <label class="cc-label" for="par_nome">Nome da fazenda</label>
      <input id="par_nome" class="cc-input" type="text" name="nome_fazenda" maxlength="80" autocomplete="organization" value="${esc(p.nomeFazenda)}" aria-describedby="par_nome_ajuda">
      <p id="par_nome_ajuda" class="cc-ajuda-campo">Sai no recibo da colheita. Sem ele, o recibo vem com uma linha para escrever à mão.</p>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="par_tolerancia">Quanto a dose pode passar do pedido (%)</label>
      <input id="par_tolerancia" class="cc-input cc-input--curto" type="text" name="tolerancia" inputmode="decimal" value="${esc(formatarCompacto(p.toleranciaSobredosePercentual))}" aria-describedby="par_tolerancia_ajuda" required>
      <p id="par_tolerancia_ajuda" class="cc-ajuda-campo">Acima disso a aplicação aparece com alerta de dose. Quem define o número é o agrônomo; 0 não aceita nenhum excesso.</p>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="par_chuva">Chuva que obriga a reaplicar (horas)</label>
      <input id="par_chuva" class="cc-input cc-input--curto" type="text" name="limite_chuva" inputmode="decimal" value="${esc(formatarCompacto(p.limiteChuvaHoras))}" aria-describedby="par_chuva_ajuda" required>
      <p id="par_chuva_ajuda" class="cc-ajuda-campo">Se chover antes desse tempo, o sistema avisa que precisa reaplicar.</p>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="par_fator">Fator de compra</label>
      <input id="par_fator" class="cc-input cc-input--curto" type="text" name="fator_compra" inputmode="decimal" value="${esc(formatarCompacto(p.fatorCompra, 4))}" aria-describedby="par_fator_ajuda" required>
      <p id="par_fator_ajuda" class="cc-ajuda-campo">Multiplica a sugestão de compra do Estoque: 1 compra o que falta, 0,95 compra 5% a menos.</p>
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Salvar parâmetros</button>
  </form>
</section>''');
}
