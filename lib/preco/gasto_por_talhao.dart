import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/preco/preco_insumo.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';

/// Um produto aplicado num talhão e quanto ele custou. [valor] é nulo quando o
/// produto ainda não tem preço.
typedef ProdutoNoTalhao = ({ConsumoInsumoNoTalhao uso, double? valor});

/// Quanto um talhão gastou de produto numa safra, em reais.
class GastoDoTalhao {
  final ConsumoTalhaoSafra consumo;

  /// Só o que foi mesmo aplicado: dose planejada ainda não é gasto.
  final List<ProdutoNoTalhao> produtos;

  const GastoDoTalhao({required this.consumo, required this.produtos});

  /// A soma dos produtos que têm preço.
  double get total =>
      centavos(produtos.fold(0.0, (soma, p) => soma + (p.valor ?? 0)));

  double get porHectare => total / consumo.talhao.hectares;

  /// Os produtos que ficaram de fora do [total].
  List<Insumo> get semPreco => [
    for (final p in produtos)
      if (p.valor == null) p.uso.insumo,
  ];

  bool get temAlgumPreco => produtos.any((p) => p.valor != null);
}

/// Quanto cada talhão de [consumos] gastou, com os [precos] de hoje. Talhão em
/// que nada foi aplicado ainda fica de fora.
///
/// Cada produto é arredondado para centavos antes de somar: assim a soma do que
/// aparece na tela é o total que aparece na tela.
List<GastoDoTalhao> gastoPorTalhao(
  Iterable<ConsumoTalhaoSafra> consumos,
  Map<ProdutoEMedida, double> precos,
) => [
  for (final consumo in consumos)
    if (_produtos(consumo, precos) case final produtos when produtos.isNotEmpty)
      GastoDoTalhao(consumo: consumo, produtos: produtos),
];

List<ProdutoNoTalhao> _produtos(
  ConsumoTalhaoSafra consumo,
  Map<ProdutoEMedida, double> precos,
) => [
  for (final uso in consumo.insumos)
    if (uso.quantidadeAplicada > 0)
      (
        uso: uso,
        valor: switch (precos[(
          insumoId: uso.insumo.id!,
          unidade: uso.unidade,
        )]) {
          null => null,
          final preco => centavos(uso.quantidadeAplicada * preco),
        },
      ),
];
