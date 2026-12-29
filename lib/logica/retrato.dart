import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Resumo curto de como um registro está ([partes]), para a tela de corrigir
/// mandar de volta o que mostrou.
///
/// Se na hora de salvar o resumo for outro, alguém mudou o registro no meio, e
/// salvar por cima desfaria essa mudança sem ninguém ver.
String retrato(Iterable<Object?> partes) =>
    sha256.convert(utf8.encode(partes.join('|'))).toString().substring(0, 16);
