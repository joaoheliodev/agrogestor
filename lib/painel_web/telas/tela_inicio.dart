import 'dart:convert';

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';

const _htmlEsc = HtmlEscape();
String _esc(Object? valor) => _htmlEsc.convert(valor?.toString() ?? '');

String _dataBr(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/'
    '${d.month.toString().padLeft(2, '0')}/'
    '${d.year}';

/// Dados exibidos na página inicial **Hoje na Fazenda** (`/?aba=inicio`).
class DadosTelaInicio {
  final int pendentesCampo;
  final ResumoEstoque estoque;
  final HistoricoFazenda historico;
  final List<ItemAndamentoTalhao> servicosSemana;

  const DadosTelaInicio({
    required this.pendentesCampo,
    required this.estoque,
    required this.historico,
    this.servicosSemana = const [],
  });
}

/// Renderiza a página inicial **Hoje na Fazenda** nesta ordem:
/// 1. Pendentes para aprovar;
/// 2. Estoque baixo (usando o critério já existente em [SituacaoEstoque]);
/// 3. Últimas aplicações (5);
/// 4. Serviços da semana por talhão;
/// 5. Atalhos.
void renderizarAbaInicio(StringBuffer buffer, DadosTelaInicio tela) {
  final pendentes = tela.pendentesCampo;
  final itensBaixos = [
    for (final item in tela.estoque.itens)
      if (item.situacao == SituacaoEstoque.faltaRepor ||
          item.situacao == SituacaoEstoque.estoqueBaixo)
        item,
  ];
  final aplicacoesOrdenadas = [...tela.historico.aplicacoes]
    ..sort((a, b) {
      final porData = b.aplicacao.data.compareTo(a.aplicacao.data);
      if (porData != 0) return porData;
      return (b.aplicacao.id ?? 0).compareTo(a.aplicacao.id ?? 0);
    });
  final ultimas = aplicacoesOrdenadas.take(5).toList();

  buffer.writeln('<div class="cc-stack">');

  // 1. Pendentes para aprovar (placa de talhão em destaque no topo)
  final temPendentes = pendentes > 0;
  final textoPendentes = temPendentes
      ? (pendentes == 1
            ? '1 lançamento esperando conferência'
            : '$pendentes lançamentos esperando conferência')
      : 'Nenhum lançamento esperando conferência';
  final seloPendentes = temPendentes
      ? '<span class="cc-estado cc-estado--pendente">Pendente</span>'
      : '<span class="cc-estado cc-estado--aprovado">Em dia</span>';
  buffer.writeln('''
  <section class="cc-placa-talhao" aria-labelledby="titulo-pendentes-inicio">
    <div class="cc-placa-talhao__cabecalho">
      <div>
        <p class="cc-placa-talhao__etiqueta">1. Pendentes para aprovar</p>
        <h2 id="titulo-pendentes-inicio" class="cc-placa-talhao__titulo">${_esc(textoPendentes)}</h2>
        <p class="cc-placa-talhao__local">Confira o que veio do celular antes de lançar no estoque.</p>
      </div>
      $seloPendentes
    </div>
    <div class="cc-placa-talhao__acoes">
      <a class="cds--btn cc-btn cc-btn-placa" href="/?aba=aprovacoes">Conferir pendentes</a>
    </div>
  </section>
''');

  // 2. Estoque baixo
  buffer.writeln(
    '<section class="cds--data-table-container cc-table-card" aria-labelledby="titulo-estoque-inicio">',
  );
  buffer.writeln(
    '<div class="cc-table-header cc-table-header--linha">'
    '<div>'
    '<h2 id="titulo-estoque-inicio">2. Estoque baixo</h2>'
    '<p>Produtos marcados como "Falta repor" ou "Estoque baixo" no galpão.</p>'
    '</div>'
    '<a class="cds--btn cds--btn--tertiary cc-btn-sm cc-btn-nowrap" href="/?aba=estoque">Conferir estoque</a>'
    '</div>',
  );
  if (itensBaixos.isEmpty) {
    buffer.writeln(
      '<div class="cc-empty-state">'
      '<p class="cc-empty-state__title">Nenhum produto com estoque baixo</p>'
      '<p class="cc-empty-state__desc">Os produtos com entrada registrada estão com saldo suficiente.</p>'
      '</div>',
    );
  } else {
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra">',
    );
    buffer.writeln(
      '<thead><tr>'
      '<th>Produto</th>'
      '<th>Situação</th>'
      '<th class="cc-num">Saldo atual</th>'
      '<th class="cc-num">Sugestão repor</th>'
      '</tr></thead><tbody>',
    );
    for (final item in itensBaixos) {
      final classeEstado = item.situacao == SituacaoEstoque.faltaRepor
          ? 'cc-estado--erro'
          : 'cc-estado--pendente';
      final medida = item.medida.isEmpty ? '' : ' ${_esc(item.medida)}';
      buffer.writeln(
        '<tr>'
        '<td><strong>${_esc(item.insumo.nome)}</strong>'
        '<div class="cc-subtext">${_esc(item.insumo.tipo)}</div></td>'
        '<td><span class="cc-estado $classeEstado">${_esc(item.situacao.texto)}</span></td>'
        '<td class="cc-num">${_esc(formatarCompacto(item.saldoAtual, 2))}$medida</td>'
        '<td class="cc-num">${_esc(formatarCompacto(item.sugestaoReposicao, 2))}$medida</td>'
        '</tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }
  buffer.writeln('</section>');

  // 3. Últimas aplicações (5)
  buffer.writeln(
    '<section class="cds--data-table-container cc-table-card" aria-labelledby="titulo-ultimas-inicio">',
  );
  buffer.writeln(
    '<div class="cc-table-header cc-table-header--linha">'
    '<div>'
    '<h2 id="titulo-ultimas-inicio">3. Últimas aplicações</h2>'
    '<p>As 5 aplicações mais recentes registradas na fazenda.</p>'
    '</div>'
    '<a class="cds--btn cds--btn--tertiary cc-btn-sm cc-btn-nowrap" href="/?aba=historico">Ver histórico</a>'
    '</div>',
  );
  if (ultimas.isEmpty) {
    buffer.writeln(
      '<div class="cc-empty-state">'
      '<p class="cc-empty-state__title">Nenhuma aplicação registrada ainda</p>'
      '<p class="cc-empty-state__desc">Aprove um lançamento do celular ou use "Nova aplicação".</p>'
      '</div>',
    );
  } else {
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra">',
    );
    buffer.writeln(
      '<thead><tr>'
      '<th>Dia</th>'
      '<th>Trabalho</th>'
      '<th>Talhões</th>'
      '<th class="cc-num">Área (ha)</th>'
      '<th>Situação</th>'
      '</tr></thead><tbody>',
    );
    for (final item in ultimas) {
      final app = item.aplicacao;
      final talhoes = app.talhoes.map((t) => t.nome).join(', ');
      final (
        classeEstado,
        rotuloEstado,
      ) = (item.precisaReaplicar || item.temSobredose)
          ? ('cc-estado--erro', 'Atenção')
          : item.temDosePendente
          ? ('cc-estado--pendente', 'Falta dose')
          : ('cc-estado--aprovado', 'OK');
      buffer.writeln(
        '<tr>'
        '<td class="cc-tabular">${_esc(_dataBr(app.data))}</td>'
        '<td><strong>${_esc(app.operacao.descricao)}</strong></td>'
        '<td>${_esc(talhoes)}</td>'
        '<td class="cc-num">${_esc(formatarCompacto(app.areaTotalHa, 2))}</td>'
        '<td><span class="cc-estado $classeEstado">$rotuloEstado</span></td>'
        '</tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }
  buffer.writeln('</section>');

  // 4. Serviços da semana por talhão
  buffer.writeln(
    '<section id="sec-inicio-servicos" class="cds--data-table-container cc-table-card" '
    'aria-labelledby="titulo-servicos-inicio">',
  );
  buffer.writeln(
    '<div class="cc-table-header cc-table-header--linha">'
    '<div>'
    '<h2 id="titulo-servicos-inicio">4. Serviços da semana por talhão</h2>'
    '<p>O que já foi aprovado nesta semana (segunda a domingo) em cada talhão.</p>'
    '</div>'
    '<a class="cds--btn cds--btn--tertiary cc-btn-sm cc-btn-nowrap" href="/?aba=servicos">Ver serviços</a>'
    '</div>',
  );
  if (tela.servicosSemana.isEmpty) {
    buffer.writeln(
      '<div class="cc-empty-state">'
      '<p class="cc-empty-state__title">Nenhum serviço aprovado nesta semana</p>'
      '<p class="cc-empty-state__desc">Aprove os lançamentos do celular ou consulte outro período na aba Serviços.</p>'
      '</div>',
    );
  } else {
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--lg cds--data-table--zebra">',
    );
    buffer.writeln(
      '<thead><tr>'
      '<th>Talhão</th>'
      '<th>Serviço</th>'
      '<th class="cc-num">Total na semana</th>'
      '<th>Andamento</th>'
      '</tr></thead><tbody>',
    );
    for (final item in tela.servicosSemana) {
      final un = item.unidade;
      final feitoTexto = un == null
          ? '—'
          : (item.feito == 0 && !item.mostrarBarra
                ? '—'
                : '${formatarNumeroBr(item.feito)} $un');
      String andamentoHtml = '<span class="cc-subtext">—</span>';
      if (item.mostrarBarra && item.percentual != null) {
        final pctInt = item.percentual!.round();
        final largura = item.percentual!.clamp(0.0, 100.0).toStringAsFixed(1);
        final rotulo =
            '${formatarNumeroBr(item.feito)} de ${formatarNumeroBr(item.plantas!, maximoCasas: 0)} $un, $pctInt%';
        andamentoHtml =
            '<div class="cc-progress">'
            '<div class="cc-progress__track" role="progressbar" '
            'aria-valuenow="$pctInt" aria-valuemin="0" aria-valuemax="100" '
            'aria-label="${_esc(rotulo)}">'
            '<div class="cc-progress__fill" style="width:$largura%"></div>'
            '</div>'
            '<span class="cc-progress__text cc-tabular">${_esc(rotulo)}</span>'
            '</div>';
      }
      buffer.writeln(
        '<tr>'
        '<td><strong>${_esc(item.talhao.area.nome)} / ${_esc(item.talhao.nome)}</strong></td>'
        '<td>${_esc(item.operacao.descricao)}</td>'
        '<td class="cc-num">${_esc(feitoTexto)}</td>'
        '<td class="cc-progress-cell">$andamentoHtml</td>'
        '</tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }
  buffer.writeln('</section>');

  // 5. Atalhos
  buffer.writeln(
    '<section class="cc-tile" aria-labelledby="titulo-atalhos-inicio">'
    '<h2 id="titulo-atalhos-inicio" class="cc-section-title">5. Atalhos</h2>'
    '<p class="cc-section-subtitle">Ações mais usadas no dia a dia da fazenda.</p>'
    '<div class="cc-atalhos-grid">'
    '<a class="cds--btn cds--btn--primary cc-btn" href="/?aba=aplicar">Nova aplicação</a>'
    '<a class="cds--btn cds--btn--secondary cc-btn" href="/?aba=servicos">Serviços</a>'
    '<a class="cds--btn cds--btn--secondary cc-btn" href="/?aba=despesas">Despesas</a>'
    '</div>'
    '</section>',
  );

  buffer.writeln('</div>');
}
