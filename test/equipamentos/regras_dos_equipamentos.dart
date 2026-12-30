import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/exclusao_negada_exception.dart';
import 'package:caderno_fazenda/exceptions/registro_nao_encontrado_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/drone.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/models/trator.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/aplicacao_service.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/services/dose_informada.dart';
import 'package:caderno_fazenda/services/manutencao_service.dart';
import 'package:caderno_fazenda/services/parametros_repository.dart';
import 'package:caderno_fazenda/services/resultado_aplicacao.dart';
import 'package:test/test.dart';

/// Um talhão de 8 hectares, um trator de 600 L e um drone de 40 L.
class CenarioEquipamentos {
  final Repositorios repos;
  final Talhao talhao;
  final Insumo produto;
  final Operacao operacao;
  final Aplicador trator;
  final Aplicador drone;

  CenarioEquipamentos._(
    this.repos,
    this.talhao,
    this.produto,
    this.operacao,
    this.trator,
    this.drone,
  );

  static Future<CenarioEquipamentos> criar(
    Repositorios repos, {
    String sufixo = '',
  }) async {
    final area = await repos.areas.salvar(Area(nome: 'Sede$sufixo'));
    return CenarioEquipamentos._(
      repos,
      await repos.talhoes.salvar(
        Talhao(nome: 'Morro$sufixo', hectares: 8, area: area),
      ),
      await repos.insumos.salvar(
        Insumo(nome: 'Fungicida Azul$sufixo', tipo: 'Fungicida'),
      ),
      await repos.operacoes.salvar(Operacao(descricao: 'Pulverizar$sufixo')),
      await repos.aplicadores.salvar(
        Trator(
          modelo: 'Valtra',
          capacidadeMaximaL: 600,
          capacidadeMaximaKg: 500,
        ),
      ),
      await repos.aplicadores.salvar(
        Drone(modelo: 'T40', capacidadeMaximaL: 40, capacidadeMaximaKg: 40),
      ),
    );
  }

  late final servico = AplicacaoService(
    repos.operacoes,
    repos.aplicadores,
    repos.talhoes,
    repos.insumos,
    repos.aplicacoes,
    parametrosPadraoFazenda(),
  );

  late final manutencao = ManutencaoService(
    repos.areas,
    repos.talhoes,
    repos.insumos,
    repos.aplicadores,
    repos.operacoes,
    repos.aplicacoes,
  );

  ParteDoEquipamento fez(Aplicador quem, double hectares, [double? calda]) =>
      (aplicadorId: quem.id!, hectares: hectares, taxaLitrosPorHa: calda);

  /// Pediram 0,5 e aplicaram 0,6 L/ha, a não ser que a [dose] diga outra.
  Future<ResultadoAplicacao> aplicar(
    List<ParteDoEquipamento> divisao, {
    double dose = 0.5,
    double? aplicada = 0.6,
    String unidade = 'L/ha',
    bool confirmado = false,
  }) => servico.registrar(
    data: DateTime(2026, 11, 10),
    operacaoId: operacao.id!,
    aplicadorId: divisao.firstOrNull?.aplicadorId ?? trator.id!,
    talhaoIds: [talhao.id!],
    doses: [
      DoseInformada(
        insumoId: produto.id!,
        dosePrevista: dose,
        doseRealizada: aplicada,
        unidade: unidade,
      ),
    ],
    taxaLitrosPorHa: divisao.isEmpty ? 200 : null,
    divisao: divisao,
    confirmado: confirmado,
  );

  /// O trator fez 6 ha com 200 L/ha e o drone, 2 ha com 10 L/ha.
  Future<ResultadoAplicacao> tratorEDrone() =>
      aplicar([fez(trator, 6, 200), fez(drone, 2, 10)]);

  /// A aplicação como está guardada: quem, quantos hectares e que calda.
  Future<List<(int?, double, double?)>> guardada(ResultadoAplicacao r) async =>
      [
        for (final e in (await ler(r))!.equipamentos)
          (e.aplicador.id, e.hectares, e.taxaLitrosPorHa),
      ];

  Future<Aplicacao?> ler(ResultadoAplicacao r) =>
      repos.aplicacoes.buscarPorId(r.aplicacao.id!);
}

Matcher _recusa(String trecho) => throwsA(
  isA<DadoInvalidoException>().having(
    (e) => e.frase,
    'frase',
    contains(trecho),
  ),
);

