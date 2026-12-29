import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';

/// Quantos pagamentos cabem em cada página da lista.
const recibosPorPagina = 30;

/// **Recibos**: os acertos e adiantamentos, para imprimir de novo ou desfazer.
class RecibosDaColheita extends ParteDaColheita {
  final List<PagamentoColheita> pagamentos;
  final int total;
  final int pagina;

  /// Mostra só os desta pessoa.
  final int? pessoaId;

  /// Mostra só este pagamento (o endereço que os gastos usam).
  final int? pagamentoId;
  final Map<int, PessoaEquipe> pessoas;

  /// Pagamentos que deviam estar nos gastos e não estão.
  final Set<int> foraDosGastos;
  final bool pedirConferencia;

  const RecibosDaColheita({
    required this.pagamentos,
    required this.total,
    required this.pagina,
    this.pessoaId,
    this.pagamentoId,
    required this.pessoas,
    this.foraDosGastos = const {},
    this.pedirConferencia = false,
  });

  @override
  String get aba => 'recibos';

  @override
  void desenhar(StringBuffer buffer) {
    final quem = pessoas[pessoaId]?.nome;
    final filtrado = pessoaId != null || pagamentoId != null;
    if (filtrado) {
      buffer.writeln(
        '<p class="cc-antes">${pagamentoId != null ? 'Mostrando só o recibo nº $pagamentoId.' : 'Mostrando só o que ${esc(quem ?? 'essa pessoa')} recebeu.'} '
        '<a href="${linkDaColheita('recibos')}">Ver todos</a></p>',
      );
    }
    if (pagamentos.isEmpty) {
      escreverVazio(
        buffer,
        titulo: 'Nenhum recibo ainda',
        textoHtml:
            'Cada acerto fechado em '
            '<a href="${linkDaColheita('acerto')}">Acerto</a> vira um recibo '
            'para a pessoa assinar.',
      );
      return;
    }
    final valendo = [
      for (final p in pagamentos)
        if (!p.desfeito) p.id,
    ];
    if (valendo.length > 1) {
      buffer.writeln(
        '<p class="cc-antes cc-no-print"><a href="${linkDosRecibos(valendo)}">'
        'Imprimir os ${valendo.length} recibos desta página</a></p>',
      );
    }
    buffer.writeln(
      '''
<section id="sec-recibos" aria-label="Recibos">
<div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr>
  <th>Dia</th><th>Quem recebeu</th><th>Como</th><th class="cc-num">Valor</th>
  <th class="cc-no-print"><span class="cc-so-leitor">Recibo</span></th></tr></thead><tbody>''',
    );
    for (final p in pagamentos) {
      _linha(buffer, p);
    }
    buffer.writeln('</tbody></table></div>');
    escreverPaginas(
      buffer,
      pagina: pagina,
      totalPaginas: (total / recibosPorPagina).ceil(),
      link: (p) => linkDaColheita(
        'recibos',
        mais: {'pessoa_id': pessoaId?.toString(), 'pagina': '$p'},
        ancora: 'sec-recibos',
      ),
    );
    buffer.writeln('</section>');
  }

  void _linha(StringBuffer buffer, PagamentoColheita p) {
    final nome = pessoas[p.pessoaId]?.nome ?? 'Pessoa #${p.pessoaId}';
    final oQue = p.acerto
        ? 'Acerto de ${alqueiresPorExtenso(p.alqueires!)}'
        : 'Adiantamento';
    final desfeito = p.desfeitoEm;
    final situacao = [
      if (desfeito != null)
        ' ${etiqueta('Desfeito', Tom.erro)}<small>por ${esc(p.desfeitoPor)} em ${formatarData(desfeito.toUtc().subtract(const Duration(hours: 3)))}</small>',
      if (foraDosGastos.contains(p.id))
        ' ${etiqueta('Não entrou nos gastos', Tom.pendente)}',
    ].join();
    buffer.writeln(
      '<tr id="recibo-${p.id}"><td>${formatarData(p.data)}<small>nº ${p.id}</small></td>'
      '<td><strong>${esc(nome)}</strong><small>$oQue</small>$situacao</td>'
      '<td>${esc(descreverForma(p))}</td>'
      '<td class="cc-num">${esc(reais(p.valor))}</td>'
      '<td class="cc-no-print"><div class="cc-row-actions">'
      '<a href="${linkDosRecibos([p.id])}" aria-label="Recibo de ${esc(nome)}, ${formatarData(p.data)}">Recibo</a>'
      '${desfeito == null ? _desfazer(p, nome) : ''}'
      '${foraDosGastos.contains(p.id) ? _relancar(p) : ''}</div></td></tr>',
    );
  }

  String _desfazer(PagamentoColheita p, String nome) =>
      '''
<details class="cc-na-linha">
<summary aria-label="Desfazer o recibo de ${esc(nome)}, ${formatarData(p.data)}">Desfazer</summary>
<form method="post" action="/acao/colheita/desfazer">
  <input type="hidden" name="pagamento_id" value="${p.id}">
  <p>${p.acerto ? 'Os dias voltam para o acerto' : 'O adiantamento deixa de valer'} e o valor sai dos gastos. O recibo continua na lista, como desfeito.</p>
  <button type="submit" class="cc-btn cc-btn--perigo cc-btn-sm">Desfazer</button>
</form></details>''';

  String _relancar(PagamentoColheita p) =>
      '''
<form method="post" action="/acao/colheita/relancar">
  <input type="hidden" name="pagamento_id" value="${p.id}">
  ${caixaConferi(mostrar: pedirConferencia, texto: 'Conferi, pode lançar')}
  <button type="submit" class="cc-btn cc-btn--secundario cc-btn-sm">Lançar nos gastos</button>
</form>''';
}
