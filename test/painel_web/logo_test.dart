import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/painel_web/app_instalavel.dart';
import 'package:caderno_fazenda/painel_web/logo.dart';
import 'package:test/test.dart';

const _assets = 'lib/painel_web/assets';

/// Largura e altura gravadas no começo do PNG.
({int largura, int altura}) _tamanho(String arquivo) {
  final bytes = File('$_assets/icones/$arquivo').readAsBytesSync();
  expect(bytes.sublist(1, 4), ascii.encode('PNG'), reason: arquivo);
  final dados = ByteData.sublistView(bytes);
  return (largura: dados.getUint32(16), altura: dados.getUint32(20));
}

void main() {
  test('a logo das telas é o mesmo desenho do logo.svg', () {
    // Os ícones do app saem do logo.svg: mudar um lado só deixaria o ícone do
    // celular diferente do menu.
    final svg = File('$_assets/logo.svg').readAsStringSync();
    final desenho = RegExp(r' d="([^"]+)"').firstMatch(svg)!.group(1);
    expect(desenho, contornoDaLogo);
    expect(svg, contains('viewBox="0 0 324.8 284.4"'));
    expect(
      logoSystemAgro(classe: 'x'),
      allOf(contains('viewBox="0 0 324.8 284.4"'), contains('aria-hidden')),
    );
  });

  test('cada ícone do app existe no tamanho que o app instalado pede', () {
    final manifesto = jsonDecode(manifestoDoApp) as Map<String, Object?>;
    final icones = (manifesto['icons']! as List).cast<Map<String, Object?>>();
    expect(icones.map((i) => i['purpose']), contains('maskable'));
    for (final icone in icones) {
      final arquivo = (icone['src']! as String).split('/').last;
      final (:largura, :altura) = _tamanho(arquivo);
      expect('${largura}x$altura', icone['sizes'], reason: arquivo);
    }
    // O iPhone usa este, e não o do manifesto.
    expect(_tamanho('icone-apple-180.png'), (largura: 180, altura: 180));
  });

  test('o gerador do APK baixa ícones que existem', () {
    final script = File('deploy/apk/gerar_apk.sh').readAsStringSync();
    final modelo = File('deploy/apk/twa-manifest.modelo.json')
        .readAsStringSync();
    final pedidos = RegExp(r'icone-[a-z0-9-]+\.png')
        .allMatches('$script\n$modelo')
        .map((m) => m.group(0)!)
        .toSet();
    expect(pedidos, isNotEmpty);
    for (final arquivo in pedidos) {
      expect(File('$_assets/icones/$arquivo').existsSync(), isTrue);
    }
  });
}
