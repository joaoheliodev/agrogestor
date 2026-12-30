import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/galpao/contagem_galpao.dart';
import 'package:caderno_fazenda/galpao/contagem_service.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// Quantas contagens do produto aparecem embaixo do formulário.
const _ultimas = 5;

/// Onde se conta um produto: o Estoque, com o formulário da contagem no lugar
/// do de entrada.
String linkDeContar(int? insumoId, String medida) => linkDaAba(
  'estoque',
  parametros: {'contar': '1', 'insumo_id': '$insumoId', 'medida': medida},
  ancora: 'contar',
);

String _quanto(double valor, String medida) =>
    '${formatarNumeroBr(valor, maximoCasas: 3)} $medida';

/// "Falta 1,5 L", "Faltam 4,5 L": o verbo acompanha a quantidade.
String _verbo(double valor, String um, String varios) =>
    valor < 2 ? um : varios;

/// O que a contagem muda, para a pessoa ver antes de guardar.
({Tom tom, String titulo, String texto}) recadoDaContagem(
  PreviaDaContagem previa,
) {
  final conferida = previa.conferida;
  final contou = conferida.contagem.quantidade;
  String n(double valor) => _quanto(valor, conferida.contagem.medida);
  final diferenca = conferida.diferenca.abs();
  final passaASer = (previa.saldo - contou).abs() < 0.005
      ? 'O saldo passa a ser ${n(contou)}.'
      : 'Com o que entrou e foi usado depois, o saldo de hoje passa a ser '
            '${n(previa.saldo)}.';

  final esperado = conferida.esperado;
  if (esperado == null) {
    return (
      tom: Tom.certo,
      titulo: 'Primeira contagem deste produto',
      texto: 'O sistema ainda não sabia quanto tinha. $passaASer',
    );
  }
  if (conferida.bateu) {
    return (
      tom: Tom.certo,
      titulo: 'A conta bateu',
      texto: 'O sistema também dizia ${n(contou)}. $passaASer',
    );
  }
  if (esperado <= -0.005) {
    return (
      tom: Tom.pendente,
      titulo: 'Tem entrada que ninguém anotou',
      texto:
          'Pela conta do sistema, foi usado ${n(-esperado)} a mais do que '
          'entrou. $passaASer',
    );
  }
  final entrou = conferida.entrouNoDia;
  final dizia =
      'O sistema dizia ${n(esperado)} e você contou ${n(contou)}.'
      '${entrou > 0 ? ' A conta já tem a entrada de ${n(entrou)} desse dia.' : ''}';
  return conferida.faltou > 0
      ? (
          tom: Tom.pendente,
          titulo: '${_verbo(diferenca, 'Falta', 'Faltam')} ${n(diferenca)}',
          texto: '$dizia $passaASer',
        )
      : (
          tom: Tom.pendente,
          titulo: 'Tem ${n(diferenca)} a mais',
          texto:
              '$dizia Se chegou produto e ninguém anotou, anote a entrada '
              'primeiro. $passaASer',
        );
}

/// O recado depois de guardar.
String contagemGuardada(PreviaDaContagem previa) {
  final conferida = previa.conferida;
  final medida = conferida.contagem.medida;
  final diferenca = _quanto(conferida.diferenca.abs(), medida);
  final saldo = 'saldo agora é ${_quanto(previa.saldo, medida)}';
  final guardada = 'Contagem de ${previa.insumo.nome} guardada.';
  final esperado = conferida.esperado;
  if (esperado == null || esperado <= -0.005) {
    return '$guardada O $saldo.';
  }
  if (conferida.bateu) {
    return '$guardada A conta bateu, e o $saldo.';
  }
  return conferida.faltou > 0
      ? '$guardada ${_verbo(conferida.faltou, 'Faltava', 'Faltavam')} '
            '$diferenca, e o $saldo.'
      : '$guardada Tinha $diferenca a mais, e o $saldo.';
}

