import 'dart:convert';
import 'dart:typed_data';

import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Recibos nas tabelas `gasto_anexo` e `gasto_anexo_conteudo`
/// (`banco/gastos.sql`).
class RecibosRepositoryMysql implements RecibosRepository {
  final ConexaoMysql _banco;

  RecibosRepositoryMysql(this._banco);

  /// Quantos bytes da foto vêm por vez. O driver junta cada linha do banco aos
  /// pedacinhos, e refaz tudo a cada um: uma foto de 1 MB de uma vez parava o
  /// site por 4 segundos, e aos pedaços leva 0,2.
  static const _pedaco = 16 * 1024;

  static Recibo _recibo(Map<String, Object?> l) => Recibo(
    id: inteiro(l['id_gasto_anexo']),
    idGasto: inteiro(l['id_conta_mes']),
    nome: l['nome']! as String,
    formato: FormatoRecibo.doMime(l['tipo']! as String),
    tamanho: inteiro(l['tamanho']),
    por: l['enviado_por']! as String,
    em: DateTime.parse(l['enviado_em'].toString()),
    temFoto: inteiro(l['tem_foto']) == 1,
  );

  Future<List<Recibo>> _ler(String onde, int valor) =>
      _banco.usar('ler recibos', (c) async {
        final r = await c.execute(
          'SELECT a.*, c.id_gasto_anexo IS NOT NULL AS tem_foto '
          'FROM gasto_anexo a LEFT JOIN gasto_anexo_conteudo c '
          'ON c.id_gasto_anexo = a.id_gasto_anexo '
          'WHERE a.$onde = :valor ORDER BY a.id_gasto_anexo',
          {'valor': valor},
        );
        return [for (final l in r.rows) _recibo(l.assoc())];
      });

  @override
  Future<Set<int>> gastosComRecibo() => _banco.usar('ler recibos', (c) async {
    final r = await c.execute(
      'SELECT DISTINCT a.id_conta_mes FROM gasto_anexo a '
      'JOIN gasto_anexo_conteudo c ON c.id_gasto_anexo = a.id_gasto_anexo',
    );
    return {for (final l in r.rows) inteiro(l.colAt(0))};
  });

  @override
  Future<List<Recibo>> doGasto(int idGasto) => _ler('id_conta_mes', idGasto);

  @override
  Future<Recibo?> comId(int id) async =>
      (await _ler('id_gasto_anexo', id)).firstOrNull;

  @override
  Future<Uint8List?> conteudo(Recibo recibo) async {
    final bytes = BytesBuilder(copy: false);
    while (bytes.length < recibo.tamanho) {
      // Um pedido por pedaço: quem está em outra tela passa no meio.
      final pedaco = await _banco.usar('ler recibo', (c) async {
        final r = await c.execute(
          'SELECT SUBSTRING(conteudo, ${bytes.length + 1}, $_pedaco) '
          'FROM gasto_anexo_conteudo WHERE id_gasto_anexo = ${recibo.id}',
        );
        return r.rows.firstOrNull?.colAt(0) as Uint8List?;
      });
      if (pedaco == null || pedaco.isEmpty) {
        return null;
      }
      bytes.add(pedaco);
    }
    return bytes.takeBytes();
  }

  @override
  Future<void> guardar(
    int idGasto,
    List<NovoRecibo> novos, {
    required String por,
    required DateTime em,
  }) => _banco.usar(
    'guardar recibo',
    (c) => c.transactional((t) async {
      final quantos = await t.execute(
        'SELECT COUNT(*) FROM gasto_anexo WHERE id_conta_mes = :gasto',
        {'gasto': idGasto},
      );
      conferirQuantosRecibos(
        inteiro(quantos.rows.first.colAt(0)),
        novos.length,
      );
      for (final n in novos) {
        final dados = {
          'id_conta_mes': idGasto,
          'nome': n.nome,
          'tipo': n.formato.mime,
          'tamanho': n.conteudo.length,
          'enviado_por': por,
          'enviado_em': dataHoraSql(em),
        };
        final [id] = await inserirLinhas(t, 'gasto_anexo', [dados]);
        await t.execute(
          'INSERT INTO gasto_anexo_conteudo (id_gasto_anexo, conteudo) '
          "VALUES ($id, FROM_BASE64('${base64.encode(n.conteudo)}'))",
        );
        await _anotar(t, id, 'INSERT', dados, por);
      }
    }),
  );

  @override
  Future<void> apagar(Recibo recibo, {required String por}) => _banco.usar(
    'apagar recibo',
    (c) => c.transactional((t) async {
      final r = await t.execute(
        'DELETE FROM gasto_anexo WHERE id_gasto_anexo = :id',
        {'id': recibo.id},
      );
      if (r.affectedRows > BigInt.zero) {
        await _anotar(t, recibo.id, 'DELETE', {
          'id_conta_mes': recibo.idGasto,
          'nome': recibo.nome,
          'enviado_por': recibo.por,
        }, por);
      }
    }),
  );

  static Future<void> _anotar(
    MySQLConnection t,
    int id,
    String acao,
    Map<String, Object?> dados,
    String por,
  ) => inserirLinhas(t, 'historico_alteracoes', [
    {
      'tabela_afetada': 'gasto_anexo',
      'chave_registro': '$id',
      'acao': acao,
      'dados_anteriores': acao == 'DELETE' ? jsonEncode(dados) : null,
      'dados_novos': acao == 'DELETE' ? null : jsonEncode(dados),
      'usuario': por,
    },
  ]);

  /// O próprio banco apaga os recibos junto com o gasto.
  @override
  Future<void> manterSo(Set<int> gastos) async {}
}
