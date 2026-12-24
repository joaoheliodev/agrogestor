import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/conferencias.dart'
    show retratoDoGasto, retratoDoPagamento;
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/campos_do_gasto.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/cheques_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';

/// Endereço da foto (ou do PDF) de um recibo.
String linkDoReciboDoGasto(Recibo recibo) => '/gastos/recibo?id=${recibo.id}';

/// Um gasto aberto: o que se sabe dele, como foi pago, os recibos, e onde
/// corrigir ou apagar.
class UmGasto extends ParteDosGastos {
  final DateTime hoje;
  final OpcoesDosGastos opcoes;
  final SituacaoConta situacao;
  final List<Pagamento> pagamentos;
  final List<Recibo> recibos;

  /// O nome de cada funcionário, também de quem já saiu.
  final Map<int, String> nomes;

  /// O formulário que precisa da caixa "Conferi": `mudar`, `pagar`,
  /// `pagamento-<id>` ou `baixa-<id>`.
  final String? conferir;

  const UmGasto({
    required this.hoje,
    required this.opcoes,
    required this.situacao,
    required this.pagamentos,
    required this.recibos,
    required this.nomes,
    this.conferir,
  });

  @override
  String get aba => 'extrato';

  ContaDoMes get _gasto => situacao.conta;

  /// O que veio da colheita só muda por lá.
  bool get _daColheita => _gasto.origem?.daColheita ?? false;

  @override
  void desenhar(StringBuffer buffer) {
    final mes = _gasto.mes.iso;
    buffer.writeln(
      '''
<div class="cc-stack">
<section aria-labelledby="titulo-gasto">
  <p class="cc-antes cc-no-print"><a href="${linkDosGastos('extrato', mais: {'de': mes, 'ate': mes})}">Voltar para o extrato de ${esc(_gasto.mes.porExtenso)}</a></p>
  <div class="cc-table-header"><h2 id="titulo-gasto">${esc(_gasto.titulo)}, ${esc(reais(_gasto.valor))}</h2></div>''',
    );
    _detalhes(buffer);
    buffer.writeln('</section>');
    if (_gasto.semExplicacao) {
      _explicar(buffer);
    }
    _pagamento(buffer);
    _recibos(buffer);
    if (_daColheita) {
      _daOutraTela(buffer);
    } else {
      _corrigir(buffer);
    }
    buffer.writeln('</div>');
  }

  void _detalhes(StringBuffer buffer) {
    final g = _gasto;
    final linhas = <(String, String)>[
      if (g.descricao.isNotEmpty) ('Tipo', esc(g.conta)),
      if (g.data != null) ('Dia', formatarData(g.data!)),
      if (g.data == null || !g.mes.contem(g.data!))
        ('De qual mês é', esc(g.mes.porExtenso)),
      if (g.vencimento != null) ('Vence em', formatarData(g.vencimento!)),
      if (g.pessoas.isNotEmpty)
        (
          g.pessoas.length == 1 ? 'Funcionário' : 'Funcionários',
          [
            for (final p in g.pessoas)
              '${esc(nomes[p.idPessoa] ?? 'Alguém que saiu')}'
                  '${g.pessoas.length > 1 ? ', ${esc(reais(p.valor))}' : ''}',
          ].join('<br>'),
        ),
      if (g.observacao.isNotEmpty) ('Observação', esc(g.observacao)),
      if (g.naoIdentificado)
        (
          'Explicação',
          g.explicacao.isEmpty
              ? etiqueta('Ninguém explicou ainda', Tom.erro)
              : '${esc(g.explicacao)}${g.explicadoPor.isEmpty ? '' : '<br><span class="cc-subtext">por ${esc(g.explicadoPor)}</span>'}',
        ),
      ('Lançado', _quemLancou(g)),
    ];
    buffer.writeln('<dl class="cc-dl">');
    for (final (nome, valor) in linhas) {
      buffer.writeln('<dt>$nome</dt><dd>$valor</dd>');
    }
    buffer.writeln('</dl>');
  }

  static String _quemLancou(ContaDoMes g) {
    if (g.origem?.daPlanilha ?? false) {
      return 'Veio da planilha';
    }
    return [
      if (g.lancadoPor.isNotEmpty) 'por ${esc(g.lancadoPor)}',
      if (g.lancadoEm != null) 'em ${formatarData(g.lancadoEm!)}',
      if (g.origem?.daColheita ?? false) 'pelo pagamento da colheita',
    ].join(' ');
  }

