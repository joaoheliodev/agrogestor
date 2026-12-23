/// Lê formulários com arquivos (`multipart/form-data`): a foto do recibo, o
/// extrato do banco, as planilhas.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Um arquivo que veio num formulário.
class ArquivoEnviado {
  /// O nome do campo do formulário.
  final String campo;

  /// Como o arquivo se chama no aparelho de quem mandou.
  final String nome;
  final Uint8List bytes;

  const ArquivoEnviado(this.campo, this.nome, this.bytes);
}

/// O que veio num formulário: os campos e os arquivos.
typedef FormularioEnviado = ({
  Map<String, List<String>> campos,
  List<ArquivoEnviado> arquivos,
});

/// Lê o envio inteiro. Se passar de [limite] bytes, lança [FormatException]
/// com o texto de [grandeDemais].
///
/// O que passa do limite é lido e jogado fora: o navegador só mostra a
/// resposta depois de terminar de mandar.
Future<FormularioEnviado> lerMultipart(
  HttpRequest req, {
  required int limite,
  required String grandeDemais,
}) async {
  final tipo = req.headers.contentType;
  final divisa = tipo?.parameters['boundary'] ?? '';
  if (tipo?.mimeType != 'multipart/form-data' || divisa.isEmpty) {
    throw const FormatException('Envie os arquivos pelo formulário da tela.');
  }
  final bytes = BytesBuilder(copy: false);
  var total = 0;
  await for (final pedaco in req.timeout(const Duration(minutes: 1))) {
    total += pedaco.length;
    if (total <= limite) {
      bytes.add(pedaco);
    } else {
      bytes.clear();
    }
  }
  if (total > limite) {
    throw FormatException(grandeDemais);
  }
  return separarMultipart(bytes.takeBytes(), divisa);
}

/// Separa as partes de um envio. O conteúdo dos arquivos não é copiado.
FormularioEnviado separarMultipart(Uint8List bytes, String divisa) {
  final campos = <String, List<String>>{};
  final arquivos = <ArquivoEnviado>[];
  final marca = ascii.encode('--$divisa');
  final divisas = _ondeEsta(bytes, marca).toList();
  if (divisas.length < 2) {
    throw const FormatException('O envio chegou pela metade. Tente de novo.');
  }
  for (var i = 0; i + 1 < divisas.length; i++) {
    // Entre uma divisa e outra: quebra, cabeçalhos, linha vazia, conteúdo e
    // quebra.
    final parte = Uint8List.sublistView(
      bytes,
      divisas[i] + marca.length,
      divisas[i + 1],
    );
    final fimDoCabecalho = _ondeEsta(parte, _linhaVazia).firstOrNull;
    if (fimDoCabecalho == null) {
      continue;
    }
    final cabecalho = utf8.decode(
      Uint8List.sublistView(parte, 0, fimDoCabecalho),
      allowMalformed: true,
    );
    final inicio = fimDoCabecalho + _linhaVazia.length;
    final fim = parte.length - 2;
    final conteudo = Uint8List.sublistView(
      parte,
      inicio,
      fim < inicio ? inicio : fim,
    );
    final campo = _doCabecalho(cabecalho, 'name');
    final nome = _doCabecalho(cabecalho, 'filename');
    if (campo == null) {
      continue;
    }
    if (nome == null) {
      (campos[campo] ??= []).add(utf8.decode(conteudo, allowMalformed: true));
    } else if (nome.isNotEmpty) {
      // Campo de arquivo que ninguém preencheu vem com o nome vazio.
      arquivos.add(ArquivoEnviado(campo, nome, conteudo));
    }
  }
  return (campos: campos, arquivos: arquivos);
}

final Uint8List _linhaVazia = ascii.encode('\r\n\r\n');

/// O navegador troca aspas por `%22` nos nomes.
String? _doCabecalho(String cabecalho, String chave) => RegExp(
  '[; ]$chave="([^"]*)"',
  caseSensitive: false,
).firstMatch(cabecalho)?.group(1)?.trim().replaceAll('%22', '"');

/// Cada lugar em que [procurado] começa.
Iterable<int> _ondeEsta(Uint8List bytes, Uint8List procurado) sync* {
  final ultimo = bytes.length - procurado.length;
  var i = bytes.indexOf(procurado.first);
  while (i >= 0 && i <= ultimo) {
    var iguais = 1;
    while (iguais < procurado.length &&
        bytes[i + iguais] == procurado[iguais]) {
      iguais++;
    }
    if (iguais == procurado.length) {
      yield i;
      i += procurado.length;
    } else {
      i++;
    }
    i = bytes.indexOf(procurado.first, i);
  }
}
