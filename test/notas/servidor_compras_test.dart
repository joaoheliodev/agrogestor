import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/notas/compras_repository.dart';
import 'package:caderno_fazenda/notas/painel/servidor_compras.dart';
import 'package:test/test.dart';

void main() {
  late ComprasRepositoryMemoria compras;
  late ServidorCompras painel;
  final csv = File('test/notas/arquivos/planilha_exemplo.csv')
      .readAsStringSync();
  final xml = File('test/notas/arquivos/nota_exemplo.xml').readAsStringSync();

  setUp(() {
    compras = ComprasRepositoryMemoria();
    painel = ServidorCompras(compras, agora: () => DateTime(2026, 12, 11));
  });

  Future<dynamic> get(String caminho, [Map<String, String> p = const {}]) =>
      painel.responder('GET', caminho, p, '');
  Future<dynamic> post(String caminho, String corpo) =>
      painel.responder('POST', caminho, const {}, corpo);

  test('traz a planilha sem as repetidas e responde as consultas', () async {
    final previa = await post('/api/planilha/previa', csv) as Map;
    expect(previa['lidas'], 7);
    expect(previa['repetidas'], 1);
    expect(previa['novas'], 6);
    await post(
      '/api/planilha/gravar',
      jsonEncode({'csv': csv, 'modo': 'acrescentar'}),
    );
    expect(await compras.listarTodos(), hasLength(6));

    final resumo = await get('/api/resumo') as Map;
    expect(resumo['linhas'], 6);
    final marco = await get('/api/resumo', {
      'inicio': '2026-03-01',
      'fim': '2026-03-31',
    }) as Map;
    expect(marco['total'], 22880);
    final lojas = await get('/api/grupos', {'por': 'loja'}) as List;
    expect(lojas.first['nome'], 'Loja A');
    final preco = await get('/api/preco', {'produto': 'Gasolina Comum'}) as Map;
    expect(preco['pontos'], hasLength(2));

    // Acrescentar de novo não duplica nada.
    final outra = await post(
      '/api/planilha/gravar',
      jsonEncode({'csv': csv, 'modo': 'acrescentar'}),
    ) as Map;
    expect(outra['gravadas'], 0);
  });

  test('prévia do XML e gravação das linhas revisadas', () async {
    final previa = await post(
      '/api/xml/previa',
      jsonEncode([
        {'nome': 'n.xml', 'conteudo': xml},
      ]),
    ) as List;
    final nota = previa.single as Map;
    expect(nota['numero'], '1234');
    expect(nota['linhas'], hasLength(3));
    final linhas = [
      for (final l in nota['linhas'] as List)
        {...l as Map, 'produto': 'Revisado'},
    ];
    await post('/api/xml/gravar', jsonEncode(linhas));
    final gravadas = await compras.listarTodos();
    expect(gravadas, hasLength(3));
    expect(gravadas.first.produto, 'Revisado');
    expect(gravadas.first.data, DateTime(2026, 11, 10));

    final denovo = await post(
      '/api/xml/previa',
      jsonEncode([
        {'nome': 'n.xml', 'conteudo': xml},
      ]),
    ) as List;
    expect((denovo.single as Map)['jaExiste'], isTrue);
    final ruim = await post(
      '/api/xml/previa',
      jsonEncode([
        {'nome': 'x.xml', 'conteudo': '<a/>'},
      ]),
    ) as List;
    expect((ruim.single as Map)['erro'], isNotNull);
  });

  Future<List<Map<String, dynamic>>> previaXml(List<String> conteudos) async =>
      [
        for (final n in await post(
          '/api/xml/previa',
          jsonEncode([
            for (final (i, c) in conteudos.indexed)
              {'nome': 'nota$i.xml', 'conteudo': c},
          ]),
        ) as List)
          (n as Map).cast<String, dynamic>(),
      ];

  test('dois guardando a mesma nota: só o primeiro grava', () async {
    final linhas = (await previaXml([xml])).single['linhas'] as List;
    await post('/api/xml/gravar', jsonEncode(linhas));
    await expectLater(
      post('/api/xml/gravar', jsonEncode(linhas)),
      throwsA(isA<Exception>()),
    );
    expect(await compras.listarTodos(), hasLength(3));

    // Quem viu o aviso "já está guardada" e quis gravar assim mesmo, grava.
    final outra = (await previaXml([xml])).single;
    expect(outra['jaExiste'], isTrue);
    await post(
      '/api/xml/gravar',
      jsonEncode([
        for (final l in outra['linhas'] as List)
          {...l as Map, 'jaExiste': outra['jaExiste']},
      ]),
    );
    expect(await compras.listarTodos(), hasLength(6));
  });

  test('a mesma nota escolhida duas vezes vem marcada na segunda', () async {
    final notas = await previaXml([xml, xml]);
    expect([for (final n in notas) n['repetida']], [false, true]);
    expect([for (final n in notas) n['jaExiste']], [false, false]);
  });

  test('um arquivo ruim não derruba a prévia dos outros', () async {
    final notas = await previaXml([
      xml.substring(0, 900),
      xml.replaceFirst('3.0000</qCom>', '-3</qCom>'),
      xml,
    ]);
    expect(
      notas[0]['erro'],
      'O arquivo não é um XML ou veio cortado. Baixe a nota de novo.',
    );
    expect(notas[1]['erro'], contains('não pode ser negativa'));
    expect(notas[2]['linhas'], hasLength(3));
  });

  test('pedido que não veio da tela é recusado sem gravar nada', () async {
    for (final (caminho, corpos) in [
      ('/api/xml/previa', ['', '{}', 'null', '[1]', '[null]']),
      (
        '/api/xml/gravar',
        [
          '{}',
          'null',
          '[1]',
          '[{"produto":"X","quantidade":"dez"}]',
          '[{"produto":"X","valorUnidade":[1]}]',
          '[{"produto":"X","valorTotal":true}]',
        ],
      ),
      ('/api/planilha/gravar', ['', '[]', 'null', '"texto"', '{}']),
    ]) {
      for (final corpo in corpos) {
        await expectLater(
          post(caminho, corpo),
          throwsA(isA<Exception>()),
          reason: '$caminho com $corpo',
        );
      }
    }
    expect(await compras.listarTodos(), isEmpty);
  });

  test('planilha sem nenhuma compra não troca nem apaga nada', () async {
    await post(
      '/api/planilha/gravar',
      jsonEncode({'csv': csv, 'modo': 'acrescentar'}),
    );
    final antes = (await compras.listarTodos()).length;
    final soCabecalho = csv.split('\n').first;
    for (final pedido in [
      () => post('/api/planilha/previa', soCabecalho),
      () => post(
        '/api/planilha/gravar',
        jsonEncode({'csv': soCabecalho, 'modo': 'trocar'}),
      ),
    ]) {
      await expectLater(pedido(), throwsA(isA<Exception>()));
    }
    expect(await compras.listarTodos(), hasLength(antes));
  });

  test('apaga as cópias repetidas', () async {
    await post(
      '/api/planilha/gravar',
      jsonEncode({'csv': csv, 'modo': 'trocar'}),
    );
    await compras.adicionar([
      (await compras.listarTodos()).first.copiar(semId: true),
    ]);
    final r = await post('/api/duplicadas/apagar', '') as Map;
    expect(r['apagadas'], 1);
  });

  test('a página e a API respondem por HTTP no próprio computador', () async {
    final servidor = await painel.iniciar(porta: 0);
    addTearDown(() => servidor.close(force: true));
    final cliente = HttpClient();
    addTearDown(cliente.close);
    Future<(int, String)> pedir(String caminho) async {
      final r = await (await cliente.get(
        '127.0.0.1',
        servidor.port,
        caminho,
      )).close();
      return (r.statusCode, await utf8.decoder.bind(r).join());
    }

    final (s1, html) = await pedir('/');
    expect(s1, 200);
    expect(html, contains('Compras e notas'));
    expect(html, contains('Trazer nota'));
    // Os anos e os meses com compra entram na lista pelo compras.js.
    expect(html, contains('id="periodo"'));
    expect(html, contains('Mês passado'));
    expect(html, contains('Desde o começo'));
    expect(html, contains('Escolher as datas'));
    expect(html, isNot(contains('fonts.googleapis.com')));
    expect(html, isNot(contains('1.www.s81c.com')));
    final (s2, json) = await pedir('/api/resumo');
    expect(s2, 200);
    expect(jsonDecode(json)['linhas'], 0);
    final (s3, _) = await pedir('/api/nao-existe');
    expect(s3, 400);

    for (final caminho in [
      '/assets/painel.css',
      '/assets/compras.js',
      '/assets/ui-shell.js',
      '/assets/fonts/atkinson-hyperlegible-next-latin-400-normal.woff2',
    ]) {
      final resp = await (await cliente.get(
        '127.0.0.1',
        servidor.port,
        caminho,
      )).close();
      await resp.drain<void>();
      expect(resp.statusCode, 200, reason: 'Falhou ativo $caminho');
    }
  });
}
