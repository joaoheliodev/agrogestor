import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// **Lançar**: quanto cada pessoa colheu em um talhão, em um dia. É a mesma
/// tela para corrigir um lançamento.
class LancarColheita extends ParteDaColheita {
  final DateTime dia;

  /// Os números são quilos da balança, e não alqueires.
  final bool emQuilos;
  final bool pedirConferencia;
  final List<Talhao> talhoes;

  /// Serviços contados em alqueires.
  final List<Operacao> servicos;
  final List<PessoaEquipe> pessoas;
  final List<MedidaAlqueire> medidas;

  /// O lançamento que está sendo corrigido.
  final Servico? corrigindo;

  /// O que já foi lançado no [dia].
  final List<LancamentoColhido> doDia;

  const LancarColheita({
    required this.dia,
    required this.emQuilos,
    this.pedirConferencia = false,
    required this.talhoes,
    required this.servicos,
    required this.pessoas,
    required this.medidas,
    this.corrigindo,
    this.doDia = const [],
  });

  @override
  String get aba => 'lancar';

  /// O que cada um já tem no lançamento em correção.
  Map<int, ProducaoPessoa> get _anotado => {
    for (final p in corrigindo?.pessoas ?? const <ProducaoPessoa>[])
      p.pessoaId: p,
  };

