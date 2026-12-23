import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/valor_por_extenso.dart';
import 'package:caderno_fazenda/painel_web/moldura_painel.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';

/// O recibo de um pagamento da colheita, para imprimir e a pessoa assinar.
String renderizarRecibo(
  ReciboColheita recibo, {
  required Map<int, Talhao> talhoes,
  required ContextoMenu menu,
  bool acabouDeFechar = false,
}) {
  final p = recibo.pagamento;
  final nome = esc(recibo.pessoa.nome);
  final buffer = StringBuffer();
  buffer.writeln('<div class="cc-no-print">');
  if (acabouDeFechar) {
    buffer.writeln('<div class="cc-avisos">');
    escreverAviso(
      buffer,
      tom: Tom.certo,
      titulo:
          '${p.acerto ? 'Acerto' : 'Adiantamento'} de ${recibo.pessoa.nome} salvo',
      detalheHtml: p.valor > 0
          ? 'O sistema só anota o pagamento: o dinheiro quem entrega é você.'
          : '',
    );
    buffer.writeln('</div>');
  }
  buffer.writeln('''
  <div class="cc-actions-row cc-antes">
    <button type="button" class="cc-btn cc-btn--principal" data-imprimir-pagina>Imprimir recibo</button>
    <a class="cc-btn cc-btn--secundario" href="${linkDaColheita('acerto')}">Fazer outro acerto</a>
    <a class="cc-btn cc-btn--texto" href="${linkDaColheita('recibos')}">Ver todos os recibos</a>
  </div>
</div>
<article class="cc-recibo">
  <header class="cc-recibo__cabeca">
    <h1>Recibo${p.acerto ? ' da colheita' : ' de adiantamento'}</h1>
    <p>Nº ${p.id}</p>
  </header>''');
  if (p.desfeito) {
    buffer.writeln(
      '<p class="cc-recibo__desfeito">${etiqueta('Desfeito: este recibo não vale', Tom.erro)}</p>',
    );
  }
  buffer.writeln(
    '''
  <p class="cc-recibo__texto">Recebi de <span class="cc-recibo__linha" aria-label="nome da fazenda, para escrever à mão"></span> a quantia de <strong>${esc(reais(p.valor))}</strong> (${esc(valorPorExtenso(p.valor))}), ${p.acerto ? 'pela colheita de café dos dias abaixo' : 'como adiantamento da colheita de café, para descontar no próximo acerto'}.</p>''',
  );
  if (p.acerto) {
    _dias(buffer, recibo, talhoes);
  }
  buffer.writeln('''
  <div class="cc-recibo__fim">
    <p>Pagamento: ${esc(descreverForma(p))}.</p>
    <p><span class="cc-recibo__linha" aria-label="cidade, para escrever à mão"></span>, ${_dia(p.data)}</p>
    <div class="cc-recibo__assinatura">
      <p>$nome</p>
      <p>CPF: <span class="cc-recibo__linha" aria-label="para escrever à mão"></span></p>
    </div>
  </div>
</article>''');
  return emoldurarPagina(
    titulo: 'Recibo nº ${p.id}',
    abaAtiva: 'colheita',
    conteudo: buffer.toString(),
    menu: menu,
  );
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
  // pesa o alqueire do talhão.
  final balanca = kg == null
      ? ''
      : '<small>${quantidadeBr(kg, 2)} kg, a ${quantidadeBr(q.pesoAlqueireKg!, 2)} kg o alqueire</small>';
  buffer.writeln(
    '<tr><td>${formatarData(l.data)}</td>'
    '<td>${esc(talhoes[l.talhaoId]?.nome ?? '#${l.talhaoId}')}$balanca</td>'
    '<td class="cc-num">${quantidadeBr(q.quantidade!, 2)}</td>'
    '<td class="cc-num">${esc(reais(q.valorAlqueire!))}</td>'
    '<td class="cc-num">${esc(reais(q.valor!))}</td></tr>',
  );
}
