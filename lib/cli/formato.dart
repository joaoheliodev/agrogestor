import 'package:caderno_fazenda/campo/receita.dart';
import 'package:caderno_fazenda/logica/alertas_operacionais.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/aplicacao_aplicador.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';

/// Número com [casas] casas decimais fixas e vírgula, como se escreve no
/// Brasil: `formatarNumero(2.8)` devolve `2,80`.
String formatarNumero(double valor, [int casas = 2]) {
  return valor.toStringAsFixed(casas).replaceAll('.', ',');
}

/// Número com no máximo [maximoCasas] casas, sem zeros sobrando à direita:
/// `10` vira `10` e `0.3450` vira `0,345`.
String formatarCompacto(double valor, [int maximoCasas = 4]) {
  var texto = valor.toStringAsFixed(maximoCasas);
  if (texto.contains('.')) {
    texto = texto.replaceFirst(RegExp(r'0+$'), '');
    texto = texto.replaceFirst(RegExp(r'\.$'), '');
  }
  if (texto == '-0') {
    texto = '0';
  }
  return texto.replaceAll('.', ',');
}

/// Data no formato dia/mês/ano: `06/11/2026`.
String formatarData(DateTime data) {
  final dia = data.day.toString().padLeft(2, '0');
  final mes = data.month.toString().padLeft(2, '0');
  return '$dia/$mes/${data.year}';
}

