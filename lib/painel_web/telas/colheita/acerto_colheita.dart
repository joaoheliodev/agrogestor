import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';

/// O que uma pessoa tem para receber, na lista do acerto.
typedef ParaReceber = ({
  PessoaEquipe pessoa,
  TotalColheita emAberto,
  double adiantamento,
});

/// **Acerto**: quem tem colheita para receber.
class ListaDoAcerto extends ParteDaColheita {
  final List<ParaReceber> paraReceber;

  /// A equipe, para dar adiantamento a quem ainda não colheu. De quem recebe
  /// só CLT não haveria do que descontar.
  final List<PessoaEquipe> pessoas;

  /// Talhões em que falta o peso ou o valor do alqueire.
  final List<String> semMedida;

  const ListaDoAcerto({
    required this.paraReceber,
    required this.pessoas,
    this.semMedida = const [],
  });

  @override
  String get aba => 'acerto';

  static double _falta(ParaReceber r) =>
      faltaPagar(r.emAberto.valor, r.adiantamento);

  @override
  void desenhar(StringBuffer buffer) {
    buffer.writeln('<div class="cc-stack">');
    if (paraReceber.isEmpty) {
      escreverVazio(
        buffer,
        titulo: 'Ninguém tem colheita para receber',
        textoHtml:
            'Quando você lançar a colheita do dia em '
            '<a href="${linkDaColheita('lancar')}">Lançar</a>, quem colheu '
            'aparece aqui.',
      );
    } else {
      escreverFaltaMedida(buffer, semMedida);
      _lista(buffer);
    }
    _escolherPessoa(buffer);
    buffer.writeln('</div>');
  }

  void _lista(StringBuffer buffer) {
    final lista = [...paraReceber]
      ..sort(
        (a, b) =>
            normalizar(a.pessoa.nome).compareTo(normalizar(b.pessoa.nome)),
      );
    final total = somar(lista.map(_falta));
    final comColheita = lista.where((r) => !r.emAberto.vazio).length;
    final comValor = lista.where((r) => r.emAberto.valor > 0).length;
    buffer.writeln('''
<section aria-labelledby="titulo-para-receber">
  <div class="cc-table-header cc-table-header--linha">
    <div>
      <h2 id="titulo-para-receber">${contar(comColheita, 'pessoa', 'pessoas')} para acertar, ${esc(reais(total))}</h2>
      <p>Escolha a pessoa para marcar os dias e ver quanto pagar.</p>
    </div>
    ${comValor > 1 ? '<a class="cc-btn cc-btn--secundario cc-no-print" href="${linkDaColheita('turma')}">Acertar a turma toda</a>' : ''}
  </div>''');
    if (lista.length > 12) {
      buffer.writeln('''
  <div class="cc-field cc-busca cc-no-print">
    <label class="cc-label" for="busca_acerto">Buscar pessoa</label>
    <input id="busca_acerto" class="cc-input" type="search" data-filtra="tabela_acerto">
  </div>''');
    }
    // A coluna do adiantamento só aparece quando alguém recebeu.
    final adiantou = lista.any((r) => r.adiantamento > 0);
    buffer.writeln(
      '''
  <div class="cc-table-scroll"><table class="cc-tabela" id="tabela_acerto"><thead><tr>
    <th>Pessoa</th><th class="cc-num cc-hide-mobile">Dias</th><th class="cc-num">Alqueires</th>${adiantou ? '<th class="cc-num cc-hide-mobile">Valor</th><th class="cc-num cc-hide-mobile">Adiantado</th>' : ''}<th class="cc-num">Falta pagar</th>
    <th class="cc-no-print"><span class="cc-so-leitor">Acerto</span></th></tr></thead><tbody>''',
    );
    for (final r in lista) {
      final p = r.pessoa;
      final t = r.emAberto;
      final abrir = linkDaColheita('acerto', mais: {'pessoa_id': '${p.id}'});
      final contaDoAdiantamento = !adiantou
          ? ''
          : '<td class="cc-num cc-hide-mobile">${t.valor == 0 ? '' : esc(reais(t.valor))}</td>'
                '<td class="cc-num cc-hide-mobile">${r.adiantamento == 0 ? '' : esc(reais(r.adiantamento))}</td>';
      final falta = t.valor > 0
          ? esc(reais(_falta(r)))
          : t.vazio
          ? ''
          : etiqueta('Falta o valor', Tom.pendente);
      buffer.writeln(
        '<tr data-busca="${esc(p.nome)}"><td><strong>${esc(p.nome)}</strong>${p.ativo ? '' : '<small>Já saiu da fazenda</small>'}</td>'
        '<td class="cc-num cc-hide-mobile">${t.vazio ? '' : t.dias}</td>'
        '<td class="cc-num">${t.vazio ? '' : quantidadeBr(t.alqueires, 2)}</td>'
        '$contaDoAdiantamento'
        '<td class="cc-num">$falta</td>'
        '<td class="cc-no-print"><a href="$abrir" aria-label="Fazer o acerto de ${esc(p.nome)}">Fazer acerto</a></td></tr>',
      );
    }
    buffer.writeln('''
  </tbody></table></div>
  <p class="cc-abaixo" data-sem-resultado="tabela_acerto" hidden>Ninguém com esse nome para acertar.</p>
</section>''');
  }

