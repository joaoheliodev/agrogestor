import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Quantas voltas o PBKDF2 dá. Mais voltas = mais lento para quem tenta
/// adivinhar o PIN copiando o banco.
const voltasPadrao = 120000;

final _aleatorio = Random.secure();

/// Gera o hash de um PIN ou senha para guardar no banco.
///
/// Formato: `pbkdf2-sha256$voltas$sal$hash` (sal e hash em base64). O mesmo
/// PIN gera um hash diferente a cada vez, por causa do sal aleatório.
String gerarHashSegredo(String segredo, {int voltas = voltasPadrao}) {
  final sal = Uint8List.fromList(
    List.generate(16, (_) => _aleatorio.nextInt(256)),
  );
  final hash = pbkdf2Sha256(utf8.encode(segredo), sal, voltas, 32);
  return 'pbkdf2-sha256\$$voltas\$${base64Encode(sal)}\$${base64Encode(hash)}';
}

/// Confere se [segredo] corresponde ao [hashGuardado].
/// A partir de quantas voltas o cálculo vai para outro isolate.
///
/// Com as 120 mil voltas de verdade, cada conta leva quase meio segundo de
/// processador. Feita na linha principal, ela trava o servidor inteiro:
/// enquanto dez celulares entram ao mesmo tempo, ninguém mais é atendido
/// (nem quem só quer enviar um lançamento). Abaixo disso (testes) fica na
/// linha principal, que é mais rápido.
const voltasParaOutroIsolate = 1000;

/// [gerarHashSegredo] sem travar o servidor (roda em outro isolate).
Future<String> gerarHashSegredoSemTravar(
  String segredo, {
  int voltas = voltasPadrao,
}) {
  if (voltas < voltasParaOutroIsolate) {
    return Future.value(gerarHashSegredo(segredo, voltas: voltas));
  }
  return Isolate.run(() => gerarHashSegredo(segredo, voltas: voltas));
}

/// [conferirSegredo] sem travar o servidor (roda em outro isolate).
Future<bool> conferirSegredoSemTravar(String segredo, String hashGuardado) {
  final voltas = int.tryParse(
    hashGuardado.split(r'$').elementAtOrNull(1) ?? '',
  );
  if (voltas == null || voltas < voltasParaOutroIsolate) {
    return Future.value(conferirSegredo(segredo, hashGuardado));
  }
  return Isolate.run(() => conferirSegredo(segredo, hashGuardado));
}

bool conferirSegredo(String segredo, String hashGuardado) {
  final partes = hashGuardado.split(r'$');
  if (partes.length != 4 || partes[0] != 'pbkdf2-sha256') {
    return false;
  }
  final voltas = int.tryParse(partes[1]);
  if (voltas == null || voltas < 1) {
    return false;
  }
  final List<int> sal;
  final List<int> esperado;
  try {
    sal = base64Decode(partes[2]);
    esperado = base64Decode(partes[3]);
  } on FormatException {
    return false;
  }
  final calculado = pbkdf2Sha256(
    utf8.encode(segredo),
    sal,
    voltas,
    esperado.length,
  );
  return iguaisEmTempoConstante(calculado, esperado);
}

/// Compara sem parar no primeiro byte diferente, para não vazar pelo tempo
/// de resposta quantos bytes acertou.
bool iguaisEmTempoConstante(List<int> a, List<int> b) {
  if (a.length != b.length) {
    return false;
  }
  var diferenca = 0;
  for (var i = 0; i < a.length; i++) {
    diferenca |= a[i] ^ b[i];
  }
  return diferenca == 0;
}

/// Gera um texto aleatório seguro (chave das sessões, por exemplo).
String textoAleatorio([int bytes = 32]) {
  final dados = List.generate(bytes, (_) => _aleatorio.nextInt(256));
  return base64UrlEncode(dados).replaceAll('=', '');
}

/// PBKDF2 com HMAC-SHA256 (RFC 8018), que o pacote `crypto` não traz pronto.
///
/// Devolve [tamanho] bytes derivados de [senha] e [sal] em [voltas] voltas.
Uint8List pbkdf2Sha256(
  List<int> senha,
  List<int> sal,
  int voltas,
  int tamanho,
) {
  final hmac = Hmac(sha256, senha);
  final saida = BytesBuilder();
  var bloco = 1;
  while (saida.length < tamanho) {
    final inicio = [
      ...sal,
      (bloco >> 24) & 0xff,
      (bloco >> 16) & 0xff,
      (bloco >> 8) & 0xff,
      bloco & 0xff,
    ];
    var u = hmac.convert(inicio).bytes;
    final t = Uint8List.fromList(u);
    for (var i = 1; i < voltas; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    saida.add(t);
    bloco++;
  }
  return Uint8List.fromList(saida.takeBytes().sublist(0, tamanho));
}
