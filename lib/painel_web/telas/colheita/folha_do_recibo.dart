import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/valor_por_extenso.dart';
import 'package:caderno_fazenda/painel_web/moldura_painel.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';

/// Os [recibos] de pagamentos da colheita, para imprimir e cada pessoa assinar.
///
/// [fazenda] é o nome que sai no recibo. Sem ele, fica uma linha para escrever
/// à mão.
String renderizarRecibos(
  List<ReciboColheita> recibos, {
  required Map<int, Talhao> talhoes,
  required ContextoMenu menu,
  String? fazenda,
  bool acabouDeFechar = false,
}) {
  final varios = recibos.length > 1;
  // Voltando ao endereço depois de desfazer, não há mais o que comemorar.
  final salvou = acabouDeFechar && recibos.any((r) => !r.pagamento.desfeito);
  final titulo = varios
      ? '${recibos.length} recibos'
      : 'Recibo nº ${recibos.single.pagamento.id}';
  final buffer = StringBuffer('<div class="cc-no-print">');
  if (varios) {
    buffer.writeln('<h1 class="cc-antes">$titulo</h1>');
  }
  if (salvou) {
    buffer.writeln('<div class="cc-avisos">');
    escreverAviso(
      buffer,
      tom: Tom.certo,
      titulo: varios
          ? 'Acerto de ${recibos.length} pessoas salvo'
          : '${recibos.single.pagamento.acerto ? 'Acerto' : 'Adiantamento'} de '
                '${recibos.single.pessoa.nome} salvo',
      detalheHtml: recibos.any((r) => r.pagamento.valor > 0)
          ? 'O sistema só anota o pagamento: o dinheiro quem entrega é você.'
          : '',
    );
    buffer.writeln('</div>');
  }
  buffer.writeln('''
  <div class="cc-actions-row cc-antes">
    <button type="button" class="cc-btn cc-btn--principal" data-imprimir-pagina>${varios ? 'Imprimir os $titulo' : 'Imprimir recibo'}</button>
    <a class="cc-btn cc-btn--secundario" href="${linkDaColheita('acerto')}">Fazer outro acerto</a>
    <a class="cc-btn cc-btn--texto" href="${linkDaColheita('recibos')}">Ver todos os recibos</a>
  </div>''');
  if (fazenda == null) {
    buffer.writeln(
      '<p class="cc-antes">Para o nome da fazenda já sair impresso, escreva em '
      '<a href="${linkDaAba('parametros')}">Parâmetros</a>.</p>',
    );
  }
  if (varios && salvou) {
    _quantoPagar(buffer, recibos);
  }
  buffer.writeln('</div>');
  for (final r in recibos) {
    _recibo(buffer, r, talhoes, fazenda: fazenda, titulo: varios ? 'h2' : 'h1');
  }
  return emoldurarPagina(
    titulo: titulo,
    abaAtiva: 'colheita',
    conteudo: buffer.toString(),
    menu: menu,
  );
}

/// Logo depois do acerto da turma: quem recebe, como e quanto, para pagar um
/// por um, e o botão que desfaz todos de uma vez.
void _quantoPagar(StringBuffer buffer, List<ReciboColheita> recibos) {
  final valendo = [
    for (final r in recibos)
      if (!r.pagamento.desfeito) r.pagamento,
  ];
  buffer.writeln(
    '''
<section class="cc-abaixo cc-antes" aria-labelledby="titulo-quanto-pagar">
  <div class="cc-table-header"><h2 id="titulo-quanto-pagar">Quanto pagar a cada pessoa</h2></div>
  <div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr>
    <th>Pessoa</th><th>Como</th><th class="cc-num">Valor</th></tr></thead><tbody>''',
  );
  for (final r in recibos) {
    final p = r.pagamento;
    buffer.writeln(
      '<tr><td><a href="#recibo-${p.id}">${esc(r.pessoa.nome)}</a>'
      '${p.desfeito ? ' ${etiqueta('Desfeito', Tom.erro)}' : ''}</td>'
      '<td>${esc(descreverForma(p))}</td>'
      '<td class="cc-num">${esc(reais(p.valor))}</td></tr>',
    );
  }
  buffer.writeln('''
  </tbody><tfoot><tr><td colspan="2">Total</td><td class="cc-num">${esc(reais(somar([for (final p in valendo) p.valor])))}</td></tr></tfoot></table></div>
  <details class="cc-abrir">
    <summary>Saiu errado? Desfazer todos</summary>
    <form method="post" action="/acao/colheita/desfazer">
      ${[for (final p in valendo) '<input type="hidden" name="pagamento_id" value="${p.id}">'].join()}
      <p class="cc-antes">Os dias voltam para o acerto e os valores saem dos gastos. Os recibos continuam na lista, como desfeitos.</p>
      <button type="submit" class="cc-btn cc-btn--perigo">Desfazer ${contar(valendo.length, 'recibo', 'recibos')}</button>
    </form>
  </details>
</section>''');
}

