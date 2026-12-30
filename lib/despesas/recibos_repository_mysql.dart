import 'dart:convert';
import 'dart:typed_data';

import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/arquivo_no_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Recibos nas tabelas `gasto_anexo` e `gasto_anexo_conteudo`
/// (`banco/gastos.sql`).
class RecibosRepositoryMysql implements RecibosRepository {
  final ConexaoMysql _banco;

  RecibosRepositoryMysql(this._banco);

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
  Future<Uint8List?> conteudo(Recibo recibo) => lerArquivoNoBanco(
    _banco,
    tabela: 'gasto_anexo_conteudo',
    chave: 'id_gasto_anexo',
    id: recibo.id,
  );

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
  ) => anotarNoHistorico(
    t,
    tabela: 'gasto_anexo',
    id: id,
    acao: acao,
    dados: dados,
    por: por,
  );

  /// O próprio banco apaga os recibos junto com o gasto.
  @override
  Future<void> manterSo(Set<int> gastos) async {}
}
