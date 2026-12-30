import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/folha/salarios.dart';
import 'package:test/test.dart';

import 'regras_dos_salarios.dart';

void main() {
  regrasDosSalarios(abrir: () async => SalariosRepositoryMemoria());

  Salario salario({
    Competencia desde = const Competencia(2026, 1),
    double? bruto,
    double? liquido,
    double? porDia,
  }) => Salario(
    pessoaId: 1,
    nome: 'Fulano Teste',
    desde: desde,
    bruto: bruto,
    liquido: liquido,
    ganhoPorDia: porDia,
    por: 'Dona Teste',
    em: DateTime(2026),
  );

  test('vale o último mês que já começou', () {
    final lista = [
      salario(desde: const Competencia(2026, 6), bruto: 2000),
      salario(desde: const Competencia(2026, 1), bruto: 1900),
    ];
    for (final (mes, bruto) in [
      (const Competencia(2025, 12), null),
      (const Competencia(2026, 1), 1900),
      (const Competencia(2026, 5), 1900),
      (const Competencia(2026, 6), 2000),
      (const Competencia(2027, 1), 2000),
    ]) {
      expect(salarioEm(lista, mes)?.bruto, bruto, reason: mes.iso);
    }
    expect(salarioEm(const [], const Competencia(2026, 1)), isNull);
  });

  test('o ganho por dia soma nos dois, sem perder centavo', () {
    final ganho = GanhoDoMes(
      salario(bruto: 1900.55, liquido: 1700.1, porDia: 10.1),
      23,
    );
    expect(ganho.porDias, 232.3);
    expect(ganho.bruto, 2132.85);
    expect(ganho.liquido, 1932.4);

    final soLiquido = GanhoDoMes(salario(liquido: 1700), 23);
    expect((soLiquido.bruto, soLiquido.liquido), (null, 1700));
    final soPorDia = GanhoDoMes(salario(porDia: 0.1), 3);
    expect((soPorDia.porDias, soPorDia.bruto), (0.3, null));
  });

  test('valor impossível é recusado sem repetir o número', () {
    for (final valor in [0.0, -1850.0, 0.001, double.infinity, 1e9]) {
      for (final tentar in [
        () => salario(bruto: valor),
        () => salario(liquido: valor),
        () => salario(porDia: valor),
      ]) {
        expect(
          tentar,
          throwsA(
            isA<DadoInvalidoException>().having(
              (e) => e.mensagem,
              'mensagem',
              isNot(contains('1850')),
            ),
          ),
          reason: '$valor',
        );
      }
    }
  });
}
