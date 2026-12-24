import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/saldo_livre.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';

/// Por que um cheque parado há muito tempo pede atenção.
const textoDoChequeVelho =
    'Um cheque pode ser descontado até uns 7 meses depois do dia dele (8, se é '
    'de outra cidade). Pergunte para quem recebeu se perdeu ou se ainda vai '
    'descontar.';

/// Quantos cheques que já caíram aparecem na lista de baixo.
const chequesCaidosNaTela = 30;

/// **Cheques**: os que ninguém descontou ainda e quanto do dinheiro do banco já
/// está comprometido com eles.
class ChequesDosGastos extends ParteDosGastos {
  final DateTime hoje;
  final IndiceDespesas indice;
  final List<ChequeAguardando> aguardando;

  /// Os últimos que caíram, do mais novo para o mais antigo.
  final List<Pagamento> caidos;
  final SaldoLivre saldo;

  /// As contas do banco que já apareceram, para dizer de qual é o saldo.
  final List<String> contasDoBanco;

  /// O cheque que precisa da caixa "Conferi".
  final String? conferir;

  const ChequesDosGastos({
    required this.hoje,
    required this.indice,
    required this.aguardando,
    required this.caidos,
    required this.saldo,
    this.contasDoBanco = const [],
    this.conferir,
  });

  @override
  String get aba => 'cheques';

  @override
  void desenhar(StringBuffer buffer) {
    buffer.writeln('<div class="cc-stack">');
    _saldo(buffer);
    _aguardando(buffer);
    _caidos(buffer);
    buffer.writeln('</div>');
  }

  void _saldo(StringBuffer buffer) {
    final s = saldo;
    final tem = s.saldo;
    final livre = s.livre;
    buffer.writeln(
      '<section aria-labelledby="titulo-saldo">'
      '<h2 id="titulo-saldo" class="cc-section-title cc-antes">Quanto ainda dá para gastar</h2>',
    );
    if (tem == null || livre == null) {
      buffer.writeln(
        '<p class="cc-antes">Escreva quanto tem no banco para saber quanto já '
        'está comprometido com cheques.</p>',
      );
    } else {
      final dia = s.dia!;
      buffer.writeln('''
<dl class="cc-resumo cc-antes">
  <div><dt>No banco</dt><dd>${esc(reais(tem))}<small>em ${formatarData(dia)}</small></dd></div>
  ${s.saiuDepois > 0 ? '<div><dt>Pago depois disso</dt><dd>${esc(reais(s.saiuDepois))}</dd></div>' : ''}
  <div><dt>Cheques que ainda vão cair</dt><dd>${esc(reais(s.cheques))}<small>${contar(s.quantosCheques, 'cheque', 'cheques')}</small></dd></div>
  <div><dt>Sobra de verdade</dt><dd${livre < 0 ? ' class="cc-ruim"' : ''}>${esc(reais(livre))}</dd></div>
</dl>''');
      if (s.faltaDinheiro) {
        escreverAviso(
          buffer,
          tom: Tom.erro,
          titulo:
              'Se todos os cheques caírem, faltam ${reais(livre.abs())} no banco',
          detalheHtml: 'Cheque sem dinheiro na conta volta e paga taxa.',
        );
      }
      if (s.saldoVelho) {
        escreverAviso(
          buffer,
          tom: Tom.pendente,
          titulo: 'O saldo é de ${contar(s.diasDoSaldo!, 'dia', 'dias')} atrás',
          detalheHtml:
              'Escreva o de hoje aqui embaixo ou traga o extrato em '
              '<a href="${linkDosGastos('banco')}">Banco</a>.',
        );
      }
    }
    _anotarSaldo(buffer);
    buffer.writeln('</section>');
  }

  void _anotarSaldo(StringBuffer buffer) {
    buffer.writeln('''
<form method="post" action="/acao/gastos/saldo" class="cc-filtros cc-abaixo cc-no-print" data-rascunho>
  ${campoVolta('cheques')}''');
    if (contasDoBanco.length > 1) {
      buffer.writeln('''
  <div class="cc-field">
    <label class="cc-label" for="saldo_conta">Conta do banco</label>
    <select id="saldo_conta" class="cc-select" name="conta_banco">''');
      escreverOpcoes(
        buffer,
        contasDoBanco,
        valor: (c) => c,
        texto: (c) => c.isEmpty ? 'Sem nome' : c,
      );
      buffer.writeln('</select></div>');
    } else if (contasDoBanco.length == 1) {
      buffer.writeln(
        '<input type="hidden" name="conta_banco" value="${esc(contasDoBanco.single)}">',
      );
    }
    buffer.writeln('''
  <div class="cc-field">
    <label class="cc-label" for="saldo_valor">Quanto tem no banco hoje (R\$)</label>
    <input id="saldo_valor" class="cc-input" type="text" inputmode="decimal" name="saldo" autocomplete="off" placeholder="Ex.: 12.300,00" required>
  </div>
  <button type="submit" class="cc-btn cc-btn--secundario">Salvar saldo</button>
</form>''');
  }

