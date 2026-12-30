import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/receita.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/logica/normalizacao_dose.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/nomes_do_campo.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/aprovar_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/divisao_dos_equipamentos.dart';
import 'package:caderno_fazenda/painel_web/telas/fotos_da_anotacao.dart';

/// Quantas anotações cabem numa página: a pendente vem com o formulário
/// inteiro, a já decidida é só uma linha.
const pendentesPorPagina = 20;
const decididasPorPagina = 50;

/// **Aprovações** (`/?aba=aprovacoes`): o que veio do celular. O pendente
/// aparece pronto para aprovar, e o formulário para corrigir fica fechado até
/// alguém precisar dele.
void renderizarAbaAprovacoes(StringBuffer buffer, DadosTelaPainel dados) {
  final c = dados.contagemCampo;
  final situacao = dados.filtroSituacaoCampo;
  String abaDe(String codigo) => linkDaAba(
    'aprovacoes',
    parametros: {'situacao': codigo == 'pendente' ? null : codigo},
  );
  escreverAbas(
    buffer,
    rotulo: 'Situação das anotações',
    abas: [
      for (final (codigo, texto) in [
        ('pendente', 'Para conferir (${c.pendentes})'),
        ('aprovado', 'Aprovadas (${formatarNumeroBr(c.aprovados)})'),
        ('recusado', 'Recusadas (${formatarNumeroBr(c.recusados)})'),
        ('todos', 'Todas'),
      ])
        (href: abaDe(codigo), texto: texto, atual: situacao == codigo),
    ],
  );

  final lista = dados.lancamentosCampo;
  if (lista.isEmpty) {
    escreverVazio(
      buffer,
      titulo: situacao == 'pendente'
          ? 'Nada para conferir agora'
          : 'Nenhuma anotação aqui',
      textoHtml:
          'O que o funcionário anota no celular aparece aqui. '
          '<a href="/campo/" target="_blank" rel="noopener">Abrir a tela do funcionário</a>',
    );
    return;
  }

  final nomes = dados.nomesDoCampo;
  if (situacao == 'pendente') {
    buffer.writeln('<div class="cc-lancamentos">');
    for (final l in lista) {
      _cartao(buffer, l, dados, nomes);
    }
    buffer.writeln('</div>');
  } else {
    _tabela(buffer, lista, dados, nomes);
  }

  final total = switch (situacao) {
    'pendente' => c.pendentes,
    'aprovado' => c.aprovados,
    'recusado' => c.recusados,
    _ => c.pendentes + c.aprovados + c.recusados,
  };
  final porPagina = situacao == 'pendente'
      ? pendentesPorPagina
      : decididasPorPagina;
  escreverPaginas(
    buffer,
    pagina: dados.pagina,
    totalPaginas: (total / porPagina).ceil(),
    link: (p) => linkDaAba(
      'aprovacoes',
      parametros: {
        'situacao': situacao == 'pendente' ? null : situacao,
        'pagina': '$p',
      },
    ),
    // A fila anda do mais antigo para o mais novo; o resto, ao contrário.
    anterior: situacao == 'pendente' ? 'Mais antigas' : 'Mais novas',
    proxima: situacao == 'pendente' ? 'Mais novas' : 'Mais antigas',
  );
}

