/// Os campos dos formulários da tela **Gastos**: o gasto, como foi pago, de
/// qual funcionário é e a foto do recibo.
library;

import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';

/// O valor de "Tipo de gasto" para quem quer criar um.
const tipoPorCriar = '+novo';

/// O valor de "Como pagou" para o que ainda não foi pago.
const aindaNaoPago = 'nao';

/// O tipo do gasto que ninguém sabe o que é.
const tipoNaoIdentificado = 'Não identificado';

/// Se [nome] é [tipoNaoIdentificado], escrito de qualquer jeito.
bool eNaoIdentificado(String? nome) =>
    normalizar(nome) == normalizar(tipoNaoIdentificado);

/// As formas de pagamento, da que a fazenda mais usa para a que usa menos.
const _formas = [
  FormaPagamento.pix,
  FormaPagamento.cheque,
  FormaPagamento.dinheiro,
  FormaPagamento.boleto,
  FormaPagamento.cartao,
  FormaPagamento.transferencia,
  FormaPagamento.debitoAutomatico,
];

/// Nomes para quem ainda não criou os tipos da fazenda.
const _tiposComuns = [
  'Adubo', 'Alimentação', 'Aluguel', 'Combustível', 'Contador', //
  'Defensivo', 'EPI e uniforme', 'Energia', 'Frete', 'Imposto',
  'Manutenção de máquina', 'Material de construção', 'Peças',
  'Remédio e consulta', 'Telefone e internet', 'Transporte',
];

/// O que os formulários oferecem para escolher.
class OpcoesDosGastos {
  /// Os tipos em uso, em ordem de nome, sem [tipoNaoIdentificado]: esse é de
  /// quem marca "Não sei o que foi".
  final List<ContaDespesa> tipos;

  /// Quanto cada gasto fixo costuma ser por mês, pelo nome do tipo.
  final Map<String, double> combinados;

  /// Quem está na equipe hoje, em ordem de nome.
  final List<PessoaEquipe> pessoas;

  /// O banco do último cheque lançado, para não escrever de novo.
  final String bancoDoCheque;

  const OpcoesDosGastos({
    required this.tipos,
    this.combinados = const {},
    this.pessoas = const [],
    this.bancoDoCheque = '',
  });
}

/// O que já vem escrito no formulário de um gasto.
class GastoNaTela {
  final String descricao;
  final String? conta;
  final bool naoIdentificado;
  final double? valor;

  /// Null no que veio da planilha, que não tinha o dia.
  final DateTime? data;
  final Competencia? mes;
  final Set<int> pessoas;
  final String observacao;

  const GastoNaTela({
    this.descricao = '',
    this.conta,
    this.naoIdentificado = false,
    this.valor,
    required this.data,
    this.mes,
    this.pessoas = const {},
    this.observacao = '',
  });

  /// Um gasto guardado, para corrigir.
  GastoNaTela.de(ContaDoMes gasto)
    : this(
        descricao: gasto.descricao,
        conta: gasto.naoIdentificado ? null : gasto.conta,
        naoIdentificado: gasto.naoIdentificado,
        valor: gasto.valor,
        data: gasto.data ?? gasto.vencimento,
        mes: gasto.mes.contem(gasto.dia) ? null : gasto.mes,
        pessoas: {for (final p in gasto.pessoas) p.idPessoa},
        observacao: gasto.observacao,
      );
}

/// O que foi, o tipo, o valor e o dia.
void escreverOQueFoi(
  StringBuffer buffer,
  OpcoesDosGastos opcoes,
  GastoNaTela gasto, {
  required String id,
}) {
  buffer.writeln('''
<div data-so-se="nao_sei=">
  <div class="cc-field">
    <label class="cc-label" for="${id}_descricao">O que foi</label>
    <input id="${id}_descricao" class="cc-input" type="text" name="descricao" maxlength="160" value="${esc(gasto.descricao)}" placeholder="Ex.: 200 litros de diesel">
  </div>''');
  escreverTipo(buffer, opcoes, gasto.conta, id: id);
  buffer.writeln('''
</div>
<label class="cc-check-card cc-antes"><input type="checkbox" name="nao_sei" value="sim"${gasto.naoIdentificado ? ' checked' : ''}><span>Não sei o que foi</span></label>
<p class="cc-antes" data-so-se="nao_sei=sim">Pode salvar assim. Fica em Para resolver, e aparece no extrato como não identificado, até alguém explicar.</p>
<div class="cc-form-grid">
  <div class="cc-field">
    <label class="cc-label" for="${id}_valor">Valor (R\$)</label>
    <input id="${id}_valor" class="cc-input" type="text" inputmode="decimal" name="valor" value="${esc(dinheiroNoCampo(gasto.valor))}" autocomplete="off" placeholder="Ex.: 1.250,00" required>
  </div>
  <div class="cc-field">
    <label class="cc-label" for="${id}_data">Dia</label>
    <input id="${id}_data" class="cc-input" type="date" name="data" value="${diaNoCampo(gasto.data)}" required>
  </div>
</div>''');
}