  void _explicar(StringBuffer buffer) {
    buffer.writeln('''
<section aria-labelledby="titulo-explicar">
  <div class="cc-table-header"><h2 id="titulo-explicar">O que foi este gasto?</h2>
  <p>Se souber também o tipo, use Corrigir, mais embaixo.</p></div>
  <form method="post" action="/acao/gastos/explicar" class="cc-explicar" data-rascunho>
    <input type="hidden" name="id_gasto" value="${_gasto.id}">
    <div class="cc-field">
      <label class="cc-label" for="explicacao">Explicação</label>
      <input id="explicacao" class="cc-input" type="text" name="explicacao" maxlength="255" autocomplete="off" required>
    </div>
    <button type="submit" class="cc-btn cc-btn--secundario">Salvar explicação</button>
  </form>
</section>''');
  }

  // ------------------------------------------------------------- pagamento

  void _pagamento(StringBuffer buffer) {
    final falta = situacao.falta;
    buffer.writeln(
      '''
<section aria-labelledby="titulo-pagamentos">
  <div class="cc-table-header"><h2 id="titulo-pagamentos">${_tituloDoPagamento()}</h2></div>''',
    );
    if (pagamentos.isNotEmpty) {
      buffer.writeln('<ul class="cc-pessoas">');
      for (final p in pagamentos) {
        _umPagamento(buffer, p);
      }
      buffer.writeln('</ul>');
    }
    if (falta > 0) {
      _pagar(buffer, falta);
    }
    buffer.writeln('</section>');
  }

  String _tituloDoPagamento() {
    final falta = situacao.falta;
    if (falta <= 0) {
      return 'Pagamento';
    }
    return pagamentos.isEmpty
        ? 'Ainda não foi pago'
        : 'Falta pagar ${esc(reais(falta))}';
  }

  void _umPagamento(StringBuffer buffer, Pagamento p) {
    final situacao = p.conferidoNoBanco
        ? '<small>Conferido com o extrato do banco</small>'
        : '';
    buffer.writeln(
      '<li><p>${esc(pagamentoPorExtenso(p))}${pagamentos.length > 1 ? ', <strong>${esc(reais(p.valor))}</strong>' : ''}$situacao'
      '${p.bomPara == null || !p.chequeAguardando ? '' : '<small>Bom para ${formatarData(p.bomPara!)}</small>'}'
      '${p.observacao.isEmpty ? '' : '<small>${esc(p.observacao)}</small>'}</p>'
      '<div class="cc-row-actions cc-no-print">',
    );
    final volta = 'gasto-${_gasto.id}';
    if (p.chequeAguardando) {
      escreverBaixa(
        buffer,
        p,
        hoje: hoje,
        volta: volta,
        conferir: conferir,
        rotulo: 'Caiu na conta no dia',
      );
    }
    if (p.conferidoNoBanco) {
      buffer.writeln(
        acaoComAviso(
          abrir: 'Não é este no banco',
          aviso:
              'O pagamento continua lançado. A saída do banco volta para a '
              'lista do que ninguém lançou${p.eCheque ? ', e o cheque volta a esperar' : ''}.',
          acao: 'desligar',
          botao: 'Desfazer a ligação',
          campos: {'id_pagamento': p.id, 'volta': volta},
        ),
      );
    } else {
      if (p.eCheque && !p.chequeAguardando) {
        buffer.writeln(formularioDesfazerBaixa(p, volta: volta));
      }
      if (!_daColheita) {
        _corrigirPagamento(buffer, p);
        buffer.writeln(
          acaoComAviso(
            abrir: 'Apagar pagamento',
            aviso: 'O gasto continua lançado e volta a ficar por pagar.',
            acao: 'apagar-pagamento',
            botao: 'Apagar este pagamento',
            campos: {
              'id_pagamento': p.id,
              'id_gasto': _gasto.id,
              'visto': retratoDoPagamento(p),
            },
          ),
        );
      }
    }
    buffer.writeln('</div></li>');
  }

