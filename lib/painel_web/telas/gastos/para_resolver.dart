import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/pendencias.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/cheques_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';

/// "2 pagamentos sem explicação, 1 conta atrasada": o que há em cada assunto.
String resumoDasPendencias(PendenciasDosGastos p) => [
  if (p.semExplicacao.length + p.saidas.length case final n when n > 0)
    contar(n, 'pagamento sem explicação', 'pagamentos sem explicação'),
  if (_quantosFixos(p, EstadoFixo.diferente) case final n when n > 0)
    contar(n, 'gasto fixo diferente', 'gastos fixos diferentes'),
  if (_quantosFixos(p, EstadoFixo.faltou) case final n when n > 0)
    contar(n, 'gasto fixo sem lançar', 'gastos fixos sem lançar'),
  if (p.atrasadas.length case final n when n > 0)
    contar(n, 'conta atrasada', 'contas atrasadas'),
  if (p.chequesParados.length case final n when n > 0)
    contar(n, 'cheque parado', 'cheques parados'),
  if (p.paraConferir.length case final n when n > 0)
    contar(n, 'lançamento para conferir', 'lançamentos para conferir'),
  if (p.fixosSemValor.length case final n when n > 0)
    contar(n, 'gasto fixo sem valor', 'gastos fixos sem valor'),
].join(', ');

int _quantosFixos(PendenciasDosGastos p, EstadoFixo estado) =>
    p.fixos.where((f) => f.estado == estado).length;

/// Quantas linhas de cada assunto aparecem antes de "e mais N".
const _linhasPorAssunto = 30;

/// **Para resolver**: tudo o que espera uma resposta da secretária, cada coisa
/// com o que dá para fazer ali mesmo.
class ParaResolver extends ParteDosGastos {
  final DateTime hoje;
  final PendenciasDosGastos pendencias;

  const ParaResolver({required this.hoje, required this.pendencias});

  @override
  String get aba => 'resolver';

  @override
  void desenhar(StringBuffer buffer) {
    final p = pendencias;
    if (p.nada) {
      escreverVazio(
        buffer,
        titulo: 'Nada para resolver',
        textoHtml:
            'Aqui aparecem os pagamentos que ninguém sabe o que são, os gastos '
            'fixos que vieram diferentes, as contas vencendo e os cheques '
            'parados.',
      );
      return;
    }
    buffer.writeln('<div class="cc-stack">');
    _semExplicacao(buffer);
    _fixos(buffer);
    _paraPagar(buffer);
    _cheques(buffer);
    _paraConferir(buffer);
    _fixosSemValor(buffer);
    buffer.writeln('</div>');
  }

  /// Uma parte da lista, com o título e as linhas em ficha.
  void _assunto<T>(
    StringBuffer buffer, {
    required String id,
    required String titulo,
    required String explicacao,
    required List<T> itens,
    required void Function(T item) linha,
    String? tudoEm,
  }) {
    if (itens.isEmpty) {
      return;
    }
    buffer.writeln('''
<section id="$id" aria-labelledby="titulo-$id">
  <div class="cc-table-header"><h2 id="titulo-$id">${esc(titulo)}</h2><p>${esc(explicacao)}</p></div>
  <ul class="cc-pessoas">''');
    itens.take(_linhasPorAssunto).forEach(linha);
    buffer.writeln('</ul>');
    final sobram = itens.length - _linhasPorAssunto;
    if (sobram > 0) {
      buffer.writeln(
        '<p class="cc-abaixo">E mais $sobram'
        '${tudoEm == null ? '. Resolva estes que os outros aparecem.' : ' em <a href="${linkDosGastos(tudoEm)}">${esc(_textoDaAba(tudoEm))}</a>.'}</p>',
      );
    }
    buffer.writeln('</section>');
  }

  static String _textoDaAba(String codigo) =>
      ParteDosGastos.abas.firstWhere((a) => a.codigo == codigo).texto;

  void _semExplicacao(StringBuffer buffer) {
    final p = pendencias;
    _assunto<Object>(
      buffer,
      id: 'sem-explicacao',
      titulo: 'Ninguém sabe o que foi',
      explicacao:
          'No extrato da fazenda aparecem como não identificados até alguém '
          'explicar.',
      itens: [...p.semExplicacao, ...p.saidas],
      linha: (item) {
        if (item is ContaDoMes) {
          _gastoSemExplicacao(buffer, item);
        } else if (item is SituacaoDaSaida) {
          escreverSaidaPorResolver(
            buffer,
            item,
            motivo: 'Saiu do banco e ninguém lançou',
          );
        }
      },
      tudoEm: p.saidas.length > _linhasPorAssunto ? 'banco' : null,
    );
  }