/// O tipo de gasto, com a opção de criar um na hora.
void escreverTipo(
  StringBuffer buffer,
  OpcoesDosGastos opcoes,
  String? escolhido, {
  required String id,
}) {
  final novo =
      '''
<div class="cc-field" data-so-se="conta=$tipoPorCriar">
  <label class="cc-label" for="${id}_conta_nova">Nome do tipo de gasto</label>
  <input id="${id}_conta_nova" class="cc-input" type="text" name="conta_nova" maxlength="80" list="${id}_tipos_comuns" autocomplete="off" placeholder="Ex.: Combustível" aria-describedby="${id}_conta_nova_ajuda" data-obrigatorio>
  <p id="${id}_conta_nova_ajuda" class="cc-ajuda-campo">Um nome para juntar os gastos parecidos. Fica guardado para os próximos.</p>
  <datalist id="${id}_tipos_comuns">${[for (final t in _tiposComuns) '<option value="${esc(t)}">'].join()}</datalist>
</div>''';
  final tipos = [
    ...opcoes.tipos,
    if (escolhido != null && !opcoes.tipos.any((t) => t.nome == escolhido))
      ContaDespesa(nome: escolhido),
  ];
  if (tipos.isEmpty) {
    buffer
      ..writeln('<input type="hidden" name="conta" value="$tipoPorCriar">')
      ..writeln(novo);
    return;
  }
  buffer.writeln('''
<div class="cc-field">
  <label class="cc-label" for="${id}_conta">Tipo de gasto</label>
  <select id="${id}_conta" class="cc-select" name="conta" aria-describedby="${id}_combinado" data-obrigatorio>
    <option value="">Escolha</option>''');
  for (final t in tipos) {
    final combinado = opcoes.combinados[t.nome];
    buffer.writeln(
      '<option value="${esc(t.nome)}"${t.nome == escolhido ? ' selected' : ''}'
      '${t.tipo == TipoConta.fixa ? ' data-fixo' : ''}'
      '${combinado == null ? '' : ' data-combinado="${esc(reais(combinado))}"'}>'
      '${esc(t.nome)}</option>',
    );
  }
  buffer.writeln('''
    <option value="$tipoPorCriar">Criar um tipo novo</option>
  </select>
  <p id="${id}_combinado" class="cc-ajuda-campo" data-mostra-combinado hidden></p>
</div>
$novo''');
}

/// Os campos de como o gasto foi pago. Com JavaScript aparecem só os da forma
/// escolhida (`data-so-se`, em `ui-shell.js`).
///
/// Com [podeFaltar], dá para dizer que ainda não foi pago.
void escreverComoPagou(
  StringBuffer buffer, {
  required String id,
  FormaPagamento? forma,
  String numeroCheque = '',
  String banco = '',
  DateTime? bomPara,
  String quemRecebeu = '',
  bool podeFaltar = false,
}) {
  String opcao(String valor, String texto, {bool marcada = false}) =>
      '<label class="cc-check-card"><input type="radio" name="forma" '
      'value="${esc(valor)}"${marcada ? ' checked' : ''} required>'
      '<span>${esc(texto)}</span></label>';
  buffer
    ..writeln(
      '<fieldset class="cc-area-group">'
      '<legend class="cc-area-group__legend">Como pagou</legend>'
      '<div class="cc-check-grid cc-check-grid--curto">',
    )
    ..writeAll([
      for (final f in _formas) opcao(f.texto, f.texto, marcada: f == forma),
      if (podeFaltar) opcao(aindaNaoPago, 'Ainda não pagou'),
    ], '\n')
    ..writeln('''
  </div>
</fieldset>
<div data-so-se="forma=${FormaPagamento.cheque.texto}">
  <div class="cc-form-grid cc-form-grid--curto">
    <div class="cc-field">
      <label class="cc-label" for="${id}_cheque">Número do cheque</label>
      <input id="${id}_cheque" class="cc-input" type="text" name="numero_cheque" maxlength="20" autocomplete="off" value="${esc(numeroCheque)}" placeholder="Ex.: 000123" data-obrigatorio>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="${id}_banco">Banco do cheque</label>
      <input id="${id}_banco" class="cc-input" type="text" name="cheque_banco" maxlength="60" autocomplete="off" value="${esc(banco)}">
    </div>
    <div class="cc-field">
      <label class="cc-label" for="${id}_bom_para">Bom para (se combinou)</label>
      <input id="${id}_bom_para" class="cc-input" type="date" name="bom_para" value="${diaNoCampo(bomPara)}">
    </div>
  </div>
  <p class="cc-antes">Não precisa saber o dia em que vai cair. O cheque fica na aba Cheques até alguém descontar no banco.</p>
</div>
<div class="cc-field" data-so-se="forma=${_formas.map((f) => f.texto).join('|')}">
  <label class="cc-label" for="${id}_quem">Quem recebeu (se souber)</label>
  <input id="${id}_quem" class="cc-input" type="text" name="quem_recebeu" maxlength="120" value="${esc(quemRecebeu)}" placeholder="Ex.: Posto do trevo">
</div>''');
}

