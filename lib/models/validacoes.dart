import 'dart:math';

import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';

final RegExp _espacos = RegExp(r'\s+');

/// O que vem colado de uma mensagem ou de um PDF e não aparece na tela: as
/// letras de controle e as que só mudam o lado ou a junção do texto.
final RegExp _invisiveis = RegExp(
  r'[\p{Cf}\u0000-\u0008\u000E-\u001F\u007F-\u009F]',
  unicode: true,
);

/// [texto] sem espaço nas pontas, com um só entre as palavras e sem letra que
/// não aparece, que é como os nomes são gravados ([textoObrigatorio]). Quem
/// procura um nome digitado passa por aqui, senão "Sede  Nova" não acha a
/// "Sede Nova" que já existe.
String umEspacoSo(String texto) =>
    texto.replaceAll(_invisiveis, '').trim().replaceAll(_espacos, ' ');

/// O [valor] como [umEspacoSo] deixa. Recusa texto nulo ou vazio.
///
/// Dois espaços seguidos não aparecem na tela: "São  José" virava um segundo
/// cadastro igual a "São José" para quem olha.
///
/// Lança [DadoInvalidoException] com o nome do [campo] quando não sobra nada.
String textoObrigatorio(String? valor, String campo) {
  final texto = umEspacoSo(valor ?? '');
  if (texto.isEmpty) {
    throw DadoInvalidoException(campo, 'não pode ser vazio');
  }
  return texto;
}

/// Tira os espaços das pontas de [valor]; devolve null se não sobrar nada.
String? textoOpcional(String? valor) {
  final texto = valor?.trim();
  if (texto == null || texto.isEmpty) {
    return null;
  }
  return texto;
}

/// Aceita null (valor ainda não informado) ou um número finito maior que zero.
///
/// Lança [DadoInvalidoException] com o nome do [campo] para zero, negativo,
/// infinito ou NaN.
double? positivoOuNulo(double? valor, String campo) {
  if (valor == null) {
    return null;
  }
  if (!valor.isFinite || valor <= 0) {
    throw DadoInvalidoException(campo, 'deve ser maior que zero');
  }
  return valor;
}

/// Recusa o [valor] que não cabe na coluna do banco, que guarda [casas] casas
/// decimais e vai até [maximo].
///
/// Sem isto, 0,001 numa coluna de duas casas virava zero e o MySQL recusava
/// com um "Erro de persistência" que não diz o porquê. Zero e null passam:
/// quem não aceita zero confere antes. Devolve o próprio [valor].
double? cabeNaColuna(
  double? valor,
  String campo, {
  required int casas,
  required double maximo,
}) {
  if (valor == null) {
    return null;
  }
  if (valor > maximo) {
    throw DadoInvalidoException(campo, 'número grande demais');
  }
  if (valor > 0 && (valor * pow(10, casas)).round() == 0) {
    final minimo = (1 / pow(10, casas)).toStringAsFixed(casas);
    throw DadoInvalidoException(
      campo,
      'número pequeno demais: o menor é ${minimo.replaceAll('.', ',')}',
    );
  }
  return valor;
}

/// Recusa [texto] com mais de [maximo] letras, o tamanho da coluna no banco.
///
/// Sem isto, o MySQL recusa o texto longo com um "Erro de persistência" que
/// não diz o porquê, e sem o banco o texto passava: o limite fica igual nos
/// dois modos. Devolve o próprio [texto] (null continua null).
String? dentroDoLimite(String? texto, String campo, int maximo) {
  if (texto != null && texto.length > maximo) {
    throw DadoInvalidoException(
      campo,
      'use até $maximo letras (tem ${texto.length})',
    );
  }
  return texto;
}
