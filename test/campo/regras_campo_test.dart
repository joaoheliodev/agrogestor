// Regras da fazenda no registro pelo celular, pela API (como o celular e a
// tela de aprovações usam):
// 1. a Área contém os Talhões;
// 2. uma aplicação pode ter mais de um equipamento e mais de uma pessoa;
// 3. toda lista tem "Outro" com texto, e o administrador resolve antes de
//    aprovar.
import 'dart:convert';

import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:test/test.dart';

import 'ajuda_campo.dart';

void main() {
  late AmbienteCampo a;
  late String trab;
  late String admin;
  late Area bela;
  late Talhao encosta;
  late UsuarioCampo tiao;

  Future<RespostaCampo> pedir(
    String metodo,
    String caminho, {
    String? sessao,
    Object? corpo,
  }) {
    return a.servidor.responder(
      PedidoCampo(
        metodo,
        caminho,
        sessao: sessao,
        corpo: corpo == null ? '' : jsonEncode(corpo),
      ),
    );
  }

  Future<String> entrar(int id, String segredo) async {
    final r = await pedir(
      'POST',
      '/api/entrar',
      corpo: {'usuarioId': id, 'segredo': segredo},
    );
    expect(r.status, 200, reason: '${r.json}');
    return r.novaSessao!;
  }

  setUp(() async {
    a = await AmbienteCampo.criar();
    bela = await a.repos.areas.salvar(Area(nome: 'Bela Vista'));
    encosta = await a.repos.talhoes.salvar(
      Talhao(nome: 'Encosta', hectares: 4, area: bela),
    );
    tiao = await a.auth.criarUsuario(
      nome: 'Tião',
      papel: PapelUsuario.trabalhador,
      segredo: '654321',
    );
    trab = await entrar(a.trabalhador.id!, '123456');
    admin = await entrar(a.admin.id!, 'senha-forte');
  });

  var contador = 0;
  Map<String, Object?> base({Map<String, Object?> mais = const {}}) => {
    'codigo': 'regra-${(contador++).toString().padLeft(6, '0')}',
    'data': '2026-12-11',
    'areaId': a.dados.sede.id,
    'talhaoIds': [a.dados.chico1.id],
    'operacaoId': a.dados.operacao.id,
    'aplicadorIds': [a.dados.drone.id],
    'itens': [
      {'insumoId': a.dados.orkestra.id, 'quantidade': 1.5, 'unidade': 'L'},
    ],
    ...mais,
  };

  Future<RespostaCampo> enviar(Map<String, Object?> d) =>
      pedir('POST', '/api/lancamentos', sessao: trab, corpo: d);

  Future<Map<String, Object?>> pendente(int id) async {
    final r = await pedir('GET', '/api/admin/lancamentos', sessao: admin);
    return (r.json as List).cast<Map<String, Object?>>().firstWhere(
      (l) => l['id'] == id,
    );
  }

  Future<RespostaCampo> aprovar(
    int id, {
    Map<String, Object?>? correcao,
    double taxa = 100,
    bool confirmado = false,
  }) => pedir(
    'POST',
    '/api/admin/lancamentos/$id/aprovar',
    sessao: admin,
    corpo: {'taxa': taxa, 'correcao': ?correcao, 'confirmado': confirmado},
  );

  group('Área contém talhões', () {
    test('talhão de outra área é recusado', () async {
      final r = await enviar(
        base(
          mais: {
            'talhaoIds': [encosta.id],
          },
        ),
      );
      expect(r.status, 400);
      expect((r.json as Map)['erro'], contains('não é da área'));
    });

    test('talhões de áreas diferentes vão juntos, sem uma área só', () async {
      final r = await enviar(
        base(
          mais: {
            'areaId': null,
            'talhaoIds': [a.dados.chico1.id, encosta.id],
          },
        ),
      );
      expect(r.status, 200, reason: '${r.json}');
      final id = (r.json as Map)['id'] as int;
      final l = await pendente(id);
      expect(l['areaId'], isNull);
      expect(l['talhaoIds'], [a.dados.chico1.id, encosta.id]);

      // 1,5 L nos 2,8 ha do Chico1 e nos 4 ha da Encosta.
      final ok = await aprovar(id);
      expect(ok.status, 200, reason: '${ok.json}');
      final app = (await a.repos.aplicacoes.listarTodos()).single;
      expect(app.areaTotalHa, closeTo(6.8, 1e-9));
      expect(app.insumos.single.doseRealizada, closeTo(1.5 / 6.8, 1e-6));
    });

    test('com talhão escrito, a área diz onde ele fica', () async {
      final r = await enviar(
        base(
          mais: {
            'areaId': bela.id,
            'talhaoIds': [a.dados.chico1.id],
            'talhaoOutro': 'Baixada',
          },
        ),
      );
      expect(r.status, 200, reason: '${r.json}');
    });

    test('talhões da área certa passam', () async {
      final r = await enviar(
        base(
          mais: {
            'areaId': bela.id,
            'talhaoIds': [encosta.id],
          },
        ),
      );
      expect(r.status, 200, reason: '${r.json}');
    });

    test('área "Outra" exige talhão escrito e não aceita talhão da lista', () {
      return Future.wait([
        enviar(
          base(mais: {'areaId': null, 'areaOutro': 'Retiro', 'talhaoIds': []}),
        ).then((r) => expect(r.status, 400)),
        enviar(
          base(
            mais: {
              'areaId': null,
              'areaOutro': 'Retiro',
              'talhaoIds': [a.dados.chico1.id],
              'talhaoOutro': 'Baixada',
            },
          ),
        ).then((r) => expect(r.status, 400)),
        enviar(
          base(
            mais: {
              'areaId': null,
              'areaOutro': 'Retiro',
              'talhaoIds': [],
              'talhaoOutro': 'Baixada',
            },
          ),
        ).then((r) => expect(r.status, 200, reason: '${r.json}')),
      ]);
    });

    test('área que não existe é recusada', () async {
      final r = await enviar(base(mais: {'areaId': 99999}));
      expect(r.status, 400);
    });

    test('área escolhida e área escrita ao mesmo tempo é recusado', () async {
      final r = await enviar(base(mais: {'areaOutro': 'Retiro'}));
      expect(r.status, 400);
    });
  });

  group('receita e total de calda', () {
    Map<String, Object?> com(Map<String, Object?> item, [Object? calda]) =>
        base(
          mais: {
            'caldaTotal': calda,
            'itens': [
              {
                'insumoId': a.dados.orkestra.id,
                'quantidade': 1.5,
                'unidade': 'L',
                ...item,
              },
            ],
          },
        );

    test('vão e voltam como foram escritos', () async {
      final r = await enviar(
        com({'receita': 500, 'receitaMedida': 'mL/100L'}, 300),
      );
      expect(r.status, 200, reason: '${r.json}');
      final l = await pendente((r.json as Map)['id'] as int);
      expect(l['caldaTotal'], 300);
      final item = ((l['itens'] as List).single as Map);
      expect(item['receita'], 500);
      expect(item['receitaMedida'], 'mL/100L');
    });

    test('o celular com a tela antiga continua enviando', () async {
      final r = await enviar(base());
      expect(r.status, 200, reason: '${r.json}');
      final l = await pendente((r.json as Map)['id'] as int);
      expect(l['caldaTotal'], isNull);
      expect(((l['itens'] as List).single as Map)['receita'], isNull);
    });

    test('o que não serve é recusado', () async {
      for (final d in [
        com({'receita': 0, 'receitaMedida': 'L/1000L'}),
        com({'receita': 5, 'receitaMedida': 'L/500L'}),
        com({'receita': 5, 'receitaMedida': null}),
        com({'receita': 5, 'receitaMedida': 'kg/1000L'}),
        com({'receita': 1e9, 'receitaMedida': 'L/1000L'}),
        com({}, 0),
        com({}, 1e12),
        com({}, 'muita'),
      ]) {
        final r = await enviar(d);
        expect(r.status, 400, reason: '$d');
      }
    });
  });

  group('mais de um equipamento e mais de uma pessoa', () {
    test('vai para a aplicação: equipamento 1º e pessoas na observação', () {
      return () async {
        final r = await enviar(
          base(
            mais: {
              'trabalhadorIds': [tiao.id],
              'trabalhadorOutro': 'Zé da diária',
            },
          ),
        );
        expect(r.status, 200, reason: '${r.json}');
        final id = (r.json as Map)['id'] as int;
        final l = await pendente(id);
        expect(l['trabalhadorIds'], containsAll([a.trabalhador.id, tiao.id]));
        final ok = await aprovar(id);
        expect(ok.status, 200, reason: '${ok.json}');
        final aplicacao = (await a.repos.aplicacoes.listarTodos()).single;
        expect(aplicacao.observacao, contains('Tião'));
        expect(aplicacao.observacao, contains('Zé da diária'));
      }();
    });

    test('quem enviou sempre conta como quem aplicou', () async {
      final r = await enviar(base(mais: {'trabalhadorIds': []}));
      final l = await pendente((r.json as Map)['id'] as int);
      expect(l['trabalhadorIds'], [a.trabalhador.id]);
    });

    test('pessoa que não existe é recusada', () async {
      final r = await enviar(
        base(
          mais: {
            'trabalhadorIds': [4242],
          },
        ),
      );
      expect(r.status, 400);
    });

    test('pessoa desativada é recusada', () async {
      tiao.ativo = false;
      await a.campo.salvarUsuario(tiao);
      final r = await enviar(
        base(
          mais: {
            'trabalhadorIds': [tiao.id],
          },
        ),
      );
      expect(r.status, 400);
    });
  });

  group('"Outro" em todas as listas', () {
    test('tudo como "Outro" chega e fica marcado para o administrador', () {
      return () async {
        final r = await enviar(
          base(
            mais: {
              'areaId': null,
              'areaOutro': 'Retiro',
              'talhaoIds': <int>[],
              'talhaoOutro': 'Baixada',
              'operacaoId': null,
              'operacaoOutro': 'Capina química',
              'aplicadorIds': <int>[],
              'aplicadorOutro': 'Bomba do vizinho',
              'trabalhadorOutro': 'Zé da diária',
              'itens': [
                {'produtoOutro': 'Roundup', 'quantidade': 2, 'unidade': 'L'},
              ],
            },
          ),
        );
        expect(r.status, 200, reason: '${r.json}');
        final id = (r.json as Map)['id'] as int;
        final l = await pendente(id);
        expect(l['foraDoCadastro'], hasLength(5));
        expect((l['sugestao'] as Map)['areaTotalHa'], 0);
        expect(((l['sugestao'] as Map)['doses'] as List).single, {
          'insumoId': null,
          'produtoOutro': 'Roundup',
          'dosePorHa': null,
          'unidade': 'L/ha',
        });

        // Sem resolver, não aprova.
        final semResolver = await aprovar(id);
        expect(semResolver.status, 400);
        expect((semResolver.json as Map)['erro'], contains('fora do cadastro'));

        // Resolve tudo: escolhe itens do cadastro.
        final ok = await aprovar(
          id,
          correcao: {
            'talhaoIds': [a.dados.chico2.id],
            'operacaoId': a.dados.operacao.id,
            'aplicadorIds': [a.dados.drone.id],
            'itens': [
              {'insumoId': a.dados.boro.id, 'quantidade': 2, 'unidade': 'L'},
            ],
          },
        );
        expect(ok.status, 200, reason: '${ok.json}');
        expect(await a.repos.aplicacoes.listarTodos(), hasLength(1));
      }();
    });

    test('resolver só uma parte ainda não aprova', () async {
      final r = await enviar(
        base(
          mais: {
            'talhaoOutro': 'Baixada',
            'aplicadorOutro': 'Bomba do vizinho',
          },
        ),
      );
      final id = (r.json as Map)['id'] as int;
      final parcial = await aprovar(
        id,
        correcao: {
          'talhaoIds': [a.dados.chico1.id],
        },
      );
      expect(parcial.status, 400);
      expect((parcial.json as Map)['erro'], contains('equipamento'));
      expect(await a.repos.aplicacoes.listarTodos(), isEmpty);
      expect((await a.campo.buscarLancamento(id))!.pendente, isTrue);
    });

    test('"Outro" só com espaços conta como vazio', () async {
      final r = await enviar(
        base(mais: {'operacaoId': null, 'operacaoOutro': '    '}),
      );
      expect(r.status, 400);
    });

    test('"Outro" com texto enorme é recusado', () async {
      final r = await enviar(base(mais: {'talhaoOutro': 'x' * 121}));
      expect(r.status, 400);
    });

    test('texto com HTML é guardado como texto, sem virar código', () async {
      final r = await enviar(
        base(mais: {'aplicadorOutro': '<img src=x onerror=alert(1)>'}),
      );
      expect(r.status, 200);
      final l = await pendente((r.json as Map)['id'] as int);
      expect(l['aplicadorOutro'], '<img src=x onerror=alert(1)>');
    });

    test('administrador cadastra o item novo e aprova com ele', () async {
      final r = await enviar(
        base(mais: {'operacaoId': null, 'operacaoOutro': 'Capina química'}),
      );
      final id = (r.json as Map)['id'] as int;
      final nova = await pedir(
        'POST',
        '/api/admin/cadastros/operacao',
        sessao: admin,
        corpo: {'nome': 'Capina química'},
      );
      expect(nova.status, 200);
      final ok = await aprovar(
        id,
        correcao: {'operacaoId': (nova.json as Map)['id']},
      );
      expect(ok.status, 200, reason: '${ok.json}');
      final aplicacao = (await a.repos.aplicacoes.listarTodos()).single;
      expect(aplicacao.operacao.descricao, 'Capina química');
    });
  });

  group('valor fora do comum na aprovação', () {
    test('pede confirmação (409) e grava com "Aprovar mesmo assim"', () async {
      final r = await enviar(base());
      final id = (r.json as Map)['id'] as int;
      final alto = await aprovar(id, taxa: 5000);
      expect(alto.status, 409);
      expect((alto.json as Map)['confirmar'], isTrue);
      expect((await a.campo.buscarLancamento(id))!.pendente, isTrue);
      final ok = await aprovar(id, taxa: 5000, confirmado: true);
      expect(ok.status, 200, reason: '${ok.json}');
    });

    test('talhão enorme no cadastro rápido pede confirmação', () async {
      final corpo = {'areaId': bela.id, 'nome': 'Gigante', 'hectares': 5000};
      final r = await pedir(
        'POST',
        '/api/admin/cadastros/talhao',
        sessao: admin,
        corpo: corpo,
      );
      expect(r.status, 409);
      final ok = await pedir(
        'POST',
        '/api/admin/cadastros/talhao',
        sessao: admin,
        corpo: {...corpo, 'confirmado': true},
      );
      expect(ok.status, 200, reason: '${ok.json}');
    });
  });

  group('trocar PIN pela tela de cadastros', () {
    test('só o administrador troca, e o PIN velho para de valer', () async {
      final negado = await pedir(
        'POST',
        '/api/admin/cadastros/trocar-pin',
        sessao: trab,
        corpo: {'usuarioId': tiao.id, 'pin': '111111'},
      );
      expect(negado.status, 403);
      final curto = await pedir(
        'POST',
        '/api/admin/cadastros/trocar-pin',
        sessao: admin,
        corpo: {'usuarioId': tiao.id, 'pin': '1234'},
      );
      expect(curto.status, 400);
      final ok = await pedir(
        'POST',
        '/api/admin/cadastros/trocar-pin',
        sessao: admin,
        corpo: {'usuarioId': tiao.id, 'pin': '111111'},
      );
      expect(ok.status, 200);
      final velho = await pedir(
        'POST',
        '/api/entrar',
        corpo: {'usuarioId': tiao.id, 'segredo': '654321'},
      );
      expect(velho.status, 401);
      await entrar(tiao.id!, '111111');
    });

    test('não troca a senha do administrador por aqui', () async {
      final r = await pedir(
        'POST',
        '/api/admin/cadastros/trocar-pin',
        sessao: admin,
        corpo: {'usuarioId': a.admin.id, 'pin': '111111'},
      );
      expect(r.status, 400);
    });
  });

  test('a lista do celular traz quem pode aplicar junto', () async {
    final r = await pedir('GET', '/api/cadastro', sessao: trab);
    final nomes = ((r.json as Map)['trabalhadores'] as List).map(
      (p) => (p as Map)['nome'],
    );
    expect(nomes, containsAll(['Zé', 'Tião']));
    expect(nomes, isNot(contains('Chefe')));
  });

  group('dados com formato errado', () {
    for (final caso in <String, Map<String, Object?>>{
      'talhaoIds como texto': {'talhaoIds': '1,2'},
      'areaOutro como número': {'areaOutro': 12},
      'operacaoOutro como lista': {
        'operacaoOutro': ['a'],
      },
      'trabalhadorIds com texto': {
        'trabalhadorIds': ['Zé'],
      },
      'aplicadorIds negativo': {
        'aplicadorIds': [-1],
      },
      'sem equipamento nenhum': {'aplicadorIds': <int>[]},
      'sem trabalho nenhum': {'operacaoId': null},
      'sem talhão nenhum': {'talhaoIds': <int>[]},
      'observação como objeto': {'observacao': <String, Object?>{}},
    }.entries) {
      test(caso.key, () async {
        final r = await enviar(base(mais: caso.value));
        expect(r.status, 400, reason: '${r.json}');
      });
    }
  });
}
