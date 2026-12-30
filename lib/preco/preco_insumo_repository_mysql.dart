import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/preco/preco_insumo.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';

/// Preços na tabela `preco_insumo` (`banco/preco_insumo.sql`). Cada mudança
/// deixa no histórico quem mudou e para quanto.
class PrecoInsumoRepositoryMysql implements PrecoInsumoRepository {
  static const _tabela = 'preco_insumo';

  final ConexaoMysql _banco;

  PrecoInsumoRepositoryMysql(this._banco);

  @override
  Future<Map<ProdutoEMedida, double>> listar() =>
      _banco.usar('ler o preço dos produtos', (c) async {
        final r = await c.execute(
          'SELECT id_insumo, medida, preco FROM $_tabela',
        );
        return {
          for (final linha in r.rows.map((l) => l.assoc()))
            (
              insumoId: inteiro(linha['id_insumo']),
              unidade: UnidadeDose.deTexto('${linha['medida']}/ha'),
            ): decimal(
              linha['preco'],
            ),
        };
      });

  @override
  Future<void> salvar(
    Map<ProdutoEMedida, double?> mudancas, {
    required Map<int, String> nomes,
    required String por,
  }) => _banco.transacao('guardar o preço dos produtos', (t) async {
    for (final MapEntry(key: (:insumoId, :unidade), value: preco)
        in mudancas.entries) {
      final chave = {'insumo': insumoId, 'medida': unidade.medida};
      if (preco == null) {
        await t.execute(
          'DELETE FROM $_tabela WHERE id_insumo = :insumo AND medida = :medida',
          chave,
        );
      } else {
        await t.execute(
          'INSERT INTO $_tabela (id_insumo, medida, preco) '
          'VALUES (:insumo, :medida, :preco) '
          'ON DUPLICATE KEY UPDATE preco = VALUES(preco)',
          {...chave, 'preco': arredondar(preco, casasDoPreco)},
        );
      }
      await anotarNoHistorico(
        t,
        tabela: _tabela,
        id: insumoId,
        acao: preco == null ? 'DELETE' : 'UPDATE',
        dados: {
          'nome': '${nomes[insumoId]}, por ${unidade.porExtenso}',
          'valor': ?preco,
        },
        por: por,
      );
    }
  });
}
