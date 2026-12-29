/// O papel dos PDFs: a letra do sistema, as cores da fazenda e as peças que se
/// repetem nas páginas.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// A letra do sistema em TTF, porque o PDF não lê woff2. São as mesmas
/// `latin` e `latin-ext` das telas, juntas em um arquivo e com os algarismos
/// da mesma largura, para os valores ficarem alinhados.
typedef LetrasDoPdf = ({Uint8List normal, Uint8List forte});

/// As cores das telas (`painel.css`): o verde da folha nos gráficos, o
/// vermelho só no que está errado e o amarelo só no que está pendente.
abstract final class Cores {
  static const folha = PdfColor.fromInt(0xff175533);
  static const folhaApagada = PdfColor.fromInt(0xff8fb09c);
  static const linha = PdfColor.fromInt(0xffd6dbd6);
  static const tinta = PdfColor.fromInt(0xff18221b);
  static const tinta2 = PdfColor.fromInt(0xff4a564e);
  static const cereja = PdfColor.fromInt(0xffa92227);
  static const amarelo = PdfColor.fromInt(0xffeebc4a);
  static const amareloTinta = PdfColor.fromInt(0xff623f0a);
  static const papel = PdfColors.white;
}

/// Uma coluna de lista: a largura dela, ou null para ocupar o que sobrar.
typedef Coluna = ({String titulo, double? largura, bool numero});

class Folha {
  static const formato = PdfPageFormat.a4;
  static const margem = 48.0;

  /// A largura entre as margens.
  static final double largura = formato.width - 2 * margem;

  /// Quanto cabe em uma página, sem o rodapé nem os títulos das colunas.
  static const _cabeNaPagina = 690.0;

  /// Um assunto até desta altura não se divide entre duas páginas.
  static const _naoDivide = 470.0;

  static final _dinheiro = RegExp(r'-?R\$ \d+(\.\d{3})*(,\d\d)?');
  static final _espacos = RegExp(r'\s+');

  final pw.Font _normal;
  final pw.Font _forte;
  final Map<int, int> _desenhos;

  Folha(LetrasDoPdf letras)
    : _normal = pw.Font.ttf(ByteData.sublistView(letras.normal)),
      _forte = pw.Font.ttf(ByteData.sublistView(letras.forte)),
      _desenhos = TtfParser(ByteData.sublistView(letras.normal))
          .charToGlyphIndexMap;

  // ----------------------------------------------------------------- texto

  /// O que a letra sabe desenhar de [texto]: figurinha de celular some. O
  /// espaço do "R$" não quebra a linha.
  String _escrever(String texto) => String.fromCharCodes(
    texto.replaceAll(_espacos, ' ').runes.where(_desenhos.containsKey),
  ).replaceAll(r'R$ ', 'R\$\u00a0');

  pw.TextStyle _estilo(double tamanho, bool forte, PdfColor cor) =>
      pw.TextStyle(
        font: forte ? _forte : _normal,
        fontSize: tamanho,
        color: cor,
        lineSpacing: tamanho * 0.22,
      );

  static List<String> _palavras(String linha) => linha.split(' ');

  pw.Widget texto(
    String texto, {
    double tamanho = 11,
    bool forte = false,
    PdfColor cor = Cores.tinta,
    pw.TextAlign alinhar = pw.TextAlign.left,
    int? linhas,
  }) => pw.RichText(
    lineSplitter: _palavras,
    textAlign: alinhar,
    maxLines: linhas,
    text: pw.TextSpan(
      text: _escrever(texto),
      style: _estilo(tamanho, forte, cor),
    ),
  );

  /// Uma frase, com o dinheiro em letra forte.
  pw.Widget frase(
    String texto, {
    double tamanho = 13,
    PdfColor cor = Cores.tinta,
  }) {
    final partes = <pw.InlineSpan>[];
    texto
        .replaceAll(_espacos, ' ')
        .splitMapJoin(
          _dinheiro,
          onMatch: (m) {
            partes.add(
              pw.TextSpan(
                text: _escrever(m[0]!),
                style: _estilo(tamanho, true, cor),
              ),
            );
            return '';
          },
          onNonMatch: (resto) {
            if (resto.isNotEmpty) {
              partes.add(
                pw.TextSpan(
                  text: _escrever(resto),
                  style: _estilo(tamanho, false, cor),
                ),
              );
            }
            return '';
          },
        );
    return pw.RichText(
      lineSplitter: _palavras,
      text: pw.TextSpan(children: partes),
    );
  }

  // ---------------------------------------------------------------- páginas