/// As regras de vários equipamentos na mesma aplicação, iguais na memória e no
/// MySQL. No MySQL o relatório soma o banco todo, então lá ele fica de fora.
void regrasDosEquipamentos({
  required Repositorios Function() novos,
  String Function()? sufixo,
}) {
  late CenarioEquipamentos c;

  setUp(() async {
    c = await CenarioEquipamentos.criar(novos(), sufixo: sufixo?.call() ?? '');
  });

  group('guarda', () {
    test('quanto cada um fez, com o primeiro marcado na frente', () async {
      final r = await c.tratorEDrone();
      expect(await c.guardada(r), [(c.trator.id, 6, 200), (c.drone.id, 2, 10)]);
      expect((await c.ler(r))!.aplicador.id, c.trator.id);

      final outra = await c.aplicar([
        c.fez(c.drone, 2, 10),
        c.fez(c.trator, 6, 200),
      ], confirmado: true);
      expect((await c.guardada(outra)).first.$1, c.drone.id);
      expect((await c.ler(outra))!.aplicador.id, c.drone.id);
    });

    test('um equipamento só não tem divisão', () async {
      final r = await c.aplicar([]);
      expect(await c.guardada(r), isEmpty);
      expect((await c.ler(r))!.partes.single.parte, 1);
    });

    test('corrigir a dose não perde a divisão', () async {
      final r = await c.tratorEDrone();
      final app = (await c.ler(r))!;
      await c.manutencao.corrigirAplicacao(
        app.id!,
        data: DateTime(2026, 11, 12),
        observacao: 'corrigida',
        horasAteChuva: null,
        motivoReaplicacao: null,
        caldaTotalL: app.caldaTotalL,
        dosesRealizadas: {c.produto.id!: 0.5},
      );
      expect((await c.ler(r))!.data, DateTime(2026, 11, 12));
      expect((await c.ler(r))!.caldaTotalL, 1220);
      expect(await c.guardada(r), [(c.trator.id, 6, 200), (c.drone.id, 2, 10)]);
    });

    test('excluir a aplicação leva a divisão junto', () async {
      final r = await c.tratorEDrone();
      expect(await c.repos.aplicacoes.remover(r.aplicacao.id!), isTrue);
      expect(await c.ler(r), isNull);
      await c.manutencao.excluirAplicador(c.drone.id!);
    });
  });

  group('o total de calda', () {
    Future<Aplicacao> com({
      double? total,
      double? taxa,
      String? unidade,
    }) async {
      final r = await c.servico.registrar(
        data: DateTime(2026, 11, 10),
        operacaoId: c.operacao.id!,
        aplicadorId: c.trator.id!,
        talhaoIds: [c.talhao.id!],
        doses: [
          DoseInformada(
            insumoId: c.produto.id!,
            dosePrevista: 0.5,
            unidade: unidade ?? 'L/ha',
          ),
        ],
        caldaTotalL: total,
        taxaLitrosPorHa: taxa,
      );
      return (await c.ler(r))!;
    }

    test('fica guardado como foi escrito', () async {
      final app = await com(total: 1000.55);
      expect(app.caldaTotalL, 1000.55);
      expect(descreverCalda(app), '1.000,55 L (125,07 L/ha)');
    });

    test('de quem mandou por hectare, sai da área', () async {
      expect((await com(taxa: 200)).caldaTotalL, 1600);
    });

    test('de vários equipamentos é a soma do que cada um gastou', () async {
      // Escreveram 1,9 ha no lugar de 2: a soma não muda por isso.
      final r = await c.aplicar([
        parteDoEquipamento(c.trator.id!, hectares: 6, litros: 1000),
        parteDoEquipamento(c.drone.id!, hectares: 1.9, litros: 70),
      ]);
      final app = (await c.ler(r))!;
      expect(app.caldaTotalL, 1070);
      expect(descreverCalda(app), '1.070 L, somando todos');
      expect(descreverEquipamentos(app), [
        'Trator Valtra: 6 ha com 1.000 L (166,67 L/ha)',
        'Drone T40: 1,9 ha com 70 L (36,84 L/ha)',
      ]);
    });

    test('produto em quilos não precisa', () async {
      final app = await com(unidade: 'kg/ha');
      expect(app.caldaTotalL, isNull);
      expect(descreverCalda(app), isNull);
    });

    test('produto em quilos que vai na água pode ter', () async {
      expect((await com(total: 600, unidade: 'kg/ha')).caldaTotalL, 600);
    });

    test('produto líquido sem o total não passa', () async {
      await expectLater(com(), _recusa('escreva quantos litros foram'));
    });

    test('o que não serve não passa', () async {
      for (final total in [0.0, -1.0, 0.004, 1e11, double.nan]) {
        await expectLater(com(total: total), _recusa('Total de calda: '));
      }
    });
  });

  group('a conta', () {
    test('a calda e as viagens são as de cada um', () async {
      final r = await c.tratorEDrone();
      expect(r.volumeCaldaL, closeTo(6 * 200 + 2 * 10, 1e-6));
      // 1.200 L no trator de 600 e 20 L no drone de 40.
      expect(r.viagensCalda, 2 + 1);
    });

    test('a dose por mil litros usa a calda de todos', () async {
      // 100 L em cada mil de calda: 122 L nos 1.220.
      final r = await c.aplicar(
        [c.fez(c.trator, 6, 200), c.fez(c.drone, 2, 10)],
        dose: 100,
        aplicada: null,
        unidade: 'L/1000L',
      );
      expect(r.insumos.single.quantidadePrevista, closeTo(122, 1e-6));
    });

    test('produto sólido não precisa de calda', () async {
      final r = await c.aplicar(
        [c.fez(c.trator, 6), c.fez(c.drone, 2)],
        dose: 100,
        aplicada: null,
        unidade: 'kg/ha',
      );
      expect(r.volumeCaldaL, isNull);
      expect(r.massaProdutosKg, closeTo(800, 1e-6));
      // 600 kg no trator de 500 e 200 kg no drone de 40.
      expect(r.viagensSolidos, 2 + 5);
      expect(await c.guardada(r), [
        (c.trator.id, 6, null),
        (c.drone.id, 2, null),
      ]);
    });

    test('sem a capacidade de um deles, não diz as viagens', () async {
      final velho = await c.repos.aplicadores.salvar(Trator(modelo: 'Velho'));
      final r = await c.aplicar([
        c.fez(c.trator, 6, 200),
        c.fez(velho, 2, 200),
      ]);
      expect(r.viagensCalda, isNull);
      expect(r.volumeCaldaL, closeTo(1600, 1e-6));
    });
  });

  group('não aceita', () {
    test('hectares que não somam a área dos talhões', () async {
      await expectLater(
        c.aplicar([c.fez(c.trator, 5, 200), c.fez(c.drone, 2, 10)]),
        _recusa('somam 7 ha, e os talhões marcados têm 8 ha'),
      );
      await expectLater(
        c.aplicar([c.fez(c.trator, 6, 200), c.fez(c.drone, 6, 10)]),
        _recusa('somam 12 ha'),
      );
      // Arredondar uma casa não é erro.
      await c.aplicar([c.fez(c.trator, 6, 200), c.fez(c.drone, 1.9, 10)]);
    });

    test('zero, menos que zero e o que não cabe', () async {
      for (final hectares in [0.0, -2.0, double.nan, double.infinity, 1e12]) {
        await expectLater(
          c.aplicar([c.fez(c.trator, hectares, 200), c.fez(c.drone, 2, 10)]),
          _recusa('Hectares de Trator Valtra'),
        );
      }
      await expectLater(
        c.aplicar([c.fez(c.trator, 6, 200), c.fez(c.drone, 2, 0)]),
        _recusa('Calda de Drone T40: deve ser maior que zero'),
      );
    });

    test('produto líquido sem a calda de algum', () async {
      await expectLater(
        c.aplicar([c.fez(c.trator, 6, 200), c.fez(c.drone, 2)]),
        _recusa('cada equipamento usou'),
      );
    });

    test('o mesmo equipamento duas vezes, ou um que não existe', () async {
      await expectLater(
        c.aplicar([c.fez(c.trator, 6, 200), c.fez(c.trator, 2, 200)]),
        _recusa('Trator Valtra repetido'),
      );
      await expectLater(
        c.aplicar([
          c.fez(c.trator, 6, 200),
          (aplicadorId: 987654, hectares: 2, taxaLitrosPorHa: 10),
        ]),
        throwsA(isA<RegistroNaoEncontradoException>()),
      );
    });
  });

  test('calda com um zero a mais pede para conferir', () async {
    Future<Object?> com({required bool confirmado}) => c.aplicar([
      c.fez(c.trator, 6, 200),
      c.fez(c.drone, 2, 1010),
    ], confirmado: confirmado);
    await expectLater(
      com(confirmado: false),
      throwsA(isA<ValorForaDoComumException>()),
    );
    await com(confirmado: true);
  });

  test('o segundo equipamento também não pode ser excluído', () async {
    await c.tratorEDrone();
    await expectLater(
      c.manutencao.excluirAplicador(c.drone.id!),
      throwsA(isA<ExclusaoNegadaException>()),
    );
  });
}

