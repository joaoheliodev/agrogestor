import 'dart:convert';

import 'package:caderno_fazenda/ajuda/perfil_ajuda.dart';
import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/cabecalho_carbon.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_correcoes.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_despesas.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_folha.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_inicio.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_parametros.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_servicos.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';

const _htmlEscape = HtmlEscape();

String _esc(Object? valor) => _htmlEscape.convert(valor?.toString() ?? '');

/// Dados já carregados para renderizar qualquer aba do Painel Rural.
class DadosTelaPainel {
  final String abaAtiva;

  /// Nome do administrador logado (painel online); `null` no computador do
  /// escritório, onde o painel não tem login.
  final String? usuarioLogado;
  final ResultadoInicializacaoBanco statusBanco;
  final ParametrosOperacionais parametros;
  final String? mensagemOk;
  final String? mensagemErro;

  final List<Area> areas;
  final List<Talhao> talhoes;
  final List<Insumo> insumos;
  final List<Aplicador> aplicadores;
  final List<Operacao> operacoes;
  final List<String> safras;

  final String? filtroSafra;
  final int? filtroAreaId;
  final int? filtroTalhaoId;
  final int? filtroInsumoId;
  final bool filtroApenasAlertas;

  final ResumoEstoque? estoque;
  final List<ConsumoTalhaoSafra>? consumoTalhaoSafra;
  final RelatorioDesperdicio? desperdicio;
  final HistoricoFazenda? historico;

  final List<UsuarioCampo> trabalhadoresCampo;
  final List<UsuarioCampo> alertasPinCampo;
  final String filtroSituacaoCampo;
  final List<LancamentoCampo> lancamentosCampo;
  final Map<int, String> nomesAutoresCampo;
  final Map<int, SugestaoAprovacao> sugestoesCampo;
  final ({int pendentes, int aprovados, int recusados}) contagemCampo;
  final bool ajudaAtiva;
  final DadosTelaDespesas? despesas;
  final DadosTelaCorrecoes? correcoes;
  final DadosTelaParametros? parametrosTela;
  final DadosTelaEquipe? equipe;
  final DadosTelaFolha? folha;
  final DadosTelaInicio? inicio;
  final DadosTelaServicos? servicosTela;
  final List<PessoaEquipe> pessoasEquipe;
  final Map<int, int> servicosPorLancamento;

  /// Painel na internet, com login.
  final bool online;

  /// Mostra a aba Folha no menu (só para o dono, online).
  final bool mostrarFolha;

  const DadosTelaPainel({
    required this.abaAtiva,
    this.usuarioLogado,
    required this.statusBanco,
    required this.parametros,
    required this.areas,
    required this.talhoes,
    required this.insumos,
    required this.aplicadores,
    required this.operacoes,
    required this.safras,
    this.mensagemOk,
    this.mensagemErro,
    this.filtroSafra,
    this.filtroAreaId,
    this.filtroTalhaoId,
    this.filtroInsumoId,
    this.filtroApenasAlertas = false,
    this.estoque,
    this.consumoTalhaoSafra,
    this.desperdicio,
    this.historico,
    this.trabalhadoresCampo = const [],
    this.alertasPinCampo = const [],
    this.filtroSituacaoCampo = 'pendente',
    this.lancamentosCampo = const [],
    this.nomesAutoresCampo = const {},
    this.sugestoesCampo = const {},
    this.contagemCampo = (pendentes: 0, aprovados: 0, recusados: 0),
    this.ajudaAtiva = false,
    this.despesas,
    this.correcoes,
    this.parametrosTela,
    this.equipe,
    this.folha,
    this.inicio,
    this.servicosTela,
    this.pessoasEquipe = const [],
    this.servicosPorLancamento = const {},
    this.online = false,
    this.mostrarFolha = false,
  });
}

/// Gera o HTML completo das páginas do Painel Rural com IBM Carbon (tema g10).
String renderizarPaginaPainel(DadosTelaPainel dados) {
  final buffer = StringBuffer();
  final offline = !dados.statusBanco.conectadoAoBanco;
  final infoAba = _cabecalhoDaAba(dados.abaAtiva);

  buffer.writeln('''
<!DOCTYPE html>
<html lang="pt-BR" class="cds--g10">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${_esc(infoAba.titulo)} — SystemAgro</title>
  <link rel="icon" type="image/svg+xml" href="/assets/favicon.svg">
  <link rel="stylesheet" href="/assets/carbon.min.css">
  <link rel="stylesheet" href="/assets/caderno-carbon.css">
  <link rel="stylesheet" href="/assets/menu-mais.css">
  <script src="/assets/ui-shell.js" defer></script>
  <script src="/assets/menu-mais.js" defer></script>
</head>
<body class="cds--g10">
''');

  buffer.writeln(
    renderizarCabecalhoCarbon(
      abaAtiva: dados.abaAtiva,
      badgeStatus: offline ? 'Sem AWS' : 'AWS online',
      statusAlerta: offline,
      pendentesCampo: dados.contagemCampo.pendentes,
      usuarioLogado: dados.usuarioLogado,
      mostrarFolha: dados.mostrarFolha,
    ),
  );

  buffer.writeln('<main id="main-content" class="cc-main" tabindex="-1">');

  final podeImprimir = const {
    'estoque',
    'consumo',
    'desperdicio',
    'historico',
  }.contains(dados.abaAtiva);
  buffer.writeln('''
  <header class="cc-page-header">
    <div>
      <p class="cc-page-header__eyebrow">SystemAgro · Fazenda de Café</p>
      <h1 class="cc-page-header__title">${_esc(infoAba.titulo)}</h1>
      <p class="cc-page-header__subtitle">${_esc(infoAba.subtitulo)}</p>
    </div>
    <div class="cc-page-header__meta">
      <span class="cds--tag cds--tag--blue cc-tag-full">
        <span class="cds--tag__label">Origem dos dados: ${_esc(dados.repositoriosDescricao)}</span>
      </span>
      ${podeImprimir ? '<button type="button" class="cds--btn cds--btn--tertiary cc-btn-sm cc-no-print" data-imprimir-pagina>Imprimir / Salvar PDF</button>' : ''}
    </div>
  </header>
''');

  buffer.writeln('<section class="cc-notifications" aria-label="Avisos">');
  if (offline) {
    _escreverNotificacaoCarbon(
      buffer,
      variante: 'warning',
      icone: iconeCarbonAlerta,
      titulo: 'AVISO SOBRE O BANCO NA AWS',
      subtituloHtml:
          '${_esc(dados.statusBanco.mensagemStatus)} — Você pode testar e '
          'registrar normalmente aqui; quando o banco AWS voltar, basta '
          'configurar o arquivo <code>.env</code>.',
    );
  } else {
    _escreverNotificacaoCarbon(
      buffer,
      variante: 'success',
      icone: iconeCarbonSucesso,
      titulo: 'Banco AWS online',
      subtituloHtml: _esc(dados.statusBanco.mensagemStatus),
    );
  }

  if (dados.mensagemOk != null) {
    _escreverNotificacaoCarbon(
      buffer,
      variante: 'success',
      icone: iconeCarbonSucesso,
      titulo: 'Registro atualizado',
      subtituloHtml: _esc(dados.mensagemOk),
    );
  }
  if (dados.mensagemErro != null) {
    _escreverNotificacaoCarbon(
      buffer,
      variante: 'error',
      icone: iconeCarbonErro,
      titulo: 'Não foi possível concluir',
      subtituloHtml: _esc(dados.mensagemErro),
      isAlert: true,
    );
  }
  buffer.writeln('</section>');

  if (dados.talhoes.isEmpty && dados.insumos.isEmpty && !dados.online) {
    buffer.writeln('''
    <section class="cc-tile" style="margin-bottom: 1.5rem;">
      <h2 class="cc-section-title">Primeira vez usando?</h2>
      <p class="cc-section-subtitle">
        Ainda não há talhões nem produtos cadastrados. Carregue os dados de
        exemplo da fazenda com um clique para testar todas as telas agora:
      </p>
      <form method="post" action="/acao/exemplo">
        <button type="submit" class="cds--btn cds--btn--primary cc-btn">
          Carregar Dados de Exemplo da Fazenda
        </button>
      </form>
    </section>
''');
  }

  switch (dados.abaAtiva) {
    case 'inicio':
      if (dados.inicio != null) {
        renderizarAbaInicio(buffer, dados.inicio!);
      }
    case 'servicos':
      if (dados.servicosTela != null) {
        renderizarAbaServicos(buffer, dados.servicosTela!);
      }
    case 'aprovacoes':
      _renderizarAbaAprovacoes(buffer, dados);
    case 'estoque':
      _renderizarAbaEstoque(buffer, dados);
    case 'consumo':
      _renderizarAbaConsumo(buffer, dados);
    case 'desperdicio':
      _renderizarAbaDesperdicio(buffer, dados);
    case 'historico':
      _renderizarAbaHistorico(buffer, dados);
    case 'cadastros':
      _renderizarAbaCadastros(buffer, dados);
    case 'despesas':
      if (dados.despesas != null) {
        renderizarAbaDespesas(buffer, dados.despesas!);
      }
    case 'correcoes':
      if (dados.correcoes != null) {
        renderizarAbaCorrecoes(buffer, dados.correcoes!);
      }
    case 'parametros':
      if (dados.parametrosTela != null) {
        renderizarAbaParametros(buffer, dados.parametrosTela!);
      }
    case 'equipe':
      if (dados.equipe != null) {
        renderizarAbaEquipe(buffer, dados.equipe!);
      }
    case 'folha':
      if (dados.folha != null) {
        renderizarAbaFolha(buffer, dados.folha!);
      }
    case 'ajuda':
      _renderizarAbaAjuda(buffer, dados);
    case 'aplicar':
    default:
      _renderizarAbaAplicar(buffer, dados);
  }

  buffer.writeln('</main>');
  buffer.writeln('</body>');
  buffer.writeln('</html>');

  return buffer.toString();
}

extension on DadosTelaPainel {
  String get repositoriosDescricao => statusBanco.repositorios.origem;
}

({String titulo, String subtitulo}) _cabecalhoDaAba(String aba) {
  return switch (aba) {
    'inicio' => (
      titulo: 'Hoje na Fazenda',
      subtitulo:
          'Pendentes do celular para aprovar, produtos com estoque baixo, '
          'últimas aplicações, serviços da semana e atalhos do dia.',
    ),
    'servicos' => (
      titulo: 'Serviços da Fazenda',
      subtitulo:
          'Produção por pessoa, andamento por talhão, total por semana e '
          'lista dos serviços aprovados.',
    ),
    'aprovacoes' => (
      titulo: 'Aprovações do Campo',
      subtitulo:
          'Confira os lançamentos enviados pelos trabalhadores no celular, '
          'ajuste talhões, equipamentos ou doses e aprove para lançar no estoque.',
    ),
    'estoque' => (
      titulo: 'Estoque no Galpão',
      subtitulo:
          'Acompanhe o saldo físico de cada produto no galpão, veja alertas de '
          'reposição e anote novas entradas.',
    ),
    'consumo' => (
      titulo: 'Consumo por Talhão e Safra',
      subtitulo:
          'Consulte o volume de líquidos (L) e sólidos (kg) aplicados por '
          'talhão em cada safra cafeeira.',
    ),
    'desperdicio' => (
      titulo: 'Desperdício e Alertas',
      subtitulo:
          'Compare o que o agrônomo receitou com o que realmente saiu do galpão '
          'por produto, talhão e equipamento.',
    ),
    'historico' => (
      titulo: 'Histórico e Auditoria',
      subtitulo:
          'Revise aplicações anteriores, informe doses realizadas pendentes e '
          'acompanhe as alterações registradas.',
    ),
    'cadastros' => (
      titulo: 'Cadastros da Fazenda',
      subtitulo:
          'Cadastre áreas, talhões, produtos, equipamentos e operações antes '
          'de registrar as aplicações.',
    ),
    'correcoes' => (
      titulo: 'Corrigir e Excluir Registros',
      subtitulo:
          'Corrija áreas, talhões, produtos, equipamentos, operações e '
          'aplicações vendo o "antes e depois", ou exclua o que não está em uso.',
    ),
    'despesas' => (
      titulo: 'Despesas e Cheques',
      subtitulo:
          'Acompanhe cheques aguardando desconto, contas do mês, vencimentos, '
          'comparativo anual e a planilha do Google (CSV).',
    ),
    'parametros' => (
      titulo: 'Parâmetros da Fazenda',
      subtitulo:
          'Configure a tolerância de sobredose, o limite de horas para chuva '
          'e o fator de compra sem mexer no código.',
    ),
    'equipe' => (
      titulo: 'Equipe',
      subtitulo:
          'Quem usa o celular e o painel: desative quem saiu da fazenda, '
          'troque a sua senha e (o dono) cuide dos administradores.',
    ),
    'folha' => (
      titulo: 'Folha de Pagamento',
      subtitulo:
          'Quanto pagar e quando, resumos do ano e a planilha da '
          'contabilidade. Só o dono vê, com a senha pedida de novo.',
    ),
    'ajuda' => (
      titulo: 'Ajuda do Administrador',
      subtitulo:
          'Guia rápido exclusivo da administração (aprovações, cadastros, '
          'PINs e abas do painel do escritório).',
    ),
    _ => (
      titulo: 'Nova Aplicação',
      subtitulo:
          'Anote em 3 passos simples o que foi aplicado nos talhões; o consumo '
          'é abatido automaticamente do Estoque no Galpão.',
    ),
  };
}

void _escreverNotificacaoCarbon(
  StringBuffer buffer, {
  required String variante,
  required String icone,
  required String titulo,
  required String subtituloHtml,
  bool isAlert = false,
}) {
  final role = isAlert ? 'alert' : 'status';
  buffer.writeln('''
  <div class="cds--inline-notification cds--inline-notification--low-contrast cds--inline-notification--$variante cc-notification-full" role="$role">
    <div class="cds--inline-notification__details">
      $icone
      <div class="cds--inline-notification__text-wrapper">
        <div class="cds--inline-notification__title">${_esc(titulo)}</div>
        <div class="cds--inline-notification__subtitle">$subtituloHtml</div>
      </div>
    </div>
  </div>
''');
}

void _escreverKpiTile(
  StringBuffer buffer, {
  required String cor,
  required String rotulo,
  required String valor,
  required String detalhe,
}) {
  buffer.writeln('''
  <article class="cc-tile cc-kpi-tile cc-kpi-tile--$cor">
    <div class="cc-kpi-label">${_esc(rotulo)}</div>
    <div class="cc-kpi-value cc-num">${_esc(valor)}</div>
    <div class="cc-kpi-helper">${_esc(detalhe)}</div>
  </article>
''');
}

