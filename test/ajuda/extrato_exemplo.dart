import 'dart:convert';

/// Uma linha para montar um extrato de teste. Valor negativo é dinheiro que
/// saiu.
typedef LinhaDeTeste = (
  String dia,
  String valor,
  String historico, {
  String documento,
});

/// Um extrato OFX como o do Banco do Brasil, com dados inventados.
///
/// [fecharMarcas] escreve no estilo novo (XML); sem ele, no antigo, que não
/// fecha as marcas.
List<int> extratoDeTeste(
  List<LinhaDeTeste> linhas, {
  String conta = '12345-6',
  String? saldo = '1000.00',
  String diaDoSaldo = '20261223',
  bool fecharMarcas = false,
  String tipo = 'OTHER',
}) {
  String campo(String nome, String valor) =>
      fecharMarcas ? '<$nome>$valor</$nome>\r\n' : '<$nome>$valor\r\n';
  final texto = StringBuffer()
    ..write('OFXHEADER:100\r\nDATA:OFXSGML\r\nVERSION:102\r\n')
    ..write('ENCODING:USASCII\r\nCHARSET:1252\r\n\r\n')
    ..write('<OFX>\r\n<SIGNONMSGSRSV1><SONRS>\r\n')
    ..write(campo('DTSERVER', '20261223120000'))
    ..write('</SONRS></SIGNONMSGSRSV1>\r\n')
    ..write('<BANKMSGSRSV1><STMTTRNRS><STMTRS>\r\n')
    ..write('<BANKACCTFROM>\r\n')
    ..write(campo('BANKID', '001'))
    ..write(campo('ACCTID', conta))
    ..write('</BANKACCTFROM>\r\n<BANKTRANLIST>\r\n');
  for (final (i, l) in linhas.indexed) {
    final documento = l.documento;
    texto
      ..write('<STMTTRN>\r\n')
      ..write(campo('TRNTYPE', tipo))
      ..write(campo('DTPOSTED', '${l.$1}120000[-3:BRT]'))
      ..write(campo('TRNAMT', l.$2))
      // O número da linha se repete de propósito: há banco que faz isso.
      ..write(campo('FITID', '${l.$1}${i % 2}'))
      ..write(documento.isEmpty ? '' : campo('CHECKNUM', documento))
      ..write(campo('MEMO', l.$3))
      ..write('</STMTTRN>\r\n');
  }
  texto.write('</BANKTRANLIST>\r\n');
  if (saldo != null) {
    texto
      ..write('<LEDGERBAL>\r\n')
      ..write(campo('BALAMT', saldo))
      ..write(campo('DTASOF', diaDoSaldo))
      ..write('</LEDGERBAL>\r\n');
  }
  texto.write('</STMTRS></STMTTRNRS></BANKMSGSRSV1>\r\n</OFX>\r\n');
  return latin1.encode(texto.toString());
}
