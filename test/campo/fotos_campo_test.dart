import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/campo/fotos_campo.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:test/test.dart';

import 'ajuda_campo.dart';

Uint8List _jpeg({int tamanho = 64}) {
  final b = Uint8List(tamanho);
  b[0] = 0xFF;
  b[1] = 0xD8;
  b[2] = 0xFF;
  b[3] = 0xE0;
  for (var i = 4; i < tamanho; i++) {
    b[i] = i % 251;
  }
  return b;
}

Uint8List _png() => Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0,
  0,
  0,
  1,
]);

Uint8List _webp() =>
    Uint8List.fromList(latin1.encode('RIFF\x10\x00\x00\x00WEBP'));

Uint8List _pdf() => Uint8List.fromList(latin1.encode('%PDF-1.4\n'));

Uint8List _svg() => Uint8List.fromList(utf8.encode('<svg xmlns="x"></svg>'));

class _FotosBancoFora implements FotosCampoRepository {
  @override
  Future<FotoCampo?> buscarPorCodigo(String codigo) => _falhar();

  @override
  Future<FotoCampo?> buscarPorId(int id) => _falhar();

  @override
  Future<FotoCampo?> gravarConteudo({
    required String codigo,
    required int usuarioId,
    required Uint8List bytes,
    DateTime? agora,
  }) => _falhar();

  @override
  Future<Uint8List?> lerConteudo(int id) => _falhar();

  @override
  Future<Map<int, List<FotoCampo>>> listarPorLancamentos(
    Iterable<int> lancamentoIds,
  ) => _falhar();

  Never _falhar() => throw PersistenciaException(
    'gravar foto',
    causa: const SocketException('Connection refused'),
  );
}

Future<Map<String, Object?>> _pedidoLancamento(
  AmbienteCampo amb, {
  required String codigo,
  Object? fotos,
  bool incluirFotos = true,
}) async => {
  'codigo': codigo,
  'data': '2026-12-11',
  'operacaoId': amb.dados.operacao.id,
  'aplicadorIds': [amb.dados.drone.id],
  'talhaoIds': [amb.dados.chico1.id],
  'itens': [
    {'insumoId': amb.dados.orkestra.id, 'quantidade': 1.5, 'unidade': 'L'},
  ],
  if (incluirFotos) 'fotos': fotos,
};

