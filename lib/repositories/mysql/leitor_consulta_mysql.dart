import 'package:caderno_fazenda/galpao/contagem_galpao.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/repositories/memoria/estoque_auditoria_memoria.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

/// O que entrou no galpão de um insumo, somado por unidade de compra.
typedef EntradaDeInsumo = ({
  int insumoId,
  String unidadeMedida,
  double quantidade,

  /// A parte da [quantidade] que é recente (veja `somarEntradas`).
  double quantidadeRecente,

  /// Dia da compra mais nova.
  DateTime ultima,
});

/// Leituras auxiliares no MySQL para compor o estoque físico e o histórico de
/// auditoria das aplicações, e a gravação da entrada de produto no galpão.
///
/// Não lê valores financeiros, notas fiscais nem dados de compra em reais.
class LeitorConsultaMysql {
  final ConexaoMysql _banco;

  LeitorConsultaMysql(this._banco);

  /// Soma, por insumo e unidade, as quantidades de `item_compra`: é o que
  /// entrou no galpão. O que entrou a partir de [recentesDesde] vem também em
  /// `quantidadeRecente`.
  ///
  /// Se o banco falhar, lança `PersistenciaException`: devolver uma lista
  /// vazia faria todo produto aparecer como "Falta repor", sem aviso.
  Future<List<EntradaDeInsumo>> somarEntradas({
    required DateTime recentesDesde,
  }) {
    return _banco.usar('consultar entradas de insumos', (conexao) async {
      final resultado = await conexao.execute(
        'SELECT i.id_insumo, i.unidade_medida, '
        'SUM(i.quantidade) AS quantidade, '
        'SUM(IF(c.data_compra >= :desde, i.quantidade, 0)) AS recente, '
        'MAX(c.data_compra) AS ultima '
        'FROM item_compra i JOIN compra c ON c.id_compra = i.id_compra '
        'GROUP BY i.id_insumo, i.unidade_medida '
        'ORDER BY i.id_insumo, i.unidade_medida',
        {'desde': dataSql(recentesDesde)},
      );
      return [
        for (final linha in resultado.rows)
          (
            insumoId: inteiro(linha.colByName('id_insumo')),
            unidadeMedida: linha.colByName('unidade_medida').toString(),
            quantidade: decimal(linha.colByName('quantidade')),
            quantidadeRecente: decimal(linha.colByName('recente')),
            ultima: DateTime.parse(linha.colByName('ultima').toString()),
          ),
      ];
    });
  }

  /// O que entrou e o que foi aplicado dos [insumos], em litros e quilos, do
  /// dia [desde] em diante. Vem uma linha por entrada e, do que foi aplicado,
  /// uma por dia. Entrada em medida sem conversão (galão) fica de fora.
  Future<List<MovimentoGalpao>> movimentosDoGalpao(
    Set<int> insumos, {
    DateTime? desde,
  }) {
    if (insumos.isEmpty) {
      return Future.value(const []);
    }
    final quais = 'IN (${insumos.join(', ')})';
    String aPartirDe(String coluna) =>
        desde == null ? '' : "AND $coluna >= '${dataSql(desde)}' ";
    return _banco.usar('ler o que entrou e saiu do galpão', (conexao) async {
      final entradas = await conexao.execute(
        'SELECT i.id_item_compra, i.id_insumo, i.quantidade, '
        'i.unidade_medida, c.data_compra '
        'FROM item_compra i JOIN compra c ON c.id_compra = i.id_compra '
        'WHERE i.id_insumo $quais ${aPartirDe('c.data_compra')}',
      );
      final aplicado = await conexao.execute(
        'SELECT ai.id_insumo, ai.unidade_dose, a.data_aplicacao, '
        'SUM(t.hectares * ai.dose_realizada) AS quantidade '
        'FROM aplicacao_insumo ai '
        'JOIN aplicacao a ON a.id_aplicacao = ai.id_aplicacao '
        'JOIN aplicacao_talhao at ON at.id_aplicacao = ai.id_aplicacao '
        'JOIN talhao t ON t.id_talhao = at.id_talhao '
        'WHERE ai.dose_realizada IS NOT NULL AND ai.id_insumo $quais '
        '${aPartirDe('a.data_aplicacao')}'
        'GROUP BY ai.id_insumo, ai.unidade_dose, a.data_aplicacao',
      );
      return [
        for (final l in entradas.rows)
          if (normalizarEntradaEstoque(
                decimal(l.colByName('quantidade')),
                l.colByName('unidade_medida').toString(),
              )
              case final base?)
            MovimentoGalpao(
              insumoId: inteiro(l.colByName('id_insumo')),
              medida: base.unidadeDoseBase.split('/').first,
              dia: DateTime.parse(l.colByName('data_compra').toString()),
              entrada: inteiro(l.colByName('id_item_compra')),
              quantidade: base.quantidadeBase,
            ),
        for (final l in aplicado.rows)
          MovimentoGalpao(
            insumoId: inteiro(l.colByName('id_insumo')),
            medida: l.colByName('unidade_dose').toString().split('/').first,
            dia: DateTime.parse(l.colByName('data_aplicacao').toString()),
            quantidade: decimal(l.colByName('quantidade')),
          ),
      ];
    });
  }

