import 'dart:convert';
import 'dart:typed_data';

import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';

const divisaDeTeste = '----navegadorDeTeste7x';

/// Um formulário com arquivos do jeito que o navegador manda.
Uint8List montarEnvio(
  Map<String, List<String>> campos, [
  List<ArquivoEnviado> arquivos = const [],
]) {
  final bytes = BytesBuilder();
  void parte(String cabecalho, List<int> conteudo) {
    bytes
      ..add(utf8.encode('--$divisaDeTeste\r\n$cabecalho\r\n\r\n'))
      ..add(conteudo)
      ..add(utf8.encode('\r\n'));
  }

  for (final MapEntry(:key, :value) in campos.entries) {
    for (final valor in value) {
      parte('Content-Disposition: form-data; name="$key"', utf8.encode(valor));
    }
  }
  for (final a in arquivos) {
    parte(
      'Content-Disposition: form-data; name="${a.campo}"; '
      'filename="${a.nome.replaceAll('"', '%22')}"\r\n'
      'Content-Type: application/octet-stream',
      a.bytes,
    );
  }
  bytes.add(utf8.encode('--$divisaDeTeste--\r\n'));
  return bytes.takeBytes();
}
