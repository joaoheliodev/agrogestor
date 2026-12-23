/// Escreve e lê arquivos `.zip` só com o que o Dart já traz, para a cópia dos
/// dados não depender de um pacote que pode deixar de existir daqui a anos.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const _assinaturaLocal = 0x04034b50;
const _assinaturaCentral = 0x02014b50;
const _assinaturaFim = 0x06054b50;

/// Nomes em UTF-8.
const _nomesUtf8 = 0x0800;
const _compactado = 8;

/// Monta um `.zip` na memória, um arquivo por vez.
///
/// O conteúdo pode chegar aos pedaços: só o já compactado fica guardado, então
/// uma tabela grande não ocupa a memória inteira.
class EscritorZip {
  final _saida = BytesBuilder(copy: false);
  final _central = BytesBuilder(copy: false);
  final DateTime _quando;
  var _arquivos = 0;
  EntradaZip? _aberta;

  EscritorZip({DateTime? quando}) : _quando = quando ?? DateTime.now();

  /// Começa o arquivo [nome]. Chame [EntradaZip.concluir] antes do próximo.
  EntradaZip abrir(String nome) {
    if (_aberta != null) {
      throw StateError('Conclua o arquivo anterior antes de abrir "$nome".');
    }
    return _aberta = EntradaZip._(this, nome);
  }

  /// Escreve de uma vez o arquivo [nome] com o [texto].
  void escreverTexto(String nome, String texto) {
    abrir(nome)
      ..escrever(utf8.encode(texto))
      ..concluir();
  }

  void _guardar(EntradaZip entrada, Uint8List dados) {
    final nome = utf8.encode(entrada.nome);
    final inicio = _saida.length;
    final comum = ByteData(22)
      ..setUint16(0, _nomesUtf8, Endian.little)
      ..setUint16(2, _compactado, Endian.little)
      ..setUint16(4, _hora(_quando), Endian.little)
      ..setUint16(6, _dia(_quando), Endian.little)
      ..setUint32(8, entrada._crc.valor, Endian.little)
      ..setUint32(12, dados.length, Endian.little)
      ..setUint32(16, entrada._tamanho, Endian.little)
      ..setUint16(20, nome.length, Endian.little);
    final campos = comum.buffer.asUint8List();

    _saida
      ..add(_u32(_assinaturaLocal))
      ..add(_u16(20))
      ..add(campos)
      ..add(_u16(0))
      ..add(nome)
      ..add(dados);
    _central
      ..add(_u32(_assinaturaCentral))
      ..add(_u16(20))
      ..add(_u16(20))
      ..add(campos)
      // Campo extra, comentário, disco, atributos (dois) e onde começa.
      ..add(Uint8List(12))
      ..add(_u32(inicio))
      ..add(nome);
    _arquivos++;
    _aberta = null;
  }

  /// Fecha o arquivo e devolve o `.zip` pronto.
  Uint8List terminar() {
    if (_aberta != null) {
      throw StateError('Falta concluir "${_aberta!.nome}".');
    }
    final inicioCentral = _saida.length;
    final central = _central.takeBytes();
    _saida
      ..add(central)
      ..add(_u32(_assinaturaFim))
      ..add(Uint8List(4))
      ..add(_u16(_arquivos))
      ..add(_u16(_arquivos))
      ..add(_u32(central.length))
      ..add(_u32(inicioCentral))
      ..add(_u16(0));
    return _saida.takeBytes();
  }
}

/// Um arquivo sendo escrito dentro do `.zip`.
class EntradaZip {
  final EscritorZip _zip;
  final String nome;
  final _crc = _Crc32();
  final _compactados = BytesBuilder(copy: false);
  late final ByteConversionSink _compactador = ZLibEncoder(raw: true)
      .startChunkedConversion(_Coletor(_compactados.add));
  var _tamanho = 0;

  EntradaZip._(this._zip, this.nome);

  void escrever(List<int> pedaco) {
    _crc.somar(pedaco);
    _tamanho += pedaco.length;
    _compactador.add(pedaco);
  }