String _tagCarbon(String classeCor, String texto) {
  return '<span class="cds--tag cds--tag--$classeCor">'
      '<span class="cds--tag__label">${_esc(texto)}</span>'
      '</span>';
}

double _larguraPercentual(double valor, double maximo) {
  if (maximo <= 0 || valor <= 0) {
    return 0;
  }
  final pct = (valor / maximo) * 100;
  return pct.clamp(2.0, 100.0);
}

void _renderizarAbaAplicar(StringBuffer buffer, DadosTelaPainel dados) {
  final areaTotal = dados.talhoes.fold<double>(0, (s, t) => s + t.hectares);
  final faltam = <String>[
    if (dados.operacoes.isEmpty) 'operação',
    if (dados.aplicadores.isEmpty) 'equipamento',
    if (dados.talhoes.isEmpty) 'talhão',
    if (dados.insumos.isEmpty) 'produto/insumo',
  ];

  buffer.writeln('<div class="cc-stack">');
  final pendentesCampo = dados.contagemCampo.pendentes;
  if (pendentesCampo > 0) {
    final palavra = plural(
      pendentesCampo,
      'lançamento vindo do celular espera',
      'lançamentos vindos do celular esperam',
    );
    _escreverNotificacaoCarbon(
      buffer,
      variante: 'info',
      icone: iconeCarbonInfo,
      titulo: '$pendentesCampo $palavra conferência',
      subtituloHtml:
          'Antes de entrar no estoque, revise o que foi enviado da roça. '
          '<a href="/?aba=aprovacoes">Conferir lançamentos do celular ($pendentesCampo)</a>',
    );
  }
  buffer.writeln(
    '<section class="cc-kpi-grid" aria-label="Resumo da fazenda">',
  );
  _escreverKpiTile(
    buffer,
    cor: 'teal',
    rotulo: 'Talhões / Área Total',
    valor: '${dados.talhoes.length} · ${formatarNumero(areaTotal)} ha',
    detalhe:
        '${dados.areas.length} ${plural(dados.areas.length, 'área cadastrada', 'áreas cadastradas')}',
  );
  _escreverKpiTile(
    buffer,
    cor: 'purple',
    rotulo: 'Produtos',
    valor: '${dados.insumos.length}',
    detalhe: 'Insumos cadastrados no sistema',
  );
  _escreverKpiTile(
    buffer,
    cor: 'cyan',
    rotulo: 'Equipamentos',
    valor: '${dados.aplicadores.length}',
    detalhe: 'Tratores, drones e bombas costais',
  );
  _escreverKpiTile(
    buffer,
    cor: 'green',
    rotulo: 'Operações',
    valor: '${dados.operacoes.length}',
    detalhe: 'Tipos de trabalho disponíveis',
  );
  buffer.writeln('</section>');

  if (faltam.isNotEmpty) {
    buffer.writeln('''
    <section class="cc-empty-state">
      <h2 class="cc-empty-state__title">Faltam cadastros para anotar uma aplicação</h2>
      <p class="cc-empty-state__desc">
        Antes de anotar uma aplicação, cadastre: <strong>${_esc(faltam.join(', '))}</strong>
        na aba <strong>Cadastros</strong> ou carregue os dados de exemplo acima.
      </p>
      <div class="cc-actions-row">
        <a class="cds--btn cds--btn--secondary cc-btn" href="/?aba=cadastros">
          Abrir Cadastros
        </a>
      </div>
    </section>
''');
    buffer.writeln('</div>');
    return;
  }

  final hoje = hojeEmBrasilia();
  final dataPadrao =
      '${hoje.year.toString().padLeft(4, '0')}-'
      '${hoje.month.toString().padLeft(2, '0')}-'
      '${hoje.day.toString().padLeft(2, '0')}';

  buffer.writeln('<form method="post" action="/acao/aplicar">');

  // Passo 1
  buffer.writeln('<section class="cc-tile cc-step-tile">');
  buffer.writeln('''
    <div class="cc-step-header">
      <span class="cc-step-badge" aria-hidden="true">1</span>
      <div>
        <h2 class="cc-section-title">Onde aplicou e com qual equipamento</h2>
        <p class="cc-section-subtitle">Escolha a data, o trabalho, o equipamento e marque os talhões.</p>
      </div>
    </div>
''');
  buffer.writeln('<div class="cc-grid-2">');
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="data">Data da aplicação</label>'
    '<input id="data" class="cc-input" type="date" name="data" value="$dataPadrao" required>'
    '</div>',
  );
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="operacao_id">Trabalho (operação)</label>'
    '<select id="operacao_id" class="cc-select" name="operacao_id" required>',
  );
  for (final op in dados.operacoes) {
    buffer.writeln('<option value="${op.id}">${_esc(op.descricao)}</option>');
  }
  buffer.writeln('</select></div>');
  buffer.writeln('</div>');

  buffer.writeln(
    '<div class="cc-field">'
    '<span class="cds--label">Equipamentos usados (marque um ou mais)</span>'
    '<div class="cc-check-grid">',
  );
  final marcarUnicoAp = dados.aplicadores.length == 1;
  for (final ap in dados.aplicadores) {
    final checked = marcarUnicoAp ? ' checked' : '';
    final attrCapL = ap.capacidadeMaximaL != null
        ? ' data-capacidade-l="${ap.capacidadeMaximaL}"'
        : '';
    final attrCapKg = ap.capacidadeMaximaKg != null
        ? ' data-capacidade-kg="${ap.capacidadeMaximaKg}"'
        : '';
    buffer.writeln('''
      <label class="cc-check-card">
        <input type="checkbox" name="aplicador_ids" value="${ap.id}"$checked$attrCapL$attrCapKg>
        <span>${_esc(ap.descreverCapacidade())}</span>
      </label>
''');
  }
  buffer.writeln('</div></div>');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="filtro_area_aplicar">Área da fazenda</label>'
    '<select id="filtro_area_aplicar" class="cc-select" data-filtra-talhoes>'
    '<option value="">Escolha a área</option>',
  );
  for (final a in dados.areas) {
    buffer.writeln('<option value="${a.id}">${_esc(a.nome)}</option>');
  }
  buffer.writeln('</select></div>');

  // A área contém os talhões: escolhe a área e só os talhões dela aparecem
  // (ui-shell.js). Sem JavaScript, todos aparecem agrupados por área.
  buffer.writeln(
    '<div class="cc-field">'
    '<span class="cds--label">Talhões que receberam a aplicação</span>',
  );
  _escreverTalhoesPorArea(
    buffer,
    dados.talhoes,
    marcados: const {},
    nomeCampo: 'talhao_ids',
    filtravel: true,
  );
  buffer.writeln(
    '<p id="resumo_talhoes_aplicar" class="cc-selection-summary" hidden></p>',
  );
  buffer.writeln('</div></section>');

  // Passo 2
  buffer.writeln('<section class="cc-tile cc-step-tile">');
  buffer.writeln('''
    <div class="cc-step-header">
      <span class="cc-step-badge" aria-hidden="true">2</span>
      <div>
        <h2 class="cc-section-title">Produto e quantidades</h2>
        <p class="cc-section-subtitle">Informe o produto, a medida da ficha, o volume de calda e a dose.</p>
      </div>
    </div>
''');
  buffer.writeln('<div class="cc-grid-2">');
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="insumo_id">Produto (insumo)</label>'
    '<select id="insumo_id" class="cc-select" name="insumo_id" required>',
  );
  for (final ins in dados.insumos) {
    buffer.writeln(
      '<option value="${ins.id}">${_esc(descreverInsumo(ins))}</option>',
    );
  }
  buffer.writeln('</select></div>');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="unidade">Medida da ficha</label>'
    '<select id="unidade" class="cc-select" name="unidade" required>',
  );
  for (final u in const ['mL/ha', 'L/ha', 'L/1000L', 'g/ha', 'kg/ha']) {
    buffer.writeln('<option value="$u">$u</option>');
  }
  buffer.writeln('</select></div>');
  buffer.writeln('</div>');

  buffer.writeln('<div class="cc-grid-2">');
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="taxa">Água/calda por hectare (L/ha)</label>'
    '<input id="taxa" class="cc-input" type="text" name="taxa" value="10" placeholder="Ex.: 10" required>'
    '</div>',
  );
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="dose_prevista">Quanto o agrônomo pediu (previsto)</label>'
    '<input id="dose_prevista" class="cc-input" type="text" name="dose_prevista" placeholder="Ex.: 300" required>'
    '</div>',
  );
  buffer.writeln('</div>');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="dose_realizada">Quanto foi aplicado de verdade (opcional — deixe em branco se ainda vai aplicar)</label>'
    '<input id="dose_realizada" class="cc-input" type="text" name="dose_realizada" placeholder="Ex.: 345">'
    '</div>',
  );
  buffer.writeln(
    '<div id="previa_calculo_aplicar" class="cc-selection-summary cc-calc-preview" aria-live="polite" hidden></div>',
  );
  buffer.writeln('</section>');

  // Passo 3
  buffer.writeln('<section class="cc-tile cc-step-tile">');
  buffer.writeln('''
    <div class="cc-step-header">
      <span class="cc-step-badge" aria-hidden="true">3</span>
      <div>
        <h2 class="cc-section-title">Chuva, imprevisto e salvar</h2>
        <p class="cc-section-subtitle">Registre se houve chuva após a aplicação ou motivo para reaplicar.</p>
      </div>
    </div>
''');
  buffer.writeln('<div class="cc-grid-2">');
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="horas_chuva">Horas até chover (deixe vazio se não choveu)</label>'
    '<input id="horas_chuva" class="cc-input" type="text" name="horas_chuva" placeholder="Ex.: 2,5">'
    '</div>',
  );
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="motivo">Algum imprevisto para reaplicar?</label>'
    '<select id="motivo" class="cc-select" name="motivo">'
    '<option value="">Nenhum</option>',
  );
  for (final m in MotivoReaplicacao.values) {
    buffer.writeln(
      '<option value="${_esc(m.codigo)}">${_esc(m.texto)}</option>',
    );
  }
  buffer.writeln('</select></div>');
  buffer.writeln('</div>');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="observacao">Observação (opcional)</label>'
    '<input id="observacao" class="cc-input" type="text" name="observacao" placeholder="Ex.: Aplicado na parte da manhã">'
    '</div>',
  );
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cc-check-card">'
    '<input type="checkbox" name="confirmado" value="sim">'
    '<span>Conferi: os valores estão certos mesmo se forem fora do comum</span>'
    '</label>'
    '</div>',
  );
  buffer.writeln(
    '<div class="cc-actions-row">'
    '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Salvar Aplicação e Calcular</button>'
    '</div>',
  );
  buffer.writeln('</section>');

  buffer.writeln('</form>');
  buffer.writeln('</div>');
}

