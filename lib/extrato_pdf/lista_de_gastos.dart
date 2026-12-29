/// Os gastos um por um no PDF, do mais antigo para o mais novo, e as saídas do
/// banco que ficam fora do total.
library;

import 'dart:math' as math;

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/extrato_pdf/folha.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Com mais gastos que isto ninguém lê o PDF, e o servidor fica sem memória
/// para montar: a lista fica só na planilha.
const int gastosNoPdf = 5000;

/// Um gasto pago em mais vezes que isto mostra só as primeiras.
const int _pagamentosPorGasto = 6;

List<Coluna> _colunas({required bool comAno}) => [
  (titulo: 'Dia', largura: comAno ? 58 : 46, numero: false),
  (titulo: 'O que foi', largura: null, numero: false),
  (titulo: 'Como pagou', largura: 128, numero: false),
  (titulo: 'Valor', largura: 84, numero: true),
];

/// Pedaços de uma página. Alguns precisam da [pagina] para medir o que cabe.
typedef Pedacos = List<pw.Widget> Function(pw.Context pagina);

/// As páginas com a lista dos gastos, entre o que vem [antes] e o que vem
/// [depois]. Quando ela passa de uma página, os títulos das colunas se repetem.
pw.MultiPage paginasDosGastos(
  Folha folha,
  ExtratoDeGastos extrato, {
  required Pedacos antes,
  Pedacos? depois,
  required String rodape,
  required Map<int, String> pessoas,
}) {
  final gastos = extrato.gastos;
  final comAno = extrato.filtro.de.ano != extrato.filtro.ate.ano;
  final colunas = _colunas(comAno: comAno);
  var naLista = false;
  // Cada página pede os títulos duas vezes: para medir e, no fim, para
  // desenhar. Vale a resposta da primeira.
  final comTitulos = <int, bool>{};
  return pw.MultiPage(
    maxPages: gastosNoPdf,
    pageFormat: Folha.formato,
    margin: const pw.EdgeInsets.all(Folha.margem),
    header: (pagina) => comTitulos.putIfAbsent(pagina.pageNumber, () => naLista)
        ? folha.cabecalho(colunas)
        : pw.SizedBox(),
    footer: (pagina) => folha.rodape(pagina, rodape),
    build: (pagina) {
      final linhas = [
        if (gastos.length <= gastosNoPdf)
          for (final g in gastos)
            _linha(folha, g, colunas, pessoas, comAno: comAno),
      ];
      // O total não vai sozinho para a página seguinte.
      final comOTotal = math.max(1, linhas.length - 2);
      return Folha.caber(pagina, [
        ...antes(pagina),
        if (linhas.isNotEmpty) ...[
          ...Folha.juntar(pagina, [folha.cabecalho(colunas), linhas.first]),
          _QuandoChegar(() => naLista = true),
          ...linhas.take(comOTotal).skip(1),
          ...Folha.juntar(pagina, [
            ...linhas.skip(comOTotal),
            folha.total(
              'Total de ${contar(gastos.length, 'gasto', 'gastos')}',
              reais(extrato.total),
            ),
          ]),
          _QuandoChegar(() => naLista = false),
        ] else if (gastos.isNotEmpty)
          folha.frase(
            'São ${contar(gastos.length, 'gasto', 'gastos')}: é muito para uma '
            'lista no papel. Escolha menos meses ou baixe a planilha.',
          ),
        ...?depois?.call(pagina),
      ]);
    },
  );
}

/// Não desenha nada: avisa que as páginas chegaram neste ponto.
class _QuandoChegar extends pw.Widget {
  final void Function() _avisar;

  _QuandoChegar(this._avisar);

  @override
  void layout(
    pw.Context context,
    pw.BoxConstraints constraints, {
    bool parentUsesSize = false,
  }) {
    _avisar();
    box = PdfRect.zero;
  }
}

/// O que saiu do banco e alguém explicou que não é gasto da fazenda.
List<pw.Widget> naoSaoGasto(
  pw.Context pagina,
  Folha folha,
  ExtratoDeGastos extrato,
) => extrato.naoSaoGasto.isEmpty
    ? const []
    : folha.assunto(
        pagina,
        'Saiu do banco, mas não é gasto',
        frases: const ['Não está no total.'],
        corpo: [
          for (final SituacaoDaSaida(:saida) in extrato.naoSaoGasto)
            linhaSimples(
              folha,
              dia: saida.data,
              oQue: saida.explicacao,
              detalhes: [saida.historico],
              valor: saida.valor,
            ),
        ],
      );

/// O que saiu do banco sem ninguém lançar, uma linha para cada.
List<pw.Widget> linhasSemLancamento(
  Folha folha,
  ExtratoDeGastos extrato, {
  String detalhe = '',
}) => [
  for (final s in extrato.semLancamento)
    linhaSimples(
      folha,
      dia: s.saida.data,
      oQue: s.saida.historico.isEmpty ? 'Saiu do banco' : s.saida.historico,
      detalhes: [detalhe],
      valor: s.falta,
    ),
];

