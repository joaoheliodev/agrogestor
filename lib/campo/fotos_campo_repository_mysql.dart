import 'dart:convert';
import 'dart:typed_data';

import 'package:caderno_fazenda/campo/fotos_campo.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/arquivo_no_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

/// Fotos nas tabelas `lancamento_campo_foto` e `lancamento_campo_foto_conteudo`
/// (`banco/contagem_equipamentos_fotos.sql`). Quem anuncia cada foto é
/// `CampoRepositoryMysql.inserirLancamento`, junto com a anotação.
class FotosCampoRepositoryMysql implements FotosCampoRepository {
  final ConexaoMysql _banco;

  FotosCampoRepositoryMysql(this._banco);

  @override
  Future<Map<int, List<FotoCampo>>> listarPorLancamentos(
    Iterable<int> lancamentos,
  ) async {
    if (lancamentos.isEmpty) {
      return const {};
    }
    return _banco.usar('listar fotos do celular', (c) async {
      final r = await c.execute(
        'SELECT f.*, i.id_lancamento_campo_foto IS NOT NULL AS tem_imagem '
        'FROM lancamento_campo_foto f '
        'LEFT JOIN lancamento_campo_foto_conteudo i '
        'ON i.id_lancamento_campo_foto = f.id_lancamento_campo_foto '
        'WHERE f.id_lancamento_campo IN (${lancamentos.join(', ')}) '
        'ORDER BY f.id_lancamento_campo_foto',
      );
      final fotos = <int, List<FotoCampo>>{};
      for (final linha in r.rows) {
        final l = linha.assoc();
        (fotos[inteiro(l['id_lancamento_campo'])] ??= []).add(
          FotoCampo(
            id: inteiro(l['id_lancamento_campo_foto']),
            recebida: l['recebida_em'] != null,
            temImagem: inteiro(l['tem_imagem']) == 1,
          ),
        );
      }
      return fotos;
    });
  }

  @override
  Future<bool> guardar({
    required String codigo,
    required int usuarioId,
    required Uint8List imagem,
  }) => _banco.usar(
    'guardar foto do celular',
    (c) => c.transactional((t) async {
      // A trava faz a mesma foto, mandada duas vezes ao mesmo tempo, esperar.
      final r = await t.execute(
        'SELECT f.id_lancamento_campo_foto, f.recebida_em '
        'FROM lancamento_campo_foto f JOIN lancamento_campo l '
        'ON l.id_lancamento_campo = f.id_lancamento_campo '
        'WHERE f.codigo = :codigo AND l.id_usuario_campo = :usuario '
        'FOR UPDATE',
        {'codigo': codigo, 'usuario': usuarioId},
      );
      final foto = r.rows.firstOrNull?.assoc();
      if (foto == null || foto['recebida_em'] != null) {
        return foto != null;
      }
      final id = inteiro(foto['id_lancamento_campo_foto']);
      await t.execute(
        'INSERT INTO lancamento_campo_foto_conteudo '
        '(id_lancamento_campo_foto, conteudo) '
        "VALUES ($id, FROM_BASE64('${base64.encode(imagem)}'))",
      );
      await t.execute(
        'UPDATE lancamento_campo_foto SET recebida_em = UTC_TIMESTAMP() '
        'WHERE id_lancamento_campo_foto = $id',
      );
      return true;
    }),
  );

  @override
  Future<Uint8List?> imagem(int id) => lerArquivoNoBanco(
    _banco,
    tabela: 'lancamento_campo_foto_conteudo',
    chave: 'id_lancamento_campo_foto',
    id: id,
  );
}
