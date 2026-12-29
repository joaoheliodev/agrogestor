import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/parametros_repository.dart';
import 'package:test/test.dart';

void main() {
  test(
    'ParametrosRepositoryMemoria inicia com padrão e persiste troca',
    () async {
      final repo = ParametrosRepositoryMemoria();
      final inicial = await repo.carregar();
      expect(inicial.toleranciaSobredosePercentual, 10);
      expect(inicial.limiteChuvaHoras, 3);
      expect(inicial.fatorCompra, 0.95);

      final novos = ParametrosOperacionais(
        toleranciaSobredosePercentual: 15,
        limiteChuvaHoras: 4.5,
        fatorCompra: 0.92,
        nomeFazenda: 'Fazenda Teste',
      );
      await repo.gravar(novos);
      final lido = await repo.carregar();
      expect(lido.toleranciaSobredosePercentual, 15);
      expect(lido.limiteChuvaHoras, 4.5);
      expect(lido.fatorCompra, 0.92);
      expect(lido.nomeFazenda, 'Fazenda Teste');
    },
  );

  test('ParametrosOperacionais recusa valores inválidos', () {
    expect(
      () => ParametrosOperacionais(toleranciaSobredosePercentual: -1),
      throwsA(isA<DadoInvalidoException>()),
    );
    expect(
      () => ParametrosOperacionais(
        toleranciaSobredosePercentual: 5,
        limiteChuvaHoras: 0,
      ),
      throwsA(isA<DadoInvalidoException>()),
    );
    expect(
      () => ParametrosOperacionais(
        toleranciaSobredosePercentual: 5,
        fatorCompra: 0,
      ),
      throwsA(isA<DadoInvalidoException>()),
    );
  });
}
