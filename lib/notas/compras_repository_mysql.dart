import 'package:caderno_fazenda/notas/compras_repository.dart';
import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';

/// Compras na tabela `nota_fiscal_item` do MySQL (script
/// `banco/notas_fiscais.sql`).
///
/// A tabela tem as mesmas colunas da planilha. Ela não substitui `compra` e
/// `item_compra` (o modelo do Diogo, ligado aos insumos de aplicação): guarda
/// TODAS as compras da fazenda, inclusive gasolina, peças e EPI, que não são
/// insumo de aplicação.
class ComprasRepositoryMysql implements ComprasRepository {
  final ConexaoMysql _banco;

  ComprasRepositoryMysql(this._banco);

  static const _colunas =
      'produto, data_compra, quantidade, unidade, especie, descricao, loja, '
      'numero_nf, valor_unidade, valor_total, origem, link';

  @override
  String get origem => 'MySQL na AWS (tabela nota_fiscal_item)';

  Map<String, Object?> _valores(ItemNota item) {
    return {
      'produto': item.produto,
      'data_compra': item.data == null ? null : dataSql(item.data!),
      'quantidade': item.quantidade,
      'unidade': item.unidade,
      'especie': item.especie,
      'descricao': item.descricao,
      'loja': item.loja,
      'numero_nf': item.numeroNf,
      'valor_unidade': item.valorUnidade,
      'valor_total': item.valorTotal,
      'origem': item.origem,
      'link': item.link,
    };
  }

  @override
  Future<List<ItemNota>> listarTodos() {
    return _banco.usar('listar compras', (conexao) async {
      final resultado = await conexao.execute(
        'SELECT id_nota_fiscal_item, $_colunas FROM nota_fiscal_item '
        'ORDER BY data_compra, id_nota_fiscal_item',
      );
      return [for (final linha in resultado.rows) _paraItem(linha.assoc())];
    });
  }

  @override
  Future<List<ItemNota>> adicionar(List<ItemNota> itens) {
    return _banco.usar('gravar compras', (conexao) async {
      return conexao.transactional((transacao) async {
        final ids = await inserirLinhas(transacao, 'nota_fiscal_item', [
          for (final item in itens) _valores(item),
        ]);
        return [
          for (final (i, item) in itens.indexed)
            item.copiar(semId: true)..definirId(ids[i]),
        ];
      });
    });
  }

  @override
  Future<void> atualizar(ItemNota item) {
    return _banco.usar('corrigir compra', (conexao) async {
      await conexao.execute(
        'UPDATE nota_fiscal_item SET produto = :produto, '
        'data_compra = :data_compra, quantidade = :quantidade, '
        'unidade = :unidade, especie = :especie, descricao = :descricao, '
        'loja = :loja, numero_nf = :numero_nf, '
        'valor_unidade = :valor_unidade, valor_total = :valor_total, '
        'origem = :origem, link = :link WHERE id_nota_fiscal_item = :id',
        {..._valores(item), 'id': item.id},
      );
    });
  }

  @override
  Future<bool> remover(int id) {
    return _banco.usar('excluir compra', (conexao) async {
      final r = await conexao.execute(
        'DELETE FROM nota_fiscal_item WHERE id_nota_fiscal_item = :id',
        {'id': id},
      );
      return r.affectedRows.toInt() > 0;
    });
  }

  @override
  Future<void> substituirTudo(List<ItemNota> itens) {
    return _banco.usar('trocar todas as compras', (conexao) async {
      await conexao.transactional((transacao) async {
        await transacao.execute('DELETE FROM nota_fiscal_item');
        await inserirLinhas(transacao, 'nota_fiscal_item', [
          for (final item in itens) _valores(item),
        ]);
      });
    });
  }

  ItemNota _paraItem(Map<String, dynamic> linha) {
    final data = textoOuNulo(linha['data_compra']);
    return ItemNota(
      id: inteiro(linha['id_nota_fiscal_item']),
      produto: linha['produto'].toString(),
      data: data == null ? null : DateTime.tryParse(data),
      quantidade: decimalOuNulo(linha['quantidade']),
      unidade: textoOuNulo(linha['unidade']) ?? 'Unidade',
      especie: textoOuNulo(linha['especie']) ?? '',
      descricao: textoOuNulo(linha['descricao']) ?? '',
      loja: textoOuNulo(linha['loja']) ?? '',
      numeroNf: textoOuNulo(linha['numero_nf']) ?? '',
      valorUnidade: decimalOuNulo(linha['valor_unidade']),
      valorTotal: decimalOuNulo(linha['valor_total']),
      origem: textoOuNulo(linha['origem']) ?? '',
      link: textoOuNulo(linha['link']) ?? '',
    );
  }
}

/// Onde guardar as compras conforme a conexão: no MySQL quando ele está
/// conectado; senão no arquivo CSV ([arquivoPadraoDeCompras]), para as
/// compras não sumirem mesmo com o banco fora do ar.
ComprasRepository escolherRepositorioDeCompras(
  ConexaoMysql? conexao, {
  String arquivo = arquivoPadraoDeCompras,
}) {
  return conexao == null
      ? ComprasRepositoryArquivo(arquivo)
      : ComprasRepositoryMysql(conexao);
}
