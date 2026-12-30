import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// Uma parte da tela **Colheita** (`/?aba=colheita&ver=...`), com os dados que
/// ela mostra.
abstract class ParteDaColheita {
  const ParteDaColheita();

  /// Lançar, para quem abre a tela pelo menu ou com um endereço errado.
  static const padrao = 'lancar';

  /// As partes, na ordem em que se usam: lançar todo dia, acertar quando
  /// chega a hora de pagar.
  static const abas = [
    (codigo: padrao, texto: 'Lançar'),
    (codigo: 'balanca', texto: 'Balança'),
    (codigo: 'acerto', texto: 'Acerto'),
    (codigo: 'colhido', texto: 'Colhido'),
    (codigo: 'recibos', texto: 'Recibos'),
    (codigo: 'medidas', texto: 'Peso e valor'),
  ];

  /// O código da aba, de [abas].
  String get aba;

  /// Endereço da planilha com o que está na tela, se houver.
  String? get linkDaPlanilha => null;

  void desenhar(StringBuffer buffer);
}

void renderizarAbaColheita(StringBuffer buffer, ParteDaColheita parte) {
  escreverAbas(
    buffer,
    rotulo: 'Partes da colheita',
    abas: [
      for (final a in ParteDaColheita.abas)
        (
          href: linkDaColheita(a.codigo),
          texto: a.texto,
          atual: a.codigo == parte.aba,
        ),
    ],
  );
  parte.desenhar(buffer);
}

/// Endereço de uma parte da colheita, já escapado para o HTML.
String linkDaColheita(
  String parte, {
  Map<String, String?> mais = const {},
  String? ancora,
}) =>
    linkDaAba('colheita', parametros: {'ver': parte, ...mais}, ancora: ancora);

/// Endereço de **Peso e valor** para preencher o que falta [desde] um dia. Sem
/// ele a tela abre no dia de hoje, e o que já foi colhido continuaria sem.
String linkDoPesoEValor(DateTime desde) =>
    linkDaColheita('medidas', mais: {'desde': dataIso(desde)});

/// Endereço do recibo de cada um dos [pagamentos], para imprimir.
String linkDosRecibos(Iterable<int?> pagamentos) =>
    '/colheita/recibo?id=${pagamentos.join(',')}';

/// "1 alqueire", "3,5 alqueires".
String alqueiresPorExtenso(double quantos) =>
    '${quantidadeBr(quantos, 2)} ${quantos == 1 ? 'alqueire' : 'alqueires'}';

/// "12 pessoas", "1 pessoa".
String contar(int quantos, String um, String varios) =>
    '${quantidadeBr(quantos.toDouble())} ${plural(quantos, um, varios)}';

/// O valor de uma soma da colheita e, quando falta o do alqueire, o aviso. Só
/// não vale nada o que é de quem recebe só CLT.
String valorDaSoma(TotalColheita t) => [
  if (t.valor > 0)
    esc(reais(t.valor))
  else if (t.semValor == 0)
    t.vazio ? esc(reais(0)) : 'Só CLT',
  if (t.semValor > 0) etiqueta('Falta o valor', Tom.pendente),
].join(' ');

/// Avisa que a soma sai menor que a verdade enquanto algum talhão não tem o
/// peso ou o valor do alqueire.
void escreverFaltaMedida(StringBuffer buffer, Iterable<String> talhoes) {
  if (talhoes.isEmpty) {
    return;
  }
  escreverAviso(
    buffer,
    tom: Tom.pendente,
    titulo: 'A soma ainda não está completa',
    detalheHtml:
        'Falta o peso ou o valor do alqueire em ${esc(talhoes.join(', '))}. '
        'Preencha em <a href="${linkDaColheita('medidas')}">Peso e valor</a>.',
  );
}

/// As formas de pagamento, para escolher uma.
void escreverFormas(StringBuffer buffer) {
  buffer.writeln('''
<fieldset class="cc-area-group">
  <legend class="cc-area-group__legend">Como vai pagar</legend>
  <div class="cc-check-grid cc-check-grid--curto">''');
  for (final f in FormaPagamentoColheita.values) {
    buffer.writeln(
      '<label class="cc-check-card"><input type="radio" name="forma" '
      'value="${esc(f.texto)}" required><span>${esc(f.texto)}</span></label>',
    );
  }
  buffer.writeln('</div></fieldset>');
}

/// Marca a parte que só vale para uma [forma] de pagamento. Com JavaScript ela
/// aparece quando a forma é escolhida (`ui-shell.js`).
String soParaA(FormaPagamentoColheita forma) =>
    'data-so-se="forma=${esc(forma.texto)}"';

/// O banco do cheque e o "bom para".
String camposDoCheque(String id, {String? banco}) =>
    '''
    <div class="cc-field">
      <label class="cc-label" for="${id}_banco">Banco do cheque</label>
      <input id="${id}_banco" class="cc-input" type="text" name="cheque_banco" maxlength="60" autocomplete="off" value="${esc(banco)}" data-obrigatorio>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="${id}_bom_para">Bom para (se combinou)</label>
      <input id="${id}_bom_para" class="cc-input" type="date" name="cheque_bom_para">
    </div>''';

/// Os campos de como uma pessoa recebeu.
void escreverFormaDePagamento(
  StringBuffer buffer, {
  required String id,
  required String nome,
  String? chavePix,
  String? banco,
}) {
  escreverFormas(buffer);
  buffer.writeln('''
<div class="cc-field" ${soParaA(FormaPagamentoColheita.pix)}>
  <label class="cc-label" for="${id}_pix">Chave Pix de ${esc(nome)}</label>
  <input type="hidden" name="era_chave_pix" value="${esc(chavePix)}" data-fora-do-rascunho>
  <input id="${id}_pix" class="cc-input" type="text" name="chave_pix" maxlength="77" autocomplete="off" value="${esc(chavePix)}" aria-describedby="${id}_pix_ajuda" data-obrigatorio>
  <p id="${id}_pix_ajuda" class="cc-ajuda-campo">${chavePix == null ? 'CPF, celular com DDD, e-mail ou chave aleatória. Fica guardada no cadastro.' : 'É a do cadastro. Se mudar aqui, muda lá também.'}</p>
</div>
<div ${soParaA(FormaPagamentoColheita.cheque)}>
  <div class="cc-form-grid cc-form-grid--curto">
    <div class="cc-field">
      <label class="cc-label" for="${id}_cheque">Número do cheque</label>
      <input id="${id}_cheque" class="cc-input" type="text" name="cheque_numero" maxlength="20" autocomplete="off" placeholder="Ex.: 000123" data-obrigatorio>
    </div>
    ${camposDoCheque(id, banco: banco)}
  </div>
  <p class="cc-antes">Cheque nominal a ${esc(nome)}.</p>
</div>''');
}

/// Como o pagamento foi feito, em uma linha.
String descreverForma(PagamentoColheita p) {
  final cheque = p.cheque;
  return switch (p.forma) {
    null => 'Coberto pelo adiantamento',
    FormaPagamentoColheita.pix => 'Pix para a chave ${p.chavePix}',
    FormaPagamentoColheita.cheque when cheque != null =>
      'Cheque nº ${cheque.numero}, ${cheque.banco}'
          '${cheque.bomPara == null ? '' : ', bom para ${formatarData(cheque.bomPara!)}'}',
    final forma => forma.texto,
  };
}