  void _aguardando(StringBuffer buffer) {
    if (aguardando.isEmpty) {
      escreverVazio(
        buffer,
        titulo: 'Nenhum cheque esperando',
        textoHtml:
            'Quando você lançar um gasto pago em cheque, ele fica aqui até '
            'alguém descontar no banco.',
      );
      return;
    }
    buffer.writeln(
      '''
<section aria-labelledby="titulo-aguardando">
  <div class="cc-table-header">
    <h2 id="titulo-aguardando">${contar(aguardando.length, 'cheque que ainda não caiu', 'cheques que ainda não caíram')}</h2>
    <p>Quando cair na conta, diga o dia. Se você traz o extrato em <a href="${linkDosGastos('banco')}">Banco</a>, isso é feito sozinho.</p>
  </div>
  <div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr>
    <th>Cheque</th><th>O que pagou</th><th>Entregue</th><th class="cc-num">Valor</th><th class="cc-no-print">Caiu na conta</th></tr></thead><tbody>''',
    );
    for (final c in aguardando) {
      _linha(buffer, c);
    }
    buffer.writeln('</tbody></table></div>');
    if (aguardando.any((c) => c.muitoTempo)) {
      buffer.writeln('<p class="cc-abaixo cc-frase">$textoDoChequeVelho</p>');
    }
    buffer.writeln('</section>');
  }

  void _linha(StringBuffer buffer, ChequeAguardando c) {
    final p = c.pagamento;
    final dias = c.dias;
    final numero = p.numeroCheque.isEmpty ? 'Sem número' : p.numeroCheque;
    final tempo = dias == null
        ? etiqueta('Sem o dia da entrega', Tom.pendente)
        : c.muitoTempo
        ? etiqueta(haQuantosDias(dias), Tom.erro)
        : c.atencao
        ? etiqueta(haQuantosDias(dias), Tom.pendente)
        : '<small>${esc(haQuantosDias(dias))}</small>';
    buffer.writeln('''
<tr>
  <td data-rotulo="Cheque"><strong>${esc(numero)}</strong>${p.chequeBanco.isEmpty ? '' : '<small class="cc-inteiro">${esc(p.chequeBanco)}</small>'}</td>
  <td>${[for (final parte in c.partes) '<div>${gastoDoPagamento(indice, parte)}</div>'].join()}${p.quemRecebeu.isEmpty ? '' : '<small>Para ${esc(p.quemRecebeu)}</small>'}</td>
  <td data-rotulo="Entregue">${p.data == null ? '' : '${formatarData(p.data!)}${c.muitoTempo || c.atencao ? '<br>' : ''}'}$tempo${p.bomPara == null ? '' : '<small class="cc-inteiro">Bom para ${formatarData(p.bomPara!)}</small>'}</td>
  <td class="cc-num">${esc(reais(c.valor))}</td>
  <td class="cc-no-print">''');
    escreverBaixa(buffer, p, hoje: hoje, volta: 'cheques', conferir: conferir);
    buffer.writeln('</td></tr>');
  }

  void _caidos(StringBuffer buffer) {
    if (caidos.isEmpty) {
      return;
    }
    buffer.writeln(
      '''
<details class="cc-abrir">
  <summary>Cheques que já caíram</summary>
  <div><div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr>
    <th>Cheque</th><th>O que pagou</th><th>Caiu em</th><th class="cc-num">Valor</th><th class="cc-no-print"><span class="cc-so-leitor">Desfazer</span></th></tr></thead><tbody>''',
    );
    for (final p in caidos.take(chequesCaidosNaTela)) {
      buffer.writeln('''
<tr>
  <td data-rotulo="Cheque"><strong>${esc(p.numeroCheque)}</strong></td>
  <td>${gastoDoPagamento(indice, p)}</td>
  <td data-rotulo="Caiu em">${formatarData(p.dataDesconto!)}${p.conferidoNoBanco ? '<small>Conferido com o extrato</small>' : ''}</td>
  <td class="cc-num">${esc(reais(p.valor))}</td>
  <td class="cc-no-print">${p.conferidoNoBanco ? '' : formularioDesfazerBaixa(p, volta: 'cheques')}</td>
</tr>''');
    }
    buffer.writeln('</tbody></table></div>');
    if (caidos.length > chequesCaidosNaTela) {
      buffer.writeln(
        '<p class="cc-abaixo">São os últimos $chequesCaidosNaTela. Os outros '
        'estão no <a href="${linkDosGastos('extrato', mais: {'forma': FormaPagamento.cheque.texto})}">Extrato</a>.</p>',
      );
    }
    buffer.writeln('</div></details>');
  }
}

/// O dia em que o cheque caiu na conta. O [rotulo] aparece onde a coluna da
/// tabela não diz o que é a data.
void escreverBaixa(
  StringBuffer buffer,
  Pagamento cheque, {
  required DateTime hoje,
  required String volta,
  String? conferir,
  String? rotulo,
}) {
  final id = 'caiu_${cheque.id}';
  final numero = cheque.numeroCheque.isEmpty
      ? 'sem número'
      : cheque.numeroCheque;
  buffer.writeln('''
<form method="post" action="/acao/gastos/baixa" class="cc-inline-baixa" data-rascunho>
  ${campoVolta(volta)}
  <input type="hidden" name="id_pagamento" value="${cheque.id}">
  <label ${rotulo == null ? 'class="cc-so-leitor" ' : ''}for="$id">${rotulo == null ? 'Dia em que o cheque ${esc(numero)} caiu' : esc(rotulo)}</label>
  <input id="$id" class="cc-input" type="date" name="dia" value="${diaNoCampo(hoje)}" required>
  <button type="submit" class="cc-btn cc-btn--secundario cc-btn-sm">Caiu</button>
  ${caixaConferi(mostrar: conferir == 'baixa-${cheque.id}', texto: 'Conferi, é esse dia')}
</form>''');
}

/// O botão de quem marcou o cheque errado.
String formularioDesfazerBaixa(Pagamento cheque, {required String volta}) =>
    '<form method="post" action="/acao/gastos/desfazer-baixa">${campoVolta(volta)}'
    '<input type="hidden" name="id_pagamento" value="${cheque.id}">'
    '<button type="submit" class="cc-btn cc-btn--texto cc-btn-sm">Não caiu, desfazer</button></form>';
