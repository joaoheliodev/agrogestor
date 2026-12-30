import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/aplicacao_insumo.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_correcoes.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// Dados já carregados para desenhar a tela **Correções**.
class DadosTelaCorrecoes {
  /// O tipo de registro da lista aberta (ou do registro escolhido).
  final TipoRegistroCorrecao tipo;

  /// Os registros desse tipo; as aplicações vêm por página, da mais nova
  /// para a mais antiga.
  final PaginaCorrecoes lista;

  /// O registro escolhido para corrigir, ou null para mostrar a lista.
  final Entidade? registro;

  /// Pediram para corrigir um registro que não existe (mais).
  final bool naoAchou;
  final PreviaCorrecao? previa;
  final String? previaToken;
  final ConferenciaExclusao? conferenciaExclusao;
  final double limiteChuvaHoras;

  const DadosTelaCorrecoes({
    required this.tipo,
    required this.limiteChuvaHoras,
    this.lista = const PaginaCorrecoes.vazia(),
    this.registro,
    this.naoAchou = false,
    this.previa,
    this.previaToken,
    this.conferenciaExclusao,
  });
}

/// Corrigir com "antes e depois", e excluir só o que não está em uso.
void renderizarAbaCorrecoes(StringBuffer buffer, DadosTelaCorrecoes tela) {
  final previa = tela.previa;
  if (previa != null && tela.previaToken != null) {
    _previa(buffer, previa, tela.previaToken!);
    return;
  }
  final exclusao = tela.conferenciaExclusao;
  if (exclusao != null) {
    _exclusao(buffer, exclusao);
    return;
  }
  final registro = tela.registro;
  if (registro != null) {
    _formulario(buffer, tela, registro);
    return;
  }
  if (tela.naoAchou) {
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo: 'Esse registro não existe mais',
      detalheHtml: 'Escolha outro na lista.',
    );
  }
  _lista(buffer, tela);
}

String _linkDaLista(TipoRegistroCorrecao tipo, {int pagina = 1}) => linkDaAba(
  'correcoes',
  parametros: {'tipo': tipo.codigo, if (pagina > 1) 'pagina': '$pagina'},
);