/// Uma linha só com o dia, o que foi e o valor.
pw.Widget linhaSimples(
  Folha folha, {
  required DateTime dia,
  required String oQue,
  List<String> detalhes = const [],
  required double valor,
}) => folha.linha(
  const [
    (titulo: 'Dia', largura: 64, numero: false),
    (titulo: 'O que foi', largura: null, numero: false),
    (titulo: 'Valor', largura: 84, numero: true),
  ],
  [
    folha.texto(dataBr(dia)),
    folha.comDetalhe(oQue, detalhes: detalhes),
    folha.valor(reais(valor)),
  ],
);

pw.Widget _linha(
  Folha folha,
  GastoNoExtrato g,
  List<Coluna> colunas,
  Map<int, String> pessoas, {
  required bool comAno,
}) {
  final gasto = g.gasto;
  final vencido = g.situacao.estado == EstadoConta.vencida;
  final de = [
    for (final p in gasto.pessoas) pessoas[p.idPessoa] ?? 'alguém que saiu',
  ];
  final recebeu = {
    for (final p in g.pagamentos)
      if (p.quemRecebeu.isNotEmpty && !de.contains(p.quemRecebeu))
        p.quemRecebeu,
  };

  /// O ano só aparece quando não é o do gasto.
  String outroDia(DateTime dia) =>
      diaCurto(dia, comAno: comAno || dia.year != gasto.dia.year);
  return folha.linha(colunas, [
    folha.comDetalhe(
      gasto.data == null && gasto.vencimento == null
          ? gasto.mes.curto
          : diaCurto(gasto.dia, comAno: comAno),
      detalhes: [if (!gasto.mes.contem(gasto.dia)) 'de ${gasto.mes.curto}'],
      forte: false,
      tamanho: 10.5,
    ),
    folha.comDetalhe(
      gasto.titulo,
      detalhes: [
        [
          if (gasto.descricao.isNotEmpty) gasto.conta,
          if (recebeu.isNotEmpty) 'para ${nomesJuntos(recebeu.toList())}',
        ].join(', '),
        if (de.isNotEmpty) 'De ${nomesJuntos(de)}',
        gasto.observacao,
        if (gasto.explicacao.isNotEmpty) 'Explicação: ${gasto.explicacao}',
      ],
      alerta: gasto.semExplicacao ? 'Ninguém explicou o que foi.' : null,
      tamanho: 10.5,
    ),
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (final texto in _pagamentos(g, outroDia))
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 1.5),
            child: folha.texto(texto, tamanho: 10),
          ),
        if (g.falta > 0)
          folha.texto(
            '${g.pagamentos.isEmpty ? 'Falta pagar' : 'Faltam ${reais(g.falta)}'}'
            '${switch (gasto.vencimento) {
              null => '',
              final dia => ', ${vencido ? 'venceu' : 'vence'} em ${outroDia(dia)}',
            }}',
            tamanho: 10,
            forte: true,
            cor: vencido ? Cores.cereja : Cores.amareloTinta,
          ),
      ],
    ),
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        folha.valor(reais(g.valor), tamanho: 10.5),
        if (g.valor < gasto.valor)
          folha.valor(
            'de ${reais(gasto.valor)}',
            forte: false,
            tamanho: 9,
            cor: Cores.tinta2,
          ),
      ],
    ),
  ]);
}

/// Um texto para cada pagamento. O dia só aparece quando não é o do gasto.
Iterable<String> _pagamentos(
  GastoNoExtrato g,
  String Function(DateTime) dia,
) sync* {
  final todos = g.pagamentos;
  final mostrar = todos.length > _pagamentosPorGasto
      ? _pagamentosPorGasto - 1
      : todos.length;
  for (final p in todos.take(mostrar)) {
    final como = p.eCheque
        ? 'Cheque ${p.numeroCheque.isEmpty ? 'sem número' : p.numeroCheque}, '
              '${switch (p.dataDesconto) {
                null => 'ainda não descontado',
                final caiu => 'descontado em ${dia(caiu)}',
              }}'
        : '${p.forma.texto}${switch (p.data) {
            final pago? when pago != g.gasto.dia => ' em ${dia(pago)}',
            _ => '',
          }}';
    yield todos.length > 1 ? '$como: ${reais(p.valor)}' : como;
  }
  if (todos.length > mostrar) {
    final resto = todos.skip(mostrar);
    yield 'Mais ${resto.length} pagamentos: '
        '${reais(centavos(resto.fold(0.0, (s, p) => s + p.valor)))}';
  }
}

/// `05/12`, ou `05/12/26` [comAno].
String diaCurto(DateTime dia, {bool comAno = false}) {
  final inteiro = dataBr(dia);
  return comAno
      ? '${inteiro.substring(0, 6)}${inteiro.substring(8)}'
      : inteiro.substring(0, 5);
}

/// `1 gasto`, `1.200 gastos`.
String contar(int quantos, String um, String varios) =>
    '${quantidadeBr(quantos.toDouble())} ${plural(quantos, um, varios)}';
