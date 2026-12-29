/// Dinheiro por extenso, como se escreve em recibo e cheque.
library;

const _ate19 = [
  'zero',
  'um',
  'dois',
  'três',
  'quatro',
  'cinco',
  'seis',
  'sete',
  'oito',
  'nove',
  'dez',
  'onze',
  'doze',
  'treze',
  'quatorze',
  'quinze',
  'dezesseis',
  'dezessete',
  'dezoito',
  'dezenove',
];

const _dezenas = [
  '',
  '',
  'vinte',
  'trinta',
  'quarenta',
  'cinquenta',
  'sessenta',
  'setenta',
  'oitenta',
  'noventa',
];

const _centenas = [
  '',
  'cento',
  'duzentos',
  'trezentos',
  'quatrocentos',
  'quinhentos',
  'seiscentos',
  'setecentos',
  'oitocentos',
  'novecentos',
];

/// [valor] em reais por extenso, até 999 milhões: `1250.5` vira
/// `mil duzentos e cinquenta reais e cinquenta centavos`.
String valorPorExtenso(double valor) {
  final centavos = (valor.abs() * 100).round();
  final reais = centavos ~/ 100;
  final resto = centavos % 100;
  final partes = [
    if (reais > 0 || resto == 0)
      '${_inteiro(reais)}'
          '${reais >= 1000000 && reais % 1000000 == 0 ? ' de' : ''} '
          '${reais == 1 ? 'real' : 'reais'}',
    if (resto > 0) '${_ate999(resto)} ${resto == 1 ? 'centavo' : 'centavos'}',
  ];
  return partes.join(' e ');
}

String _inteiro(int n) {
  if (n >= 1000000000) {
    throw ArgumentError.value(
      n,
      'n',
      'grande demais para escrever por extenso',
    );
  }
  if (n == 0) {
    return _ate19.first;
  }
  final milhoes = n ~/ 1000000;
  final milhares = n ~/ 1000 % 1000;
  final unidades = n % 1000;
  final grupos = [
    if (milhoes > 0)
      (milhoes, '${_ate999(milhoes)} ${milhoes == 1 ? 'milhão' : 'milhões'}'),
    if (milhares > 0)
      (milhares, milhares == 1 ? 'mil' : '${_ate999(milhares)} mil'),
    if (unidades > 0) (unidades, _ate999(unidades)),
  ];
  final texto = StringBuffer(grupos.first.$2);
  for (final (i, (quanto, nome)) in grupos.indexed.skip(1)) {
    // O "e" só liga o último grupo, e quando ele é redondo ou menor que cem:
    // "mil e cem", "mil e vinte", mas "mil duzentos e cinquenta".
    final ultimo = i == grupos.length - 1;
    final liga = ultimo && (quanto < 100 || quanto % 100 == 0);
    texto.write(liga ? ' e $nome' : ' $nome');
  }
  return texto.toString();
}

String _ate999(int n) {
  if (n == 100) {
    return 'cem';
  }
  final centena = n ~/ 100;
  final dezena = n % 100;
  return [
    if (centena > 0) _centenas[centena],
    if (dezena > 0 && dezena < 20) _ate19[dezena],
    if (dezena >= 20) _dezenas[dezena ~/ 10],
    if (dezena >= 20 && dezena % 10 > 0) _ate19[dezena % 10],
  ].join(' e ');
}