void main() {
  group('validação de fotos no domínio', () {
    test('aceita 0, 1 e 3 códigos válidos e remove espaços', () async {
      final amb = await AmbienteCampo.criar();
      final vazio = amb.lancamento(codigo: 'lanc-foto-00');
      expect(vazio.codigosFotos, isEmpty);

      final tres = LancamentoCampo(
        codigo: 'lanc-foto-03',
        usuarioId: amb.trabalhador.id!,
        data: DateTime(2026, 12, 11),
        operacaoId: amb.dados.operacao.id,
        aplicadorId: amb.dados.drone.id,
        talhaoIds: [amb.dados.chico1.id!],
        itens: [
          ItemLancamento(
            insumoId: amb.dados.orkestra.id,
            quantidade: 1,
            unidade: 'L',
          ),
        ],
        codigosFotos: [' foto-a ', 'foto-b', 'foto_c'],
        enviadoEm: amb.agora,
      );
      expect(tres.codigosFotos, ['foto-a', 'foto-b', 'foto_c']);
    });

    test('recusa mais de 3 fotos, vazio, grande e repetido', () async {
      final amb = await AmbienteCampo.criar();
      LancamentoCampo criar(List<String> fotos) => LancamentoCampo(
        codigo: 'lanc-foto-inv',
        usuarioId: amb.trabalhador.id!,
        data: DateTime(2026, 12, 11),
        operacaoId: amb.dados.operacao.id,
        aplicadorId: amb.dados.drone.id,
        talhaoIds: [amb.dados.chico1.id!],
        itens: [
          ItemLancamento(
            insumoId: amb.dados.orkestra.id,
            quantidade: 1,
            unidade: 'L',
          ),
        ],
        codigosFotos: fotos,
        enviadoEm: amb.agora,
      );
      expect(
        () => criar(['f1', 'f2', 'f3', 'f4']),
        throwsA(isA<DadoInvalidoException>()),
      );
      expect(() => criar(['  ']), throwsA(isA<DadoInvalidoException>()));
      expect(() => criar(['a' * 65]), throwsA(isA<DadoInvalidoException>()));
      expect(
        () => criar(['foto-1', 'FOTO-1']),
        throwsA(isA<DadoInvalidoException>()),
      );
    });

    test('validarBytesFotoCampo aceita só JPEG, PNG e WebP até 3 MB', () {
      expect(validarBytesFotoCampo(_jpeg()).mime, 'image/jpeg');
      expect(validarBytesFotoCampo(_png()).mime, 'image/png');
      expect(validarBytesFotoCampo(_webp()).mime, 'image/webp');
      expect(
        () => validarBytesFotoCampo(Uint8List(0)),
        throwsA(isA<DadoInvalidoException>()),
      );
      expect(
        () => validarBytesFotoCampo(_pdf()),
        throwsA(isA<DadoInvalidoException>()),
      );
      expect(
        () => validarBytesFotoCampo(_svg()),
        throwsA(isA<DadoInvalidoException>()),
      );
      expect(
        () => validarBytesFotoCampo(Uint8List.fromList(utf8.encode('oi'))),
        throwsA(isA<DadoInvalidoException>()),
      );
      expect(
        () => validarBytesFotoCampo(_jpeg(tamanho: tamanhoMaximoFotoCampo + 1)),
        throwsA(isA<DadoInvalidoException>()),
      );
    });
  });

  group('API de fotos do celular', () {
    late AmbienteCampo amb;
    late String sessaoDono;
    late String sessaoOutro;
    late String sessaoAdmin;

    setUp(() async {
      amb = await AmbienteCampo.criar();
      await amb.auth.criarUsuario(
        nome: 'Outro',
        papel: PapelUsuario.trabalhador,
        segredo: '654321',
      );
      sessaoDono = await amb.auth.entrar(amb.trabalhador.id!, '123456');
      final outro = (await amb.campo.listarUsuarios()).firstWhere(
        (u) => u.nome == 'Outro',
      );
      sessaoOutro = await amb.auth.entrar(outro.id!, '654321');
      sessaoAdmin = await amb.auth.entrar(amb.admin.id!, 'senha-forte');
    });

    test(
      'dono envia, duplicata responde 200 sem duplicar e admin vê',
      () async {
        final envio = await amb.servidor.responder(
          PedidoCampo(
            'POST',
            '/api/lancamentos',
            sessao: sessaoDono,
            corpo: jsonEncode(
              await _pedidoLancamento(
                amb,
                codigo: 'cod-fotos-ok-01',
                fotos: ['foto-ok-1', 'foto-ok-2'],
              ),
            ),
          ),
        );
        expect(envio.status, 200);

        // Antes da chegada, ambos aparecem como pendentes.
        final antes = await amb.servidor.responder(
          PedidoCampo('GET', '/api/lancamentos/meus', sessao: sessaoDono),
        );
        final meuAntes = (antes.json! as List).first as Map<String, Object?>;
        expect((meuAntes['fotos'] as Map)['faltam'], 2);

        // Outro trabalhador não consegue enviar para o código alheio (404).
        final intruso = await amb.servidor.responder(
          PedidoCampo(
            'POST',
            '/api/lancamentos/foto',
            parametros: {'codigo': 'foto-ok-1'},
            corpoBytes: _jpeg(),
            tipoConteudo: 'image/jpeg',
            sessao: sessaoOutro,
          ),
        );
        expect(intruso.status, 404);

        // Código não anunciado também responde 404.
        final desconhecido = await amb.servidor.responder(
          PedidoCampo(
            'POST',
            '/api/lancamentos/foto',
            parametros: {'codigo': 'nao-anunciada'},
            corpoBytes: _jpeg(),
            tipoConteudo: 'image/jpeg',
            sessao: sessaoDono,
          ),
        );
        expect(desconhecido.status, 404);

        // Sem sessão: 401.
        final semSessao = await amb.servidor.responder(
          PedidoCampo(
            'POST',
            '/api/lancamentos/foto',
            parametros: {'codigo': 'foto-ok-1'},
            corpoBytes: _jpeg(),
            tipoConteudo: 'image/jpeg',
          ),
        );
        expect(semSessao.status, 401);

        // Upload real em PNG disfarçado com tipo genérico.
        final png = _png();
        final sub = await amb.servidor.responder(
          PedidoCampo(
            'POST',
            '/api/lancamentos/foto',
            parametros: {'codigo': 'foto-ok-1'},
            corpoBytes: png,
            tipoConteudo: 'application/octet-stream',
            sessao: sessaoDono,
          ),
        );
        expect(sub.status, 200);
        final fotoId = (sub.json! as Map)['id'] as int;

        // Reenvio duplicado devolve 200 e mantém os bytes originais.
        final dup = await amb.servidor.responder(
          PedidoCampo(
            'POST',
            '/api/lancamentos/foto',
            parametros: {'codigo': 'foto-ok-1'},
            corpoBytes: _jpeg(),
            tipoConteudo: 'image/jpeg',
            sessao: sessaoDono,
          ),
        );
        expect(dup.status, 200);
        expect((dup.json! as Map)['id'], fotoId);
        expect((dup.json! as Map)['formato'], 'image/png');

        // Trabalhador não abre foto pela rota de admin (403).
        final proibido = await amb.servidor.responder(
          PedidoCampo('GET', '/api/admin/fotos/$fotoId', sessao: sessaoDono),
        );
        expect(proibido.status, 403);

        // Admin vê a foto com MIME detectado pelos bytes.
        final lida = await amb.servidor.responder(
          PedidoCampo('GET', '/api/admin/fotos/$fotoId', sessao: sessaoAdmin),
        );
        expect(lida.status, 200);
        expect(lida.tipo?.mimeType, 'image/png');
        expect(lida.bytes, png);

        // Fila admin inclui lista e fotosFaltando.
        final fila = await amb.servidor.responder(
          PedidoCampo('GET', '/api/admin/lancamentos', sessao: sessaoAdmin),
        );
        final item = (fila.json! as List).first as Map<String, Object?>;
        expect(item['fotosFaltando'], 1);
        final fotosMeta = item['fotos'] as Map<String, Object?>;
        expect(fotosMeta['esperadas'], 2);
        expect(fotosMeta['recebidas'], 1);
        expect(fotosMeta['faltam'], 1);
      },
    );

    test(
      'recusa 4 fotos, não-imagem, > 3 MB e aceita payload antigo',
      () async {
        final quatro = await amb.servidor.responder(
          PedidoCampo(
            'POST',
            '/api/lancamentos',
            sessao: sessaoDono,
            corpo: jsonEncode(
              await _pedidoLancamento(
                amb,
                codigo: 'cod-fotos-quatro',
                fotos: ['f1', 'f2', 'f3', 'f4'],
              ),
            ),
          ),
        );
        expect(quatro.status, 400);

        final antigo = await amb.servidor.responder(
          PedidoCampo(
            'POST',
            '/api/lancamentos',
            sessao: sessaoDono,
            corpo: jsonEncode(
              await _pedidoLancamento(
                amb,
                codigo: 'cod-sem-fotos-01',
                incluirFotos: false,
              ),
            ),
          ),
        );
        expect(antigo.status, 200);

        await amb.servidor.responder(
          PedidoCampo(
            'POST',
            '/api/lancamentos',
            sessao: sessaoDono,
            corpo: jsonEncode(
              await _pedidoLancamento(
                amb,
                codigo: 'cod-fotos-ruins',
                fotos: ['foto-ruim-1'],
              ),
            ),
          ),
        );

        for (final invalido in [_pdf(), _svg(), utf8.encode('texto')]) {
          final r = await amb.servidor.responder(
            PedidoCampo(
              'POST',
              '/api/lancamentos/foto',
              parametros: {'codigo': 'foto-ruim-1'},
              corpoBytes: Uint8List.fromList(invalido),
              tipoConteudo: 'image/jpeg',
              sessao: sessaoDono,
            ),
          );
          expect(r.status, 400);
        }

        final grande = await amb.servidor.responder(
          PedidoCampo(
            'POST',
            '/api/lancamentos/foto',
            parametros: {'codigo': 'foto-ruim-1'},
            corpoBytes: _jpeg(tamanho: tamanhoMaximoFotoCampo + 1),
            tipoConteudo: 'image/jpeg',
            sessao: sessaoDono,
          ),
        );
        expect(grande.status, 413);
      },
    );

    test(
      'banco fora do ar devolve 503 e apagar lançamento apaga foto',
      () async {
        final fora = ServidorCampo(
          amb.repos,
          amb.campo,
          amb.auth,
          amb.aprovacao,
          fotosCampo: _FotosBancoFora(),
        );
        final r503 = await fora.responder(
          PedidoCampo(
            'POST',
            '/api/lancamentos/foto',
            parametros: {'codigo': 'foto-x'},
            corpoBytes: _jpeg(),
            tipoConteudo: 'image/jpeg',
            sessao: sessaoDono,
          ),
        );
        expect(r503.status, 503);

        final salvo = await amb.campo.inserirLancamento(
          LancamentoCampo(
            codigo: 'cod-cascata-01',
            usuarioId: amb.trabalhador.id!,
            data: DateTime(2026, 12, 11),
            operacaoId: amb.dados.operacao.id,
            aplicadorId: amb.dados.drone.id,
            talhaoIds: [amb.dados.chico1.id!],
            itens: [
              ItemLancamento(
                insumoId: amb.dados.orkestra.id,
                quantidade: 1,
                unidade: 'L',
              ),
            ],
            codigosFotos: ['cascata-1'],
            enviadoEm: amb.agora,
          ),
        );
        final foto = (await amb.servidor.fotos.gravarConteudo(
          codigo: 'cascata-1',
          usuarioId: amb.trabalhador.id!,
          bytes: _jpeg(),
        ))!;
        await amb.campo.removerLancamento(salvo.id!);
        expect(await amb.servidor.fotos.buscarPorId(foto.id), isNull);
        expect(await amb.servidor.fotos.buscarPorCodigo('cascata-1'), isNull);
        expect(await amb.servidor.fotos.lerConteudo(foto.id), isNull);
      },
    );

    test(
      'HTTP respeita limite de 3 MB só na foto e mantém 64 KB no JSON',
      () async {
        await amb.servidor.iniciar(porta: 0);
        addTearDown(amb.servidor.fechar);
        final base = 'http://127.0.0.1:${amb.servidor.porta}';
        final client = HttpClient();
        addTearDown(client.close);

        // Lançamento anunciando uma foto.
        final req1 = await client.postUrl(Uri.parse('$base/api/lancamentos'));
        req1.headers
          ..set(HttpHeaders.contentTypeHeader, 'application/json')
          ..set(HttpHeaders.cookieHeader, '$cookieSessao=$sessaoDono');
        req1.write(
          jsonEncode(
            await _pedidoLancamento(
              amb,
              codigo: 'cod-http-foto-1',
              fotos: ['http-foto-1'],
            ),
          ),
        );
        final res1 = await req1.close();
        expect(res1.statusCode, 200);
        await res1.drain<void>();

        // JSON > 64 KB continua recusado com 413.
        final reqGrandeJson = await client.postUrl(
          Uri.parse('$base/api/lancamentos'),
        );
        reqGrandeJson.headers
          ..set(HttpHeaders.contentTypeHeader, 'application/json')
          ..set(HttpHeaders.cookieHeader, '$cookieSessao=$sessaoDono');
        reqGrandeJson.write('{"a":"${'x' * (tamanhoMaximoPedido + 100)}"}');
        final resGrandeJson = await reqGrandeJson.close();
        expect(resGrandeJson.statusCode, 413);
        await resGrandeJson.drain<void>();

        // Foto de outro site (CSRF) é recusada com 403.
        final reqCsrf = await client.postUrl(
          Uri.parse('$base/api/lancamentos/foto?codigo=http-foto-1'),
        );
        reqCsrf.headers
          ..set(HttpHeaders.contentTypeHeader, 'image/jpeg')
          ..set('origin', 'https://outro-site.exemplo')
          ..set(HttpHeaders.cookieHeader, '$cookieSessao=$sessaoDono');
        reqCsrf.add(_jpeg());
        final resCsrf = await reqCsrf.close();
        expect(resCsrf.statusCode, 403);
        await resCsrf.drain<void>();

        // Foto válida > 64 KB passa no HTTP.
        final bytesFoto = _jpeg(tamanho: 120 * 1024);
        final reqFoto = await client.postUrl(
          Uri.parse('$base/api/lancamentos/foto?codigo=http-foto-1'),
        );
        reqFoto.headers
          ..set(HttpHeaders.contentTypeHeader, 'image/jpeg')
          ..set(HttpHeaders.cookieHeader, '$cookieSessao=$sessaoDono');
        reqFoto.add(bytesFoto);
        final resFoto = await reqFoto.close();
        expect(resFoto.statusCode, 200);
        final idFoto =
            (jsonDecode(await utf8.decodeStream(resFoto)) as Map)['id'] as int;

        // Cabeçalhos seguros ao servir para o admin.
        final reqGet = await client.getUrl(
          Uri.parse('$base/api/admin/fotos/$idFoto'),
        );
        reqGet.headers.set(
          HttpHeaders.cookieHeader,
          '$cookieSessao=$sessaoAdmin',
        );
        final resGet = await reqGet.close();
        expect(resGet.statusCode, 200);
        expect(resGet.headers.contentType?.mimeType, 'image/jpeg');
        expect(resGet.headers.value('content-disposition'), 'inline');
        expect(resGet.headers.value('x-content-type-options'), 'nosniff');
        expect(resGet.headers.value('cache-control'), 'no-store');
        final baixados = await resGet.fold<List<int>>(
          [],
          (acc, chunk) => acc..addAll(chunk),
        );
        expect(baixados, bytesFoto);
      },
    );
  });

  group('painel web: fotos em Aprovações', () {
    test(
      'serve /aprovacoes/foto e exibe miniaturas, aviso e decididas',
      () async {
        final amb = await AmbienteCampo.criar();
        final fotos = FotosCampoRepositoryMemoria(amb.campo);
        final painel = ServidorPainel(
          ResultadoInicializacaoBanco(
            repositorios: amb.repos,
            modo: ModoConexaoBanco.memoriaLocal,
            mensagemStatus: 'memória',
          ),
          campo: amb.campo,
          fotosCampo: fotos,
        );
        await painel.iniciar(porta: 0);
        addTearDown(painel.fechar);

        final pendente = await amb.campo.inserirLancamento(
          LancamentoCampo(
            codigo: 'painel-foto-pendente',
            usuarioId: amb.trabalhador.id!,
            data: DateTime(2026, 12, 11),
            operacaoId: amb.dados.operacao.id,
            aplicadorId: amb.dados.drone.id,
            talhaoIds: [amb.dados.chico1.id!],
            itens: [
              ItemLancamento(
                insumoId: amb.dados.orkestra.id,
                quantidade: 1,
                unidade: 'L',
              ),
            ],
            codigosFotos: ['pf-ok', 'pf-falta', 'pf-copia'],
            enviadoEm: amb.agora,
          ),
        );
        final ok = (await fotos.gravarConteudo(
          codigo: 'pf-ok',
          usuarioId: amb.trabalhador.id!,
          bytes: _jpeg(tamanho: 256),
        ))!;
        final semBlob = (await fotos.gravarConteudo(
          codigo: 'pf-copia',
          usuarioId: amb.trabalhador.id!,
          bytes: _jpeg(tamanho: 128),
        ))!;
        fotos.removerConteudo(semBlob.id);

        final client = HttpClient();
        addTearDown(client.close);
        final base = painel.url!;

        final htmlReq = await client.getUrl(Uri.parse('$base?aba=aprovacoes'));
        final htmlRes = await htmlReq.close();
        final html = await utf8.decodeStream(htmlRes);
        expect(html, contains('/aprovacoes/foto?id=${ok.id}'));
        expect(
          html,
          contains(
            'Falta chegar 1 foto. Ela ainda está no celular de quem anotou.',
          ),
        );
        expect(html, contains('Foto não veio na cópia dos dados.'));
        expect(html, contains('Aprovar aplicação'));

        final fotoReq = await client.getUrl(
          Uri.parse('${base}aprovacoes/foto?id=${ok.id}'),
        );
        final fotoRes = await fotoReq.close();
        expect(fotoRes.statusCode, 200);
        expect(fotoRes.headers.contentType?.mimeType, 'image/jpeg');
        expect(fotoRes.headers.value('x-content-type-options'), 'nosniff');
        expect(fotoRes.headers.value('cache-control'), 'no-store');
        expect(
          fotoRes.headers.value('content-disposition'),
          startsWith('inline;'),
        );
        await fotoRes.drain<void>();

        final semReq = await client.getUrl(
          Uri.parse('${base}aprovacoes/foto?id=${semBlob.id}'),
        );
        final semRes = await semReq.close();
        expect(semRes.statusCode, 404);
        await semRes.drain<void>();

        // Depois de decidido, o link continua aparecendo na tabela.
        pendente
          ..situacao = SituacaoLancamento.recusado
          ..motivoRecusa = 'Repetida';
        await amb.campo.salvarDecisao(pendente);
        final tabReq = await client.getUrl(
          Uri.parse('$base?aba=aprovacoes&situacao=recusado'),
        );
        final tabRes = await tabReq.close();
        final tabHtml = await utf8.decodeStream(tabRes);
        expect(tabHtml, contains('/aprovacoes/foto?id=${ok.id}'));
        expect(tabHtml, contains('Foto 1'));
        expect(tabHtml, contains('Falta chegar 1 foto.'));
      },
    );
  });
}
