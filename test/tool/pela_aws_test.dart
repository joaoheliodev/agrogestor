import 'dart:io';

import 'package:test/test.dart';

/// A lista `BANCO` do `deploy/pela_aws.sh`: os scripts que ele junta num
/// arquivo só e roda no banco do site.
List<String> scriptsDaPublicacao() {
  final texto = File('deploy/pela_aws.sh').readAsStringSync();
  final lista = RegExp(
    r'^BANCO=\(([^)]*)\)',
    multiLine: true,
  ).firstMatch(texto);
  return lista![1]!.trim().split(RegExp(r'\s+'));
}

void main() {
  test('publicar pela AWS leva scripts que existem, sem repetir', () {
    final scripts = scriptsDaPublicacao();
    expect(scripts, isNotEmpty);
    expect(scripts.toSet(), hasLength(scripts.length));
    for (final script in scripts) {
      expect(File(script).existsSync(), isTrue, reason: script);
    }
  });

  test('quem troca de banco vem por último, para nada cair no da folha', () {
    final trocaDeBanco = RegExp(r'^\s*USE\s', multiLine: true);
    final scripts = scriptsDaPublicacao();
    for (final script in scripts.take(scripts.length - 1)) {
      expect(
        trocaDeBanco.hasMatch(File(script).readAsStringSync()),
        isFalse,
        reason: '$script troca de banco e tem outro script depois dele',
      );
    }
  });
}
