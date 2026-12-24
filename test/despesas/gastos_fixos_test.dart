import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/fixos_service.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:test/test.dart';

void main() {
  final hoje = DateTime(2026, 12, 15);
  const out = Competencia(2026, 10);
  const nov = Competencia(2026, 11);
  const dez = Competencia(2026, 12);
  late DespesasService gastos;
  late FixosService fixos;

  setUp(() async {
    gastos = DespesasService(DespesasRepositoryMemoria(), agora: () => hoje);
    fixos = FixosService(gastos.gravador);
    await gastos.cadastrarConta(nome: 'Aluguel', tipo: TipoConta.fixa);
    await gastos.cadastrarConta(nome: 'Energia', tipo: TipoConta.fixa);
  });

  Future<GastosFixos> ver() async => GastosFixos(await gastos.carregar(), hoje);

  Future<void> lancar(String conta, Competencia mes, double valor) =>
      gastos.lancarGasto(
        NovoGasto(
          conta: conta,
          descricao: '',
          valor: valor,
          data: DateTime(mes.ano, mes.mes, 5),
        ),
        por: 'Ana',
        confirmado: true,
      );

  Future<void> aluguelDeMil({Competencia aPartirDe = out, int? dia = 10}) =>
      fixos.definir(
        conta: 'aluguel',
        valor: 1000,
        aPartirDe: aPartirDe,
        diaVencimento: dia,
        por: 'Ana',
      );

  test('fixo sem valor combinado aparece para a pessoa definir', () async {
    expect((await ver()).semValor.map((c) => c.nome), ['Aluguel', 'Energia']);
    await lancar('Aluguel', out, 900);
    await lancar('Aluguel', nov, 950);
    expect(GastosFixos.ultimoValor(await gastos.carregar(), 'ALUGUEL'), 950);
    await aluguelDeMil();
    expect((await ver()).semValor.map((c) => c.nome), ['Energia']);
  });

  test('cada mês é comparado com o combinado', () async {
    await aluguelDeMil();
    await lancar('Aluguel', out, 1000);
    await lancar('Aluguel', nov, 1200);
    final f = await ver();
    expect(f.doMes(const Competencia(2026, 9)), isEmpty);
    expect(f.doMes(out).single.estado, EstadoFixo.certo);
    final novembro = f.doMes(nov).single;
    expect(novembro.estado, EstadoFixo.diferente);
    expect(
      novembro.frase,
      'Aluguel de novembro de 2026 veio R\$ 1.200,00. O normal é '
      'R\$ 1.000,00: R\$ 200,00 a mais.',
    );
    // Hoje é 15 e vencia dia 10.
    final dezembro = f.doMes(dez).single;
    expect(dezembro.estado, EstadoFixo.faltou);
    expect(dezembro.frase, startsWith('Aluguel venceu dia 10 e ainda não'));
    expect(f.alertas.map((a) => a.mes), [dez, nov]);
  });

  test('antes do vencimento não avisa que faltou', () async {
    await aluguelDeMil(aPartirDe: dez, dia: 20);
    final f = (await ver()).doMes(dez).single;
    expect(f.estado, EstadoFixo.esperado);
    expect(f.alerta, isFalse);
    expect(f.frase, 'Aluguel vence dia 20 e ainda não foi lançado.');
    await aluguelDeMil(aPartirDe: dez, dia: null);
    expect((await ver()).doMes(dez).single.estado, EstadoFixo.esperado);
  });

  test('lançado duas vezes no mês avisa pela soma', () async {
    await aluguelDeMil();
    await lancar('Aluguel', out, 1000);
    await lancar('Aluguel', out, 1000);
    final f = (await ver()).doMes(out).single;
    expect(f.frase, contains('foi lançado 2 vezes e somou R\$ 2.000,00'));
  });

  test('dentro da variação combinada não avisa', () async {
    await fixos.definir(
      conta: 'Energia',
      valor: 800,
      variacao: 100,
      aPartirDe: out,
      por: 'Ana',
    );
    await lancar('Energia', out, 899.9);
    await lancar('Energia', nov, 900.1);
    final f = await ver();
    expect(f.doMes(out).single.estado, EstadoFixo.certo);
    expect(f.doMes(nov).single.estado, EstadoFixo.diferente);
  });

  test('mudou de vez: vale daquele mês em diante, o passado fica', () async {
    await aluguelDeMil();
    await lancar('Aluguel', out, 1000);
    await lancar('Aluguel', nov, 1200);
    await lancar('Aluguel', dez, 1200);
    await fixos.mudouDeVez(conta: 'Aluguel', mes: nov, por: 'Ana');
    final f = await ver();
    expect(f.alertas, isEmpty);
    expect(f.valorEm('Aluguel', out)!.valor, 1000);
    expect(f.valorEm('Aluguel', dez)!.valor, 1200);
    expect(f.valorEm('Aluguel', dez)!.diaVencimento, 10);
  });

  test(
    'foi só neste mês: explica, e volta a avisar se o valor mudar',
    () async {
      await aluguelDeMil();
      await lancar('Aluguel', out, 1000);
      await lancar('Aluguel', nov, 1200);
      await lancar('Aluguel', dez, 1000);
      await fixos.foiSoNesteMes(
        conta: 'Aluguel',
        mes: nov,
        explicacao: 'multa por atraso',
        por: 'Bia',
      );
      final f = await ver();
      expect(f.alertas, isEmpty);
      expect(f.doMes(nov).single.explicacao!.texto, 'multa por atraso');
      expect(f.doMes(nov).single.explicacao!.por, 'Bia');
      await lancar('Aluguel', nov, 50);
      expect((await ver()).alertas.single.mes, nov);
      // Explicar de novo troca a explicação, não repete.
      await fixos.foiSoNesteMes(
        conta: 'Aluguel',
        mes: nov,
        explicacao: 'multa e taxa',
        por: 'Bia',
      );
      expect((await gastos.carregar()).explicacoesFixos, hasLength(1));
    },
  );

  test('a tela velha não decide sobre um valor que já mudou', () async {
    await aluguelDeMil();
    await lancar('Aluguel', nov, 1200);
    final veio1200 = retratoDoFixo((await ver()).doMes(nov).single);
    final combinado = retratoDoCombinado(await gastos.carregar(), 'Aluguel');
    // No meio, alguém lança mais 50 e outro muda o combinado.
    await lancar('Aluguel', nov, 50);
    await fixos.definir(
      conta: 'Aluguel',
      valor: 1100,
      aPartirDe: dez,
      por: 'Bia',
      visto: combinado,
    );

    for (final naTelaVelha in [
      () => fixos.mudouDeVez(
        conta: 'Aluguel',
        mes: nov,
        por: 'Ana',
        visto: veio1200,
      ),
      () => fixos.foiSoNesteMes(
        conta: 'Aluguel',
        mes: nov,
        explicacao: 'multa',
        por: 'Ana',
        visto: veio1200,
      ),
      () => fixos.encerrar(
        conta: 'Aluguel',
        aPartirDe: nov,
        por: 'Ana',
        visto: veio1200,
      ),
      () => fixos.definir(
        conta: 'Aluguel',
        valor: 1000,
        aPartirDe: dez,
        diaVencimento: 5,
        por: 'Ana',
        visto: combinado,
      ),
    ]) {
      await expectLater(
        naTelaVelha(),
        throwsA(
          isA<DadoInvalidoException>().having(
            (e) => e.frase,
            'frase',
            contains('mudou depois que você abriu a tela'),
          ),
        ),
      );
    }
    final f = await ver();
    expect(f.valorEm('Aluguel', dez)!.valor, 1100);
    expect(f.doMes(nov).single.alerta, isTrue);
    await fixos.mudouDeVez(
      conta: 'Aluguel',
      mes: nov,
      por: 'Ana',
      visto: retratoDoFixo(f.doMes(nov).single),
    );
    expect((await ver()).valorEm('Aluguel', nov)!.valor, 1250);
  });

  test('mês sem lançamento também se explica, ou o fixo acaba', () async {
    await aluguelDeMil();
    await lancar('Aluguel', out, 1000);
    await expectLater(
      fixos.mudouDeVez(conta: 'Aluguel', mes: nov, por: 'Ana'),
      throwsA(isA<DadoInvalidoException>()),
    );
    await fixos.foiSoNesteMes(
      conta: 'Aluguel',
      mes: nov,
      explicacao: 'carência',
      por: 'Ana',
    );
    expect((await ver()).alertas.map((a) => a.mes), [dez]);
    await fixos.encerrar(conta: 'Aluguel', aPartirDe: dez, por: 'Ana');
    final f = await ver();
    expect(f.alertas, isEmpty);
    expect(f.doMes(dez), isEmpty);
    expect(f.doMes(out).single.estado, EstadoFixo.certo);
    expect(
      (await gastos.carregar()).conta('Aluguel')!.tipo,
      TipoConta.variavel,
    );
    // Fora do cadastro de fixos, não pede valor combinado.
    expect(f.semValor.map((c) => c.nome), ['Energia']);
  });

  test('tipo fora de uso não avisa', () async {
    await aluguelDeMil();
    await gastos.alternarEmUsoConta(nome: 'Aluguel', emUso: false);
    expect((await ver()).alertas, isEmpty);
  });

  test('recusa valor, dia e variação sem sentido', () async {
    Future<void> definir({double valor = 100, int? dia, double varia = 0}) =>
        fixos.definir(
          conta: 'Aluguel',
          valor: valor,
          aPartirDe: dez,
          diaVencimento: dia,
          variacao: varia,
          por: 'Ana',
        );
    for (final tentativa in [
      () => definir(valor: 0),
      () => definir(dia: 32),
      () => definir(varia: -1),
      () => definir(varia: 100),
    ]) {
      await expectLater(tentativa(), throwsA(isA<DadoInvalidoException>()));
    }
    expect((await gastos.carregar()).valoresFixos, isEmpty);
  });

  test('avisos olham só o último ano', () async {
    await aluguelDeMil(aPartirDe: const Competencia(2020, 1));
    // Doze meses para trás e o de agora.
    expect((await ver()).alertas, hasLength(13));
  });
}
