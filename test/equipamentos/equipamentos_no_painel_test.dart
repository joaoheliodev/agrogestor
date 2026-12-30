import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/receita.dart';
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

  /// O que a tela manda quando o trator fez 6 ha e o drone, 2, com o total de
  /// litros de cada um: 200 L/ha no trator e 10 no drone.
  Map<String, Object> litros({
    String trator6 = '6',
    String drone2 = '2',
    String trator1200 = '1.200',
    String drone20 = '20',
  }) => {
    'fez_$trator': trator6,
    'litros_$trator': trator1200,
    'fez_$drone': drone2,
    'litros_$drone': drone20,
  };

  /// O mesmo, da tela aberta desde antes, que perguntava por hectare.
  Map<String, Object> porHectare() => {
    'fez_$trator': '6',
    'calda_$trator': '200',
    'fez_$drone': '2',
    'calda_$drone': '10',
  };

  const divididos = [
    'Trator Valtra: 6 ha com 1.200 L (200 L/ha)',
    'Drone T40: 2 ha com 20 L (10 L/ha)',
  ];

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
      for (final nome in ['calda_total', 'fez_$trator', 'litros_$trator']) {
        expect(tela, contains('name="$nome"'));
      }
      // Por hectare, ninguém pergunta mais.
      expect(tela, isNot(contains('name="taxa"')));
      expect(tela, isNot(contains('name="calda_$trator"')));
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
        formulario({...litros(), 'observacao': 'vento fraco'}),
      );
      expect(ida.queryParameters['erro'], isNull);
      expect((await unica()).observacao, 'vento fraco');

      final historico = await painel.abrir('/?aba=historico');
      expect(
        historico,
        contains(
          '<small>Trator Valtra: 6 ha com 1.200 L (200 L&#47;ha)</small>'
          '<small>Drone T40: 2 ha com 20 L (10 L&#47;ha)</small>'
          '<small>vento fraco</small>',
        ),
      );
      expect(historico, contains('>1.220 L, somando todos<'));
    });

    test('com um equipamento, guarda o total e mostra por hectare', () async {
      final ida = await painel.mandar(
        'aplicar',
        formulario({'aplicador_ids': trator, 'calda_total': '1.000'}),
      );
      expect(ida.queryParameters['erro'], isNull);
      expect((await unica()).caldaTotalL, 1000);
      expect(
        await painel.abrir('/?aba=historico'),
        contains('>1.000 L (125 L&#47;ha)<'),
      );
    });

    test('a tela aberta desde antes ainda manda por hectare', () async {
      await painel.mandar('aplicar', formulario(porHectare()));
      expect(descreverEquipamentos(await unica()), divididos);
      expect((await unica()).caldaTotalL, 1220);
    });

    test('quem não sabe a divisão põe uma calda só', () async {
      for (final mais in <Map<String, Object>>[
        {...litros(drone2: '9'), 'sem_divisao': 'sim'},
        // Sem JavaScript.
        {...litros(trator6: '', drone2: '', trator1200: '', drone20: '')},
        {},
      ]) {
        final ida = await painel.mandar(
          'aplicar',
          formulario({'calda_total': '1.200', 'confirmado': 'sim', ...mais}),
        );
        expect(ida.queryParameters['erro'], isNull, reason: '$mais');
        final app = (await repos.aplicacoes.listarTodos()).last;
        expect(app.equipamentos, isEmpty);
        expect(app.caldaTotalL, 1200);
        expect(app.aplicador.id, trator);
        expect(app.observacao, 'Equipamentos: trator Valtra, drone T40');
      }
    });

    test('o que está errado vem numa frase simples', () async {
      for (final (mais, frase) in [
        (litros(drone2: ''), 'Escreva quantos hectares cada equipamento fez.'),
        (
          litros(trator6: '5'),
          'Hectares de cada equipamento: somam 7 ha, e os talhões marcados '
              'têm 8 ha.',
        ),
        (
          litros(drone20: ''),
          'Calda: escreva quantos litros cada equipamento usou.',
        ),
        (litros(drone20: '0'), 'Calda de Drone T40: deve ser maior que zero.'),
        (
          litros(trator6: 'seis'),
          'Número inválido para hectares de cada equipamento',
        ),
        (litros(trator1200: '20.0.0'), 'Número inválido para calda de cada'),
        (litros(drone20: '2020'), 'marque "Conferi" e salve de novo.'),
        (
          {'sem_divisao': 'sim', 'calda_total': ''},
          'Total de calda: escreva quantos litros foram, somando água e '
              'produto.',
        ),
        (
          {'sem_divisao': 'sim', 'calda_total': '4'},
          '4 L é menos que os 4,8 L de produto.',
        ),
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
      expect(await painel.abrir('/?aba=historico'), isNot(contains('Calda:')));

      final sozinho = await painel.mandar(
        'aplicar',
        formulario({
          'aplicador_ids': trator,
          'data': '2026-11-11',
        }, unidade: 'kg/ha'),
      );
      expect(sozinho.queryParameters['erro'], isNull);
    });
  });

  group('Correções', () {
    /// Manda a correção e devolve o aviso, ou a tela que mostra antes e depois.
    Future<(Uri, String)> conferir(Aplicacao app, Map<String, Object> mais) =>
        painel
            .mandar('correcoes/previa', {
              'tipo': 'aplicacao',
              'id': app.id!,
              'data': '2026-11-10',
              ...mais,
            })
            .then((ida) async => (ida, await painel.abrir('$ida')));

    Future<void> salvar(Uri ida, {bool conferi = false}) async {
      final volta = await painel.mandar('correcoes/confirmar', {
        'token': ida.queryParameters['previa']!,
        if (conferi) 'confirmado': 'sim',
      });
      expect(volta.queryParameters['erro'], isNull);
    }

    test('dá para arrumar o total de calda, e o campo vazio tira', () async {
      await c.aplicar([]);
      final tela = await painel.abrir(
        '/?aba=correcoes&tipo=aplicacao&id=${(await unica()).id}',
      );
      expect(tela, contains('name="calda_total" value="1.600"'));

      final (ida, antes) = await conferir(await unica(), {
        'calda_total': '1.000',
      });
      expect(antes, contains('1.600 L'));
      expect(antes, contains('1.000 L'));
      expect(antes, isNot(contains('Conferi, pode salvar')));
      await salvar(ida);
      expect((await unica()).caldaTotalL, 1000);
      expect((await unica()).insumos.single.doseRealizada, 0.6);

      // Zero a mais, ou menos que o produto: pede para conferir.
      for (final (total, aviso) in [
        ('10.000', '1250 L&#47;ha é muito'),
        ('4', '4 L é menos que os 4,8 L de produto'),
      ]) {
        final (ida, pagina) = await conferir(await unica(), {
          'calda_total': total,
        });
        expect(pagina, contains(aviso));
        expect(pagina, contains('Conferi, pode salvar'));
        await salvar(ida, conferi: true);
      }
      expect((await unica()).caldaTotalL, 4);

      final (zero, _) = await conferir(await unica(), {'calda_total': '0'});
      expect(zero.queryParameters['erro'], contains('maior que zero'));
      final (vazio, _) = await conferir(await unica(), {'calda_total': ''});
      await salvar(vazio);
      expect((await unica()).caldaTotalL, isNull);
    });

    test('dividida, ou aberta desde antes, a calda fica como está', () async {
      await c.tratorEDrone();
      final app = await unica();
      final tela = await painel.abrir(
        '/?aba=correcoes&tipo=aplicacao&id=${app.id}',
      );
      expect(tela, isNot(contains('name="calda_total"')));
      final (ida, _) = await conferir(app, {'observacao': 'corrigida'});
      await salvar(ida);
      expect((await unica()).observacao, 'corrigida');
      expect((await unica()).caldaTotalL, 1220);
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

    Future<int> anotar({
      Operacao? operacao,
      bool comProduto = true,
      Receita? receita,
    }) async {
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
                receita: receita,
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
      expect(descreverEquipamentos(app), divididos);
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
          'Total de calda: escreva quantos litros foram',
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

    test('produto em quilos não pede calda, com um ou vários', () async {
      final quilos = {'item_qtd_0': '40', 'item_un_0': 'kg'};
      final um = await aprovar(await anotar(), {
        ...quilos,
        'aplicador_ids': trator,
      });
      expect(um.queryParameters['erro'], isNull);
      final primeira = await unica();
      expect(primeira.caldaTotalL, isNull);
      expect(primeira.insumos.single.doseRealizada, 5);

      final varios = await aprovar(await anotar(), {
        ...quilos,
        'sem_divisao': 'sim',
        'confirmado': 'sim',
      });
      expect(varios.queryParameters['erro'], isNull);
      expect(await repos.aplicacoes.listarTodos(), hasLength(2));
    });

    test('a receita vira a dose pedida, e volta preenchida na tela', () async {
      final id = await anotar(receita: Receita(4, 'L/1000L'));
      final tela = await painel.abrir('/?aba=aprovacoes');
      expect(tela, contains('Receita: 4 L a cada 1.000 L'));
      expect(tela, contains('name="item_receita_0"'));
      expect(
        tela,
        contains(
          '<option value="L&#47;1000L" selected>L a cada 1.000 L</option>',
        ),
      );

      // 8 ha com 800 L: a 5 L por 1.000 L são 4 L, ou 0,5 L/ha.
      final ida = await aprovar(id, {
        'sem_divisao': 'sim',
        'calda_total': '800',
        'item_receita_0': '500',
        'item_receita_medida_0': 'mL/100L',
        'item_prevista_0': '',
      });
      expect(ida.queryParameters['erro'], isNull);
      final item = (await unica()).insumos.single;
      expect(item.dosePrevista, 0.5);
      expect(item.doseRealizada, 0.5);
    });

    test('quilos com receita vão na água, e a calda volta a valer', () async {
      final id = await anotar();
      final mais = {
        'item_un_0': 'kg',
        'item_receita_0': '5',
        'item_receita_medida_0': 'kg/1000L',
        'sem_divisao': 'sim',
      };
      expect(
        (await aprovar(id, mais)).queryParameters['erro'],
        contains('Total de calda: escreva quantos litros foram'),
      );
      final ida = await aprovar(id, {...mais, 'calda_total': '800'});
      expect(ida.queryParameters['erro'], isNull);
      final app = await unica();
      expect(app.caldaTotalL, 800);
      expect(app.insumos.single.dosePrevista, 0.5);
    });

    test('receita que não serve volta com a frase', () async {
      final id = await anotar();
      for (final (receita, medida, frase) in [
        ('zero', 'L/1000L', 'Número inválido para receita 1'),
        ('0', 'L/1000L', 'Receita: deve ser maior que zero'),
        ('5', 'L/500L', 'Medida da receita: use uma das medidas da lista'),
        ('5', 'kg/1000L', 'use litros ou quilos, igual à quantidade gasta'),
      ]) {
        final ida = await aprovar(id, {
          'sem_divisao': 'sim',
          'calda_total': '800',
          'item_receita_0': receita,
          'item_receita_medida_0': medida,
        });
        expect(ida.queryParameters['erro'], contains(frase), reason: receita);
      }
      expect(await repos.aplicacoes.listarTodos(), isEmpty);
    });

    test('a tela aberta desde antes ainda manda por hectare', () async {
      final id = await anotar();
      expect((await aprovar(id, porHectare())).queryParameters['erro'], isNull);
      expect(descreverEquipamentos(await unica()), divididos);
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
