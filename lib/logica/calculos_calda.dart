/// Excecao base para erros das funcoes de calculo.
class CaldaException implements Exception {
  final String message;

  CaldaException(this.message);

  @override
  String toString() => 'CaldaException: $message';
}

/// Excecao para unidades nao reconhecidas.
class UnidadeDesconhecidaException extends CaldaException {
  UnidadeDesconhecidaException(String unidade)
    : super('Unidade desconhecida: $unidade');
}

/// Excecao usada quando uma conversao massa <-> volume exige densidade.
class DensidadeNecessariaException extends CaldaException {
  DensidadeNecessariaException()
    : super(
        'Nao e possivel converter entre massa e volume sem informar a densidade.',
      );
}

/// Funcao 1 - calcula o volume total de calda.
///
/// Entrada:
/// - [areaHa]: area da aplicacao, em hectares.
/// - [taxaLitrosPorHa]: taxa de aplicacao, em litros por hectare.
///
/// Saida:
/// - Retorna o volume total de calda, em litros.
///
/// Erros:
/// - Lanca [CaldaException] se [areaHa] for negativa.
/// - Lanca [CaldaException] se [taxaLitrosPorHa] for menor ou igual a zero.
double volumeCalda(double areaHa, double taxaLitrosPorHa) {
  if (!areaHa.isFinite) {
    throw CaldaException('A area deve ser um numero valido.');
  }

  if (areaHa < 0) {
    throw CaldaException('A area nao pode ser negativa.');
  }

  if (!taxaLitrosPorHa.isFinite || taxaLitrosPorHa <= 0) {
    throw CaldaException('A taxa de aplicacao deve ser maior que zero.');
  }

  return areaHa * taxaLitrosPorHa;
}

/// Funcao 2 - calcula a quantidade de produto com dose por hectare.
///
/// Entrada:
/// - [areaHa]: area da aplicacao, em hectares.
/// - [dosePorHa]: dose do produto por hectare.
///
/// Saida:
/// - Retorna a quantidade total de produto na mesma unidade da dose.
///
/// Erros:
/// - Lanca [CaldaException] se [areaHa] ou [dosePorHa] forem negativas.
double quantidadeProdutoPorHa(double areaHa, double dosePorHa) {
  if (!areaHa.isFinite) {
    throw CaldaException('A area deve ser um numero valido.');
  }

  if (areaHa < 0) {
    throw CaldaException('A area nao pode ser negativa.');
  }

  if (!dosePorHa.isFinite) {
    throw CaldaException('A dose deve ser um numero valido.');
  }

  if (dosePorHa < 0) {
    throw CaldaException('A dose nao pode ser negativa.');
  }

  return areaHa * dosePorHa;
}

/// Funcao 3 - calcula a quantidade de produto com dose por 1000 L de calda.
///
/// Entrada:
/// - [volumeLitros]: volume total de calda, em litros.
/// - [dosePor1000Litros]: dose do produto para cada 1000 L de calda.
///
/// Saida:
/// - Retorna a quantidade total de produto na mesma unidade da dose.
///
/// Observacao:
/// - 1000 L nao recebe tratamento especial; a mesma formula vale para
///   qualquer volume nao negativo.
///
/// Erros:
/// - Lanca [CaldaException] se [volumeLitros] ou [dosePor1000Litros] forem
///   negativos.
double quantidadeProdutoPor1000L(
  double volumeLitros,
  double dosePor1000Litros,
) {
  if (!volumeLitros.isFinite) {
    throw CaldaException('O volume de calda deve ser um numero valido.');
  }

  if (volumeLitros < 0) {
    throw CaldaException('O volume de calda nao pode ser negativo.');
  }

  if (!dosePor1000Litros.isFinite) {
    throw CaldaException('A dose deve ser um numero valido.');
  }

  if (dosePor1000Litros < 0) {
    throw CaldaException('A dose nao pode ser negativa.');
  }

  return (volumeLitros / 1000) * dosePor1000Litros;
}