void _renderizarAbaEstoque(StringBuffer buffer, DadosTelaPainel dados) {
  final estoque = dados.estoque!;
  final itens = estoque.itens;
  final disponiveis = itens
      .where((i) => i.situacao == SituacaoEstoque.disponivel)
      .length;
  final atencao = itens
      .where(
        (i) =>
            i.situacao == SituacaoEstoque.estoqueBaixo ||
            i.situacao == SituacaoEstoque.semEntradaInformada,
      )
      .length;
  final faltaRepor = itens
      .where((i) => i.situacao == SituacaoEstoque.faltaRepor)
      .length;

  buffer.writeln('<div class="cc-stack">');

  // 4 KPI tiles
  buffer.writeln(
    '<section class="cc-kpi-grid" aria-label="Resumo do estoque">',
  );
  _escreverKpiTile(
    buffer,
    cor: 'purple',
    rotulo: 'Produtos no Galpão',
    valor: '${itens.length}',
    detalhe: 'Insumos acompanhados no saldo',
  );
  _escreverKpiTile(
    buffer,
    cor: 'green',
    rotulo: 'Disponíveis',
    valor: '$disponiveis',
    detalhe: 'Com saldo positivo suficiente',
  );
  _escreverKpiTile(
    buffer,
    cor: 'yellow',
    rotulo: 'Estoque Baixo / Sem Entrada',
    valor: '$atencao',
    detalhe: 'Exigem conferência no galpão',
  );
  _escreverKpiTile(
    buffer,
    cor: 'red',
    rotulo: 'Falta Repor',
    valor: '$faltaRepor',
    detalhe: 'Saldo insuficiente para o consumo',
  );
  buffer.writeln('</section>');

  // Tabela Carbon de Saldo Atual em destaque logo após os tiles
  buffer.writeln('<section class="cds--data-table-container cc-table-card">');
  buffer.writeln('<div class="cc-table-header">');
  buffer.writeln('<h2>Saldo Atual dos Produtos no Galpão</h2>');
  if (!estoque.incluiEntradasBanco) {
    buffer.writeln(
      '<p>No modo local (sem AWS), aparecem as entradas anotadas abaixo nesta sessão e os consumos das aplicações.</p>',
    );
  } else {
    buffer.writeln(
      '<p>Saldo consolidado com entradas registradas, compras e aplicações realizadas ou planejadas.</p>',
    );
  }
  buffer.writeln('</div>');

  if (itens.isEmpty) {
    buffer.writeln('''
    <div class="cc-empty-state">
      <h3 class="cc-empty-state__title">Nenhum produto cadastrado ainda</h3>
      <p class="cc-empty-state__desc">Cadastre produtos na aba Cadastros para acompanhar o saldo do galpão.</p>
      <a class="cds--btn cds--btn--secondary cc-btn" href="/?aba=cadastros">Ir para Cadastros</a>
    </div>
''');
  } else {
    buffer.writeln('''
    <div class="cc-stock-toolbar">
      <div class="cc-field" style="margin-bottom:0;flex:1 1 16rem;max-width:24rem;">
        <label class="cds--label" for="filtro_texto_estoque">Buscar produto</label>
        <input id="filtro_texto_estoque" class="cc-input cc-input--light" type="search" placeholder="Buscar produto no galpão...">
      </div>
      <div class="cc-chip-list" style="margin-bottom:0;" role="group" aria-label="Filtrar por situação do estoque">
        <button type="button" class="cc-chip-btn" data-filtro-estoque="todos" aria-pressed="true">Todos (${itens.length})</button>
        <button type="button" class="cc-chip-btn" data-filtro-estoque="alerta" aria-pressed="false">Precisam de atenção (${atencao + faltaRepor})</button>
        <button type="button" class="cc-chip-btn" data-filtro-estoque="disponivel" aria-pressed="false">Disponíveis ($disponiveis)</button>
      </div>
    </div>
''');
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra" id="tabela_estoque">',
    );
    buffer.writeln('<thead><tr>');
    buffer.writeln('<th>Produto</th>');
    buffer.writeln('<th>Situação</th>');
    buffer.writeln('<th class="cc-num">Entrou</th>');
    buffer.writeln('<th class="cc-num">Aplicado</th>');
    buffer.writeln('<th class="cc-num">Planejado</th>');
    buffer.writeln('<th class="cc-num">Saldo Atual</th>');
    buffer.writeln('<th class="cc-num">Sugestão Repor</th>');
    buffer.writeln('<th class="cc-no-print">Ação</th>');
    buffer.writeln('</tr></thead><tbody>');

    for (final item in itens) {
      final tagCor = switch (item.situacao) {
        SituacaoEstoque.disponivel => 'green',
        SituacaoEstoque.estoqueBaixo => 'warm-gray',
        SituacaoEstoque.faltaRepor => 'red',
        SituacaoEstoque.semEntradaInformada => 'warm-gray',
        SituacaoEstoque.semUso => 'warm-gray',
      };
      final ehAlerta = item.situacao != SituacaoEstoque.disponivel;
      final u = _esc(item.medida);
      final unidadeEntrada = item.medida == 'kg' ? 'kg' : 'L';
      final buscaNome = _esc(
        '${item.insumo.nome} ${item.insumo.tipo} ${item.insumo.marca ?? ''}'
            .toLowerCase(),
      );
      buffer.writeln(
        '<tr data-estoque-nome="$buscaNome" data-estoque-alerta="${ehAlerta ? '1' : '0'}">',
      );
      buffer.writeln(
        '<td><strong>${_esc(item.insumo.nome)}</strong>'
        '<div class="cc-subtext">${_esc(item.insumo.tipo)}</div></td>',
      );
      buffer.writeln('<td>${_tagCarbon(tagCor, item.situacao.texto)}</td>');
      if (item.unidadeBase == null) {
        final avisoSemConv = item.entradasNaoConvertidas > 0
            ? ' (há ${formatarCompacto(item.entradasNaoConvertidas)} em unidade sem conversão direta)'
            : '';
        buffer.writeln(
          '<td colspan="5">Sem movimentação na base L ou kg$avisoSemConv</td>',
        );
      } else {
        buffer.writeln(
          '<td class="cc-num">${formatarNumero(item.entradasFisicas)} $u</td>',
        );
        buffer.writeln(
          '<td class="cc-num">${formatarNumero(item.consumoAplicado)} $u</td>',
        );
        buffer.writeln(
          '<td class="cc-num">${formatarNumero(item.reservadoPendente)} $u</td>',
        );
        buffer.writeln(
          '<td class="cc-num"><strong>${formatarNumero(item.saldoAtual)} $u</strong></td>',
        );
        buffer.writeln(
          '<td class="cc-num">${item.sugestaoReposicao > 0 ? '${formatarNumero(item.sugestaoReposicao)} $u' : '—'}</td>',
        );
      }
      buffer.writeln(
        '<td class="cc-no-print"><button type="button" class="cds--btn cds--btn--tertiary cc-btn-sm cc-btn-nowrap" '
        'data-preencher-estoque-id="${item.insumo.id}" data-preencher-estoque-un="$unidadeEntrada">'
        '+ Entrada</button></td>',
      );
      buffer.writeln('</tr>');
    }
    buffer.writeln('</tbody></table></div>');
    buffer.writeln(
      '<p id="estoque_sem_resultado" class="cc-subtext" style="padding:1rem 1.25rem;margin:0;" hidden>'
      'Nenhum produto encontrado para este filtro.</p>',
    );
  }
  buffer.writeln('</section>');

  // Gráfico horizontal comparativo quando houver movimentação
  final comMovimento = itens
      .where(
        (i) =>
            i.unidadeBase != null &&
            (i.entradasFisicas > 0 ||
                i.consumoAplicado > 0 ||
                i.saldoAtual != 0),
      )
      .toList();

  if (comMovimento.isNotEmpty) {
    var maxValor = 0.0;
    for (final item in comMovimento) {
      if (item.entradasFisicas > maxValor) maxValor = item.entradasFisicas;
      if (item.consumoAplicado > maxValor) maxValor = item.consumoAplicado;
      final saldoAbs = item.saldoAtual.abs();
      if (saldoAbs > maxValor) maxValor = saldoAbs;
    }

    buffer.writeln('<section class="cc-chart-box">');
    buffer.writeln(
      '<h2 class="cc-section-title">Comparativo de Movimentação por Produto</h2>',
    );
    buffer.writeln(
      '<p class="cc-section-subtitle">Comparação visual entre o que entrou no galpão, o que já foi aplicado e o saldo atual.</p>',
    );
    buffer.writeln('''
      <div class="cc-chart-legend">
        <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-3)"></span>Entrou</span>
        <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-2)"></span>Aplicado</span>
        <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-1)"></span>Saldo positivo</span>
        <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-5)"></span>Falta repor</span>
      </div>
      <div class="cc-hbar-list">
''');

    for (final item in comMovimento) {
      final u = _esc(item.medida);
      final precisaRepor = item.situacao == SituacaoEstoque.faltaRepor;
      final corSaldo = precisaRepor
          ? 'var(--cds-chart-5)'
          : 'var(--cds-chart-1)';
      final wEntrou = _larguraPercentual(item.entradasFisicas, maxValor);
      final wAplicado = _larguraPercentual(item.consumoAplicado, maxValor);
      final wSaldo = _larguraPercentual(item.saldoAtual.abs(), maxValor);

      buffer.writeln('<div>');
      buffer.writeln(
        '<div class="cc-hbar-item__head">'
        '<strong>${_esc(item.insumo.nome)}</strong>'
        '<span class="cc-num">'
        'Entrou: ${formatarNumero(item.entradasFisicas)} $u · '
        'Aplicado: ${formatarNumero(item.consumoAplicado)} $u · '
        'Saldo: ${formatarNumero(item.saldoAtual)} $u'
        '</span>'
        '</div>',
      );
      buffer.writeln(
        '<div class="cc-hbar-track" title="Entrou">'
        '<div class="cc-hbar-fill" style="width:${wEntrou.toStringAsFixed(1)}%;background:var(--cds-chart-3);"></div>'
        '</div>',
      );
      buffer.writeln(
        '<div class="cc-hbar-track" style="margin-top:4px;" title="Aplicado">'
        '<div class="cc-hbar-fill" style="width:${wAplicado.toStringAsFixed(1)}%;background:var(--cds-chart-2);"></div>'
        '</div>',
      );
      buffer.writeln(
        '<div class="cc-hbar-track" style="margin-top:4px;" title="Saldo">'
        '<div class="cc-hbar-fill" style="width:${wSaldo.toStringAsFixed(1)}%;background:$corSaldo;"></div>'
        '</div>',
      );
      buffer.writeln('</div>');
    }
    buffer.writeln('</div></section>');
  }

  // Formulário Registrar Entrada Física no Galpão
  buffer.writeln('<section class="cc-tile" id="secao_entrada_galpao">');
  buffer.writeln(
    '<h2 class="cc-section-title">Registrar Entrada Física no Galpão</h2>',
  );
  buffer.writeln(
    '<p class="cc-section-subtitle">Anote produtos que chegaram ao galpão por compra, transferência ou conferência.</p>',
  );
  if (dados.insumos.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Cadastre um produto na aba Cadastros antes de anotar entrada.</p>',
    );
  } else {
    buffer.writeln('<form method="post" action="/acao/entrada-estoque">');
    buffer.writeln('<div class="cc-grid-2">');
    buffer.writeln(
      '<div class="cc-field">'
      '<label class="cds--label" for="est_insumo">Produto</label>'
      '<select id="est_insumo" class="cc-select" name="insumo_id" required>',
    );
    for (final ins in dados.insumos) {
      buffer.writeln(
        '<option value="${ins.id}">${_esc(descreverInsumo(ins))}</option>',
      );
    }
    buffer.writeln('</select></div>');
    buffer.writeln(
      '<div class="cc-field">'
      '<label class="cds--label" for="est_qtd">Quantidade que chegou</label>'
      '<input id="est_qtd" class="cc-input" type="text" name="quantidade" placeholder="Ex.: 20" required>'
      '</div>',
    );
    buffer.writeln('</div>');

    buffer.writeln('<div class="cc-grid-2">');
    buffer.writeln(
      '<div class="cc-field">'
      '<label class="cds--label" for="est_un">Unidade</label>'
      '<select id="est_un" class="cc-select" name="unidade">',
    );
    for (final u in const ['L', 'mL', 'kg', 'g', 'ton']) {
      buffer.writeln('<option value="$u">$u</option>');
    }
    buffer.writeln('</select></div>');
    buffer.writeln(
      '<div class="cc-field">'
      '<label class="cds--label" for="est_obs">Observação (opcional)</label>'
      '<input id="est_obs" class="cc-input" type="text" name="observacao" placeholder="Ex.: Conferência do galpão">'
      '</div>',
    );
    buffer.writeln('</div>');
    buffer.writeln(
      '<div class="cc-actions-row">'
      '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Anotar Entrada no Galpão</button>'
      '</div>',
    );
    buffer.writeln('</form>');
  }
  buffer.writeln('</section>');

  buffer.writeln('</div>');
}

void _renderizarAbaConsumo(StringBuffer buffer, DadosTelaPainel dados) {
  final itens = dados.consumoTalhaoSafra!;
  final talhoesUnicos = itens.map((c) => c.talhao.id).toSet().length;
  final totalAplicacoes = itens.fold<int>(
    0,
    (soma, c) => soma + c.quantidadeAplicacoes,
  );
  final totalLitros = itens.fold<double>(
    0,
    (soma, c) => soma + c.totalAplicadoLitros,
  );
  final totalKg = itens.fold<double>(0, (soma, c) => soma + c.totalAplicadoKg);

  buffer.writeln('<div class="cc-stack">');

  // 4 KPI tiles
  buffer.writeln(
    '<section class="cc-kpi-grid" aria-label="Totais de consumo">',
  );
  _escreverKpiTile(
    buffer,
    cor: 'teal',
    rotulo: 'Talhões com Aplicação',
    valor: '$talhoesUnicos',
    detalhe: '${itens.length} linhas de talhão e safra no filtro',
  );
  _escreverKpiTile(
    buffer,
    cor: 'purple',
    rotulo: 'Aplicações',
    valor: '$totalAplicacoes',
    detalhe: 'Registros somados no período',
  );
  _escreverKpiTile(
    buffer,
    cor: 'cyan',
    rotulo: 'Total Líquidos (L)',
    valor: '${formatarNumero(totalLitros, 3)} L',
    detalhe: 'Volume total aplicado em litros',
  );
  _escreverKpiTile(
    buffer,
    cor: 'green',
    rotulo: 'Total Sólidos (kg)',
    valor: '${formatarNumero(totalKg, 3)} kg',
    detalhe: 'Massa total aplicada em quilos',
  );
  buffer.writeln('</section>');

  // Filtros Carbon
  buffer.writeln('<section class="cc-tile">');
  buffer.writeln('<h2 class="cc-section-title">Filtrar Consumo</h2>');
  buffer.writeln('<form method="get" action="/">');
  buffer.writeln('<input type="hidden" name="aba" value="consumo">');
  buffer.writeln('<div class="cc-grid-2">');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="f_safra">Safra</label>'
    '<select id="f_safra" class="cc-select" name="safra">'
    '<option value="">Todas as safras</option>',
  );
  for (final s in dados.safras) {
    final sel = s == dados.filtroSafra ? ' selected' : '';
    buffer.writeln('<option value="${_esc(s)}"$sel>${_esc(s)}</option>');
  }
  buffer.writeln('</select></div>');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="f_area">Área da fazenda</label>'
    '<select id="f_area" class="cc-select" name="area_id">'
    '<option value="">Todas as áreas</option>',
  );
  for (final a in dados.areas) {
    final sel = a.id == dados.filtroAreaId ? ' selected' : '';
    buffer.writeln('<option value="${a.id}"$sel>${_esc(a.nome)}</option>');
  }
  buffer.writeln('</select></div>');
  buffer.writeln('</div>');

  buffer.writeln(
    '<div class="cc-actions-row">'
    '<button type="submit" class="cds--btn cds--btn--secondary cc-btn">Filtrar Consumo</button>'
    '<a class="cds--btn cds--btn--ghost cc-btn" href="/?aba=consumo">Limpar Filtros</a>'
    '</div>',
  );
  buffer.writeln('</form></section>');

  if (itens.isEmpty) {
    buffer.writeln('''
    <section class="cc-empty-state">
      <h2 class="cc-empty-state__title">Nenhuma aplicação encontrada</h2>
      <p class="cc-empty-state__desc">Nenhuma aplicação encontrada para esse filtro de safra ou área.</p>
    </section>
''');
    buffer.writeln('</div>');
    return;
  }

  // Gráfico horizontal de volume aplicado por talhão
  final comVolume = itens
      .where((c) => c.totalAplicadoLitros > 0 || c.totalAplicadoKg > 0)
      .toList();
  if (comVolume.isNotEmpty) {
    var maxL = 0.0;
    var maxKg = 0.0;
    for (final c in comVolume) {
      if (c.totalAplicadoLitros > maxL) maxL = c.totalAplicadoLitros;
      if (c.totalAplicadoKg > maxKg) maxKg = c.totalAplicadoKg;
    }

    buffer.writeln('<section class="cc-chart-box">');
    buffer.writeln(
      '<h2 class="cc-section-title">Volume Aplicado por Talhão</h2>',
    );
    buffer.writeln('''
      <div class="cc-chart-legend">
        <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-2)"></span>Líquidos (L)</span>
        <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-3)"></span>Sólidos (kg)</span>
      </div>
      <div class="cc-hbar-list">
''');
    for (final c in comVolume) {
      final wL = _larguraPercentual(c.totalAplicadoLitros, maxL);
      final wKg = _larguraPercentual(c.totalAplicadoKg, maxKg);
      buffer.writeln('<div>');
      buffer.writeln(
        '<div class="cc-hbar-item__head">'
        '<strong>${_esc(c.talhao.area.nome)} / ${_esc(c.talhao.nome)} · ${_esc(c.safra)}</strong>'
        '<span class="cc-num">${formatarNumero(c.totalAplicadoLitros, 3)} L · ${formatarNumero(c.totalAplicadoKg, 3)} kg</span>'
        '</div>',
      );
      if (c.totalAplicadoLitros > 0) {
        buffer.writeln(
          '<div class="cc-hbar-track" title="Líquidos (L)">'
          '<div class="cc-hbar-fill" style="width:${wL.toStringAsFixed(1)}%;background:var(--cds-chart-2);"></div>'
          '</div>',
        );
      }
      if (c.totalAplicadoKg > 0) {
        buffer.writeln(
          '<div class="cc-hbar-track" style="margin-top:4px;" title="Sólidos (kg)">'
          '<div class="cc-hbar-fill" style="width:${wKg.toStringAsFixed(1)}%;background:var(--cds-chart-3);"></div>'
          '</div>',
        );
      }
      buffer.writeln('</div>');
    }
    buffer.writeln('</div></section>');
  }

  // Tabela Carbon com cabeçalho fixo
  buffer.writeln('<section class="cds--data-table-container cc-table-card">');
  buffer.writeln(
    '<div class="cc-table-header"><h2>Consumo Detalhado por Talhão e Safra</h2></div>',
  );
  buffer.writeln('<div class="cc-table-scroll">');
  buffer.writeln(
    '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra">',
  );
  buffer.writeln('<thead><tr>');
  buffer.writeln('<th>Safra</th>');
  buffer.writeln('<th>Talhão</th>');
  buffer.writeln('<th class="cc-num">Aplicações</th>');
  buffer.writeln('<th class="cc-num">Líquidos (Aplicado / Média)</th>');
  buffer.writeln('<th class="cc-num">Sólidos (Aplicado / Média)</th>');
  buffer.writeln('<th>Produtos usados</th>');
  buffer.writeln('</tr></thead><tbody>');

  for (final c in itens) {
    final produtosTexto = [
      for (final ins in c.insumos)
        '${_esc(ins.insumo.nome)}: ${formatarNumero(ins.quantidadeAplicada, 3)} ${_esc(ins.unidade.texto.split('/').first)}',
    ].join('<br>');

    buffer.writeln('<tr>');
    buffer.writeln('<td><strong>${_esc(c.safra)}</strong></td>');
    buffer.writeln(
      '<td><strong>${_esc(c.talhao.area.nome)} / ${_esc(c.talhao.nome)}</strong>'
      '<div class="cc-subtext">${formatarNumero(c.talhao.hectares)} ha</div></td>',
    );
    buffer.writeln('<td class="cc-num">${c.quantidadeAplicacoes}</td>');
    buffer.writeln(
      '<td class="cc-num">${formatarNumero(c.totalAplicadoLitros, 3)} L'
      '<div class="cc-subtext">${formatarNumero(c.mediaLitrosPorHa, 3)} L/ha</div></td>',
    );
    buffer.writeln(
      '<td class="cc-num">${formatarNumero(c.totalAplicadoKg, 3)} kg'
      '<div class="cc-subtext">${formatarNumero(c.mediaKgPorHa, 3)} kg/ha</div></td>',
    );
    buffer.writeln('<td>$produtosTexto</td>');
    buffer.writeln('</tr>');
  }
  buffer.writeln('</tbody></table></div></section>');

  buffer.writeln('</div>');
}

