import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/copia/registro_copias.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// Dados da tela **Cópia dos dados** (`/?aba=copia`).
class DadosTelaCopia {
  /// Há um banco ligado para copiar. Sem ele, os dados estão só na memória.
  final bool temBanco;
  final UltimaCopia? ultima;
  final DateTime hoje;

  const DadosTelaCopia({
    required this.temBanco,
    required this.hoje,
    this.ultima,
  });

  int? get diasDesdeAUltima => ultima == null
      ? null
      : DateTime(hoje.year, hoje.month, hoje.day)
            .difference(
              DateTime(
                ultima!.feitaEm.year,
                ultima!.feitaEm.month,
                ultima!.feitaEm.day,
              ),
            )
            .inDays;

  /// Já passou da hora de guardar outra.
  bool get atrasada =>
      temBanco &&
      (diasDesdeAUltima ?? diasParaLembrarDaCopia + 1) > diasParaLembrarDaCopia;
}

/// Baixar tudo o que está no sistema, para guardar fora dele.
void renderizarAbaCopia(StringBuffer buffer, DadosTelaCopia tela) {
  if (!tela.temBanco) {
    escreverVazio(
      buffer,
      titulo: 'Não há o que copiar agora',
      textoHtml:
          'O sistema está aberto sem o banco de dados: o que você anotar some '
          'quando ele fechar.',
    );
    return;
  }
  buffer.writeln('''
<div class="cc-grid-2">
<section class="cc-ficha" aria-labelledby="titulo-copia">
  <h2 id="titulo-copia" class="cc-section-title">Baixar uma cópia de tudo</h2>
  <p class="cc-antes">${_frase(tela)}</p>
  <p class="cc-antes">Guarde o arquivo fora do computador da fazenda: no Google Drive, num pendrive ou nos dois. Uma cópia por mês basta.</p>
  <form method="post" action="/acao/copia" data-baixar="Preparando o arquivo">
    <button type="submit" class="cc-btn cc-btn--principal">Baixar cópia</button>
  </form>
</section>
<section aria-labelledby="titulo-dentro">
  <div class="cc-table-header"><h2 id="titulo-dentro">O que vem dentro</h2></div>
  <p class="cc-antes">Um arquivo .zip com uma planilha para cada parte do sistema: talhões, produtos, aplicações, serviços, colheita, equipe, compras, notas, gastos e o histórico de alterações.</p>
  <p class="cc-antes">A folha de pagamento, as senhas e os PINs ficam de fora. A folha continua na planilha de onde foi trazida.</p>
  <p class="cc-antes">As fotos dos recibos, dos atestados e as que os funcionários mandam pelo celular também não vêm, porque o arquivo ficaria pesado demais. Continue guardando os papéis.</p>
  <p class="cc-antes">As chaves Pix, o preço das diárias e os dias de atestado da equipe vão junto: guarde o arquivo onde só você abre.</p>
  <p>Se um dia for preciso, a mesma cópia volta para um sistema novo. O passo a passo está no LEIA-ME que vem junto.</p>
</section>
</div>''');
}

/// O lembrete da tela Início, quando já passou da hora de guardar outra cópia.
void escreverLembreteDaCopia(StringBuffer buffer, DadosTelaCopia tela) {
  buffer.writeln('''
  <section aria-labelledby="titulo-copia-inicio">
    <div class="cc-table-header cc-table-header--linha">
      <h2 id="titulo-copia-inicio">Cópia dos dados</h2>
      <a href="/?aba=copia">Baixar cópia</a>
    </div>
    <p>${_frase(tela)} Guarde uma por mês fora do sistema.</p>
  </section>''');
}

String _frase(DadosTelaCopia tela) {
  final ultima = tela.ultima;
  final dias = tela.diasDesdeAUltima;
  if (ultima == null || dias == null) {
    return 'Ninguém baixou uma cópia ainda.';
  }
  final quem = ultima.feitaPor == null ? '' : ' por ${esc(ultima.feitaPor)}';
  final quando = switch (dias) {
    <= 0 => 'hoje',
    1 => 'ontem',
    _ => 'há $dias dias, em ${formatarData(ultima.feitaEm)}',
  };
  return 'A última foi baixada $quando$quem.';
}
