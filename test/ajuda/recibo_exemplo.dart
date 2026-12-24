import 'dart:convert';
import 'dart:typed_data';

/// Um PNG de verdade, de 1 ponto, com [marca] no fim para diferenciar uma foto
/// da outra. [tamanho] completa com zeros.
Uint8List fotoDeTeste([int marca = 0, int? tamanho]) {
  final png = base64.decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
    'WjR9awAAAABJRU5ErkJggg==',
  );
  return Uint8List(tamanho ?? png.length + 1)
    ..setAll(0, png)
    ..last = marca;
}