  void _escolherPessoa(StringBuffer buffer) {
    final lista = [
      for (final p in pessoas)
        if (p.ativo && !p.soClt) p,
    ]..sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));
    if (lista.isEmpty) {
      return;
    }
    buffer.writeln('''
<section class="cc-no-print" aria-labelledby="titulo-dar-adiantamento">
  <div class="cc-table-header"><h2 id="titulo-dar-adiantamento">Dar adiantamento</h2></div>
  <form method="get" action="/" class="cc-filtros">
    <input type="hidden" name="aba" value="colheita">
    <input type="hidden" name="ver" value="acerto">
    <div class="cc-field">
      <label class="cc-label" for="adi_pessoa">Para quem</label>
      <select id="adi_pessoa" class="cc-select" name="pessoa_id" required>
        <option value="">Escolha</option>''');
    escreverOpcoes(buffer, lista, valor: (p) => p.id, texto: (p) => p.nome);
    buffer.writeln('''
      </select>
    </div>
    <button type="submit" class="cc-btn cc-btn--secundario">Continuar</button>
  </form>
</section>''');
  }
}

/// **Acerto** de uma pessoa: escolher os dias, ver quanto pagar e fechar.
class AcertoDaPessoa extends ParteDaColheita {
  final DateTime hoje;
  final ContaDaPessoa conta;
  final Map<int, Talhao> talhoes;

  /// Dias em que a pessoa já recebeu por parte da colheita.
  final Set<DateTime> pagosEmParte;

  /// Banco do último cheque lançado, para não escrever de novo.
  final String? bancoDoCheque;
  final bool pedirConferencia;

  /// A caixa "Conferi" é para o adiantamento, e não para o acerto.
  final bool conferirAdiantamento;

  const AcertoDaPessoa({
    required this.hoje,
    required this.conta,
    required this.talhoes,
    this.pagosEmParte = const {},
    this.bancoDoCheque,
    this.pedirConferencia = false,
    this.conferirAdiantamento = false,
  });

  @override
  String get aba => 'acerto';

  PessoaEquipe get _pessoa => conta.pessoa;

  @override
  void desenhar(StringBuffer buffer) {
    final nome = esc(_pessoa.nome);
    buffer.writeln('''
<div class="cc-table-header cc-table-header--linha">
  <h2>${conta.dias.isEmpty ? nome : 'Acerto de $nome'}</h2>
  <p><a href="${linkDaColheita('acerto')}">Voltar para a lista</a></p>
</div>
<div class="cc-stack">''');
    if (conta.dias.isEmpty) {
      buffer.writeln('<p>Nenhum dia de colheita para receber.</p>');
    } else {
      _acerto(buffer);
    }
    _adiantamento(buffer);
    buffer.writeln(
      '<p><a href="${linkDaColheita('recibos', mais: {'pessoa_id': '${_pessoa.id}'})}">O que $nome já recebeu</a></p></div>',
    );
  }

