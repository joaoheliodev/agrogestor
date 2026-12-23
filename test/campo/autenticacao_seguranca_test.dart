import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:test/test.dart';

import 'ajuda_campo.dart';

/// Repositório falso para simular banco fora do ar em busca ou gravação.
class _CampoBancoFora implements CampoRepository {
  final CampoRepository _base;
  bool falharBusca = false;
  bool falharSalvar = false;

  _CampoBancoFora(this._base);

  @override
  String get origem => _base.origem;

  @override
  Future<UsuarioCampo?> buscarUsuario(int id) async {
    if (falharBusca) {
      throw const SocketException('banco fora do ar');
    }
    return _base.buscarUsuario(id);
  }

  @override
  Future<UsuarioCampo> salvarUsuario(UsuarioCampo usuario) async {
    if (falharSalvar) {
      throw const SocketException('banco fora do ar');
    }
    return _base.salvarUsuario(usuario);
  }

  @override
  Future<List<UsuarioCampo>> listarUsuarios() => _base.listarUsuarios();

  @override
  Future<LancamentoCampo> inserirLancamento(LancamentoCampo l) =>
      _base.inserirLancamento(l);

  @override
  Future<LancamentoCampo?> buscarLancamento(int id) =>
      _base.buscarLancamento(id);

  @override
  Future<ContagemLancamentos> contarPorSituacao() => _base.contarPorSituacao();

  @override
  Future<List<LancamentoCampo>> listarLancamentos({
    SituacaoLancamento? situacao,
    int? usuarioId,
    int limite = 200,
    int pular = 0,
    bool maisAntigosPrimeiro = false,
  }) => _base.listarLancamentos(
    situacao: situacao,
    usuarioId: usuarioId,
    limite: limite,
    pular: pular,
    maisAntigosPrimeiro: maisAntigosPrimeiro,
  );

  @override
  Future<bool> reservarDecisao(
    int id,
    SituacaoLancamento nova, {
    required int decididoPor,
    required DateTime decididoEm,
    String? motivoRecusa,
  }) => _base.reservarDecisao(
    id,
    nova,
    decididoPor: decididoPor,
    decididoEm: decididoEm,
    motivoRecusa: motivoRecusa,
  );

  @override
  Future<void> voltarParaPendente(int id) => _base.voltarParaPendente(id);

  @override
  Future<void> salvarDecisao(LancamentoCampo l) => _base.salvarDecisao(l);
}

