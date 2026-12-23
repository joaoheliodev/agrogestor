import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// O que dá para cadastrar, na ordem em que uma coisa depende da outra: o
/// talhão fica numa área, e a aplicação usa todos.
const abasDosCadastros = <({String codigo, String texto})>[
  (codigo: 'areas', texto: 'Áreas'),
  (codigo: 'talhoes', texto: 'Talhões'),
  (codigo: 'produtos', texto: 'Produtos'),
  (codigo: 'equipamentos', texto: 'Equipamentos'),
  (codigo: 'servicos', texto: 'Serviços'),
];

const _tiposDeProduto = [
  'Fungicida',
  'Herbicida',
  'Inseticida',
  'Fertilizante',
  'Adjuvante',
  'Biológico',
];

/// **Cadastros** (`/?aba=cadastros&ver=talhoes`): um tipo de cada vez, com a
/// lista e o formulário para acrescentar. Quem trabalha fica em Equipe.
void renderizarAbaCadastros(StringBuffer buffer, DadosTelaPainel dados) {
  final pedido = dados.ver;
  final ver = abasDosCadastros.any((a) => a.codigo == pedido)
      ? pedido
      : dados.areas.isEmpty
      ? 'areas'
      : 'talhoes';
  escreverAbas(
    buffer,
    rotulo: 'O que cadastrar',
    abas: [
      for (final aba in abasDosCadastros)
        (
          href: linkDaAba('cadastros', parametros: {'ver': aba.codigo}),
          texto: aba.texto,
          atual: aba.codigo == ver,
        ),
    ],
  );
  buffer.writeln('<div class="cc-grid-2 cc-grid-lista">');
  switch (ver) {
    case 'areas':
      _areas(buffer, dados);
    case 'produtos':
      _produtos(buffer, dados);
    case 'equipamentos':
      _equipamentos(buffer, dados);
    case 'servicos':
      _servicos(buffer, dados);
    default:
      _talhoes(buffer, dados);
  }
  buffer.writeln('</div>');
}

String _linkCorrigir(String tipo, int? id, String nome) =>
    '<a href="${linkDaAba('correcoes', parametros: {'acao': 'corrigir', 'tipo': tipo, 'id': '$id'})}" '
    'aria-label="Corrigir ${esc(nome)}">Corrigir</a>';

/// A lista de um cadastro. Vazia, diz o que fazer; longa, ganha uma busca.
void _lista(
  StringBuffer buffer, {
  required String rotulo,
  required String vazio,
  required List<({String nome, bool numero})> colunas,
  required List<({String busca, String html})> linhas,
}) {
  buffer.writeln('<section aria-label="${esc(rotulo)}">');
  if (linhas.isEmpty) {
    buffer.writeln('<p>${esc(vazio)}</p></section>');
    return;
  }
  if (linhas.length > 12) {
    buffer.writeln('''
  <div class="cc-field cc-busca cc-no-print">
    <label class="cc-label" for="busca_cadastro">Buscar</label>
    <input id="busca_cadastro" class="cc-input" type="search" data-filtra="tabela_cadastro">
  </div>''');
  }
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela" id="tabela_cadastro"><thead><tr>',
  );
  for (final c in colunas) {
    buffer.writeln('<th${c.numero ? ' class="cc-num"' : ''}>${c.nome}</th>');
  }
  buffer.writeln(
    '<th class="cc-no-print"><span class="cc-so-leitor">Corrigir</span></th></tr></thead><tbody>',
  );
  for (final linha in linhas) {
    buffer.writeln('<tr data-busca="${esc(linha.busca)}">${linha.html}</tr>');
  }
  buffer.writeln('''
  </tbody></table></div>
  <p class="cc-abaixo" data-sem-resultado="tabela_cadastro" hidden>Nada com esse nome.</p>
</section>''');
}