/// O formulário de contar e as contagens que o produto já teve.
void escreverContagem(StringBuffer buffer, DadosTelaPainel dados) {
  final hoje = dataIso(dados.hoje!);
  buffer.writeln('''
<div class="cc-no-print" id="contar">
<section class="cc-ficha">
  <h2 class="cc-section-title">Contar o que tem no galpão</h2>
  <form method="post" action="/acao/contar-estoque" data-rascunho data-contagem>
    <div class="cc-field">
      <label class="cc-label" for="cont_insumo">Produto</label>
      <select id="cont_insumo" class="cc-select" name="insumo_id" required>''');
  escreverOpcoes(
    buffer,
    dados.insumos,
    valor: (i) => i.id,
    texto: descreverInsumo,
    escolhida: dados.filtroInsumoId,
  );
  buffer.writeln('''
      </select>
    </div>
    <div class="cc-form-grid cc-form-grid--curto">
      <div class="cc-field">
        <label class="cc-label" for="cont_qtd">Quanto tem</label>
        <input id="cont_qtd" class="cc-input" type="text" inputmode="decimal" name="quantidade" placeholder="Ex.: 37,5" autocomplete="off" required>
      </div>
      <div class="cc-field">
        <label class="cc-label" for="cont_un">Medida</label>
        <select id="cont_un" class="cc-select" name="unidade">''');
  escreverOpcoes(
    buffer,
    medidasDoGalpao,
    valor: (u) => u,
    texto: (u) => u,
    escolhida: dados.filtroMedida,
  );
  buffer.writeln('''
        </select>
      </div>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="cont_dia">Dia da contagem</label>
      <input id="cont_dia" class="cc-input" type="date" name="dia" value="$hoje" max="$hoje" required>
    </div>
    <fieldset class="cc-area-group">
      <legend class="cc-area-group__legend">Nesse dia, você contou</legend>
      <div class="cc-check-grid cc-check-grid--curto">
        <label class="cc-check-card"><input type="radio" name="momento" value="antes"><span>Antes do serviço</span></label>
        <label class="cc-check-card"><input type="radio" name="momento" value="depois" checked><span>Depois do serviço</span></label>
      </div>
    </fieldset>''');
  for (final tom in const [Tom.certo, Tom.pendente]) {
    buffer.writeln('<div class="cc-antes" data-previa="${tom.name}" hidden>');
    escreverAviso(buffer, tom: tom, titulo: '', detalheHtml: ' ');
    buffer.writeln('</div>');
  }
  buffer.writeln('''
    ${caixaConferi(mostrar: dados.pedirConferencia, texto: 'Conferi, pode guardar')}
    <button type="submit" class="cc-btn cc-btn--principal">Guardar a contagem</button>
  </form>
  <p class="cc-abaixo"><a href="${linkDaAba('estoque')}">Voltar para o estoque</a></p>
</section>''');
  _contagensDoProduto(buffer, dados);
  buffer.writeln('</div>');
}

void _contagensDoProduto(StringBuffer buffer, DadosTelaPainel dados) {
  final contagens = dados.contagensDoProduto!;
  if (contagens.isEmpty) {
    return;
  }
  final produto = dados.insumos
      .firstWhere((i) => i.id == dados.filtroInsumoId)
      .nome;
  buffer.writeln(
    '''
<section class="cc-depois" aria-labelledby="titulo-contagens">
  <h2 class="cc-section-title" id="titulo-contagens">Contagens de ${esc(produto)}</h2>
  <div class="cc-table-scroll"><table class="cc-tabela">
    <thead><tr><th>Dia</th><th class="cc-num">Contou</th><th class="cc-num">Diferença</th></tr></thead><tbody>''',
  );
  for (final c in contagens.take(_ultimas)) {
    final contagem = c.contagem;
    buffer.writeln('''
      <tr><td><strong>${formatarData(contagem.dia)}</strong><small>${contagem.antesDoServico ? 'antes do serviço, ' : ''}por ${esc(contagem.por)}</small>
        <details class="cc-recusar"><summary>Desfazer</summary>
        <form method="post" action="/acao/desfazer-contagem">
          <input type="hidden" name="contagem_id" value="${contagem.id}">
          <input type="hidden" name="insumo_id" value="${contagem.insumoId}">
          <input type="hidden" name="unidade" value="${contagem.medida}">
          <p class="cc-antes">O saldo volta a ser contado como se esta contagem não existisse.</p>
          <button type="submit" class="cc-btn cc-btn--perigo">Desfazer a contagem</button>
        </form></details></td>
      <td class="cc-num">${_quanto(contagem.quantidade, contagem.medida)}</td>
      <td class="cc-num">${_diferenca(c)}</td></tr>''');
  }
  buffer.writeln('</tbody></table></div>');
  if (contagens.length > _ultimas) {
    buffer.writeln(
      '<p class="cc-subtext cc-abaixo">São as $_ultimas últimas. O Histórico tem todas.</p>',
    );
  }
  buffer.writeln('</section>');
}

String _diferenca(ContagemConferida c) {
  if (c.esperado == null) {
    return '';
  }
  if (c.bateu) {
    return 'bateu';
  }
  final quanto = _quanto(c.diferenca.abs(), c.contagem.medida);
  return c.faltou > 0
      ? '<strong class="cc-ruim">${_verbo(c.faltou, 'faltou', 'faltaram')} $quanto</strong>'
      : '$quanto a mais';
}
