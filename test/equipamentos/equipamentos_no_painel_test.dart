import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../painel_web/painel_de_teste.dart';
import 'regras_dos_equipamentos.dart';

/// Vários equipamentos na Nova aplicação e nas Aprovações do painel.
void main() {
  late Repositorios repos;
  late CampoRepositoryMemoria campo;
  late PainelDeTeste painel;
  late CenarioEquipamentos c;
  late int trator, drone;

  setUp(() async {
    repos = Repositorios.memoria();
    campo = CampoRepositoryMemoria();
    c = await CenarioEquipamentos.criar(repos);
    trator = c.trator.id!;
    drone = c.drone.id!;
    painel = await PainelDeTeste.ligar(repos, campo: campo);
  });

  tearDown(() => painel.desligar());

  /// O que a tela manda quando o trator fez 6 ha e o drone, 2.
  Map<String, Object> divisao({
    String trator6 = '6',
    String drone2 = '2',
    String calda200 = '200',
    String calda10 = '10',
  }) => {
    'fez_$trator': trator6,
    'calda_$trator': calda200,
    'fez_$drone': drone2,
    'calda_$drone': calda10,
  };

  Future<Aplicacao> unica() async =>
      (await repos.aplicacoes.listarTodos()).single;

  group('Nova aplicação', () {
    Map<String, Object> formulario(
      Map<String, Object> mais, {
      String unidade = 'L/ha',
    }) => {
      'data': '2026-11-10',
      'operacao_id': c.operacao.id!,
      'aplicador_ids': [trator, drone],
      'talhao_ids': c.talhao.id!,
      'insumo_id': c.produto.id!,
      'unidade': unidade,
      'dose_prevista': '0,5',
      'dose_realizada': '0,6',
      ...mais,
    };

    test('a tela traz o que o navegador precisa para a conta', () async {
      final tela = await painel.abrir('/?aba=aplicar');
      // Escondido até marcar dois: sem JavaScript vale a calda única.
      expect(tela, contains('data-divisao hidden'));
      expect(tela, contains('data-calda-unica'));
      for (final nome in ['fez_$trator', 'calda_$trator', 'fez_$drone']) {
        expect(tela, contains('name="$nome"'));
      }
      expect(
        tela,
        contains('data-capacidade-l="40.0" data-capacidade-kg="40.0"'),
      );
      expect(tela, contains('data-talhao-ha="8.0"'));
    });

    test('com um equipamento cadastrado não há o que dividir', () async {
      await repos.aplicadores.remover(drone);
      expect(
        await painel.abrir('/?aba=aplicar'),
        isNot(contains('data-divisao')),
      );
    });

    test('guarda quanto cada um fez, e o Histórico mostra', () async {
      final ida = await painel.mandar(
        'aplicar',
        formulario({...divisao(), 'observacao': 'vento fraco'}),
      );
      expect(ida.queryParameters['erro'], isNull);
      expect((await unica()).observacao, 'vento fraco');

      final historico = await painel.abrir('/?aba=historico');
      expect(
        historico,
        contains(
          '<small>Trator Valtra: 6 ha com 200 L&#47;ha</small>'
          '<small>Drone T40: 2 ha com 10 L&#47;ha</small>'
          '<small>vento fraco</small>',
        ),
      );
    });

    test('quem não sabe a divisão põe uma calda só', () async {
      for (final mais in <Map<String, Object>>[
        {...divisao(drone2: '9'), 'sem_divisao': 'sim', 'taxa': '150'},
        // Sem JavaScript, ou com a tela aberta desde antes de mudar.
        {...divisao(trator6: '', drone2: '', calda200: '', calda10: '')},
        {},
      ]) {
        final ida = await painel.mandar(
          'aplicar',
          formulario({'taxa': '150', 'confirmado': 'sim', ...mais}),
        );
        expect(ida.queryParameters['erro'], isNull, reason: '$mais');
        final app = (await repos.aplicacoes.listarTodos()).last;
        expect(app.equipamentos, isEmpty);
        expect(app.aplicador.id, trator);
        expect(app.observacao, 'Equipamentos: trator Valtra, drone T40');
      }
    });

    test('o que está errado vem numa frase simples', () async {
      for (final (mais, frase) in [
        (divisao(drone2: ''), 'Escreva quantos hectares cada equipamento fez.'),
        (
          divisao(trator6: '5'),
          'Hectares de cada equipamento: somam 7 ha, e os talhões marcados '
              'têm 8 ha.',
        ),
        (
          divisao(calda10: ''),
          'Calda: escreva quantos litros cada equipamento usou.',
        ),
        (divisao(calda10: '0'), 'Calda de Drone T40: deve ser maior que zero.'),
        (
          divisao(trator6: 'seis'),
          'Número inválido para hectares de cada equipamento',
        ),
        (divisao(calda200: '20.0.0'), 'Número inválido para calda de cada'),
        (divisao(calda10: '1010'), 'marque "Conferi" e salve de novo.'),
      ]) {
        final ida = await painel.mandar('aplicar', formulario(mais));
        expect(ida.queryParameters['aba'], 'aplicar');
        expect(ida.queryParameters['erro'], contains(frase));
        expect(ida.queryParameters['erro'], isNot(contains('Dado inválido')));
      }
      expect(await repos.aplicacoes.listarTodos(), isEmpty);
    });

    test('produto em quilos não pede a calda', () async {
      final ida = await painel.mandar(
        'aplicar',
        formulario({'fez_$trator': '6', 'fez_$drone': '2'}, unidade: 'kg/ha'),
      );
      expect(ida.queryParameters['erro'], isNull);
      expect(descreverEquipamentos(await unica()), [
        'Trator Valtra: 6 ha',
        'Drone T40: 2 ha',
      ]);
    });
  });

  group('Aprovações', () {
    late UsuarioCampo quemAnotou;

    setUp(() async {
      quemAnotou = await campo.salvarUsuario(
        UsuarioCampo(
          nome: 'Tião',
          papel: PapelUsuario.trabalhador,
          segredoHash: 'x',
        ),
      );
    });

    Future<int> anotar({Operacao? operacao, bool comProduto = true}) async {
      final l = await campo.inserirLancamento(
        LancamentoCampo(
          codigo: 'equipamentos-${DateTime.now().microsecondsSinceEpoch}',
          usuarioId: quemAnotou.id!,
          data: DateTime(2026, 11, 10),
          operacaoId: (operacao ?? c.operacao).id,
          aplicadorIds: [trator, drone],
          talhaoIds: [c.talhao.id!],
          itens: [
            if (comProduto)
              ItemLancamento(
                insumoId: c.produto.id,
                quantidade: 4,
                unidade: 'L',
              ),
          ],
          pessoas: [if (!comProduto) PessoaLancamento(nomeOutro: 'Tião')],
          enviadoEm: DateTime(2026, 11, 10),
        ),
      );
      return l.id!;
    }

    Future<Uri> aprovar(int id, Map<String, Object> mais) =>
        painel.mandar('aprovar-campo', {
          'lancamento_id': id,
          'operacao_id': c.operacao.id!,
          'aplicador_ids': [trator, drone],
          'talhao_ids': c.talhao.id!,
          'item_count': 1,
          'item_insumo_0': c.produto.id!,
          'item_qtd_0': '4',
          'item_un_0': 'L',
          ...mais,
        });

    /// O total de litros de cada um: 200 L/ha no trator e 10 no drone.
    Map<String, Object> litros({
      String drone2 = '2',
      String trator1200 = '1.200',
      String drone20 = '20',
    }) => {
      'fez_$trator': '6',
      'litros_$trator': trator1200,
      'fez_$drone': drone2,
      'litros_$drone': drone20,
    };

    test('a tela pede o total de calda, e não por hectare', () async {
      await anotar();
      final tela = await painel.abrir('/?aba=aprovacoes');
      expect(tela, contains('Total de calda, água mais produto (L)'));
      expect(tela, contains('name="calda_total"'));
      expect(tela, contains('name="litros_$trator"'));
      expect(tela, isNot(contains('name="taxa"')));
      expect(tela, isNot(contains('name="calda_$trator"')));
    });

    test('a secretária diz quanto cada um fez', () async {
      final id = await anotar();
      final tela = await painel.abrir('/?aba=aprovacoes');
      expect(tela, contains('name="fez_$trator"'));
      expect(tela, contains('data-talhao-ha="8.0"'));

      final errado = await aprovar(id, litros(drone2: '3'));
      expect(errado.queryParameters['erro'], contains('somam 9 ha'));
      expect((await campo.buscarLancamento(id))!.pendente, isTrue);
      expect(await repos.aplicacoes.listarTodos(), isEmpty);

      final certo = await aprovar(id, litros());
      expect(certo.queryParameters['erro'], isNull);
      final app = await unica();
      expect(descreverEquipamentos(app), [
        'Trator Valtra: 6 ha com 200 L/ha',
        'Drone T40: 2 ha com 10 L/ha',
      ]);
      expect(app.observacao, 'Celular #$id (Tião)');
    });

    test('sem saber, aprova com uma calda só, como antes', () async {
      final id = await anotar();
      final ida = await aprovar(id, {
        'sem_divisao': 'sim',
        'calda_total': '1.200',
      });
      expect(ida.queryParameters['erro'], isNull);
      final app = await unica();
      expect(app.equipamentos, isEmpty);
      expect(
        app.observacao,
        contains('Equipamentos: trator Valtra, drone T40'),
      );
    });

    test('o que falta ou não serve volta com a frase', () async {
      final id = await anotar();
      for (final (mais, frase) in [
        (
          {'sem_divisao': 'sim', 'calda_total': ''},
          'Preencha o campo "total de calda"',
        ),
        (
          {'sem_divisao': 'sim', 'calda_total': 'uns 500'},
          'Número inválido para total de calda',
        ),
        (
          {'sem_divisao': 'sim', 'calda_total': '0'},
          'Total de calda: deve ser maior que zero.',
        ),
        (
          {'sem_divisao': 'sim', 'calda_total': '3,5'},
          '3,5 L é menos que os 4 L de produto. O total é a água mais o '
              'produto. Se está certo, marque "Conferi"',
        ),
        (litros(trator1200: ''), 'escreva quantos litros cada equipamento'),
        (litros(drone20: '0'), 'Calda de Drone T40: deve ser maior que zero.'),
      ]) {
        final ida = await aprovar(id, mais);
        expect(ida.queryParameters['erro'], contains(frase));
      }
      expect((await campo.buscarLancamento(id))!.pendente, isTrue);
      expect(await repos.aplicacoes.listarTodos(), isEmpty);
    });

    test('a tela aberta desde antes ainda manda por hectare', () async {
      final id = await anotar();
      expect((await aprovar(id, divisao())).queryParameters['erro'], isNull);
      expect(descreverEquipamentos(await unica()), [
        'Trator Valtra: 6 ha com 200 L/ha',
        'Drone T40: 2 ha com 10 L/ha',
      ]);
      final outro = await anotar();
      final ida = await aprovar(outro, {
        'sem_divisao': 'sim',
        'taxa': '150',
        'confirmado': 'sim',
      });
      expect(ida.queryParameters['erro'], isNull);
    });

    test('serviço sem produto não pergunta', () async {
      final rocada = await repos.operacoes.salvar(
        Operacao(
          descricao: 'Roçada',
          usaInsumo: false,
          equipamento: UsoEquipamento.opcional,
        ),
      );
      await anotar(operacao: rocada, comProduto: false);
      final tela = await painel.abrir('/?aba=aprovacoes');
      expect(tela, contains('name="aplicador_ids"'));
      expect(tela, isNot(contains('data-divisao')));
    });
  });
}
