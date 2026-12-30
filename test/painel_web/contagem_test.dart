import 'dart:convert';

import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../galpao/cenario_galpao.dart';
import 'painel_de_teste.dart';

/// Contar o galpão pela tela de Estoque. O painel usa o relógio de verdade,
/// então aqui os dias são contados a partir de hoje.
void main() {
  late Repositorios repos;
  late PainelDeTeste painel;
  late CenarioGalpao galpao;
  late int produto;

  setUp(() async {
    repos = Repositorios.memoria();
    galpao = await CenarioGalpao.criar(repos);
    produto = galpao.fungicida.id!;
    painel = await PainelDeTeste.ligar(repos);
  });

  tearDown(() => painel.desligar());

  String diasAtras(int dias) {
    final hoje = DateTime.now().toUtc().subtract(const Duration(hours: 3));
    return dataIso(DateTime(hoje.year, hoje.month, hoje.day - dias));
  }

  Map<String, Object> contagem(
    String quantidade, {
    String unidade = 'L',
    int dias = 0,
    String momento = 'depois',
  }) => {
    'insumo_id': produto,
    'quantidade': quantidade,
    'unidade': unidade,
    'dia': diasAtras(dias),
    'momento': momento,
  };

  Future<void> entraram(String quantidade) => painel.mandar('entrada-estoque', {
    'insumo_id': produto,
    'quantidade': quantidade,
    'unidade': 'L',
  });

  Future<Map<String, Object?>> previa(Map<String, Object> campos) async {
    final r = await painel.pedir(
      Uri(
        path: '/estoque/contagem',
        queryParameters: {
          for (final MapEntry(:key, :value) in campos.entries) key: '$value',
        },
      ).toString(),
    );
    expect(r.status, 200);
    expect(r.cabecalhos.contentType!.mimeType, 'application/json');
    return jsonDecode(r.corpo) as Map<String, Object?>;
  }

  String tela({String extra = ''}) =>
      '/?aba=estoque&contar=1&insumo_id=$produto&medida=L$extra';

  test('cada produto tem "Contar", que abre o formulário nele', () async {
    final lista = await painel.abrir('/?aba=estoque');
    expect(lista, contains('aria-label="Contar Fungicida Azul"'));
    expect(lista, contains('Anotar entrada no galpão'));
    expect(lista, isNot(contains('Contar o que tem no galpão')));

    final contando = await painel.abrir(tela());
    expect(contando, contains('Contar o que tem no galpão'));
    expect(
      contando,
      contains('<option value="$produto" selected>Fungicida Azul'),
    );
    expect(contando, contains('name="dia" value="${diasAtras(0)}"'));
    expect(contando, isNot(contains('Anotar entrada no galpão')));
    // Daqui, "Anotar entrada" volta para o formulário de entrada, no produto.
    expect(
      contando,
      contains('insumo_id=${galpao.adubo.id}&amp;medida=L#secao_entrada'),
    );
    expect(contando, isNot(contains('Contagens de')));
  });

  test('"Contar" de um produto que não existe mostra o estoque', () async {
    final html = await painel.abrir('/?aba=estoque&contar=1&insumo_id=9999');
    expect(html, contains('Anotar entrada no galpão'));
  });

  group('a prévia', () {
    test('diz quanto falta', () async {
      await entraram('42');
      expect(await previa(contagem('37,5')), {
        'tom': 'pendente',
        'titulo': 'Faltam 4,5 L',
        'texto':
            'O sistema dizia 42 L e você contou 37,5 L. A conta já tem a '
            'entrada de 42 L desse dia. O saldo passa a ser 37,5 L.',
      });
      expect((await previa(contagem('41')))['titulo'], 'Falta 1 L');
    });

    test('diz quanto sobra, e lembra da entrada que faltou anotar', () async {
      await entraram('42');
      final r = await previa(contagem('46,5'));
      expect(r['titulo'], 'Tem 4,5 L a mais');
      expect(r['texto'], contains('anote a entrada primeiro'));
    });

    test('diz que bateu', () async {
      await entraram('42');
      expect(await previa(contagem('42')), {
        'tom': 'certo',
        'titulo': 'A conta bateu',
        'texto': 'O sistema também dizia 42 L. O saldo passa a ser 42 L.',
      });
    });

    test('primeira contagem, e a conta que estava negativa', () async {
      expect(
        (await previa(contagem('12')))['titulo'],
        'Primeira contagem deste produto',
      );
      await galpao.usou(18, no: 10);
      final r = await previa(contagem('12'));
      expect(r['titulo'], 'Tem entrada que ninguém anotou');
      expect(r['texto'], contains('foi usado 18 L a mais do que entrou'));
    });

    test('com movimento depois, diz o saldo de hoje', () async {
      await entraram('10');
      expect(
        (await previa(contagem('5', dias: 2)))['texto'],
        'O sistema ainda não sabia quanto tinha. Com o que entrou e foi usado '
        'depois, o saldo de hoje passa a ser 15 L.',
      );
    });

    test('não guarda nada', () async {
      await previa(contagem('12'));
      expect(await repos.contagens.listar(), isEmpty);
    });

    test('o que está errado vem numa frase simples', () async {
      for (final (campos, frase) in [
        (contagem('abc'), 'Número inválido'),
        (contagem('-3'), 'Quanto tem: não pode ser menor que zero'),
        (contagem('3', dias: -1), 'Dia da contagem: ainda não chegou'),
        (contagem('3', unidade: 'galão'), 'use L, mL, kg, g ou ton'),
        ({...contagem('3'), 'dia': '2026-02-31'}, 'essa data não existe'),
        ({...contagem('3'), 'insumo_id': ''}, 'Escolha o produto'),
        ({...contagem('3'), 'insumo_id': '999'}, 'não está mais no cadastro'),
      ]) {
        final r = await previa(campos);
        expect(r['tom'], 'pendente', reason: '$campos');
        expect(r['titulo'], 'Confira antes de guardar');
        expect(r['texto'], contains(frase));
        expect(r['texto'], isNot(contains('Dado inválido')));
      }
    });
  });

  test('guardar muda o saldo e a linha diz quando foi contado', () async {
    await entraram('42');
    final ida = await painel.mandar('contar-estoque', contagem('37,5'));
    expect(
      ida.queryParameters['ok'],
      'Contagem de Fungicida Azul guardada. Faltavam 4,5 L, e o saldo agora é '
      '37,5 L.',
    );
    expect(ida.queryParameters.containsKey('contar'), isFalse);

    final hoje = diasAtras(0);
    final html = await painel.abrir('/?aba=estoque');
    expect(html, contains('<strong>37,5 L</strong>'));
    expect(
      html,
      contains(
        'contado em ${hoje.substring(8)}/${hoje.substring(5, 7)}</small',
      ),
    );

    await entraram('10');
    expect(
      await painel.abrir('/?aba=estoque'),
      contains(': 37,5; depois entrou 10, usou 0</small>'),
    );
    // Quem contou aparece embaixo do formulário, com a diferença.
    final contando = await painel.abrir(tela());
    expect(contando, contains('Contagens de Fungicida Azul'));
    expect(contando, contains('faltaram 4,5 L'));
    expect(contando, contains('por painel do escritório'));
  });

  test('número fora do comum: pergunta, e guarda com "Conferi"', () async {
    await entraram('42');
    final ida = await painel.mandar('contar-estoque', contagem('375'));
    expect(
      ida.queryParameters['erro'],
      'Quanto tem: o sistema dizia 42 L e você contou 375 L. Confira a '
      'vírgula e a medida. Se está certo, marque "Conferi" e salve de novo.',
    );
    // Volta para o mesmo produto, agora com a caixa.
    expect(ida.queryParameters['contar'], '1');
    expect(ida.queryParameters['insumo_id'], '$produto');
    final html = await painel.abrir(ida.toString());
    expect(html, contains('Conferi, pode guardar'));
    expect(await repos.contagens.listar(), isEmpty);

    final volta = await painel.mandar('contar-estoque', {
      ...contagem('375'),
      'confirmado': 'sim',
    });
    expect(volta.queryParameters['ok'], contains('o saldo agora é 375 L'));
  });

  test('erro volta para o formulário com uma frase simples', () async {
    final ida = await painel.mandar('contar-estoque', contagem(''));
    expect(
      ida.queryParameters['erro'],
      'Escreva quanto tem. Se acabou, escreva 0.',
    );
    expect(ida.queryParameters['contar'], '1');
  });

  test('desfazer volta o saldo e fica no produto', () async {
    await entraram('42');
    await painel.mandar('contar-estoque', {
      ...contagem('0', momento: 'antes'),
      'confirmado': 'sim',
    });
    final id = (await repos.contagens.listar()).single.id;
    expect(await painel.abrir(tela()), contains('antes do serviço, por'));

    final campos = {'contagem_id': '$id', 'insumo_id': produto, 'unidade': 'L'};
    final ida = await painel.mandar('desfazer-contagem', campos);
    expect(ida.queryParameters['ok'], contains('desfeita'));
    expect(ida.queryParameters['contar'], '1');
    expect(
      await painel.abrir('/?aba=estoque'),
      contains('<strong>42 L</strong><small>entrou 42, usou 0'),
    );

    final denovo = await painel.mandar('desfazer-contagem', campos);
    expect(
      denovo.queryParameters['erro'],
      'Essa contagem já tinha sido desfeita.',
    );
  });

  test('só as cinco últimas ficam embaixo do formulário', () async {
    for (var i = 1; i <= 7; i++) {
      await painel.mandar(
        'contar-estoque',
        contagem('${100 + i}', dias: 8 - i),
      );
    }
    final html = await painel.abrir(tela());
    expect('Desfazer a contagem'.allMatches(html), hasLength(5));
    expect(html, contains('São as 5 últimas'));
    expect(html, contains('>107 L</td>'));
    expect(html, isNot(contains('>102 L</td>')));
  });

  test('o que faltou aparece no Desperdício, mesmo sem aplicação', () async {
    await entraram('42');
    await painel.mandar('contar-estoque', contagem('37,5'));
    final html = await painel.abrir('/?aba=desperdicio');
    expect(html, contains('Faltou na contagem do galpão'));
    expect(html, contains('<dd class="cc-ruim">4,5 L<small>em 1 contagem'));
    expect(html, contains('<strong>Fungicida Azul</strong>'));
    expect(html, isNot(contains('Ainda não dá para medir')));
  });

  test('contagem que bateu não aparece no Desperdício', () async {
    await entraram('42');
    await painel.mandar('contar-estoque', contagem('42'));
    expect(
      await painel.abrir('/?aba=desperdicio'),
      contains('Ainda não dá para medir'),
    );
  });

  test('produto que já entrou no galpão não é excluído', () async {
    await entraram('42');
    final html = await painel.abrir(
      '/?aba=correcoes&tipo=insumo&id=$produto&acao=excluir',
    );
    expect(html, contains('já entrou no galpão ou já foi contado'));
  });

  test('nome com código não vira código na tela', () async {
    final estranho = await repos.insumos.salvar(
      Insumo(nome: '<b>Óleo</b> "X"', tipo: 'Óleo'),
    );
    produto = estranho.id!;
    await entraram('42');
    final ida = await painel.mandar('contar-estoque', contagem('40'));
    for (final caminho in [ida.toString(), tela(), '/?aba=desperdicio']) {
      expect(await painel.abrir(caminho), isNot(contains('<b>Óleo')));
    }
  });
}