/// Pendente: o que foi anotado, em uma olhada, e os botões.
void _cartao(
  StringBuffer buffer,
  LancamentoCampo l,
  DadosTelaPainel dados,
  NomesDoCampo nomes,
) {
  final id = l.id ?? 0;
  final sugestao = dados.sugestoesCampo[id];
  final usaInsumo = nomes.operacao(l)?.usaInsumo ?? l.itens.isNotEmpty;
  final colheita =
      !usaInsumo &&
      l.formatoNovo &&
      (l.emQuilos || nomes.medida(l) == unidadeColheita);
  final fora = colheita ? l.itensForaDoCadastro : l.foraDoCadastro;

  buffer.writeln('''
<article class="cc-campo-card" id="lancamento-$id">
  <div class="cc-campo-card__head">
    <h2 class="cc-campo-card__titulo">${esc(nomes.trabalho(l))} em ${esc(nomesResumidos(nomes.nomesDosTalhoes(l), limite: 6))}</h2>
    <p class="cc-campo-card__quem">${formatarData(l.data)}, enviado por <strong>${esc(nomes.autor(l))}</strong></p>
  </div>''');
  if (fora.isNotEmpty) {
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo: 'Veio item fora do cadastro: ${fora.join(', ')}',
      detalheHtml:
          'Escolha o item certo nas listas abaixo. Se ele ainda não existe, '
          'cadastre antes em <a href="/?aba=cadastros">Cadastros</a> ou '
          '<a href="/?aba=equipe">Equipe</a>.',
    );
  }
  _detalhes(
    buffer,
    l,
    sugestao,
    nomes,
    usaInsumo: usaInsumo,
    colheita: colheita,
  );
  escreverFotos(buffer, dados.fotosCampo[id] ?? const []);
  if (colheita) {
    AprovarColheita(
      l,
      nomes: nomes,
      talhoes: dados.talhoes,
      servicos: dados.operacoes,
      medidas: dados.medidasAlqueire,
      pedirConferencia: dados.conferirLancamento == id,
    ).desenhar(
      buffer,
      escreverEquipamentos: (buffer) =>
          _equipamentos(buffer, l, dados, nomes, usaInsumo: usaInsumo),
    );
  } else {
    _formulario(buffer, l, dados, nomes, sugestao, usaInsumo: usaInsumo);
  }
  _recusar(buffer, id, usaInsumo: usaInsumo);
  buffer.writeln('</article>');
}

/// Aprovar um serviço ou uma aplicação, corrigindo antes se for preciso.
void _formulario(
  StringBuffer buffer,
  LancamentoCampo l,
  DadosTelaPainel dados,
  NomesDoCampo nomes,
  SugestaoAprovacao? sugestao, {
  required bool usaInsumo,
}) {
  final id = l.id ?? 0;
  final fora = l.foraDoCadastro;
  final calda = sugestao?.caldaSugeridaL;
  buffer.writeln('''
  <form method="post" action="/acao/aprovar-campo" id="aprovar-$id" data-rascunho>
    <input type="hidden" name="lancamento_id" value="$id">
    <input type="hidden" name="item_count" value="${l.itens.length}">
    ${l.pessoas.isEmpty ? '' : '<input type="hidden" name="pessoa_count" value="${l.pessoas.length}">'}
    <details class="cc-corrigir"${fora.isNotEmpty ? ' open' : ''}>
      <summary>Corrigir antes de aprovar</summary>
      <div>''');
  _camposDeCorrecao(buffer, l, dados, nomes, sugestao, usaInsumo: usaInsumo);
  buffer.writeln('</div></details>');
  if (usaInsumo || l.itens.isNotEmpty) {
    buffer.writeln(
      campoCaldaTotal(
        id: 'calda_total_$id',
        valor: calda == null ? '' : formatarCompacto(calda),
      ),
    );
    escreverDivisaoDosEquipamentos(buffer, dados.aplicadores);
    // Quanto devia ter ido, com a receita e a calda (ui-shell.js).
    buffer.writeln(
      '<p class="cc-antes" data-pela-receita role="status" hidden></p>',
    );
  } else {
    buffer.writeln('<p class="cc-antes">Sem produto: não mexe no estoque.</p>');
  }
  buffer.writeln('''
    ${caixaConferi(mostrar: dados.conferirLancamento == id, texto: 'Conferi: os valores estão certos mesmo fora do comum')}
    <button type="submit" class="cc-btn cc-btn--principal">${usaInsumo ? 'Aprovar aplicação' : 'Aprovar serviço'}</button>
  </form>''');
  // Formulários à parte: um formulário não pode ficar dentro do outro.
  for (var i = 0; i < l.pessoas.length; i++) {
    final nome = l.pessoas[i].nomeOutro?.trim() ?? '';
    if (l.pessoas[i].pessoaId == null && nome.isNotEmpty) {
      buffer.writeln('''
  <form id="cad-rapido-pessoa-$id-$i" method="post" action="/acao/equipe/nova-pessoa" hidden>
    <input type="hidden" name="nome" value="${esc(nome)}">
    <input type="hidden" name="vinculo" value="diarista">
    <input type="hidden" name="voltar" value="aprovacoes">
  </form>''');
    }
  }
}