  void _acerto(StringBuffer buffer) {
    final prontos = [
      for (final d in conta.dias)
        if (d.valor != null) d,
    ];
    final bruto = somar([for (final d in prontos) d.valor!]);
    final desconto = conta.adiantamento < bruto ? conta.adiantamento : bruto;
    buffer.writeln('''
<form method="post" action="/acao/colheita/acerto" class="cc-aplicar" data-acerto data-rascunho>
  <input type="hidden" name="pessoa_id" value="${_pessoa.id}">
  <input type="hidden" name="total_visto" value="" data-total-visto data-fora-do-rascunho>
  <div class="cc-ficha">
    <section class="cc-parte" aria-labelledby="titulo-dias-acerto">
      <h2 id="titulo-dias-acerto">Dias que vai pagar</h2>''');
    final falta = conta.dias.where((d) => d.valor == null).firstOrNull;
    if (falta != null) {
      escreverAviso(
        buffer,
        tom: Tom.pendente,
        titulo: 'Tem dia sem o peso ou o valor do alqueire',
        detalheHtml:
            'Preencha em <a href="${linkDoPesoEValor(falta.data)}">Peso e valor</a> '
            'para poder pagar esses dias.',
      );
    }
    _dias(buffer);
    buffer.writeln('''
    </section>
    <section class="cc-parte" aria-labelledby="titulo-pagamento-acerto">
      <h2 id="titulo-pagamento-acerto">Pagamento</h2>
      <div class="cc-form-grid cc-form-grid--topo">
        <div class="cc-field">
          <label class="cc-label" for="ac_data">Dia do pagamento</label>
          <input id="ac_data" class="cc-input" type="date" name="data" value="${dataIso(hoje)}" required>
        </div>''');
    if (conta.adiantamento > 0) {
      buffer.writeln('''
        <div class="cc-field">
          <label class="cc-label" for="ac_desconto">Descontar do adiantamento (R\$)</label>
          <input id="ac_desconto" class="cc-input" type="text" inputmode="decimal" name="desconto" value="${_dinheiro(desconto)}" autocomplete="off" aria-describedby="ac_desconto_ajuda" data-saldo="${centesimos(conta.adiantamento)}">
          <p id="ac_desconto_ajuda" class="cc-ajuda-campo">Já recebeu ${esc(reais(conta.adiantamento))} adiantado.</p>
        </div>''');
    }
    buffer.writeln(
      '</div><fieldset class="cc-area-group" data-se-tem-que-pagar>',
    );
    escreverFormaDePagamento(
      buffer,
      id: 'ac',
      nome: _pessoa.nome,
      chavePix: _pessoa.chavePix,
      banco: bancoDoCheque,
    );
    buffer.writeln('''
      </fieldset>
    </section>
  </div>
  <aside class="cc-aplicar__conta" aria-labelledby="titulo-conta-acerto">
    <h2 id="titulo-conta-acerto" class="cc-section-title">Conta do acerto</h2>
    <p data-conta-vazia hidden>Marque pelo menos um dia.</p>
    <dl class="cc-conta" data-conta aria-live="polite" hidden></dl>
    ${caixaConferi(mostrar: pedirConferencia && !conferirAdiantamento, texto: 'Conferi, pode fechar')}
    <button type="submit" class="cc-btn cc-btn--principal">Fechar acerto</button>
  </aside>
</form>''');
  }

  /// O valor para um campo de digitar: "1.234,50", sem o R$.
  static String _dinheiro(double valor) =>
      reais(valor).replaceFirst('R\$ ', '');

