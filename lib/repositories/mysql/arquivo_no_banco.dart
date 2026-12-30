import 'dart:typed_data';

import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

/// Quantos bytes vêm por vez. O driver junta cada linha do banco aos
/// pedacinhos, e refaz tudo a cada um: uma foto de 1 MB de uma vez parava o
/// site por 4 segundos, e aos pedaços leva 0,2.
const _pedaco = 16 * 1024;

/// Lê a coluna `conteudo` da linha [id] de [tabela], em que [chave] é a chave
/// primária. Null se a linha não existe.
Future<Uint8List?> lerArquivoNoBanco(
  ConexaoMysql banco, {
  required String tabela,
  required String chave,
  required int id,
}) async {
  final bytes = BytesBuilder(copy: false);
  while (true) {
    // Um pedido por pedaço: quem está em outra tela passa no meio.
    final pedaco = await banco.usar('ler arquivo', (c) async {
      final r = await c.execute(
        'SELECT SUBSTRING(conteudo, ${bytes.length + 1}, $_pedaco) '
        'FROM $tabela WHERE $chave = $id',
      );
      return r.rows.firstOrNull?.colAt(0) as Uint8List?;
    });
    if (pedaco == null) {
      return null;
    }
    bytes.add(pedaco);
    if (pedaco.length < _pedaco) {
      return bytes.takeBytes();
    }
  }
}