void _detalhes(
  StringBuffer buffer,
  LancamentoCampo l,
  SugestaoAprovacao? sugestao,
  NomesDoCampo nomes, {
  required bool usaInsumo,
  required bool colheita,
}) {
  final equipamentos = nomes.equipamentos(l);
  final area = sugestao?.areaTotalHa ?? 0;
  final medida = nomes.medida(l);
  final produzido = l.pessoas.fold<double>(
    0,
    (soma, p) => soma + (p.quantidade ?? 0),
  );
  buffer.writeln('<dl class="cc-dl">');
  void linha(String rotulo, String html) =>
      buffer.writeln('<dt>$rotulo</dt><dd>$html</dd>');
  linha(
    'Onde',
    '${esc(nomes.nomesDosTalhoes(l).join(', '))}'
        '${nomes.nomesDasAreas(l).isEmpty ? '' : ', em ${esc(nomes.nomesDasAreas(l).join(' e '))}'}'
        '${area > 0 ? ' (${formatarNumeroBr(area)} ha)' : ''}',
  );
  for (var i = 0; i < l.itens.length; i++) {
    final item = l.itens[i];
    final dose = sugestao != null && i < sugestao.doses.length
        ? sugestao.doses[i]
        : null;
    final porHa = dose?.dosePorHa == null
        ? ''
        : ', dá <strong>${escreverDose(dose!.dosePorHa!)} ${esc(dose.unidade)}</strong>';
    final receita = item.receita == null
        ? ''
        : '<br>Receita: ${esc(descreverReceita(item.receita!))}';
    linha(
      'Produto',
      '${esc(nomes.produto(item))}: ${formatarCompacto(item.quantidade)} ${esc(item.unidade)}$porHa$receita',
    );
  }
  if (equipamentos.isNotEmpty) {
    linha('Equipamento', esc(equipamentos.join(' e ')));
  }
  if (l.tanques != null) {
    linha('Tanques', formatarCompacto(l.tanques!));
  }
  if (l.caldaTotalL != null) {
    linha('Total de calda', '${formatarNumeroBr(l.caldaTotalL!)} L');
  }
  // Na colheita, quem trabalhou e a soma já estão no formulário.
  if (!colheita) {
    linha('Quem trabalhou', esc(nomes.quemTrabalhou(l).join(', ')));
    if (medida != null && l.pessoas.any((p) => p.quantidade != null)) {
      linha(
        'Total da turma',
        '<strong class="cc-tabular">${formatarNumeroBr(produzido)} ${esc(medida)}</strong>',
      );
    }
  }
  if (usaInsumo) {
    linha(
      'Chuva',
      l.horasAteChuva == null
          ? 'Não choveu'
          : 'Choveu ${formatarCompacto(l.horasAteChuva!)} h depois',
    );
  }
  if (l.observacao != null) {
    linha('Observação', esc(l.observacao));
  }
  buffer.writeln('</dl>');
}