/// Sem o ruído do ponto flutuante.
double _limpo(double valor) => double.parse(valor.toStringAsFixed(6));

/// O relatório de Desperdício com a parte de cada equipamento.
void relatorioDosEquipamentos(Repositorios Function() novos) {
  late CenarioEquipamentos c;

  setUp(() async => c = await CenarioEquipamentos.criar(novos()));

  Future<Map<String, (int, double, double)>> porEquipamento() async {
    final r = await ConsultaFazendaService(
      c.repos,
      parametrosPadraoFazenda,
    ).consultarDesperdicioDetalhado();
    return {
      for (final e in r.porEquipamento)
        e.tipo: (
          e.aplicacoes,
          _limpo(e.desperdicadoLitros),
          _limpo(e.previstoLitros),
        ),
    };
  }

  test('cada equipamento responde só pela área que fez', () async {
    await c.tratorEDrone();
    // Sobrou 0,1 L em cada um dos 8 hectares.
    expect(await porEquipamento(), {
      'trator': (1, 0.6, 3),
      'drone': (1, 0.2, 1),
    });

    // A área corrigida depois muda o total, e a parte de cada um continua.
    c.talhao.hectares = 16;
    await c.repos.talhoes.salvar(c.talhao);
    expect(await porEquipamento(), {
      'trator': (1, 1.2, 6),
      'drone': (1, 0.4, 2),
    });
  });

  test('dois tratores na mesma aplicação contam uma vez', () async {
    final outro = await c.repos.aplicadores.salvar(Trator(modelo: 'Massey'));
    await c.aplicar([c.fez(c.trator, 5, 200), c.fez(outro, 3, 200)]);
    expect(await porEquipamento(), {'trator': (1, 0.8, 4)});
  });
}
