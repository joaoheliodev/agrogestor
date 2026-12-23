/// Desenha o cafezal visto de cima da tela inicial
/// (`lib/painel_web/assets/cafezal.svg`).
///
/// Rodar da raiz do repositório: `dart run tool/gerar_cafezal.dart`
///
/// O desenho segue a fazenda: cada talhão tem as ruas de café paralelas à
/// mesma curva de nível, com a distância entre ruas sempre igual, e os
/// carreadores passam entre os talhões. Cada rua é uma linha só com traços de
/// tamanho zero e ponta redonda, então milhares de pés cabem num arquivo leve.
library;

import 'dart:io';
import 'dart:math';

typedef Ponto = ({double x, double y});

/// Um talhão: o contorno, a curva de nível que as ruas acompanham e a cara
/// dos pés (idade da lavoura).
class Talhao {
  final List<Ponto> contorno;

  /// Curva que as ruas acompanham, como uma soma de ondas.
  final double angulo;
  final double onda;
  final double comprimentoDaOnda;
  final double fase;

  final double entreRuas;
  final double entrePes;
  final double pe;
  final String chao;
  final (String, String, String) folhas;

  const Talhao({
    required this.contorno,
    required this.angulo,
    this.onda = 34,
    this.comprimentoDaOnda = 520,
    this.fase = 0,
    this.entreRuas = 19,
    this.entrePes = 9.5,
    this.pe = 11.5,
    this.chao = terra,
    this.folhas = adulto,
  });
}

const terra = '#7b4a34';
const terraEscura = '#6d402d';
const terraClara = '#8a563c';

/// Sombra, copa e luz de cada pé.
const adulto = ('#3a2c1d', '#2f5c36', '#47773f');
const fechado = ('#33291b', '#27512f', '#3a6a38');
const novo = ('#5a3a24', '#4c7a3d', '#6f9650');

const largura = 1600.0;
const altura = 1000.0;

List<Ponto> poligono(List<(double, double)> cantos) => [
  for (final (x, y) in cantos) (x: x, y: y),
];

/// Arredonda os cantos (corte de Chaikin).
List<Ponto> arredondar(List<Ponto> pontos, {int vezes = 4}) {
  var atual = pontos;
  for (var v = 0; v < vezes; v++) {
    final f = v == 0 ? 0.16 : 0.25;
    atual = [
      for (var i = 0; i < atual.length; i++) ...[
        _entre(atual[i], atual[(i + 1) % atual.length], f),
        _entre(atual[i], atual[(i + 1) % atual.length], 1 - f),
      ],
    ];
  }
  return atual;
}

Ponto _entre(Ponto a, Ponto b, double f) =>
    (x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f);

bool dentro(List<Ponto> contorno, Ponto p) {
  var sim = false;
  for (var i = 0, j = contorno.length - 1; i < contorno.length; j = i++) {
    final a = contorno[i];
    final b = contorno[j];
    if ((a.y > p.y) != (b.y > p.y) &&
        p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) {
      sim = !sim;
    }
  }
  return sim;
}

double distanciaDaBorda(List<Ponto> contorno, Ponto p) {
  var menor = double.infinity;
  for (var i = 0; i < contorno.length; i++) {
    final a = contorno[i];
    final b = contorno[(i + 1) % contorno.length];
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    final t = (((p.x - a.x) * dx + (p.y - a.y) * dy) / (dx * dx + dy * dy))
        .clamp(0.0, 1.0);
    final ex = p.x - (a.x + dx * t);
    final ey = p.y - (a.y + dy * t);
    menor = min(menor, sqrt(ex * ex + ey * ey));
  }
  return menor;
}

String _n(double v) => v.round().toString();

