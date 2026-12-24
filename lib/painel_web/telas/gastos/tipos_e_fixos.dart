import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/campos_do_gasto.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';

/// O que já vem escrito no formulário do gasto que vem todo mês.
class FixoNaTela {
  final String? conta;
  final double? valor;
  final Competencia aPartirDe;
  final int? diaVencimento;
  final double variacao;

  /// [conta] já é um gasto fixo, e o valor dele vai mudar.
  final bool jaEFixo;

  /// O [retratoDoCombinado] de [conta].
  final String? visto;

  const FixoNaTela({
    this.conta,
    this.valor,
    required this.aPartirDe,
    this.diaVencimento,
    this.variacao = 0,
    this.jaEFixo = false,
    this.visto,
  });
}

/// **Tipos e fixos**: os tipos de gasto, quanto os fixos costumam ser e a
/// planilha.
class TiposEFixos extends ParteDosGastos {
  final OpcoesDosGastos opcoes;

  /// Os que vêm todo mês, como estão no mês de hoje.
  final List<FixoDoMes> fixos;
  final List<ContaDespesa> foraDeUso;
  final FixoNaTela formulario;

  const TiposEFixos({
    required this.opcoes,
    required this.fixos,
    required this.foraDeUso,
    required this.formulario,
  });

  @override
  String get aba => 'tipos';

  @override
  void desenhar(StringBuffer buffer) {
    buffer.writeln(
      '<div class="cc-grid-2 cc-grid-lista"><div class="cc-stack">',
    );
    _fixos(buffer);
    _outros(buffer);
    _planilha(buffer);
    buffer.writeln('</div><div class="cc-stack cc-no-print">');
    _definir(buffer);
    _criar(buffer);
    buffer.writeln('</div></div>');
  }

  static String _linkDoFixo(String conta) =>
      linkDosGastos('tipos', mais: {'fixo': conta}, ancora: 'definir-fixo');

