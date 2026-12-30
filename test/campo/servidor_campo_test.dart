import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/memoria/repositorios_memoria.dart';
import 'package:test/test.dart';

import 'ajuda_campo.dart';

void main() {
  late Directory pastaLogs;
  late String caminhoLogOriginal;
  late AmbienteCampo a;

  setUp(() async {
    pastaLogs = Directory.systemTemp.createTempSync('servidor_campo_logs_');
    caminhoLogOriginal = RegistroSeguranca.caminho;
    RegistroSeguranca.caminho = '${pastaLogs.path}/logs/seguranca.log';
    a = await AmbienteCampo.criar();
  });

  tearDown(() {
    RegistroSeguranca.caminho = caminhoLogOriginal;
    pastaLogs.deleteSync(recursive: true);
  });

  Future<String> entrar(int id, String segredo) async {
    final r = await a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/entrar',
        corpo: jsonEncode({'usuarioId': id, 'segredo': segredo}),
      ),
    );
    expect(r.status, 200);
    return r.novaSessao!;
  }

  Map<String, Object?> lancamentoJson({String codigo = 'codigo-api-0001'}) => {
    'codigo': codigo,
    'data': '2026-12-11',
    'operacaoId': a.dados.operacao.id,
    'aplicadorId': a.dados.drone.id,
    'talhaoIds': [a.dados.chico1.id],
    'itens': [
      {'insumoId': a.dados.orkestra.id, 'quantidade': '1,5', 'unidade': 'L'},
    ],
    'tanques': null,
    'horasAteChuva': null,
    'observacao': '<script>alert(1)</script>',
  };

  test(
    'serve a tela do celular, a de aprovações, o CSS e os scripts',
    () async {
      final celular = await a.servidor.responder(const PedidoCampo('GET', '/'));
      expect(celular.texto, contains('id="form-aplicacao"'));
      expect(celular.texto, contains('<title>Anotar serviço | SystemAgro<'));
      final admin = await a.servidor.responder(
        const PedidoCampo('GET', '/aprovacoes'),
      );
      expect(admin.texto, contains('id="lista"'));
      expect(admin.texto, contains('<title>Aprovações do campo | SystemAgro<'));
      // A página pede o arquivo com a versão no nome; o nome puro também abre,
      // para quem ainda tem a página de antes.
      final pedidos = [
        for (final pagina in [celular, admin])
          for (final m in RegExp(
            r'(?:href|src)="([a-z]+\.[0-9a-f]{8}\.(?:css|js))"',
          ).allMatches(pagina.texto!))
            '/${m.group(1)}',
      ];
      expect(pedidos, hasLength(4));
      for (final caminho in [
        ...pedidos,
        '/campo.css',
        '/celular.js',
        '/aprovacoes.js',
      ]) {
        final r = await a.servidor.responder(PedidoCampo('GET', caminho));
        expect(r.status, 200, reason: caminho);
        expect(r.texto, isNotEmpty, reason: caminho);
      }
    },
  );

  test('sem sessão, a API pede para entrar', () async {
    final r = await a.servidor.responder(
      const PedidoCampo('GET', '/api/cadastro'),
    );
    expect(r.status, 401);
  });

  test(
    'POST precisa ser JSON (proteção contra formulário de outro site)',
    () async {
      final sessao = await entrar(a.trabalhador.id!, '123456');
      final r = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/lancamentos',
          sessao: sessao,
          corpo: 'codigo=x',
          tipoConteudo: 'application/x-www-form-urlencoded',
        ),
      );
      expect(r.status, 415);
    },
  );

  test('trabalhador envia e vê o próprio lançamento pendente', () async {
    final sessao = await entrar(a.trabalhador.id!, '123456');
    final r = await a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/lancamentos',
        sessao: sessao,
        corpo: jsonEncode(lancamentoJson()),
      ),
    );
    expect(r.status, 200, reason: '${r.json}');
    expect((r.json as Map)['situacao'], 'pendente');

    final meus = await a.servidor.responder(
      PedidoCampo('GET', '/api/lancamentos/meus', sessao: sessao),
    );
    expect(meus.json, hasLength(1));
    expect(await a.repos.aplicacoes.listarTodos(), isEmpty);
  });

  test(
    'Meus traz tanques, chuva e observação (para "Corrigir e enviar de novo")',
    () async {
      final sessao = await entrar(a.trabalhador.id!, '123456');
      final r = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/lancamentos',
          sessao: sessao,
          corpo: jsonEncode({
            ...lancamentoJson(),
            'tanques': 3,
            'horasAteChuva': 2.5,
            'observacao': 'conferir a bomba',
          }),
        ),
      );
      expect(r.status, 200, reason: '${r.json}');
      final meus = await a.servidor.responder(
        PedidoCampo('GET', '/api/lancamentos/meus', sessao: sessao),
      );
      final l = (meus.json as List).single as Map;
      expect(l['tanques'], 3);
      expect(l['horasAteChuva'], 2.5);
      expect(l['observacao'], 'conferir a bomba');
    },
  );

  test('dado errado volta 400 com mensagem', () async {
    final sessao = await entrar(a.trabalhador.id!, '123456');
    final r = await a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/lancamentos',
        sessao: sessao,
        corpo: jsonEncode({...lancamentoJson(), 'talhaoIds': <int>[]}),
      ),
    );
    expect(r.status, 400);
    expect((r.json as Map)['erro'], contains('talhão'));
  });

  test('trabalhador não acessa a fila do administrador', () async {
    final sessao = await entrar(a.trabalhador.id!, '123456');
    final r = await a.servidor.responder(
      PedidoCampo('GET', '/api/admin/lancamentos', sessao: sessao),
    );
    expect(r.status, 403);
  });

  test('administrador vê a fila, aprova e recusa', () async {
    final trab = await entrar(a.trabalhador.id!, '123456');
    for (final codigo in ['codigo-api-0001', 'codigo-api-0002']) {
      await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/lancamentos',
          sessao: trab,
          corpo: jsonEncode(lancamentoJson(codigo: codigo)),
        ),
      );
    }
    final admin = await entrar(a.admin.id!, 'senha-forte');
    final fila = await a.servidor.responder(
      PedidoCampo('GET', '/api/admin/lancamentos', sessao: admin),
    );
    final lista = fila.json as List;
    expect(lista, hasLength(2));
    expect((lista.first as Map)['autor'], 'Zé');

    final aprovar = await a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/lancamentos/1/aprovar',
        sessao: admin,
        corpo: jsonEncode({'taxa': '120'}),
      ),
    );
    expect(aprovar.status, 200, reason: '${aprovar.json}');
    expect((aprovar.json as Map)['aplicacaoId'], isNotNull);

    final recusar = await a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/lancamentos/2/recusar',
        sessao: admin,
        corpo: jsonEncode({'motivo': 'repetido'}),
      ),
    );
    expect(recusar.status, 200);
    expect(await a.repos.aplicacoes.listarTodos(), hasLength(1));
  });

  test('pelo HTTP de verdade: cookie seguro e cabeçalhos de proteção', () async {
    await a.servidor.iniciar(porta: 0);
    addTearDown(a.servidor.fechar);
    final cliente = HttpClient();
    addTearDown(cliente.close);
    final base = 'http://127.0.0.1:${a.servidor.porta}';

    final pagina = await (await cliente.getUrl(Uri.parse('$base/'))).close();
    await pagina.drain<void>();
    expect(pagina.headers.value('content-security-policy'), contains("'self'"));
    expect(pagina.headers.value('x-frame-options'), 'DENY');

    // O servidor do celular sozinho também entrega as fontes das telas.
    final fonte = await (await cliente.getUrl(
      Uri.parse(
        '$base/assets/fonts/atkinson-hyperlegible-next-latin-400-normal.woff2',
      ),
    )).close();
    final bytesFonte = <int>[
      for (final pedaco in await fonte.toList()) ...pedaco,
    ];
    expect(fonte.statusCode, 200);
    expect(fonte.headers.contentType?.mimeType, 'font/woff2');
    expect(String.fromCharCodes(bytesFonte.take(4)), 'wOF2');
    // Só sai o que está na lista de arquivos fixos: endereço inventado não
    // chega a outro arquivo do disco.
    for (final inventado in ['nao-existe.css', '..%2Fservidor_painel.dart']) {
      final r = await (await cliente.getUrl(
        Uri.parse('$base/assets/$inventado'),
      )).close();
      await r.drain<void>();
      expect(r.statusCode, 404, reason: inventado);
    }

    final req = await cliente.postUrl(Uri.parse('$base/api/entrar'));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'usuarioId': a.trabalhador.id, 'segredo': '123456'}));
    final res = await req.close();
    await res.drain<void>();
    final cookie = res.headers[HttpHeaders.setCookieHeader]!.singleWhere(
      (c) => c.startsWith('$cookieSessao='),
    );
    expect(cookie, contains('HttpOnly'));
    expect(cookie, contains('SameSite=Strict'));

    final outroSite = await cliente.postUrl(Uri.parse('$base/api/sair'));
    outroSite.headers
      ..contentType = ContentType.json
      ..set('origin', 'https://site-mau.example');
    outroSite.write('{}');
    final bloqueado = await outroSite.close();
    await bloqueado.drain<void>();
    expect(bloqueado.statusCode, 403);
  });

  test('cadastro retorna áreas com talhões e aceita múltiplos equipamentos no lançamento', () async {
    final admin = await entrar(a.admin.id!, 'senha-forte');
    final trab = await entrar(a.trabalhador.id!, '123456');

    final eq2 = await a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/cadastros/aplicador',
        sessao: admin,
        corpo: jsonEncode({
          'tipo': 'bomba costal',
          'modelo': 'Jacto PJH',
          'capacidadeLitros': 20,
        }),
      ),
    );
    expect(eq2.status, 200);
    final eq2Id = (eq2.json as Map)['id'] as int;

    final cad = await a.servidor.responder(
      PedidoCampo('GET', '/api/cadastro', sessao: trab),
    );
    expect(cad.status, 200);
    final mapa = cad.json as Map<String, Object?>;
    expect(mapa['areas'], isNotEmpty);
    final primeiroTalhao = (mapa['talhoes'] as List).first as Map;
    expect(primeiroTalhao['areaId'], a.dados.sede.id);
    expect(primeiroTalhao['area'], 'Sede');

    final envio = await a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/lancamentos',
        sessao: trab,
        corpo: jsonEncode({
          ...lancamentoJson(codigo: 'codigo-multi-0001'),
          'aplicadorIds': [a.dados.drone.id, eq2Id],
        }),
      ),
    );
    expect(envio.status, 200);

    final meus = await a.servidor.responder(
      PedidoCampo('GET', '/api/lancamentos/meus', sessao: trab),
    );
    final item = (meus.json as List).single as Map;
    expect(item['aplicadorIds'], [a.dados.drone.id, eq2Id]);

    final fila = await a.servidor.responder(
      PedidoCampo('GET', '/api/admin/lancamentos', sessao: admin),
    );
    final detalhe = (fila.json as List).single as Map;
    expect(detalhe['aplicadorIds'], [a.dados.drone.id, eq2Id]);
  });

  test('quem não é do campo não aparece na lista de quem anota', () async {
    final admin = await entrar(a.admin.id!, 'senha-forte');
    final trab = await entrar(a.trabalhador.id!, '123456');
    for (final p in [
      PessoaEquipe(nome: 'Ana do Campo'),
      PessoaEquipe(nome: 'Cida do Escritório', doCampo: false),
      PessoaEquipe(nome: 'Bento que Saiu', ativo: false),
      // O próprio trabalhador continua podendo se marcar.
      PessoaEquipe(
        nome: 'Zé',
        doCampo: false,
        usuarioCampoId: a.trabalhador.id,
      ),
    ]) {
      await a.repos.pessoas.salvar(p);
    }

    Future<List<Object?>> nomes(String sessao) async {
      final cad = await a.servidor.responder(
        PedidoCampo('GET', '/api/cadastro', sessao: sessao),
      );
      return [
        for (final p in (cad.json as Map)['pessoas'] as List)
          (p as Map)['nome'],
      ];
    }

    final dele = await nomes(trab);
    expect(dele, containsAll(['Ana do Campo', 'Zé']));
    expect(dele, isNot(contains('Cida do Escritório')));
    expect(dele, isNot(contains('Bento que Saiu')));
    // Quem aprova pode precisar pôr qualquer pessoa num serviço.
    expect(await nomes(admin), contains('Cida do Escritório'));
  });

  test('como a pessoa recebe não vai para o celular do trabalhador', () async {
    await a.repos.pessoas.salvar(
      PessoaEquipe(
        nome: 'Elias só CLT',
        soClt: true,
        observacao: 'Recado do escritório',
        chavePix: 'elias@example.com',
      ),
    );
    await a.repos.pessoas.salvar(
      PessoaEquipe(
        nome: 'Davi Diarista',
        vinculo: VinculoPessoa.diarista,
        valorDiaria: 137.41,
      ),
    );
    final trab = await entrar(a.trabalhador.id!, '123456');
    final admin = await entrar(a.admin.id!, 'senha-forte');
    Future<String> cadastro(String sessao) async => jsonEncode(
      (await a.servidor.responder(
        PedidoCampo('GET', '/api/cadastro', sessao: sessao),
      )).json,
    );
    final dele = await cadastro(trab);
    expect(dele, contains('Elias só CLT'));
    expect(dele, isNot(contains('soClt')));
    // A tela de aprovar usa para não somar o que não vai ser pago.
    final doAdmin = await cadastro(admin);
    expect(doAdmin, contains('"soClt":true'));
    for (final corpo in [dele, doAdmin]) {
      expect(corpo, isNot(contains('137.41')));
      expect(corpo, isNot(contains('Recado do escritório')));
      expect(corpo, isNot(contains('elias@example.com')));
    }
  });

  test(
    'administrador cadastra itens para o trabalhador e trabalhador é bloqueado',
    () async {
      final trab = await entrar(a.trabalhador.id!, '123456');
      final negado = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/cadastros/area',
          sessao: trab,
          corpo: jsonEncode({'nome': 'Área Proibida'}),
        ),
      );
      expect(negado.status, 403);

      final admin = await entrar(a.admin.id!, 'senha-forte');

      final rArea = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/cadastros/area',
          sessao: admin,
          corpo: jsonEncode({'nome': 'Bela Vista'}),
        ),
      );
      expect(rArea.status, 200);
      final areaId = (rArea.json as Map)['id'] as int;

      final rTalhao = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/cadastros/talhao',
          sessao: admin,
          corpo: jsonEncode({
            'areaId': areaId,
            'nome': 'Encosta 1',
            'hectares': '4,2',
          }),
        ),
      );
      expect(rTalhao.status, 200);

      final rOp = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/cadastros/operacao',
          sessao: admin,
          corpo: jsonEncode({'nome': 'Aplicação foliar'}),
        ),
      );
      expect(rOp.status, 200);

      final rInsumo = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/cadastros/insumo',
          sessao: admin,
          corpo: jsonEncode({
            'nome': 'Priori Xtra',
            'tipo': 'Fungicida',
            'marca': 'Syngenta',
          }),
        ),
      );
      expect(rInsumo.status, 200);

      final rTrab = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/cadastros/trabalhador',
          sessao: admin,
          corpo: jsonEncode({'nome': 'João da Roça', 'pin': '258014'}),
        ),
      );
      expect(rTrab.status, 200);

      final dup = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/cadastros/area',
          sessao: admin,
          corpo: jsonEncode({'nome': 'Bela Vista'}),
        ),
      );
      expect(dup.status, 400);

      final cad = await a.servidor.responder(
        PedidoCampo('GET', '/api/cadastro', sessao: trab),
      );
      final mapa = cad.json as Map<String, Object?>;
      expect(
        (mapa['areas'] as List).map((e) => (e as Map)['nome']),
        contains('Bela Vista'),
      );
      expect(
        (mapa['talhoes'] as List).map((e) => (e as Map)['nome']),
        contains('Encosta 1'),
      );
      expect(
        (mapa['operacoes'] as List).map((e) => (e as Map)['nome']),
        contains('Aplicação foliar'),
      );
      expect(
        (mapa['insumos'] as List).map((e) => (e as Map)['nome']),
        contains('Priori Xtra'),
      );

      final pessoas = await a.servidor.responder(
        const PedidoCampo('GET', '/api/pessoas'),
      );
      expect(
        (pessoas.json as List).map((e) => (e as Map)['nome']),
        contains('João da Roça'),
      );
    },
  );

  test(
    'banco fora do ar: 503, para o celular guardar e mandar depois',
    () async {
      final sessao = await entrar(a.trabalhador.id!, '123456');
      (a.repos.talhoes as TalhaoRepositoryMemoria).bancoIndisponivel = true;

      final r = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/lancamentos',
          sessao: sessao,
          corpo: jsonEncode(lancamentoJson(codigo: 'codigo-sem-banco')),
        ),
      );
      expect(r.status, 503, reason: '${r.json}');
      expect((r.json as Map)['erro'], contains('guardado no celular'));

      // Só a anotação fica no celular: quem cadastra tem de tentar de novo.
      (a.repos.areas as AreaRepositoryMemoria).bancoIndisponivel = true;
      final cadastro = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/cadastros/area',
          sessao: await entrar(a.admin.id!, 'senha-forte'),
          corpo: jsonEncode({'nome': 'Sem banco'}),
        ),
      );
      expect(cadastro.status, 503, reason: '${cadastro.json}');
      expect((cadastro.json as Map)['erro'], semConexaoComOBanco);
      (a.repos.areas as AreaRepositoryMemoria).bancoIndisponivel = false;

      // O banco voltou: o mesmo lançamento entra normalmente.
      (a.repos.talhoes as TalhaoRepositoryMemoria).bancoIndisponivel = false;
      final deNovo = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/lancamentos',
          sessao: sessao,
          corpo: jsonEncode(lancamentoJson(codigo: 'codigo-sem-banco')),
        ),
      );
      expect(deNovo.status, 200, reason: '${deNovo.json}');
    },
  );

  test('cadastro e troca de PIN registram conta_criada e pin_trocado com por, por_id e ip', () async {
    final arquivoLog = File(RegistroSeguranca.caminho);
    if (arquivoLog.existsSync()) {
      arquivoLog.deleteSync();
    }
    final admin = await entrar(a.admin.id!, 'senha-forte');

    final rCriar = await a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/cadastros/trabalhador',
        sessao: admin,
        origem: '10.0.0.5',
        corpo: jsonEncode({'nome': 'Maria', 'pin': '246810'}),
      ),
    );
    expect(rCriar.status, 200, reason: '${rCriar.json}');
    final mariaId = (rCriar.json as Map)['id'] as int;

    final rTrocar = await a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/cadastros/trocar-pin',
        sessao: admin,
        origem: '10.0.0.6',
        corpo: jsonEncode({'usuarioId': mariaId, 'pin': '135791'}),
      ),
    );
    expect(rTrocar.status, 200, reason: '${rTrocar.json}');

    final bruto = arquivoLog.readAsStringSync();
    expect(bruto, isNot(contains('246810')));
    expect(bruto, isNot(contains('135791')));
    expect(bruto, isNot(contains('senha-forte')));
    expect(bruto, isNot(contains(admin)));

    final eventos = [
      for (final linha in LineSplitter.split(bruto))
        jsonDecode(linha) as Map<String, Object?>,
    ];
    expect(eventos, hasLength(3));
    expect(eventos[0]['evento'], 'login_ok');
    expect(eventos[1], {
      'quando': a.agora.toUtc().toIso8601String(),
      'origem': 'systemagro-campo',
      'evento': 'conta_criada',
      'usuario_id': mariaId,
      'usuario': 'Maria',
      'papel': 'trabalhador',
      'por_id': a.admin.id,
      'por': 'Chefe',
      'ip': '10.0.0.5',
    });
    expect(eventos[2], {
      'quando': a.agora.toUtc().toIso8601String(),
      'origem': 'systemagro-campo',
      'evento': 'pin_trocado',
      'usuario_id': mariaId,
      'usuario': 'Maria',
      'papel': 'trabalhador',
      'por_id': a.admin.id,
      'por': 'Chefe',
      'ip': '10.0.0.6',
    });
  });

  test('proteção HTTP: Origin case-insensitive, Sec-Fetch-Site e Host local', () async {
    await a.servidor.iniciar(porta: 0);
    addTearDown(a.servidor.fechar);
    final cliente = HttpClient();
    addTearDown(cliente.close);
    final porta = a.servidor.porta!;
    final base = 'http://127.0.0.1:$porta';

    // Origin com caixa diferente do Host (mesma origem) deve passar.
    final reqMesma = await cliente.postUrl(Uri.parse('$base/api/sair'));
    reqMesma.headers
      ..contentType = ContentType.json
      ..set(HttpHeaders.hostHeader, 'LOCALHOST:$porta')
      ..set('origin', 'http://localhost:$porta');
    reqMesma.write('{}');
    final resMesma = await reqMesma.close();
    await resMesma.drain<void>();
    expect(resMesma.statusCode, 200);

    // Sec-Fetch-Site cross-site sem Origin deve ser bloqueado.
    final reqCross = await cliente.postUrl(Uri.parse('$base/api/sair'));
    reqCross.headers
      ..contentType = ContentType.json
      ..set('sec-fetch-site', 'cross-site');
    reqCross.write('{}');
    final resCross = await reqCross.close();
    await resCross.drain<void>();
    expect(resCross.statusCode, 403);

    // Host fora da allowlist no modo isolado local deve ser recusado (DNS rebinding).
    final reqRebind = await cliente.getUrl(Uri.parse('$base/api/pessoas'));
    reqRebind.headers.set(HttpHeaders.hostHeader, 'evil.example:$porta');
    final resRebind = await reqRebind.close();
    await resRebind.drain<void>();
    expect(resRebind.statusCode, 403);

    // Fontes também respeitam validação de Host no modo isolado.
    final reqFonte = await cliente.getUrl(
      Uri.parse(
        '$base/assets/fonts/atkinson-hyperlegible-next-latin-400-normal.woff2',
      ),
    );
    reqFonte.headers.set(HttpHeaders.hostHeader, 'evil.example:$porta');
    final resFonte = await reqFonte.close();
    await resFonte.drain<void>();
    expect(resFonte.statusCode, 403);
    expect(
      resFonte.headers.value('content-security-policy'),
      contains("form-action 'self'"),
    );
  });

  test('cadastro de pessoa recusa nome que não seja texto JSON', () async {
    final adminSessao = await entrar(a.admin.id!, 'senha-forte');
    final r = await a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/cadastros/pessoa',
        sessao: adminSessao,
        corpo: jsonEncode({
          'nome': ['a'],
          'vinculo': 'fixo',
        }),
      ),
    );
    expect(r.status, 400);
  });

  test(
    'enviadoEm vem em UTC com Z e número BR com milhar é aceito corretamente',
    () async {
      final trab = await entrar(a.trabalhador.id!, '123456');
      final r = await a.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/lancamentos',
          sessao: trab,
          corpo: jsonEncode({
            ...lancamentoJson(codigo: 'codigo-milhar-0001'),
            'itens': [
              {
                'insumoId': a.dados.orkestra.id,
                'quantidade': '1.200',
                'unidade': 'mL',
              },
            ],
          }),
        ),
      );
      expect(r.status, 200, reason: '${r.json}');
      final meus = await a.servidor.responder(
        PedidoCampo('GET', '/api/lancamentos/meus', sessao: trab),
      );
      final item = (meus.json as List).single as Map;
      expect((item['itens'] as List).single['quantidade'], 1200.0);
      expect(item['enviadoEm'].toString(), endsWith('Z'));
    },
  );
}