void _renderizarAbaDesperdicio(StringBuffer buffer, DadosTelaPainel dados) {
  final rel = dados.desperdicio!;

  buffer.writeln('<div class="cc-stack">');

  // Filtro por safra
  buffer.writeln('<section class="cc-tile">');
  buffer.writeln('<h2 class="cc-section-title">Filtrar Visão por Safra</h2>');
  buffer.writeln('<form method="get" action="/">');
  buffer.writeln('<input type="hidden" name="aba" value="desperdicio">');
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="d_safra">Safra</label>'
    '<select id="d_safra" class="cc-select" name="safra">'
    '<option value="">Todas as safras</option>',
  );
  for (final s in dados.safras) {
    final sel = s == dados.filtroSafra ? ' selected' : '';
    buffer.writeln('<option value="${_esc(s)}"$sel>${_esc(s)}</option>');
  }
  buffer.writeln('</select></div>');
  buffer.writeln(
    '<div class="cc-actions-row">'
    '<button type="submit" class="cds--btn cds--btn--secondary cc-btn">Atualizar Visão</button>'
    '<a class="cds--btn cds--btn--ghost cc-btn" href="/?aba=desperdicio">Limpar Filtro</a>'
    '</div>',
  );
  buffer.writeln('</form></section>');

  if (rel.totaisGerais.isEmpty && rel.reaplicacoesPorImprevisto.isEmpty) {
    buffer.writeln('''
    <section class="cc-empty-state">
      <h2 class="cc-empty-state__title">Sem dados de desperdício ainda</h2>
      <p class="cc-empty-state__desc">
        Ainda não há aplicações com dose realizada informada para medir desperdício.
      </p>
    </section>
''');
    buffer.writeln('</div>');
    return;
  }

  // KPI tiles por unidade de medida
  if (rel.totaisGerais.isNotEmpty || rel.reaplicacoesPorImprevisto.isNotEmpty) {
    buffer.writeln(
      '<section class="cc-kpi-grid" aria-label="Resumo de desperdício">',
    );
    for (final t in rel.totaisGerais.values) {
      final u = _esc(t.unidade.split('/').first);
      _escreverKpiTile(
        buffer,
        cor: t.volumeDesperdicado > 0 ? 'red' : 'green',
        rotulo: 'Desperdício em ${t.unidade}',
        valor: '${formatarNumero(t.volumeDesperdicado, 3)} $u',
        detalhe:
            '${formatarNumero(t.percentual, 1)}% acima do previsto '
            '(aplicado ${formatarNumero(t.totalRealizado, 3)} $u)',
      );
    }
    if (rel.reaplicacoesPorImprevisto.isNotEmpty) {
      final totalReaplic = rel.reaplicacoesPorImprevisto.values.fold<int>(
        0,
        (a, b) => a + b,
      );
      _escreverKpiTile(
        buffer,
        cor: 'yellow',
        rotulo: 'Reaplicações por Imprevisto',
        valor: '$totalReaplic',
        detalhe: 'Ocorrências registradas por chuva ou outro imprevisto',
      );
    }
    buffer.writeln('</section>');
  }

  // Gráfico comparativo Previsto vs Aplicado vs Desperdiçado por insumo
  if (rel.porInsumo.isNotEmpty) {
    var maxInsumo = 0.0;
    for (final d in rel.porInsumo) {
      if (d.previsto > maxInsumo) maxInsumo = d.previsto;
      if (d.realizado > maxInsumo) maxInsumo = d.realizado;
      if (d.desperdicado > maxInsumo) maxInsumo = d.desperdicado;
    }

    buffer.writeln('<section class="cc-chart-box">');
    buffer.writeln(
      '<h2 class="cc-section-title">Previsto vs Aplicado vs Desperdiçado por Produto</h2>',
    );
    buffer.writeln('''
      <div class="cc-chart-legend">
        <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-2)"></span>Previsto</span>
        <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-1)"></span>Aplicado</span>
        <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-5)"></span>Desperdiçado</span>
      </div>
      <div class="cc-hbar-list">
''');
    for (final d in rel.porInsumo) {
      final u = _esc(d.unidade.texto.split('/').first);
      final wPrev = _larguraPercentual(d.previsto, maxInsumo);
      final wReal = _larguraPercentual(d.realizado, maxInsumo);
      final wDesp = _larguraPercentual(d.desperdicado, maxInsumo);
      buffer.writeln('<div>');
      buffer.writeln(
        '<div class="cc-hbar-item__head">'
        '<strong>${_esc(d.insumo.nome)}</strong>'
        '<span class="cc-num">'
        'Previsto: ${formatarNumero(d.previsto, 3)} $u · '
        'Aplicado: ${formatarNumero(d.realizado, 3)} $u · '
        'Desperdício: ${formatarNumero(d.desperdicado, 3)} $u'
        '</span>'
        '</div>',
      );
      buffer.writeln(
        '<div class="cc-hbar-track" title="Previsto">'
        '<div class="cc-hbar-fill" style="width:${wPrev.toStringAsFixed(1)}%;background:var(--cds-chart-2);"></div>'
        '</div>',
      );
      buffer.writeln(
        '<div class="cc-hbar-track" style="margin-top:4px;" title="Aplicado">'
        '<div class="cc-hbar-fill" style="width:${wReal.toStringAsFixed(1)}%;background:var(--cds-chart-1);"></div>'
        '</div>',
      );
      buffer.writeln(
        '<div class="cc-hbar-track" style="margin-top:4px;" title="Desperdiçado">'
        '<div class="cc-hbar-fill" style="width:${wDesp.toStringAsFixed(1)}%;background:var(--cds-chart-5);"></div>'
        '</div>',
      );
      buffer.writeln('</div>');
    }
    buffer.writeln('</div></section>');

    // Tabela Carbon Por Produto (Insumo)
    buffer.writeln('<section class="cds--data-table-container cc-table-card">');
    buffer.writeln(
      '<div class="cc-table-header"><h2>Por Produto (Insumo)</h2></div>',
    );
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra">',
    );
    buffer.writeln('<thead><tr>');
    buffer.writeln('<th>Produto</th>');
    buffer.writeln('<th class="cc-num">Previsto</th>');
    buffer.writeln('<th class="cc-num">Aplicado</th>');
    buffer.writeln('<th class="cc-num">Desperdiçado</th>');
    buffer.writeln('<th class="cc-num">%</th>');
    buffer.writeln('<th>Alertas</th>');
    buffer.writeln('</tr></thead><tbody>');
    for (final d in rel.porInsumo) {
      final u = _esc(d.unidade.texto.split('/').first);
      final tags = <String>[
        if (d.ocorrenciasCriticas > 0)
          _tagCarbon('red', 'Crítico: ${d.ocorrenciasCriticas}'),
        if (d.ocorrenciasAtencao > 0)
          _tagCarbon('warm-gray', 'Atenção: ${d.ocorrenciasAtencao}'),
        if (d.ocorrenciasCriticas == 0 && d.ocorrenciasAtencao == 0)
          _tagCarbon('green', 'Sem alertas'),
      ].join(' ');
      buffer.writeln('<tr>');
      buffer.writeln('<td><strong>${_esc(d.insumo.nome)}</strong></td>');
      buffer.writeln(
        '<td class="cc-num">${formatarNumero(d.previsto, 3)} $u</td>',
      );
      buffer.writeln(
        '<td class="cc-num">${formatarNumero(d.realizado, 3)} $u</td>',
      );
      buffer.writeln(
        '<td class="cc-num"><strong>${formatarNumero(d.desperdicado, 3)} $u</strong></td>',
      );
      buffer.writeln(
        '<td class="cc-num">${formatarNumero(d.percentual, 1)}%</td>',
      );
      buffer.writeln('<td>$tags</td>');
      buffer.writeln('</tr>');
    }
    buffer.writeln('</tbody></table></div></section>');
  }

  // Tabela Carbon Por Talhão
  if (rel.porTalhao.isNotEmpty) {
    buffer.writeln('<section class="cds--data-table-container cc-table-card">');
    buffer.writeln('<div class="cc-table-header"><h2>Por Talhão</h2></div>');
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra">',
    );
    buffer.writeln('<thead><tr>');
    buffer.writeln('<th>Talhão</th>');
    buffer.writeln('<th class="cc-num">Previsto (L)</th>');
    buffer.writeln('<th class="cc-num">Aplicado (L)</th>');
    buffer.writeln('<th class="cc-num">Desperdiçado (L)</th>');
    buffer.writeln('<th class="cc-num">Previsto (kg)</th>');
    buffer.writeln('<th class="cc-num">Aplicado (kg)</th>');
    buffer.writeln('<th class="cc-num">Desperdiçado (kg)</th>');
    buffer.writeln('</tr></thead><tbody>');
    for (final pt in rel.porTalhao) {
      buffer.writeln('<tr>');
      buffer.writeln(
        '<td><strong>${_esc(pt.talhao.area.nome)} / ${_esc(pt.talhao.nome)}</strong>'
        '<div class="cc-subtext">${formatarNumero(pt.talhao.hectares)} ha</div></td>',
      );
      buffer.writeln(
        '<td class="cc-num">${formatarNumero(pt.previstoLitros, 3)} L</td>',
      );
      buffer.writeln(
        '<td class="cc-num">${formatarNumero(pt.realizadoLitros, 3)} L</td>',
      );
      buffer.writeln(
        '<td class="cc-num"><strong>${formatarNumero(pt.desperdicadoLitros, 3)} L</strong></td>',
      );
      buffer.writeln(
        '<td class="cc-num">${formatarNumero(pt.previstoKg, 3)} kg</td>',
      );
      buffer.writeln(
        '<td class="cc-num">${formatarNumero(pt.realizadoKg, 3)} kg</td>',
      );
      buffer.writeln(
        '<td class="cc-num"><strong>${formatarNumero(pt.desperdicadoKg, 3)} kg</strong></td>',
      );
      buffer.writeln('</tr>');
    }
    buffer.writeln('</tbody></table></div></section>');
  }

  // Grid com Por Equipamento e Reaplicações por Imprevisto
  if (rel.porEquipamento.isNotEmpty ||
      rel.reaplicacoesPorImprevisto.isNotEmpty) {
    buffer.writeln('<div class="cc-grid-2">');
    if (rel.porEquipamento.isNotEmpty) {
      buffer.writeln('<section class="cc-tile">');
      buffer.writeln('<h2 class="cc-section-title">Por Equipamento</h2>');
      buffer.writeln(
        '<ul class="cc-hbar-list" style="list-style:none;padding:0;margin:0.75rem 0 0;">',
      );
      for (final eq in rel.porEquipamento) {
        buffer.writeln(
          '<li style="padding-bottom:0.5rem;border-bottom:1px solid var(--cds-border-subtle-01);">'
          '<strong>${_esc(eq.tipo)}</strong> '
          '${_tagCarbon('blue', '${eq.aplicacoes} aplic.')} '
          '<div class="cc-subtext cc-num" style="margin-top:0.25rem;">'
          'Desperdiçado: ${formatarNumero(eq.desperdicadoLitros, 3)} L | '
          '${formatarNumero(eq.desperdicadoKg, 3)} kg'
          '</div></li>',
        );
      }
      buffer.writeln('</ul></section>');
    }
    if (rel.reaplicacoesPorImprevisto.isNotEmpty) {
      buffer.writeln('<section class="cc-tile">');
      buffer.writeln(
        '<h2 class="cc-section-title">Reaplicações por Imprevisto</h2>',
      );
      buffer.writeln(
        '<ul class="cc-hbar-list" style="list-style:none;padding:0;margin:0.75rem 0 0;">',
      );
      for (final m in MotivoReaplicacao.values) {
        final qtd = rel.reaplicacoesPorImprevisto[m];
        if (qtd != null && qtd > 0) {
          buffer.writeln(
            '<li style="display:flex;justify-content:space-between;align-items:center;'
            'padding-bottom:0.5rem;border-bottom:1px solid var(--cds-border-subtle-01);">'
            '<strong>${_esc(m.texto)}</strong>'
            '${_tagCarbon('red', '$qtd ${plural(qtd, 'vez', 'vezes')}')}'
            '</li>',
          );
        }
      }
      buffer.writeln('</ul></section>');
    }
    buffer.writeln('</div>');
  }

  buffer.writeln('</div>');
}

