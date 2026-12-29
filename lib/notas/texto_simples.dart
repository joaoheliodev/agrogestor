/// Normalização de texto para comparar nomes de produto e de loja sem se
/// importar com acento, maiúscula ou pontuação.
library;

import 'package:caderno_fazenda/models/validacoes.dart' show umEspacoSo;

const Map<String, String> _semAcento = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', //
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', //
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', //
  'ç': 'c', 'ñ': 'n',
};

final RegExp _naoAlfanumerico = RegExp(r'[^A-Z0-9 ]');
final RegExp _espacos = RegExp(r'\s+');
final RegExp _soDigitos = RegExp(r'^\d+$');

/// `Óleo  Diesel-S10` vira `OLEO DIESEL S10`.
String normalizar(String? texto) {
  if (texto == null) {
    return '';
  }
  final saida = StringBuffer();
  for (final letra in texto.toLowerCase().split('')) {
    saida.write(_semAcento[letra] ?? letra);
  }
  return saida
      .toString()
      .toUpperCase()
      .replaceAll(_naoAlfanumerico, ' ')
      .replaceAll(_espacos, ' ')
      .trim();
}

String _semAcentoNemEspacoSobrando(String texto) =>
    umEspacoSo(texto)
        .toLowerCase()
        .split('')
        .map((letra) => _semAcento[letra] ?? letra)
        .join();

/// Se dois nomes são o mesmo para o banco, que não diferencia acento nem
/// maiúscula: `São José` e `SAO JOSE`. A pontuação conta, ao contrário de
/// [normalizar].
bool mesmoNome(String a, String b) =>
    _semAcentoNemEspacoSobrando(a) == _semAcentoNemEspacoSobrando(b);

/// As palavras que servem para comparar: três letras ou mais, sem número
/// puro (`ROCADEIRA 2 FACAS STIHL` dá `ROCADEIRA`, `FACAS`, `STIHL`).
List<String> palavras(String? texto) {
  return normalizar(texto)
      .split(' ')
      .where((p) => p.length >= 3 && !_soDigitos.hasMatch(p))
      .toList();
}

/// Primeira letra maiúscula e o resto minúsculo: `ROCADEIRA STIHL` vira
/// `Rocadeira stihl`.
String primeiraMaiuscula(String texto) {
  final t = texto.trim().toLowerCase();
  if (t.isEmpty) {
    return t;
  }
  return t[0].toUpperCase() + t.substring(1);
}

/// Cada palavra com a primeira letra maiúscula: `AGRO MATHIAS LTDA` vira
/// `Agro Mathias Ltda`.
String cadaPalavraMaiuscula(String texto) {
  return texto
      .trim()
      .toLowerCase()
      .split(_espacos)
      .where((p) => p.isNotEmpty)
      .map((p) => p[0].toUpperCase() + p.substring(1))
      .join(' ');
}