void _lista(StringBuffer buffer, DadosTelaCorrecoes tela) {
  escreverAbas(
    buffer,
    rotulo: 'O que corrigir',
    abas: [
      for (final tipo in TipoRegistroCorrecao.naOrdemDaTela)
        (
          href: _linkDaLista(tipo),
          texto: tipo.plural,
          atual: tipo == tela.tipo,
        ),
    ],
  );
  final pagina = tela.lista;
  if (pagina.linhas.isEmpty) {
    escreverVazio(buffer, titulo: 'Nada para corrigir aqui ainda');
    return;
  }
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela" id="tabela_correcoes"><thead><tr>'
    '<th>${esc(tela.tipo.rotulo)}</th><th class="cc-no-print">'
    '<span class="cc-so-leitor">Corrigir ou excluir</span></th></tr></thead><tbody>',
  );
  for (final item in pagina.linhas) {
    String link(String acao) => linkDaAba(
      'correcoes',
      parametros: {'acao': acao, 'tipo': tela.tipo.codigo, 'id': '${item.id}'},
    );
    buffer.writeln(
      '<tr><td><strong>${esc(item.nome)}</strong>'
      '${item.apoio.isEmpty ? '' : '<small>${esc(item.apoio)}</small>'}</td>'
      '<td class="cc-no-print"><div class="cc-row-actions">'
      '<a href="${link('corrigir')}" aria-label="Corrigir ${esc(item.nome)}">Corrigir</a>'
      '<a href="${link('excluir')}" aria-label="Excluir ${esc(item.nome)}">Excluir</a>'
      '</div></td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
  escreverPaginas(
    buffer,
    pagina: pagina.pagina,
    totalPaginas: pagina.totalPaginas,
    link: (p) => _linkDaLista(tela.tipo, pagina: p),
  );
}

void _previa(StringBuffer buffer, PreviaCorrecao previa, String token) {
  buffer.writeln(
    '''
<section class="cc-ficha cc-ficha--media" aria-labelledby="titulo-previa">
  <h2 id="titulo-previa" class="cc-section-title">O que vai mudar</h2>
  <p class="cc-section-subtitle">${esc(primeiraMaiuscula(previa.titulo))}. Nada foi salvo ainda.</p>
  <div class="cc-table-scroll"><table class="cc-tabela">
    <thead><tr><th>Campo</th><th>Antes</th><th>Depois</th></tr></thead><tbody>''',
  );
  for (final m in previa.mudancas) {
    buffer.writeln(
      '<tr><td>${esc(primeiraMaiuscula(m.campo))}</td>'
      '<td>${esc(m.antes)}</td><td><strong>${esc(m.depois)}</strong></td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
  for (final aviso in previa.avisos) {
    escreverAviso(buffer, tom: Tom.pendente, titulo: aviso);
  }
  buffer.writeln('''
  <form method="post" action="/acao/correcoes/confirmar" class="cc-abaixo">
    <input type="hidden" name="token" value="${esc(token)}">
    ${previa.exigeConfirmacaoExtra ? '<label class="cc-check-card cc-conferi"><input type="checkbox" name="confirmado" value="sim" required><span>Conferi, pode salvar</span></label>' : ''}
    <div class="cc-actions-row">
      <button type="submit" class="cc-btn cc-btn--principal">Confirmar correção</button>
      <a class="cc-btn cc-btn--secundario" href="${_linkDaLista(previa.tipo)}">Não, voltar</a>
    </div>
  </form>
</section>''');
}

void _exclusao(StringBuffer buffer, ConferenciaExclusao conf) {
  final voltar = _linkDaLista(conf.tipo);
  final descricao = esc(primeiraMaiuscula(conf.descricao));
  if (!conf.podeExcluir) {
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo: 'Não dá para excluir agora',
      detalheHtml: '$descricao. ${esc(conf.bloqueio)}',
    );
    buffer.writeln(
      '<p class="cc-abaixo"><a class="cc-btn cc-btn--principal" href="$voltar">Voltar</a></p>',
    );
    return;
  }
  buffer.writeln('''
<section class="cc-ficha cc-ficha--media" aria-labelledby="titulo-exclusao">
  <h2 id="titulo-exclusao" class="cc-section-title">Excluir de vez?</h2>
  <p class="cc-antes"><strong>$descricao</strong></p>
  ${conf.efeito == null ? '' : '<p class="cc-antes">${esc(conf.efeito)}</p>'}
  <p>Some para toda a equipe e não dá para desfazer.</p>
  <div class="cc-actions-row cc-abaixo">
    <a class="cc-btn cc-btn--secundario" href="$voltar">Não, voltar</a>
    <form method="post" action="/acao/correcoes/excluir">
      <input type="hidden" name="tipo" value="${conf.tipo.codigo}">
      <input type="hidden" name="id" value="${conf.id}">
      <button type="submit" class="cc-btn cc-btn--perigo">Excluir</button>
    </form>
  </div>
</section>''');
}

void _formulario(
  StringBuffer buffer,
  DadosTelaCorrecoes tela,
  Entidade registro,
) {
  final tipo = tela.tipo;
  buffer.writeln('''
<section class="cc-ficha cc-ficha--media" aria-labelledby="titulo-corrigir">
  <h2 id="titulo-corrigir" class="cc-section-title">Corrigir ${esc(tipo.rotulo.toLowerCase())}</h2>
  <form method="post" action="/acao/correcoes/previa" data-rascunho>
    <input type="hidden" name="tipo" value="${tipo.codigo}">
    <input type="hidden" name="id" value="${registro.id}">''');
  switch (registro) {
    case Area():
      buffer.writeln(_campo('cor_nome', 'nome', 'Nome da área', registro.nome));
    case Talhao():
      _camposDoTalhao(buffer, registro);
    case Insumo():
      buffer
        ..writeln(_campo('cor_nome', 'nome', 'Nome do produto', registro.nome))
        ..writeln(_campo('cor_tipo', 'tipo_insumo', 'Tipo', registro.tipo))
        ..writeln(
          _campo(
            'cor_marca',
            'marca',
            'Marca (opcional)',
            registro.marca,
            obrigatorio: false,
          ),
        );
    case Aplicador():
      _camposDoEquipamento(buffer, registro);
    case Operacao():
      _camposDoServico(buffer, registro);
    case Aplicacao():
      _camposDaAplicacao(buffer, registro, tela.limiteChuvaHoras);
  }
  buffer.writeln('''
    <div class="cc-actions-row">
      <button type="submit" class="cc-btn cc-btn--principal">Ver o que vai mudar</button>
      <a class="cc-btn cc-btn--secundario" href="${_linkDaLista(tipo)}">Cancelar</a>
    </div>
  </form>
</section>''');
}

String _campo(
  String id,
  String nome,
  String rotulo,
  String? valor, {
  bool obrigatorio = true,
  String tipo = 'text',
  String extra = '',
}) =>
    '<div class="cc-field"><label class="cc-label" for="$id">${esc(rotulo)}</label>'
    '<input id="$id" class="cc-input" type="$tipo" name="$nome" value="${esc(valor)}"'
    '${extra.isEmpty ? '' : ' $extra'}${obrigatorio ? ' required' : ''}></div>';

void _camposDoTalhao(StringBuffer buffer, Talhao t) {
  buffer.writeln('''
<p class="cc-antes">Fica na área ${esc(t.area.nome)}. A área não muda por aqui.</p>
${_campo('cor_nome', 'nome', 'Nome do talhão', t.nome)}
<div class="cc-form-grid">
${_campo('cor_ha', 'hectares', 'Tamanho em hectares', formatarCompacto(t.hectares), extra: 'inputmode="decimal"')}
${_campo('cor_plantas', 'plantas', 'Quantas plantas (pés, opcional)', t.plantas == null ? '' : formatarNumeroBr(t.plantas!, maximoCasas: 0), obrigatorio: false, extra: 'inputmode="numeric" placeholder="Ex.: 8.400"')}
</div>''');
}

void _camposDoEquipamento(StringBuffer buffer, Aplicador a) {
  String numero(double? v) => v == null ? '' : formatarCompacto(v);
  buffer.writeln('''
<p class="cc-antes">Tipo: ${esc(a.tipo)}. Para trocar de tipo, exclua e cadastre outro.</p>
${_campo('cor_modelo', 'modelo', 'Modelo (opcional)', a.modelo, obrigatorio: false)}
<div class="cc-form-grid">
${_campo('cor_l', 'litros', 'Litros por viagem (opcional)', numero(a.capacidadeMaximaL), obrigatorio: false, extra: 'inputmode="decimal"')}
${_campo('cor_kg', 'kg', 'Quilos por viagem (opcional)', numero(a.capacidadeMaximaKg), obrigatorio: false, extra: 'inputmode="decimal"')}
</div>''');
}

void _campoDeEscolha(
  StringBuffer buffer,
  String id,
  String nome,
  String rotulo,
  void Function() opcoes,
) {
  buffer.writeln(
    '<div class="cc-field"><label class="cc-label" for="$id">$rotulo</label>'
    '<select id="$id" class="cc-select" name="$nome">',
  );
  opcoes();
  buffer.writeln('</select></div>');
}

void _camposDoServico(StringBuffer buffer, Operacao o) {
  buffer.writeln('''
<input type="hidden" name="tem_perfil" value="1">
${_campo('cor_desc', 'descricao', 'Nome do serviço', o.descricao)}''');
  _campoDeEscolha(buffer, 'cor_categoria', 'categoria', 'Categoria', () {
    escreverOpcoes(
      buffer,
      categoriasDeServico,
      valor: (c) => c,
      texto: (c) => c,
      escolhida: o.categoria,
    );
  });
  buffer.writeln(
    '''
<label class="cc-check-card">
  <input type="checkbox" name="usa_insumo" value="sim"${o.usaInsumo ? ' checked' : ''}>
  <span>Usa produto do galpão</span>
</label>
<p class="cc-ajuda-campo cc-antes">Quem usa produto precisa de equipamento.</p>''',
  );
  _campoDeEscolha(buffer, 'cor_equipamento', 'equipamento', 'Equipamento', () {
    escreverOpcoes(
      buffer,
      UsoEquipamento.values,
      valor: (e) => e.codigo,
      texto: rotuloEquipamento,
      escolhida: o.equipamento.codigo,
    );
  });
  _campoDeEscolha(
    buffer,
    'cor_unidade_producao',
    'unidade_producao',
    'O que se conta (opcional)',
    () {
      buffer.writeln('<option value="">Não conta produção</option>');
      escreverOpcoes(
        buffer,
        unidadesDeProducao,
        valor: (u) => u,
        texto: (u) => u,
        escolhida: o.unidadeProducao,
      );
    },
  );
}

void _camposDaAplicacao(
  StringBuffer buffer,
  Aplicacao a,
  double limiteChuvaHoras,
) {
  final dividida = a.equipamentos.isNotEmpty;
  buffer.writeln(
    '''
<p class="cc-antes">${esc(primeiraMaiuscula(descreverAplicacao(a)))}</p>
<p class="cc-ajuda-campo cc-antes">Talhão, produto, equipamento${dividida ? ', a calda de cada um' : ''}, serviço e dose prevista não mudam por aqui: para isso, exclua e registre outra.</p>
<div class="cc-form-grid">
${_campo('cor_data', 'data', 'Dia da aplicação', dataIso(a.data), tipo: 'date')}
${_campo('cor_chuva', 'horas_chuva', 'Horas até chover (opcional)', a.horasAteChuva == null ? '' : formatarCompacto(a.horasAteChuva!), obrigatorio: false, extra: 'inputmode="decimal"')}
</div>
<p class="cc-ajuda-campo cc-antes">Chuva antes de ${esc(formatarCompacto(limiteChuvaHoras))} h manda reaplicar.</p>''',
  );
  _campoDeEscolha(
    buffer,
    'cor_motivo',
    'motivo',
    'Motivo de reaplicação (opcional)',
    () {
      buffer.writeln('<option value="">Nenhum</option>');
      escreverOpcoes(
        buffer,
        MotivoReaplicacao.values,
        valor: (m) => m.codigo,
        texto: (m) => m.texto,
        escolhida: a.motivoReaplicacao?.codigo,
      );
    },
  );
  buffer.writeln(
    _campo(
      'cor_obs',
      'observacao',
      'Observação (opcional)',
      a.observacao,
      obrigatorio: false,
      extra: 'maxlength="255"',
    ),
  );
  if (!dividida &&
      (a.caldaTotalL != null ||
          a.insumos.any((i) => i.unidade == UnidadeDose.litrosPorHectare))) {
    buffer.writeln(
      '${_campo('cor_calda', 'calda_total', 'Total de calda, água mais produto (L)', a.caldaTotalL == null ? '' : formatarNumeroBr(a.caldaTotalL!), obrigatorio: false, extra: 'inputmode="decimal" placeholder="Em branco se ninguém sabe"')}'
      '<p class="cc-ajuda-campo cc-antes">Mudar a calda não muda a dose do produto.</p>',
    );
  }
  for (final item in a.insumos) {
    final id = item.insumo.id!;
    final medidas = item.unidade == UnidadeDose.litrosPorHectare
        ? const ['L/ha', 'mL/ha']
        : const ['kg/ha', 'g/ha'];
    final dose = item.doseRealizada;
    buffer.writeln(
      '<div class="cc-form-grid">'
      '${_campo('cor_dose_$id', 'dose_$id', 'Dose aplicada de ${item.insumo.nome}', dose == null ? '' : formatarCompacto(dose, AplicacaoInsumo.casasNoBanco), obrigatorio: false, extra: 'inputmode="decimal" placeholder="Vazio não muda"')}',
    );
    _campoDeEscolha(buffer, 'cor_un_$id', 'unidade_$id', 'Medida', () {
      escreverOpcoes(buffer, medidas, valor: (u) => u, texto: (u) => u);
    });
    buffer.writeln('</div>');
  }
}