  void _corrigirPagamento(StringBuffer buffer, Pagamento p) {
    final id = 'pg${p.id}';
    final conferindo = conferir == 'pagamento-${p.id}';
    buffer.writeln('''
<details class="cc-na-linha cc-na-linha--larga"${conferindo ? ' open' : ''}><summary>Corrigir pagamento</summary>
<form method="post" action="/acao/gastos/mudar-pagamento" data-rascunho>
  <input type="hidden" name="id_gasto" value="${_gasto.id}">
  <input type="hidden" name="id_pagamento" value="${p.id}">
  <input type="hidden" name="visto" value="${retratoDoPagamento(p)}">
  ${_valorEDia(id, p.valor, p.data)}''');
    escreverComoPagou(
      buffer,
      id: id,
      forma: p.forma,
      numeroCheque: p.numeroCheque,
      banco: p.eCheque ? p.chequeBanco : opcoes.bancoDoCheque,
      bomPara: p.bomPara,
      quemRecebeu: p.quemRecebeu,
    );
    buffer.writeln('''
  <div class="cc-field">
    <label class="cc-label" for="${id}_obs">Observação</label>
    <input id="${id}_obs" class="cc-input" type="text" name="observacao" maxlength="255" value="${esc(p.observacao)}">
  </div>
  ${caixaConferi(mostrar: conferindo, texto: 'Conferi, pode salvar')}
  <button type="submit" class="cc-btn cc-btn--secundario">Salvar pagamento</button>
</form></details>''');
  }

  void _pagar(StringBuffer buffer, double falta) {
    buffer.writeln('''
<form method="post" action="/acao/gastos/pagar" class="cc-ficha cc-ficha--media cc-abaixo cc-no-print" id="pagar" data-rascunho>
  <h3 class="cc-section-title">Dizer como pagou</h3>
  <input type="hidden" name="id_gasto" value="${_gasto.id}">
  ${_valorEDia('pagar', falta, hoje)}''');
    escreverComoPagou(buffer, id: 'pagar', banco: opcoes.bancoDoCheque);
    buffer.writeln('''
  ${caixaConferi(mostrar: conferir == 'pagar', texto: 'Conferi, pode salvar')}
  <button type="submit" class="cc-btn cc-btn--principal">Salvar pagamento</button>
</form>''');
  }

  static String _valorEDia(String id, double valor, DateTime? dia) =>
      '''
<div class="cc-form-grid cc-form-grid--curto">
  <div class="cc-field">
    <label class="cc-label" for="${id}_valor">Quanto pagou (R\$)</label>
    <input id="${id}_valor" class="cc-input" type="text" inputmode="decimal" name="valor" autocomplete="off" value="${esc(dinheiroNoCampo(valor))}" required>
  </div>
  <div class="cc-field">
    <label class="cc-label" for="${id}_dia">Dia em que pagou</label>
    <input id="${id}_dia" class="cc-input" type="date" name="data_pagamento" value="${diaNoCampo(dia)}" required>
  </div>
</div>''';

  // --------------------------------------------------------------- recibos

  void _recibos(StringBuffer buffer) {
    buffer.writeln('''
<section id="recibos" aria-labelledby="titulo-recibos">
  <div class="cc-table-header"><h2 id="titulo-recibos">Recibo</h2></div>''');
    if (recibos.isNotEmpty) {
      buffer.writeln('<ul class="cc-recibos">');
      for (final r in recibos) {
        final apagar = acaoComAviso(
          abrir: 'Apagar',
          aviso: r.temFoto
              ? 'A foto é apagada e não dá para trazer de volta.'
              : 'O nome da foto sai daqui.',
          acao: 'apagar-recibo',
          botao: 'Apagar recibo',
          campos: {'id_recibo': r.id, 'id_gasto': _gasto.id},
        );
        buffer.writeln('<li>${_foto(r)}$apagar</li>');
      }
      buffer.writeln('</ul>');
    }
    if (recibos.length < maximoDeRecibos) {
      buffer.writeln('''
<form method="post" action="/acao/gastos/juntar-recibo?id_gasto=${_gasto.id}" enctype="multipart/form-data" class="cc-ficha--media cc-abaixo cc-no-print">
  <input type="hidden" name="id_gasto" value="${_gasto.id}">''');
      escreverFotos(
        buffer,
        id: 'juntar',
        rotulo: recibos.isEmpty ? 'Foto do recibo ou da nota' : 'Mais uma foto',
        obrigatoria: true,
      );
      buffer.writeln('''
  <button type="submit" class="cc-btn cc-btn--secundario">Guardar foto</button>
</form>''');
    }
    buffer.writeln('</section>');
  }

