import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/campo/campo_repository.dart';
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

Uint8List _bytes(String texto) => Uint8List.fromList(latin1.encode(texto));

final _jpeg = _bytes('\u00FF\u00D8\u00FF\u00E0 uma foto');
final _png = _bytes('\u0089PNG\r\n\u001A\n outra foto');

/// Uma foto que já chegou, em dados que voltaram de uma cópia (sem as imagens).
class _FotosDaCopia extends FotosCampoRepositoryMemoria {
  _FotosDaCopia(super.campo);

  @override
  Future<Map<int, List<FotoCampo>>> listarPorLancamentos(
    Iterable<int> lancamentos,
  ) async => {
    for (final id in lancamentos)
      id: const [FotoCampo(id: 7, recebida: true, temImagem: false)],
  };
}

class _FotosSemBanco extends FotosCampoRepositoryMemoria {
  _FotosSemBanco() : super(CampoRepositoryMemoria());

  @override
  Future<bool> guardar({
    required String codigo,
    required int usuarioId,
    required Uint8List imagem,
  }) => throw PersistenciaException(
    'guardar foto do celular',
    causa: const SocketException('Connection refused'),
  );
}

void main() {
  late AmbienteCampo amb;
  late String dono;
  late String outro;
  late String admin;

  setUp(() async {
    amb = await AmbienteCampo.criar();
    final colega = await amb.auth.criarUsuario(
      nome: 'Colega',
      papel: PapelUsuario.trabalhador,
      segredo: '654321',
    );
    dono = await amb.auth.entrar(amb.trabalhador.id!, '123456');
    outro = await amb.auth.entrar(colega.id!, '654321');
    admin = await amb.auth.entrar(amb.admin.id!, 'senha-forte');
  });

  Map<String, Object?> anotacao(String codigo, {Object? fotos}) => {
    'codigo': codigo,
    'data': '2026-12-11',
    'operacaoId': amb.dados.operacao.id,
    'aplicadorIds': [amb.dados.drone.id],
    'talhaoIds': [amb.dados.chico1.id],
    'itens': [
      {'insumoId': amb.dados.orkestra.id, 'quantidade': 1.5, 'unidade': 'L'},
    ],
    'fotos': ?fotos,
  };

  Future<RespostaCampo> anotar(String codigo, {Object? fotos}) =>
      amb.servidor.responder(
        PedidoCampo(
          'POST',
          '/api/lancamentos',
          sessao: dono,
          corpo: jsonEncode(anotacao(codigo, fotos: fotos)),
        ),
      );

  Future<RespostaCampo> mandar(
    String codigo,
    Uint8List imagem, {
    String? sessao,
    ServidorCampo? servidor,
  }) => (servidor ?? amb.servidor).responder(
    PedidoCampo(
      'POST',
      rotaDaFoto,
      parametros: {'codigo': codigo},
      foto: imagem,
      tipoConteudo: 'image/jpeg',
      sessao: sessao ?? dono,
    ),
  );

  Future<RespostaCampo> ver(String caminho, String sessao) =>
      amb.servidor.responder(PedidoCampo('GET', caminho, sessao: sessao));

  test('cada anotação aceita até três fotos, com código do celular', () {
    LancamentoCampo com(List<String> fotos) => LancamentoCampo(
      codigo: 'codigo-teste-0001',
      usuarioId: 1,
      data: DateTime(2026, 12, 11),
      operacaoId: 1,
      talhaoIds: [1],
      itens: const [],
      pessoas: [PessoaLancamento(pessoaId: 1)],
      codigosFotos: fotos,
      enviadoEm: amb.agora,
    );
    expect(com([]).codigosFotos, isEmpty);
    expect(com(['foto-0001', 'foto-0002', 'foto-0003']).codigosFotos, [
      'foto-0001',
      'foto-0002',
      'foto-0003',
    ]);
    for (final ruins in [
      ['foto-0001', 'foto-0002', 'foto-0003', 'foto-0004'],
      ['curta'],
      ['../../etc/passwd'],
      ['a' * 65],
    ]) {
      expect(() => com(ruins), throwsA(isA<DadoInvalidoException>()));
    }
  });

  test('só JPEG, PNG e WebP, vistos pelos bytes', () {
    for (final boa in [_jpeg, _png, _bytes('RIFF\x10\x00\x00\x00WEBP')]) {
      expect(() => conferirFoto(boa), returnsNormally);
    }
    for (final ruim in ['', '%PDF-1.4', '<svg xmlns="x"></svg>', 'oi']) {
      expect(
        () => conferirFoto(_bytes(ruim)),
        throwsA(isA<DadoInvalidoException>()),
        reason: ruim,
      );
    }
  });

  test('a anotação chega antes, e as fotos entram depois', () async {
    final chegou = await anotar(
      'codigo-teste-0001',
      fotos: ['foto-0001', 'foto-0002'],
    );
    expect(chegou.status, 200);

    Future<Map<String, Object?>> fotosEm(String caminho, String sessao) async {
      final lista = (await ver(caminho, sessao)).json! as List;
      return (lista.single as Map)['fotos'] as Map<String, Object?>;
    }

    expect(await fotosEm('/api/lancamentos/meus', dono), {
      'total': 2,
      'faltam': 2,
      'ids': isEmpty,
      'recado': 'Faltam chegar 2 fotos do celular de quem anotou.',
    });

    expect((await mandar('foto-0001', _png)).status, 200);
    // A internet caiu depois de o servidor guardar: o celular manda de novo.
    expect((await mandar('foto-0001', _jpeg)).status, 200);

    final paraConferir = await fotosEm('/api/admin/lancamentos', admin);
    final [id] = paraConferir['ids']! as List;
    expect(paraConferir['faltam'], 1);
    expect(
      paraConferir['recado'],
      'Falta chegar 1 foto do celular de quem anotou.',
    );
    final foto = await ver('/api/admin/fotos/$id', admin);
    expect(foto.bytes, _png);
    expect(foto.tipo!.mimeType, 'image/png');
    expect((await ver('/api/admin/fotos/99', admin)).status, 404);
  });

  test('ninguém põe nem vê foto na anotação de outra pessoa', () async {
    await anotar('codigo-teste-0001', fotos: ['foto-0001']);
    expect((await mandar('foto-0001', _jpeg, sessao: outro)).status, 404);
    expect((await mandar('foto-0001', _jpeg, sessao: 'nada')).status, 401);
    expect((await mandar('foto-0002', _jpeg)).status, 404);
    expect((await mandar('', _jpeg)).status, 404);
    expect((await mandar('foto-0001', _jpeg)).status, 200);
    expect((await ver('/api/admin/fotos/1', dono)).status, 403);
    expect((await ver('/api/admin/fotos/1', 'nada')).status, 401);
  });

  test('recusa o que não é foto e aceita a tela antiga, sem fotos', () async {
    expect((await anotar('codigo-teste-0001')).status, 200);
    expect(
      (await anotar(
        'codigo-teste-0002',
        fotos: [for (var n = 1; n <= 4; n++) 'foto-000$n'],
      )).status,
      400,
    );
    for (final ruim in [
      'foto-0001',
      7,
      [1, 2],
      {'a': 1},
    ]) {
      expect((await anotar('codigo-teste-0003', fotos: ruim)).status, 400);
    }
    await anotar('codigo-teste-0004', fotos: ['foto-0001']);
    final naoEhFoto = await mandar('foto-0001', _bytes('%PDF-1.4'));
    expect(naoEhFoto.status, 400);
  });

  test('banco fora do ar: 503, e o celular tenta de novo depois', () async {
    final semBanco = ServidorCampo(
      amb.repos,
      amb.campo,
      amb.auth,
      amb.aprovacao,
      fotos: _FotosSemBanco(),
    );
    final r = await mandar('foto-0001', _jpeg, servidor: semBanco);
    expect(r.status, 503);
  });

  test('por HTTP, só a foto passa dos 64 KB, e só de quem entrou', () async {
    await amb.servidor.iniciar(porta: 0);
    addTearDown(amb.servidor.fechar);
    final cliente = HttpClient();
    addTearDown(() => cliente.close(force: true));
    final base = 'http://127.0.0.1:${amb.servidor.porta}';

    Future<HttpClientResponse> pedir(
      String metodo,
      String caminho, {
      String? sessao,
      List<int> corpo = const [],
      String tipo = 'image/jpeg',
      String? origem,
    }) async {
      final req = await cliente.openUrl(metodo, Uri.parse('$base$caminho'));
      req.headers.set(HttpHeaders.contentTypeHeader, tipo);
      if (sessao != null) {
        req.headers.set(HttpHeaders.cookieHeader, '$cookieSessao=$sessao');
      }
      if (origem != null) {
        req.headers.set('origin', origem);
      }
      req.add(corpo);
      return req.close();
    }

    final grande = Uint8List(2 * 1024 * 1024)..setAll(0, _jpeg);
    await anotar('codigo-teste-0001', fotos: ['foto-0001']);
    const caminho = '$rotaDaFoto?codigo=foto-0001';

    final semEntrar = await pedir('POST', caminho, corpo: grande);
    expect(semEntrar.statusCode, 401);
    await semEntrar.drain<void>();
    final outroSite = await pedir(
      'POST',
      caminho,
      sessao: dono,
      corpo: _jpeg,
      origem: 'https://outro-site.exemplo',
    );
    expect(outroSite.statusCode, 403);
    await outroSite.drain<void>();
    final texto = await pedir(
      'POST',
      '/api/lancamentos',
      sessao: dono,
      corpo: utf8.encode('{"a":"${'x' * tamanhoMaximoPedido}"}'),
      tipo: 'application/json',
    );
    expect(texto.statusCode, 413);
    await texto.drain<void>();
    // Quem manda de mais recebe a resposta, em vez de a conexão cair.
    final enorme = await pedir(
      'POST',
      caminho,
      sessao: dono,
      corpo: Uint8List(8 * tamanhoMaximoFotoCampo)..setAll(0, _jpeg),
    );
    expect(enorme.statusCode, 413);
    await enorme.drain<void>();
    final foto = await pedir('POST', caminho, sessao: dono, corpo: grande);
    expect(foto.statusCode, 200);
    await foto.drain<void>();

    final vista = await pedir('GET', '/api/admin/fotos/1', sessao: admin);
    expect(vista.headers.contentType!.mimeType, 'image/jpeg');
    expect(vista.headers.value('x-content-type-options'), 'nosniff');
    expect(vista.headers.value('cache-control'), 'no-store');
    expect(await vista.fold(0, (soma, parte) => soma + parte.length), 2097152);
  });

  group('no painel', () {
    late HttpClient cliente;
    late ServidorPainel painel;

    Future<void> abrir(FotosCampoRepository fotos) async {
      painel = ServidorPainel(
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
      cliente = HttpClient();
      addTearDown(() => cliente.close(force: true));
    }

    Future<HttpClientResponse> pedir(String caminho) async =>
        (await cliente.getUrl(Uri.parse('${painel.url}$caminho'))).close();

    test('miniatura no cartão, e link depois de decidido', () async {
      await anotar('codigo-teste-0001', fotos: ['foto-0001', 'foto-0002']);
      final fotos = FotosCampoRepositoryMemoria(amb.campo);
      await fotos.guardar(
        codigo: 'foto-0001',
        usuarioId: amb.trabalhador.id!,
        imagem: _png,
      );
      await abrir(fotos);
      final [l] = await amb.campo.listarLancamentos();
      final [daFoto, ...] = (await fotos.listarPorLancamentos([l.id!]))[l.id]!;
      final endereco = 'aprovacoes/foto?id=${daFoto.id}';

      final cartao = await utf8.decodeStream(await pedir('?aba=aprovacoes'));
      expect(cartao, contains('<img src="/$endereco" alt="Foto 1"'));
      expect(
        cartao,
        contains('Falta chegar 1 foto do celular de quem anotou.'),
      );
      expect(cartao, contains('Aprovar aplicação'));

      final foto = await pedir(endereco);
      expect(foto.headers.contentType!.mimeType, 'image/png');
      expect(foto.headers.value('x-content-type-options'), 'nosniff');
      expect(foto.headers.value('cache-control'), 'no-store');
      expect(
        foto.headers.value('content-disposition'),
        startsWith('inline; filename="foto-${daFoto.id}.png"'),
      );
      expect(await foto.expand((parte) => parte).toList(), _png);
      for (final ruim in ['', '?id=99', '?id=x', '?id=-1']) {
        final nada = await pedir('aprovacoes/foto$ruim');
        expect(nada.statusCode, 404, reason: ruim);
        await nada.drain<void>();
      }

      l
        ..situacao = SituacaoLancamento.recusado
        ..motivoRecusa = 'Repetida';
      final decididas = await utf8.decodeStream(
        await pedir('?aba=aprovacoes&situacao=recusado'),
      );
      expect(decididas, contains('href="/$endereco"'));
    });

    test('dados que voltaram de uma cópia dizem que a foto não veio', () async {
      await anotar('codigo-teste-0001', fotos: ['foto-0001']);
      await abrir(_FotosDaCopia(amb.campo));
      final cartao = await utf8.decodeStream(await pedir('?aba=aprovacoes'));
      expect(cartao, contains('1 foto não veio na cópia dos dados.'));
      expect(cartao, isNot(contains('aprovacoes/foto?id=')));
    });
  });
}
