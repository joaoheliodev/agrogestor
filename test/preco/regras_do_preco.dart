import 'package:caderno_fazenda/preco/preco_insumo.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import 'cenario_preco.dart';

/// O que vale para o preço guardado na memória e no MySQL.
void regrasDoPreco({
  required Repositorios Function() novos,
  required String Function() sufixo,
}) {
  late CenarioPreco fazenda;

  setUp(() async {
    fazenda = await CenarioPreco.criar(novos(), sufixo: sufixo());
  });

  Future<void> salvar(Map<ProdutoEMedida, double?> mudancas) =>
      fazenda.repos.precos.salvar(
        mudancas,
        nomes: {fazenda.fungicida.id!: fazenda.fungicida.nome},
        por: 'Secretária Teste',
      );

  test('guarda, troca e tira; litro e quilo são preços à parte', () async {
    final id = fazenda.fungicida.id!;
    final porLitro = (insumoId: id, unidade: litros);
    final porQuilo = (insumoId: id, unidade: quilos);
    Future<Map<ProdutoEMedida, double>> meus() async => {
      for (final e in (await fazenda.repos.precos.listar()).entries)
        if (e.key.insumoId == id) e.key: e.value,
    };

    expect(await meus(), isEmpty);
    await salvar({porLitro: 45.9, porQuilo: 2.3456});
    expect(await meus(), {porLitro: 45.9, porQuilo: 2.3456});
    await salvar({porLitro: 50});
    expect(await meus(), {porLitro: 50, porQuilo: 2.3456});
    await salvar({porLitro: null});
    expect(await meus(), {porQuilo: 2.3456});
    // Tirar de novo não dá erro.
    await salvar({porLitro: null});
  });
}