void _areas(StringBuffer buffer, DadosTelaPainel dados) {
  _lista(
    buffer,
    rotulo: 'Áreas cadastradas',
    vazio: 'Nenhuma área ainda. Comece por aqui: cada talhão fica dentro de uma área.',
    colunas: const [
      (nome: 'Área', numero: false),
      (nome: 'Talhões', numero: true),
      (nome: 'Tamanho', numero: true),
    ],
    linhas: [
      for (final a in dados.areas)
        () {
          final dela = dados.talhoes.where((t) => t.area.id == a.id);
          final ha = dela.fold<double>(0, (soma, t) => soma + t.hectares);
          return (
            busca: a.nome,
            html:
                '<td><strong>${esc(a.nome)}</strong></td>'
                '<td class="cc-num">${dela.length}</td>'
                '<td class="cc-num">${formatarNumeroBr(ha)} ha</td>'
                '<td class="cc-no-print">${_linkCorrigir('area', a.id, a.nome)}</td>',
          );
        }(),
    ],
  );
  buffer.writeln('''
<section class="cc-ficha cc-no-print">
  <h2 class="cc-section-title">Nova área</h2>
  <form method="post" action="/acao/cadastro-area" data-rascunho>
    <div class="cc-field">
      <label class="cc-label" for="c_area_nome">Nome da área</label>
      <input id="c_area_nome" class="cc-input" type="text" name="nome" placeholder="Ex.: Sede" required>
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Cadastrar área</button>
  </form>
</section>''');
}

void _talhoes(StringBuffer buffer, DadosTelaPainel dados) {
  _lista(
    buffer,
    rotulo: 'Talhões cadastrados',
    vazio: 'Nenhum talhão ainda.',
    colunas: const [
      (nome: 'Talhão', numero: false),
      (nome: 'Área', numero: false),
      (nome: 'Tamanho', numero: true),
      (nome: 'Plantas', numero: true),
    ],
    linhas: [
      for (final t in dados.talhoes)
        (
          busca: '${t.nome} ${t.area.nome}',
          html:
              '<td><strong>${esc(t.nome)}</strong></td>'
              '<td>${esc(t.area.nome)}</td>'
              '<td class="cc-num">${formatarNumeroBr(t.hectares)} ha</td>'
              '<td class="cc-num">${t.plantas == null ? '' : formatarNumeroBr(t.plantas!, maximoCasas: 0)}</td>'
              '<td class="cc-no-print">${_linkCorrigir('talhao', t.id, t.nome)}</td>',
        ),
    ],
  );
  buffer.writeln('''
<section class="cc-ficha cc-no-print">
  <h2 class="cc-section-title">Novo talhão</h2>''');
  if (dados.areas.isEmpty) {
    buffer.writeln(
      '<p>Primeiro <a href="${linkDaAba('cadastros', parametros: const {'ver': 'areas'})}">cadastre a área</a> em que ele fica.</p></section>',
    );
    return;
  }
  buffer.writeln('''
  <form method="post" action="/acao/cadastro-talhao" data-rascunho>
    <div class="cc-field">
      <label class="cc-label" for="c_tal_area">Área</label>
      <select id="c_tal_area" class="cc-select" name="area_id">''');
  escreverOpcoes(buffer, dados.areas, valor: (a) => a.id, texto: (a) => a.nome);
  buffer.writeln('''
      </select>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="c_tal_nome">Nome do talhão</label>
      <input id="c_tal_nome" class="cc-input" type="text" name="nome" placeholder="Ex.: Chico1" required>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="c_tal_ha">Tamanho em hectares</label>
      <input id="c_tal_ha" class="cc-input" type="text" inputmode="decimal" name="hectares" placeholder="Ex.: 2,8" required>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="c_tal_plantas">Quantas plantas (pés, opcional)</label>
      <input id="c_tal_plantas" class="cc-input" type="text" name="plantas" inputmode="numeric" placeholder="Ex.: 8.400" aria-describedby="c_tal_plantas_ajuda">
      <p id="c_tal_plantas_ajuda" class="cc-ajuda-campo">Com ela, a tela Serviços mostra quanto do talhão já foi feito.</p>
    </div>
    ${caixaConferi(mostrar: dados.pedirConferencia, texto: 'Conferi: o tamanho está certo mesmo fora do comum')}
    <button type="submit" class="cc-btn cc-btn--principal">Cadastrar talhão</button>
  </form>
</section>''');
}

