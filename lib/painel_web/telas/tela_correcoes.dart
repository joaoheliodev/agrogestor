import 'dart:convert';

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_correcoes.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/cabecalho_carbon.dart';

const _htmlEsc = HtmlEscape();
String _esc(Object? valor) => _htmlEsc.convert(valor?.toString() ?? '');

/// Dados já carregados para renderizar a aba **Correções**.
class DadosTelaCorrecoes {
  final ListasCorrecoes listas;
  final TipoRegistroCorrecao? acaoTipo;
  final int? acaoId;
  final String? acaoModo; // 'corrigir' | 'excluir'
  final PreviaCorrecao? previa;
  final String? previaToken;
  final ConferenciaExclusao? conferenciaExclusao;
  final double limiteChuvaHoras;

  const DadosTelaCorrecoes({
    required this.listas,
    required this.limiteChuvaHoras,
    this.acaoTipo,
    this.acaoId,
    this.acaoModo,
    this.previa,
    this.previaToken,
    this.conferenciaExclusao,
  });
}

/// Renderiza a aba **Correções** (corrigir com "antes e depois" e excluir com
/// conferência prévia de uso).
void renderizarAbaCorrecoes(StringBuffer buffer, DadosTelaCorrecoes tela) {
  // 1. Tela de confirmação "O que vai mudar".
  final previa = tela.previa;
  if (previa != null && tela.previaToken != null) {
    _renderPrevia(buffer, previa, tela.previaToken!);
    return;
  }

  // 2. Tela de exclusão (bloqueada se em uso; confirmação caso contrário).
  final conf = tela.conferenciaExclusao;
  if (conf != null) {
    _renderExclusao(buffer, conf);
    return;
  }

  // 3. Formulário de correção pré-preenchido para o registro escolhido.
  if (tela.acaoModo == 'corrigir' &&
      tela.acaoTipo != null &&
      tela.acaoId != null) {
    final achou = _renderFormularioCorrigir(
      buffer,
      tela.listas,
      tela.acaoTipo!,
      tela.acaoId!,
      tela.limiteChuvaHoras,
    );
    if (achou) {
      return;
    }
    buffer.writeln(
      '<p class="cc-subtext">Registro não encontrado. Escolha outro abaixo.</p>',
    );
  }

  // 4. Visão geral com as 6 listas.
  buffer.writeln(
    '<p class="cc-subtext" style="margin-bottom:1rem;">'
    'Escolha um registro para corrigir (nada é gravado antes de você ver o que '
    'vai mudar e confirmar) ou para excluir (só o que não está em uso pode ser '
    'excluído).</p>',
  );
  buffer.writeln('<div class="cc-two-col">');
  _renderLista(
    buffer,
    titulo: 'Áreas',
    tipo: TipoRegistroCorrecao.area,
    itens: [for (final a in tela.listas.areas) (id: a.id!, texto: a.nome)],
  );
  _renderLista(
    buffer,
    titulo: 'Talhões',
    tipo: TipoRegistroCorrecao.talhao,
    itens: [
      for (final t in tela.listas.talhoes)
        (
          id: t.id!,
          texto:
              '${descreverTalhao(t)}'
              '${t.plantas != null ? ' · ${formatarNumeroBr(t.plantas!, maximoCasas: 0)} plantas' : ''}',
        ),
    ],
  );
  _renderLista(
    buffer,
    titulo: 'Produtos (insumos)',
    tipo: TipoRegistroCorrecao.insumo,
    itens: [
      for (final i in tela.listas.insumos)
        (id: i.id!, texto: descreverInsumo(i)),
    ],
  );
  _renderLista(
    buffer,
    titulo: 'Equipamentos (aplicadores)',
    tipo: TipoRegistroCorrecao.aplicador,
    itens: [
      for (final a in tela.listas.aplicadores)
        (id: a.id!, texto: a.descreverCapacidade()),
    ],
  );
  _renderLista(
    buffer,
    titulo: 'Operações',
    tipo: TipoRegistroCorrecao.operacao,
    itens: [
      for (final o in tela.listas.operacoes) (id: o.id!, texto: o.descricao),
    ],
  );
  _renderLista(
    buffer,
    titulo: 'Aplicações registradas',
    tipo: TipoRegistroCorrecao.aplicacao,
    itens: [
      for (final a in tela.listas.aplicacoes)
        (id: a.id!, texto: '#${a.id} · ${descreverAplicacao(a)}'),
    ],
  );
  buffer.writeln('</div>');
}