void _renderizarAbaHistorico(StringBuffer buffer, DadosTelaPainel dados) {
  final hist = dados.historico!;
  final apps = hist.aplicacoes;
  final totalOk = apps
      .where(
        (i) => !i.precisaReaplicar && !i.temSobredose && !i.temDosePendente,
      )
      .length;
  final totalCriticos = apps
      .where((i) => i.precisaReaplicar || i.temSobredose)
      .length;
  final totalPendentes = apps.where((i) => i.temDosePendente).length;

  buffer.writeln('<div class="cc-stack">');

  // 4 KPI tiles
  buffer.writeln(
    '<section class="cc-kpi-grid" aria-label="Resumo do histórico">',
  );
  _escreverKpiTile(
    buffer,
    cor: 'purple',
    rotulo: 'Aplicações no Filtro',
    valor: '${apps.length}',
    detalhe: 'Registros encontrados na consulta',
  );
  _escreverKpiTile(
    buffer,
    cor: 'green',
    rotulo: 'Sem Alertas (OK)',
    valor: '$totalOk',
    detalhe: 'Aplicações dentro dos parâmetros',
  );
  _escreverKpiTile(
    buffer,
    cor: 'red',
    rotulo: 'Reaplicar / Sobredose',
    valor: '$totalCriticos',
    detalhe: 'Exigem atenção operacional',
  );
  _escreverKpiTile(
    buffer,
    cor: 'yellow',
    rotulo: 'Falta Dose Realizada',
    valor: '$totalPendentes',
    detalhe: 'Aguardando informar quanto foi aplicado',
  );
  buffer.writeln('</section>');

  // Filtros Carbon
  buffer.writeln('<section class="cc-tile">');
  buffer.writeln('<h2 class="cc-section-title">Filtrar Histórico</h2>');
  buffer.writeln('<form method="get" action="/">');
  buffer.writeln('<input type="hidden" name="aba" value="historico">');
  buffer.writeln('<div class="cc-grid-2">');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="h_safra">Safra</label>'
    '<select id="h_safra" class="cc-select" name="safra">'
    '<option value="">Todas</option>',
  );
  for (final s in dados.safras) {
    final sel = s == dados.filtroSafra ? ' selected' : '';
    buffer.writeln('<option value="${_esc(s)}"$sel>${_esc(s)}</option>');
  }
  buffer.writeln('</select></div>');

  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="h_talhao">Talhão</label>'
    '<select id="h_talhao" class="cc-select" name="talhao_id">'
    '<option value="">Todos</option>',
  );
  for (final t in dados.talhoes) {
    final sel = t.id == dados.filtroTalhaoId ? ' selected' : '';
    buffer.writeln(
      '<option value="${t.id}"$sel>${_esc(descreverTalhao(t))}</option>',
    );
  }
  buffer.writeln('</select></div>');
  buffer.writeln('</div>');

  buffer.writeln('<div class="cc-grid-2">');
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="h_insumo">Produto</label>'
    '<select id="h_insumo" class="cc-select" name="insumo_id">'
    '<option value="">Todos</option>',
  );
  for (final i in dados.insumos) {
    final sel = i.id == dados.filtroInsumoId ? ' selected' : '';
    buffer.writeln('<option value="${i.id}"$sel>${_esc(i.nome)}</option>');
  }
  buffer.writeln('</select></div>');

  final checked = dados.filtroApenasAlertas ? ' checked' : '';
  buffer.writeln('''
    <div class="cc-field" style="justify-content:flex-end;">
      <label class="cc-check-card">
        <input type="checkbox" name="alertas" value="1"$checked>
        <span>Mostrar só aplicações com alerta</span>
      </label>
    </div>
''');
  buffer.writeln('</div>');

  buffer.writeln(
    '<div class="cc-actions-row">'
    '<button type="submit" class="cds--btn cds--btn--secondary cc-btn">Filtrar Histórico</button>'
    '<a class="cds--btn cds--btn--ghost cc-btn" href="/?aba=historico">Limpar Filtros</a>'
    '</div>',
  );
  buffer.writeln('</form></section>');

  // Lista clara de aplicações
  if (apps.isEmpty) {
    buffer.writeln('''
    <section class="cc-empty-state">
      <h2 class="cc-empty-state__title">Nenhuma aplicação encontrada</h2>
      <p class="cc-empty-state__desc">Nenhuma aplicação encontrada para esse filtro.</p>
    </section>
''');
  } else {
    for (final item in apps) {
      final app = item.aplicacao;
      final tags = <String>[
        _tagCarbon('blue', 'Safra ${item.safra}'),
        if (item.precisaReaplicar) _tagCarbon('red', 'REAPLICAR'),
        if (item.temSobredose) _tagCarbon('warm-gray', 'SOBREDOSE'),
        if (item.temDosePendente)
          _tagCarbon('warm-gray', 'FALTA DOSE REALIZADA'),
        if (!item.precisaReaplicar &&
            !item.temSobredose &&
            !item.temDosePendente)
          _tagCarbon('green', 'OK'),
      ].join(' ');

      buffer.writeln('<article class="cc-tile" id="app-${app.id}">');
      buffer.writeln(
        '<div style="display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:0.5rem;">'
        '<div><strong>#${app.id} — ${formatarData(app.data)}</strong> · '
        '${_esc(app.operacao.descricao)} · ${_esc(app.aplicador.descreverCapacidade())}</div>'
        '<div>$tags</div>'
        '</div>',
      );
      buffer.writeln(
        '<p class="cc-subtext" style="margin:0.5rem 0 0.75rem;">'
        'Talhões: ${_esc(app.talhoes.map((t) => t.nome).join(', '))} '
        '(${formatarNumero(app.areaTotalHa)} ha)'
        '${app.observacao != null ? ' · Obs.: ${_esc(app.observacao)}' : ''}'
        '</p>',
      );

      final explicacoes = <String>[
        ...avisosDeReaplicacao(
          chuva: item.chuva,
          limiteChuvaHoras: dados.parametros.limiteChuvaHoras,
          motivo: app.motivoReaplicacao,
        ),
        if (item.temSobredose)
          'Dose aplicada acima do pedido pelo agrônomo (tolerância de '
              '${formatarCompacto(dados.parametros.toleranciaSobredosePercentual)}%).',
      ];
      if (explicacoes.isNotEmpty) {
        buffer.writeln('<ul class="cc-alert-explain">');
        for (final exp in explicacoes) {
          buffer.writeln('<li>${_esc(exp)}</li>');
        }
        buffer.writeln('</ul>');
      }

      buffer.writeln('<ul style="margin:0;padding-left:1.25rem;">');
      for (final ins in app.insumos) {
        final u = _esc(ins.unidade.texto);
        final real = ins.doseRealizada;
        if (real == null) {
          buffer.writeln(
            '<li style="margin-bottom:0.5rem;">'
            '<strong>${_esc(ins.insumo.nome)}</strong>: '
            'previsto ${formatarCompacto(ins.dosePrevista)} $u — <em>ainda não aplicada</em>'
            '<form method="post" action="/acao/informar-dose" '
            'style="margin-top:0.5rem;display:flex;gap:0.5rem;flex-wrap:wrap;align-items:center;">'
            '<input type="hidden" name="aplicacao_id" value="${app.id}">'
            '<input type="hidden" name="insumo_id" value="${ins.insumo.id}">'
            '<input class="cc-input cc-input--light" type="text" name="dose_realizada" '
            'placeholder="Dose aplicada ($u)" style="max-width:240px;" required>'
            '<button type="submit" class="cds--btn cds--btn--primary cc-btn cc-btn-sm">'
            'Anotar Dose Aplicada</button>'
            '</form></li>',
          );
        } else {
          buffer.writeln(
            '<li style="margin-bottom:0.25rem;">'
            '<strong>${_esc(ins.insumo.nome)}</strong>: '
            'previsto ${formatarCompacto(ins.dosePrevista)} $u | '
            'aplicado ${formatarCompacto(real)} $u'
            '</li>',
          );
        }
      }
      buffer.writeln('</ul></article>');
    }
  }

  // Tabela Carbon de Últimas Alterações Registradas
  if (hist.auditoria.isNotEmpty) {
    buffer.writeln('<section class="cds--data-table-container cc-table-card">');
    buffer.writeln(
      '<div class="cc-table-header"><h2>Últimas Alterações Registradas</h2></div>',
    );
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra">',
    );
    buffer.writeln('<thead><tr>');
    buffer.writeln('<th>Data</th>');
    buffer.writeln('<th>O que aconteceu</th>');
    buffer.writeln('<th>Resumo</th>');
    buffer.writeln('<th>Origem</th>');
    buffer.writeln('</tr></thead><tbody>');
    for (final ev in hist.auditoria.take(15)) {
      final acaoTexto = switch (ev.acao) {
        'CADASTRO' => 'Novo registro',
        'ALTERACAO' => 'Correção',
        'EXCLUSAO' => 'Exclusão',
        _ => ev.acao,
      };
      buffer.writeln('<tr>');
      buffer.writeln('<td class="cc-num">${formatarData(ev.dataHora)}</td>');
      buffer.writeln('<td>${_tagCarbon('blue', acaoTexto)}</td>');
      buffer.writeln('<td>${_esc(ev.resumo)}</td>');
      buffer.writeln('<td class="cc-subtext">${_esc(ev.origem)}</td>');
      buffer.writeln('</tr>');
    }
    buffer.writeln('</tbody></table></div></section>');
  }

  buffer.writeln('</div>');
}

void _escreverTalhoesPorArea(
  StringBuffer buffer,
  List<Talhao> talhoes, {
  required Set<int> marcados,
  required String nomeCampo,
  bool filtravel = false,
}) {
  final grupos = <String, ({int? areaId, List<Talhao> itens})>{};
  for (final t in talhoes) {
    final chave = '${t.area.id ?? t.area.nome}';
    grupos
        .putIfAbsent(chave, () => (areaId: t.area.id, itens: []))
        .itens
        .add(t);
  }
  for (final grupo in grupos.values) {
    final areaNome = grupo.itens.first.area.nome;
    final attr = filtravel && grupo.areaId != null
        ? ' data-area-group="${grupo.areaId}"'
        : '';
    buffer.writeln('<fieldset class="cc-area-group"$attr>');
    buffer.writeln(
      '<legend class="cc-area-group__legend">Área: ${_esc(areaNome)}</legend>',
    );
    buffer.writeln('<div class="cc-check-grid">');
    for (final t in grupo.itens) {
      final checked = marcados.contains(t.id) ? ' checked' : '';
      final attrHa = filtravel
          ? ' data-talhao-nome="${_esc(t.area.nome)} / ${_esc(t.nome)}" '
                'data-talhao-ha="${t.hectares}"'
          : '';
      buffer.writeln('''
        <label class="cc-check-card">
          <input type="checkbox" name="$nomeCampo" value="${t.id}"$checked$attrHa>
          <span>${_esc(t.nome)} (${formatarNumero(t.hectares)} ha)</span>
        </label>
''');
    }
    buffer.writeln('</div></fieldset>');
  }
}

