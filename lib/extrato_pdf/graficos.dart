/// Os desenhos do PDF: o sinal de cada assunto e os gráficos.
///
/// O papel não tem onde passar o mouse: cada barra e cada coluna leva o valor
/// escrito ao lado.
library;

import 'dart:math' as math;

import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/extrato_pdf/extrato_da_dona.dart';
import 'package:caderno_fazenda/extrato_pdf/folha.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// O desenho de um [Sinal]. Cada um tem a sua forma: impresso em preto e
/// branco, a cor não aparece.
pw.Widget desenhoDoSinal(Sinal sinal, {double tamanho = 20}) => pw.CustomPaint(
  size: PdfPoint(tamanho, tamanho),
  painter: (papel, medida) {
    final u = medida.x / 20;
    void forma(PdfColor cor, List<(double, double)> pontos) {
      papel
        ..setFillColor(cor)
        ..setStrokeColor(cor)
        ..setLineJoin(PdfLineJoin.round)
        ..setLineWidth(2 * u)
        ..moveTo(pontos.first.$1 * u, pontos.first.$2 * u);
      for (final (x, y) in pontos.skip(1)) {
        papel.lineTo(x * u, y * u);
      }
      papel.fillAndStrokePath(close: true);
    }

    void exclamacao(PdfColor cor, double topo, double base) => papel
      ..setStrokeColor(cor)
      ..setLineCap(PdfLineCap.round)
      ..setLineWidth(2.3 * u)
      ..drawLine(10 * u, topo * u, 10 * u, base * u)
      ..strokePath()
      ..setFillColor(cor)
      ..drawEllipse(10 * u, (base - 3.5) * u, 1.35 * u, 1.35 * u)
      ..fillPath();

    switch (sinal) {
      case Sinal.certo:
        papel
          ..setFillColor(Cores.folha)
          ..drawEllipse(10 * u, 10 * u, 9.5 * u, 9.5 * u)
          ..fillPath()
          ..setStrokeColor(Cores.papel)
          ..setLineCap(PdfLineCap.round)
          ..setLineJoin(PdfLineJoin.round)
          ..setLineWidth(2.2 * u)
          ..moveTo(5.6 * u, 10 * u)
          ..lineTo(8.8 * u, 6.8 * u)
          ..lineTo(14.6 * u, 13.2 * u)
          ..strokePath();
      case Sinal.atencao:
        forma(Cores.amarelo, const [(10, 18), (1.6, 2.4), (18.4, 2.4)]);
        exclamacao(Cores.tinta, 13, 8.3);
      case Sinal.resolver:
        // Oito lados, como a placa de "pare".
        forma(Cores.cereja, [
          for (var i = 0; i < 8; i++)
            (
              10 + 8.8 * math.cos(math.pi / 8 + i * math.pi / 4),
              10 + 8.8 * math.sin(math.pi / 8 + i * math.pi / 4),
            ),
        ]);
        exclamacao(Cores.papel, 14.5, 9);
    }
  },
);

/// Uma barra deitada de [parte] (0 a 1) do espaço que tiver, com a ponta
/// arredondada.
pw.Widget barra(double parte, {PdfColor cor = Cores.folha}) => pw.CustomPaint(
  size: const PdfPoint(double.infinity, 13),
  painter: (papel, medida) {
    final largura = math.max(medida.x * parte.clamp(0, 1), 1.5);
    final raio = math.min(3.0, largura / 2);
    papel
      ..setFillColor(cor)
      ..moveTo(0, 0)
      ..lineTo(largura - raio, 0)
      ..curveTo(largura, 0, largura, 0, largura, raio)
      ..lineTo(largura, medida.y - raio)
      ..curveTo(largura, medida.y, largura, medida.y, largura - raio, medida.y)
      ..lineTo(0, medida.y)
      ..closePath()
      ..fillPath();
  },
);

/// Uma linha do gráfico de barras: o [valor] escrito ao lado da barra e, se
/// tiver, outro [depois] dele.
typedef Barra = ({String nome, double valor, String escrito, String? depois});

/// Uma linha com nome, barra e valor para cada uma das [barras]. A barra
/// inteira é a do maior valor.
List<pw.Widget> linhasComBarra(Folha folha, List<Barra> barras) {
  final maior = barras.fold(0.0, (m, b) => math.max(m, b.valor));
  return [
    for (final b in barras)
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 5),
        child: pw.Row(
          children: [
            pw.SizedBox(width: 148, child: folha.texto(b.nome, tamanho: 11.5)),
            pw.SizedBox(width: 10),
            pw.Expanded(child: barra(maior <= 0 ? 0 : b.valor / maior)),
            pw.SizedBox(width: 10),
            pw.SizedBox(
              width: 86,
              child: folha.valor(b.escrito, tamanho: 11.5),
            ),
            if (b.depois case final depois?) ...[
              pw.SizedBox(width: 10),
              pw.SizedBox(
                width: 86,
                child: folha.valor(depois, forte: false, cor: Cores.tinta2),
              ),
            ],
          ],
        ),
      ),
  ];
}

/// Uma parte de um total, com a cor dela.
typedef Parte = ({String nome, double valor, PdfColor cor});