void _renderLista(
  StringBuffer buffer, {
  required String titulo,
  required TipoRegistroCorrecao tipo,
  required List<({int id, String texto})> itens,
}) {
  buffer.writeln('<section class="cc-tile">');
  buffer.writeln('<h2 class="cc-section-title">${_esc(titulo)}</h2>');
  if (itens.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Nenhum registro ainda.</p></section>',
    );
    return;
  }
  buffer.writeln('<div class="cc-table-scroll">');
  buffer.writeln(
    '<table class="cds--data-table cds--data-table--compact">'
    '<thead><tr><th>Registro</th><th class="cc-no-print">Ações</th></tr></thead><tbody>',
  );
  for (final item in itens) {
    buffer.writeln(
      '<tr><td>${_esc(item.texto)}</td>'
      '<td class="cc-no-print"><div class="cc-row-actions">'
      '<a class="cds--btn cds--btn--tertiary cc-btn-sm" '
      'href="/?aba=correcoes&amp;acao=corrigir&amp;tipo=${tipo.codigo}&amp;id=${item.id}">Corrigir</a>'
      '<a class="cds--btn cds--btn--danger--tertiary cc-btn-sm" '
      'href="/?aba=correcoes&amp;acao=excluir&amp;tipo=${tipo.codigo}&amp;id=${item.id}">Excluir</a>'
      '</div></td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div></section>');
}

