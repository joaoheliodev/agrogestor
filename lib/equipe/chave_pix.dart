import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';

/// Confere se [texto] tem jeito de chave Pix (CPF, CNPJ, celular, e-mail ou
/// chave aleatória) e devolve sem espaços nas pontas; `null` se vier vazio.
///
/// Guarda como a pessoa escreveu, com pontos e traços: é assim que se confere
/// com o papel. Aqui só se pega erro de digitação; quem sabe se a chave existe
/// é o banco, na hora de pagar.
String? chavePixValida(String? texto) {
  final chave = texto?.trim() ?? '';
  if (chave.isEmpty) {
    return null;
  }
  if (chave.length > 77) {
    throw DadoInvalidoException('chave Pix', 'use até 77 letras');
  }
  if (_email.hasMatch(chave) || _aleatoria.hasMatch(chave)) {
    return chave;
  }
  final digitos = chave.replaceAll(RegExp(r'\D'), '');
  if (RegExp(r'^[\d\s().+/-]+$').hasMatch(chave)) {
    // Celular: com +55 (12 ou 13 números) ou só com o DDD (10 ou 11).
    final celular = chave.startsWith('+')
        ? digitos.length == 12 || digitos.length == 13
        : digitos.length == 10 ||
              (digitos.length == 11 && digitos[2] == '9') ||
              (digitos.length == 13 && digitos.startsWith('55'));
    if (celular || digitos.length == 14 || _cpfConfere(digitos)) {
      return chave;
    }
    if (digitos.length == 11) {
      throw DadoInvalidoException(
        'chave Pix',
        'o CPF não confere; veja se falta ou sobra algum número',
      );
    }
  }
  throw DadoInvalidoException(
    'chave Pix',
    'use o CPF, o celular com DDD, o e-mail ou a chave aleatória',
  );
}

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final _aleatoria = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// Confere os dois últimos números do CPF.
bool _cpfConfere(String digitos) {
  if (digitos.length != 11 || RegExp(r'^(\d)\1+$').hasMatch(digitos)) {
    return false;
  }
  final d = [for (final c in digitos.split('')) int.parse(c)];
  for (final tamanho in [9, 10]) {
    var soma = 0;
    for (var i = 0; i < tamanho; i++) {
      soma += d[i] * (tamanho + 1 - i);
    }
    if (soma * 10 % 11 % 10 != d[tamanho]) {
      return false;
    }
  }
  return true;
}