void _recibo(
  StringBuffer buffer,
  ReciboColheita recibo,
  Map<int, Talhao> talhoes, {
  required String? fazenda,
  required String titulo,
}) {
  final p = recibo.pagamento;
  final deQuem = fazenda == null
      ? '<span class="cc-recibo__linha" aria-label="nome da fazenda, para escrever à mão"></span>'
      : '<strong>${esc(fazenda)}</strong>';
  buffer.writeln('''
<article class="cc-recibo" id="recibo-${p.id}">
  <header class="cc-recibo__cabeca">
    <$titulo>Recibo${p.acerto ? ' da colheita' : ' de adiantamento'}</$titulo>
    <p>Nº ${p.id}</p>
  </header>''');
  if (p.desfeito) {
    buffer.writeln(
      '<p class="cc-recibo__desfeito">${etiqueta('Desfeito: este recibo não vale', Tom.erro)}</p>',
    );
  }
  buffer.writeln(
    '''
  <p class="cc-recibo__texto">Recebi de $deQuem a quantia de <strong>${esc(reais(p.valor))}</strong> (${esc(valorPorExtenso(p.valor))}), ${p.acerto ? 'pela colheita de café dos dias abaixo' : 'como adiantamento da colheita de café, para descontar no próximo acerto'}.</p>''',
  );
  if (p.acerto) {
    _dias(buffer, recibo, talhoes);
  }
  buffer.writeln('''
  <div class="cc-recibo__fim">
    <div class="cc-recibo__pagamento">
      <p>Pagamento: ${esc(descreverForma(p))}.</p>
      <p>${_dia(p.data)}</p>
    </div>
    <div class="cc-recibo__assinatura">
      <p>${esc(recibo.pessoa.nome)}</p>
      <p>CPF: <span class="cc-recibo__linha" aria-label="para escrever à mão"></span></p>
    </div>
  </div>
</article>''');
}

/// "23 de dezembro de 2026".
String _dia(DateTime data) => formatarDiaPorExtenso(data).split(', ').last;

void _dias(
  StringBuffer buffer,
  ReciboColheita recibo,
  Map<int, Talhao> talhoes,
) {
  final p = recibo.pagamento;
  buffer.writeln('''
<div class="cc-table-scroll"><table class="cc-tabela"><thead><tr>
  <th>Dia</th><th>Talhão</th><th class="cc-num">Alqueires</th><th class="cc-num">Valor do alqueire</th><th class="cc-num">Total</th>
</tr></thead><tbody>''');
  for (final d in recibo.dias) {
    for (final l in d.linhas) {
      _linha(buffer, l, talhoes);
    }
  }
  final total =
      '<td class="cc-num">${quantidadeBr(p.alqueires!, 2)}</td><td></td>'
      '<td class="cc-num">${esc(reais(p.valorColheita!))}</td>';
  buffer.writeln(
    '</tbody><tfoot><tr><td colspan="2">Total da colheita</td>$total</tr>',
  );
  if (p.desconto > 0) {
    buffer.writeln(
      '<tr><td colspan="4">Adiantamento descontado</td>'
      '<td class="cc-num">${esc(reais(-p.desconto))}</td></tr>'
      '<tr><td colspan="4">Recebido agora</td>'
      '<td class="cc-num">${esc(reais(p.valor))}</td></tr>',
    );
  }
  buffer.writeln('</tfoot></table></div>');
}

void _linha(StringBuffer buffer, LinhaColheita l, Map<int, Talhao> talhoes) {
  final q = l.producao;
  final kg = q.pesoKg;
  // Quem foi lançado em quilos confere a conta: o que a balança deu e quanto
  // pesa o alqueire do talhão. No arquivo da balança esse peso muda de uma
  // pesagem para outra, e aqui vai a média.
  final peso = quantidadeBr(q.pesoAlqueireKg ?? 0, 2);
  final balanca = kg == null
      ? ''
      : '<small>${quantidadeBr(kg, 2)} kg${l.daBalanca ? ' na balança, média de $peso&nbsp;kg' : ', a $peso kg'} o alqueire</small>';
  buffer.writeln(
    '<tr><td>${formatarData(l.data)}</td>'
    '<td>${esc(talhoes[l.talhaoId]?.nome ?? '#${l.talhaoId}')}$balanca</td>'
    '<td class="cc-num">${quantidadeBr(q.quantidade!, 2)}</td>'
    '<td class="cc-num">${esc(reais(q.valorAlqueire!))}</td>'
    '<td class="cc-num">${esc(reais(q.valor!))}</td></tr>',
  );
}
