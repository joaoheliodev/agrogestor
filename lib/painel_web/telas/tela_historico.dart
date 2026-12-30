import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/logica/normalizacao_dose.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show formatarNumeroBr;
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';

/// Quantas aplicações cabem em cada página do Histórico.
const aplicacoesPorPagina = 40;

/// **Histórico** (`/?aba=historico`): as aplicações da safra escolhida, uma
/// por linha, da mais nova para a mais antiga.
void renderizarAbaHistorico(StringBuffer buffer, DadosTelaPainel dados) {
  final hist = dados.historico!;
  buffer.writeln('<div class="cc-stack">');
  if (dados.filtroAplicacaoId != null) {
    buffer.writeln(
      '<p>Mostrando só a aplicação #${dados.filtroAplicacaoId}. '
      '<a href="/?aba=historico">Ver todas da safra</a></p>',
    );
  } else {
    _filtros(buffer, dados);
  }

  final todas = hist.aplicacoes;
  final totalPaginas = (todas.length / aplicacoesPorPagina).ceil();
  final pagina = dados.pagina.clamp(1, totalPaginas < 1 ? 1 : totalPaginas);
  final apps = todas
      .skip((pagina - 1) * aplicacoesPorPagina)
      .take(aplicacoesPorPagina);
  if (todas.isEmpty) {
    escreverVazio(
      buffer,
      titulo: 'Nenhuma aplicação nesta escolha',
      textoHtml: 'Escolha outra safra ou tire um dos filtros.',
    );
  } else {
    final total = todas.length;
    buffer.writeln(
      '''
<section aria-label="Aplicações">
  <p class="cc-antes">${formatarNumeroBr(total)} ${plural(total, 'aplicação', 'aplicações')}.</p>
  <div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas">
    <thead><tr><th>Dia</th><th>Serviço</th><th>Talhões</th><th>Produto e dose</th>
    <th class="cc-no-print"><span class="cc-so-leitor">Corrigir</span></th></tr></thead><tbody>''',
    );
    for (final item in apps) {
      _linha(buffer, item, dados);
    }
    buffer.writeln('</tbody></table></div>');
    escreverPaginas(
      buffer,
      pagina: pagina,
      totalPaginas: totalPaginas,
      link: (p) => linkDaAba(
        'historico',
        parametros: {...dados.filtrosDoHistorico, 'pagina': '$p'},
      ),
    );
    buffer.writeln('</section>');
  }
  _alteracoes(buffer, dados);
  buffer.writeln('</div>');
}

void _filtros(StringBuffer buffer, DadosTelaPainel dados) {
  buffer.writeln('''
<form method="get" action="/" class="cc-filtros cc-no-print">
  <input type="hidden" name="aba" value="historico">
  ${campoSafra(dados, id: 'h_safra')}
  <div class="cc-field">
    <label class="cc-label" for="h_talhao">Talhão</label>
    <select id="h_talhao" class="cc-select" name="talhao_id">
      <option value="">Todos</option>''');
  escreverOpcoes(
    buffer,
    dados.talhoes,
    valor: (t) => t.id,
    texto: (t) => '${t.nome} (${t.area.nome})',
    escolhida: dados.filtroTalhaoId,
  );
  buffer.writeln('''
    </select>
  </div>
  <div class="cc-field">
    <label class="cc-label" for="h_insumo">Produto</label>
    <select id="h_insumo" class="cc-select" name="insumo_id">
      <option value="">Todos</option>''');
  escreverOpcoes(
    buffer,
    dados.insumos,
    valor: (i) => i.id,
    texto: (i) => i.nome,
    escolhida: dados.filtroInsumoId,
  );
  buffer.writeln('''
    </select>
  </div>
  <label class="cc-check-card">
    <input type="checkbox" name="alertas" value="1"${dados.filtroApenasAlertas ? ' checked' : ''}>
    <span>Só com alerta</span>
  </label>
  <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
</form>''');
}

