import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Um mês de referência (competência), como `2026-10`.
class Competencia implements Comparable<Competencia> {
  final int ano;
  final int mes;

  const Competencia(this.ano, this.mes);

  /// O mês de uma data.
  Competencia.de(DateTime data) : this(data.year, data.month);

  static const List<String> _abreviados = [
    'JAN',
    'FEV',
    'MAR',
    'ABR',
    'MAI',
    'JUN',
    'JUL',
    'AGO',
    'SET',
    'OUT',
    'NOV',
    'DEZ',
  ];

  /// Lê o mês como aparece na planilha: `out./2026`, `out/2026`,
  /// `outubro de 2026`, `2026-10`, `10/2026` ou uma data `01/10/2026`.
  static Competencia? ler(String texto) {
    final limpo = texto.trim();
    if (limpo.isEmpty) {
      return null;
    }
    final iso = RegExp(r'^(\d{4})-(\d{1,2})$').firstMatch(limpo);
    if (iso != null) {
      return _valida(int.parse(iso.group(1)!), int.parse(iso.group(2)!));
    }
    final br = RegExp(r'^(\d{1,2})/(\d{4})$').firstMatch(limpo);
    if (br != null) {
      return _valida(int.parse(br.group(2)!), int.parse(br.group(1)!));
    }
    final data = lerDataBr(limpo);
    if (data != null) {
      return Competencia.de(data);
    }
    final palavras = normalizar(limpo)
        .split(' ')
        .where((p) => p != 'DE')
        .toList();
    if (palavras.length == 2 && palavras[0].length >= 3) {
      final indice = _abreviados.indexOf(palavras[0].substring(0, 3));
      final ano = int.tryParse(palavras[1]);
      if (indice >= 0 && ano != null) {
        return _valida(ano, indice + 1);
      }
    }
    return null;
  }

  static Competencia? _valida(int ano, int mes) {
    if (mes < 1 || mes > 12 || ano < 1900 || ano > 2999) {
      return null;
    }
    return Competencia(ano, mes);
  }

  /// `2026-10`, o formato da chave "Conta | 2026-10" da planilha.
  String get iso => '$ano-${mes.toString().padLeft(2, '0')}';

  /// `out./2026`, como a planilha mostra.
  String get curto => '${nomesDosMeses[mes - 1].substring(0, 3)}./$ano';

  /// `outubro de 2026`.
  String get porExtenso => '${nomesDosMeses[mes - 1]} de $ano';

  Competencia get seguinte =>
      mes == 12 ? Competencia(ano + 1, 1) : Competencia(ano, mes + 1);

  Competencia get anterior =>
      mes == 1 ? Competencia(ano - 1, 12) : Competencia(ano, mes - 1);

  /// O mesmo mês, [anos] antes.
  Competencia menosAnos(int anos) => Competencia(ano - anos, mes);

  bool contem(DateTime data) => data.year == ano && data.month == mes;

  @override
  int compareTo(Competencia outra) =>
      ano != outra.ano ? ano.compareTo(outra.ano) : mes.compareTo(outra.mes);

  @override
  bool operator ==(Object other) =>
      other is Competencia && other.ano == ano && other.mes == mes;

  @override
  int get hashCode => ano * 100 + mes;

  @override
  String toString() => iso;
}

/// Os meses de [de] até [ate], com os dois.
Iterable<Competencia> mesesEntre(Competencia de, Competencia ate) sync* {
  for (var m = de; m.compareTo(ate) <= 0; m = m.seguinte) {
    yield m;
  }
}

/// "dezembro de 2026", "janeiro a março de 2026", "novembro de 2026 a janeiro
/// de 2027".
String mesesPorExtenso(Competencia de, Competencia ate) {
  if (de == ate) {
    return de.porExtenso;
  }
  return de.ano == ate.ano
      ? '${nomesDosMeses[de.mes - 1]} a ${ate.porExtenso}'
      : '${de.porExtenso} a ${ate.porExtenso}';
}
