/// Leitura e escrita de números, dinheiro e datas do jeito que aparecem na
/// planilha "Nf 2026" e nas telas: `R$ 1.234,56`, `25,11`, `4.000`,
/// `10/08/2026`.
///
/// Todas as funções de leitura devolvem null quando o texto não faz sentido,
/// para quem chamou decidir o que fazer (avisar, pular a linha...).
library;

final RegExp _soMilhar = RegExp(r'^-?\d{1,3}(\.\d{3})+$');
final RegExp _numeroSimples = RegExp(r'^-?\d+(\.\d+)?$');
final RegExp _dataBr = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{2}|\d{4})$');
final RegExp _dataIso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})');

/// Lê um valor como a planilha mostra: `R$ 1.234,56`, `1234,56`, `25,11`,
/// `4.000` (quatro mil), `12.5` (doze e meio).
///
/// Regra: se tem vírgula, ela é a decimal e os pontos são milhar. Sem vírgula,
/// um ponto seguido de exatamente três dígitos em grupos (`4.000`,
/// `1.250.000`) é milhar; qualquer outro ponto é decimal.
double? lerValorBr(String? texto) {
  if (texto == null) {
    return null;
  }
  var limpo = texto
      .replaceAll('R\$', '')
      .replaceAll(' ', '')
      .replaceAll(' ', '')
      .trim();
  if (limpo.isEmpty) {
    return null;
  }
  if (limpo.contains(',')) {
    limpo = limpo.replaceAll('.', '').replaceAll(',', '.');
  } else if (_soMilhar.hasMatch(limpo)) {
    limpo = limpo.replaceAll('.', '');
  }
  if (!_numeroSimples.hasMatch(limpo)) {
    return null;
  }
  return double.parse(limpo);
}

/// Fora disto o ano só pode ser erro de digitação: 0026, 9999.
bool anoPossivel(int ano) => ano >= 1900 && ano <= 2100;

/// Lê uma data `dd/mm/aaaa` (ou `dd/mm/aa`) ou `aaaa-mm-dd` (como vem do XML e
/// do banco). Devolve null se a data não existir (`31/02/2026`) ou se o ano
/// não for possível ([anoPossivel]).
DateTime? lerDataBr(String? texto) {
  if (texto == null) {
    return null;
  }
  final limpo = texto.trim();
  int dia;
  int mes;
  int ano;
  final br = _dataBr.firstMatch(limpo);
  final iso = _dataIso.firstMatch(limpo);
  if (br != null) {
    dia = int.parse(br.group(1)!);
    mes = int.parse(br.group(2)!);
    ano = int.parse(br.group(3)!);
    if (ano < 100) {
      // Ano de 2 dígitos: até 50 é deste século (26 = 2026); acima, do
      // passado (99 = 1999), para uma nota antiga não cair no futuro.
      ano += ano <= 50 ? 2000 : 1900;
    }
  } else if (iso != null) {
    ano = int.parse(iso.group(1)!);
    mes = int.parse(iso.group(2)!);
    dia = int.parse(iso.group(3)!);
  } else {
    return null;
  }
  if (!anoPossivel(ano)) {
    return null;
  }
  final data = DateTime(ano, mes, dia);
  if (data.day != dia || data.month != mes || data.year != ano) {
    return null;
  }
  return data;
}

/// Data como `10/08/2026`.
String dataBr(DateTime data) {
  final dia = data.day.toString().padLeft(2, '0');
  final mes = data.month.toString().padLeft(2, '0');
  return '$dia/$mes/${data.year}';
}

/// Data como `2026-08-10`, para o banco e para ordenar.
String dataIso(DateTime data) {
  final mes = data.month.toString().padLeft(2, '0');
  final dia = data.day.toString().padLeft(2, '0');
  return '${data.year}-$mes-$dia';
}

/// Os nomes dos meses, para as telas ("agosto de 2026").
const List<String> nomesDosMeses = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

/// Mês abreviado e ano: `ago/2026`.
String mesCurto(int ano, int mes) {
  return '${nomesDosMeses[mes - 1].substring(0, 3)}/$ano';
}

/// Separa os milhares com ponto: `1234567` vira `1.234.567`.
String _milhares(String inteiro) {
  final saida = StringBuffer();
  for (var i = 0; i < inteiro.length; i++) {
    final restantes = inteiro.length - i;
    saida.write(inteiro[i]);
    if (restantes > 1 && restantes % 3 == 1) {
      saida.write('.');
    }
  }
  return saida.toString();
}

/// Dinheiro como se escreve no Brasil: `R$ 1.234,56`, `-R$ 10,00`.
String reais(double valor) {
  final vezesCem = valor.abs() * 100;
  if (!vezesCem.isFinite) {
    // Conta que deu errado (divisão por zero) ou número absurdo: mostra um
    // traço em vez de derrubar a tela.
    return 'R\$ —';
  }
  final negativo = valor < 0;
  final centavos = vezesCem.round();
  final inteiro = _milhares((centavos ~/ 100).toString());
  final resto = (centavos % 100).toString().padLeft(2, '0');
  return '${negativo ? '-' : ''}R\$ $inteiro,$resto';
}

/// Quantidade com até [casas] casas, sem zeros sobrando e com milhar:
/// `4000` vira `4.000`, `25.11` vira `25,11`.
String quantidadeBr(double valor, [int casas = 3]) {
  var texto = valor.abs().toStringAsFixed(casas);
  var decimais = '';
  if (texto.contains('.')) {
    final partes = texto.split('.');
    texto = partes[0];
    decimais = partes[1].replaceFirst(RegExp(r'0+$'), '');
  }
  final sinal = valor < 0 && (texto != '0' || decimais.isNotEmpty) ? '-' : '';
  final inteiro = _milhares(texto);
  return decimais.isEmpty ? '$sinal$inteiro' : '$sinal$inteiro,$decimais';
}

/// Quantidade para gravar na planilha: sem separador de milhar (para o Sheets
/// não confundir `4.000` com quatro), vírgula decimal.
String quantidadeParaPlanilha(double valor) {
  var texto = valor.toStringAsFixed(4);
  texto = texto
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
  return texto.replaceAll('.', ',');
}

/// Percentual com sinal: `+12,5%`, `-3,0%`.
String percentualComSinal(double valor) {
  final texto = valor.abs().toStringAsFixed(1).replaceAll('.', ',');
  if (valor > 0.05) {
    return '+$texto%';
  }
  if (valor < -0.05) {
    return '-$texto%';
  }
  return '0,0%';
}

/// Arredonda para centavos.
double centavos(double valor) => (valor * 100).roundToDouble() / 100;