void _linha(
  StringBuffer buffer,
  ItemHistoricoAplicacao item,
  DadosTelaPainel dados,
) {
  final app = item.aplicacao;
  final avisos = <String>[
    ...avisosDeReaplicacao(
      chuva: item.chuva,
      limiteChuvaHoras: dados.parametros.limiteChuvaHoras,
      motivo: app.motivoReaplicacao,
    ),
    if (item.temSobredose)
      'Dose acima do pedido (tolerância de '
          '${formatarCompacto(dados.parametros.toleranciaSobredosePercentual)}%).',
  ];
  buffer.writeln(
    '<tr id="app-${app.id}">'
    '<td class="cc-tabular">${formatarData(app.data)}<small>#${app.id}</small></td>'
    '<td><strong>${esc(app.operacao.descricao)}</strong>'
    '${[for (final e in descreverEquipamentos(app)) '<small>${esc(e)}</small>'].join()}'
    '${app.observacao == null ? '' : '<small>${esc(app.observacao)}</small>'}</td>'
    '<td>${esc(app.talhoes.map((t) => t.nome).join(', '))}'
    '<small>${formatarNumero(app.areaTotalHa)} ha</small></td>'
    '<td>',
  );
  for (final ins in app.insumos) {
    _dose(buffer, app, ins.insumo.id, ins.insumo.nome, (
      pedida: ins.dosePrevista,
      aplicada: ins.doseRealizada,
      unidade: ins.unidade.texto,
    ));
  }
  if (descreverCalda(app) case final calda?) {
    buffer.writeln(
      '<p>Calda: <span class="cc-tabular">${esc(calda)}</span></p>',
    );
  }
  if (avisos.isNotEmpty) {
    buffer.writeln('<ul class="cc-alertas">');
    for (final aviso in avisos) {
      buffer.writeln('<li>${esc(aviso)}</li>');
    }
    buffer.writeln('</ul>');
  }
  buffer.writeln(
    '</td><td class="cc-no-print"><a href="${linkDaAba('correcoes', parametros: {'tipo': 'aplicacao', 'acao': 'corrigir', 'id': '${app.id}'})}" '
    'aria-label="Corrigir a aplicação ${app.id}">Corrigir</a></td></tr>',
  );
}

void _dose(
  StringBuffer buffer,
  Aplicacao app,
  int? insumoId,
  String produto,
  ({double pedida, double? aplicada, String unidade}) dose,
) {
  final u = esc(dose.unidade);
  final pedida = escreverDose(dose.pedida);
  final aplicada = dose.aplicada;
  if (aplicada != null) {
    final texto = mesmaDose(dose.pedida, aplicada)
        ? '$pedida $u, como pedido'
        : '${escreverDose(aplicada)} $u (pedido $pedida)';
    buffer.writeln(
      '<p><strong>${esc(produto)}</strong>: <span class="cc-tabular">$texto</span></p>',
    );
    return;
  }
  final campo = 'dose-${app.id}-$insumoId';
  buffer.writeln('''
<p><strong>${esc(produto)}</strong>: pedido $pedida $u ${etiqueta('Falta a dose aplicada', Tom.pendente)}</p>
<form method="post" action="/acao/informar-dose" class="cc-inline-baixa cc-no-print">
  <input type="hidden" name="aplicacao_id" value="${app.id}">
  <input type="hidden" name="insumo_id" value="$insumoId">
  <label for="$campo">Aplicado ($u)</label>
  <input id="$campo" class="cc-input" type="text" inputmode="decimal" name="dose_realizada" required>
  <button type="submit" class="cc-btn cc-btn--secundario cc-btn-sm">Anotar dose</button>
</form>''');
}

/// As mudanças feitas no sistema, com quem fez.
void _alteracoes(StringBuffer buffer, DadosTelaPainel dados) {
  final todas = dados.historico!.auditoria;
  final antigas = dados.mudancasAntesDe != null;
  if (todas.isEmpty && !antigas) {
    return;
  }
  String link(int? antesDe) => linkDaAba(
    'historico',
    parametros: {
      ...dados.filtrosDoHistorico,
      'mudancas_antes': antesDe?.toString(),
    },
    ancora: 'mudancas',
  );
  final mostradas = todas.take(mudancasPorVez);
  buffer.writeln(
    '''
<details class="cc-abrir" id="mudancas"${antigas ? ' open' : ''}>
  <summary>${antigas ? 'Alterações mais antigas' : 'Últimas alterações registradas no sistema'}</summary>
  <div><div class="cc-table-scroll"><table class="cc-tabela">
    <thead><tr><th>Dia</th><th>O que aconteceu</th><th>Registro</th><th>Quem</th></tr></thead><tbody>''',
  );
  for (final ev in mostradas) {
    final acao = switch (ev.acao) {
      'CADASTRO' => 'Novo registro',
      'LANCAMENTO' => 'Lançamento',
      'ALTERACAO' || 'ALTERAÇÃO' => 'Correção',
      'EXCLUSAO' || 'EXCLUSÃO' => 'Exclusão',
      'ENTRADA' => 'Entrada no galpão',
      'BAIXA_CHEQUE' => 'Cheque caiu',
      'IMPORTACAO' => 'Arquivo trazido',
      'COPIA' => 'Cópia dos dados',
      _ => 'Mudança',
    };
    buffer.writeln(
      '<tr><td class="cc-tabular">${formatarData(ev.dataHora)}</td>'
      '<td>${esc(acao)}</td><td>${esc(ev.resumo)}</td><td>${esc(ev.origem)}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
  final caminhos = [
    if (antigas) '<a href="${link(null)}">Voltar para as últimas</a>',
    if (todas.length > mudancasPorVez)
      '<a href="${link(mostradas.last.id)}">Ver as mais antigas</a>',
  ];
  if (caminhos.isNotEmpty) {
    buffer.writeln(
      '<p class="cc-row-actions cc-abaixo cc-no-print">${caminhos.join()}</p>',
    );
  }
  buffer.writeln('</div></details>');
}