  void _fixos(StringBuffer buffer) {
    if (fixos.isEmpty) {
      escreverVazio(
        buffer,
        titulo: 'Nenhum gasto fixo ainda',
        textoHtml:
            'Diga o que a fazenda paga todo mês, como energia, aluguel e '
            'contador. O sistema avisa quando vem diferente ou quando ninguém '
            'lança.',
      );
      return;
    }
    final soma = centavos(fixos.fold(0.0, (s, f) => s + f.fixo.valor));
    buffer.writeln(
      '''
<section aria-labelledby="titulo-fixos">
  <div class="cc-table-header">
    <h2 id="titulo-fixos">O que vem todo mês</h2>
    <p>Somam ${esc(reais(soma))} por mês.</p>
  </div>
  <div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr>
    <th>Tipo</th><th class="cc-num">Por mês</th><th>Vence</th><th>${esc(_nomeDoMes(fixos.first.mes))}</th>
    <th class="cc-no-print"><span class="cc-so-leitor">Mudar</span></th></tr></thead><tbody>''',
    );
    for (final f in fixos) {
      final dia = f.fixo.diaVencimento;
      buffer.writeln(
        '<tr><td><strong>${esc(f.conta)}</strong></td>'
        '<td class="cc-num" data-rotulo="Por mês">${esc(reais(f.fixo.valor))}${f.fixo.variacao > 0 ? '<small>pode variar ${esc(reais(f.fixo.variacao))}</small>' : ''}</td>'
        '<td data-rotulo="Vence">${dia == null ? '' : 'dia&nbsp;$dia'}</td>'
        '<td data-rotulo="${esc(_nomeDoMes(f.mes))}">${_comoVeio(f)}</td>'
        '<td class="cc-no-print"><div class="cc-row-actions"><a href="${_linkDoFixo(f.conta)}" aria-label="Mudar o valor de ${esc(f.conta)}">Mudar valor</a>'
        '${acaoComAviso(abrir: 'Não vem mais', aviso: '${f.conta} sai desta lista a partir deste mês. Os meses que passaram continuam iguais.', acao: 'fixo-encerrar', botao: 'Não vem mais todo mês', campos: {'conta': f.conta, 'mes': f.mes.iso, 'volta': 'tipos', 'visto': retratoDoFixo(f)})}</div></td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div></section>');
  }

  static String _nomeDoMes(Competencia mes) =>
      'Em ${nomesDosMeses[mes.mes - 1]}';

  static String _comoVeio(FixoDoMes f) => switch (f.estado) {
    EstadoFixo.certo =>
      '<span class="cc-inteiro">Veio ${esc(reais(f.lancado))}</span>',
    EstadoFixo.diferente => etiqueta(
      'Veio ${reais(f.lancado)}',
      f.alerta ? Tom.pendente : Tom.neutro,
    ),
    EstadoFixo.faltou => etiqueta(
      'Não foi lançado',
      f.alerta ? Tom.erro : Tom.neutro,
    ),
    EstadoFixo.esperado => 'Ainda não veio',
  };

  void _outros(StringBuffer buffer) {
    final nomesFixos = {for (final f in fixos) f.conta};
    final outros = [
      for (final t in opcoes.tipos)
        if (!nomesFixos.contains(t.nome)) t,
    ];
    if (outros.isNotEmpty) {
      buffer.writeln('''
<section aria-labelledby="titulo-outros">
  <div class="cc-table-header"><h2 id="titulo-outros">Outros tipos de gasto</h2></div>
  <ul class="cc-pessoas">''');
      for (final t in outros) {
        buffer.writeln(
          '<li class="cc-linha-de-acao"><p>${esc(t.nome)}${t.observacao.isEmpty ? '' : '<small>${esc(t.observacao)}</small>'}</p>'
          '<div class="cc-row-actions cc-no-print"><a href="${_linkDoFixo(t.nome)}" aria-label="${esc(t.nome)} vem todo mês">Vem todo mês</a>'
          '${_trocarUso(t)}</div></li>',
        );
      }
      buffer.writeln('</ul></section>');
    }
    if (foraDeUso.isNotEmpty) {
      buffer.writeln(
        '<details class="cc-abrir cc-no-print"><summary>Tipos fora de uso (${foraDeUso.length})</summary><ul class="cc-pessoas">',
      );
      for (final t in foraDeUso) {
        buffer.writeln(
          '<li class="cc-linha-de-acao"><p>${esc(t.nome)}</p>${_trocarUso(t)}</li>',
        );
      }
      buffer.writeln('</ul></details>');
    }
  }

  static String _trocarUso(ContaDespesa t) =>
      '<form method="post" action="/acao/gastos/tipo-uso">'
      '<input type="hidden" name="nome" value="${esc(t.nome)}">'
      '<input type="hidden" name="em_uso" value="${t.emUso ? 'nao' : 'sim'}">'
      '<button type="submit" class="cc-btn cc-btn--texto cc-btn-sm" aria-label="${t.emUso ? 'Tirar ${esc(t.nome)} de uso' : 'Voltar a usar ${esc(t.nome)}'}">${t.emUso ? 'Tirar de uso' : 'Voltar a usar'}</button></form>';

  void _definir(StringBuffer buffer) {
    final f = formulario;
    final titulo = f.conta == null
        ? 'Um gasto que vem todo mês'
        : f.jaEFixo
        ? 'Mudar o valor de ${f.conta}'
        : '${f.conta} vem todo mês';
    buffer.writeln('''
<section class="cc-ficha" id="definir-fixo" aria-labelledby="titulo-definir">
  <h2 id="titulo-definir" class="cc-section-title">${esc(titulo)}</h2>
  <form method="post" action="/acao/gastos/fixo-definir" data-rascunho>''');
    if (f.conta == null) {
      escreverTipo(buffer, opcoes, null, id: 'fixo');
    } else {
      buffer.writeln(
        '<input type="hidden" name="conta" value="${esc(f.conta)}">'
        '<input type="hidden" name="visto" value="${esc(f.visto)}">',
      );
    }
    buffer.writeln('''
    <div class="cc-form-grid">
      <div class="cc-field">
        <label class="cc-label" for="fixo_valor">Quanto é por mês (R\$)</label>
        <input id="fixo_valor" class="cc-input" type="text" inputmode="decimal" name="valor" autocomplete="off" value="${esc(dinheiroNoCampo(f.valor))}" placeholder="Ex.: 450,00" required>
      </div>
      <div class="cc-field">
        <label class="cc-label" for="fixo_dia">Vence no dia (se tiver)</label>
        <input id="fixo_dia" class="cc-input" type="number" name="dia" min="1" max="31" step="1" inputmode="numeric" value="${f.diaVencimento ?? ''}" placeholder="Ex.: 10">
      </div>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="fixo_variacao">Pode variar até (R\$)</label>
      <input id="fixo_variacao" class="cc-input" type="text" inputmode="decimal" name="variacao" autocomplete="off" value="${f.variacao > 0 ? esc(dinheiroNoCampo(f.variacao)) : ''}" placeholder="Ex.: 50,00" aria-describedby="fixo_variacao_ajuda">
      <p id="fixo_variacao_ajuda" class="cc-ajuda-campo">Para o que nunca vem igual, como a energia. Vazio, avisa qualquer diferença.</p>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="fixo_a_partir">A partir de qual mês</label>
      <input id="fixo_a_partir" class="cc-input" type="month" name="a_partir_de" value="${f.aPartirDe.iso}" placeholder="Ex.: 01/2026" required>
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Salvar gasto fixo</button>
    ${f.conta == null ? '' : '<a class="cc-btn cc-btn--texto" href="${linkDosGastos('tipos')}">Cancelar</a>'}
  </form>
</section>''');
  }

  void _criar(StringBuffer buffer) {
    buffer.writeln('''
<section class="cc-ficha" id="criar-tipo" aria-labelledby="titulo-criar">
  <h2 id="titulo-criar" class="cc-section-title">Criar um tipo de gasto</h2>
  <p class="cc-section-subtitle">Um por assunto, como Combustível ou Adubo, e não um por loja.</p>
  <form method="post" action="/acao/gastos/tipo-novo" data-rascunho>
    <div class="cc-field">
      <label class="cc-label" for="tipo_nome">Nome</label>
      <input id="tipo_nome" class="cc-input" type="text" name="nome" maxlength="80" autocomplete="off" required>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="tipo_obs">Observação (se precisar)</label>
      <input id="tipo_obs" class="cc-input" type="text" name="observacao" maxlength="255">
    </div>
    <button type="submit" class="cc-btn cc-btn--secundario">Criar tipo</button>
  </form>
</section>''');
  }

  void _planilha(StringBuffer buffer) {
    buffer.writeln('''
<details class="cc-abrir cc-no-print" id="planilha">
  <summary>Planilha de despesas</summary>
  <div>
  <p class="cc-antes">Para quem ainda anota no Google Planilhas. Baixe de lá as abas "Cadastro de contas", "Contas do mês" e "Pagamentos" em .csv e escolha aqui. O que foi lançado aqui no sistema não muda.</p>
  <form method="post" action="/acao/gastos/planilha-previa" enctype="multipart/form-data">
    <div class="cc-field">
      <label class="cc-label" for="planilha_arquivos">Arquivos .csv</label>
      <input id="planilha_arquivos" class="cc-input" type="file" name="arquivos" accept=".csv,text/csv" multiple required>
    </div>
    <button type="submit" class="cc-btn cc-btn--secundario">Conferir os arquivos</button>
  </form>
  <ul class="cc-lista cc-abaixo">
    <li><a href="/exportar/despesas/contas_do_mes.csv">Baixar as contas do mês</a></li>
    <li><a href="/exportar/despesas/pagamentos.csv">Baixar os pagamentos</a></li>
    <li><a href="/exportar/despesas/cadastro_de_contas.csv">Baixar o cadastro de contas</a></li>
  </ul>
  </div>
</details>''');
  }
}

/// O que vai mudar se a planilha escolhida for trazida.
class PreviaDaPlanilha extends ParteDosGastos {
  final PreviaImportacaoDespesas previa;
  final String token;