void _camposDeCorrecao(
  StringBuffer buffer,
  LancamentoCampo l,
  DadosTelaPainel dados,
  NomesDoCampo nomes,
  SugestaoAprovacao? sugestao, {
  required bool usaInsumo,
}) {
  final id = l.id ?? 0;
  buffer.writeln(
    '''
<div class="cc-field">
  <label class="cc-label" for="op_campo_$id">Serviço</label>
  <select id="op_campo_$id" class="cc-select" name="operacao_id" required>
    <option value="">${esc(l.operacaoOutro != null ? 'Escolha (veio: "${l.operacaoOutro}")' : 'Escolha o serviço')}</option>''',
  );
  escreverOpcoes(
    buffer,
    dados.operacoes,
    valor: (o) => o.id,
    texto: (o) => o.descricao,
    escolhida: l.operacaoId,
  );
  buffer.writeln('</select></div><p class="cc-label">Talhões</p>');
  escreverTalhoesPorArea(
    buffer,
    dados.talhoes,
    marcados: l.talhaoIds.toSet(),
    nomeCampo: 'talhao_ids',
  );
  _equipamentos(buffer, l, dados, nomes, usaInsumo: usaInsumo);
  if (l.pessoas.isNotEmpty) {
    _tabelaDePessoas(buffer, l, dados, nomes);
  }
  if (usaInsumo || l.itens.isNotEmpty) {
    _tabelaDeProdutos(buffer, l, dados, sugestao);
  }
}

/// Os equipamentos para marcar, quando o serviço usa.
void _equipamentos(
  StringBuffer buffer,
  LancamentoCampo l,
  DadosTelaPainel dados,
  NomesDoCampo nomes, {
  required bool usaInsumo,
}) {
  final modo = nomes.operacao(l)?.equipamento ?? UsoEquipamento.obrigatorio;
  if (usaInsumo ||
      modo != UsoEquipamento.nao ||
      l.aplicadorIds.isNotEmpty ||
      l.aplicadorOutro != null) {
    final opcional = !usaInsumo && modo != UsoEquipamento.obrigatorio;
    buffer.writeln(
      '<p class="cc-label">Equipamento ${opcional ? '(opcional)' : '(um ou mais)'}</p>'
      '<div class="cc-check-grid cc-antes">',
    );
    final marcados = l.aplicadorIds.toSet();
    for (final a in dados.aplicadores) {
      buffer.writeln(
        '<label class="cc-check-card"><input type="checkbox" name="aplicador_ids" value="${a.id}"'
        '${marcados.contains(a.id) ? ' checked' : ''}${capacidadeDoEquipamento(a)}><span>${esc(a.descreverCapacidade())}</span></label>',
      );
    }
    buffer.writeln('</div>');
  }
}