  /// Quem está na equipe hoje e quem já está no lançamento, em ordem de nome.
  List<PessoaEquipe> get _lista {
    final anotado = _anotado;
    return [
      for (final p in pessoas)
        if (p.ativo || anotado.containsKey(p.id)) p,
    ]..sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));
  }

  @override
  void desenhar(StringBuffer buffer) {
    final lista = _lista;
    final faltam = [
      if (talhoes.isEmpty)
        (
          nome: 'um talhão',
          href: linkDaAba('cadastros', parametros: {'ver': 'talhoes'}),
        ),
      if (servicos.isEmpty)
        (
          nome: 'um serviço contado em alqueires',
          href: linkDaAba('cadastros', parametros: {'ver': 'servicos'}),
        ),
      if (lista.isEmpty)
        (
          nome: 'quem vai colher',
          href: linkDaAba('equipe', parametros: {'ver': 'temporarios'}),
        ),
    ];
    if (faltam.isNotEmpty) {
      escreverVazio(
        buffer,
        titulo: 'Faltam cadastros para lançar a colheita',
        textoHtml:
            'Cadastre primeiro: ${[for (final f in faltam) '<a href="${f.href}">${f.nome}</a>'].join(', ')}.',
      );
      return;
    }
    final servico = corrigindo;
    final jaPagos = servico?.pessoas.any((p) => p.pago) ?? false;
    buffer.writeln(
      '<form method="post" action="/acao/colheita/lancar" class="cc-aplicar" '
      'id="form-colheita" data-colheita data-rascunho>',
    );
    if (servico != null) {
      buffer.writeln(
        '<input type="hidden" name="servico_id" value="${servico.id}">',
      );
    }
    buffer.writeln('<div class="cc-ficha">');
    _ondeEQuando(buffer, travado: jaPagos);
    _quemColheu(buffer, lista);
    buffer.writeln('''
  </div>
  <aside class="cc-aplicar__conta" aria-labelledby="titulo-total-colheita">
    <h2 id="titulo-total-colheita" class="cc-section-title">Total</h2>
    <p data-conta-vazia>Escreva quanto cada um colheu para ver a soma.</p>
    <dl class="cc-conta" data-conta aria-live="polite" hidden></dl>
    <p class="cc-abaixo" data-falta-medida hidden>Falta o <span data-o-que-falta></span> do alqueire deste talhão. Pode salvar assim: a conta sai quando você preencher em <a href="${linkDaColheita('medidas')}">Peso e valor</a>.</p>
    ${caixaConferi(mostrar: pedirConferencia, texto: 'Conferi, pode salvar')}
    <button type="submit" class="cc-btn cc-btn--principal">${servico == null ? 'Salvar colheita' : 'Salvar correção'}</button>
  </aside>
</form>''');
    if (servico != null) {
      _excluir(buffer, servico, jaPagos: jaPagos);
    } else {
      _lancadoNoDia(buffer);
    }
  }

  void _ondeEQuando(StringBuffer buffer, {required bool travado}) {
    final servico = corrigindo;
    final escolhido = servico?.talhaoIds.singleOrNull;
    buffer.writeln(
      '<section class="cc-parte" aria-labelledby="titulo-onde-colheu">'
      '<h2 id="titulo-onde-colheu">${servico == null ? 'Onde e quando' : 'Corrigir a colheita de ${formatarData(servico.data)}'}</h2>',
    );
    if (travado) {
      buffer.writeln(
        '<p class="cc-antes">Alguém já recebeu por este dia, por isso o dia e '
        'o talhão não mudam. Se estiverem errados, desfaça o acerto em '
        '<a href="${linkDaColheita('recibos')}">Recibos</a>.</p>',
      );
    }
    buffer.writeln('''
<div class="cc-form-grid">
  <div class="cc-field">
    <label class="cc-label" for="col_dia">Dia</label>
    <input id="col_dia" class="cc-input" type="date" name="data" value="${dataIso(servico?.data ?? dia)}"${travado ? ' readonly' : ''} required>
  </div>
  <div class="cc-field">
    <label class="cc-label" for="col_talhao">Talhão</label>
    <select id="col_talhao" class="cc-select" name="talhao_id" required>''');
    final opcoes = [
      for (final t in talhoes)
        if (!travado || t.id == escolhido) t,
    ];
    if (escolhido == null && opcoes.length > 1) {
      buffer.writeln('<option value="">Escolha</option>');
    }
    for (final t in opcoes) {
      buffer.writeln(
        '<option value="${t.id}"${t.id == escolhido ? ' selected' : ''} '
        'data-medidas="${_medidasDe(t)}">${esc(t.nome)} (${esc(t.area.nome)})</option>',
      );
    }
    buffer.writeln('</select></div>');
    _servico(buffer, travado: travado);
    buffer.writeln('</div>');
    if (travado) {
      buffer.writeln(
        '<input type="hidden" name="em" value="${emQuilos ? 'quilos' : 'alqueires'}">',
      );
    } else {
      buffer.writeln('''
<fieldset class="cc-area-group">
  <legend class="cc-area-group__legend">Os números são</legend>
  <div class="cc-check-grid cc-check-grid--curto">
    <label class="cc-check-card"><input type="radio" name="em" value="alqueires"${emQuilos ? '' : ' checked'}><span>Alqueires</span></label>
    <label class="cc-check-card"><input type="radio" name="em" value="quilos"${emQuilos ? ' checked' : ''}><span>Quilos da balança</span></label>
  </div>
</fieldset>''');
    }
    buffer.writeln(
      '<p class="cc-selection-summary" data-medida-do-dia hidden></p></section>',
    );
  }

  /// O serviço só aparece quando há mais de um para escolher.
  void _servico(StringBuffer buffer, {required bool travado}) {
    final atual = corrigindo?.operacao;
    final opcoes = [
      for (final o in servicos)
        if (!travado || o.id == atual?.id) o,
      if (atual != null && !servicos.any((o) => o.id == atual.id)) atual,
    ];
    if (opcoes.length == 1) {
      buffer.writeln(
        '<input type="hidden" name="operacao_id" value="${opcoes.single.id}">',
      );
      return;
    }
    buffer.writeln('''
<div class="cc-field">
  <label class="cc-label" for="col_servico">Serviço</label>
  <select id="col_servico" class="cc-select" name="operacao_id" required>''');
    escreverOpcoes(
      buffer,
      opcoes,
      valor: (o) => o.id,
      texto: (o) => o.descricao,
      escolhida: atual?.id,
    );
    buffer.writeln('</select></div>');
  }

  /// Peso e valor do alqueire do talhão, para a conta ao vivo:
  /// `dia:peso:valor`, do mais novo para o mais antigo.
  String _medidasDe(Talhao talhao) => [
    for (final m in medidas)
      if (m.talhaoId == talhao.id)
        '${dataIso(m.valeDesde)}:${m.pesoKg ?? ''}:${m.valor ?? ''}',
  ].join(' ');

  void _quemColheu(StringBuffer buffer, List<PessoaEquipe> lista) {
    final anotado = _anotado;
    buffer.writeln(
      '''
<section class="cc-parte" aria-labelledby="titulo-quem-colheu">
  <h2 id="titulo-quem-colheu">Quanto cada um colheu</h2>
  <p class="cc-antes">Deixe em branco quem não colheu. A tecla Enter passa para a próxima pessoa.</p>''',
    );
    if (lista.length > 12) {
      buffer.writeln('''
  <div class="cc-field cc-busca">
    <label class="cc-label" for="busca_colheita">Buscar pessoa</label>
    <input id="busca_colheita" class="cc-input" type="search" data-filtra="tabela_colheita">
  </div>''');
    }
    buffer.writeln(
      '''
  <table class="cc-tabela cc-tabela--linhas cc-tabela--curta" id="tabela_colheita">
    <thead><tr><th>Pessoa</th><th class="cc-num" data-titulo-medida>${emQuilos ? 'Quilos' : 'Alqueires'}</th></tr></thead><tbody>''',
    );
    for (final p in lista) {
      final tem = anotado[p.id];
      buffer.write('<tr data-busca="${esc(p.nome)}">');
      if (tem != null && tem.pago) {
        buffer.writeln(
          '<td><strong>${esc(p.nome)}</strong><small>Já recebeu por este dia</small></td>'
          '<td class="cc-num" data-ja-pago data-quilos="${centesimos(tem.pesoKg ?? 0)}" '
          'data-alqueires="${centesimos(tem.quantidade ?? 0)}" data-valor="${centesimos(tem.valor ?? 0)}">'
          '<input type="hidden" name="pago_${p.id}" value="1">'
          '${quantidadeBr(tem.quantidade ?? 0, 2)} alq.</td></tr>',
        );
        continue;
      }
      final quanto = emQuilos ? tem?.pesoKg : tem?.quantidade;
      buffer.writeln(
        '<td><label for="q_${p.id}"><strong>${esc(p.nome)}</strong></label></td>'
        '<td class="cc-num"><input id="q_${p.id}" class="cc-input cc-input--numero" '
        'type="text" inputmode="decimal" name="q_${p.id}" autocomplete="off" '
        'value="${quanto == null ? '' : quantidadeBr(quanto, 2)}" data-quanto>'
        '<small data-em-alqueires hidden></small></td></tr>',
      );
    }
    buffer.writeln('''
  </tbody></table>
  <p class="cc-abaixo" data-sem-resultado="tabela_colheita" hidden>Ninguém com esse nome. Quem chegou agora se cadastra em <a href="${linkDaAba('equipe', parametros: {'ver': 'temporarios'})}">Equipe</a>.</p>
</section>''');
  }

  void _lancadoNoDia(StringBuffer buffer) {
    if (doDia.isEmpty) {
      return;
    }
    buffer.writeln(
      '''
<section class="cc-depois" aria-labelledby="titulo-ja-lancado">
  <div class="cc-table-header"><h2 id="titulo-ja-lancado">Já lançado em ${formatarData(dia)}</h2></div>''',
    );
    escreverLancamentos(
      buffer,
      doDia,
      talhoes: {for (final t in talhoes) t.id!: t},
      comDia: false,
    );
    buffer.writeln('</section>');
  }

  void _excluir(StringBuffer buffer, Servico servico, {required bool jaPagos}) {
    if (jaPagos) {
      return;
    }
    buffer.writeln('''
<details class="cc-recusar cc-depois">
  <summary>Excluir este lançamento</summary>
  <form method="post" action="/acao/colheita/excluir">
    <input type="hidden" name="servico_id" value="${servico.id}">
    <p class="cc-antes">${servico.lancamentoCampoId == null ? 'A colheita de todas as pessoas deste lançamento sai do sistema.' : 'Este lançamento veio do celular. Ele sai da colheita e a anotação volta para Aprovações, onde você pode corrigir ou recusar.'}</p>
    <button type="submit" class="cc-btn cc-btn--perigo">Excluir lançamento</button>
  </form>
</details>''');
  }
}

