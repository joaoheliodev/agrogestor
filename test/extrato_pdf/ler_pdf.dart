import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/extrato_pdf/folha.dart';

/// As letras do PDF, da mesma pasta que vai para o servidor.
final LetrasDoPdf letrasDeTeste = (normal: _letra('400'), forte: _letra('700'));

Uint8List _letra(String peso) =>
    File('lib/painel_web/assets/fonts/atkinson-hyperlegible-next-$peso.ttf')
        .readAsBytesSync();

/// O texto de cada página de um PDF feito aqui, na ordem em que foi escrito.
///
/// O alto da página e o rodapé são escritos antes do meio. Entre uma palavra e
/// outra vai um espaço só.
List<String> textoDasPaginas(Uint8List pdf) {
  final objetos = {
    for (final m in RegExp(
      r'(\d+) 0 obj\s*(.*?)endobj',
      dotAll: true,
    ).allMatches(latin1.decode(pdf)))
      int.parse(m[1]!): m[2]!,
  };
  String fluxo(int numero) {
    final objeto = objetos[numero]!;
    final tamanho = int.parse(RegExp(r'/Length (\d+)').firstMatch(objeto)![1]!);
    final inicio = RegExp(r'stream\r?\n').firstMatch(objeto)!.end;
    return latin1.decode(
      zlib.decode(latin1.encode(objeto.substring(inicio, inicio + tamanho))),
    );
  }

  int referencia(String objeto, String nome) =>
      int.parse(RegExp('/$nome (\\d+) 0 R').firstMatch(objeto)![1]!);

  // Cada letra é guardada com o número da ordem em que apareceu.
  final letras = {
    for (final objeto in objetos.values)
      if (RegExp(r'/Type0/Name/(F\d+)').firstMatch(objeto) case final nome?)
        nome[1]!: {
          for (final m in RegExp(
            r'<([0-9A-F]{4})> <([0-9A-F]{4})>\n',
          ).allMatches(fluxo(referencia(objeto, 'ToUnicode'))))
            int.parse(m[1]!, radix: 16): int.parse(m[2]!, radix: 16),
        },
  };

  String ler(String desenho) {
    final palavras = <String>[];
    var atual = const <int, int>{};
    for (final m in RegExp(
      r'/(F\d+) [\d.]+ Tf|<([0-9a-f]+)>',
    ).allMatches(desenho)) {
      if (m[1] case final fonte?) {
        atual = letras[fonte]!;
        continue;
      }
      final codigos = m[2]!;
      palavras.add(
        String.fromCharCodes([
          for (var i = 0; i < codigos.length; i += 4)
            atual[int.parse(codigos.substring(i, i + 4), radix: 16)]!,
        ]),
      );
    }
    return palavras.join(' ').replaceAll('\u00a0', ' ');
  }

  final paginas = objetos.values.firstWhere((o) => o.contains('/Type/Pages'));
  final filhas = RegExp(r'/Kids\[(.*?)\]').firstMatch(paginas)![1]!;
  return [
    for (final m in RegExp(r'(\d+) 0 R').allMatches(filhas))
      ler(fluxo(referencia(objetos[int.parse(m[1]!)]!, 'Contents'))),
  ];
}
