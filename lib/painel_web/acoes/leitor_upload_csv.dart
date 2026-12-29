import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';

/// Limite máximo para upload de CSV (2 MB).
const int limiteBytesUploadCsv = 2 * 1024 * 1024;

/// Um arquivo CSV recebido num envio `multipart/form-data`.
class ArquivoCsvEnviado {
  final String nome;
  final String conteudo;

  const ArquivoCsvEnviado(this.nome, this.conteudo);
}

/// Lê arquivos `.csv` de uma requisição HTTP `multipart/form-data`, aplicando
/// limite de [limiteBytes] e recusando arquivos que não sejam CSV texto.
Future<List<ArquivoCsvEnviado>> lerUploadCsv(
  HttpRequest req, {
  int limiteBytes = limiteBytesUploadCsv,
}) async {
  final envio = await lerMultipart(
    req,
    limite: limiteBytes,
    grandeDemais: 'Arquivo grande demais (limite de 2 MB).',
  );
  return lerArquivosCsv(envio.arquivos);
}

/// O texto de cada arquivo. Recusa o que não é CSV.
List<ArquivoCsvEnviado> lerArquivosCsv(List<ArquivoEnviado> arquivos) {
  if (arquivos.isEmpty) {
    throw const FormatException('Escolha pelo menos um arquivo .csv.');
  }
  return [
    for (final a in arquivos)
      if (!a.nome.toLowerCase().endsWith('.csv'))
        throw FormatException(
          'O arquivo "${a.nome}" não é CSV. Envie apenas arquivos .csv.',
        )
      else if (a.bytes.contains(0))
        throw FormatException(
          'O arquivo "${a.nome}" parece binário e não é um CSV de texto.',
        )
      else
        ArquivoCsvEnviado(a.nome, _texto(a.bytes)),
  ];
}

String _texto(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}
