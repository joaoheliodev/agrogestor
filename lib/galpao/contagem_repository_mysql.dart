import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/galpao/contagem_galpao.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';

/// Contagens na tabela `contagem_galpao`
/// (`banco/contagem_equipamentos_fotos.sql`). Cada uma deixa no histórico quem
/// contou e quem desfez.
class ContagemRepositoryMysql implements ContagemRepository {
  static const _tabela = 'contagem_galpao';

  final ConexaoMysql _banco;

  ContagemRepositoryMysql(this._banco);

  static ContagemGalpao _contagem(Map<String, Object?> l) => ContagemGalpao(
    id: inteiro(l['id_contagem_galpao']),
    insumoId: inteiro(l['id_insumo']),
    medida: l['medida'].toString(),
    quantidade: decimal(l['quantidade']),
    dia: DateTime.parse(l['dia'].toString()),
    antesDoServico: inteiro(l['antes_do_servico']) == 1,
    ultimaEntrada: inteiro(l['ultima_entrada']),
    por: l['contado_por'].toString(),
    quando: DateTime.parse(l['contado_em'].toString()),
  );

  @override
  Future<List<ContagemGalpao>> listar({int? insumoId}) =>
      _banco.usar('ler as contagens do galpão', (c) async {
        final r = await c.execute(
          'SELECT * FROM $_tabela '
          '${insumoId == null ? '' : 'WHERE id_insumo = :insumo '}'
          'ORDER BY dia, antes_do_servico DESC, id_contagem_galpao',
          {'insumo': ?insumoId},
        );
        return [for (final l in r.rows) _contagem(l.assoc())];
      });

  @override
  Future<List<ContagemGalpao>> valendo() =>
      _banco.usar('ler as contagens do galpão', (c) async {
        final r = await c.execute(
          'SELECT * FROM (SELECT g.*, ROW_NUMBER() OVER ('
          'PARTITION BY id_insumo, medida '
          'ORDER BY dia DESC, antes_do_servico, id_contagem_galpao DESC'
          ') AS vez FROM $_tabela g) AS todas WHERE vez = 1',
        );
        return [for (final l in r.rows) _contagem(l.assoc())];
      });

  @override
  Future<void> incluir(ContagemGalpao contagem, {required String produto}) =>
      _banco.transacao('guardar a contagem do galpão', (t) async {
        final dados = _dados(contagem);
        final id = await inserirLinha(t, _tabela, dados);
        await anotarNoHistorico(
          t,
          tabela: _tabela,
          id: id,
          acao: 'INSERT',
          dados: {'nome': _noHistorico(contagem, produto), ...dados},
          por: contagem.por,
        );
        contagem.definirId(id);
      });

  @override
  Future<void> remover(
    ContagemGalpao contagem, {
    required String produto,
    required String por,
  }) => _banco.transacao('desfazer a contagem do galpão', (t) async {
    final r = await t.execute(
      'DELETE FROM $_tabela WHERE id_contagem_galpao = :id',
      {'id': contagem.id},
    );
    if (r.affectedRows > BigInt.zero) {
      await anotarNoHistorico(
        t,
        tabela: _tabela,
        id: contagem.id!,
        acao: 'DELETE',
        dados: {'nome': _noHistorico(contagem, produto), ..._dados(contagem)},
        por: por,
      );
    }
  });

  static Map<String, Object?> _dados(ContagemGalpao c) => {
    'id_insumo': c.insumoId,
    'medida': c.medida,
    'quantidade': c.quantidade,
    'dia': dataSql(c.dia),
    'antes_do_servico': c.antesDoServico ? 1 : 0,
    'ultima_entrada': c.ultimaEntrada,
    'contado_por': c.por,
    'contado_em': dataHoraSql(c.quando),
  };

  /// O que a tela Histórico mostra da contagem.
  static String _noHistorico(ContagemGalpao c, String produto) =>
      '$produto, ${formatarCompacto(c.quantidade, 3)} ${c.medida} em '
      '${formatarData(c.dia)}';
}