void main() {
  late Directory pasta;
  late String caminhoOriginal;
  late AmbienteCampo a;

  File arquivoLog() => File(RegistroSeguranca.caminho);

  List<Map<String, Object?>> lerEventos() {
    if (!arquivoLog().existsSync()) {
      return const [];
    }
    return [
      for (final linha in LineSplitter.split(arquivoLog().readAsStringSync()))
        jsonDecode(linha) as Map<String, Object?>,
    ];
  }

  void limparLog() {
    if (arquivoLog().existsSync()) {
      arquivoLog().deleteSync();
    }
  }

  setUp(() async {
    pasta = Directory.systemTemp.createTempSync('autenticacao_seguranca_');
    caminhoOriginal = RegistroSeguranca.caminho;
    RegistroSeguranca.caminho = '${pasta.path}/logs/seguranca.log';
    a = await AmbienteCampo.criar();
    limparLog();
  });

  tearDown(() {
    RegistroSeguranca.caminho = caminhoOriginal;
    pasta.deleteSync(recursive: true);
  });

  test('login_ok registra evento sem PIN, hash nem token de sessão', () async {
    final hash = a.trabalhador.segredoHash;
    final sessao = await a.auth.entrar(
      a.trabalhador.id!,
      '123456',
      origem: '189.1.2.3',
    );

    final bruto = arquivoLog().readAsStringSync();
    expect(bruto, isNot(contains('123456')));
    expect(bruto, isNot(contains(hash)));
    expect(bruto, isNot(contains(sessao)));

    final eventos = lerEventos();
    expect(eventos, hasLength(1));
    expect(eventos.single, {
      'quando': a.agora.toUtc().toIso8601String(),
      'origem': 'systemagro-campo',
      'evento': 'login_ok',
      'usuario_id': a.trabalhador.id,
      'usuario': 'Zé',
      'papel': 'trabalhador',
      'ip': '189.1.2.3',
      'aparelho_conhecido': false,
    });
  });

  test('pin_errado e usuario_bloqueado no 5º erro, sem PIN nem hash', () async {
    final hash = a.trabalhador.segredoHash;
    for (var i = 0; i < Autenticacao.errosParaBloquear; i++) {
      await expectLater(
        a.auth.entrar(a.trabalhador.id!, '0000', origem: '189.1.2.3'),
        throwsA(isA<AcessoNegadoException>()),
      );
    }

    final bruto = arquivoLog().readAsStringSync();
    expect(bruto, isNot(contains('0000')));
    expect(bruto, isNot(contains('123456')));
    expect(bruto, isNot(contains(hash)));

    final eventos = lerEventos();
    expect(eventos, hasLength(6));
    for (var i = 0; i < 5; i++) {
      expect(eventos[i], {
        'quando': a.agora.toUtc().toIso8601String(),
        'origem': 'systemagro-campo',
        'evento': 'login_falhou',
        'motivo': 'pin_errado',
        'usuario_id': a.trabalhador.id,
        'usuario': 'Zé',
        'papel': 'trabalhador',
        'ip': '189.1.2.3',
      });
    }
    expect(eventos[5], {
      'quando': a.agora.toUtc().toIso8601String(),
      'origem': 'systemagro-campo',
      'evento': 'usuario_bloqueado',
      'usuario_id': a.trabalhador.id,
      'usuario': 'Zé',
      'papel': 'trabalhador',
      'ip': '189.1.2.3',
    });
    expect(eventos[5].containsKey('motivo'), isFalse);
  });

  test('bloqueado e travado geram login_falhou com motivo correto', () async {
    a.trabalhador
      ..bloqueios = 1
      ..bloqueadoAte = a.agora.add(const Duration(minutes: 15));
    await a.campo.salvarUsuario(a.trabalhador);

    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456', origem: '189.1.2.4'),
      throwsA(isA<AcessoNegadoException>()),
    );

    a.trabalhador.bloqueios = Autenticacao.bloqueiosParaTravar;
    await a.campo.salvarUsuario(a.trabalhador);

    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456', origem: '189.1.2.5'),
      throwsA(isA<AcessoNegadoException>()),
    );

    final bruto = arquivoLog().readAsStringSync();
    expect(bruto, isNot(contains('123456')));

    final eventos = lerEventos();
    expect(eventos, hasLength(2));
    expect(eventos[0]['motivo'], 'bloqueado');
    expect(eventos[0]['usuario_id'], a.trabalhador.id);
    expect(eventos[0]['usuario'], 'Zé');
    expect(eventos[0]['papel'], 'trabalhador');
    expect(eventos[0]['ip'], '189.1.2.4');
    expect(eventos[1]['motivo'], 'travado');
    expect(eventos[1]['usuario_id'], a.trabalhador.id);
    expect(eventos[1]['usuario'], 'Zé');
    expect(eventos[1]['papel'], 'trabalhador');
    expect(eventos[1]['ip'], '189.1.2.5');
  });

  test('usuario_inexistente para id ausente e usuário desativado', () async {
    await expectLater(
      a.auth.entrar(999, '000000', origem: '10.0.0.7'),
      throwsA(isA<AcessoNegadoException>()),
    );

    a.trabalhador.ativo = false;
    await a.campo.salvarUsuario(a.trabalhador);
    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456', origem: '10.0.0.8'),
      throwsA(isA<AcessoNegadoException>()),
    );

    final bruto = arquivoLog().readAsStringSync();
    expect(bruto, isNot(contains('000000')));
    expect(bruto, isNot(contains('123456')));

    final eventos = lerEventos();
    expect(eventos, hasLength(2));
    expect(eventos[0], {
      'quando': a.agora.toUtc().toIso8601String(),
      'origem': 'systemagro-campo',
      'evento': 'login_falhou',
      'motivo': 'usuario_inexistente',
      'usuario_id': 999,
      'ip': '10.0.0.7',
    });
    expect(eventos[1], {
      'quando': a.agora.toUtc().toIso8601String(),
      'origem': 'systemagro-campo',
      'evento': 'login_falhou',
      'motivo': 'usuario_inexistente',
      'usuario_id': a.trabalhador.id,
      'usuario': 'Zé',
      'papel': 'trabalhador',
      'ip': '10.0.0.8',
    });
  });

  test('limite_endereco registra só usuario_id e ip, sem nome', () async {
    for (var i = 0; i < Autenticacao.errosPorEndereco; i++) {
      await expectLater(
        a.auth.entrar(999, '0000', origem: '10.0.0.9'),
        throwsA(isA<AcessoNegadoException>()),
      );
    }
    limparLog();

    await expectLater(
      a.auth.entrar(a.trabalhador.id!, '123456', origem: '10.0.0.9'),
      throwsA(isA<AcessoNegadoException>()),
    );

    final eventos = lerEventos();
    expect(eventos, hasLength(1));
    expect(eventos.single, {
      'quando': a.agora.toUtc().toIso8601String(),
      'origem': 'systemagro-campo',
      'evento': 'login_falhou',
      'motivo': 'limite_endereco',
      'usuario_id': a.trabalhador.id,
      'ip': '10.0.0.9',
    });
    expect(eventos.single.containsKey('usuario'), isFalse);
    expect(eventos.single.containsKey('papel'), isFalse);
  });

  test('banco fora do ar não grava nenhum evento', () async {
    final repo = _CampoBancoFora(a.campo);
    final auth = Autenticacao(
      repo,
      chaveAssinatura: 'chave-de-teste-com-mais-de-16',
      agora: () => a.agora,
      voltas: 10,
    );

    repo.falharBusca = true;
    await expectLater(
      auth.entrar(a.trabalhador.id!, '123456', origem: '10.0.0.1'),
      throwsA(isA<SocketException>()),
    );
    expect(lerEventos(), isEmpty);

    repo
      ..falharBusca = false
      ..falharSalvar = true;
    await expectLater(
      auth.entrar(a.trabalhador.id!, '000000', origem: '10.0.0.1'),
      throwsA(isA<SocketException>()),
    );
    expect(lerEventos(), isEmpty);

    // Também no acerto que precisa zerar tentativas no banco.
    a.trabalhador.tentativasErradas = 1;
    await a.campo.salvarUsuario(a.trabalhador);
    await expectLater(
      auth.entrar(a.trabalhador.id!, '123456', origem: '10.0.0.1'),
      throwsA(isA<SocketException>()),
    );
    expect(lerEventos(), isEmpty);
  });

  test(
    'conta_criada e pin_trocado registram por, por_id e ip sem segredo',
    () async {
      final maria = await a.auth.criarUsuario(
        nome: 'Maria',
        papel: PapelUsuario.trabalhador,
        segredo: '246810',
        por: 'joao',
        porId: a.admin.id,
        origem: '10.0.0.5',
      );
      final hashInicial = maria.segredoHash;
      await a.auth.trocarSegredo(
        maria,
        '135791',
        por: 'terminal',
        origem: '10.0.0.6',
      );

      final bruto = arquivoLog().readAsStringSync();
      expect(bruto, isNot(contains('246810')));
      expect(bruto, isNot(contains('135791')));
      expect(bruto, isNot(contains(hashInicial)));
      expect(bruto, isNot(contains(maria.segredoHash)));

      final eventos = lerEventos();
      expect(eventos, hasLength(2));
      expect(eventos[0], {
        'quando': a.agora.toUtc().toIso8601String(),
        'origem': 'systemagro-campo',
        'evento': 'conta_criada',
        'usuario_id': maria.id,
        'usuario': 'Maria',
        'papel': 'trabalhador',
        'por_id': a.admin.id,
        'por': 'joao',
        'ip': '10.0.0.5',
      });
      expect(eventos[1], {
        'quando': a.agora.toUtc().toIso8601String(),
        'origem': 'systemagro-campo',
        'evento': 'pin_trocado',
        'usuario_id': maria.id,
        'usuario': 'Maria',
        'papel': 'trabalhador',
        'por': 'terminal',
        'ip': '10.0.0.6',
      });
    },
  );
}