  /// O rodapé de todas as páginas: o que é e em que página está.
  pw.Widget rodape(pw.Context pagina, String oQue) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: texto(oQue, tamanho: 9, cor: Cores.tinta2, linhas: 1),
        ),
        pw.SizedBox(width: 10),
        texto(
          'Página ${pagina.pageNumber} de ${pagina.pagesCount}',
          tamanho: 9,
          cor: Cores.tinta2,
        ),
      ],
    ),
  );

  static double _altura(pw.Context pagina, pw.Widget peca) {
    peca.layout(pagina, pw.BoxConstraints(maxWidth: largura));
    return peca.box!.height;
  }

  /// As [pecas] em um bloco, que não se divide na virada da página. Se o bloco
  /// não cabe em uma página, elas ficam soltas.
  static List<pw.Widget> juntar(
    pw.Context pagina,
    List<pw.Widget> pecas, {
    double ate = _cabeNaPagina,
  }) {
    final bloco = pw.Inseparable(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: pecas,
      ),
    );
    return _altura(pagina, bloco) <= ate ? [bloco] : pecas;
  }

  /// Encolhe o que for mais alto que uma página. Uma peça dessas trava a
  /// montagem do PDF.
  static List<pw.Widget> caber(pw.Context pagina, List<pw.Widget> pecas) => [
    for (final p in pecas)
      switch (_altura(pagina, p)) {
        <= _cabeNaPagina => p,
        final altura => pw.SizedBox(
          height: _cabeNaPagina,
          child: pw.FittedBox(
            alignment: pw.Alignment.topLeft,
            // Mais larga na mesma medida: encolhida, ocupa a linha inteira.
            child: pw.SizedBox(
              width: largura * altura / _cabeNaPagina,
              child: p,
            ),
          ),
        ),
      },
  ];

  /// Um assunto: o título com a [marca] dele, as [frases] e o [corpo]. O
  /// comprido passa para a página seguinte, mas o título leva junto o começo
  /// da lista e a última linha nunca vai sozinha.
  List<pw.Widget> assunto(
    pw.Context pagina,
    String titulo, {
    pw.Widget? marca,
    List<String> frases = const [],
    List<pw.Widget> corpo = const [],
  }) {
    final comeco = pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.SizedBox(height: 24),
        pw.Container(height: 0.8, color: Cores.linha),
        pw.SizedBox(height: 18),
        pw.Row(
          children: [
            if (marca != null) ...[marca, pw.SizedBox(width: 9)],
            pw.Expanded(child: texto(titulo, tamanho: 19, forte: true)),
          ],
        ),
        for (final f in frases) ...[pw.SizedBox(height: 7), frase(f)],
        if (corpo.isNotEmpty) pw.SizedBox(height: 14),
      ],
    );
    final pecas = [comeco, ...corpo];
    final inteiro = juntar(pagina, pecas, ate: _naoDivide);
    if (inteiro.length == 1) {
      return inteiro;
    }
    final fim = math.max(4, pecas.length - 2);
    return [
      ...juntar(pagina, pecas.take(4).toList()),
      ...pecas.take(fim).skip(4),
      if (pecas.length > fim) ...juntar(pagina, pecas.skip(fim).toList()),
    ];
  }

  // ----------------------------------------------------------------- listas

  /// Uma linha de lista, com uma célula para cada uma das [colunas]. Sem
  /// `pw.Table`, que mede a tabela inteira de novo a cada página: com quatro
  /// mil gastos eram vinte segundos.
  pw.Widget linha(List<Coluna> colunas, List<pw.Widget> celulas) =>
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 5.5),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(width: 0.6, color: Cores.linha)),
        ),
        child: _celulas(colunas, celulas),
      );

  static pw.Widget _celulas(List<Coluna> colunas, List<pw.Widget> celulas) =>
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final (i, c) in colunas.indexed) ...[
            if (i > 0) pw.SizedBox(width: 10),
            switch (c.largura) {
              null => pw.Expanded(child: celulas[i]),
              final largura => pw.SizedBox(width: largura, child: celulas[i]),
            },
          ],
        ],
      );

  /// Os títulos das [colunas] de uma lista.
  pw.Widget cabecalho(List<Coluna> colunas) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 5),
    child: _celulas(colunas, [
      for (final c in colunas)
        texto(
          c.titulo,
          tamanho: 9.5,
          cor: Cores.tinta2,
          alinhar: c.numero ? pw.TextAlign.right : pw.TextAlign.left,
        ),
    ]),
  );

  /// A última conta de uma lista, com um traço em cima, como no papel.
  pw.Widget total(String nome, String valor) => pw.Container(
    padding: const pw.EdgeInsets.only(top: 7),
    decoration: const pw.BoxDecoration(
      border: pw.Border(top: pw.BorderSide(width: 0.9, color: Cores.tinta2)),
    ),
    child: pw.Row(
      children: [
        pw.Expanded(child: texto(nome, tamanho: 13, forte: true)),
        this.valor(valor, tamanho: 13),
      ],
    ),
  );

  /// O texto principal de uma linha com um detalhe menor embaixo.
  /// O [alerta] sai em vermelho.
  pw.Widget comDetalhe(
    String principal, {
    List<String> detalhes = const [],
    String? alerta,
    bool forte = true,
    double tamanho = 11,
  }) {
    pw.Widget menor(String detalhe, PdfColor cor) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 1.5),
      child: texto(detalhe, tamanho: tamanho - 1.5, cor: cor),
    );
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        texto(principal, tamanho: tamanho, forte: forte),
        for (final d in detalhes)
          if (d.isNotEmpty) menor(d, Cores.tinta2),
        if (alerta != null) menor(alerta, Cores.cereja),
      ],
    );
  }

  /// Um valor no fim da linha. O que não cabe na coluna encolhe, em vez de
  /// quebrar no meio do número.
  pw.Widget valor(
    String valor, {
    bool forte = true,
    double tamanho = 11,
    PdfColor cor = Cores.tinta,
  }) => valor.isEmpty
      ? pw.SizedBox()
      : pw.Align(
          alignment: pw.Alignment.topRight,
          heightFactor: 1,
          child: pw.FittedBox(
            fit: pw.BoxFit.scaleDown,
            child: texto(valor, forte: forte, tamanho: tamanho, cor: cor),
          ),
        );
}