/// Data por extenso, com o dia da semana: `terça-feira, 22 de dezembro de
/// 2026`.
String formatarDiaPorExtenso(DateTime data) {
  const semana = [
    'segunda-feira',
    'terça-feira',
    'quarta-feira',
    'quinta-feira',
    'sexta-feira',
    'sábado',
    'domingo',
  ];
  const meses = [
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
  return '${semana[data.weekday - 1]}, ${data.day} de '
      '${meses[data.month - 1]} de ${data.year}';
}

/// Texto da decisão da regra da chuva. `null` quando a chuva não foi
/// informada.
String descreverChuva(DecisaoChuva? decisao) {
  return switch (decisao) {
    DecisaoChuva.reaplicar => 'choveu antes do limite: REAPLICAR',
    DecisaoChuva.naoReaplicar => 'choveu depois do limite: não reaplicar',
    DecisaoChuva.entradaInvalida => 'horas inválidas',
    null => 'não informada',
  };
}

/// Textos dos motivos de reaplicação, na ordem de [MotivoReaplicacao.values],
/// para montar as listas numeradas dos menus.
final List<String> textosDosMotivos = [
  for (final motivo in MotivoReaplicacao.values) motivo.texto,
];

/// Avisos de reaplicação de uma aplicação, um por causa: a chuva (quando a
/// decisão é reaplicar) e o [motivo] gravado. A chuva só aparece uma vez, mesmo
/// que o motivo gravado também seja chuva. A lista vazia quer dizer que nada
/// pede para refazer a aplicação.
List<String> avisosDeReaplicacao({
  required DecisaoChuva? chuva,
  required double limiteChuvaHoras,
  MotivoReaplicacao? motivo,
}) {
  final chuvaPedeReaplicar = chuva == DecisaoChuva.reaplicar;
  return [
    if (chuvaPedeReaplicar)
      'Choveu em menos de ${formatarCompacto(limiteChuvaHoras)} h: '
          'precisa reaplicar.',
    if (motivo != null &&
        !(chuvaPedeReaplicar && motivo == MotivoReaplicacao.chuva))
      'Marcada para reaplicar por ${motivo.texto}.',
  ];
}

/// Texto do resultado da regra da sobredose. `null` quando a dose realizada
/// não foi informada.
String descreverSobredose(StatusSobredose? status) {
  return switch (status) {
    StatusSobredose.ok => 'ok',
    StatusSobredose.atencao => 'atenção (dentro da tolerância)',
    StatusSobredose.critico => 'CRÍTICO (acima da tolerância)',
    StatusSobredose.entradaInvalida => 'dose inválida',
    null => 'sem dose realizada',
  };
}

/// Texto do resultado da regra da capacidade do aplicador.
String descreverResultadoCapacidade(ResultadoCapacidade resultado) {
  return switch (resultado) {
    ResultadoCapacidade.dentroDaCapacidade => 'cabe numa viagem só',
    ResultadoCapacidade.excedeu =>
      'não cabe numa viagem só (precisa de mais de uma)',
    ResultadoCapacidade.entradaInvalida =>
      'valores inválidos (volume negativo ou capacidade zero)',
  };
}

/// Texto das viagens que o aplicador faz para levar uma carga.
///
/// [viagens] é nulo quando o aplicador não tem capacidade cadastrada para a
/// [unidade] (`L` ou `kg`): aí o cálculo não é possível. Com [viagens] e
/// [capacidade] informados, o texto é como `2 viagens (até 70 L por viagem)`.
String descreverViagens(int? viagens, double? capacidade, String unidade) {
  if (viagens == null || capacidade == null) {
    return 'não calculadas (aplicador sem capacidade em $unidade)';
  }
  final quantas = viagens == 1 ? '1 viagem' : '$viagens viagens';
  return '$quantas (até ${formatarCompacto(capacidade)} $unidade por viagem)';
}

/// Escolhe entre o [singular] e o [plural] conforme a [quantidade]:
/// `plural(1, 'talhão', 'talhões')` devolve `talhão`.
String plural(int quantidade, String singular, String plural) {
  return quantidade == 1 ? singular : plural;
}

/// "Ana", "Ana e Bento", "Ana, Bento e Cida", "Ana, Bento e mais 5".
String nomesJuntos(List<String> nomes) => switch (nomes) {
  [] => '',
  [final um] => um,
  [final a, final b] => '$a e $b',
  [final a, final b, final c] => '$a, $b e $c',
  _ => '${nomes.take(2).join(', ')} e mais ${nomes.length - 2}',
};

/// [frase] com ponto no fim, sem dobrar o que ela já tem.
String comPonto(String frase) =>
    RegExp(r'[.?!]$').hasMatch(frase) ? frase : '$frase.';

/// O que a pessoa escreveu, entre aspas, para ela achar o engano. De um texto
/// enorme, colado no campo errado, vai só o começo.
String entreAspas(String escrito) {
  const maximo = 40;
  final letras = escrito.runes;
  return letras.length <= maximo
      ? '"$escrito"'
      : '"${String.fromCharCodes(letras.take(maximo))}..."';
}

/// Um insumo em uma linha: `Orkestra SC (Fungicida)` ou, com marca,
/// `Orkestra SC (Fungicida, BASF)`.
String descreverInsumo(Insumo insumo) {
  final marca = insumo.marca;
  if (marca == null) {
    return '${insumo.nome} (${insumo.tipo})';
  }
  return '${insumo.nome} (${insumo.tipo}, $marca)';
}

/// Um talhão em uma linha: `Sede / Chico1 - 2,80 ha`.
String descreverTalhao(Talhao talhao) {
  return '${talhao.area.nome} / ${talhao.nome} - '
      '${formatarNumero(talhao.hectares)} ha';
}

/// Os tipos de equipamento que trabalharam: `drone`, `trator e drone`.
String tiposDeEquipamento(Aplicacao aplicacao) =>
    {for (final p in aplicacao.partes) p.aplicador.tipo}.join(' e ');

/// Cada equipamento da aplicação. Quando foram vários, com o que cada um fez:
/// `Trator Valtra: 6 ha com 1.200 L (200 L/ha)`.
List<String> descreverEquipamentos(Aplicacao aplicacao) => [
  if (aplicacao.equipamentos.isEmpty) aplicacao.aplicador.descreverCapacidade(),
  for (final e in aplicacao.equipamentos)
    '${e.aplicador.nome}: ${formatarCompacto(e.hectares)} ha${_caldaDe(e)}',
];

String _caldaDe(AplicacaoAplicador e) {
  final taxa = e.taxaLitrosPorHa;
  if (taxa == null) {
    return '';
  }
  // O banco guarda a calda por hectare com duas casas. A conta de volta sobra ou
  // falta uns décimos em área grande, e ninguém mediu isso.
  final litros = quantidadeBr(taxa * e.hectares, e.hectares < 10 ? 1 : 0);
  return ' com $litros L (${quantidadeBr(taxa, 2)} L/ha)';
}

/// O total de calda e quanto dá por hectare: `1.200 L (150 L/ha)`. Com a calda
/// de cada equipamento, que já diz o seu por hectare, só o total. Nulo quando a
/// aplicação não tem o total guardado.
String? descreverCalda(Aplicacao aplicacao) {
  final litros = aplicacao.caldaTotalL;
  if (litros == null) {
    return null;
  }
  final total = '${quantidadeBr(litros, 2)} L';
  return aplicacao.equipamentos.isEmpty
      ? '$total (${quantidadeBr(litros / aplicacao.areaTotalHa, 2)} L/ha)'
      : '$total, somando todos';
}

/// A receita do agrônomo: `5 L a cada 1.000 L`.
String descreverReceita(Receita receita) =>
    '${formatarCompacto(receita.quantidade)} '
    '${descreverMedidaDaReceita(receita.medida)}';

/// `mL/100L` como se lê: `mL a cada 100 L`.
String descreverMedidaDaReceita(String medida) => medida
    .replaceFirst('/1000L', ' a cada 1.000 L')
    .replaceFirst('/100L', ' a cada 100 L');

/// Uma aplicação em uma linha, para escolher em uma lista:
/// `06/11/2026 | Pulverização | drone | Chico1, Chico2 (6,60 ha) | 2 insumos`.
/// Com [reaplicar], a linha termina com ` | REAPLICAR`.
String descreverAplicacao(Aplicacao aplicacao, {bool reaplicar = false}) {
  final talhoes = aplicacao.talhoes.map((t) => t.nome).join(', ');
  final area = formatarNumero(aplicacao.areaTotalHa);
  final quantidade = aplicacao.insumos.length;
  final palavra = plural(quantidade, 'insumo', 'insumos');
  final marca = reaplicar ? ' | REAPLICAR' : '';
  return '${formatarData(aplicacao.data)} | ${aplicacao.operacao.descricao} | '
      '${tiposDeEquipamento(aplicacao)} | $talhoes ($area ha) | '
      '$quantidade $palavra$marca';
}
