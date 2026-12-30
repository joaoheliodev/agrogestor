import 'dart:async';

import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/drone.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/memoria/repositorios_memoria.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';
import 'package:test/test.dart';

class _LinhaFalsa implements ResultSetRow {
  final Map<String, String?> _dados;
  _LinhaFalsa(this._dados);

  @override
  Map<String, String?> assoc() => _dados;

  @override
  String? colByName(String name) => _dados[name];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ResultadoFalso implements IResultSet {
  @override
  final Iterable<ResultSetRow> rows;
  _ResultadoFalso(List<Map<String, String?>> linhas)
    : rows = [for (final l in linhas) _LinhaFalsa(l)];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MysqlContador implements MySQLConnection {
  final List<String> consultas = [];
  final Map<String, List<Map<String, String?>>> Function(String sql) responder;

  _MysqlContador(this.responder);

  @override
  bool get connected => true;

  @override
  Future<void> close() async {}

  @override
  Future<IResultSet> execute(
    String query, [
    Map<String, dynamic>? params,
    bool iterable = false,
    Duration? queryTimeout,
  ]) async {
    consultas.add(query);
    final linhas = responder(query)['linhas'] ?? const [];
    return _ResultadoFalso(linhas);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TalhaoRepoContador extends TalhaoRepositoryMemoria {
  int consultas = 0;

  @override
  Future<Talhao?> buscarPorId(int id) async {
    consultas++;
    return super.buscarPorId(id);
  }

  @override
  Future<List<Talhao>> listarTodos() async {
    consultas++;
    return super.listarTodos();
  }
}

class _AplicadorRepoContador extends AplicadorRepositoryMemoria {
  int consultas = 0;

  @override
  Future<Aplicador?> buscarPorId(int id) async {
    consultas++;
    return super.buscarPorId(id);
  }

  @override
  Future<List<Aplicador>> listarTodos() async {
    consultas++;
    return super.listarTodos();
  }
}

class _OperacaoRepoContador extends OperacaoRepositoryMemoria {
  int consultas = 0;

  @override
  Future<List<Operacao>> listarTodos() async {
    consultas++;
    return super.listarTodos();
  }
}

class _CampoRepoContador extends CampoRepositoryMemoria {
  int consultas = 0;

  @override
  Future<List<LancamentoCampo>> listarLancamentos({
    SituacaoLancamento? situacao,
    int? usuarioId,
    int limite = 200,
    int pular = 0,
    bool maisAntigosPrimeiro = false,
  }) async {
    consultas++;
    return super.listarLancamentos(
      situacao: situacao,
      usuarioId: usuarioId,
      limite: limite,
      pular: pular,
      maisAntigosPrimeiro: maisAntigosPrimeiro,
    );
  }

  @override
  Future<List<UsuarioCampo>> listarUsuarios() async {
    consultas++;
    return super.listarUsuarios();
  }
}

void main() {
  test('CampoRepositoryMysql.listarLancamentos carrega 200 lançamentos em lote (7 queries)', () async {
    final cabecalhos = [
      for (var i = 1; i <= 200; i++)
        <String, String?>{
          'id_lancamento_campo': '$i',
          'codigo': 'codigo-lote-${i.toString().padLeft(4, '0')}',
          'id_usuario_campo': '1',
          'data_aplicacao': '2026-12-11',
          'id_area': '1',
          'area_outro': null,
          'id_operacao': '1',
          'operacao_outro': null,
          'id_aplicador': '1',
          'aplicador_outro': null,
          'talhao_outro': null,
          'trabalhador_outro': null,
          'tanques': '2.00',
          'horas_ate_chuva': null,
          'observacao': null,
          'enviado_em': '2026-12-11 10:00:00',
          'situacao': 'pendente',
          'motivo_recusa': null,
          'decidido_por': null,
          'decidido_em': null,
          'id_aplicacao': null,
        },
    ];
    final talhoes = [
      for (var i = 1; i <= 200; i++)
        <String, String?>{'id_lancamento_campo': '$i', 'id_talhao': '1'},
    ];
    final aplicadores = [
      for (var i = 1; i <= 200; i++)
        <String, String?>{'id_lancamento_campo': '$i', 'id_aplicador': '1'},
    ];
    final trabalhadores = [
      for (var i = 1; i <= 200; i++)
        <String, String?>{'id_lancamento_campo': '$i', 'id_usuario_campo': '1'},
    ];
    final pessoasEquipe = [
      for (var i = 1; i <= 200; i++)
        <String, String?>{
          'id_lancamento_campo': '$i',
          'id_pessoa_equipe': '1',
          'pessoa_outro': null,
          'quantidade': null,
        },
    ];
    final itens = [
      for (var i = 1; i <= 200; i++)
        <String, String?>{
          'id_lancamento_campo_item': '$i',
          'id_lancamento_campo': '$i',
          'id_insumo': '1',
          'produto_outro': null,
          'quantidade': '1.500',
          'unidade': 'L',
        },
    ];

    final fake = _MysqlContador((sql) {
      if (sql.contains('FROM lancamento_campo_talhao')) {
        return {'linhas': talhoes};
      }
      if (sql.contains('FROM lancamento_campo_aplicador')) {
        return {'linhas': aplicadores};
      }
      if (sql.contains('FROM lancamento_campo_trabalhador')) {
        return {'linhas': trabalhadores};
      }
      if (sql.contains('FROM lancamento_campo_pessoa')) {
        return {'linhas': pessoasEquipe};
      }
      if (sql.contains('FROM lancamento_campo_item')) {
        return {'linhas': itens};
      }
      if (sql.contains('FROM lancamento_campo_foto')) {
        return {'linhas': <Map<String, String?>>[]};
      }
      return {'linhas': cabecalhos};
    });

    final repo = CampoRepositoryMysql(ConexaoMysql.paraTeste(fake));
    final lista = await repo.listarLancamentos(limite: 200);

    expect(lista, hasLength(200));
    expect(fake.consultas, hasLength(7));
    expect(fake.consultas.skip(1), everyElement(contains('IN (')));
  });

  test('GET /api/admin/lancamentos com 200 lançamentos faz bem menos de 15 consultas', () async {
    final talhoesRepo = _TalhaoRepoContador();
    final aplicadoresRepo = _AplicadorRepoContador();
    final operacoesRepo = _OperacaoRepoContador();
    final campoRepo = _CampoRepoContador();
    final repos = Repositorios(
      origem: 'teste',
      persistente: false,
      areas: AreaRepositoryMemoria(),
      talhoes: talhoesRepo,
      insumos: InsumoRepositoryMemoria(),
      aplicadores: aplicadoresRepo,
      operacoes: operacoesRepo,
      aplicacoes: AplicacaoRepositoryMemoria(),
    );

    final area = await repos.areas.salvar(Area(nome: 'Sede'));
    final talhao = await repos.talhoes.salvar(
      Talhao(nome: 'T1', hectares: 2.5, area: area),
    );
    final operacao = await repos.operacoes.salvar(
      Operacao(descricao: 'Pulverização'),
    );
    final drone = await repos.aplicadores.salvar(
      Drone(modelo: 'DJI', capacidadeMaximaL: 50),
    );
    final insumo = await repos.insumos.salvar(
      Insumo(nome: 'Produto Teste', tipo: 'Fungicida'),
    );

    final auth = Autenticacao(
      campoRepo,
      chaveAssinatura: 'chave-teste-lote-com-mais-de-16',
      voltas: 10,
    );
    final trab = await auth.criarUsuario(
      nome: 'Fulano',
      papel: PapelUsuario.trabalhador,
      segredo: '123456',
    );
    final admin = await auth.criarUsuario(
      nome: 'Administrador Teste',
      papel: PapelUsuario.administrador,
      segredo: 'admin1234',
    );
    final aprovacao = AprovacaoService(
      campoRepo,
      repos,
      parametros: () =>
          ParametrosOperacionais(toleranciaSobredosePercentual: 10),
    );
    final servidor = ServidorCampo(repos, campoRepo, auth, aprovacao);
    final sessao = await auth.entrar(admin.id!, 'admin1234');

    for (var i = 1; i <= 200; i++) {
      await campoRepo.inserirLancamento(
        LancamentoCampo(
          codigo: 'lote-api-${i.toString().padLeft(4, '0')}',
          usuarioId: trab.id!,
          data: DateTime(2026, 12, 11),
          areaId: area.id,
          operacaoId: operacao.id,
          aplicadorIds: [drone.id!],
          talhaoIds: [talhao.id!],
          itens: [
            ItemLancamento(insumoId: insumo.id, quantidade: 2.5, unidade: 'L'),
          ],
          tanques: 1,
          enviadoEm: DateTime(2026, 12, 11, 12, 0),
        ),
      );
    }

    // Zera contadores antes da requisição da fila do admin.
    talhoesRepo.consultas = 0;
    aplicadoresRepo.consultas = 0;
    operacoesRepo.consultas = 0;
    campoRepo.consultas = 0;

    final resp = await servidor.responder(
      PedidoCampo(
        'GET',
        '/api/admin/lancamentos',
        parametros: const {'situacao': 'pendente'},
        sessao: sessao,
      ),
    );

    expect(resp.status, 200);
    final dados = resp.json as List;
    expect(dados, hasLength(200));
    // Mesmo somando as queries do MySQL:
    // 6 (lancamentos + 5 filhas) + 1 (usuarios) + 1 (talhoes) +
    // 1 (aplicadores) + 1 (operacoes) + 1 (pessoas) = 11 < 15!
    final totalEstimadoMysql =
        6 +
        (campoRepo.consultas - 1) +
        talhoesRepo.consultas +
        aplicadoresRepo.consultas +
        operacoesRepo.consultas +
        1; // pessoas.listar()
    expect(talhoesRepo.consultas, 1);
    expect(aplicadoresRepo.consultas, 1);
    expect(operacoesRepo.consultas, 1);
    expect(totalEstimadoMysql, lessThan(15));
  });
}