  static String _foto(Recibo r) {
    final nome = esc(r.nome);
    if (!r.temFoto) {
      return '<span class="cc-recibos__pdf">Sem a foto</span>'
          '<p class="cc-recibos__nome">$nome<br><small>A foto não veio na '
          'cópia dos dados. Procure o recibo de papel.</small></p>';
    }
    final href = linkDoReciboDoGasto(r);
    final imagem = r.formato.imagem
        ? '<img src="$href" alt="Recibo $nome" loading="lazy">'
        : '<span class="cc-recibos__pdf">PDF</span>';
    return '<a href="$href" target="_blank" rel="noopener">$imagem'
        '<span class="cc-recibos__nome">$nome</span></a>';
  }

  // -------------------------------------------------------------- corrigir

  void _daOutraTela(StringBuffer buffer) {
    final link = linkDaAba(
      'colheita',
      parametros: {'ver': 'recibos', 'pagamento': '${_gasto.origem!.id}'},
    );
    buffer.writeln(
      '<section class="cc-no-print"><p>Este gasto é o pagamento da colheita. Para mudar ou '
      'desfazer, <a href="$link">abra o recibo na Colheita</a>.</p></section>',
    );
  }

  void _corrigir(StringBuffer buffer) {
    final g = _gasto;
    final conferindo = conferir == 'mudar';
    buffer.writeln('''
<section class="cc-no-print" id="corrigir" aria-label="Corrigir ou apagar">
<details class="cc-abrir"${conferindo ? ' open' : ''}>
  <summary>Corrigir este gasto</summary>
  <form method="post" action="/acao/gastos/mudar" class="cc-ficha cc-ficha--media" data-gasto data-rascunho>
    <input type="hidden" name="id_gasto" value="${g.id}">
    <input type="hidden" name="visto" value="${retratoDoGasto(g)}">''');
    escreverOQueFoi(buffer, opcoes, GastoNaTela.de(g), id: 'cg');
    buffer.writeln('''
    <div class="cc-form-grid cc-form-grid--curto">
      <div class="cc-field">
        <label class="cc-label" for="cg_vencimento">Vence em (se tiver dia)</label>
        <input id="cg_vencimento" class="cc-input" type="date" name="vencimento" value="${diaNoCampo(g.vencimento)}">
      </div>
    </div>
    <div class="cc-field" data-so-se="nao_sei=sim">
      <label class="cc-label" for="cg_explicacao">Explicação (se já souber)</label>
      <input id="cg_explicacao" class="cc-input" type="text" name="explicacao" maxlength="255" value="${esc(g.explicacao)}">
    </div>''');
    escreverDeQuem(
      buffer,
      opcoes.pessoas,
      id: 'cg',
      marcadas: {for (final p in g.pessoas) p.idPessoa},
    );
    escreverMaisDetalhes(buffer, GastoNaTela.de(g), id: 'cg');
    buffer.writeln('''
    ${caixaConferi(mostrar: conferindo, texto: 'Conferi, pode salvar')}
    <button type="submit" class="cc-btn cc-btn--principal">Salvar correção</button>
  </form>
</details>
<details class="cc-recusar">
  <summary>Apagar este gasto</summary>
  <form method="post" action="/acao/gastos/apagar">
    <input type="hidden" name="id_gasto" value="${g.id}">
    <input type="hidden" name="visto" value="${retratoDoGasto(g, pagamentos: pagamentos)}">
    <p class="cc-antes">O gasto sai do extrato, com ${pagamentos.isEmpty ? '' : 'o pagamento e '}as fotos dele. Quem apagou fica escrito no Histórico.</p>
    <button type="submit" class="cc-btn cc-btn--perigo">Apagar gasto</button>
  </form>
</details>
</section>''');
  }
}

/// O gasto do endereço foi apagado.
class GastoQueNaoExiste extends ParteDosGastos {
  const GastoQueNaoExiste();

  @override
  String get aba => 'extrato';

  @override
  void desenhar(StringBuffer buffer) => escreverVazio(
    buffer,
    titulo: 'Este gasto não existe mais',
    textoHtml:
        'Alguém apagou. Quem foi e quando estão em '
        '<a href="${linkDaAba('historico')}">Histórico</a>. '
        '<a href="${linkDosGastos('extrato')}">Voltar para o extrato</a>',
  );
}