void _renderizarAbaAprovacoes(StringBuffer buffer, DadosTelaPainel dados) {
  final c = dados.contagemCampo;
  final mapaTalhoes = {
    for (final t in dados.talhoes)
      if (t.id != null) t.id!: t,
  };
  final mapaOperacoes = {
    for (final o in dados.operacoes)
      if (o.id != null) o.id!: o,
  };
  final mapaPessoas = {
    for (final p in dados.pessoasEquipe)
      if (p.id != null) p.id!: p,
  };
  final pessoasAtivas = [
    for (final p in dados.pessoasEquipe)
      if (p.ativo) p,
  ];
  final mapaAplicadores = {
    for (final a in dados.aplicadores)
      if (a.id != null) a.id!: a.descreverCapacidade(),
  };
  final mapaInsumos = {
    for (final i in dados.insumos)
      if (i.id != null) i.id!: i,
  };

  buffer.writeln('<div class="cc-stack">');
  buffer.writeln(
    '<section class="cc-kpi-grid" aria-label="Resumo dos lançamentos do campo">',
  );
  _escreverKpiTile(
    buffer,
    cor: 'purple',
    rotulo: 'Pendentes',
    valor: '${c.pendentes}',
    detalhe: 'Aguardando conferência do administrador',
  );
  _escreverKpiTile(
    buffer,
    cor: 'green',
    rotulo: 'Aprovados',
    valor: '${c.aprovados}',
    detalhe: 'Convertidos em aplicações no estoque',
  );
  _escreverKpiTile(
    buffer,
    cor: 'red',
    rotulo: 'Recusados',
    valor: '${c.recusados}',
    detalhe: 'Devolvidos ao trabalhador no celular',
  );
  buffer.writeln('</section>');

  // Barra de filtro e atalho para a tela do trabalhador
  buffer.writeln('<section class="cc-tile">');
  buffer.writeln(
    '<div class="cc-step-header" style="justify-content:space-between;flex-wrap:wrap;">',
  );
  buffer.writeln(
    '<div><h2 class="cc-section-title">Lançamentos recebidos pelo celular</h2>',
  );
  buffer.writeln(
    '<p class="cc-section-subtitle" style="margin-bottom:0;">Cada lançamento aprovado entra no Histórico, Estoque e Desperdício.</p></div>',
  );
  buffer.writeln(
    '<a class="cds--btn cds--btn--secondary cc-btn" href="/campo/" target="_blank" rel="noopener">'
    'Abrir tela do trabalhador (/campo/)</a>',
  );
  buffer.writeln('</div>');

  buffer.writeln(
    '<form method="get" action="/" class="cc-filter-bar" style="margin-top:1rem;">',
  );
  buffer.writeln('<input type="hidden" name="aba" value="aprovacoes">');
  buffer.writeln('<div class="cc-field" style="max-width:260px;">');
  buffer.writeln(
    '<label class="cds--label" for="f_sit_campo">Mostrar situação</label>',
  );
  buffer.writeln('<select id="f_sit_campo" class="cc-select" name="situacao">');
  for (final op in const [
    ('pendente', 'Pendentes'),
    ('aprovado', 'Aprovados'),
    ('recusado', 'Recusados'),
    ('todos', 'Todos'),
  ]) {
    final sel = dados.filtroSituacaoCampo == op.$1 ? ' selected' : '';
    buffer.writeln('<option value="${op.$1}"$sel>${op.$2}</option>');
  }
  buffer.writeln('</select></div>');
  buffer.writeln(
    '<button type="submit" class="cds--btn cds--btn--secondary cc-btn">Atualizar Fila</button>',
  );
  buffer.writeln('</form></section>');

  if (dados.lancamentosCampo.isEmpty) {
    buffer.writeln('''
    <section class="cc-empty-state">
      <h2 class="cc-empty-state__title">Nenhum lançamento neste filtro</h2>
      <p class="cc-empty-state__desc">
        Quando o trabalhador anotar uma aplicação pelo celular em <strong>/campo/</strong>,
        ela aparece aqui para conferência.
      </p>
      <div class="cc-actions-row">
        <a class="cds--btn cds--btn--primary cc-btn" href="/campo/" target="_blank" rel="noopener">
          Abrir tela do trabalhador (/campo/)
        </a>
      </div>
    </section>
''');
    buffer.writeln('</div>');
    return;
  }

  for (final l in dados.lancamentosCampo) {
    final id = l.id ?? 0;
    final sugestao = dados.sugestoesCampo[id];
    final autor =
        dados.nomesAutoresCampo[l.usuarioId] ?? 'Trabalhador #${l.usuarioId}';
    final tagClasse = switch (l.situacao) {
      SituacaoLancamento.pendente => 'blue',
      SituacaoLancamento.aprovado => 'green',
      SituacaoLancamento.recusado => 'red',
    };
    final areasNomes = <String>{
      for (final tid in l.talhaoIds)
        if (mapaTalhoes[tid] != null) mapaTalhoes[tid]!.area.nome,
      if (l.areaOutro != null && l.areaOutro!.trim().isNotEmpty)
        '"${l.areaOutro!.trim()}"',
    }.toList();
    final talhoesLista = <String>[
      for (final tid in l.talhaoIds)
        mapaTalhoes[tid] != null
            ? '${mapaTalhoes[tid]!.area.nome} / ${mapaTalhoes[tid]!.nome}'
            : '#$tid',
      if (l.talhaoOutro != null && l.talhaoOutro!.trim().isNotEmpty)
        '"${l.talhaoOutro!.trim()}"',
    ];
    final talhoesTexto = talhoesLista.join(', ');
    final operacao = l.operacaoId != null ? mapaOperacoes[l.operacaoId!] : null;
    final usaInsumo = operacao != null
        ? operacao.usaInsumo
        : l.itens.isNotEmpty;
    final equipamentoModo = operacao?.equipamento ?? UsoEquipamento.obrigatorio;
    final mostraEquipamentos =
        usaInsumo ||
        equipamentoModo != UsoEquipamento.nao ||
        l.aplicadorIds.isNotEmpty ||
        (l.aplicadorOutro != null && l.aplicadorOutro!.trim().isNotEmpty);
    final medidaProducao = operacao?.unidadeProducao ?? l.unidadeProducaoOutro;
    final servicoCriadoId = dados.servicosPorLancamento[id];
    final trabalhoTexto = l.operacaoId != null
        ? (operacao?.descricao ?? '#${l.operacaoId}')
        : (l.operacaoOutro != null && l.operacaoOutro!.trim().isNotEmpty
              ? '"${l.operacaoOutro!.trim()}"'
              : 'Não informado');
    final equipsLista = <String>[
      for (final aid in l.aplicadorIds) mapaAplicadores[aid] ?? '#$aid',
      if (l.aplicadorOutro != null && l.aplicadorOutro!.trim().isNotEmpty)
        '"${l.aplicadorOutro!.trim()}"',
    ];
    final equipsTexto = equipsLista.join(' + ');
    final quemLista = <String>[
      if (l.pessoas.isNotEmpty)
        for (final p in l.pessoas)
          () {
            final nome = p.pessoaId != null
                ? (mapaPessoas[p.pessoaId!]?.nome ?? 'Pessoa #${p.pessoaId}')
                : '${p.nomeOutro} (fora da equipe)';
            if (p.quantidade == null) return nome;
            final un = medidaProducao == null ? '' : ' $medidaProducao';
            return '$nome: ${formatarNumeroBr(p.quantidade!)}$un';
          }()
      else ...[
        for (final uid in l.trabalhadorIds)
          dados.nomesAutoresCampo[uid] ?? 'Trabalhador #$uid',
        if (l.trabalhadorOutro != null && l.trabalhadorOutro!.trim().isNotEmpty)
          '${l.trabalhadorOutro!.trim()} (sem cadastro)',
      ],
    ];
    final quemTexto = quemLista.isNotEmpty ? quemLista.join(', ') : autor;
    final temPessoaFora = l.pessoas.any((p) => p.pessoaId == null);
    final tagFora = ' ${_tagCarbon('warm-gray', 'fora do cadastro')}';
    final itensTexto = [
      for (final it in l.itens)
        '${it.insumoId != null ? (mapaInsumos[it.insumoId!]?.nome ?? '#${it.insumoId}') : '${it.produtoOutro} (fora do cadastro)'}: '
            '${formatarCompacto(it.quantidade)} ${it.unidade}',
    ].join('; ');
    final somaProducao = l.pessoas.fold<double>(
      0,
      (acc, p) => acc + (p.quantidade ?? 0),
    );
    final temAlgumaQtd = l.pessoas.any((p) => p.quantidade != null);
    final cardMod = switch (l.situacao) {
      SituacaoLancamento.aprovado => ' cc-campo-card--aprovado',
      SituacaoLancamento.recusado => ' cc-campo-card--recusado',
      SituacaoLancamento.pendente => '',
    };

    buffer.writeln('<article class="cc-tile cc-campo-card$cardMod">');
    buffer.writeln(
      '<div class="cc-placa-talhao cc-placa-talhao--compacta">'
      '<span class="cc-placa-talhao__etiqueta">${_esc(operacao?.categoria ?? 'Serviço de campo')} · #${_esc(id)} · ${formatarData(l.data)}</span>'
      '<strong class="cc-placa-talhao__titulo">${_esc(trabalhoTexto)}</strong>'
      '<span class="cc-placa-talhao__local">${_esc(talhoesTexto.isEmpty ? 'Local não informado' : talhoesTexto)}</span>'
      '</div>',
    );
    buffer.writeln(
      '<div class="cc-campo-card__head">'
      '<span class="cc-subtext">Enviado por <strong>${_esc(autor)}</strong></span>'
      '<div style="display:flex;flex-wrap:wrap;gap:0.375rem;align-items:center;">'
      '${operacao != null ? _tagCarbon('blue', operacao.categoria) : ''}'
      '${!usaInsumo ? _tagCarbon('green', 'Sem produto') : ''}'
      '${l.foraDoCadastro.isNotEmpty ? _tagCarbon('warm-gray', '${l.foraDoCadastro.length} fora do cadastro') : ''}'
      '${_tagCarbon(tagClasse, l.situacao.codigo)}'
      '</div>'
      '</div>',
    );
    buffer.writeln('<dl class="cc-dl">');
    if (areasNomes.isNotEmpty) {
      buffer.writeln(
        '<dt>${areasNomes.length > 1 ? 'Áreas' : 'Área'}</dt>'
        '<dd>${_esc(areasNomes.join(', '))}${l.areaOutro != null ? tagFora : ''}</dd>',
      );
    }
    buffer.writeln(
      '<dt>Talhões</dt><dd>${_esc(talhoesTexto)}'
      '${sugestao != null && sugestao.areaTotalHa > 0 ? ' (${formatarNumero(sugestao.areaTotalHa, 2)} ha)' : ''}'
      '${l.talhaoOutro != null ? tagFora : ''}</dd>',
    );
    buffer.writeln(
      '<dt>Trabalho</dt><dd>${_esc(trabalhoTexto)}'
      '${l.operacaoOutro != null ? tagFora : ''}</dd>',
    );
    if (mostraEquipamentos) {
      buffer.writeln(
        '<dt>${equipsLista.length > 1 ? 'Equipamentos' : 'Equipamento'}</dt>'
        '<dd>${_esc(equipsTexto.isEmpty ? 'Nenhum' : equipsTexto)}'
        '${l.aplicadorOutro != null ? tagFora : ''}</dd>',
      );
    }
    buffer.writeln(
      '<dt>${l.pessoas.isNotEmpty ? 'Pessoas / produção' : 'Quem aplicou'}</dt>'
      '<dd>${_esc(quemTexto)}'
      '${(l.trabalhadorOutro != null || temPessoaFora) ? tagFora : ''}</dd>',
    );
    if (temAlgumaQtd && medidaProducao != null) {
      buffer.writeln(
        '<dt>Total da turma</dt>'
        '<dd class="cc-tabular"><strong>${_esc(formatarNumeroBr(somaProducao))} ${_esc(medidaProducao)}</strong></dd>',
      );
    }
    if (usaInsumo || l.itens.isNotEmpty) {
      buffer.writeln(
        '<dt>Produtos</dt><dd>${_esc(itensTexto)}'
        '${l.itens.any((it) => it.insumoId == null) ? tagFora : ''}</dd>',
      );
      if (l.tanques != null) {
        buffer.writeln(
          '<dt>Tanques</dt><dd>${formatarCompacto(l.tanques!)}</dd>',
        );
      }
      buffer.writeln(
        '<dt>Chuva</dt><dd>${l.horasAteChuva == null ? 'Não choveu' : '${formatarCompacto(l.horasAteChuva!)} h depois'}</dd>',
      );
    }
    if (l.observacao != null) {
      buffer.writeln('<dt>Observação</dt><dd>${_esc(l.observacao)}</dd>');
    }
    if (l.motivoRecusa != null) {
      buffer.writeln(
        '<dt>Motivo da recusa</dt><dd>${_esc(l.motivoRecusa)}</dd>',
      );
    }
    if (l.aplicacaoId != null) {
      buffer.writeln(
        '<dt>Aplicação criada</dt><dd><a href="/?aba=historico#app-${l.aplicacaoId}">#${l.aplicacaoId}</a></dd>',
      );
    }
    if (servicoCriadoId != null) {
      buffer.writeln(
        '<dt>Serviço criado</dt><dd><a href="/?aba=servicos">Serviço #$servicoCriadoId</a></dd>',
      );
    }
    buffer.writeln('</dl>');

    if (l.pendente) {
      final itensFora = l.foraDoCadastro;
      if (itensFora.isNotEmpty) {
        buffer.writeln('''
        <div class="cc-notifications" style="margin-bottom:1rem;">
          <div class="cds--inline-notification cds--inline-notification--low-contrast cds--inline-notification--warning cc-notification-full" role="status">
            <div class="cds--inline-notification__details">
              $iconeCarbonAlerta
              <div class="cds--inline-notification__text-wrapper">
                <div class="cds--inline-notification__title">Veio item fora do cadastro: ${_esc(itensFora.join(', '))}</div>
                <div class="cds--inline-notification__subtitle">
                  Cadastre o que faltar na aba <a href="/?aba=cadastros">Cadastros</a> (ou em <a href="/?aba=equipe">Equipe</a>) e escolha os itens certos nas listas abaixo antes de aprovar.
                </div>
              </div>
            </div>
          </div>
        </div>
''');
      }

      buffer.writeln('<form method="post" action="/acao/aprovar-campo">');
      buffer.writeln('<input type="hidden" name="lancamento_id" value="$id">');
      buffer.writeln(
        '<input type="hidden" name="item_count" value="${l.itens.length}">',
      );
      if (l.pessoas.isNotEmpty) {
        buffer.writeln(
          '<input type="hidden" name="pessoa_count" value="${l.pessoas.length}">',
        );
      }

      buffer.writeln(
        '<div class="cc-field">'
        '<label class="cds--label" for="op_campo_$id">Trabalho confirmado</label>'
        '<select id="op_campo_$id" class="cc-select" name="operacao_id" required>'
        '<option value="">${_esc(l.operacaoOutro != null ? 'Escolha (veio: "${l.operacaoOutro}")' : 'Escolha o trabalho')}</option>',
      );
      for (final op in dados.operacoes) {
        final sel = op.id == l.operacaoId ? ' selected' : '';
        buffer.writeln(
          '<option value="${op.id}"$sel>${_esc(op.descricao)}</option>',
        );
      }
      buffer.writeln('</select></div>');

      buffer.writeln(
        '<div class="cc-field"><span class="cds--label">Área e talhões confirmados</span>',
      );
      _escreverTalhoesPorArea(
        buffer,
        dados.talhoes,
        marcados: l.talhaoIds.toSet(),
        nomeCampo: 'talhao_ids',
      );
      buffer.writeln('</div>');

      if (mostraEquipamentos) {
        final rotuloEq =
            usaInsumo || equipamentoModo == UsoEquipamento.obrigatorio
            ? 'Equipamentos confirmados (um ou mais)'
            : 'Equipamentos confirmados (opcional)';
        buffer.writeln(
          '<div class="cc-field">'
          '<span class="cds--label">$rotuloEq</span>'
          '<div class="cc-check-grid">',
        );
        final apsMarcados = l.aplicadorIds.toSet();
        for (final a in dados.aplicadores) {
          final checked = apsMarcados.contains(a.id) ? ' checked' : '';
          buffer.writeln('''
          <label class="cc-check-card">
            <input type="checkbox" name="aplicador_ids" value="${a.id}"$checked>
            <span>${_esc(a.descreverCapacidade())}</span>
          </label>
''');
        }
        buffer.writeln('</div></div>');
      }

      if (l.pessoas.isNotEmpty) {
        buffer.writeln(
          '<div class="cc-table-scroll" style="margin-bottom:1rem;">',
        );
        final attrTotal = medidaProducao != null
            ? ' data-total-producao-unidade="${_esc(medidaProducao)}"'
            : '';
        buffer.writeln(
          '<table class="cds--data-table cds--data-table--lg"$attrTotal>',
        );
        buffer.writeln(
          '<thead><tr>'
          '<th>Pessoa da equipe</th>'
          '${medidaProducao != null ? '<th>Quantidade (${_esc(medidaProducao)}, opcional)</th>' : ''}'
          '</tr></thead><tbody>',
        );
        for (var i = 0; i < l.pessoas.length; i++) {
          final p = l.pessoas[i];
          buffer.writeln('<tr>');
          buffer.writeln(
            '<td><select class="cc-select" name="pessoa_id_$i" required>'
            '<option value="">${_esc(p.nomeOutro != null ? 'Escolha (veio: ${p.nomeOutro})' : 'Escolha a pessoa')}</option>',
          );
          final opcoesPessoas = <PessoaEquipe>[
            ...pessoasAtivas,
            if (p.pessoaId != null &&
                mapaPessoas[p.pessoaId!] != null &&
                !mapaPessoas[p.pessoaId!]!.ativo)
              mapaPessoas[p.pessoaId!]!,
          ];
          for (final pe in opcoesPessoas) {
            final sel = pe.id == p.pessoaId ? ' selected' : '';
            buffer.writeln(
              '<option value="${pe.id}"$sel>${_esc(pe.nome)}</option>',
            );
          }
          buffer.writeln('</select>');
          if (p.pessoaId == null &&
              p.nomeOutro != null &&
              p.nomeOutro!.trim().isNotEmpty) {
            buffer.writeln(
              '<div class="cc-pessoa-outro-acoes">'
              '<button type="submit" class="cds--btn cds--btn--tertiary cc-btn-sm" '
              'form="cad-rapido-pessoa-$id-$i">Cadastrar "${_esc(p.nomeOutro!.trim())}" na equipe</button>'
              '<span class="cc-subtext">Salva a pessoa e recarrega a fila.</span>'
              '</div>',
            );
          }
          buffer.writeln('</td>');
          if (medidaProducao != null) {
            final qtdValor = p.quantidade == null
                ? ''
                : formatarNumeroBr(p.quantidade!);
            buffer.writeln(
              '<td><input class="cc-input cc-num" type="text" '
              'name="pessoa_qtd_$i" inputmode="decimal" '
              'value="${_esc(qtdValor)}" placeholder="Em branco se não souber"></td>',
            );
          }
          buffer.writeln('</tr>');
        }
        buffer.writeln('</tbody>');
        if (medidaProducao != null) {
          final totalInicial = temAlgumaQtd
              ? '${formatarNumeroBr(somaProducao)} $medidaProducao'
              : '—';
          buffer.writeln(
            '<tfoot><tr>'
            '<th>Total da turma</th>'
            '<td class="cc-num cc-tabular"><strong data-total-producao-saida>${_esc(totalInicial)}</strong></td>'
            '</tr></tfoot>',
          );
        }
        buffer.writeln('</table></div>');
      }

      if (usaInsumo || l.itens.isNotEmpty) {
        buffer.writeln(
          '<div class="cc-table-scroll" style="margin-bottom:1rem;">',
        );
        buffer.writeln('<table class="cds--data-table cds--data-table--lg">');
        buffer.writeln(
          '<thead><tr>'
          '<th>Produto</th><th>Gasto</th><th>Medida</th>'
          '<th class="cc-num">Dose aplicada</th><th>Dose pedida (opcional)</th>'
          '</tr></thead><tbody>',
        );
        for (var i = 0; i < l.itens.length; i++) {
          final item = l.itens[i];
          final dose = (sugestao != null && i < sugestao.doses.length)
              ? sugestao.doses[i]
              : null;
          buffer.writeln('<tr>');
          buffer.writeln(
            '<td><select class="cc-select" name="item_insumo_$i" required>',
          );
          buffer.writeln(
            '<option value="">${_esc(item.produtoOutro != null ? 'Escolha (veio: ${item.produtoOutro})' : 'Escolha')}</option>',
          );
          for (final ins in dados.insumos) {
            final sel = ins.id == item.insumoId ? ' selected' : '';
            buffer.writeln(
              '<option value="${ins.id}"$sel>${_esc(ins.nome)}</option>',
            );
          }
          buffer.writeln('</select></td>');
          buffer.writeln(
            '<td><input class="cc-input cc-num" type="text" name="item_qtd_$i" '
            'value="${_esc(formatarCompacto(item.quantidade))}" required></td>',
          );
          buffer.writeln('<td><select class="cc-select" name="item_un_$i">');
          for (final u in unidadesDeQuantidade) {
            final sel = u == item.unidade ? ' selected' : '';
            buffer.writeln('<option value="$u"$sel>$u</option>');
          }
          buffer.writeln('</select></td>');
          buffer.writeln(
            '<td class="cc-num"><strong>${dose?.dosePorHa != null ? '${formatarNumero(dose!.dosePorHa!, 3)} ${dose.unidade}' : 'marque os talhões'}</strong></td>',
          );
          buffer.writeln(
            '<td><input class="cc-input cc-num" type="text" name="item_prevista_$i" placeholder="igual à aplicada"></td>',
          );
          buffer.writeln('</tr>');
        }
        buffer.writeln('</tbody></table></div>');
      }

      final taxaValor = sugestao?.taxaSugeridaLPorHa != null
          ? formatarNumero(sugestao!.taxaSugeridaLPorHa!, 1)
          : '';
      buffer.writeln('<div class="cc-decision-grid">');
      buffer.writeln('<div class="cc-decision-box">');
      if (usaInsumo || l.itens.isNotEmpty) {
        buffer.writeln(
          '<div class="cc-field">'
          '<label class="cds--label" for="taxa_$id">Calda por hectare (L/ha)</label>'
          '<input id="taxa_$id" class="cc-input cc-num" type="text" name="taxa" value="${_esc(taxaValor)}" placeholder="Ex.: 120" required>'
          '</div>',
        );
        buffer.writeln(
          '<label class="cc-check-card">'
          '<input type="checkbox" name="confirmado" value="sim">'
          '<span>Conferi: os valores estão certos mesmo se o sistema achar fora do comum</span>'
          '</label>',
        );
        buffer.writeln(
          '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Aprovar Lançamento</button>',
        );
      } else {
        buffer.writeln(
          '<p class="cc-subtext" style="margin:0 0 0.75rem;">'
          'Serviço sem produto: não precisa de calda nem baixa de estoque.</p>',
        );
        buffer.writeln(
          '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Aprovar serviço</button>',
        );
      }
      buffer.writeln('</div>');
      buffer.writeln('</form>');

      buffer.writeln(
        '<form method="post" action="/acao/recusar-campo" class="cc-decision-box cc-decision-box--danger">',
      );
      buffer.writeln('<input type="hidden" name="lancamento_id" value="$id">');
      buffer.writeln(
        '<div class="cc-field">'
        '<label class="cds--label" for="motivo_$id">Motivo para recusar</label>'
        '<input id="motivo_$id" class="cc-input" type="text" name="motivo" maxlength="255" placeholder="Explique para o trabalhador ver no celular" required>'
        '</div>',
      );
      final motivosChips = usaInsumo
          ? const [
              ('Quantidade errada, confira', 'Quantidade errada'),
              ('Talhão errado', 'Talhão errado'),
              ('Lançamento repetido', 'Lançamento repetido'),
              ('Faltou informar produto', 'Faltou informar produto'),
            ]
          : const [
              ('Quantidade errada', 'Quantidade errada'),
              ('Talhão errado', 'Talhão errado'),
              ('Faltou alguém', 'Faltou alguém'),
              ('Lançamento repetido', 'Lançamento repetido'),
            ];
      buffer.writeln(
        '<div class="cc-chip-list cc-motivos-rapidos" role="group" aria-label="Motivos rápidos para recusar">',
      );
      for (final chip in motivosChips) {
        buffer.writeln(
          '<button type="button" class="cc-chip-btn" '
          'data-motivo-rapido="${_esc(chip.$1)}" '
          'data-alvo-motivo="motivo_$id">${_esc(chip.$2)}</button>',
        );
      }
      buffer.writeln('</div>');
      buffer.writeln(
        '<button type="submit" class="cds--btn cds--btn--danger cc-btn">Recusar Lançamento</button>',
      );
      buffer.writeln('</form></div>');
      for (var i = 0; i < l.pessoas.length; i++) {
        final p = l.pessoas[i];
        if (p.pessoaId == null &&
            p.nomeOutro != null &&
            p.nomeOutro!.trim().isNotEmpty) {
          buffer.writeln(
            '<form id="cad-rapido-pessoa-$id-$i" method="post" action="/acao/equipe/nova-pessoa" hidden>'
            '<input type="hidden" name="nome" value="${_esc(p.nomeOutro!.trim())}">'
            '<input type="hidden" name="vinculo" value="diarista">'
            '<input type="hidden" name="voltar" value="aprovacoes">'
            '</form>',
          );
        }
      }
    }

    buffer.writeln('</article>');
  }

  buffer.writeln('</div>');
}

