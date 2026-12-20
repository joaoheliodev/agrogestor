import 'dart:convert';
import 'dart:io';

/// Limite máximo para upload de CSV de despesas (2 MB).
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
  final ct = req.headers.contentType;
  if (ct == null || ct.mimeType != 'multipart/form-data') {
    throw const FormatException(
      'Envie os arquivos CSV pelo formulário da tela de Despesas.',
    );
  }
  final boundary = ct.parameters['boundary'];
  if (boundary == null || boundary.isEmpty) {
    throw const FormatException('Cabeçalho multipart inválido.');
  }

  final bytes = <int>[];
  await for (final pedaco in req) {
    bytes.addAll(pedaco);
    if (bytes.length > limiteBytes) {
      throw const FormatException('Arquivo grande demais (limite de 2 MB).');
    }
  }
  return parsearMultipartCsv(bytes, boundary);
}

/// Parser puro de `multipart/form-data` para arquivos `.csv` (fácil de testar).
List<ArquivoCsvEnviado> parsearMultipartCsv(List<int> bytes, String boundary) {
  final limpo = boundary.trim().replaceAll('"', '');
  final delim = utf8.encode('--$limpo');
  final fimCabecalho = const [13, 10, 13, 10]; // \r\n\r\n
  final fimCabecalhoLf = const [10, 10]; // \n\n

  final posicoes = _acharOcorrencias(bytes, delim);
  if (posicoes.length < 2) {
    throw const FormatException('Não foi possível ler o envio dos arquivos.');
  }

  final arquivos = <ArquivoCsvEnviado>[];
  for (var i = 0; i < posicoes.length - 1; i++) {
    var inicioParte = posicoes[i] + delim.length;
    if (inicioParte + 1 < bytes.length &&
        bytes[inicioParte] == 45 &&
        bytes[inicioParte + 1] == 45) {
      break; // "--" final
    }
    if (inicioParte + 1 < bytes.length &&
        bytes[inicioParte] == 13 &&
        bytes[inicioParte + 1] == 10) {
      inicioParte += 2;
    } else if (inicioParte < bytes.length && bytes[inicioParte] == 10) {
      inicioParte += 1;
    }
    var fimParte = posicoes[i + 1];
    if (fimParte >= 2 &&
        bytes[fimParte - 2] == 13 &&
        bytes[fimParte - 1] == 10) {
      fimParte -= 2;
    } else if (fimParte >= 1 && bytes[fimParte - 1] == 10) {
      fimParte -= 1;
    }
    if (inicioParte >= fimParte) {
      continue;
    }
    final parte = bytes.sublist(inicioParte, fimParte);
    var sepIdx = _acharPrimeiro(parte, fimCabecalho);
    var sepLen = 4;
    if (sepIdx == -1) {
      sepIdx = _acharPrimeiro(parte, fimCabecalhoLf);
      sepLen = 2;
    }
    if (sepIdx == -1) {
      continue;
    }
    final cabTexto = utf8.decode(
      parte.sublist(0, sepIdx),
      allowMalformed: true,
    );
    final nomeMatch = RegExp(
      r'filename="([^"]*)"',
      caseSensitive: false,
    ).firstMatch(cabTexto);
    if (nomeMatch == null) {
      continue;
    }
    final nome = nomeMatch.group(1)!.trim();
    if (nome.isEmpty) {
      continue;
    }
    if (!nome.toLowerCase().endsWith('.csv')) {
      throw FormatException(
        'O arquivo "$nome" não é CSV. Envie apenas arquivos .csv.',
      );
    }
    final corpoBytes = parte.sublist(sepIdx + sepLen);
    if (corpoBytes.contains(0)) {
      throw FormatException(
        'O arquivo "$nome" parece binário e não é um CSV de texto.',
      );
    }
    String texto;
    try {
      texto = utf8.decode(corpoBytes);
    } on FormatException {
      texto = latin1.decode(corpoBytes);
    }
    arquivos.add(ArquivoCsvEnviado(nome, texto));
  }

  if (arquivos.isEmpty) {
    throw const FormatException('Escolha pelo menos um arquivo .csv.');
  }
  return arquivos;
}

List<int> _acharOcorrencias(List<int> alvo, List<int> padrao) {
  final res = <int>[];
  final lim = alvo.length - padrao.length;
  var i = 0;
  while (i <= lim) {
    if (_bate(alvo, i, padrao)) {
      res.add(i);
      i += padrao.length;
    } else {
      i++;
    }
  }
  return res;
}

int _acharPrimeiro(List<int> alvo, List<int> padrao) {
  final lim = alvo.length - padrao.length;
  for (var i = 0; i <= lim; i++) {
    if (_bate(alvo, i, padrao)) {
      return i;
    }
  }
  return -1;
}

bool _bate(List<int> alvo, int inicio, List<int> padrao) {
  for (var j = 0; j < padrao.length; j++) {
    if (alvo[inicio + j] != padrao[j]) {
      return false;
    }
  }
  return true;
}