  void _gastoSemExplicacao(StringBuffer buffer, ContaDoMes g) {
    final id = 'ex_${g.id}';
    buffer.writeln('''
<li>
  <p><strong>${esc(reais(g.valor))}</strong> em ${formatarData(g.dia)}<small>${esc(_quemLancou(g))}</small></p>
  <form method="post" action="/acao/gastos/explicar" class="cc-explicar" data-rascunho>
    ${campoVolta('resolver')}
    <input type="hidden" name="id_gasto" value="${g.id}">
    <div class="cc-field">
      <label class="cc-label" for="$id">O que foi</label>
      <input id="$id" class="cc-input" type="text" name="explicacao" maxlength="255" autocomplete="off" required>
    </div>
    <button type="submit" class="cc-btn cc-btn--secundario">Salvar explicação</button>
    <a href="${linkDoGasto(g.id)}">Abrir o gasto</a>
  </form>
</li>''');
  }

  static String _quemLancou(ContaDoMes g) => [
    if (g.descricao.isNotEmpty) g.descricao,
    'Lançado${g.lancadoPor.isEmpty ? '' : ' por ${g.lancadoPor}'} como não '
        'identificado',
  ].join('. ');

  void _fixos(StringBuffer buffer) => _assunto(
    buffer,
    id: 'fixos',
    titulo: 'Gasto fixo diferente do combinado',
    explicacao:
        'Diga o que aconteceu, e o aviso sai daqui. A dona da fazenda vê a '
        'explicação no extrato.',
    itens: pendencias.fixos,
    linha: (f) => _fixo(buffer, f),
  );

  void _fixo(StringBuffer buffer, FixoDoMes f) {
    final faltou = f.estado == EstadoFixo.faltou;
    final id = 'fx_${f.mes.iso}_${f.conta.hashCode.abs()}';
    final escondidos =
        '${campoVolta('resolver')}'
        '<input type="hidden" name="conta" value="${esc(f.conta)}">'
        '<input type="hidden" name="mes" value="${f.mes.iso}">'
        '<input type="hidden" name="visto" value="${retratoDoFixo(f)}">';
    buffer.writeln(
      '<li><p>${esc(f.frase)}</p><div class="cc-row-actions cc-abaixo">',
    );
    if (faltou) {
      buffer.writeln(
        '''
<a class="cc-btn cc-btn--secundario cc-btn-sm" href="${linkDosGastos('lancar', mais: {'conta': f.conta, 'mes': f.mes.iso, 'volta': 'resolver'})}">Lançar agora</a>
<form method="post" action="/acao/gastos/fixo-encerrar">$escondidos<button type="submit" class="cc-btn cc-btn--texto cc-btn-sm">Acabou, não vem mais</button></form>''',
      );
    } else {
      buffer.writeln(
        '''
<form method="post" action="/acao/gastos/fixo-mudou">$escondidos<button type="submit" class="cc-btn cc-btn--secundario cc-btn-sm">Mudou de vez, agora é ${esc(reais(f.lancado))}</button></form>
<a href="${linkDosGastos('extrato', mais: {'de': f.mes.iso, 'ate': f.mes.iso, 'conta': f.conta})}">Ver o que foi lançado</a>''',
      );
    }
    buffer.writeln('''
</div>
<form method="post" action="/acao/gastos/fixo-so-este-mes" class="cc-explicar" data-rascunho>
  $escondidos
  <div class="cc-field">
    <label class="cc-label" for="$id">${faltou ? 'Não teve neste mês. Por quê?' : 'Foi só neste mês. Por quê?'}</label>
    <input id="$id" class="cc-input" type="text" name="explicacao" maxlength="255" autocomplete="off" required placeholder="${faltou ? 'Ex.: o aluguel foi descontado da reforma' : 'Ex.: veio com multa'}">
  </div>
  <button type="submit" class="cc-btn cc-btn--secundario">Salvar explicação</button>
</form>
</li>''');
  }

  void _paraPagar(StringBuffer buffer) {
    final atrasadas = pendencias.atrasadas.length;
    _assunto<Object>(
      buffer,
      id: 'para-pagar',
      titulo: atrasadas == 0
          ? 'Vence nos próximos $diasAntesDeVencer dias'
          : 'Para pagar, ${contar(atrasadas, 'conta atrasada', 'contas atrasadas')}',
      explicacao: 'Depois de pagar, abra a conta e diga como pagou.',
      itens: [...pendencias.aPagar, ...pendencias.fixosChegando],
      linha: (item) {
        if (item is Vencimento) {
          _vencimento(buffer, item);
        } else if (item is FixoDoMes) {
          buffer.writeln(
            '<li class="cc-linha-de-acao"><p>${esc(item.frase)}<small>O combinado é ${esc(reais(item.fixo.valor))}</small></p>'
            '<a class="cc-btn cc-btn--secundario cc-btn-sm" href="${linkDosGastos('lancar', mais: {'conta': item.conta, 'mes': item.mes.iso, 'volta': 'resolver'})}">Lançar</a></li>',
          );
        }
      },
    );
  }