void _renderPrevia(StringBuffer buffer, PreviaCorrecao previa, String token) {
  buffer.writeln('<section class="cc-tile" style="max-width:48rem;">');
  buffer.writeln('<h2 class="cc-section-title">O que vai mudar</h2>');
  buffer.writeln(
    '<p class="cc-section-subtitle">Confira antes de confirmar a correção de '
    '<strong>${_esc(previa.titulo)}</strong>. Nada foi salvo ainda.</p>',
  );
  buffer.writeln('<div class="cc-table-scroll" style="margin-bottom:1rem;">');
  buffer.writeln(
    '<table class="cds--data-table cds--data-table--compact">'
    '<thead><tr><th>Campo</th><th>Antes</th><th>Depois</th></tr></thead><tbody>',
  );
  for (final m in previa.mudancas) {
    buffer.writeln(
      '<tr><td><strong>${_esc(m.campo)}</strong></td>'
      '<td>${_esc(m.antes)}</td>'
      '<td><strong>${_esc(m.depois)}</strong></td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
  if (previa.avisos.isNotEmpty) {
    buffer.writeln('<ul class="cc-alert-explain">');
    for (final a in previa.avisos) {
      buffer.writeln('<li>${_esc(a)}</li>');
    }
    buffer.writeln('</ul>');
  }
  buffer.writeln('<form method="post" action="/acao/correcoes/confirmar">');
  buffer.writeln('<input type="hidden" name="token" value="${_esc(token)}">');
  if (previa.exigeConfirmacaoExtra) {
    buffer.writeln(
      '<div class="cc-field"><label class="cc-check-item">'
      '<input type="checkbox" name="confirmado" value="sim" required> '
      '<span>Conferi, pode salvar</span></label></div>',
    );
  }
  buffer.writeln(
    '<div class="cc-help-actions">'
    '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Confirmar correção</button>'
    '<a class="cds--btn cds--btn--secondary cc-btn" href="/?aba=correcoes">Não, voltar</a>'
    '</div></form></section>',
  );
}

void _renderExclusao(StringBuffer buffer, ConferenciaExclusao conf) {
  buffer.writeln('<section class="cc-tile" style="max-width:44rem;">');
  if (!conf.podeExcluir) {
    buffer.writeln(
      '<div class="cds--inline-notification cds--inline-notification--warning" role="alert" style="margin-bottom:1rem;max-width:none;">'
      '<div class="cds--inline-notification__details">$iconeCarbonAlerta'
      '<div class="cds--inline-notification__text-wrapper">'
      '<p class="cds--inline-notification__title">Não dá para excluir agora</p>'
      '<p class="cds--inline-notification__subtitle">${_esc(conf.bloqueio)}</p>'
      '</div></div></div>',
    );
    buffer.writeln(
      '<p class="cc-subtext" style="margin-bottom:1rem;">Registro: <strong>${_esc(conf.descricao)}</strong>.</p>',
    );
    buffer.writeln(
      '<a class="cds--btn cds--btn--primary cc-btn" href="/?aba=correcoes">Voltar</a>',
    );
    buffer.writeln('</section>');
    return;
  }

  buffer.writeln('<h2 class="cc-section-title">Confirmar exclusão</h2>');
  buffer.writeln(
    '<p class="cc-section-subtitle">Vai excluir: <strong>${_esc(conf.descricao)}</strong>.</p>',
  );
  if (conf.efeito != null) {
    buffer.writeln(
      '<p class="cc-subtext" style="margin-bottom:0.75rem;">${_esc(conf.efeito)}</p>',
    );
  }
  if (conf.persistente) {
    buffer.writeln(
      '<p class="cc-alert-explain">Atenção: isto apaga do banco de dados, que toda a equipe usa.</p>',
    );
  }
  buffer.writeln(
    '<p class="cc-subtext" style="margin-bottom:1rem;"><strong>Excluir não pode ser desfeito.</strong></p>',
  );
  buffer.writeln('<div class="cc-help-actions">');
  buffer.writeln(
    '<a class="cds--btn cds--btn--primary cc-btn" href="/?aba=correcoes">Não, voltar</a>',
  );
  buffer.writeln(
    '<form method="post" action="/acao/correcoes/excluir">'
    '<input type="hidden" name="tipo" value="${conf.tipo.codigo}">'
    '<input type="hidden" name="id" value="${conf.id}">'
    '<button type="submit" class="cds--btn cds--btn--danger cc-btn">Excluir</button>'
    '</form>',
  );
  buffer.writeln('</div></section>');
}

bool _renderFormularioCorrigir(
  StringBuffer buffer,
  ListasCorrecoes listas,
  TipoRegistroCorrecao tipo,
  int id,
  double limiteChuvaHoras,
) {
  buffer.writeln('<section class="cc-tile" style="max-width:48rem;">');
  buffer.writeln(
    '<h2 class="cc-section-title">Corrigir ${_esc(tipo.rotulo)}</h2>',
  );
  buffer.writeln(
    '<p class="cc-section-subtitle">Ajuste o que precisa. No próximo passo você vê o "antes e depois" antes de salvar.</p>',
  );
  buffer.writeln('<form method="post" action="/acao/correcoes/previa">');
  buffer.writeln('<input type="hidden" name="tipo" value="${tipo.codigo}">');
  buffer.writeln('<input type="hidden" name="id" value="$id">');

  bool ok = false;
  switch (tipo) {
    case TipoRegistroCorrecao.area:
      final Area? a = listas.areas.where((x) => x.id == id).firstOrNull;
      if (a != null) {
        ok = true;
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_nome">Nome da área</label>'
          '<input id="cor_nome" class="cc-input" type="text" name="nome" value="${_esc(a.nome)}" required></div>',
        );
      }
    case TipoRegistroCorrecao.talhao:
      final Talhao? t = listas.talhoes.where((x) => x.id == id).firstOrNull;
      if (t != null) {
        ok = true;
        buffer.writeln(
          '<p class="cc-subtext" style="margin-bottom:0.75rem;">Área: <strong>${_esc(t.area.nome)}</strong> (a área não muda aqui).</p>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_nome">Nome do talhão</label>'
          '<input id="cor_nome" class="cc-input" type="text" name="nome" value="${_esc(t.nome)}" required></div>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_ha">Tamanho em hectares</label>'
          '<input id="cor_ha" class="cc-input cc-mono" type="text" name="hectares" inputmode="decimal" value="${_esc(formatarCompacto(t.hectares))}" required></div>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_plantas">Quantas plantas (pés, opcional)</label>'
          '<input id="cor_plantas" class="cc-input cc-num" type="text" name="plantas" inputmode="numeric" value="${_esc(t.plantas == null ? '' : formatarNumeroBr(t.plantas!, maximoCasas: 0))}" placeholder="Ex.: 8.400"></div>',
        );
      }
    case TipoRegistroCorrecao.insumo:
      final Insumo? i = listas.insumos.where((x) => x.id == id).firstOrNull;
      if (i != null) {
        ok = true;
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_nome">Nome do produto</label>'
          '<input id="cor_nome" class="cc-input" type="text" name="nome" value="${_esc(i.nome)}" required></div>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_tipo">Tipo</label>'
          '<input id="cor_tipo" class="cc-input" type="text" name="tipo_insumo" value="${_esc(i.tipo)}" required></div>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_marca">Marca (opcional)</label>'
          '<input id="cor_marca" class="cc-input" type="text" name="marca" value="${_esc(i.marca ?? '')}"></div>',
        );
      }
    case TipoRegistroCorrecao.aplicador:
      final Aplicador? a = listas.aplicadores
          .where((x) => x.id == id)
          .firstOrNull;
      if (a != null) {
        ok = true;
        buffer.writeln(
          '<p class="cc-subtext" style="margin-bottom:0.75rem;">Tipo: <strong>${_esc(a.tipo)}</strong> (para trocar de tipo, exclua e cadastre outro).</p>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_modelo">Modelo (opcional)</label>'
          '<input id="cor_modelo" class="cc-input" type="text" name="modelo" value="${_esc(a.modelo ?? '')}"></div>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_l">Capacidade por viagem (L, opcional)</label>'
          '<input id="cor_l" class="cc-input cc-mono" type="text" name="litros" inputmode="decimal" value="${_esc(a.capacidadeMaximaL == null ? '' : formatarCompacto(a.capacidadeMaximaL!))}"></div>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_kg">Capacidade por viagem (kg, opcional)</label>'
          '<input id="cor_kg" class="cc-input cc-mono" type="text" name="kg" inputmode="decimal" value="${_esc(a.capacidadeMaximaKg == null ? '' : formatarCompacto(a.capacidadeMaximaKg!))}"></div>',
        );
      }
    case TipoRegistroCorrecao.operacao:
      final Operacao? o = listas.operacoes.where((x) => x.id == id).firstOrNull;
      if (o != null) {
        ok = true;
        buffer.writeln('<input type="hidden" name="tem_perfil" value="1">');
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_desc">Descrição</label>'
          '<input id="cor_desc" class="cc-input" type="text" name="descricao" value="${_esc(o.descricao)}" required></div>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_categoria">Categoria</label>'
          '<select id="cor_categoria" class="cc-select" name="categoria">',
        );
        for (final cat in categoriasDeServico) {
          final sel = o.categoria == cat ? ' selected' : '';
          buffer.writeln(
            '<option value="${_esc(cat)}"$sel>${_esc(cat)}</option>',
          );
        }
        buffer.writeln('</select></div>');
        buffer.writeln(
          '<div class="cc-field">'
          '<label class="cc-check"><input type="checkbox" name="usa_insumo" value="sim"${o.usaInsumo ? ' checked' : ''}>'
          '<span>Usa produto / insumo (baixa estoque)</span></label>'
          '<p class="cc-subtext" style="margin:0.25rem 0 0;">Quando usa produto, equipamento é obrigatório.</p>'
          '</div>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_equipamento">Uso de equipamento</label>'
          '<select id="cor_equipamento" class="cc-select" name="equipamento">',
        );
        for (final eq in UsoEquipamento.values) {
          final sel = o.equipamento == eq ? ' selected' : '';
          buffer.writeln(
            '<option value="${_esc(eq.codigo)}"$sel>${_esc(rotuloEquipamento(eq))}</option>',
          );
        }
        buffer.writeln('</select></div>');
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_unidade_producao">Medida da produção (opcional)</label>'
          '<select id="cor_unidade_producao" class="cc-select" name="unidade_producao">'
          '<option value="">(não conta produção)</option>',
        );
        for (final un in unidadesDeProducao) {
          final sel = o.unidadeProducao == un ? ' selected' : '';
          buffer.writeln(
            '<option value="${_esc(un)}"$sel>${_esc(un)}</option>',
          );
        }
        buffer.writeln('</select></div>');
      }
    case TipoRegistroCorrecao.aplicacao:
      final Aplicacao? a = listas.aplicacoes
          .where((x) => x.id == id)
          .firstOrNull;
      if (a != null) {
        ok = true;
        final dataIsoStr =
            '${a.data.year.toString().padLeft(4, '0')}-'
            '${a.data.month.toString().padLeft(2, '0')}-'
            '${a.data.day.toString().padLeft(2, '0')}';
        buffer.writeln(
          '<p class="cc-subtext" style="margin-bottom:0.75rem;">'
          'Talhões, produtos, equipamento, operação e dose prevista não mudam aqui '
          '(para isso, exclua e registre outra). Se chover em menos de '
          '${_esc(formatarCompacto(limiteChuvaHoras))} h, o motivo fica como chuva.</p>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_data">Data da aplicação</label>'
          '<input id="cor_data" class="cc-input cc-mono" type="date" name="data" value="$dataIsoStr" required></div>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_obs">Observação (opcional)</label>'
          '<input id="cor_obs" class="cc-input" type="text" name="observacao" maxlength="255" value="${_esc(a.observacao ?? '')}"></div>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_chuva">Horas entre o fim e a chuva (opcional)</label>'
          '<input id="cor_chuva" class="cc-input cc-mono" type="text" name="horas_chuva" inputmode="decimal" value="${_esc(a.horasAteChuva == null ? '' : formatarCompacto(a.horasAteChuva!))}"></div>',
        );
        buffer.writeln(
          '<div class="cc-field"><label class="cds--label" for="cor_motivo">Motivo de reaplicação (opcional)</label>'
          '<select id="cor_motivo" class="cc-select" name="motivo"><option value="">(nenhum)</option>',
        );
        for (final m in MotivoReaplicacao.values) {
          final sel = a.motivoReaplicacao == m ? ' selected' : '';
          buffer.writeln(
            '<option value="${_esc(m.codigo)}"$sel>${_esc(m.texto)}</option>',
          );
        }
        buffer.writeln('</select></div>');
        for (final item in a.insumos) {
          final iid = item.insumo.id!;
          final base = item.unidade == UnidadeDose.litrosPorHectare
              ? ['L/ha', 'mL/ha']
              : ['kg/ha', 'g/ha'];
          final atual = item.doseRealizada == null
              ? ''
              : formatarCompacto(item.doseRealizada!);
          buffer.writeln(
            '<div class="cc-form-grid" style="margin-top:0.5rem;">'
            '<div class="cc-field"><label class="cds--label" for="cor_dose_$iid">Dose realizada: ${_esc(item.insumo.nome)}</label>'
            '<input id="cor_dose_$iid" class="cc-input cc-mono" type="text" name="dose_$iid" inputmode="decimal" value="${_esc(atual)}" placeholder="Deixe vazio para não mudar"></div>'
            '<div class="cc-field"><label class="cds--label" for="cor_un_$iid">Unidade</label>'
            '<select id="cor_un_$iid" class="cc-select" name="unidade_$iid">'
            '<option value="${base[0]}">${base[0]}</option>'
            '<option value="${base[1]}">${base[1]}</option>'
            '</select></div></div>',
          );
        }
      }
  }

  if (!ok) {
    buffer.writeln('</form></section>');
    return false;
  }

  buffer.writeln(
    '<div class="cc-help-actions">'
    '<button type="submit" class="cds--btn cds--btn--primary cc-btn">Ver o que vai mudar</button>'
    '<a class="cds--btn cds--btn--secondary cc-btn" href="/?aba=correcoes">Cancelar</a>'
    '</div></form></section>',
  );
  return true;
}