/// De quem é o gasto, para contar quanto cada funcionário custa além do
/// salário.
void escreverDeQuem(
  StringBuffer buffer,
  List<PessoaEquipe> pessoas, {
  required String id,
  Set<int> marcadas = const {},
}) {
  buffer.writeln(
    '<details class="cc-abrir"${marcadas.isEmpty ? '' : ' open'}>'
    '<summary>É de algum funcionário?</summary><div>',
  );
  if (pessoas.isEmpty) {
    buffer.writeln(
      '<p>Ninguém cadastrado ainda. Cadastre em '
      '<a href="${linkDaAba('equipe', parametros: const {'ver': 'pessoas'})}">Equipe</a>.</p>'
      '</div></details>',
    );
    return;
  }
  buffer.writeln(
    '<p class="cc-antes">Marque de quem é: remédio, uniforme, passagem. Se for '
    'de mais de um, o valor é dividido em partes iguais.</p>',
  );
  String caixa(PessoaEquipe p) =>
      '<label class="cc-check-card"><input type="checkbox" name="pessoas" '
      'value="${p.id}"${marcadas.contains(p.id) ? ' checked' : ''}>'
      '<span>${esc(p.nome)}</span></label>';
  if (pessoas.length <= 12) {
    buffer
      ..writeln('<div class="cc-check-grid">')
      ..writeAll(pessoas.map(caixa), '\n')
      ..writeln('</div></div></details>');
    return;
  }
  buffer.writeln(
    '''
<div class="cc-field cc-busca">
  <label class="cc-label" for="${id}_busca_pessoa">Buscar pessoa</label>
  <input id="${id}_busca_pessoa" class="cc-input" type="search" data-filtra="${id}_pessoas">
</div>
<div class="cc-lista-alta"><table class="cc-tabela cc-tabela--linhas" id="${id}_pessoas"><tbody>''',
  );
  for (final p in pessoas) {
    buffer.writeln('<tr data-busca="${esc(p.nome)}"><td>${caixa(p)}</td></tr>');
  }
  buffer.writeln('''
</tbody></table></div>
<p data-sem-resultado="${id}_pessoas" hidden>Ninguém com esse nome.</p>
</div></details>''');
}

/// A foto do recibo. [jaEnviadas] são os nomes das que já chegaram, quando o
/// gasto voltou para a pessoa conferir alguma coisa.
void escreverFotos(
  StringBuffer buffer, {
  required String id,
  String rotulo = 'Foto do recibo (se tiver)',
  List<String> jaEnviadas = const [],
  bool obrigatoria = false,
}) {
  buffer.writeln('''
<div class="cc-field">
  <label class="cc-label" for="${id}_recibos">$rotulo</label>
  <input id="${id}_recibos" class="cc-input" type="file" name="recibos" accept="image/*,application/pdf" multiple aria-describedby="${id}_recibos_ajuda" data-fotos${obrigatoria ? ' required' : ''}>
  <p id="${id}_recibos_ajuda" class="cc-ajuda-campo" data-fotos-escolhidas>Foto ou PDF. Pode ser mais de uma.</p>
  ${jaEnviadas.isEmpty ? '' : '<p><strong>Já está aqui:</strong> ${esc(jaEnviadas.join(', '))}. Não precisa mandar de novo.</p>'}
</div>''');
}

/// O que quase nunca muda: o mês do gasto, a observação e, se [diaDoPagamento],
/// o dia em que pagou.
void escreverMaisDetalhes(
  StringBuffer buffer,
  GastoNaTela gasto, {
  required String id,
  bool diaDoPagamento = false,
}) {
  final aberto = gasto.mes != null || gasto.observacao.isNotEmpty;
  buffer.writeln('''
<details class="cc-abrir cc-antes"${aberto ? ' open' : ''}>
  <summary>Mais detalhes</summary>
  <div>
    <div class="cc-form-grid cc-form-grid--topo">
      ${diaDoPagamento ? '''
      <div class="cc-field" data-so-se="forma=${_formas.map((f) => f.texto).join('|')}">
        <label class="cc-label" for="${id}_data_pagamento">Dia do pagamento</label>
        <input id="${id}_data_pagamento" class="cc-input" type="date" name="data_pagamento" aria-describedby="${id}_data_pagamento_ajuda">
        <p id="${id}_data_pagamento_ajuda" class="cc-ajuda-campo">Só se foi em outro dia.</p>
      </div>''' : ''}
      <div class="cc-field">
        <label class="cc-label" for="${id}_mes">De qual mês é</label>
        <input id="${id}_mes" class="cc-input" type="month" name="mes" value="${gasto.mes?.iso ?? ''}" placeholder="Ex.: 12/2026" aria-describedby="${id}_mes_ajuda">
        <p id="${id}_mes_ajuda" class="cc-ajuda-campo">Só se for de outro mês. Ex.: a luz de novembro paga em dezembro.</p>
      </div>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="${id}_obs">Observação</label>
      <input id="${id}_obs" class="cc-input" type="text" name="observacao" maxlength="255" value="${esc(gasto.observacao)}">
    </div>
  </div>
</details>''');
}
