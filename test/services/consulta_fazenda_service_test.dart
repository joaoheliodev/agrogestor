import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/memoria/repositorios_memoria.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/aplicacao_service.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/services/dose_informada.dart';
import 'package:caderno_fazenda/services/manutencao_service.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/talhao_service.dart';
import 'package:test/test.dart';

class _AreaFalhaAoSalvar extends AreaRepositoryMemoria {
  bool falharAoSalvar = false;
  @override
  Future<Area> salvar(Area entidade) async {
    if (falharAoSalvar) {
      throw PersistenciaException('salvar área', causa: 'erro simulado');
    }
    return super.salvar(entidade);
  }
}

class _TalhaoFalhaAoSalvar extends TalhaoRepositoryMemoria {
  bool falharAoSalvar = false;
  @override
  Future<Talhao> salvar(Talhao entidade) async {
    if (falharAoSalvar) {
      throw PersistenciaException('salvar talhão', causa: 'erro simulado');
    }
    return super.salvar(entidade);
  }
}

class _InsumoFalhaAoSalvar extends InsumoRepositoryMemoria {
  bool falharAoSalvar = false;
  @override
  Future<Insumo> salvar(Insumo entidade) async {
    if (falharAoSalvar) {
      throw PersistenciaException('salvar insumo', causa: 'erro simulado');
    }
    return super.salvar(entidade);
  }
}

class _AplicadorFalhaAoSalvar extends AplicadorRepositoryMemoria {
  bool falharAoSalvar = false;
  @override
  Future<Aplicador> salvar(Aplicador entidade) async {
    if (falharAoSalvar) {
      throw PersistenciaException('salvar aplicador', causa: 'erro simulado');
    }
    return super.salvar(entidade);
  }
}

class _OperacaoFalhaAoSalvar extends OperacaoRepositoryMemoria {
  bool falharAoSalvar = false;
  @override
  Future<Operacao> salvar(Operacao entidade) async {
    if (falharAoSalvar) {
      throw PersistenciaException('salvar operação', causa: 'erro simulado');
    }
    return super.salvar(entidade);
  }
}

class _AplicacaoFalhaAoSalvar extends AplicacaoRepositoryMemoria {
  bool falharAoSalvar = false;
  @override
  Future<Aplicacao> salvar(Aplicacao entidade) async {
    if (falharAoSalvar) {
      throw PersistenciaException('salvar aplicação', causa: 'erro simulado');
    }
    return super.salvar(entidade);
  }
}

