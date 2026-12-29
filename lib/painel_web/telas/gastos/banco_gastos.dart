import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/leitor_extrato.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/extrato_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/para_resolver.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';

/// Quantas linhas de cada lista do banco aparecem de uma vez.
const _linhasDoBanco = 50;

/// O que sai do banco e quase sempre não é gasto da fazenda.
const _motivosProntos = [
  'Transferência entre contas da fazenda',
  'Aplicação ou poupança',
  'Dinheiro sacado para o caixa',
  'Retirada da dona da fazenda',
];

/// **Banco**: traz o extrato do banco e mostra o que saiu e ninguém lançou.
class BancoDosGastos extends ParteDosGastos {
  final IndiceDespesas indice;
  final List<SituacaoDaSaida> pendentes;

  /// Lançados aqui, num dia que o extrato cobre, e que não saíram do banco.
  final List<Pagamento> naoSairam;
  final List<SituacaoDaSaida> naoSaoGasto;
  final List<ExtratoTrazido> trazidos;

  const BancoDosGastos({
    required this.indice,
    required this.pendentes,
    required this.naoSairam,
    required this.naoSaoGasto,
    required this.trazidos,
  });

  @override
  String get aba => 'banco';

  @override
  void desenhar(StringBuffer buffer) {
    if (trazidos.isEmpty) {
      _trazer(buffer);
      return;
    }
    buffer.writeln(
      '<div class="cc-grid-2 cc-grid-lista"><div class="cc-stack">',
    );
    _pendentes(buffer);
    _naoSairam(buffer);
    if (naoSaoGasto.isNotEmpty) {
      buffer.writeln(
        '<details class="cc-abrir"><summary>Saiu do banco e não é gasto (${naoSaoGasto.length})</summary><div>',
      );
      escreverSaidasExplicadas(buffer, naoSaoGasto, podeVoltar: true);
      buffer.writeln('</div></details>');
    }
    _trazidos(buffer);
    buffer.writeln('</div>');
    _trazer(buffer);
    buffer.writeln('</div>');
  }

  void _trazer(StringBuffer buffer) {
    buffer.writeln('''
<section class="cc-ficha${trazidos.isEmpty ? ' cc-ficha--media' : ''} cc-no-print" id="trazer" aria-labelledby="titulo-trazer">
  <h2 id="titulo-trazer" class="cc-section-title">Trazer o extrato do banco</h2>
  <p class="cc-section-subtitle">O sistema mostra o que saiu da conta e ninguém lançou, e marca sozinho os cheques que caíram.${trazidos.isEmpty ? '' : ' Pode repetir dias que já trouxe: nada fica em dobro.'}</p>
  <form method="post" action="/acao/gastos/extrato-previa" enctype="multipart/form-data">
    <div class="cc-field">
      <label class="cc-label" for="ofx_arquivo">Arquivo do extrato, em OFX</label>
      <input id="ofx_arquivo" class="cc-input" type="file" name="extrato" accept=".ofx,.ofc,.qfx,application/x-ofx" required>
    </div>
    <button type="submit" class="cc-btn cc-btn--${pendentes.isEmpty ? 'principal' : 'secundario'}">Conferir o extrato</button>
  </form>
  <details class="cc-abrir cc-abaixo"${trazidos.isEmpty ? ' open' : ''}>
    <summary>Como baixar esse arquivo</summary>
    <ol class="cc-passos">
      <li>Entre no site do banco pelo computador. No aplicativo do celular quase nunca tem.</li>
      <li>Abra o extrato da conta corrente e escolha o mês.</li>
      <li>Procure o botão de salvar ou exportar e escolha OFX. Às vezes o nome é "Money 2000".</li>
      <li>Volte aqui e escolha o arquivo que ele baixou.</li>
    </ol>
    <p>O extrato em PDF não serve.</p>
  </details>
</section>''');
  }

  void _pendentes(StringBuffer buffer) {
    if (pendentes.isEmpty) {
      escreverVazio(
        buffer,
        titulo: 'Tudo o que saiu do banco está lançado',
        textoHtml:
            'O último extrato vai até ${formatarData(trazidos.first.ate)}.',
      );
      return;
    }
    final soma = centavos(pendentes.fold(0.0, (s, p) => s + p.falta));
    buffer.writeln('''
<section aria-labelledby="titulo-pendentes">
  <div class="cc-table-header">
    <h2 id="titulo-pendentes">Saiu do banco e ninguém lançou</h2>
    <p>${contar(pendentes.length, 'saída', 'saídas')}, ${esc(reais(soma))}. Diga o que foi cada uma.</p>
  </div>
  <ul class="cc-pessoas">''');
    for (final s in pendentes.reversed.take(_linhasDoBanco)) {
      escreverSaidaPorResolver(buffer, s);
    }
    buffer.writeln('</ul>');
    _sobraram(buffer, pendentes.length);
    buffer.writeln('</section>');
  }