void _produtos(StringBuffer buffer, DadosTelaPainel dados) {
  _lista(
    buffer,
    rotulo: 'Produtos cadastrados',
    vazio: 'Nenhum produto ainda.',
    colunas: const [
      (nome: 'Produto', numero: false),
      (nome: 'Tipo', numero: false),
      (nome: 'Marca', numero: false),
    ],
    linhas: [
      for (final i in dados.insumos)
        (
          busca: '${i.nome} ${i.tipo} ${i.marca ?? ''}',
          html:
              '<td><strong>${esc(i.nome)}</strong></td>'
              '<td>${esc(i.tipo)}</td>'
              '<td>${esc(i.marca)}</td>'
              '<td class="cc-no-print">${_linkCorrigir('insumo', i.id, i.nome)}</td>',
        ),
    ],
  );
  // Os tipos já usados vêm primeiro na lista, para "Fungicida" não virar
  // "fungicidas" no cadastro seguinte.
  final tipos = {for (final i in dados.insumos) i.tipo, ..._tiposDeProduto};
  buffer.writeln('''
<section class="cc-ficha cc-no-print">
  <h2 class="cc-section-title">Novo produto</h2>
  <form method="post" action="/acao/cadastro-insumo" data-rascunho>
    <div class="cc-field">
      <label class="cc-label" for="c_ins_nome">Nome do produto</label>
      <input id="c_ins_nome" class="cc-input" type="text" name="nome" placeholder="Ex.: Orkestra SC" required>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="c_ins_tipo">Tipo</label>
      <input id="c_ins_tipo" class="cc-input" type="text" name="tipo" list="tipos_insumo_painel" placeholder="Ex.: Fungicida" required>
      <datalist id="tipos_insumo_painel">''');
  for (final tipo in tipos) {
    buffer.writeln('<option value="${esc(tipo)}"></option>');
  }
  buffer.writeln('''
      </datalist>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="c_ins_marca">Marca (opcional)</label>
      <input id="c_ins_marca" class="cc-input" type="text" name="marca">
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Cadastrar produto</button>
  </form>
</section>''');
}

void _equipamentos(StringBuffer buffer, DadosTelaPainel dados) {
  String cabe(double? valor, String medida) =>
      valor == null ? '' : '${formatarNumeroBr(valor)} $medida';
  _lista(
    buffer,
    rotulo: 'Equipamentos cadastrados',
    vazio: 'Nenhum equipamento ainda.',
    colunas: const [
      (nome: 'Equipamento', numero: false),
      (nome: 'Cabe por viagem', numero: true),
      (nome: 'Carrega por viagem', numero: true),
    ],
    linhas: [
      for (final a in dados.aplicadores)
        (
          busca: '${a.tipo} ${a.modelo ?? ''}',
          html:
              '<td><strong>${esc(_primeiraMaiuscula(a.tipo))}</strong>'
              '${a.modelo == null ? '' : '<small>${esc(a.modelo)}</small>'}</td>'
              '<td class="cc-num">${cabe(a.capacidadeMaximaL, 'L')}</td>'
              '<td class="cc-num">${cabe(a.capacidadeMaximaKg, 'kg')}</td>'
              '<td class="cc-no-print">${_linkCorrigir('aplicador', a.id, a.descreverCapacidade())}</td>',
        ),
    ],
  );
  buffer.writeln('''
<section class="cc-ficha cc-no-print">
  <h2 class="cc-section-title">Novo equipamento</h2>
  <form method="post" action="/acao/cadastro-aplicador" data-rascunho>
    <div class="cc-field">
      <label class="cc-label" for="c_ap_tipo">Tipo</label>
      <select id="c_ap_tipo" class="cc-select" name="tipo">
        <option value="trator">Trator</option>
        <option value="drone">Drone</option>
        <option value="bomba costal">Bomba costal</option>
      </select>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="c_ap_mod">Modelo ou apelido (opcional)</label>
      <input id="c_ap_mod" class="cc-input" type="text" name="modelo" placeholder="Ex.: DJI T40">
    </div>
    <div class="cc-form-grid cc-form-grid--curto">
      <div class="cc-field">
        <label class="cc-label" for="c_ap_l">Litros por viagem</label>
        <input id="c_ap_l" class="cc-input" type="text" inputmode="decimal" name="litros" placeholder="Ex.: 40">
      </div>
      <div class="cc-field">
        <label class="cc-label" for="c_ap_kg">Quilos por viagem</label>
        <input id="c_ap_kg" class="cc-input" type="text" inputmode="decimal" name="kg" placeholder="Ex.: 50">
      </div>
    </div>
    <p class="cc-ajuda-campo cc-antes">Litros e quilos são opcionais. Com eles, a tela Nova aplicação calcula quantas viagens vai dar.</p>
    <button type="submit" class="cc-btn cc-btn--principal">Cadastrar equipamento</button>
  </form>
</section>''');
}