void main() {
  group('ConsultaFazendaService', () {
    late Repositorios repos;
    late DadosExemplo ex;
    late AplicacaoService appService;
    late ConsultaFazendaService consultas;

    setUp(() async {
      repos = Repositorios.memoria();
      ex = await garantirDadosExemplo(repos);
      final params = ParametrosOperacionais(toleranciaSobredosePercentual: 10);
      appService = AplicacaoService(
        repos.operacoes,
        repos.aplicadores,
        repos.talhoes,
        repos.insumos,
        repos.aplicacoes,
        params,
      );
      consultas = ConsultaFazendaService(repos, () => params);
    });

    test(
      'rateia consumo entre varios talhoes sem duplicar e filtra por safra',
      () async {
        // Safra 2026/2027 (novembro/2026) nos dois talhoes (2.8 + 3.8 = 6.6 ha)
        await appService.registrar(
          data: DateTime(2026, 11, 7),
          operacaoId: ex.operacao.id!,
          aplicadorId: ex.drone.id!,
          talhaoIds: [ex.chico1.id!, ex.chico2.id!],
          doses: [
            DoseInformada(
              insumoId: ex.orkestra.id!,
              dosePrevista: 300,
              doseRealizada: 350,
              unidade: 'mL/ha',
            ),
            DoseInformada(
              insumoId: ex.boro.id!,
              dosePrevista: 500,
              doseRealizada: 500,
              unidade: 'g/ha',
            ),
          ],
          taxaLitrosPorHa: 10,
          horasAteChuva: 2.5,
        );

        // Safra 2025/2026 (maio/2026) apenas em Chico1
        await appService.registrar(
          data: DateTime(2026, 5, 10),
          operacaoId: ex.operacao.id!,
          aplicadorId: ex.drone.id!,
          talhaoIds: [ex.chico1.id!],
          doses: [
            DoseInformada(
              insumoId: ex.orkestra.id!,
              dosePrevista: 200,
              doseRealizada: 200,
              unidade: 'mL/ha',
            ),
          ],
          taxaLitrosPorHa: 10,
        );

        final safras = await consultas.listarSafras();
        expect(safras, ['2026/2027', '2025/2026']);

        final consumo2627 = await consultas.consultarConsumoPorTalhaoESafra(
          safra: '2026/2027',
        );
        expect(consumo2627, hasLength(2));
        final c1 = consumo2627.firstWhere((c) => c.talhao.nome == 'Chico1');
        final c2 = consumo2627.firstWhere((c) => c.talhao.nome == 'Chico2');

        expect(c1.totalAplicadoLitros, closeTo(2.8 * 0.35, 1e-9));
        expect(c2.totalAplicadoLitros, closeTo(3.8 * 0.35, 1e-9));
        expect(
          c1.totalAplicadoLitros + c2.totalAplicadoLitros,
          closeTo(6.6 * 0.35, 1e-9),
        );
        expect(c1.mediaLitrosPorHa, closeTo(0.35, 1e-9));
        expect(c1.totalAplicadoKg, closeTo(2.8 * 0.5, 1e-9));

        final apenasChico2 = await consultas.consultarConsumoPorTalhaoESafra(
          safra: '2026/2027',
          talhaoId: ex.chico2.id!,
        );
        expect(apenasChico2, hasLength(1));
        expect(apenasChico2.single.talhao.nome, 'Chico2');
      },
    );

    test('controla entradas no galpao, estoque baixo e falta repor', () async {
      await appService.registrar(
        data: DateTime(2026, 11, 7),
        operacaoId: ex.operacao.id!,
        aplicadorId: ex.drone.id!,
        talhaoIds: [ex.chico1.id!, ex.chico2.id!],
        doses: [
          DoseInformada(
            insumoId: ex.orkestra.id!,
            dosePrevista: 300,
            doseRealizada: 350, // 6.6 * 0.35 = 2.31 L consumidos
            unidade: 'mL/ha',
          ),
        ],
        taxaLitrosPorHa: 10,
      );

      // Pendente sem dose realizada: 2.8 * 0.7 = 1.96 L reservados
      await appService.registrar(
        data: DateTime(2026, 11, 8),
        operacaoId: ex.operacao.id!,
        aplicadorId: ex.drone.id!,
        talhaoIds: [ex.chico1.id!],
        doses: [
          DoseInformada(
            insumoId: ex.orkestra.id!,
            dosePrevista: 700,
            unidade: 'mL/ha',
          ),
        ],
        taxaLitrosPorHa: 10,
      );

      await consultas.registrarEntradaGalpao(
        insumoId: ex.orkestra.id!,
        quantidade: 5000,
        unidade: 'mL',
      );

      var estoque = await consultas.consultarEstoque();
      var orkestra = estoque.itens.firstWhere(
        (i) => i.insumo.id == ex.orkestra.id,
      );
      expect(orkestra.entradasFisicas, closeTo(5.0, 1e-9));
      expect(orkestra.consumoAplicado, closeTo(2.31, 1e-9));
      expect(orkestra.reservadoPendente, closeTo(1.96, 1e-9));
      expect(orkestra.saldoAtual, closeTo(2.69, 1e-9));
      expect(orkestra.saldoAposReservado, closeTo(0.73, 1e-9));
      expect(orkestra.situacao, SituacaoEstoque.estoqueBaixo);

      // Nova reserva excede o saldo e aciona faltaRepor
      await appService.registrar(
        data: DateTime(2026, 11, 9),
        operacaoId: ex.operacao.id!,
        aplicadorId: ex.drone.id!,
        talhaoIds: [ex.chico1.id!],
        doses: [
          DoseInformada(
            insumoId: ex.orkestra.id!,
            dosePrevista: 1000, // +2.8 L -> falta 2.07 L
            unidade: 'mL/ha',
          ),
        ],
        taxaLitrosPorHa: 10,
      );

      estoque = await consultas.consultarEstoque();
      orkestra = estoque.itens.firstWhere((i) => i.insumo.id == ex.orkestra.id);
      expect(orkestra.saldoAposReservado, closeTo(-2.07, 1e-9));
      expect(orkestra.situacao, SituacaoEstoque.faltaRepor);
      expect(orkestra.sugestaoReposicao, closeTo(2.07 * 0.95, 1e-9));

      await expectLater(
        consultas.registrarEntradaGalpao(
          insumoId: ex.orkestra.id!,
          quantidade: 2,
          unidade: 'galão',
        ),
        throwsA(isA<DadoInvalidoException>()),
      );
      // Os números que o banco não guarda: 0,1 mL e um bilhão de litros.
      for (final (quantidade, unidade) in [(0.1, 'mL'), (1e9, 'L')]) {
        await expectLater(
          consultas.registrarEntradaGalpao(
            insumoId: ex.orkestra.id!,
            quantidade: quantidade,
            unidade: unidade,
          ),
          throwsA(isA<DadoInvalidoException>()),
        );
      }
    });

    test('o estoque se compara com os últimos 12 meses', () async {
      final hoje = DateTime.now();
      Future<ItemEstoqueInsumo> orkestra(DateTime agora) async =>
          (await consultas.consultarEstoque(agora: agora)).itens
              .firstWhere((i) => i.insumo.id == ex.orkestra.id);

      await consultas.registrarEntradaGalpao(
        insumoId: ex.orkestra.id!,
        quantidade: 10,
        unidade: 'L',
      );
      // 2,8 ha x 3 L/ha = 8,4 L; sobra 1,6 L.
      await appService.registrar(
        data: hoje,
        operacaoId: ex.operacao.id!,
        aplicadorId: ex.drone.id!,
        talhaoIds: [ex.chico1.id!],
        doses: [
          DoseInformada(
            insumoId: ex.orkestra.id!,
            dosePrevista: 3,
            doseRealizada: 3,
            unidade: 'L/ha',
          ),
        ],
        taxaLitrosPorHa: 10,
      );
      expect((await orkestra(hoje)).saldoAtual, closeTo(1.6, 1e-9));
      expect((await orkestra(hoje)).situacao, SituacaoEstoque.estoqueBaixo);

      // Um ano e meio sem mexer: o que sobrou não é pouco para quem não usa.
      expect(
        (await orkestra(DateTime(hoje.year + 1, hoje.month + 6, hoje.day)))
            .situacao,
        SituacaoEstoque.disponivel,
      );

      // Mais uma aplicação gasta além do que tinha: falta, enquanto usarem.
      await appService.registrar(
        data: hoje.subtract(const Duration(days: 1)),
        operacaoId: ex.operacao.id!,
        aplicadorId: ex.drone.id!,
        talhaoIds: [ex.chico1.id!],
        doses: [
          DoseInformada(
            insumoId: ex.orkestra.id!,
            dosePrevista: 1,
            doseRealizada: 1,
            unidade: 'L/ha',
          ),
        ],
        taxaLitrosPorHa: 10,
      );
      expect((await orkestra(hoje)).situacao, SituacaoEstoque.faltaRepor);
      final depois = await orkestra(
        DateTime(hoje.year + 2, hoje.month, hoje.day + 2),
      );
      expect(depois.situacao, SituacaoEstoque.semUso);
      expect(depois.sugestaoReposicao, 0);
    });

    test(
      'detalha desperdicio por insumo, talhao, equipamento e imprevisto',
      () async {
        await appService.registrar(
          data: DateTime(2026, 11, 7),
          operacaoId: ex.operacao.id!,
          aplicadorId: ex.drone.id!,
          talhaoIds: [ex.chico1.id!, ex.chico2.id!],
          doses: [
            DoseInformada(
              insumoId: ex.orkestra.id!,
              dosePrevista: 300,
              doseRealizada: 350, // excesso 0.05 * 6.6 = 0.33 L (critico > 10%)
              unidade: 'mL/ha',
            ),
          ],
          taxaLitrosPorHa: 10,
          horasAteChuva: 2.0,
        );

        final relatorio = await consultas.consultarDesperdicioDetalhado(
          safra: '2026/2027',
        );
        expect(
          relatorio.totaisGerais['L/ha']!.volumeDesperdicado,
          closeTo(0.33, 1e-9),
        );
        expect(relatorio.porInsumo.single.ocorrenciasCriticas, 1);
        expect(relatorio.porTalhao, hasLength(2));
        expect(relatorio.porEquipamento.single.tipo, 'drone');
        expect(relatorio.reaplicacoesPorImprevisto[MotivoReaplicacao.chuva], 1);
      },
    );

    test(
      'ordena historico do mais recente ao mais antigo e valida periodo',
      () async {
        await appService.registrar(
          data: DateTime(2026, 11, 5),
          operacaoId: ex.operacao.id!,
          aplicadorId: ex.drone.id!,
          talhaoIds: [ex.chico1.id!],
          doses: [
            DoseInformada(
              insumoId: ex.orkestra.id!,
              dosePrevista: 300,
              doseRealizada: 300,
              unidade: 'mL/ha',
            ),
          ],
          taxaLitrosPorHa: 10,
        );
        await appService.registrar(
          data: DateTime(2026, 11, 8),
          operacaoId: ex.operacao.id!,
          aplicadorId: ex.drone.id!,
          talhaoIds: [ex.chico2.id!],
          doses: [
            DoseInformada(
              insumoId: ex.orkestra.id!,
              dosePrevista: 300,
              doseRealizada: 360,
              unidade: 'mL/ha',
            ),
          ],
          taxaLitrosPorHa: 10,
          horasAteChuva: 1.5,
        );
        await consultas.registrarEntradaGalpao(
          insumoId: ex.orkestra.id!,
          quantidade: 10,
          unidade: 'L',
        );

        final historico = await consultas.consultarHistorico();
        expect(historico.aplicacoes, hasLength(2));
        expect(
          historico.aplicacoes.first.aplicacao.data,
          DateTime(2026, 11, 8),
        );
        expect(historico.auditoria, isNotEmpty);

        final alertas = await consultas.consultarHistorico(apenasAlertas: true);
        expect(alertas.aplicacoes, hasLength(1));
        expect(alertas.aplicacoes.single.precisaReaplicar, isTrue);
        expect(alertas.aplicacoes.single.temSobredose, isTrue);

        await expectLater(
          consultas.consultarHistorico(
            de: DateTime(2026, 11, 10),
            ate: DateTime(2026, 11, 1),
          ),
          throwsA(isA<DadoInvalidoException>()),
        );
      },
    );
  });

  group('atomicidade em falhas de persistencia e unicidade de operacao', () {
    test(
      'reverte alteracoes em memoria quando salvar lanca PersistenciaException',
      () async {
        final areas = _AreaFalhaAoSalvar();
        final talhoes = _TalhaoFalhaAoSalvar();
        final insumos = _InsumoFalhaAoSalvar();
        final aplicadores = _AplicadorFalhaAoSalvar();
        final operacoes = _OperacaoFalhaAoSalvar();
        final aplicacoes = _AplicacaoFalhaAoSalvar();

        final repos = Repositorios(
          origem: 'teste falha ao salvar',
          persistente: false,
          areas: areas,
          talhoes: talhoes,
          insumos: insumos,
          aplicadores: aplicadores,
          operacoes: operacoes,
          aplicacoes: aplicacoes,
        );
        final ex = await garantirDadosExemplo(repos);
        final params = ParametrosOperacionais(
          toleranciaSobredosePercentual: 10,
        );
        final app =
            await AplicacaoService(
              operacoes,
              aplicadores,
              talhoes,
              insumos,
              aplicacoes,
              params,
            ).registrar(
              data: DateTime(2026, 11, 7),
              operacaoId: ex.operacao.id!,
              aplicadorId: ex.drone.id!,
              talhaoIds: [ex.chico1.id!],
              doses: [
                DoseInformada(
                  insumoId: ex.orkestra.id!,
                  dosePrevista: 300,
                  unidade: 'mL/ha',
                ),
              ],
              taxaLitrosPorHa: 10,
            );

        final manutencao = ManutencaoService(
          areas,
          talhoes,
          insumos,
          aplicadores,
          operacoes,
          aplicacoes,
        );
        final talhaoService = TalhaoService(areas, talhoes);

        areas.falharAoSalvar = true;
        await expectLater(
          manutencao.corrigirArea(ex.sede.id!, nome: 'Outro Nome'),
          throwsA(isA<PersistenciaException>()),
        );
        expect(ex.sede.nome, 'Sede');

        talhoes.falharAoSalvar = true;
        await expectLater(
          talhaoService.corrigir(ex.chico1.id!, nome: 'Novo', hectares: 9.9),
          throwsA(isA<PersistenciaException>()),
        );
        expect(ex.chico1.nome, 'Chico1');
        expect(ex.chico1.hectares, 2.8);

        insumos.falharAoSalvar = true;
        await expectLater(
          manutencao.corrigirInsumo(
            ex.orkestra.id!,
            nome: 'Outro',
            tipo: 'Outro',
          ),
          throwsA(isA<PersistenciaException>()),
        );
        expect(ex.orkestra.nome, 'Orkestra SC');

        aplicadores.falharAoSalvar = true;
        await expectLater(
          manutencao.corrigirAplicador(ex.drone.id!, modelo: 'Outro'),
          throwsA(isA<PersistenciaException>()),
        );
        expect(ex.drone.modelo, 'DJI');

        operacoes.falharAoSalvar = true;
        await expectLater(
          manutencao.corrigirOperacao(ex.operacao.id!, descricao: 'Adubacao'),
          throwsA(isA<PersistenciaException>()),
        );
        expect(ex.operacao.descricao, 'Pulverização');

        aplicacoes.falharAoSalvar = true;
        await expectLater(
          manutencao.corrigirAplicacao(
            app.aplicacao.id!,
            data: DateTime(2026, 11, 8),
            observacao: 'Editada',
            horasAteChuva: 1.5,
            motivoReaplicacao: MotivoReaplicacao.chuva,
            caldaTotalL: 99,
            dosesRealizadas: {ex.orkestra.id!: 320},
            confirmado: true,
          ),
          throwsA(isA<PersistenciaException>()),
        );
        expect(app.aplicacao.data, DateTime(2026, 11, 7));
        expect(app.aplicacao.observacao, isNull);
        expect(app.aplicacao.horasAteChuva, isNull);
        expect(app.aplicacao.motivoReaplicacao, isNull);
        expect(app.aplicacao.caldaTotalL, isNot(99));
        expect(app.aplicacao.insumos.single.doseRealizada, isNull);
      },
    );

    test('OperacaoRepositoryMemoria rejeita descricao duplicada', () async {
      final repo = OperacaoRepositoryMemoria();
      await repo.salvar(Operacao(descricao: 'Pulverização'));
      expect(
        () => repo.salvar(Operacao(descricao: '  pulverização  ')),
        throwsA(isA<PersistenciaException>()),
      );
    });
  });
}