  void _dias(StringBuffer buffer) {
    buffer.writeln(
      '''
<table class="cc-tabela cc-tabela--linhas cc-tabela--dias" data-marcar-todos><thead><tr>
  <th>Dia</th><th>Colheu</th><th class="cc-num">Valor</th></tr></thead><tbody>''',
    );
    for (final d in conta.dias) {
      final valor = d.valor;
      final iso = dataIso(d.data);
      final caixa = valor == null
          ? '<span class="cc-check-card"><input type="checkbox" disabled aria-label="${formatarData(d.data)}, falta o valor">'
                '<span>${formatarData(d.data)}<small>${_semana(d.data)}</small></span></span>'
          : '<label class="cc-check-card"><input type="checkbox" name="dias" value="$iso" checked '
                'data-valor="${centesimos(valor)}" data-alqueires="${centesimos(d.alqueires)}">'
                '<span>${formatarData(d.data)}<small>${_semana(d.data)}</small></span></label>';
      buffer.writeln(
        '<tr><td>$caixa</td><td>${[for (final l in d.linhas) _colhido(l)].join()}'
        '${pagosEmParte.contains(d.data) ? '<small>Já recebeu outra parte deste dia</small>' : ''}</td>'
        '<td class="cc-num">${valor == null ? etiqueta('Falta o valor', Tom.pendente) : esc(reais(valor))}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table>');
  }

  /// "3,41 alqueires no talhão Baixada" e, embaixo, "116 kg, R$ 30,00 o
  /// alqueire".
  String _colhido(LinhaColheita l) {
    final p = l.producao;
    final q = p.quantidade;
    final kg = p.pesoKg;
    final v = p.valorAlqueire;
    final nome = talhoes[l.talhaoId]?.nome ?? '#${l.talhaoId}';
    final quilos = kg == null ? null : '${quantidadeBr(kg, 2)} kg';
    final quanto = q == null ? quilos! : alqueiresPorExtenso(q);
    final conta = [
      if (q != null && quilos != null) quilos,
      if (v != null) '${reais(v)} o alqueire',
    ].join(', ');
    return '<div>${esc('$quanto no talhão $nome')}'
        '${conta.isEmpty ? '' : '<small>${esc(conta)}</small>'}</div>';
  }

  static String _semana(DateTime dia) =>
      formatarDiaPorExtenso(dia).split(',').first;

  void _adiantamento(StringBuffer buffer) {
    final aberto = conta.dias.isEmpty || conferirAdiantamento;
    buffer.writeln('''
<details class="cc-abrir cc-no-print" id="sec-adiantamento"${aberto ? ' open' : ''}>
  <summary>Dar adiantamento</summary>
  <form method="post" action="/acao/colheita/adiantar" class="cc-ficha cc-ficha--media" data-rascunho>
    <input type="hidden" name="pessoa_id" value="${_pessoa.id}">
    <p class="cc-antes">Dinheiro que ${esc(_pessoa.nome)} recebe antes do acerto. Fica guardado para descontar depois.${conta.adiantamento > 0 ? ' Já tem ${esc(reais(conta.adiantamento))} para descontar.' : ''}</p>
    <div class="cc-form-grid">
      <div class="cc-field">
        <label class="cc-label" for="ad_valor">Valor (R\$)</label>
        <input id="ad_valor" class="cc-input" type="text" inputmode="decimal" name="valor" autocomplete="off" placeholder="Ex.: 200,00" required>
      </div>
      <div class="cc-field">
        <label class="cc-label" for="ad_data">Dia do pagamento</label>
        <input id="ad_data" class="cc-input" type="date" name="data" value="${dataIso(hoje)}" required>
      </div>
    </div>''');
    escreverFormaDePagamento(
      buffer,
      id: 'ad',
      nome: _pessoa.nome,
      chavePix: _pessoa.chavePix,
      banco: bancoDoCheque,
    );
    buffer.writeln('''
    ${caixaConferi(mostrar: conferirAdiantamento, texto: 'Conferi, pode salvar')}
    <button type="submit" class="cc-btn cc-btn--secundario">Salvar adiantamento</button>
  </form>
</details>''');
  }
}