void _servicos(StringBuffer buffer, DadosTelaPainel dados) {
  final emUso = dados.operacoes.where((o) => o.ativo).toList();
  final desativados = dados.operacoes.where((o) => !o.ativo).toList();
  buffer.writeln('<div class="cc-stack" id="sec-cad-operacoes">');
  _lista(
    buffer,
    rotulo: 'Serviços cadastrados',
    vazio: 'Nenhum serviço ainda.',
    colunas: const [
      (nome: 'Serviço', numero: false),
      (nome: 'Usa produto', numero: false),
      (nome: 'Equipamento', numero: false),
      (nome: 'Conta em', numero: false),
    ],
    linhas: [
      for (final o in emUso)
        (
          busca: '${o.descricao} ${o.categoria}',
          html:
              '<td><strong>${esc(o.descricao)}</strong><small>${esc(o.categoria)}</small></td>'
              '<td>${o.usaInsumo ? 'Sim' : 'Não'}</td>'
              '<td>${esc(rotuloEquipamento(o.equipamento))}</td>'
              '<td>${esc(o.unidadeProducao)}</td>'
              '<td class="cc-no-print"><div class="cc-row-actions">'
              '${_linkCorrigir('operacao', o.id, o.descricao)}'
              '${_alternar(o)}</div></td>',
        ),
    ],
  );
  if (desativados.isNotEmpty) {
    buffer.writeln('''
<details class="cc-abrir">
  <summary>${desativados.length} ${plural(desativados.length, 'serviço desativado', 'serviços desativados')}</summary>
  <ul class="cc-lista">''');
    for (final o in desativados) {
      buffer.writeln(
        '<li><span>${esc(o.descricao)}</span>${_alternar(o)}</li>',
      );
    }
    buffer.writeln('</ul></details>');
  }
  buffer.writeln('''
</div>
<section class="cc-ficha cc-no-print">
  <h2 class="cc-section-title">Novo serviço</h2>
  <form method="post" action="/acao/cadastro-operacao" id="form-cadastro-operacao" data-rascunho>
    <input type="hidden" name="tem_perfil" value="1">
    <div class="cc-field">
      <label class="cc-label" for="c_op_desc">Nome do serviço</label>
      <input id="c_op_desc" class="cc-input" type="text" name="descricao" placeholder="Ex.: Desbrota" required>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="c_op_categoria">Categoria</label>
      <select id="c_op_categoria" class="cc-select" name="categoria">''');
  escreverOpcoes(
    buffer,
    categoriasDeServico,
    valor: (c) => c,
    texto: (c) => c,
    escolhida: 'Aplicação',
  );
  buffer.writeln('''
      </select>
    </div>
    <label class="cc-check-card cc-antes">
      <input id="c_op_usa_insumo" type="checkbox" name="usa_insumo" value="sim" checked>
      <span>Usa produto e baixa do estoque</span>
    </label>
    <div class="cc-field">
      <label class="cc-label" for="c_op_equipamento">Equipamento</label>
      <select id="c_op_equipamento" class="cc-select" name="equipamento">''');
  escreverOpcoes(
    buffer,
    UsoEquipamento.values,
    valor: (e) => e.codigo,
    texto: rotuloEquipamento,
  );
  buffer.writeln('''
      </select>
      <p id="c_op_aviso_equip" class="cc-alert-explain" role="alert" hidden>Serviço que usa produto precisa de equipamento obrigatório.</p>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="c_op_unidade">Conta a produção em (opcional)</label>
      <select id="c_op_unidade" class="cc-select" name="unidade_producao">
        <option value="">Não conta produção</option>''');
  escreverOpcoes(buffer, unidadesDeProducao, valor: (u) => u, texto: (u) => u);
  buffer.writeln('''
      </select>
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Cadastrar serviço</button>
  </form>
</section>''');
}

String _alternar(Operacao o) {
  final acao = o.ativo ? 'Desativar' : 'Reativar';
  return '<form method="post" action="/acao/alternar-operacao" class="cc-no-print">'
      '<input type="hidden" name="operacao_id" value="${o.id}">'
      '<button type="submit" class="cc-btn cc-btn--texto cc-btn-sm" '
      'aria-label="$acao ${esc(o.descricao)}">$acao</button></form>';
}

String _primeiraMaiuscula(String texto) =>
    texto.isEmpty ? texto : '${texto[0].toUpperCase()}${texto.substring(1)}';