void _tabelaDePessoas(
  StringBuffer buffer,
  LancamentoCampo l,
  DadosTelaPainel dados,
  NomesDoCampo nomes,
) {
  final id = l.id ?? 0;
  final medida = nomes.medida(l);
  final ativas = [
    for (final p in dados.pessoasEquipe)
      if (p.ativo) p,
  ];
  buffer.writeln(
    '<div class="cc-table-scroll cc-antes"><table class="cc-tabela"'
    '${medida == null ? '' : ' data-total-producao-unidade="${esc(medida)}"'}>'
    '<thead><tr><th>Quem trabalhou</th>'
    '${medida == null ? '' : '<th>Quantidade em ${esc(medida)} (opcional)</th>'}'
    '</tr></thead><tbody>',
  );
  for (var i = 0; i < l.pessoas.length; i++) {
    final p = l.pessoas[i];
    final escolhida = nomes.pessoas[p.pessoaId];
    final opcoes = <PessoaEquipe>[
      ...ativas,
      if (escolhida != null && !escolhida.ativo) escolhida,
    ];
    buffer.writeln(
      '<tr><td><select class="cc-select" name="pessoa_id_$i" aria-label="Pessoa ${i + 1}" required>'
      '<option value="">${esc(p.nomeOutro != null ? 'Escolha (veio: ${p.nomeOutro})' : 'Escolha a pessoa')}</option>',
    );
    escreverOpcoes(
      buffer,
      opcoes,
      valor: (pe) => pe.id,
      texto: (pe) => pe.nome,
      escolhida: p.pessoaId,
    );
    buffer.writeln('</select>');
    final nomeOutro = p.nomeOutro?.trim() ?? '';
    if (p.pessoaId == null && nomeOutro.isNotEmpty) {
      buffer.writeln(
        '<p class="cc-pessoa-outro-acoes">'
        '<button type="submit" class="cc-btn cc-btn--texto cc-btn-sm" formnovalidate form="cad-rapido-pessoa-$id-$i">'
        'Cadastrar "${esc(nomeOutro)}" na equipe</button></p>',
      );
    }
    buffer.writeln('</td>');
    if (medida != null) {
      final valor = p.quantidade == null ? '' : formatarNumeroBr(p.quantidade!);
      buffer.writeln(
        '<td><input class="cc-input" type="text" name="pessoa_qtd_$i" inputmode="decimal" '
        'aria-label="Quantidade da pessoa ${i + 1}" value="${esc(valor)}" placeholder="Em branco se não souber"></td>',
      );
    }
    buffer.writeln('</tr>');
  }
  buffer.writeln('</tbody>');
  if (medida != null) {
    final soma = l.pessoas.fold<double>(0, (s, p) => s + (p.quantidade ?? 0));
    final temAlguma = l.pessoas.any((p) => p.quantidade != null);
    buffer.writeln(
      '<tfoot><tr><th>Total da turma</th><td><span data-total-producao-saida>'
      '${temAlguma ? '${formatarNumeroBr(soma)} ${esc(medida)}' : ''}</span></td></tr></tfoot>',
    );
  }
  buffer.writeln('</table></div>');
}