  const PreviaDaPlanilha({required this.previa, required this.token});

  @override
  String get aba => 'tipos';

  @override
  void desenhar(StringBuffer buffer) {
    buffer.writeln(
      '''
<section class="cc-ficha" aria-labelledby="titulo-planilha">
  <h2 id="titulo-planilha" class="cc-section-title">Confira o que vai mudar</h2>
  <p class="cc-section-subtitle">Nada foi gravado ainda.${previa.gastosDoSistema == 0 ? '' : ' O que foi lançado aqui no sistema (${contar(previa.gastosDoSistema, 'gasto', 'gastos')}) continua como está.'}</p>
  <div class="cc-table-scroll"><table class="cc-tabela">
    <thead><tr><th>Aba</th><th class="cc-num">Hoje</th><th class="cc-num">Na planilha</th>
    <th class="cc-num">Novos</th><th class="cc-num">Mudaram</th><th class="cc-num">Saem</th></tr></thead><tbody>''',
    );
    for (final r in previa.resumos) {
      buffer.writeln(
        '<tr><td>${esc(r.aba.titulo)}</td>'
        '<td class="cc-num">${r.atuais}</td><td class="cc-num">${r.naPlanilha}</td>'
        '<td class="cc-num">${r.novos}</td><td class="cc-num">${r.alterados}</td>'
        '<td class="cc-num${r.saem.isEmpty ? '' : ' cc-ruim'}">${r.saem.length}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
    for (final r in previa.resumos.where((x) => x.saem.isNotEmpty)) {
      buffer.writeln(
        '<p class="cc-abaixo">Saem de ${esc(r.aba.titulo)}, porque não estão mais na planilha: ${esc(nomesResumidos(r.saem, limite: 8))}.</p>',
      );
    }
    if (previa.abasMantidas.isNotEmpty) {
      buffer.writeln(
        '<p class="cc-abaixo">Fica como está: ${esc(previa.abasMantidas.join(', '))}.</p>',
      );
    }
    for (final r in previa.resumos.where((x) => x.avisos.isNotEmpty)) {
      final total = r.avisos.length;
      escreverAviso(
        buffer,
        tom: Tom.pendente,
        titulo:
            '${r.aba.titulo}: $total ${plural(total, 'linha com aviso', 'linhas com aviso')}',
        detalheHtml: [
          for (final a in r.avisos.take(15)) esc(a),
          if (total > 15) 'E mais ${total - 15}.',
        ].join('<br>'),
      );
    }
    buffer.writeln('''
  <div class="cc-actions-row cc-abaixo">
    <form method="post" action="/acao/gastos/planilha-confirmar">
      <input type="hidden" name="previa" value="${esc(token)}">
      <button type="submit" class="cc-btn cc-btn--principal">Trazer a planilha</button>
    </form>
    <a class="cc-btn cc-btn--secundario" href="${linkDosGastos('tipos')}">Cancelar</a>
  </div>
</section>''');
  }
}