/// As ruas do talhão, já cortadas no contorno.
String ruas(Talhao t, List<Ponto> contorno) {
  final cx = contorno.map((p) => p.x).reduce((a, b) => a + b) / contorno.length;
  final cy = contorno.map((p) => p.y).reduce((a, b) => a + b) / contorno.length;
  final raio = contorno
      .map((p) => sqrt(pow(p.x - cx, 2) + pow(p.y - cy, 2)))
      .reduce(max);
  final c = cos(t.angulo);
  final s = sin(t.angulo);

  // A curva base, em coordenadas do talhão: v = onda * sen(...).
  double base(double u) =>
      t.onda * sin(2 * pi * u / t.comprimentoDaOnda + t.fase) +
      t.onda *
          0.12 *
          sin(2 * pi * u / (t.comprimentoDaOnda * 0.43) + t.fase * 2);

  final curva = [
    for (var u = -raio * 1.4; u <= raio * 1.4; u += 5) (x: u, y: base(u)),
  ];
  // Longe da curva base as ruas se cruzariam nas dobras: vale só o pé que está
  // mesmo a essa distância dela (é onde as ruas se encontram na lavoura).
  bool cruzaOutraRua(double pu, double pv, double d) {
    final limite = pow(max(0, d.abs() - 1.2), 2);
    return curva.any((c) => pow(c.x - pu, 2) + pow(c.y - pv, 2) < limite);
  }

  final caminhos = StringBuffer();
  final quantas = (raio * 1.25 / t.entreRuas).ceil();
  for (var k = -quantas; k <= quantas; k++) {
    final trecho = <Ponto>[];
    void fechar() {
      if (trecho.length > 2) {
        caminhos.write(_caminho(trecho));
      }
      trecho.clear();
    }

    for (var u = -raio * 1.1; u <= raio * 1.1; u += 4) {
      // Deslocar pela normal mantém a mesma distância entre as ruas.
      final inclinacao = (base(u + 1) - base(u - 1)) / 2;
      final norma = sqrt(1 + inclinacao * inclinacao);
      final d = k * t.entreRuas;
      final pu = u - inclinacao / norma * d;
      final pv = base(u) + d / norma;
      final p = (x: cx + pu * c - pv * s, y: cy + pu * s + pv * c);
      if (dentro(contorno, p) &&
          distanciaDaBorda(contorno, p) > t.pe / 2 + 2 &&
          !cruzaOutraRua(pu, pv, d)) {
        trecho.add(p);
      } else {
        fechar();
      }
    }
    fechar();
  }
  return caminhos.toString();
}

/// Um ponto a cada 28 unidades basta: só os pés aparecem, não a linha.
String _caminho(List<Ponto> pontos) {
  final escolhidos = [
    for (var i = 0; i < pontos.length; i += 7) pontos[i],
    if ((pontos.length - 1) % 7 != 0) pontos.last,
  ];
  final buffer = StringBuffer('M${_n(escolhidos[0].x)} ${_n(escolhidos[0].y)}');
  var antes = escolhidos[0];
  for (final p in escolhidos.skip(1)) {
    final dx = p.x.round() - antes.x.round();
    final dy = p.y.round() - antes.y.round();
    buffer.write('l$dx${dy < 0 ? '' : ' '}$dy');
    antes = p;
  }
  return buffer.toString();
}

String _contornoSvg(List<Ponto> pontos) =>
    '${pontos.map((p) => '${_n(p.x)} ${_n(p.y)}').join('L').replaceFirst('', 'M')}Z';

/// A mata que sobra na beira: copas de tamanhos diferentes.
String mata(Random sorte, List<Ponto> contorno, int copas) {
  final buffer = StringBuffer('<g fill="#1e3a26">');
  final luz = StringBuffer('<g fill="#2f5636">');
  final caixaX = contorno.map((p) => p.x);
  final caixaY = contorno.map((p) => p.y);
  final x0 = caixaX.reduce(min), x1 = caixaX.reduce(max);
  final y0 = caixaY.reduce(min), y1 = caixaY.reduce(max);
  var feitas = 0;
  while (feitas < copas) {
    final p = (
      x: x0 + sorte.nextDouble() * (x1 - x0),
      y: y0 + sorte.nextDouble() * (y1 - y0),
    );
    if (!dentro(contorno, p)) {
      continue;
    }
    final r = 11 + sorte.nextDouble() * 15;
    buffer.write('<circle cx="${_n(p.x)}" cy="${_n(p.y)}" r="${_n(r)}"/>');
    luz.write(
      '<circle cx="${_n(p.x - r * 0.22)}" cy="${_n(p.y - r * 0.26)}" r="${_n(r * 0.62)}"/>',
    );
    feitas++;
  }
  return '$buffer</g>$luz</g>';
}

/// A sede: o terreiro com o café secando, o galpão, a casa e o pomar.
String sede(Random sorte) {
  final buffer = StringBuffer(
    mata(
      sorte,
      poligono([
        (1396, -34),
        (1640, -34),
        (1640, 276),
        (1606, 262),
        (1594, 34),
        (1420, 2),
      ]),
      62,
    ),
  );
  buffer.write('<g transform="translate(1392 74) rotate(8)">');
  String caixa(num x, num y, num l, num a, String cor) =>
      '<rect x="$x" y="$y" width="$l" height="$a" fill="$cor"/>';
  // Terreiro de cimento com três lotes, rastelados.
  buffer.write(caixa(0, 34, 150, 118, '#dccfb9'));
  for (final (y, cor, risco) in [
    (42, '#8e3126', '#7a271e'),
    (79, '#a8623a', '#94522e'),
    (116, '#6d402b', '#5c3422'),
  ]) {
    buffer
      ..write(caixa(8, y, 134, 29, cor))
      ..write(
        '<path stroke="$risco" stroke-width="1.6" d="${[for (var x = 13; x < 142; x += 6) 'M$x ${y + 1}v27'].join()}"/>',
      );
  }
  // Galpão de zinco e casa de telha: duas águas cada um, com a sombra.
  void telhado(num x, num y, num l, num a, String claro, String escuro) {
    buffer
      ..write(caixa(x + 4, y + 5, l, a, '#6d4a33'))
      ..write(caixa(x, y, l, a / 2, claro))
      ..write(caixa(x, y + a / 2, l, a / 2, escuro));
  }

  telhado(14, -44, 104, 56, '#c9c8c2', '#a9a8a2');
  telhado(134, -38, 46, 40, '#b0593d', '#8f4430');
  buffer.write('</g>');
  return buffer.toString();
}

