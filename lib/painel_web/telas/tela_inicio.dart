import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/pendencias.dart';
import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/para_resolver.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_copia.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_guardado.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';

/// Uma anotação do celular esperando aprovação, em poucas palavras.
typedef PendenteInicio = ({
  int id,
  DateTime data,
  String trabalho,
  String talhoes,
  String autor,
});

/// Dados da tela **Início** (`/?aba=inicio`).
class DadosTelaInicio {
  /// Quantas anotações do celular esperam aprovação.
  final int pendentesCampo;

  /// As que esperam há mais tempo (poucas; a lista toda fica em Aprovações).
  final List<PendenteInicio> pendentes;

  /// Produtos em falta ou com estoque baixo.
  final List<ItemEstoqueInsumo> paraRepor;

  /// As últimas aplicações, da mais nova para a mais antiga.
  final List<ItemHistoricoAplicacao> ultimas;

  final List<ItemAndamentoTalhao> servicosSemana;

  /// Só quando já passou da hora de guardar outra cópia dos dados.
  final DadosTelaCopia? copiaAtrasada;

  /// O que falta resolver nos gastos.
  final PendenciasDosGastos gastos;

  /// Só no computador do escritório com MySQL, quando ficou algo guardado lá.
  final ResumoGuardado? guardado;

  const DadosTelaInicio({
    required this.pendentesCampo,
    required this.pendentes,
    required this.paraRepor,
    required this.ultimas,
    this.servicosSemana = const [],
    this.copiaAtrasada,
    this.gastos = const PendenciasDosGastos(),
    this.guardado,
  });
}

/// O que pede atenção hoje: o que veio do celular, os gastos por resolver, o
/// que falta no galpão, o serviço da semana e as últimas aplicações.
void renderizarAbaInicio(StringBuffer buffer, DadosTelaInicio tela) {
  final guardado = tela.guardado;
  if (guardado != null && guardado.temAlgo) {
    buffer.writeln('<div class="cc-avisos">');
    escreverAvisoGuardadoInicio(buffer, guardado);
    buffer.writeln('</div>');
  }
  buffer.writeln('<div class="cc-grid-2 cc-grid-inicio">');
  buffer.writeln('<div class="cc-stack">');
  _pendentes(buffer, tela);
  _gastos(buffer, tela.gastos);
  _servicosDaSemana(buffer, tela);
  buffer.writeln('</div>');
  buffer.writeln('<div class="cc-stack">');
  _paraRepor(buffer, tela);
  _ultimasAplicacoes(buffer, tela);
  if (tela.copiaAtrasada != null) {
    escreverLembreteDaCopia(buffer, tela.copiaAtrasada!);
  }
  buffer.writeln('</div>');
  buffer.writeln('</div>');
}

void _abrirSecao(
  StringBuffer buffer, {
  required String id,
  required String titulo,
  required String link,
  required String textoDoLink,
}) {
  buffer.writeln('''
  <section aria-labelledby="$id">
    <div class="cc-table-header cc-table-header--linha">
      <h2 id="$id">${esc(titulo)}</h2>
      <a href="$link">$textoDoLink</a>
    </div>''');
}

void _pendentes(StringBuffer buffer, DadosTelaInicio tela) {
  final total = tela.pendentesCampo;
  if (total == 0) {
    buffer.writeln('''
  <section aria-labelledby="titulo-pendentes">
    <div class="cc-table-header"><h2 id="titulo-pendentes">Anotações do celular</h2></div>
    <p>Nenhuma esperando a sua conferência.</p>
  </section>''');
    return;
  }
  buffer.writeln('''
  <section aria-labelledby="titulo-pendentes">
    <div class="cc-table-header">
      <h2 id="titulo-pendentes">$total ${plural(total, 'anotação do celular para conferir', 'anotações do celular para conferir')}</h2>
      <p>Só entram no histórico e no estoque depois que você aprova.</p>
    </div>
    <ul class="cc-lista">''');
  for (final p in tela.pendentes) {
    buffer.writeln(
      '<li><a href="${linkDaAba('aprovacoes', ancora: 'lancamento-${p.id}')}">${esc(p.trabalho)}, ${esc(p.talhoes)}</a>'
      '<span class="cc-subtext">${formatarData(p.data)}, ${esc(p.autor)}</span></li>',
    );
  }
  buffer.writeln('''
    </ul>
    <p class="cc-actions-row"><a class="cc-btn cc-btn--principal" href="/?aba=aprovacoes">Conferir anotações</a></p>
  </section>''');
}

