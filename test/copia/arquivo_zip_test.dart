import 'dart:convert';
import 'dart:typed_data';

import 'package:caderno_fazenda/copia/arquivo_zip.dart';
import 'package:test/test.dart';

void main() {
  Uint8List zipDeTeste() {
    final zip = EscritorZip(quando: DateTime(2026, 12, 23, 10, 30));
    zip
      ..escreverTexto('LEIA-ME.txt', 'Café, talhão e pulverização')
      ..escreverTexto('vazio.csv', '');
    final grande = zip.abrir('grande.csv');
    for (var i = 0; i < 2000; i++) {
      grande.escrever(utf8.encode('linha $i,valor\r\n'));
    }
    grande.concluir();
    return zip.terminar();
  }

  test('o que foi escrito volta igual, com acento e aos pedaços', () {
    final lidos = lerZip(zipDeTeste());
    expect(lidos.keys, ['LEIA-ME.txt', 'vazio.csv', 'grande.csv']);
    expect(utf8.decode(lidos['LEIA-ME.txt']!), 'Café, talhão e pulverização');
    expect(lidos['vazio.csv'], isEmpty);
    final linhas = const LineSplitter().convert(
      utf8.decode(lidos['grande.csv']!),
    );
    expect(linhas, hasLength(2000));
    expect(linhas.last, 'linha 1999,valor');
  });

  test('arquivo cortado, estragado ou que não é .zip é recusado', () {
    final zip = zipDeTeste();
    expect(
      () => lerZip(Uint8List.sublistView(zip, 0, zip.length ~/ 2)),
      throwsFormatException,
    );
    expect(() => lerZip(Uint8List(0)), throwsFormatException);
    expect(
      () => lerZip(utf8.encode('isto é um texto qualquer, não um zip')),
      throwsFormatException,
    );
    // Um byte trocado no meio do conteúdo.
    final mexido = Uint8List.fromList(zip);
    mexido[60] ^= 0xFF;
    expect(() => lerZip(mexido), throwsA(isA<Exception>()));
  });

  test('não deixa abrir um arquivo com outro ainda aberto', () {
    final zip = EscritorZip()..abrir('um.csv');
    expect(() => zip.abrir('dois.csv'), throwsStateError);
    expect(zip.terminar, throwsStateError);
  });
}