  static void _sobraram(StringBuffer buffer, int total) {
    if (total > _linhasDoBanco) {
      buffer.writeln(
        '<p class="cc-abaixo">E mais ${total - _linhasDoBanco}. Resolva estes que os outros aparecem.</p>',
      );
    }
  }

  void _naoSairam(StringBuffer buffer) {
    if (naoSairam.isEmpty) {
      return;
    }
    buffer.writeln(
      '''
<section aria-labelledby="titulo-nao-sairam">
  <div class="cc-table-header">
    <h2 id="titulo-nao-sairam">Foi lançado aqui e não saiu do banco</h2>
    <p>Pode ser o valor ou o dia que foi escrito errado, ou um pagamento feito por outra conta.</p>
  </div>
  <div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr>
    <th>Gasto</th><th>Pagamento</th><th class="cc-num">Valor</th></tr></thead><tbody>''',
    );
    for (final p in naoSairam.take(_linhasDoBanco)) {
      buffer.writeln(
        '<tr><td>${gastoDoPagamento(indice, p)}</td>'
        '<td>${esc(pagamentoPorExtenso(p))}</td>'
        '<td class="cc-num">${esc(reais(p.valor))}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
    _sobraram(buffer, naoSairam.length);
    buffer.writeln('</section>');
  }

  void _trazidos(StringBuffer buffer) {
    buffer.writeln('''
<details class="cc-abrir cc-no-print">
  <summary>Extratos que você já trouxe (${trazidos.length})</summary>
  <div><p class="cc-antes">Se trouxe o arquivo errado, desfaça. Os gastos lançados continuam.</p>
  <ul class="cc-pessoas">''');
    for (final e in trazidos) {
      final banco = e.saidas.first.contaBanco;
      buffer.writeln(
        '<li class="cc-linha-de-acao"><p>De ${formatarData(e.de)} a ${formatarData(e.ate)}, ${contar(e.saidas.length, 'saída', 'saídas')}'
        '<small>${banco.isEmpty ? '' : '${esc(banco)}. '}Trazido em ${formatarData(e.em)}${e.por.isEmpty ? '' : ' por ${esc(e.por)}'}</small></p>'
        '${acaoComAviso(abrir: 'Desfazer', aviso: 'Os cheques que este extrato marcou como caídos voltam a esperar.', acao: 'extrato-desfazer', botao: 'Desfazer este extrato', campos: {'em': e.em.toIso8601String()})}</li>',
      );
    }
    buffer.writeln('</ul></div></details>');
  }
}

/// O que vai acontecer se o extrato que a pessoa escolheu for guardado.
class PreviaDoExtrato extends ParteDosGastos {
  final IndiceDespesas indice;
  final ResultadoDoExtrato resultado;
  final String token;

  const PreviaDoExtrato({
    required this.indice,
    required this.resultado,
    required this.token,
  });

  @override
  String get aba => 'banco';

  ExtratoLido get _extrato => resultado.extrato;

  bool get _nadaNovo => resultado.novas.isEmpty && resultado.voltaram.isEmpty;

  @override
  void desenhar(StringBuffer buffer) {
    final guardar = !_nadaNovo
        ? 'Guardar extrato'
        : _extrato.saldos.isEmpty
        ? null
        : 'Guardar o saldo';
    buffer.writeln('''
<section class="cc-ficha cc-ficha--media" aria-labelledby="titulo-previa">
  <h2 id="titulo-previa" class="cc-section-title">Extrato de ${formatarData(_extrato.de)} a ${formatarData(_extrato.ate)}</h2>
  <p class="cc-section-subtitle">Nada foi guardado ainda. Confira se é o extrato certo.</p>
  <ul class="cc-lista">''');
    for (final linha in _resumo()) {
      buffer.writeln('<li><span>$linha</span></li>');
    }
    buffer.writeln('</ul>');
    _quemNinguemLancou(buffer);
    buffer.writeln('<div class="cc-actions-row cc-abaixo">');
    if (guardar != null) {
      buffer.writeln('''
    <form method="post" action="/acao/gastos/extrato-guardar">
      <input type="hidden" name="previa" value="${esc(token)}">
      <button type="submit" class="cc-btn cc-btn--principal">$guardar</button>
    </form>''');
    }
    buffer.writeln('''
    <a class="cc-btn cc-btn--secundario" href="${linkDosGastos('banco')}">${guardar == null ? 'Voltar' : 'Cancelar'}</a>
  </div>
</section>''');
  }

  Iterable<String> _resumo() sync* {
    final r = resultado;
    if (_nadaNovo) {
      yield '<strong>Nada de novo.</strong> Tudo isso já tinha vindo em outro extrato.';
    } else {
      final soma = centavos(r.novas.fold(0.0, (s, x) => s + x.valor));
      yield '<strong>${contar(r.novas.length, 'saída nova', 'saídas novas')}</strong>, ${esc(reais(soma))}'
          '${r.repetidas == 0 ? '' : '<small>Outras ${r.repetidas} já tinham vindo antes</small>'}';
    }
    final cheques = r.cheques;
    if (cheques.isNotEmpty) {
      yield '<strong>${contar(cheques.length, 'cheque caiu', 'cheques caíram')}</strong>'
          '<small>${esc(nomesResumidos({for (final c in cheques) '${c.pagamento.numeroCheque} em ${formatarData(c.saida.data)}'}, limite: 6))}</small>';
    }
    final outros = r.ligadas.length - cheques.length;
    if (outros > 0) {
      yield '<strong>${contar(outros, 'pagamento bateu', 'pagamentos bateram')}</strong> com o que você lançou';
    }
    for (final v in r.voltaram) {
      final p = v.pagamento;
      yield '<strong>Saiu e voltou:</strong> ${esc(reais(v.linha.saida.valor))}, ${esc(v.linha.volta.historico)}'
          '<small>${p == null ? 'Não conta como gasto' : 'É o ${esc(descreverVolta(indice, p))}. Volta a ficar em aberto'}</small>';
    }
    if (_extrato.saldos.isEmpty) {
      yield 'O arquivo não trouxe o saldo<small>Escreva quanto tem no banco em <a href="${linkDosGastos('cheques')}">Cheques</a></small>';
    }
    for (final s in _extrato.saldos) {
      yield 'No banco tinha <strong>${esc(reais(s.valor))}</strong> em ${formatarData(s.data)}'
          '${s.contaBanco.isEmpty ? '' : '<small>${esc(s.contaBanco)}</small>'}';
    }
    final fora = [
      if (_extrato.entradas > 0)
        contar(_extrato.entradas, 'entrada', 'entradas'),
      if (_extrato.automaticas > 0)
        contar(
          _extrato.automaticas,
          'aplicação automática',
          'aplicações automáticas',
        ),
      if (_extrato.futuras > 0)
        contar(
          _extrato.futuras,
          'lançamento que ainda vai acontecer',
          'lançamentos que ainda vão acontecer',
        ),
    ];
    if (fora.isNotEmpty) {
      yield 'Fica de fora: ${esc(fora.join(', '))}';
    }
  }

  void _quemNinguemLancou(StringBuffer buffer) {
    final novas = resultado.pendentes;
    if (novas.isEmpty) {
      return;
    }
    buffer.writeln('''
<h3 class="cc-abaixo">${contar(novas.length, 'saída que ninguém lançou', 'saídas que ninguém lançou')}</h3>
<p>Depois de guardar, você diz o que foi cada uma.</p>
<ul class="cc-lista">''');
    for (final s in novas.take(_linhasDoBanco)) {
      buffer.writeln(
        '<li><span>${esc(s.historico.isEmpty ? 'Sem texto do banco' : s.historico)}<small>${formatarData(s.data)}</small></span>'
        '<span class="cc-num">${esc(reais(s.valor))}</span></li>',
      );
    }
    buffer.writeln('</ul>');
    if (novas.length > _linhasDoBanco) {
      buffer.writeln('<p>E mais ${novas.length - _linhasDoBanco}.</p>');
    }
  }
}

/// O pagamento que o banco devolveu, com o gasto dele.
String descreverVolta(IndiceDespesas indice, Pagamento p) {
  final gasto = indice.gastoDe(p)?.titulo ?? p.conta;
  final como = p.eCheque
      ? 'cheque${p.numeroCheque.isEmpty ? '' : ' ${p.numeroCheque}'}'
      : 'pagamento em ${p.forma.texto}';
  return '$como de $gasto';
}

/// Uma saída do banco, para dizer o que ela foi.
class ResolverSaida extends ParteDosGastos {
  final IndiceDespesas indice;
  final SituacaoDaSaida situacao;
  final SugestoesDaSaida sugestoes;

  const ResolverSaida({
    required this.indice,
    required this.situacao,
    required this.sugestoes,
  });

  @override
  String get aba => 'banco';

  SaidaDoBanco get _saida => situacao.saida;

  @override
  void desenhar(StringBuffer buffer) {
    buffer.writeln('''
<div class="cc-stack cc-ficha--media">
<section aria-labelledby="titulo-saida">
  <p class="cc-antes cc-no-print"><a href="${linkDosGastos('banco')}">Voltar para o Banco</a></p>
  <h2 id="titulo-saida" class="cc-section-title">${esc(reais(_saida.valor))} saíram do banco em ${formatarData(_saida.data)}</h2>
  <p>O banco escreveu: ${_saida.historico.isEmpty ? 'nada' : '<strong>${esc(_saida.historico)}</strong>'}${_saida.documento.isEmpty ? '' : ', documento ${esc(_saida.documento)}'}.</p>
  ${_saida.contaBanco.isEmpty ? '' : '<p>Conta: ${esc(_saida.contaBanco)}.</p>'}
</section>''');
    _jaLigados(buffer);
    if (!situacao.pendente) {
      if (_saida.explicada) {
        buffer.writeln('<section>');
        escreverSaidasExplicadas(buffer, [situacao], podeVoltar: true);
        buffer.writeln('</section>');
      }
      buffer.writeln('</div>');
      return;
    }
    final cheque = saiuPorCheque(_saida.historico);
    _mesmoValor(buffer);
    _contasAPagar(buffer);
    if (cheque) {
      _varios(buffer, cheque: true);
    }
    _novo(buffer);
    if (!cheque) {
      _varios(buffer, cheque: false);
    }
    _naoEGasto(buffer);
    buffer.writeln('</div>');
  }

  void _jaLigados(StringBuffer buffer) {
    if (situacao.pagamentos.isEmpty) {
      return;
    }
    buffer.writeln('''
<section aria-labelledby="titulo-ligados">
  <div class="cc-table-header"><h2 id="titulo-ligados">Este dinheiro pagou</h2></div>
  <ul class="cc-pessoas">''');
    for (final p in situacao.pagamentos) {
      buffer.writeln(
        '<li class="cc-linha-de-acao"><p>${gastoDoPagamento(indice, p)}<small>${esc(pagamentoPorExtenso(p))}, ${esc(reais(p.valor))}</small></p>'
        '<form method="post" action="/acao/gastos/desligar">${campoVolta('banco')}'
        '<input type="hidden" name="id_pagamento" value="${p.id}">'
        '<button type="submit" class="cc-btn cc-btn--texto cc-btn-sm">Não foi este, desfazer</button></form></li>',
      );
    }
    buffer.writeln('</ul>');
    if (situacao.pendente) {
      buffer.writeln(
        '<p class="cc-abaixo">Ainda falta dizer o que foram <strong>${esc(reais(situacao.falta))}</strong>.</p>',
      );
    }
    buffer.writeln('</section>');
  }

  void _mesmoValor(StringBuffer buffer) {
    if (sugestoes.pagamentos.isEmpty) {
      return;
    }
    buffer.writeln('''
<section aria-labelledby="titulo-mesmo-valor">
  <div class="cc-table-header"><h2 id="titulo-mesmo-valor">Já está lançado?</h2><p>Estes pagamentos têm o mesmo valor.</p></div>
  <ul class="cc-pessoas">''');
    for (final p in sugestoes.pagamentos.take(10)) {
      buffer.writeln(
        '<li class="cc-linha-de-acao"><p>${gastoDoPagamento(indice, p)}<small>${esc(pagamentoPorExtenso(p))}</small></p>'
        '<form method="post" action="/acao/gastos/saida-ligar">'
        '<input type="hidden" name="id_saida" value="${_saida.id}">'
        '<input type="hidden" name="pagamentos" value="${p.id}">'
        '<button type="submit" class="cc-btn cc-btn--secundario cc-btn-sm">É este</button></form></li>',
      );
    }
    buffer.writeln('</ul></section>');
  }

  void _contasAPagar(StringBuffer buffer) {
    if (sugestoes.aPagar.isEmpty) {
      return;
    }
    buffer.writeln('''
<section aria-labelledby="titulo-a-pagar">
  <div class="cc-table-header"><h2 id="titulo-a-pagar">É uma conta que faltava pagar?</h2><p>O valor é o mesmo.</p></div>
  <ul class="cc-pessoas">''');
    for (final g in sugestoes.aPagar.take(10)) {
      buffer.writeln(
        '<li class="cc-linha-de-acao"><p>${tituloDoGasto(g)}<small>${g.vencimento == null ? 'De ${formatarData(g.dia)}' : 'Vence em ${formatarData(g.vencimento!)}'}</small></p>'
        '<form method="post" action="/acao/gastos/saida-pagar">'
        '<input type="hidden" name="id_saida" value="${_saida.id}">'
        '<input type="hidden" name="id_gasto" value="${g.id}">'
        '<button type="submit" class="cc-btn cc-btn--secundario cc-btn-sm">Foi esta conta</button></form></li>',
      );
    }
    buffer.writeln('</ul></section>');
  }

  void _varios(StringBuffer buffer, {required bool cheque}) {
    final lista = sugestoes.paraSomar;
    if (lista.isEmpty) {
      return;
    }
    buffer.writeln(
      '''
<details class="cc-abrir"${cheque ? ' open' : ''}>
  <summary>${cheque ? 'O cheque com esse número' : 'Pagou vários gastos de uma vez?'}</summary>
  <form method="post" action="/acao/gastos/saida-ligar">
    <input type="hidden" name="id_saida" value="${_saida.id}">
    <p class="cc-antes">Marque os que este dinheiro pagou. Podem somar até ${esc(reais(situacao.falta))}.</p>
    <div class="cc-lista-alta"><table class="cc-tabela cc-tabela--linhas"><tbody>''',
    );
    for (final p in lista) {
      buffer.writeln(
        '<tr><td><label class="cc-check-card"><input type="checkbox" name="pagamentos" value="${p.id}">'
        '<span>${esc(indice.gastoDe(p)?.titulo ?? p.conta)}<small>${esc(pagamentoPorExtenso(p))}</small></span></label></td>'
        '<td class="cc-num">${esc(reais(p.valor))}</td></tr>',
      );
    }
    buffer.writeln('''
    </tbody></table></div>
    <button type="submit" class="cc-btn cc-btn--secundario cc-abaixo">Foram estes</button>
  </form>
</details>''');
  }

  void _novo(StringBuffer buffer) {
    final parecido = sugestoes.parecido;
    buffer.writeln('''
<section aria-labelledby="titulo-novo">
  <div class="cc-table-header"><h2 id="titulo-novo">${sugestoes.pagamentos.isEmpty && sugestoes.aPagar.isEmpty ? 'Ninguém lançou' : 'Não é nenhum desses?'}</h2>
  <p>${parecido == null ? 'O valor e o dia já vêm preenchidos.' : 'O valor e o dia já vêm preenchidos. Da outra vez foi ${esc(parecido.titulo)}.'}</p></div>
  <p><a class="cc-btn cc-btn--principal" href="${linkDosGastos('lancar', mais: {'saida': '${_saida.id}', 'volta': 'banco'})}">Lançar este gasto</a></p>
</section>''');
  }

  void _naoEGasto(StringBuffer buffer) {
    buffer.writeln(
      '''
<details class="cc-abrir">
  <summary>Não é gasto da fazenda</summary>
  <form method="post" action="/acao/gastos/saida-explicar" data-rascunho>
    <input type="hidden" name="id_saida" value="${_saida.id}">
    <p class="cc-antes">Não entra no total. Aparece no fim do extrato, com o que você escrever.</p>
    <div class="cc-chip-list cc-motivos-rapidos" role="group" aria-label="Motivos prontos">''',
    );
    for (final motivo in _motivosProntos) {
      buffer.writeln(
        '<button type="button" class="cc-chip-btn" data-motivo-rapido="${esc(motivo)}" data-alvo-motivo="motivo_saida">${esc(motivo)}</button>',
      );
    }
    buffer.writeln('''
    </div>
    <div class="cc-field">
      <label class="cc-label" for="motivo_saida">Por que não é gasto</label>
      <input id="motivo_saida" class="cc-input" type="text" name="explicacao" maxlength="255" autocomplete="off" required>
    </div>
    <button type="submit" class="cc-btn cc-btn--secundario">Salvar</button>
  </form>
</details>''');
  }
}