/// A lista de lançamentos da colheita, com o link para corrigir cada um.
void escreverLancamentos(
  StringBuffer buffer,
  List<LancamentoColhido> lancamentos, {
  required Map<int, Talhao> talhoes,
  bool comDia = true,
}) {
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela"><thead><tr>'
    '${comDia ? '<th>Dia</th>' : ''}<th>Talhão</th>'
    '<th class="cc-num">Pessoas</th><th class="cc-num">Alqueires</th>'
    '<th class="cc-num">Valor</th>'
    '<th class="cc-no-print"><span class="cc-so-leitor">Corrigir</span></th>'
    '</tr></thead><tbody>',
  );
  for (final l in lancamentos) {
    final nome = talhoes[l.talhaoId]?.nome ?? 'Talhão #${l.talhaoId}';
    final t = l.total;
    final corrigir = linkDaColheita('lancar', mais: {'id': '${l.servicoId}'});
    buffer.writeln(
      '<tr>${comDia ? '<td>${formatarData(l.data)}</td>' : ''}'
      '<td><strong>${esc(nome)}</strong></td>'
      '<td class="cc-num">${t.pessoas}</td>'
      '<td class="cc-num">${quantidadeBr(t.alqueires, 2)}${t.semPeso > 0 && t.alqueires == 0 ? '<small>${quantidadeBr(t.quilos, 2)} kg, falta o peso do alqueire</small>' : ''}</td>'
      '<td class="cc-num">${valorDaSoma(t)}</td>'
      '<td class="cc-no-print"><a href="$corrigir" aria-label="Corrigir ${esc(nome)}, ${formatarData(l.data)}">Corrigir</a></td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
}
