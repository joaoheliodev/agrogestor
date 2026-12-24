import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

const _unidadesDaFicha = ['mL/ha', 'L/ha', 'L/1000L', 'g/ha', 'kg/ha'];

/// **Nova aplicação** (`/?aba=aplicar`): um formulário só, com a conta da
/// calda e do produto aparecendo ao lado enquanto se preenche.
void renderizarAbaAplicar(StringBuffer buffer, DadosTelaPainel dados) {
  final faltam = <({String nome, String ver})>[
    if (dados.talhoes.isEmpty) (nome: 'talhão', ver: 'talhoes'),
    if (dados.insumos.isEmpty) (nome: 'produto', ver: 'produtos'),
    if (dados.aplicadores.isEmpty) (nome: 'equipamento', ver: 'equipamentos'),
    if (dados.operacoes.isEmpty) (nome: 'serviço', ver: 'servicos'),
  ];
  if (faltam.isNotEmpty) {
    escreverVazio(
      buffer,
      titulo: 'Faltam cadastros para anotar uma aplicação',
      textoHtml:
          'Cadastre primeiro: ${[
            for (final f in faltam) '<a href="${linkDaAba('cadastros', parametros: {'ver': f.ver})}">${f.nome}</a>',
          ].join(', ')}.',
    );
    return;
  }

  final umEquipamento = dados.aplicadores.length == 1;
  buffer.writeln(
    '''
<form method="post" action="/acao/aplicar" class="cc-aplicar" data-rascunho>
  <div class="cc-ficha">
    <section class="cc-parte">
      <h2>Onde e com o quê</h2>
      <div class="cc-form-grid">
        <div class="cc-field">
          <label class="cc-label" for="data">Dia da aplicação</label>
          <input id="data" class="cc-input" type="date" name="data" value="${dataIso(hojeEmBrasilia())}" required>
        </div>
        <div class="cc-field">
          <label class="cc-label" for="operacao_id">Serviço</label>
          <select id="operacao_id" class="cc-select" name="operacao_id" required>''',
  );
  escreverOpcoes(
    buffer,
    dados.operacoes,
    valor: (o) => o.id,
    texto: (o) => o.descricao,
  );
  buffer.writeln('''
          </select>
        </div>
      </div>
      <fieldset class="cc-area-group">
        <legend class="cc-label">Equipamento (um ou mais)</legend>
        <div class="cc-check-grid">''');
  for (final ap in dados.aplicadores) {
    final litros = ap.capacidadeMaximaL == null
        ? ''
        : ' data-capacidade-l="${ap.capacidadeMaximaL}"';
    final quilos = ap.capacidadeMaximaKg == null
        ? ''
        : ' data-capacidade-kg="${ap.capacidadeMaximaKg}"';
    buffer.writeln(
      '<label class="cc-check-card">'
      '<input type="checkbox" name="aplicador_ids" value="${ap.id}"${umEquipamento ? ' checked' : ''}$litros$quilos>'
      '<span>${esc(ap.descreverCapacidade())}</span></label>',
    );
  }
  buffer.writeln('''
        </div>
      </fieldset>
      <div class="cc-field">
        <label class="cc-label" for="filtro_area_aplicar">Área da fazenda</label>
        <select id="filtro_area_aplicar" class="cc-select" data-filtra-talhoes>
          <option value="">Escolha a área</option>''');
  escreverOpcoes(buffer, dados.areas, valor: (a) => a.id, texto: (a) => a.nome);
  buffer.writeln(
    '''
        </select>
      </div>
      <p class="cc-label" id="rotulo_talhoes">Talhões que receberam a aplicação</p>''',
  );
  // A área contém os talhões: escolhe a área e só os talhões dela aparecem
  // (ui-shell.js). Sem JavaScript, todos aparecem agrupados por área.
  escreverTalhoesPorArea(
    buffer,
    dados.talhoes,
    marcados: const {},
    nomeCampo: 'talhao_ids',
    filtravel: true,
  );
  buffer.writeln(
    '''
      <p id="resumo_talhoes_aplicar" class="cc-selection-summary" hidden></p>
    </section>

    <section class="cc-parte">
      <h2>Produto e dose</h2>
      <div class="cc-form-grid">
        <div class="cc-field">
          <label class="cc-label" for="insumo_id">Produto</label>
          <select id="insumo_id" class="cc-select" name="insumo_id" required>''',
  );
  escreverOpcoes(
    buffer,
    dados.insumos,
    valor: (i) => i.id,
    texto: descreverInsumo,
  );
  buffer.writeln('''
          </select>
        </div>
        <div class="cc-field">
          <label class="cc-label" for="unidade">Medida da dose</label>
          <select id="unidade" class="cc-select" name="unidade" required>
            <option value="">Escolha a medida</option>''');
  escreverOpcoes(buffer, _unidadesDaFicha, valor: (u) => u, texto: (u) => u);
  buffer.writeln('''
          </select>
        </div>
      </div>
      <div class="cc-form-grid">
        <div class="cc-field">
          <label class="cc-label" for="dose_prevista">Dose que o agrônomo pediu</label>
          <input id="dose_prevista" class="cc-input" type="text" inputmode="decimal" name="dose_prevista" placeholder="Ex.: 300" required>
        </div>
        <div class="cc-field">
          <label class="cc-label" for="dose_realizada">Dose aplicada de verdade</label>
          <input id="dose_realizada" class="cc-input" type="text" inputmode="decimal" name="dose_realizada" placeholder="Em branco se ainda vai aplicar">
        </div>
        <div class="cc-field">
          <label class="cc-label" for="taxa">Calda por hectare (L)</label>
          <input id="taxa" class="cc-input" type="text" inputmode="decimal" name="taxa" value="10" placeholder="Ex.: 10" required>
        </div>
      </div>
    </section>

    <section class="cc-parte">
      <h2>Chuva e observação</h2>
      <div class="cc-form-grid">
        <div class="cc-field">
          <label class="cc-label" for="horas_chuva">Choveu quantas horas depois?</label>
          <input id="horas_chuva" class="cc-input" type="text" inputmode="decimal" name="horas_chuva" placeholder="Em branco se não choveu">
        </div>
        <div class="cc-field">
          <label class="cc-label" for="motivo">Vai precisar reaplicar?</label>
          <select id="motivo" class="cc-select" name="motivo">
            <option value="">Não</option>''');
  escreverOpcoes(
    buffer,
    MotivoReaplicacao.values,
    valor: (m) => m.codigo,
    texto: (m) => 'Sim, por ${m.texto}',
  );
  buffer.writeln('''
          </select>
        </div>
      </div>
      <div class="cc-field">
        <label class="cc-label" for="observacao">Observação (opcional)</label>
        <input id="observacao" class="cc-input" type="text" name="observacao" maxlength="255">
      </div>
    </section>
  </div>

  <aside class="cc-aplicar__conta" aria-labelledby="titulo-conta">
    <h2 id="titulo-conta" class="cc-section-title">Conta desta aplicação</h2>
    <p id="previa_vazia">Marque os talhões, escolha a medida e escreva a dose para ver a área, a calda e quanto sai do galpão.</p>
    <dl id="previa_calculo_aplicar" class="cc-conta" aria-live="polite" hidden></dl>
    ${caixaConferi(mostrar: dados.pedirConferencia, texto: 'Conferi: os valores estão certos mesmo fora do comum')}
    <button type="submit" class="cc-btn cc-btn--principal">Salvar aplicação</button>
  </aside>
</form>''');
}
