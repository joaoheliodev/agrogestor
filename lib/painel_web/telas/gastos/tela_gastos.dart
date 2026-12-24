import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// Uma parte da tela **Gastos** (`/?aba=despesas&ver=...`), com os dados que
/// ela mostra.
abstract class ParteDosGastos {
  const ParteDosGastos();

  /// Lançar, para quem abre a tela pelo menu ou com um endereço errado.
  static const padrao = 'lancar';

  /// As partes, da que se usa todo dia para a que se mexe de vez em quando.
  static const abas = [
    (codigo: padrao, texto: 'Lançar gasto'),
    (codigo: 'resolver', texto: 'Para resolver'),
    (codigo: 'extrato', texto: 'Extrato'),
    (codigo: 'cheques', texto: 'Cheques'),
    (codigo: 'banco', texto: 'Banco'),
    (codigo: 'funcionarios', texto: 'Funcionários'),
    (codigo: 'tipos', texto: 'Tipos e fixos'),
  ];

  /// O código da aba, de [abas].
  String get aba;

  void desenhar(StringBuffer buffer);
}

/// A tela **Gastos**: a parte aberta e quantas coisas esperam uma resposta.
class TelaGastos {
  final ParteDosGastos parte;
  final int paraResolver;

  const TelaGastos(this.parte, {required this.paraResolver});
}

void renderizarAbaGastos(StringBuffer buffer, TelaGastos tela) {
  escreverAbas(
    buffer,
    rotulo: 'Partes dos gastos',
    abas: [
      for (final a in ParteDosGastos.abas)
        (
          href: linkDosGastos(a.codigo),
          texto: a.codigo == 'resolver' && tela.paraResolver > 0
              ? '${a.texto} (${tela.paraResolver})'
              : a.texto,
          atual: a.codigo == tela.parte.aba,
        ),
    ],
  );
  final parte = StringBuffer();
  tela.parte.desenhar(parte);
  buffer.write(_semSepararOCifrao(parte.toString()));
}

final _tagOuCifrao = RegExp(r'<[^>]*>|R\$ (?=\d)');

/// "R$ 1.250,00" não quebra entre o R$ e o número. Só no texto: o que está
/// dentro das tags fica como foi escrito.
String _semSepararOCifrao(String html) => html.replaceAllMapped(
  _tagOuCifrao,
  (m) => m[0]!.startsWith('<') ? m[0]! : 'R\$&nbsp;',
);

/// Endereço de uma parte dos gastos, já escapado para o HTML.
String linkDosGastos(
  String parte, {
  Map<String, String?> mais = const {},
  String? ancora,
}) =>
    linkDaAba('despesas', parametros: {'ver': parte, ...mais}, ancora: ancora);

/// Endereço da página de um gasto.
String linkDoGasto(int? id) => linkDosGastos('gasto', mais: {'id': '$id'});

/// Diz de onde o formulário saiu, para voltar ao mesmo lugar depois de salvar.
String campoVolta(String parte) =>
    '<input type="hidden" name="volta" value="${esc(parte)}">';

/// O que apaga ou desfaz: o botão só aparece depois que a pessoa abre e lê o
/// que vai acontecer.
String acaoComAviso({
  required String abrir,
  required String aviso,
  required String acao,
  required String botao,
  required Map<String, Object?> campos,
}) => [
  '<details class="cc-na-linha"><summary>${esc(abrir)}</summary>',
  '<form method="post" action="/acao/gastos/$acao">',
  for (final MapEntry(:key, :value) in campos.entries)
    '<input type="hidden" name="$key" value="${esc(value)}">',
  '<p>${esc(aviso)}</p>',
  '<button type="submit" class="cc-btn cc-btn--perigo cc-btn-sm">${esc(botao)}</button>',
  '</form></details>',
].join();

/// "R$ 1.250,00" para um campo de digitar: sem o R$.
String dinheiroNoCampo(double? valor) =>
    valor == null ? '' : reais(valor).replaceFirst('R\$ ', '');

/// Uma data para o `<input type="date">`.
String diaNoCampo(DateTime? dia) => dia == null ? '' : dataIso(dia);

/// "3 cheques", "1 cheque".
String contar(int quantos, String um, String varios) =>
    '${quantidadeBr(quantos.toDouble())} ${plural(quantos, um, varios)}';

/// "hoje", "há 1 dia", "há 40 dias".
String haQuantosDias(int dias) =>
    dias <= 0 ? 'hoje' : 'há ${contar(dias, 'dia', 'dias')}';

/// O que foi e, embaixo, o tipo. Quando a descrição falta, só o tipo. O gasto
/// que ninguém sabia o que era leva a explicação que alguém deu depois.
String tituloDoGasto(ContaDoMes gasto) => [
  '<a href="${linkDoGasto(gasto.id)}">${esc(gasto.titulo)}</a>',
  if (gasto.descricao.isNotEmpty) '<small>${esc(gasto.conta)}</small>',
  if (gasto.naoIdentificado && gasto.explicacao.isNotEmpty)
    '<small>Explicação: ${esc(gasto.explicacao)}</small>',
].join();

/// O gasto de um pagamento, quando se mostra uma lista de pagamentos.
String gastoDoPagamento(IndiceDespesas indice, Pagamento p) {
  final gasto = indice.gastoDe(p);
  return gasto == null ? esc(p.conta) : tituloDoGasto(gasto);
}

/// Um pagamento em uma frase, com quem recebeu.
String pagamentoPorExtenso(Pagamento p) => [
  descreverPagamento(p),
  if (p.quemRecebeu.isNotEmpty) 'para ${p.quemRecebeu}',
].join(', ');

/// Uma lista de nomes com o valor e uma barra do tamanho dele.
void escreverBarras(
  StringBuffer buffer, {
  required String rotulo,
  required List<({String nome, double valor})> linhas,
  String? Function(String nome)? link,
  String Function(double valor)? embaixo,
}) {
  final maior = linhas.fold(0.0, (m, l) => l.valor > m ? l.valor : m);
  buffer.writeln(
    '<table class="cc-tabela cc-tabela--barras"><thead><tr><th>${esc(rotulo)}</th><th class="cc-num">Valor</th></tr></thead><tbody>',
  );
  for (final l in linhas) {
    final href = link?.call(l.nome);
    final largura = larguraPercentual(l.valor, maior).toStringAsFixed(1);
    buffer.writeln(
      '<tr><td>${href == null ? esc(l.nome) : '<a href="$href">${esc(l.nome)}</a>'}'
      '<span class="cc-table-bar-track"><span class="cc-table-bar-fill" style="width:$largura%"></span></span></td>'
      '<td class="cc-num">${esc(reais(l.valor))}'
      '${embaixo == null ? '' : '<small>${esc(embaixo(l.valor))}</small>'}</td></tr>',
    );
  }
  buffer.writeln('</tbody></table>');
}