  /// Texto que marca, em `compra.numero_nota`, a compra criada por uma
  /// entrada no galpão feita pelo programa (e não por uma nota de verdade).
  static const marcaEntradaGalpao = 'Entrada no galpão';

  /// Grava uma entrada de produto no galpão: uma `compra` com um
  /// `item_compra`, numa transação. É de `item_compra` que
  /// [somarEntradas] tira o que entrou, então a entrada passa a
  /// contar no estoque e não some quando o programa fecha.
  ///
  /// [quantidadeBase] já vem em litros ([unidadeBase] `L`) ou quilos (`kg`).
  /// A observação vai junto em `numero_nota` (a tabela `compra` não tem
  /// coluna própria), cortada nos 50 caracteres da coluna. Devolve o id do
  /// `item_compra`.
  Future<int> gravarEntradaGalpao({
    required int insumoId,
    required double quantidadeBase,
    required String unidadeBase,
    required DateTime data,
    String? observacao,
  }) {
    final unidade = switch (unidadeBase.split('/').first) {
      'L' => 'litro',
      'kg' => 'kg',
      _ => throw ArgumentError.value(unidadeBase, 'unidadeBase'),
    };
    final obs = observacao?.trim() ?? '';
    var nota = obs.isEmpty ? marcaEntradaGalpao : '$marcaEntradaGalpao - $obs';
    if (nota.length > 50) {
      nota = '${nota.substring(0, 47)}...';
    }
    return _banco.usar('gravar entrada no galpão', (conexao) async {
      return conexao.transactional((t) async {
        final idCompra = await inserirLinha(t, 'compra', {
          'data_compra': dataSql(data),
          'numero_nota': nota,
        });
        return inserirLinha(t, 'item_compra', {
          'id_compra': idCompra,
          'id_insumo': insumoId,
          'quantidade': arredondar(quantidadeBase, 3),
          'unidade_medida': unidade,
          'preco_unitario': null,
        });
      });
    });
  }

  /// Lê as últimas linhas de `historico_alteracoes`: as que os triggers
  /// escrevem e as que os gastos escrevem com o nome de quem fez. Com
  /// [antesDe], só as que vieram antes desse número.
  Future<List<EventoAuditoria>> lerHistoricoAlteracoes({
    int limite = 30,
    int? antesDe,
  }) async {
    final seguro = limite < 1 ? 1 : (limite > 200 ? 200 : limite);
    try {
      return await _banco.usar('consultar histórico de alterações', (
        conexao,
      ) async {
        final resultado = await conexao.execute(
          'SELECT id_historico, tabela_afetada, chave_registro, acao, usuario, '
          // CAST porque o driver entrega texto tirado de JSON como bytes.
          "data_hora, CAST(COALESCE(NULLIF(dados->>'\$.descricao', ''), "
          "dados->>'\$.conta', dados->>'\$.historico', dados->>'\$.nome') "
          "AS CHAR(160)) AS nome, CAST(dados->>'\$.valor' AS CHAR(30)) AS valor "
          'FROM (SELECT *, COALESCE(dados_novos, dados_anteriores) AS dados '
          'FROM historico_alteracoes '
          '${antesDe == null ? '' : 'WHERE id_historico < :antes '}'
          'ORDER BY id_historico DESC LIMIT :limite) AS mudancas '
          'ORDER BY id_historico DESC',
          {'limite': seguro, 'antes': ?antesDe},
        );
        return [for (final linha in resultado.rows) _paraEvento(linha.assoc())];
      });
    } catch (_) {
      return const [];
    }
  }

  /// Como cada tabela do histórico aparece na tela.
  static const _registros = {
    'aplicacao': 'Aplicação',
    'aplicacao_insumo': 'Produto da aplicação',
    'aplicacao_talhao': 'Talhão da aplicação',
    'insumo': 'Produto',
    'conta_mes': 'Gasto',
    'pagamento_despesa': 'Pagamento',
    'conta_fixa_valor': 'Gasto fixo',
    'banco_lancamento': 'Saída do banco',
    'gasto_anexo': 'Recibo',
    'contagem_galpao': 'Contagem do galpão',
    'preco_insumo': 'Preço do produto',
    'atestado': 'Atestado',
  };

  EventoAuditoria _paraEvento(Map<String, dynamic> linha) {
    final tabela = linha['tabela_afetada'].toString();
    final chave = linha['chave_registro'].toString();
    final acaoBruta = linha['acao'].toString();
    final acao = switch (acaoBruta) {
      'INSERT' => 'CADASTRO',
      'UPDATE' => 'ALTERAÇÃO',
      'DELETE' => 'EXCLUSÃO',
      _ => acaoBruta,
    };
    final registro = _registros[tabela] ?? tabela;
    final detalhes = [
      ?textoOuNulo(linha['nome']),
      if (double.tryParse('${linha['valor']}') case final valor?) reais(valor),
    ].join(', ');
    return EventoAuditoria(
      id: inteiro(linha['id_historico']),
      dataHora: DateTime.parse(linha['data_hora'].toString()),
      tabela: tabela,
      chaveRegistro: chave,
      acao: acao,
      resumo: [
        int.tryParse(chave) == null
            ? '$registro ($chave)'
            : '$registro nº $chave',
        if (detalhes.isNotEmpty) detalhes,
      ].join(': '),
      origem: linha['usuario'].toString(),
    );
  }
}
