import 'package:caderno_fazenda/preco/gasto_por_talhao.dart';
import 'package:caderno_fazenda/preco/preco_insumo.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/services/parametros_repository.dart';
import 'package:test/test.dart';

import 'cenario_preco.dart';

void main() {
  late CenarioPreco fazenda;

  setUp(() async {
    fazenda = await CenarioPreco.criar(Repositorios.memoria());
  });

  Future<Map<String, GastoDoTalhao>> gastos(
    Map<ProdutoEMedida, double> precos,
  ) async => {
    for (final g in gastoPorTalhao(
      await ConsultaFazendaService(
        fazenda.repos,
        parametrosPadraoFazenda,
      ).consultarConsumoPorTalhaoESafra(),
      precos,
    ))
      g.consumo.talhao.nome: g,
  };

  ProdutoEMedida azul() => (insumoId: fazenda.fungicida.id!, unidade: litros);
  ProdutoEMedida verde() => (insumoId: fazenda.adubo.id!, unidade: quilos);

  test('cada talhão paga pelos seus hectares, em litro e em quilo', () async {
    // Uma aplicação só, em talhões de áreas diferentes.
    await fazenda.aplicou(
      {fazenda.fungicida: (0.5, litros), fazenda.adubo: (200, quilos)},
      talhoes: [fazenda.morro, fazenda.baixada],
    );
    final g = await gastos({azul(): 100, verde(): 2.345});
    // Morro: 5 L x 100 + 2.000 kg x 2,345.
    expect(g['Morro']!.total, 5190);
    expect(g['Morro']!.porHectare, 519);
    // Baixada: 1,25 L x 100 + 500 kg x 2,345.
    expect(g['Baixada']!.total, 1297.5);
    expect(g['Baixada']!.porHectare, 519);
    expect(g['Morro']!.semPreco, isEmpty);
  });

  test('soma todas as aplicações do talhão', () async {
    for (final dia in [1, 15]) {
      await fazenda.aplicou(
        {fazenda.fungicida: (0.3, litros)},
        talhoes: [fazenda.morro],
        dia: DateTime(2026, 12, dia),
      );
    }
    expect((await gastos({azul(): 50}))['Morro']!.total, 300);
  });

  test('produto sem preço fica fora da soma e é dito', () async {
    await fazenda.aplicou(
      {fazenda.fungicida: (0.5, litros), fazenda.adubo: (200, quilos)},
      talhoes: [fazenda.morro],
    );
    final g = (await gastos({azul(): 100}))['Morro']!;
    expect(g.total, 500);
    expect([for (final i in g.semPreco) i.nome], ['Adubo Verde']);
    expect(g.temAlgumPreco, isTrue);

    final nenhum = (await gastos({}))['Morro']!;
    expect(nenhum.temAlgumPreco, isFalse);
    expect(nenhum.total, 0);
  });

  test('preço do litro não vale para o quilo do mesmo produto', () async {
    await fazenda.aplicou(
      {fazenda.fungicida: (1, quilos)},
      talhoes: [fazenda.morro],
    );
    final g = (await gastos({azul(): 100}))['Morro']!;
    expect(g.temAlgumPreco, isFalse);
  });

  test('dose só planejada não é gasto', () async {
    await fazenda.aplicou(
      {fazenda.fungicida: (0.5, litros)},
      talhoes: [fazenda.morro],
      aplicada: false,
    );
    expect(await gastos({azul(): 100}), isEmpty);
  });

  test('o total é a soma dos valores mostrados, centavo por centavo', () async {
    await fazenda.aplicou(
      {fazenda.fungicida: (0.0333, litros), fazenda.adubo: (0.0333, quilos)},
      talhoes: [fazenda.morro],
    );
    final g = (await gastos({azul(): 10.01, verde(): 10.01}))['Morro']!;
    // 0,333 x 10,01 = 3,33333: cada um aparece como R$ 3,33.
    expect([for (final p in g.produtos) p.valor], [3.33, 3.33]);
    expect(g.total, 6.66);
  });
}