  void concluir() {
    _compactador.close();
    _zip._guardar(this, _compactados.takeBytes());
  }
}

/// Lê todos os arquivos de um `.zip`, conferindo se cada um chegou inteiro.
///
/// Lança [FormatException] se o arquivo não for um `.zip` ou estiver
/// estragado (um download cortado no meio, por exemplo).
Map<String, Uint8List> lerZip(Uint8List bytes) {
  final dados = ByteData.sublistView(bytes);
  var fim = bytes.length - 22;
  while (fim >= 0 && dados.getUint32(fim, Endian.little) != _assinaturaFim) {
    fim--;
  }
  if (fim < 0) {
    throw const FormatException(
      'O arquivo não é um .zip ou chegou pela metade.',
    );
  }
  final arquivos = <String, Uint8List>{};
  var p = dados.getUint32(fim + 16, Endian.little);
  final quantos = dados.getUint16(fim + 10, Endian.little);
  try {
    for (var i = 0; i < quantos; i++) {
      if (dados.getUint32(p, Endian.little) != _assinaturaCentral) {
        throw const FormatException('O índice do .zip está estragado.');
      }
      final metodo = dados.getUint16(p + 10, Endian.little);
      final crc = dados.getUint32(p + 16, Endian.little);
      final compactado = dados.getUint32(p + 20, Endian.little);
      final tamanho = dados.getUint32(p + 24, Endian.little);
      final nomeTam = dados.getUint16(p + 28, Endian.little);
      final extraTam = dados.getUint16(p + 30, Endian.little);
      final comentarioTam = dados.getUint16(p + 32, Endian.little);
      final local = dados.getUint32(p + 42, Endian.little);
      final nome = utf8.decode(bytes.sublist(p + 46, p + 46 + nomeTam));
      final inicio =
          local +
          30 +
          dados.getUint16(local + 26, Endian.little) +
          dados.getUint16(local + 28, Endian.little);
      final cru = Uint8List.sublistView(bytes, inicio, inicio + compactado);
      final conteudo = switch (metodo) {
        0 => cru,
        _compactado => Uint8List.fromList(ZLibDecoder(raw: true).convert(cru)),
        _ => throw FormatException('"$nome" usa uma compactação desconhecida.'),
      };
      final conferencia = _Crc32()..somar(conteudo);
      if (conteudo.length != tamanho || conferencia.valor != crc) {
        throw FormatException('"$nome" está estragado dentro do .zip.');
      }
      arquivos[nome] = conteudo;
      p += 46 + nomeTam + extraTam + comentarioTam;
    }
  } on RangeError {
    throw const FormatException('O .zip chegou pela metade.');
  } on ArgumentError {
    throw const FormatException('O .zip está estragado.');
  }
  return arquivos;
}

Uint8List _u16(int valor) =>
    Uint8List(2)..buffer.asByteData().setUint16(0, valor, Endian.little);

Uint8List _u32(int valor) =>
    Uint8List(4)..buffer.asByteData().setUint32(0, valor, Endian.little);

/// Data no formato do `.zip` (que começa em 1980).
int _dia(DateTime d) => ((d.year - 1980) << 9) | (d.month << 5) | d.day;

int _hora(DateTime d) => (d.hour << 11) | (d.minute << 5) | (d.second ~/ 2);

class _Coletor implements Sink<List<int>> {
  final void Function(List<int>) _aoChegar;

  _Coletor(this._aoChegar);

  @override
  void add(List<int> pedaco) => _aoChegar(pedaco);

  @override
  void close() {}
}

/// Conferência de erro do formato `.zip`.
class _Crc32 {
  static final Uint32List _tabela = () {
    final tabela = Uint32List(256);
    for (var n = 0; n < 256; n++) {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = c.isOdd ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
      }
      tabela[n] = c;
    }
    return tabela;
  }();

  var _resto = 0xFFFFFFFF;

  int get valor => _resto ^ 0xFFFFFFFF;

  void somar(List<int> bytes) {
    var c = _resto;
    for (final b in bytes) {
      c = _tabela[(c ^ b) & 0xFF] ^ (c >>> 8);
    }
    _resto = c;
  }
}
