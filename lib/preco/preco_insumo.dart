import 'package:caderno_fazenda/models/unidade_dose.dart';

/// O produto e a medida em que ele foi aplicado: por litro e por quilo são
/// preços diferentes.
typedef ProdutoEMedida = ({int insumoId, UnidadeDose unidade});

/// Casas decimais do preço no banco (`DECIMAL(12,4)`): adubo comprado por
/// tonelada dá R$ 2,345 o quilo.
const casasDoPreco = 4;

/// Maior preço que cabe no banco.
const double precoMaximoNoBanco = 99999999.9999;

/// Os dois preços são o mesmo, na precisão do banco. Nulo é sem preço.
bool mesmoPreco(double? a, double? b) => a == null || b == null
    ? a == b
    : a.toStringAsFixed(casasDoPreco) == b.toStringAsFixed(casasDoPreco);

/// Onde fica o preço de cada produto da aba **Preço**. Nenhuma outra conta do
/// sistema depende dele.
abstract interface class PrecoInsumoRepository {
  Future<Map<ProdutoEMedida, double>> listar();

  /// Grava só o que está em [mudancas]; preço nulo tira o que havia. [nomes]
  /// é o nome de cada produto, para o histórico dizer qual foi.
  Future<void> salvar(
    Map<ProdutoEMedida, double?> mudancas, {
    required Map<int, String> nomes,
    required String por,
  });
}

/// Preços na memória: somem quando o programa fecha.
class PrecoInsumoRepositoryMemoria implements PrecoInsumoRepository {
  final _precos = <ProdutoEMedida, double>{};

  @override
  Future<Map<ProdutoEMedida, double>> listar() async => {..._precos};

  @override
  Future<void> salvar(
    Map<ProdutoEMedida, double?> mudancas, {
    required Map<int, String> nomes,
    required String por,
  }) async {
    for (final MapEntry(:key, :value) in mudancas.entries) {
      if (value == null) {
        _precos.remove(key);
      } else {
        _precos[key] = value;
      }
    }
  }
}