void main(List<String> argumentos) {
  final sorte = Random(7);
  final talhoes = <Talhao>[
    Talhao(
      contorno: poligono([
        (-60, -60),
        (400, -60),
        (452, 210),
        (300, 372),
        (-60, 330),
      ]),
      angulo: -0.32,
      fase: 0.6,
    ),
    Talhao(
      contorno: poligono([
        (428, -60),
        (905, -60),
        (872, 262),
        (640, 330),
        (480, 214),
      ]),
      angulo: 0.2,
      fase: 2.1,
      chao: terraEscura,
      folhas: fechado,
      onda: 40,
    ),
    Talhao(
      contorno: poligono([
        (-60, 360),
        (296, 402),
        (470, 238),
        (628, 356),
        (590, 640),
        (330, 712),
        (-60, 640),
      ]),
      angulo: 0.1,
      fase: 4.0,
      onda: 46,
      comprimentoDaOnda: 620,
    ),
    Talhao(
      contorno: poligono([
        (660, 356),
        (880, 292),
        (1130, 360),
        (1172, 600),
        (900, 690),
        (622, 640),
      ]),
      angulo: -0.5,
      fase: 1.2,
      onda: 38,
      comprimentoDaOnda: 560,
      folhas: fechado,
    ),
    Talhao(
      contorno: poligono([
        (935, -60),
        (1330, -60),
        (1372, 180),
        (1150, 330),
        (904, 262),
      ]),
      angulo: 0.62,
      fase: 0.2,
      entrePes: 11,
      pe: 8.5,
      chao: terraClara,
      folhas: novo,
    ),
    Talhao(
      contorno: poligono([
        (1160, 362),
        (1388, 268),
        (1660, 306),
        (1660, 566),
        (1200, 606),
      ]),
      angulo: 0.24,
      fase: 3.1,
      onda: 42,
      chao: terraEscura,
    ),
    Talhao(
      contorno: poligono([
        (-60, 672),
        (326, 744),
        (596, 670),
        (640, 1060),
        (-60, 1060),
      ]),
      angulo: -0.2,
      fase: 5.2,
      folhas: fechado,
      chao: terraEscura,
    ),
    Talhao(
      contorno: poligono([
        (628, 672),
        (902, 722),
        (1176, 632),
        (1240, 1060),
        (672, 1060),
      ]),
      angulo: 0.36,
      fase: 2.7,
      onda: 44,
      comprimentoDaOnda: 600,
    ),
    Talhao(
      contorno: poligono([
        (1206, 636),
        (1660, 592),
        (1660, 1060),
        (1272, 1060),
      ]),
      angulo: -0.66,
      fase: 1.9,
      entrePes: 11,
      pe: 8.5,
      chao: terraClara,
      folhas: novo,
    ),
  ];

  final svg = StringBuffer(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${_n(largura)} ${_n(altura)}">'
    '<rect width="${_n(largura)}" height="${_n(altura)}" fill="#c39a78"/>',
  );
  final defs = StringBuffer();
  final corpo = StringBuffer();
  for (final (i, t) in talhoes.indexed) {
    final contorno = arredondar(t.contorno);
    corpo.write('<path fill="${t.chao}" d="${_contornoSvg(contorno)}"/>');
    defs.write('<path id="r$i" d="${ruas(t, contorno)}"/>');
    final (sombra, copa, luz) = t.folhas;
    final traco = '0 ${t.entrePes}';
    corpo.write(
      '<g fill="none" stroke-linecap="round" stroke-dasharray="$traco">'
      '<use href="#r$i" stroke="$sombra" stroke-width="${t.pe}" transform="translate(1.8 2.4)"/>'
      '<use href="#r$i" stroke="$copa" stroke-width="${t.pe}"/>'
      // A luz tem outro passo: nenhum pé fica igual ao vizinho.
      '<use href="#r$i" stroke="$luz" stroke-width="${(t.pe * 0.52).toStringAsFixed(1)}" stroke-dasharray="0 ${(t.entrePes * 1.37).toStringAsFixed(1)}" transform="translate(-1.4 -1.7)"/>'
      '</g>',
    );
  }
  svg
    ..write('<defs>$defs</defs>')
    ..write(corpo)
    ..write(sede(sorte))
    ..write('</svg>\n');
  final destino = File(
    argumentos.isEmpty ? 'lib/painel_web/assets/cafezal.svg' : argumentos.first,
  );
  destino.writeAsStringSync(svg.toString());
  stdout.writeln(
    '${destino.path}: ${(svg.length / 1024).toStringAsFixed(1)} KB',
  );
}
