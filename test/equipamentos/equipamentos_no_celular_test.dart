import 'dart:convert';

import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/trator.dart';
import 'package:test/test.dart';

import '../campo/ajuda_campo.dart';

/// Aprovar pelo celular do administrador dizendo quanto cada equipamento fez.
void main() {
  late AmbienteCampo a;
  late String sessao;
  late int drone, trator;

  setUp(() async {
    a = await AmbienteCampo.criar();
    drone = a.dados.drone.id!;
    trator = (await a.repos.aplicadores.salvar(Trator(modelo: 'Valtra'))).id!;
    // 1,5 L no Chico1, que tem 2,8 ha.
    await a.aprovacao.receber(a.lancamento());
    sessao = await a.auth.entrar(a.admin.id!, 'senha-forte');
  });

  Future<RespostaCampo> aprovar(
    Object? divisao, {
    List<int>? equipamentos,
    int? operacaoId,
    Map<String, Object> mais = const {},
  }) => a.servidor.responder(
    PedidoCampo(
      'POST',
      '/api/admin/lancamentos/1/aprovar',
      sessao: sessao,
      corpo: jsonEncode({
        'correcao': {
          'aplicadorIds': equipamentos ?? [trator, drone],
          'divisao': ?divisao,
          'operacaoId': ?operacaoId,
          if (operacaoId != null) 'itens': <Object>[],
        },
        ...mais,
      }),
    ),
  );

  Map<String, Object?> fez(int id, Object hectares, [Object? litros]) => {
    'aplicadorId': id,
    'hectares': hectares,
    'litros': litros,
  };

  String erro(RespostaCampo r) => (r.json as Map)['erro'] as String;

  Future<bool> pendente() async =>
      (await a.campo.buscarLancamento(1))!.pendente;

  test('guarda quanto cada um fez, com a calda por hectare', () async {
    final r = await aprovar([fez(trator, 2, 400), fez(drone, 0.8, 8)]);
    expect(r.status, 200, reason: '${r.json}');
    final app = (await a.repos.aplicacoes.listarTodos()).single;
    expect(descreverEquipamentos(app), [
      'Trator Valtra: 2 ha com 400 L (200 L/ha)',
      'Drone DJI: 0,8 ha com 8 L (10 L/ha)',
    ]);
    expect(app.observacao, 'Celular #1 (Zé)');
  });

  test('a tela aberta desde antes ainda manda por hectare', () async {
    final r = await aprovar([
      {'aplicadorId': trator, 'hectares': 2, 'taxa': 200},
      {'aplicadorId': drone, 'hectares': 0.8, 'taxa': 10},
    ]);
    expect(r.status, 200, reason: '${r.json}');
    final app = (await a.repos.aplicacoes.listarTodos()).single;
    expect(descreverEquipamentos(app), [
      'Trator Valtra: 2 ha com 400 L (200 L/ha)',
      'Drone DJI: 0,8 ha com 8 L (10 L/ha)',
    ]);
  });

  test('sem a divisão, a calda única vale para todos', () async {
    final r = await aprovar(<Object>[], mais: {'caldaTotal': 280});
    expect(r.status, 200, reason: '${r.json}');
    final app = (await a.repos.aplicacoes.listarTodos()).single;
    expect(app.equipamentos, isEmpty);
    expect(app.observacao, contains('Equipamentos: trator Valtra, drone DJI'));
  });

  test('erro volta com a frase, e o lançamento continua esperando', () async {
    for (final (divisao, equipamentos, frase) in [
      ([fez(trator, 2, 200), fez(drone, 2, 10)], null, 'somam 4 ha'),
      ([fez(trator, 2, 200), fez(drone, 0.8)], null, 'cada equipamento usou'),
      ([fez(trator, 2.8, 200)], null, 'cada um dos que estão marcados'),
      (
        [fez(trator, 2, 200), fez(drone, 0.8, 10)],
        [drone],
        'cada um dos que estão marcados',
      ),
      (
        [fez(trator, 2, 200), fez(trator, 0.8, 10)],
        null,
        'cada um dos que estão marcados',
      ),
      (
        [fez(trator, 2, 400), fez(drone, 0.8, 0)],
        null,
        'Calda de Drone DJI: deve ser maior que zero',
      ),
      (null, null, 'escreva quantos litros foram, somando água e produto'),
    ]) {
      final r = await aprovar(divisao, equipamentos: equipamentos);
      expect(r.status, 400, reason: '$divisao');
      expect(erro(r), contains(frase));
      expect(await pendente(), isTrue);
    }
    expect(await a.repos.aplicacoes.listarTodos(), isEmpty);
  });

  test('pedido malfeito é recusado sem derrubar nada', () async {
    for (final divisao in <Object>[
      'tudo',
      7,
      [7],
      [<String, Object>{}],
      [fez(trator, 'muito', 10), fez(drone, 1, 10)],
      [fez(trator, -2.8, 10), fez(drone, 5.6, 10)],
      List.filled(51, fez(trator, 1, 10)),
    ]) {
      expect((await aprovar(divisao)).status, 400, reason: '$divisao');
    }
    expect(await pendente(), isTrue);
  });

  test('calda fora do comum pergunta antes', () async {
    // O drone passou de 1.000 L/ha; a calda não cobre nem o 1,5 L de produto.
    for (final (divisao, frase) in [
      ([fez(trator, 2, 400), fez(drone, 0.8, 808)], 'Calda: 1010 L/ha é muito'),
      ([fez(trator, 2, 1), fez(drone, 0.8, 0.4)], '1,4 L é menos que os 1,5 L'),
    ]) {
      final r = await aprovar(divisao);
      expect(r.status, 409, reason: '${r.json}');
      expect(erro(r), contains(frase));
      expect(await pendente(), isTrue);
    }
    final r = await aprovar(
      [fez(trator, 2, 400), fez(drone, 0.8, 808)],
      mais: {'confirmado': true},
    );
    expect(r.status, 200, reason: '${r.json}');
  });

  test('serviço sem produto não guarda divisão', () async {
    final rocada = await a.repos.operacoes.salvar(
      Operacao(
        descricao: 'Roçada baixa',
        usaInsumo: false,
        equipamento: UsoEquipamento.opcional,
      ),
    );
    final r = await aprovar([
      fez(trator, 99, 200),
      fez(drone, 1, 10),
    ], operacaoId: rocada.id);
    expect(r.status, 200, reason: '${r.json}');
    expect(await a.repos.aplicacoes.listarTodos(), isEmpty);
    expect(
      (await a.repos.servicos.listar()).single.observacao,
      contains('Equipamentos: trator Valtra, drone DJI'),
    );
  });
}