void _renderizarAbaCadastros(StringBuffer buffer, DadosTelaPainel dados) {
  final areaTotal = dados.talhoes.fold<double>(0, (s, t) => s + t.hectares);

  buffer.writeln('<div class="cc-stack">');

  // KPI tiles com contagens atuais (incluindo trabalhadores do celular)
  buffer.writeln(
    '<section class="cc-kpi-grid" aria-label="Contagens cadastradas">',
  );
  _escreverKpiTile(
    buffer,
    cor: 'purple',
    rotulo: 'Áreas',
    valor: '${dados.areas.length}',
    detalhe: 'Setores da fazenda',
  );
  _escreverKpiTile(
    buffer,
    cor: 'teal',
    rotulo: 'Talhões',
    valor: '${dados.talhoes.length}',
    detalhe: '${formatarNumero(areaTotal)} ha cadastrados',
  );
  _escreverKpiTile(
    buffer,
    cor: 'cyan',
    rotulo: 'Produtos (Insumos)',
    valor: '${dados.insumos.length}',
    detalhe: 'Defensivos e fertilizantes',
  );
  _escreverKpiTile(
    buffer,
    cor: 'green',
    rotulo: 'Equipamentos',
    valor: '${dados.aplicadores.length}',
    detalhe: 'Aplicadores disponíveis',
  );
  _escreverKpiTile(
    buffer,
    cor: 'yellow',
    rotulo: 'Operações',
    valor: '${dados.operacoes.length}',
    detalhe: 'Tipos de serviço',
  );
  _escreverKpiTile(
    buffer,
    cor: 'purple',
    rotulo: 'Trabalhadores (Celular)',
    valor: '${dados.trabalhadoresCampo.length}',
    detalhe: 'Entram por PIN em /campo/',
  );
  buffer.writeln('</section>');

  buffer.writeln('''
  <div class="cds--inline-notification cds--inline-notification--low-contrast cds--inline-notification--info cc-notification-full" role="status">
    <div class="cds--inline-notification__details">
      $iconeCarbonInfo
      <div class="cds--inline-notification__text-wrapper">
        <div class="cds--inline-notification__title">Sincronizado com o aplicativo do trabalhador</div>
        <div class="cds--inline-notification__subtitle">
          Tudo o que for cadastrado abaixo (áreas, talhões, produtos, equipamentos, operações e trabalhadores) passa a aparecer no celular em <a href="/campo/" target="_blank" rel="noopener">/campo/</a>.
        </div>
      </div>
    </div>
  </div>
''');

  if (dados.alertasPinCampo.isNotEmpty) {
    String descrever(UsuarioCampo u) {
      final segredo = u.administrador ? 'a senha' : 'o PIN';
      return Autenticacao.travado(u)
          ? '${u.nome} (travado por errar $segredo)'
          : '${u.nome} (${u.bloqueios} bloqueios seguidos por errar $segredo)';
    }

    final trabalhadores = [
      for (final u in dados.alertasPinCampo)
        if (!u.administrador) descrever(u),
    ];
    final administradores = [
      for (final u in dados.alertasPinCampo)
        if (u.administrador) descrever(u),
    ];
    final partes = <String>[
      if (trabalhadores.isNotEmpty)
        '${_esc(trabalhadores.join(', '))}. Dê um PIN novo em "Trocar PIN / '
            'Desbloquear trabalhador", no quadro 6 abaixo, para liberar o acesso.',
      // A troca de senha de administrador não fica no painel (que não tem
      // login): só no terminal do servidor do celular.
      if (administradores.isNotEmpty)
        '${_esc(administradores.join(', '))}. A senha de administrador se '
            'troca no terminal: <code>dart run bin/campo.dart --mysql --usuarios</code>.',
    ];
    _escreverNotificacaoCarbon(
      buffer,
      variante: 'error',
      icone: iconeCarbonErro,
      titulo: 'Atenção ao acesso no celular',
      subtituloHtml: partes.join(' '),
      isAlert: true,
    );
  }

  buffer.writeln('<div class="cc-grid-2">');

  // 1. Nova Área
  buffer.writeln('''
  <section class="cc-tile">
    <h2 class="cc-section-title">1. Nova Área</h2>
    <form method="post" action="/acao/cadastro-area">
      <div class="cc-field">
        <label class="cds--label" for="c_area_nome">Nome da área</label>
        <input id="c_area_nome" class="cc-input" type="text" name="nome" placeholder="Ex.: Sede" required>
      </div>
      <button type="submit" class="cds--btn cds--btn--primary cc-btn">Cadastrar Área</button>
    </form>
''');
  if (dados.areas.isNotEmpty) {
    buffer.writeln('<ul class="cc-cad-list">');
    for (final a in dados.areas) {
      buffer.writeln('<li class="cc-cad-item">${_esc(a.nome)}</li>');
    }
    buffer.writeln('</ul>');
  }
  buffer.writeln('</section>');

  // 2. Novo Talhão
  buffer.writeln(
    '<section class="cc-tile"><h2 class="cc-section-title">2. Novo Talhão (por área)</h2>',
  );
  if (dados.areas.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Cadastre uma área primeiro para vincular o talhão.</p>',
    );
  } else {
    buffer.writeln('<form method="post" action="/acao/cadastro-talhao">');
    buffer.writeln(
      '<div class="cc-field">'
      '<label class="cds--label" for="c_tal_area">Área</label>'
      '<select id="c_tal_area" class="cc-select" name="area_id">',
    );
    for (final a in dados.areas) {
      buffer.writeln('<option value="${a.id}">${_esc(a.nome)}</option>');
    }
    buffer.writeln('</select></div>');
    buffer.writeln(
      '<div class="cc-field">'
      '<label class="cds--label" for="c_tal_nome">Nome do talhão</label>'
      '<input id="c_tal_nome" class="cc-input" type="text" name="nome" placeholder="Ex.: Chico1" required>'
      '</div>',
    );
    buffer.writeln(
      '<div class="cc-field">'
      '<label class="cds--label" for="c_tal_ha">Tamanho em hectares</label>'
      '<input id="c_tal_ha" class="cc-input" type="text" name="hectares" placeholder="Ex.: 2,8" required>'
      '</div>',
    );
    buffer.writeln(
      '<div class="cc-field">'
      '<label class="cds--label" for="c_tal_plantas">Quantas plantas (pés, opcional)</label>'
      '<input id="c_tal_plantas" class="cc-input cc-num" type="text" name="plantas" inputmode="numeric" placeholder="Ex.: 8.400">'
      '</div>',
    );
    buffer.writeln(
      '<div class="cc-field">'
      '<label class="cc-check-card">'
      '<input type="checkbox" name="confirmado" value="sim">'
      '<span>Conferi: o tamanho está certo mesmo se for fora do comum</span>'
      '</label>'
      '</div>',
    );
    buffer.writeln(
      '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Cadastrar Talhão</button></form>',
    );
    if (dados.talhoes.isNotEmpty) {
      buffer.writeln('<ul class="cc-cad-list">');
      for (final t in dados.talhoes) {
        final plantasTexto = t.plantas != null
            ? ' · ${formatarNumeroBr(t.plantas!, maximoCasas: 0)} plantas'
            : '';
        buffer.writeln(
          '<li class="cc-cad-item">${_esc(t.area.nome)} / ${_esc(t.nome)} — ${formatarNumero(t.hectares)} ha$plantasTexto</li>',
        );
      }
      buffer.writeln('</ul>');
    }
  }
  buffer.writeln('</section>');

  // 3. Novo Produto (Insumo)
  buffer.writeln('''
  <section class="cc-tile">
    <h2 class="cc-section-title">3. Novo Produto (Insumo)</h2>
    <form method="post" action="/acao/cadastro-insumo">
      <div class="cc-field">
        <label class="cds--label" for="c_ins_nome">Nome</label>
        <input id="c_ins_nome" class="cc-input" type="text" name="nome" placeholder="Ex.: Orkestra SC" required>
      </div>
      <div class="cc-field">
        <label class="cds--label" for="c_ins_tipo">Tipo</label>
        <input id="c_ins_tipo" class="cc-input" type="text" name="tipo" list="tipos_insumo_painel" placeholder="Ex.: Fungicida" required>
        <datalist id="tipos_insumo_painel">
          <option value="Fungicida"></option>
          <option value="Herbicida"></option>
          <option value="Inseticida"></option>
          <option value="Fertilizante"></option>
          <option value="Adjuvante"></option>
          <option value="Biológico"></option>
        </datalist>
      </div>
      <div class="cc-field">
        <label class="cds--label" for="c_ins_marca">Marca (opcional)</label>
        <input id="c_ins_marca" class="cc-input" type="text" name="marca" placeholder="Ex.: BASF">
      </div>
      <button type="submit" class="cds--btn cds--btn--primary cc-btn">Cadastrar Produto</button>
    </form>
''');
  if (dados.insumos.isNotEmpty) {
    buffer.writeln('<ul class="cc-cad-list">');
    for (final ins in dados.insumos) {
      buffer.writeln(
        '<li class="cc-cad-item">${_esc(descreverInsumo(ins))}</li>',
      );
    }
    buffer.writeln('</ul>');
  }
  buffer.writeln('</section>');

  // 4. Novo Equipamento
  buffer.writeln('''
  <section class="cc-tile">
    <h2 class="cc-section-title">4. Novo Equipamento</h2>
    <form method="post" action="/acao/cadastro-aplicador">
      <div class="cc-field">
        <label class="cds--label" for="c_ap_tipo">Tipo</label>
        <select id="c_ap_tipo" class="cc-select" name="tipo">
          <option value="trator">Trator</option>
          <option value="drone">Drone</option>
          <option value="bomba costal">Bomba costal</option>
        </select>
      </div>
      <div class="cc-field">
        <label class="cds--label" for="c_ap_mod">Modelo / Identificação (opcional)</label>
        <input id="c_ap_mod" class="cc-input" type="text" name="modelo" placeholder="Ex.: DJI T40">
      </div>
      <div class="cc-field">
        <label class="cds--label" for="c_ap_l">Capacidade em litros por viagem (opcional)</label>
        <input id="c_ap_l" class="cc-input" type="text" name="litros" placeholder="Ex.: 70">
      </div>
      <div class="cc-field">
        <label class="cds--label" for="c_ap_kg">Capacidade em kg por viagem (opcional)</label>
        <input id="c_ap_kg" class="cc-input" type="text" name="kg" placeholder="Ex.: 70">
      </div>
      <button type="submit" class="cds--btn cds--btn--primary cc-btn">Cadastrar Equipamento</button>
    </form>
''');
  if (dados.aplicadores.isNotEmpty) {
    buffer.writeln('<ul class="cc-cad-list">');
    for (final ap in dados.aplicadores) {
      buffer.writeln(
        '<li class="cc-cad-item">${_esc(ap.descreverCapacidade())}</li>',
      );
    }
    buffer.writeln('</ul>');
  }
  buffer.writeln('</section>');

  // 5. Novo Trabalho (Operação / Tipo de serviço)
  buffer.writeln(
    '<section class="cc-tile" id="sec-cad-operacoes">'
    '<h2 class="cc-section-title">5. Novo Trabalho (Tipo de serviço)</h2>'
    '<p class="cc-subtext" style="margin:0 0 0.75rem;">Aviso: serviço que usa produto exige equipamento obrigatório.</p>'
    '<form method="post" action="/acao/cadastro-operacao" id="form-cadastro-operacao">'
    '<input type="hidden" name="tem_perfil" value="1">'
    '<div class="cc-field">'
    '<label class="cds--label" for="c_op_desc">Descrição</label>'
    '<input id="c_op_desc" class="cc-input" type="text" name="descricao" placeholder="Ex.: Desbrota" required>'
    '</div>'
    '<div class="cc-field">'
    '<label class="cds--label" for="c_op_categoria">Categoria</label>'
    '<select id="c_op_categoria" class="cc-select" name="categoria">',
  );
  for (final cat in categoriasDeServico) {
    final sel = cat == 'Aplicação' ? ' selected' : '';
    buffer.writeln('<option value="${_esc(cat)}"$sel>${_esc(cat)}</option>');
  }
  buffer.writeln(
    '</select></div>'
    '<div class="cc-field">'
    '<label class="cc-check-card">'
    '<input id="c_op_usa_insumo" type="checkbox" name="usa_insumo" value="sim" checked>'
    '<span>Usa produto (insumo)?</span>'
    '</label>'
    '</div>'
    '<div class="cc-field">'
    '<label class="cds--label" for="c_op_equipamento">Equipamento</label>'
    '<select id="c_op_equipamento" class="cc-select" name="equipamento">'
    '<option value="obrigatorio">Obrigatório</option>'
    '<option value="opcional">Opcional</option>'
    '<option value="nao">Não usa</option>'
    '</select>'
    '<p id="c_op_aviso_equip" class="cc-alert-explain" role="alert" style="margin-top:0.5rem;" hidden>'
    'Serviço que usa produto exige equipamento obrigatório.'
    '</p>'
    '</div>'
    '<div class="cc-field">'
    '<label class="cds--label" for="c_op_unidade">Medida da produção (opcional)</label>'
    '<select id="c_op_unidade" class="cc-select" name="unidade_producao">'
    '<option value="">Não conta produção</option>',
  );
  for (final u in unidadesDeProducao) {
    buffer.writeln('<option value="${_esc(u)}">${_esc(u)}</option>');
  }
  buffer.writeln(
    '</select></div>'
    '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Cadastrar Operação</button>'
    '</form>',
  );
  if (dados.operacoes.isNotEmpty) {
    buffer.writeln('<div class="cc-table-scroll" style="margin-top:1rem;">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--compact">'
      '<thead><tr>'
      '<th>Serviço</th>'
      '<th>Perfil</th>'
      '<th>Situação</th>'
      '<th class="cc-no-print">Ação</th>'
      '</tr></thead><tbody>',
    );
    for (final op in dados.operacoes) {
      final produtoTxt = op.usaInsumo ? 'Usa produto' : 'Sem produto';
      final equipTxt = 'Equip.: ${rotuloEquipamento(op.equipamento)}';
      final prodTxt = op.unidadeProducao == null
          ? 'Sem contagem'
          : 'Medida: ${op.unidadeProducao}';
      final statusTag = op.ativo
          ? _tagCarbon('green', 'Ativo')
          : _tagCarbon('cool-gray', 'Desativado');
      final rotuloAcao = op.ativo ? 'Desativar' : 'Reativar';
      final classeBtn = op.ativo
          ? 'cds--btn--danger--tertiary'
          : 'cds--btn--tertiary';
      buffer.writeln(
        '<tr>'
        '<td><strong>${_esc(op.descricao)}</strong>'
        '<div class="cc-subtext">${_esc(op.categoria)}</div></td>'
        '<td class="cc-subtext">${_esc(produtoTxt)} · ${_esc(equipTxt)} · ${_esc(prodTxt)}</td>'
        '<td>$statusTag</td>'
        '<td class="cc-no-print">'
        '<form method="post" action="/acao/alternar-operacao" style="margin:0">'
        '<input type="hidden" name="operacao_id" value="${op.id}">'
        '<button type="submit" class="cds--btn $classeBtn cc-btn-sm" '
        'aria-label="$rotuloAcao ${_esc(op.descricao)}">$rotuloAcao</button>'
        '</form></td>'
        '</tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }
  buffer.writeln('</section>');

  // 6. Novo Trabalhador (Celular)
  buffer.writeln('''
  <section class="cc-tile" id="sec-trabalhadores-campo">
    <h2 class="cc-section-title">6. Novo Trabalhador (Celular)</h2>
    <p class="cc-subtext" style="margin:0 0 0.75rem;">Para desativar quem saiu da fazenda, use a aba <a href="/?aba=equipe">Equipe</a>.</p>
    <form method="post" action="/acao/cadastro-trabalhador">
      <div class="cc-field">
        <label class="cds--label" for="c_trab_nome">Nome do trabalhador</label>
        <input id="c_trab_nome" class="cc-input" type="text" name="nome" maxlength="80" placeholder="Ex.: João da Roça" required>
      </div>
      <div class="cc-field">
        <label class="cds--label" for="c_trab_pin">PIN de acesso no celular (6 números)</label>
        <input id="c_trab_pin" class="cc-input cc-mono" type="text" name="pin" inputmode="numeric" minlength="6" maxlength="6" pattern="[0-9]{6}" autocomplete="off" required>
      </div>
      <button type="submit" class="cds--btn cds--btn--primary cc-btn">Cadastrar Trabalhador</button>
    </form>
''');
  if (dados.trabalhadoresCampo.isNotEmpty) {
    buffer.writeln('<ul class="cc-cad-list">');
    for (final u in dados.trabalhadoresCampo) {
      buffer.writeln('<li class="cc-cad-item">${_esc(u.nome)}</li>');
    }
    buffer.writeln('</ul>');
    buffer.writeln('''
    <form method="post" action="/acao/trocar-pin-trabalhador" style="margin-top:1rem;padding-top:1rem;border-top:1px solid var(--cds-border-subtle-01,#e0e0e0);">
      <h3 class="cc-section-title" style="font-size:1.0625rem;">Trocar PIN / Desbloquear trabalhador</h3>
      <p class="cc-subtext" style="margin:0 0 0.75rem;">Esqueceu o PIN ou ficou travado? Dê um PIN novo (desbloqueia e desconecta os celulares dele).</p>
      <div class="cc-field">
        <label class="cds--label" for="trocar_pin_trab">Trabalhador</label>
        <select id="trocar_pin_trab" class="cc-select" name="usuario_id" required>
''');
    for (final u in dados.trabalhadoresCampo) {
      buffer.writeln('<option value="${u.id}">${_esc(u.nome)}</option>');
    }
    buffer.writeln('''
        </select>
      </div>
      <div class="cc-field">
        <label class="cds--label" for="trocar_pin_novo_painel">PIN novo (6 números)</label>
        <input id="trocar_pin_novo_painel" class="cc-input cc-mono" type="text" name="pin" inputmode="numeric" minlength="6" maxlength="6" pattern="[0-9]{6}" autocomplete="off" required>
      </div>
      <button type="submit" class="cds--btn cds--btn--secondary cc-btn">Trocar PIN</button>
    </form>
''');
  }
  buffer.writeln('</section>');

  buffer.writeln('</div>');
  buffer.writeln('</div>');
}

void _renderizarAbaAjuda(StringBuffer buffer, DadosTelaPainel dados) {
  final tagClasse = dados.ajudaAtiva
      ? 'cds--tag--green'
      : 'cds--tag--warm-gray';
  final tagTexto = dados.ajudaAtiva
      ? 'IA DeepSeek ativa (perfil administrador)'
      : 'Só perguntas rápidas (falta DEEPSEEK_API_KEY no .env)';

  buffer.writeln('<div class="cc-help-grid">');
  buffer.writeln(
    '<section class="cc-tile" aria-labelledby="titulo-faq-admin">',
  );
  buffer.writeln(
    '<div class="cc-help-head">'
    '<h2 id="titulo-faq-admin" class="cc-section-title">Perguntas rápidas</h2>'
    '<span class="cds--tag cds--tag--sm $tagClasse"><span class="cds--tag__label">${_esc(tagTexto)}</span></span>'
    '</div>',
  );
  buffer.writeln('<div class="cc-help-faq">');
  for (final item in PerfilAjuda.administrador.faqOffline) {
    buffer.writeln(
      '<details class="cc-help-faq__item">'
      '<summary class="cc-help-faq__q">${_esc(item.pergunta)}</summary>'
      '<p class="cc-help-faq__a">${_esc(item.resposta)}</p>'
      '</details>',
    );
  }
  buffer.writeln('</div>');
  buffer.writeln('</section>');

  buffer.writeln(
    '<section class="cc-tile cc-no-print" aria-labelledby="titulo-chat-admin">',
  );
  buffer.writeln(
    '<h2 id="titulo-chat-admin" class="cc-section-title">'
    'Perguntar ao ajudante do administrador</h2>',
  );
  buffer.writeln(
    '<p class="cc-section-subtitle">'
    'Usa somente o manual do administrador (separado do manual do celular do '
    'trabalhador). Nunca envie senhas, PINs reais, salários ou CPFs.</p>',
  );
  buffer.writeln(
    '<div id="painel-ajuda-conversa" class="cc-help-chat" aria-live="polite"></div>',
  );
  buffer.writeln('''
    <form id="form-painel-ajuda" class="cc-help-form">
      <div class="cc-field">
        <label class="cds--label" for="painel-ajuda-pergunta">Sua dúvida</label>
        <textarea id="painel-ajuda-pergunta" class="cc-input" maxlength="500" rows="3" placeholder="Ex.: Como libero um trabalhador travado por PIN errado?"></textarea>
      </div>
      <div class="cc-help-actions">
        <button type="submit" id="painel-ajuda-enviar" class="cds--btn cds--btn--primary cc-btn">Perguntar</button>
        <button type="button" id="painel-ajuda-limpar" class="cds--btn cds--btn--secondary cc-btn">Limpar conversa</button>
      </div>
    </form>
  ''');
  buffer.writeln('</section>');
  buffer.writeln('</div>');
}