void _tabelaDeProdutos(
  StringBuffer buffer,
  LancamentoCampo l,
  DadosTelaPainel dados,
  SugestaoAprovacao? sugestao,
) {
  buffer.writeln(
    '<div class="cc-table-scroll cc-antes"><table class="cc-tabela">'
    '<thead><tr><th>Produto</th><th>Quanto gastou</th><th>Medida</th>'
    '<th>Receita (opcional)</th><th>Medida da receita</th>'
    '<th>Dose pedida por ha (opcional)</th></tr></thead><tbody>',
  );
  for (var i = 0; i < l.itens.length; i++) {
    final item = l.itens[i];
    buffer.writeln(
      '<tr><td><select class="cc-select" name="item_insumo_$i" aria-label="Produto ${i + 1}" required>'
      '<option value="">${esc(item.produtoOutro != null ? 'Escolha (veio: ${item.produtoOutro})' : 'Escolha')}</option>',
    );
    escreverOpcoes(
      buffer,
      dados.insumos,
      valor: (ins) => ins.id,
      texto: (ins) => ins.nome,
      escolhida: item.insumoId,
    );
    buffer.writeln(
      '</select></td>'
      '<td><input class="cc-input" type="text" inputmode="decimal" size="6" name="item_qtd_$i" aria-label="Quantidade ${i + 1}" '
      'value="${esc(formatarCompacto(item.quantidade))}" required></td>'
      '<td><select class="cc-select" name="item_un_$i" aria-label="Medida ${i + 1}">',
    );
    escreverOpcoes(
      buffer,
      unidadesDeQuantidade,
      valor: (u) => u,
      texto: (u) => u,
      escolhida: item.unidade,
    );
    final receita = item.receita;
    buffer.writeln(
      '</select></td>'
      '<td><input class="cc-input" type="text" inputmode="decimal" size="6" name="item_receita_$i" aria-label="Receita ${i + 1}" '
      'value="${receita == null ? '' : esc(formatarCompacto(receita.quantidade))}" placeholder="Ex.: 5"></td>'
      '<td><select class="cc-select" name="item_receita_medida_$i" aria-label="Medida da receita ${i + 1}">',
    );
    escreverOpcoes(
      buffer,
      medidasDeReceita,
      valor: (m) => m,
      texto: descreverMedidaDaReceita,
      escolhida: receita?.medida ?? '${item.unidade}/1000L',
    );
    buffer.writeln(
      '</select></td>'
      '<td><input class="cc-input" type="text" inputmode="decimal" size="6" name="item_prevista_$i" '
      'aria-label="Dose pedida ${i + 1}" placeholder="${receita == null ? 'Igual à aplicada' : 'Pela receita'}"></td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
}

void _recusar(StringBuffer buffer, int id, {required bool usaInsumo}) {
  final motivos = [
    'Quantidade errada',
    'Talhão errado',
    'Anotação repetida',
    usaInsumo ? 'Faltou o produto' : 'Faltou alguém',
  ];
  buffer.writeln(
    '''
  <details class="cc-recusar">
    <summary>Recusar</summary>
    <form method="post" action="/acao/recusar-campo">
      <input type="hidden" name="lancamento_id" value="$id">
      <div class="cc-field">
        <label class="cc-label" for="motivo_$id">Motivo, que o funcionário vê no celular</label>
        <input id="motivo_$id" class="cc-input" type="text" name="motivo" maxlength="255" required>
      </div>
      <div class="cc-chip-list cc-motivos-rapidos" role="group" aria-label="Motivos prontos">''',
  );
  for (final motivo in motivos) {
    buffer.writeln(
      '<button type="button" class="cc-chip-btn" data-motivo-rapido="${esc(motivo)}" '
      'data-alvo-motivo="motivo_$id">${esc(motivo)}</button>',
    );
  }
  buffer.writeln('''
      </div>
      <button type="submit" class="cc-btn cc-btn--perigo">Recusar anotação</button>
    </form>
  </details>''');
}

/// O que já foi decidido, uma linha por anotação.
void _tabela(
  StringBuffer buffer,
  List<LancamentoCampo> lista,
  DadosTelaPainel dados,
  NomesDoCampo nomes,
) {
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas">'
    '<thead><tr><th>Dia</th><th>Serviço</th><th>Talhões</th>'
    '<th>Enviado por</th><th>Resultado</th></tr></thead><tbody>',
  );
  for (final l in lista) {
    final servicoId = dados.servicosPorLancamento[l.id];
    final resultado = switch (l.situacao) {
      SituacaoLancamento.pendente =>
        '<a href="${linkDaAba('aprovacoes', ancora: 'lancamento-${l.id}')}">Para conferir</a>',
      SituacaoLancamento.recusado => 'Recusada: ${esc(l.motivoRecusa ?? '')}',
      SituacaoLancamento.aprovado =>
        l.aplicacaoId != null
            ? '<a href="${linkDaAplicacao(l.aplicacaoId)}">Aplicação #${l.aplicacaoId}</a>'
            : servicoId != null && nomes.medida(l) == unidadeColheita
            ? '<a href="${linkDaColheita('lancar', mais: {'id': '$servicoId'})}">Ver na Colheita</a>'
            : servicoId != null
            ? 'Serviço #$servicoId'
            : 'Aprovada',
    };
    buffer.writeln(
      '<tr><td class="cc-tabular">${formatarData(l.data)}</td>'
      '<td><strong>${esc(nomes.trabalho(l))}</strong>'
      '${l.itens.isEmpty ? '' : '<small>${esc(nomesResumidos(l.itens.map(nomes.produto)))}</small>'}</td>'
      '<td>${esc(nomesResumidos(nomes.nomesDosTalhoes(l)))}</td>'
      '<td data-rotulo="Enviado por">${esc(nomes.autor(l))}</td>'
      '<td>$resultado${linksDasFotos(dados.fotosCampo[l.id] ?? const [])}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
}