/// O total dividido em uma barra só, com cada parte escrita embaixo.
pw.Widget barraDividida(Folha folha, List<Parte> partes) {
  final comValor = [
    for (final p in partes)
      if (p.valor > 0) p,
  ];
  final total = comValor.fold(0.0, (s, p) => s + p.valor);
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      if (comValor.length > 1)
        pw.CustomPaint(
          size: const PdfPoint(double.infinity, 18),
          painter: (papel, medida) {
            const vao = 2.0;
            final largura = medida.x - vao * (comValor.length - 1);
            var x = 0.0;
            for (final p in comValor) {
              // A parte pequena não some.
              final esta = math.max(largura * p.valor / total, 2.0);
              papel
                ..setFillColor(p.cor)
                ..drawRect(x, 0, math.min(esta, medida.x - x), medida.y)
                ..fillPath();
              x += esta + vao;
            }
          },
        ),
      if (comValor.length > 1) pw.SizedBox(height: 6),
      for (final p in comValor)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
            children: [
              if (comValor.length > 1) ...[
                pw.Container(width: 11, height: 11, color: p.cor),
                pw.SizedBox(width: 9),
              ],
              pw.Expanded(child: folha.texto(p.nome, tamanho: 12)),
              folha.valor(reais(p.valor), tamanho: 12),
            ],
          ),
        ),
    ],
  );
}

/// Quanto do total já saiu, quanto está em cheque e quanto falta.
pw.Widget comoEstaPago(Folha folha, ExtratoDeGastos extrato) =>
    extrato.chequesPorCair == 0 && extrato.faltaPagar == 0
    ? folha.frase('Tudo isso já foi pago.', tamanho: 14)
    : barraDividida(folha, [
        (nome: 'Já foi pago', valor: extrato.pago, cor: Cores.folha),
        (
          nome: 'Pago em cheque que ninguém descontou ainda',
          valor: extrato.chequesPorCair,
          cor: Cores.folhaApagada,
        ),
        (nome: 'Falta pagar', valor: extrato.faltaPagar, cor: Cores.amarelo),
      ]);

/// Um valor curto para caber embaixo de uma coluna: "850", "2,4 mil",
/// "38 mil", "1,2 mi".
String valorCurto(double valor) {
  if (valor >= 999500) {
    return '${quantidadeBr(valor / 1000000, 1)} mi';
  }
  if (valor >= 9950) {
    return '${(valor / 1000).round()} mil';
  }
  return valor >= 999.5
      ? '${quantidadeBr(valor / 1000, 1)} mil'
      : '${valor.round()}';
}

/// Uma coluna para cada mês (ou ano), com o valor embaixo do nome. As do
/// período escolhido são mais escuras. [media] vira uma linha tracejada.
pw.Widget colunasDoTempo(
  Folha folha,
  List<GastoDoTempo> tempo, {
  double? media,
  double altura = 130,
}) {
  const ladoDaMedia = 56.0;
  final maior = [for (final t in tempo) t.valor, ?media].reduce(math.max);
  double alturaDe(double valor) => maior <= 0 ? 0 : altura * valor / maior;

  final colunas = pw.Column(
    children: [
      pw.CustomPaint(
        size: PdfPoint(double.infinity, altura),
        painter: (papel, medida) {
          final vaga = medida.x / tempo.length;
          final largura = math.min(24.0, vaga * 0.62);
          for (final (i, t) in tempo.indexed) {
            final x = vaga * i + (vaga - largura) / 2;
            final y = alturaDe(t.valor);
            if (y <= 0) {
              continue;
            }
            final raio = math.min(3.0, y / 2);
            papel
              ..setFillColor(t.doPeriodo ? Cores.folha : Cores.folhaApagada)
              ..moveTo(x, 0)
              ..lineTo(x, y - raio)
              ..curveTo(x, y, x, y, x + raio, y)
              ..lineTo(x + largura - raio, y)
              ..curveTo(x + largura, y, x + largura, y, x + largura, y - raio)
              ..lineTo(x + largura, 0)
              ..closePath()
              ..fillPath();
          }
          papel
            ..setStrokeColor(Cores.tinta2)
            ..setLineWidth(0.8)
            ..drawLine(0, 0, medida.x, 0)
            ..strokePath();
          if (media != null) {
            papel
              ..setLineWidth(1.4)
              ..setLineDashPattern(const [5, 3])
              ..drawLine(0, alturaDe(media), medida.x, alturaDe(media))
              ..strokePath()
              ..setLineDashPattern();
          }
        },
      ),
      pw.SizedBox(height: 5),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final t in tempo)
            pw.Expanded(
              child: pw.Column(
                children: [
                  folha.texto(
                    t.nome,
                    tamanho: 9.5,
                    forte: t.doPeriodo,
                    alinhar: pw.TextAlign.center,
                  ),
                  pw.SizedBox(height: 1.5),
                  folha.texto(
                    valorCurto(t.valor),
                    tamanho: 9,
                    forte: t.doPeriodo,
                    cor: t.doPeriodo ? Cores.tinta : Cores.tinta2,
                    alinhar: pw.TextAlign.center,
                  ),
                ],
              ),
            ),
        ],
      ),
    ],
  );
  if (media == null) {
    return colunas;
  }
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(child: colunas),
      pw.SizedBox(
        width: ladoDaMedia,
        height: altura + 14,
        child: pw.Stack(
          children: [
            pw.Positioned(
              left: 6,
              // Alinhado com o tracejado, que pode estar rente ao topo.
              top: math.max(0, altura - alturaDe(media) - 7),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  folha.texto('média', tamanho: 9.5, cor: Cores.tinta2),
                  folha.texto(valorCurto(media), tamanho: 9.5, forte: true),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