  void _vencimento(StringBuffer buffer, Vencimento v) {
    final g = v.situacao.conta;
    final dias = v.diasParaVencer;
    final quando = switch (dias) {
      < 0 => etiqueta('Venceu há ${contar(-dias, 'dia', 'dias')}', Tom.erro),
      0 => etiqueta('Vence hoje', Tom.pendente),
      _ => 'Vence em ${contar(dias, 'dia', 'dias')}',
    };
    buffer.writeln(
      '<li class="cc-linha-de-acao"><p><strong>${esc(g.titulo)}</strong>, falta pagar ${esc(reais(v.situacao.falta))}'
      '<small>$quando${dias == 0 ? '' : ' (${formatarData(g.vencimento!)})'}</small></p>'
      '<a class="cc-btn cc-btn--secundario cc-btn-sm" href="${linkDosGastos('gasto', mais: {'id': '${g.id}'}, ancora: 'pagar')}">Dizer como pagou</a></li>',
    );
  }

  void _cheques(StringBuffer buffer) => _assunto(
    buffer,
    id: 'cheques-parados',
    titulo:
        'Cheque há mais de $diasChequeMuitoTempo dias sem ninguém descontar',
    explicacao: textoDoChequeVelho,
    itens: pendencias.chequesParados,
    linha: (c) => buffer.writeln(
      '<li class="cc-linha-de-acao"><p>${esc(c.pagamento.numeroCheque.isEmpty ? 'Cheque sem número' : 'Cheque ${c.pagamento.numeroCheque}')}, <strong>${esc(reais(c.valor))}</strong>'
      '<small>Entregue ${esc(haQuantosDias(c.dias ?? 0))}${c.pagamento.quemRecebeu.isEmpty ? '' : ' para ${esc(c.pagamento.quemRecebeu)}'}</small></p>'
      '<a class="cc-btn cc-btn--secundario cc-btn-sm" href="${linkDosGastos('cheques')}">Ver nos cheques</a></li>',
    ),
    tudoEm: 'cheques',
  );

  void _paraConferir(StringBuffer buffer) => _assunto(
    buffer,
    id: 'conferir',
    titulo: 'Confira se está certo',
    explicacao: 'Lançamentos que parecem ter algum engano.',
    itens: pendencias.paraConferir,
    linha: (p) => buffer.writeln(
      '<li class="cc-linha-de-acao"><p>${esc(p.tipo.titulo)}<small>${esc(p.texto)}</small></p>'
      '${p.idGasto == null ? '' : '<a class="cc-btn cc-btn--secundario cc-btn-sm" href="${linkDoGasto(p.idGasto)}">Abrir o gasto</a>'}</li>',
    ),
  );

  void _fixosSemValor(StringBuffer buffer) => _assunto(
    buffer,
    id: 'sem-valor',
    titulo: 'Gasto fixo sem o valor de todo mês',
    explicacao:
        'Sem saber quanto costuma ser, o sistema não consegue avisar quando '
        'vem diferente.',
    itens: pendencias.fixosSemValor,
    linha: (c) => buffer.writeln(
      '<li class="cc-linha-de-acao"><p><strong>${esc(c.nome)}</strong></p>'
      '<a class="cc-btn cc-btn--secundario cc-btn-sm" href="${linkDosGastos('tipos', mais: {'fixo': c.nome}, ancora: 'definir-fixo')}">Dizer o valor</a></li>',
    ),
  );
}

/// Uma saída do banco que ninguém lançou, com o caminho para resolver.
/// [motivo] é o que se escreve embaixo, quando o título da lista não diz.
void escreverSaidaPorResolver(
  StringBuffer buffer,
  SituacaoDaSaida s, {
  String motivo = '',
}) {
  final saida = s.saida;
  final embaixo = [
    if (motivo.isNotEmpty) motivo,
    if (s.falta < saida.valor)
      'Saíram ${reais(saida.valor)}, o resto já foi lançado',
  ].join('. ');
  buffer.writeln(
    '<li class="cc-linha-de-acao"><p><strong>${esc(reais(s.falta))}</strong> em ${formatarData(saida.data)}, ${esc(saida.historico.isEmpty ? 'sem texto do banco' : saida.historico)}'
    '${embaixo.isEmpty ? '' : '<small>${esc(embaixo)}</small>'}</p>'
    '<a class="cc-btn cc-btn--secundario cc-btn-sm" href="${linkDosGastos('banco', mais: {'saida': '${saida.id}'})}">Resolver</a></li>',
  );
}
