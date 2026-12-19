import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/ajuda/agente_deepseek.dart';
import 'package:caderno_fazenda/ajuda/perfil_ajuda.dart';
import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:test/test.dart';

void main() {
  group('PerfilAjuda (separação e cache)', () {
    test('trabalhador e administrador têm manuais separados', () {
      final pTrab = PerfilAjuda.trabalhador.promptSistema;
      final pAdmin = PerfilAjuda.administrador.promptSistema;

      expect(pTrab, contains('MANUAL OFICIAL (TRABALHADOR)'));
      expect(pTrab, contains('Ajuda - Entrar e PIN'));
      expect(pTrab, contains('Corrigir e enviar de novo'));
      expect(pTrab, isNot(contains('Cadastrar e usar')));
      expect(pTrab, isNot(contains('bin/painel.dart')));
      expect(pTrab, isNot(contains('Aprovar mesmo assim')));

      expect(pAdmin, contains('MANUAL OFICIAL (ADMINISTRADOR)'));
      expect(pAdmin, contains('Cadastrar e usar'));
      expect(pAdmin, contains('bin/painel.dart'));
      expect(pAdmin, contains('Aprovar mesmo assim'));
      expect(pAdmin, isNot(contains('MANUAL OFICIAL (TRABALHADOR)')));
    });

    test('promptSistema é idêntico entre chamadas (cache hit estável)', () {
      expect(
        PerfilAjuda.trabalhador.promptSistema,
        equals(PerfilAjuda.trabalhador.promptSistema),
      );
      expect(
        PerfilAjuda.administrador.promptSistema,
        equals(PerfilAjuda.administrador.promptSistema),
      );
    });
  });

  group('AgenteAjuda (DeepSeek)', () {
    test('sem chave devolve fallback adequado para cada perfil', () async {
      final agente = AgenteAjuda.semChave();
      expect(agente.ativo, isFalse);

      final trab = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: 'Como entro?',
        chaveUsuario: 't1',
      );
      expect(trab.usouIa, isFalse);
      expect(trab.aviso, 'sem_chave');
      expect(trab.texto, contains('administrador'));

      final admin = await agente.responder(
        perfil: PerfilAjuda.administrador,
        pergunta: 'Como aprovo?',
        chaveUsuario: 'a1',
      );
      expect(admin.usouIa, isFalse);
      expect(admin.aviso, 'sem_chave');
      expect(admin.texto, isNot(contains('fale com o administrador')));
    });

    test('envia payload DeepSeek correto e detecta cache hit', () async {
      Uri? urlUsada;
      Map<String, String>? headersUsados;
      Map<String, Object?>? corpoUsado;

      final agente = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: 'sk-teste-falso-1234',
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (url, headers, corpo) async {
          urlUsada = url;
          headersUsados = headers;
          corpoUsado = jsonDecode(corpo) as Map<String, Object?>;
          return RespOkDeepSeek.ok(
            'Toque em "Está certo, enviar".',
            cacheHitTokens: 3200,
          );
        },
      );

      final r = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: 'Como envio a anotação?',
        chaveUsuario: 'trab-1',
        historico: const [
          MensagemHistoricoAjuda('user', 'oi 1'),
          MensagemHistoricoAjuda('assistant', 'ola 1'),
          MensagemHistoricoAjuda('user', 'oi 2'),
          MensagemHistoricoAjuda('assistant', 'ola 2'),
          MensagemHistoricoAjuda('user', 'oi 3'),
          MensagemHistoricoAjuda('assistant', 'ola 3'),
        ],
      );

      expect(r.usouIa, isTrue);
      expect(r.cacheHit, isTrue);
      expect(r.texto, 'Toque em "Está certo, enviar".');
      expect(urlUsada.toString(), endpointDeepSeekPadrao);
      expect(headersUsados?['Authorization'], 'Bearer sk-teste-falso-1234');
      expect(corpoUsado?['model'], modeloDeepSeekPadrao);
      expect(corpoUsado?['stream'], isFalse);
      expect(corpoUsado?.containsKey('user'), isFalse);

      final msgs = (corpoUsado!['messages'] as List).cast<Map>();
      // system + últimas 4 do histórico + pergunta atual = 6 mensagens
      expect(msgs, hasLength(6));
      expect(msgs.first['role'], 'system');
      expect(msgs.first['content'], PerfilAjuda.trabalhador.promptSistema);
      expect(msgs[1]['content'], 'oi 2');
      expect(msgs.last['role'], 'user');
      expect(msgs.last['content'], 'Como envio a anotação?');
    });

    test('valida pergunta vazia e pergunta longa demais', () async {
      final agente = AgenteAjuda.semChave();
      await expectLater(
        agente.responder(
          perfil: PerfilAjuda.trabalhador,
          pergunta: '   ',
          chaveUsuario: 't1',
        ),
        throwsFormatException,
      );
      await expectLater(
        agente.responder(
          perfil: PerfilAjuda.trabalhador,
          pergunta: 'a' * (tamanhoMaximoPergunta + 1),
          chaveUsuario: 't1',
        ),
        throwsFormatException,
      );
    });

    test('trata erro HTTP e timeout sem vazar chave ou corpo cru', () async {
      const chave = 'sk-segredo-nunca-vazar-9999';
      final erroHttp = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: chave,
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (_, _, _) async =>
            const RespostaHttpAjuda(500, 'stacktrace com $chave'),
      );
      final r1 = await erroHttp.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: 'Teste erro?',
        chaveUsuario: 't1',
      );
      expect(r1.usouIa, isFalse);
      expect(r1.aviso, 'http_500');
      expect(r1.texto, isNot(contains(chave)));
      expect(r1.texto, isNot(contains('stacktrace')));

      final lento = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: chave,
          endpoint: Uri.parse(endpointDeepSeekPadrao),
          timeout: const Duration(milliseconds: 20),
        ),
        enviarPost: (_, _, _) async {
          await Future<void>.delayed(const Duration(milliseconds: 120));
          return RespOkDeepSeek.ok('tarde demais');
        },
      );
      final r2 = await lento.responder(
        perfil: PerfilAjuda.administrador,
        pergunta: 'Teste timeout?',
        chaveUsuario: 'a1',
      );
      expect(r2.usouIa, isFalse);
      expect(r2.aviso, 'timeout');
    });

    test('limita chamadas por minuto por perfil/usuário', () async {
      var relogio = DateTime(2026, 12, 19, 10, 0);
      final agente = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: 'sk-teste-falso-1234',
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        agora: () => relogio,
        limitePorMinuto: 2,
        enviarPost: (_, _, _) async => RespOkDeepSeek.ok('ok'),
      );

      final r1 = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: '1?',
        chaveUsuario: 'u1',
      );
      final r2 = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: '2?',
        chaveUsuario: 'u1',
      );
      final r3 = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: '3?',
        chaveUsuario: 'u1',
      );
      // Outro usuário/perfil continua livre.
      final rAdmin = await agente.responder(
        perfil: PerfilAjuda.administrador,
        pergunta: 'admin?',
        chaveUsuario: 'u1',
      );

      expect(r1.usouIa, isTrue);
      expect(r2.usouIa, isTrue);
      expect(r3.usouIa, isFalse);
      expect(r3.aviso, 'limite');
      expect(rAdmin.usouIa, isTrue);

      relogio = relogio.add(const Duration(minutes: 2));
      final r4 = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: '4?',
        chaveUsuario: 'u1',
      );
      expect(r4.usouIa, isTrue);
    });
  });

  group('Separação nas rotas do ServidorCampo', () {
    late ServidorCampo servidor;
    late UsuarioCampo trab;
    late UsuarioCampo admin;
    late List<String> promptsRecebidos;

    setUp(() async {
      promptsRecebidos = [];
      final repos = Repositorios.memoria();
      final campo = CampoRepositoryMemoria();
      final auth = Autenticacao(
        campo,
        chaveAssinatura: 'chave-de-teste-com-mais-de-16',
        voltas: 10,
      );
      final aprovacao = AprovacaoService(
        campo,
        repos,
        parametros: () =>
            ParametrosOperacionais(toleranciaSobredosePercentual: 10),
      );
      final agente = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: 'sk-teste-falso-1234',
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (_, _, corpo) async {
          final mapa = jsonDecode(corpo) as Map<String, Object?>;
          final msgs = (mapa['messages'] as List).cast<Map>();
          promptsRecebidos.add(msgs.first['content'] as String);
          return RespOkDeepSeek.ok('Resposta de teste');
        },
      );
      trab = await auth.criarUsuario(
        nome: 'Zé',
        papel: PapelUsuario.trabalhador,
        segredo: '123456',
      );
      admin = await auth.criarUsuario(
        nome: 'Chefe',
        papel: PapelUsuario.administrador,
        segredo: 'senha-forte',
      );
      servidor = ServidorCampo(
        repos,
        campo,
        auth,
        aprovacao,
        agenteAjuda: agente,
      );
    });

    Future<String> entrar(int id, String segredo) async {
      final r = await servidor.responder(
        PedidoCampo(
          'POST',
          '/api/entrar',
          corpo: jsonEncode({'usuarioId': id, 'segredo': segredo}),
        ),
      );
      expect(r.status, 200);
      return r.novaSessao!;
    }

    test(
      'bloqueia sem sessão, separa trabalhador de admin e serve abas',
      () async {
        final paginaCel = await servidor.responder(
          const PedidoCampo('GET', '/'),
        );
        expect(paginaCel.texto, contains('id="tela-ajuda"'));
        expect(paginaCel.texto, contains('data-tela="tela-ajuda"'));

        final paginaAdmin = await servidor.responder(
          const PedidoCampo('GET', '/aprovacoes'),
        );
        expect(paginaAdmin.texto, contains('id="aba-ajuda"'));
        expect(paginaAdmin.texto, contains('id="form-admin-ajuda"'));

        final semSessaoInfo = await servidor.responder(
          const PedidoCampo('GET', '/api/ajuda/info'),
        );
        final semSessaoPost = await servidor.responder(
          PedidoCampo(
            'POST',
            '/api/ajuda',
            corpo: jsonEncode({'pergunta': 'oi'}),
          ),
        );
        expect(semSessaoInfo.status, 401);
        expect(semSessaoPost.status, 401);

        final sTrab = await entrar(trab.id!, '123456');
        final sAdmin = await entrar(admin.id!, 'senha-forte');

        // Trabalhador acessa só perfil trabalhador e toma 403 no admin.
        final infoTrab = await servidor.responder(
          PedidoCampo('GET', '/api/ajuda/info', sessao: sTrab),
        );
        expect(infoTrab.status, 200);
        expect((infoTrab.json as Map)['perfil'], 'trabalhador');

        final negadoInfo = await servidor.responder(
          PedidoCampo('GET', '/api/admin/ajuda/info', sessao: sTrab),
        );
        final negadoPost = await servidor.responder(
          PedidoCampo(
            'POST',
            '/api/admin/ajuda',
            sessao: sTrab,
            corpo: jsonEncode({'pergunta': 'como aprovo?'}),
          ),
        );
        expect(negadoInfo.status, 403);
        expect(negadoPost.status, 403);

        final respTrab = await servidor.responder(
          PedidoCampo(
            'POST',
            '/api/ajuda',
            sessao: sTrab,
            corpo: jsonEncode({'pergunta': 'como uso Outro?'}),
          ),
        );
        expect(respTrab.status, 200);
        expect((respTrab.json as Map)['perfil'], 'trabalhador');
        expect(
          promptsRecebidos.last,
          equals(PerfilAjuda.trabalhador.promptSistema),
        );

        // Admin na rota /api/admin/ajuda recebe perfil administrador.
        final respAdmin = await servidor.responder(
          PedidoCampo(
            'POST',
            '/api/admin/ajuda',
            sessao: sAdmin,
            corpo: jsonEncode({'pergunta': 'como resolvo caixa amarela?'}),
          ),
        );
        expect(respAdmin.status, 200);
        expect((respAdmin.json as Map)['perfil'], 'administrador');
        expect(
          promptsRecebidos.last,
          equals(PerfilAjuda.administrador.promptSistema),
        );

        // Mesmo um admin chamando /api/ajuda (rota do celular) recebe só o
        // perfil trabalhador.
        final adminNaRotaCel = await servidor.responder(
          PedidoCampo(
            'POST',
            '/api/ajuda',
            sessao: sAdmin,
            corpo: jsonEncode({'pergunta': 'onde fica Meus?'}),
          ),
        );
        expect(adminNaRotaCel.status, 200);
        expect((adminNaRotaCel.json as Map)['perfil'], 'trabalhador');
        expect(
          promptsRecebidos.last,
          equals(PerfilAjuda.trabalhador.promptSistema),
        );
      },
    );
  });

  group('Aba e rota de ajuda no Painel do escritório', () {
    late ServidorPainel painel;
    late HttpClient cliente;
    late List<String> promptsRecebidos;

    setUp(() async {
      promptsRecebidos = [];
      final repos = Repositorios.memoria();
      final statusBanco = ResultadoInicializacaoBanco(
        repositorios: repos,
        modo: ModoConexaoBanco.mysqlOfflineFallback,
        mensagemStatus: 'Teste em memória',
        instrucaoReconexao: '',
      );
      final agente = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: 'sk-teste-falso-1234',
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (_, _, corpo) async {
          final mapa = jsonDecode(corpo) as Map<String, Object?>;
          final msgs = (mapa['messages'] as List).cast<Map>();
          promptsRecebidos.add(msgs.first['content'] as String);
          return RespOkDeepSeek.ok('Use a aba Cadastros.');
        },
      );
      painel = ServidorPainel(statusBanco, agenteAjuda: agente);
      await painel.iniciar(porta: 0);
      cliente = HttpClient();
    });

    tearDown(() async {
      cliente.close(force: true);
      await painel.fechar();
    });

    test(
      'serve aba Ajuda e POST /api/ajuda usa perfil administrador',
      () async {
        final base = Uri.parse(painel.url!);
        final htmlReq = await cliente.getUrl(
          base.replace(queryParameters: {'aba': 'ajuda'}),
        );
        final htmlRes = await htmlReq.close();
        final html = await utf8.decoder.bind(htmlRes).join();
        expect(htmlRes.statusCode, 200);
        expect(html, contains('Ajuda do Administrador'));
        expect(html, contains('id="form-painel-ajuda"'));
        expect(html, contains('IA DeepSeek ativa'));

        final infoReq = await cliente.getUrl(base.resolve('/api/ajuda/info'));
        final infoRes = await infoReq.close();
        final info = jsonDecode(await utf8.decoder.bind(infoRes).join()) as Map;
        expect(infoRes.statusCode, 200);
        expect(info['perfil'], 'administrador');
        expect(info['ativo'], isTrue);

        final postReq = await cliente.postUrl(base.resolve('/api/ajuda'));
        postReq.headers.contentType = ContentType.json;
        postReq.write(jsonEncode({'pergunta': 'Como libero PIN?'}));
        final postRes = await postReq.close();
        final corpo =
            jsonDecode(await utf8.decoder.bind(postRes).join()) as Map;
        expect(postRes.statusCode, 200);
        expect(corpo['perfil'], 'administrador');
        expect(corpo['resposta'], 'Use a aba Cadastros.');
        expect(
          promptsRecebidos.single,
          equals(PerfilAjuda.administrador.promptSistema),
        );

        // Pedido vindo de outro site continua bloqueado com 403.
        final csrfReq = await cliente.postUrl(base.resolve('/api/ajuda'));
        csrfReq.headers
          ..contentType = ContentType.json
          ..set('origin', 'https://outro-site.example');
        csrfReq.write(jsonEncode({'pergunta': 'teste'}));
        final csrfRes = await csrfReq.close();
        await csrfRes.drain<void>();
        expect(csrfRes.statusCode, 403);
      },
    );
  });
}

class RespOkDeepSeek {
  static RespostaHttpAjuda ok(String conteudo, {int cacheHitTokens = 0}) {
    return RespostaHttpAjuda(
      200,
      jsonEncode({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': conteudo},
          },
        ],
        'usage': {'prompt_cache_hit_tokens': cacheHitTokens},
      }),
    );
  }
}