/// Funcao 4 - normaliza uma dose de produto LIQUIDO para L/ha.
///
/// Regra das duas funcoes de normalizacao:
/// - [normalizarDose] so trata VOLUME e devolve L/ha.
/// - [normalizarDoseMassa] so trata MASSA e devolve kg/ha.
///
/// Entrada:
/// - [dose]: valor numerico da dose.
/// - [unidadeDose]: deve ser "L/ha", "mL/ha", "L/1000L" ou "L/100L".
/// - [taxaLitrosPorHa]: taxa de aplicacao em L/ha.
///
/// Saida:
/// - Retorna a dose normalizada em L/ha.
///
/// Regras:
/// - "L/ha" e retornado sem conversao.
/// - "mL/ha" e dividido por 1000 (500 mL/ha = 0,5 L/ha).
/// - "L/1000L" e "L/100L" sao convertidos usando [taxaLitrosPorHa].
/// - Unidade de massa ("kg/ha", "g/ha", "kg/1000L", "g/1000L") nao e
///   convertida aqui: converter massa em volume exige a densidade do
///   produto, e a fazenda nao tem esse dado. Para produto solido use
///   [normalizarDoseMassa].
///
/// Erros:
/// - Lanca [CaldaException] para dose negativa ou taxa menor/igual a zero.
/// - Lanca [DensidadeNecessariaException] para unidade de massa.
/// - Lanca [UnidadeDesconhecidaException] para unidade nao reconhecida.
double normalizarDose(double dose, String unidadeDose, double taxaLitrosPorHa) {
  if (!dose.isFinite) {
    throw CaldaException('A dose deve ser um numero valido.');
  }

  if (dose < 0) {
    throw CaldaException('A dose nao pode ser negativa.');
  }

  if (!taxaLitrosPorHa.isFinite || taxaLitrosPorHa <= 0) {
    throw CaldaException('A taxa de aplicacao deve ser maior que zero.');
  }

  switch (unidadeDose.toLowerCase().trim()) {
    case 'l/ha':
      return dose;
    case 'ml/ha':
      return dose / 1000;
    case 'l/1000l':
      return dose * (taxaLitrosPorHa / 1000);
    case 'l/100l':
      return dose * (taxaLitrosPorHa / 100);
    case 'kg/ha':
    case 'g/ha':
    case 'kg/1000l':
    case 'g/1000l':
      throw DensidadeNecessariaException();
    default:
      throw UnidadeDesconhecidaException(unidadeDose);
  }
}

/// Funcao 5 - converte unidades de volume e massa.
///
/// Entrada:
/// - [valor]: valor a converter, nao negativo.
/// - [unidadeOrigem]: "ml", "l", "g", "kg" ou "ton".
/// - [unidadeDestino]: "ml", "l", "g", "kg" ou "ton".
///
/// Saida:
/// - Retorna o valor convertido para [unidadeDestino].
///
/// Conversoes suportadas:
/// - mL <-> L.
/// - g <-> kg <-> ton.
///
/// Observacao:
/// - Conversoes entre massa e volume nao sao realizadas porque exigem
///   densidade do produto.
///
/// Erros:
/// - Lanca [CaldaException] para valor negativo.
/// - Lanca [UnidadeDesconhecidaException] para unidade invalida.
/// - Lanca [DensidadeNecessariaException] em conversoes massa <-> volume.
double converterUnidade(
  double valor,
  String unidadeOrigem,
  String unidadeDestino,
) {
  if (!valor.isFinite) {
    throw CaldaException('O valor deve ser um numero valido.');
  }

  if (valor < 0) {
    throw CaldaException('O valor nao pode ser negativo.');
  }

  final origem = unidadeOrigem.toLowerCase().trim();
  final destino = unidadeDestino.toLowerCase().trim();

  const unidadesVolume = {'ml', 'l'};
  const unidadesMassa = {'g', 'kg', 'ton'};

  final origemValida =
      unidadesVolume.contains(origem) || unidadesMassa.contains(origem);
  final destinoValido =
      unidadesVolume.contains(destino) || unidadesMassa.contains(destino);

  if (!origemValida) {
    throw UnidadeDesconhecidaException(unidadeOrigem);
  }

  if (!destinoValido) {
    throw UnidadeDesconhecidaException(unidadeDestino);
  }

  final origemEhMassa = unidadesMassa.contains(origem);
  final destinoEhVolume = unidadesVolume.contains(destino);
  final origemEhVolume = unidadesVolume.contains(origem);
  final destinoEhMassa = unidadesMassa.contains(destino);

  if ((origemEhMassa && destinoEhVolume) ||
      (origemEhVolume && destinoEhMassa)) {
    throw DensidadeNecessariaException();
  }

  if (origem == destino) {
    return valor;
  }

  final valorBase = switch (origem) {
    'ml' => valor / 1000,
    'l' => valor,
    'g' => valor,
    'kg' => valor * 1000,
    'ton' => valor * 1000000,
    _ => throw UnidadeDesconhecidaException(unidadeOrigem),
  };

  return switch (destino) {
    'ml' => valorBase * 1000,
    'l' => valorBase,
    'g' => valorBase,
    'kg' => valorBase / 1000,
    'ton' => valorBase / 1000000,
    _ => throw UnidadeDesconhecidaException(unidadeDestino),
  };
}