void _gastos(StringBuffer buffer, PendenciasDosGastos pendencias) {
  final total = pendencias.total;
  if (total == 0) {
    return;
  }
  _abrirSecao(
    buffer,
    id: 'titulo-gastos-inicio',
    titulo:
        '$total ${plural(total, 'coisa para resolver', 'coisas para resolver')} '
        'nos gastos',
    link: linkDosGastos('resolver'),
    textoDoLink: 'Resolver',
  );
  buffer.writeln('<p>${esc(resumoDasPendencias(pendencias))}.</p></section>');
}

void _servicosDaSemana(StringBuffer buffer, DadosTelaInicio tela) {
  _abrirSecao(
    buffer,
    id: 'titulo-servicos-inicio',
    titulo: 'Serviços desta semana',
    link: '/?aba=servicos',
    textoDoLink: 'Ver serviços',
  );
  if (tela.servicosSemana.isEmpty) {
    buffer.writeln('<p>Nenhum serviço aprovado de segunda até hoje.</p>');
  } else {
    buffer.writeln('<div class="cc-table-scroll"><table class="cc-tabela">');
    buffer.writeln(
      '<thead><tr><th>Talhão</th><th>Serviço</th><th>Feito</th></tr></thead><tbody>',
    );
    for (final item in tela.servicosSemana) {
      buffer.writeln(
        '<tr><td><strong>${esc(item.talhao.nome)}</strong>'
        '<small>${esc(item.talhao.area.nome)}</small></td>'
        '<td>${esc(item.operacao.descricao)}</td>'
        '<td class="cc-progress-cell">${andamentoHtml(item)}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }
  buffer.writeln('</section>');
}

void _paraRepor(StringBuffer buffer, DadosTelaInicio tela) {
  _abrirSecao(
    buffer,
    id: 'titulo-estoque-inicio',
    titulo: 'Para repor no galpão',
    link: '/?aba=estoque',
    textoDoLink: 'Ver estoque',
  );
  if (tela.paraRepor.isEmpty) {
    buffer.writeln('<p>Nenhum produto em falta ou acabando.</p>');
  } else {
    buffer.writeln('<div class="cc-table-scroll"><table class="cc-tabela">');
    buffer.writeln(
      '<thead><tr><th>Produto</th><th class="cc-num">Saldo</th>'
      '<th class="cc-num">Comprar</th></tr></thead><tbody>',
    );
    for (final item in tela.paraRepor.take(8)) {
      final medida = item.medida.isEmpty ? '' : ' ${esc(item.medida)}';
      final falta = item.situacao == SituacaoEstoque.faltaRepor;
      buffer.writeln(
        '<tr><td><strong>${esc(item.insumo.nome)}</strong>'
        '<small>${esc(item.insumo.tipo)}</small></td>'
        '<td class="cc-num${falta ? ' cc-ruim' : ''}">${formatarNumeroBr(item.saldoAtual)}$medida</td>'
        '<td class="cc-num">${item.sugestaoReposicao > 0 ? '${formatarNumeroBr(item.sugestaoReposicao)}$medida' : ''}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
    if (tela.paraRepor.length > 8) {
      buffer.writeln(
        '<p class="cc-subtext cc-abaixo">Mais ${tela.paraRepor.length - 8} na tela Estoque.</p>',
      );
    }
  }
  buffer.writeln('</section>');
}

void _ultimasAplicacoes(StringBuffer buffer, DadosTelaInicio tela) {
  _abrirSecao(
    buffer,
    id: 'titulo-ultimas-inicio',
    titulo: 'Últimas aplicações',
    link: '/?aba=historico',
    textoDoLink: 'Ver histórico',
  );
  if (tela.ultimas.isEmpty) {
    buffer.writeln('<p>Nenhuma aplicação lançada ainda.</p>');
  } else {
    buffer.writeln('<ul class="cc-lista">');
    for (final item in tela.ultimas) {
      final app = item.aplicacao;
      final aviso = item.precisaReaplicar
          ? ' ${etiqueta('Reaplicar', Tom.erro)}'
          : item.temSobredose
          ? ' ${etiqueta('Dose acima do pedido', Tom.erro)}'
          : item.temDosePendente
          ? ' ${etiqueta('Falta a dose aplicada', Tom.pendente)}'
          : '';
      buffer.writeln(
        '<li><span><a href="${linkDaAplicacao(app.id)}">${esc(app.operacao.descricao)}</a>, '
        '${esc(nomesResumidos(app.talhoes.map((t) => t.nome)))}$aviso</span>'
        '<span class="cc-subtext">${formatarData(app.data)}</span></li>',
      );
    }
    buffer.writeln('</ul>');
  }
  buffer.writeln('</section>');
}
