import 'dart:convert';

import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:test/test.dart';

import 'ajuda_campo.dart';

/// Igual ao MySQL: cada leitura devolve uma cópia nova do usuário, e cada
/// passo espera um pouco (a rede). É isso que deixava dois pedidos juntos
/// lerem a mesma versão e um apagar a gravação do outro.
class CampoComCopias implements CampoRepository {
  final CampoRepositoryMemoria _base;
  CampoComCopias(this._base);

  static Future<void> _rede() =>
      Future.delayed(const Duration(milliseconds: 2));

  static UsuarioCampo _copia(UsuarioCampo u) => UsuarioCampo(
    id: u.id,
    nome: u.nome,
    papel: u.papel,
    segredoHash: u.segredoHash,
    ativo: u.ativo,
    tentativasErradas: u.tentativasErradas,
    bloqueadoAte: u.bloqueadoAte,
    bloqueios: u.bloqueios,
    versaoSessao: u.versaoSessao,
  );

  @override
  String get origem => 'cópias';

  @override
  Future<UsuarioCampo?> buscarUsuario(int id) async {
    await _rede();
    final u = await _base.buscarUsuario(id);
    return u == null ? null : _copia(u);
  }

  @override
  Future<UsuarioCampo> salvarUsuario(UsuarioCampo usuario) async {
    await _rede();
    final salvo = await _base.salvarUsuario(_copia(usuario));
    if (usuario.id == null) {
      usuario.definirId(salvo.id!);
    }
    return usuario;
  }

  @override
  Future<List<UsuarioCampo>> listarUsuarios() async {
    await _rede();
    return [for (final u in await _base.listarUsuarios()) _copia(u)];
  }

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
  group('vários usuários ao mesmo tempo', () {
    late CampoComCopias campo;
    late Autenticacao auth;
    late UsuarioCampo ze;

    setUp(() async {
      campo = CampoComCopias(CampoRepositoryMemoria());
      auth = Autenticacao(
        campo,
        chaveAssinatura: 'chave-de-teste-com-mais-de-16',
        voltas: 10,
      );
      ze = await auth.criarUsuario(
        nome: 'Zé',
        papel: PapelUsuario.trabalhador,
        segredo: '123456',
      );
    });

    test('30 PINs errados juntos: só 5 são conferidos e bloqueia', () async {
      final respostas = await Future.wait([
        for (var i = 0; i < 30; i++)
          auth
              .entrar(ze.id!, '${900000 + i}', origem: 'ip-$i')
              .then((_) => 'entrou', onError: (Object e) => '$e'),
      ]);
      final conferidos = respostas.where((r) => r.contains('PIN errado'));
      expect(conferidos, hasLength(Autenticacao.errosParaBloquear));
      final depois = (await campo.buscarUsuario(ze.id!))!;
      expect(depois.bloqueios, 1);
      expect(depois.bloqueadoAte, isNotNull);
    });

    test('limite do aparelho vale para pedidos que chegam juntos', () async {
      final outros = [
        for (var i = 0; i < 25; i++)
          await auth.criarUsuario(
            nome: 'Pessoa $i',
            papel: PapelUsuario.trabalhador,
            segredo: '123456',
          ),
      ];
      final respostas = await Future.wait([
        for (final u in outros)
          auth
              .entrar(u.id!, '000000', origem: 'mesmo-ip')
              .then((_) => 'entrou', onError: (Object e) => '$e'),
      ]);
      expect(
        respostas.where((r) => r.contains('PIN errado')),
        hasLength(Autenticacao.errosPorEndereco),
      );
    });

    test('PIN certo não conta como erro do aparelho', () async {
      for (var i = 0; i < Autenticacao.errosPorEndereco + 5; i++) {
        await auth.entrar(ze.id!, '123456', origem: 'ip');
      }
    });

    test(
      'trocar o PIN junto com tentativas do PIN velho: vale o novo',
      () async {
        for (var rodada = 0; rodada < 10; rodada++) {
          final alvo = (await campo.buscarUsuario(ze.id!))!;
          final novo = '${700000 + rodada}';
          await Future.wait([
            for (var j = 0; j < 3; j++)
              auth
                  .entrar(ze.id!, '55555$j', origem: 'r$rodada-$j')
                  .catchError((_) => ''),
            auth.trocarSegredo(alvo, novo),
          ]);
          expect(
            await auth.entrar(ze.id!, novo, origem: 'novo-$rodada'),
            isNotEmpty,
            reason: 'rodada $rodada',
          );
        }
      },
    );

    test('encerrar sessões junto com login errado derruba a sessão', () async {
      final sessao = await auth.entrar(ze.id!, '123456');
      final alvo = (await campo.buscarUsuario(ze.id!))!;
      await Future.wait([
        auth.entrar(ze.id!, '000000').catchError((_) => ''),
        auth.encerrarSessoes(alvo),
      ]);
      expect(await auth.usuarioDaSessao(sessao), isNull);
    });

    test('dois cadastros do mesmo nome juntos: só um entra', () async {
      final r = await Future.wait([
        for (var i = 0; i < 2; i++)
          auth
              .criarUsuario(
                nome: 'Novato',
                papel: PapelUsuario.trabalhador,
                segredo: '246810',
              )
              .then((_) => 'ok', onError: (Object e) => '$e'),
      ]);
      expect(r.where((x) => x == 'ok'), hasLength(1));
    });
  });

  test('duas abas cadastram a mesma área juntas: só uma entra', () async {
    final a = await AmbienteCampo.criar();
    final r = await a.servidor.responder(
      PedidoCampo(
        'POST',
        '/api/entrar',
        corpo: jsonEncode({'usuarioId': a.admin.id, 'segredo': 'senha-forte'}),
      ),
    );
    final sessao = r.novaSessao!;
    for (final (rota, corpo) in [
      ('area', {'nome': 'Área nova'}),
      ('operacao', {'nome': 'Capina nova'}),
      ('insumo', {'nome': 'Produto novo', 'tipo': 'Herbicida'}),
      (
        'talhao',
        {'areaId': a.dados.sede.id, 'nome': 'Talhão novo', 'hectares': 2},
      ),
    ]) {
      final rs = await Future.wait([
        for (var i = 0; i < 3; i++)
          a.servidor.responder(
            PedidoCampo(
              'POST',
              '/api/admin/cadastros/$rota',
              sessao: sessao,
              corpo: jsonEncode(corpo),
            ),
          ),
      ]);
      expect(rs.where((x) => x.status == 200), hasLength(1), reason: rota);
    }
  });
}
