import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/folha/salarios.dart';
import 'package:test/test.dart';

/// Onde ficam os salários, igual na memória e no MySQL. Pessoas e valores
/// inventados; cada teste usa números de pessoa a partir de [primeiroId].
void regrasDosSalarios({
  required Future<SalariosRepository> Function() abrir,
  int Function()? primeiroId,
}) {
  late SalariosRepository salarios;
  late int id;
  final quando = DateTime(2026, 7, 20, 15, 30);

  Salario salario(
    Competencia desde, {
    int? pessoa,
    double? bruto,
    double? liquido,
    double? porDia,
  }) => Salario(
    pessoaId: pessoa ?? id,
    nome: 'Fulano Teste',
    desde: desde,
    bruto: bruto,
    liquido: liquido,
    ganhoPorDia: porDia,
    por: 'Dona Teste',
    em: quando,
  );

  setUp(() async {
    salarios = await abrir();
    id = primeiroId?.call() ?? 1;
  });

  test('guarda do mais novo para o mais antigo, e só os da pessoa', () async {
    const jan = Competencia(2026, 1);
    const jun = Competencia(2026, 6);
    await salarios.salvar(
      salario(jan, bruto: 1900.55, liquido: 1700.1, porDia: 10.5),
    );
    await salarios.salvar(salario(jun, liquido: 1800));
    await salarios.salvar(salario(jan, pessoa: id + 1, bruto: 5000));

    final lidos = await salarios.daPessoa(id);
    expect(
      [for (final s in lidos) (s.desde.iso, s.bruto, s.liquido, s.ganhoPorDia)],
      [('2026-06', null, 1800, null), ('2026-01', 1900.55, 1700.1, 10.5)],
    );
    expect(
      (lidos.last.nome, lidos.last.por, lidos.last.em),
      ('Fulano Teste', 'Dona Teste', quando),
    );
    expect(await salarios.daPessoa(id + 2), isEmpty);
  });

  test('o do mesmo mês é trocado, e tirar só tira aquele', () async {
    const jan = Competencia(2026, 1);
    const fev = Competencia(2026, 2);
    await salarios.salvar(salario(jan, bruto: 1900, porDia: 10));
    await salarios.salvar(salario(fev, bruto: 2000));
    await salarios.salvar(salario(jan, bruto: 1950));
    var lidos = await salarios.daPessoa(id);
    expect(
      [for (final s in lidos) (s.bruto, s.ganhoPorDia)],
      [(2000, null), (1950, null)],
    );

    await salarios.remover(id, fev);
    await salarios.remover(id, fev);
    lidos = await salarios.daPessoa(id);
    expect(lidos.single.desde, jan);
  });
}