/// Funcao 6 - normaliza uma dose de produto SOLIDO para kg/ha.
///
/// Regra das duas funcoes de normalizacao:
/// - [normalizarDose] so trata VOLUME e devolve L/ha.
/// - [normalizarDoseMassa] so trata MASSA e devolve kg/ha.
///
/// Entrada:
/// - [dose]: valor numerico da dose.
/// - [unidadeDose]: deve ser "kg/ha" ou "g/ha".
///
/// Saida:
/// - Retorna a dose normalizada em kg/ha.
///
/// Regras:
/// - "kg/ha" e retornado sem conversao.
/// - "g/ha" e dividido por 1000 (500 g/ha = 0,5 kg/ha).
/// - Unidade de volume ("L/ha", "mL/ha", "L/1000L") nao e convertida aqui:
///   converter volume em massa exige a densidade do produto, e a fazenda
///   nao tem esse dado. Para produto liquido use [normalizarDose].
///
/// PENDENTE:
/// - Dose de produto solido por 1000 L de calda (g/1000L ou kg/1000L) ainda
///   nao e tratada. Precisa ser conferida na lista do agronomo e exigiria a
///   taxa de aplicacao por parametro. Ate la, essas unidades lancam
///   [UnidadeDesconhecidaException]. Nao inventar a regra antes disso.
///
/// Erros:
/// - Lanca [CaldaException] para dose negativa.
/// - Lanca [DensidadeNecessariaException] para unidade de volume.
/// - Lanca [UnidadeDesconhecidaException] para unidade nao reconhecida.
double normalizarDoseMassa(double dose, String unidadeDose) {
  if (!dose.isFinite) {
    throw CaldaException('A dose deve ser um numero valido.');
  }

  if (dose < 0) {
    throw CaldaException('A dose nao pode ser negativa.');
  }

  switch (unidadeDose.toLowerCase().trim()) {
    case 'kg/ha':
      return dose;
    case 'g/ha':
      return dose / 1000;
    case 'l/ha':
    case 'ml/ha':
    case 'l/1000l':
    case 'l/100l':
      throw DensidadeNecessariaException();
    default:
      throw UnidadeDesconhecidaException(unidadeDose);
  }
}

/// Funcao 7 - calcula quantas viagens o aplicador precisa fazer.
///
/// A capacidade do aplicador vale POR VIAGEM (um voo do drone, uma enchida da
/// bomba costal, uma carga do trator). Uma aplicacao maior que a capacidade
/// nao e erro: ela so exige mais de uma viagem.
///
/// Entrada:
/// - [quantidade]: volume de calda (L) ou massa de produto (kg) a aplicar.
/// - [capacidadePorViagem]: capacidade maxima do aplicador em UMA viagem, na
///   mesma unidade de [quantidade].
///
/// Saida:
/// - Retorna o numero de viagens: a divisao arredondada para cima. Quantidade
///   igual a capacidade ainda e 1 viagem; quantidade zero e 0 viagem.
///
/// Observacao:
/// - A divisao e arredondada em 9 casas antes do arredondamento para cima.
///   Sem isso, um erro minusculo do computador (2.1 / 0.7 da
///   3.0000000000000004) criaria uma viagem que nao existe.
///
/// Erros:
/// - Lanca [CaldaException] se [quantidade] for negativa ou nao for um numero.
/// - Lanca [CaldaException] se [capacidadePorViagem] for menor ou igual a zero
///   ou nao for um numero.
/// - Lanca [CaldaException] se a conta der um numero de viagens absurdo.
int viagensNecessarias(double quantidade, double capacidadePorViagem) {
  if (!quantidade.isFinite) {
    throw CaldaException('A quantidade deve ser um numero valido.');
  }

  if (quantidade < 0) {
    throw CaldaException('A quantidade nao pode ser negativa.');
  }

  if (!capacidadePorViagem.isFinite || capacidadePorViagem <= 0) {
    throw CaldaException('A capacidade por viagem deve ser maior que zero.');
  }

  final razao = quantidade / capacidadePorViagem;
  if (!razao.isFinite || razao > 1e15) {
    throw CaldaException(
      'A quantidade e grande demais para a capacidade informada.',
    );
  }

  final viagens = double.parse(razao.toStringAsFixed(9)).ceil();

  // Quantidade minuscula, mas maior que zero, ainda precisa de uma viagem.
  if (quantidade > 0 && viagens == 0) {
    return 1;
  }

  return viagens;
}
