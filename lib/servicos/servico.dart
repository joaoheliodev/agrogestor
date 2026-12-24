import 'dart:io';

import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/repositories/interfaces/operacao_repository.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Maior produção aceita para uma pessoa em um serviço.
const double quantidadeProducaoMaxima = 1000000;

/// Produção de uma pessoa da equipe em um serviço aprovado.
class ProducaoPessoa {
  final int pessoaId;

  /// Quantidade feita (ex.: 350 plantas), ou `null` quando não informada.
  final double? quantidade;

  ProducaoPessoa({required this.pessoaId, this.quantidade}) {
    if (pessoaId <= 0) {
      throw DadoInvalidoException('pessoa', 'id de pessoa inválido');
    }
    if (quantidade != null) {
      if (!quantidade!.isFinite || quantidade! <= 0) {
        throw DadoInvalidoException('quantidade', 'deve ser maior que zero');
      }
      if (quantidade! > quantidadeProducaoMaxima) {
        throw DadoInvalidoException(
          'quantidade',
          'número grande demais (máximo 1.000.000)',
        );
      }
      cabeNaColuna(
        quantidade,
        'quantidade',
        casas: 2,
        maximo: quantidadeProducaoMaxima,
      );
    }
  }
}

/// Serviço aprovado (ex.: desbrota, colheita, pulverização), com ou sem
/// aplicação de insumo associada.
class Servico extends Entidade {
  final Operacao operacao;
  final DateTime data;
  final List<int> talhaoIds;
  final List<ProducaoPessoa> pessoas;
  final String? unidadeProducao;
  final String? observacao;
  final int? lancamentoCampoId;
  final int? aplicacaoId;
  final int? criadoPor;
  final DateTime? criadoEm;

  Servico({
    required this.operacao,
    required DateTime data,
    required List<int> talhaoIds,
    required List<ProducaoPessoa> pessoas,
    String? unidadeProducao,
    String? observacao,
    this.lancamentoCampoId,
    this.aplicacaoId,
    this.criadoPor,
    this.criadoEm,
    super.id,
  }) : data = DateTime(data.year, data.month, data.day),
       talhaoIds = List.unmodifiable(talhaoIds.toSet()),
       pessoas = List.unmodifiable(pessoas),
       unidadeProducao = textoOpcional(unidadeProducao),
       observacao = dentroDoLimite(
         textoOpcional(observacao),
         'observação',
         255,
       ) {
    final idsPessoas = <int>{};
    for (final p in this.pessoas) {
      if (!idsPessoas.add(p.pessoaId)) {
        throw DadoInvalidoException(
          'pessoas',
          'a mesma pessoa não pode entrar duas vezes no serviço',
        );
      }
    }
    if (this.unidadeProducao != null &&
        !unidadesDeProducao.contains(this.unidadeProducao)) {
      throw DadoInvalidoException(
        'unidade de produção',
        'use uma das medidas: ${unidadesDeProducao.join(', ')}',
      );
    }
  }

  /// Soma da produção de quem tem quantidade preenchida; `null` quando ninguém
  /// informou quantidade.
  double? get totalProducao {
    var soma = 0.0;
    var temAlguma = false;
    for (final p in pessoas) {
      final q = p.quantidade;
      if (q != null) {
        soma += q;
        temAlguma = true;
      }
    }
    return temAlguma ? soma : null;
  }
}

/// Filtro para listar e consolidar serviços aprovados.
class FiltroServicos {
  final DateTime? de;
  final DateTime? ate;
  final int? operacaoId;
  final int? talhaoId;
  final int? pessoaId;
  final String? categoria;

  const FiltroServicos({
    this.de,
    this.ate,
    this.operacaoId,
    this.talhaoId,
    this.pessoaId,
    this.categoria,
  });
}

/// Onde ficam os serviços aprovados (`servico`, `servico_talhao`, `servico_pessoa`).
abstract interface class ServicoRepository {
  Future<Servico> salvar(Servico servico);

  Future<Servico?> buscarPorId(int id);

  Future<Servico?> buscarPorLancamentoCampo(int lancamentoCampoId);

  Future<Servico?> buscarPorAplicacao(int aplicacaoId);

  /// Retorna um mapa `lancamentoCampoId -> servicoId` para os lançamentos
  /// informados (consulta leve, sem carregar tabelas filhas nem operações).
  Future<Map<int, int>> buscarIdsPorLancamentos(List<int> lancamentoIds);

  Future<List<Servico>> listar([
    FiltroServicos filtro = const FiltroServicos(),
  ]);
}

/// Repositório em memória de serviços aprovados.
class ServicoRepositoryMemoria implements ServicoRepository {
  final _registros = <int, Servico>{};
  int _proximoId = 1;
  bool bancoIndisponivel = false;

  void _exigirBanco(String operacao) {
    if (bancoIndisponivel) {
      throw PersistenciaException(
        operacao,
        causa: const SocketException('banco fora do ar (simulado)'),
      );
    }
  }

  @override
  Future<Servico> salvar(Servico servico) async {
    _exigirBanco('salvar serviço');
    for (final existente in _registros.values) {
      if (existente.mesmoRegistro(servico)) {
        continue;
      }
      if (servico.lancamentoCampoId != null &&
          existente.lancamentoCampoId == servico.lancamentoCampoId) {
        throw PersistenciaException(
          'salvar serviço',
          causa: 'UNIQUE (id_lancamento_campo): lançamento já virou serviço',
        );
      }
      if (servico.aplicacaoId != null &&
          existente.aplicacaoId == servico.aplicacaoId) {
        throw PersistenciaException(
          'salvar serviço',
          causa: 'UNIQUE (id_aplicacao): aplicação já ligada a serviço',
        );
      }
    }
    final id = servico.id ?? _proximoId;
    servico.definirId(id);
    _registros[id] = servico;
    if (id >= _proximoId) {
      _proximoId = id + 1;
    }
    return servico;
  }

  @override
  Future<Servico?> buscarPorId(int id) async {
    _exigirBanco('buscar serviço');
    return _registros[id];
  }

  @override
  Future<Servico?> buscarPorLancamentoCampo(int lancamentoCampoId) async {
    _exigirBanco('buscar serviço');
    for (final s in _registros.values) {
      if (s.lancamentoCampoId == lancamentoCampoId) {
        return s;
      }
    }
    return null;
  }

  @override
  Future<Servico?> buscarPorAplicacao(int aplicacaoId) async {
    _exigirBanco('buscar serviço');
    for (final s in _registros.values) {
      if (s.aplicacaoId == aplicacaoId) {
        return s;
      }
    }
    return null;
  }

  @override
  Future<Map<int, int>> buscarIdsPorLancamentos(List<int> lancamentoIds) async {
    _exigirBanco('buscar serviços por lançamentos');
    if (lancamentoIds.isEmpty) {
      return const {};
    }
    final alvo = lancamentoIds.toSet();
    final mapa = <int, int>{};
    for (final s in _registros.values) {
      final lid = s.lancamentoCampoId;
      if (lid != null && s.id != null && alvo.contains(lid)) {
        mapa[lid] = s.id!;
      }
    }
    return mapa;
  }

  @override
  Future<List<Servico>> listar([
    FiltroServicos filtro = const FiltroServicos(),
  ]) async {
    _exigirBanco('listar serviços');
    final inicio = filtro.de == null
        ? null
        : DateTime(filtro.de!.year, filtro.de!.month, filtro.de!.day);
    final fim = filtro.ate == null
        ? null
        : DateTime(filtro.ate!.year, filtro.ate!.month, filtro.ate!.day);
    final lista = <Servico>[];
    for (final s in _registros.values) {
      if (inicio != null && s.data.isBefore(inicio)) continue;
      if (fim != null && s.data.isAfter(fim)) continue;
      if (filtro.operacaoId != null && s.operacao.id != filtro.operacaoId) {
        continue;
      }
      if (filtro.talhaoId != null && !s.talhaoIds.contains(filtro.talhaoId)) {
        continue;
      }
      if (filtro.pessoaId != null &&
          !s.pessoas.any((p) => p.pessoaId == filtro.pessoaId)) {
        continue;
      }
      if (filtro.categoria != null &&
          s.operacao.categoria != filtro.categoria) {
        continue;
      }
      lista.add(s);
    }
    lista.sort((a, b) {
      final porData = b.data.compareTo(a.data);
      return porData != 0 ? porData : (b.id ?? 0).compareTo(a.id ?? 0);
    });
    return lista;
  }
}

/// Repositório MySQL de serviços aprovados (`servico`, `servico_talhao`,
/// `servico_pessoa`), com carregamento em lote.
class ServicoRepositoryMysql implements ServicoRepository {
  final ConexaoMysql _banco;
  final OperacaoRepository _operacoes;

  ServicoRepositoryMysql(this._banco, {required OperacaoRepository operacoes})
    // ignore: prefer_initializing_formals
    : _operacoes = operacoes;

  @override
  Future<Servico> salvar(Servico servico) {
    return _banco.usar('salvar serviço', (conexao) async {
      final opId = servico.operacao.id;
      if (opId == null) {
        throw DadoInvalidoException('serviço', 'salve o tipo de serviço antes');
      }
      final novoId = await conexao.transactional((t) async {
        final valores = <String, dynamic>{
          'id_operacao': opId,
          'data_servico': dataSql(servico.data),
          'unidade_producao': servico.unidadeProducao,
          'observacao': servico.observacao,
          'id_lancamento_campo': servico.lancamentoCampoId,
          'id_aplicacao': servico.aplicacaoId,
          'criado_por': servico.criadoPor,
        };
        int id;
        if (servico.id == null) {
          id = await inserirLinha(t, 'servico', valores);
        } else {
          id = servico.id!;
          await atualizarLinha(
            t,
            'servico',
            'id_servico',
            id,
            valores,
            entidade: 'serviço',
          );
          await t.execute('DELETE FROM servico_talhao WHERE id_servico = :id', {
            'id': id,
          });
          await t.execute('DELETE FROM servico_pessoa WHERE id_servico = :id', {
            'id': id,
          });
        }
        for (final talhaoId in servico.talhaoIds) {
          await t.execute(
            'INSERT INTO servico_talhao (id_servico, id_talhao) '
            'VALUES (:s, :t)',
            {'s': id, 't': talhaoId},
          );
        }
        for (final pessoa in servico.pessoas) {
          await inserirLinha(t, 'servico_pessoa', {
            'id_servico': id,
            'id_pessoa_equipe': pessoa.pessoaId,
            'quantidade': pessoa.quantidade == null
                ? null
                : arredondar(pessoa.quantidade!, 2),
          });
        }
        return id;
      });
      servico.definirId(novoId);
      return servico;
    });
  }

  @override
  Future<Servico?> buscarPorId(int id) {
    return _banco.usar('buscar serviço', (conexao) async {
      final r = await conexao.execute(
        'SELECT * FROM servico WHERE id_servico = :id',
        {'id': id},
      );
      if (r.rows.isEmpty) return null;
      final lista = await _carregarEmLote(conexao, [r.rows.first.assoc()]);
      return lista.firstOrNull;
    });
  }

  @override
  Future<Servico?> buscarPorLancamentoCampo(int lancamentoCampoId) {
    return _banco.usar('buscar serviço por lançamento', (conexao) async {
      final r = await conexao.execute(
        'SELECT * FROM servico WHERE id_lancamento_campo = :id',
        {'id': lancamentoCampoId},
      );
      if (r.rows.isEmpty) return null;
      final lista = await _carregarEmLote(conexao, [r.rows.first.assoc()]);
      return lista.firstOrNull;
    });
  }

  @override
  Future<Servico?> buscarPorAplicacao(int aplicacaoId) {
    return _banco.usar('buscar serviço por aplicação', (conexao) async {
      final r = await conexao.execute(
        'SELECT * FROM servico WHERE id_aplicacao = :id',
        {'id': aplicacaoId},
      );
      if (r.rows.isEmpty) return null;
      final lista = await _carregarEmLote(conexao, [r.rows.first.assoc()]);
      return lista.firstOrNull;
    });
  }

  @override
  Future<Map<int, int>> buscarIdsPorLancamentos(List<int> lancamentoIds) {
    if (lancamentoIds.isEmpty) {
      return Future.value(const {});
    }
    return _banco.usar('buscar serviços por lançamentos', (conexao) async {
      final ids = lancamentoIds.where((id) => id > 0).toSet().toList();
      if (ids.isEmpty) {
        return const {};
      }
      final listaIn = ids.join(', ');
      final r = await conexao.execute(
        'SELECT id_lancamento_campo, id_servico FROM servico '
        'WHERE id_lancamento_campo IN ($listaIn)',
      );
      final mapa = <int, int>{};
      for (final linha in r.rows) {
        final lid = linha.colByName('id_lancamento_campo');
        final sid = linha.colByName('id_servico');
        if (lid != null && sid != null) {
          mapa[inteiro(lid)] = inteiro(sid);
        }
      }
      return mapa;
    });
  }

  @override
  Future<List<Servico>> listar([
    FiltroServicos filtro = const FiltroServicos(),
  ]) {
    return _banco.usar('listar serviços', (conexao) async {
      final condicoes = <String>[];
      final parametros = <String, dynamic>{};
      final joins = <String>[];
      if (filtro.de != null) {
        condicoes.add('s.data_servico >= :de');
        parametros['de'] = dataSql(filtro.de!);
      }
      if (filtro.ate != null) {
        condicoes.add('s.data_servico <= :ate');
        parametros['ate'] = dataSql(filtro.ate!);
      }
      if (filtro.operacaoId != null) {
        condicoes.add('s.id_operacao = :op');
        parametros['op'] = filtro.operacaoId;
      }
      if (filtro.categoria != null) {
        joins.add('JOIN operacao o ON o.id_operacao = s.id_operacao');
        condicoes.add('o.categoria = :cat');
        parametros['cat'] = filtro.categoria;
      }
      if (filtro.talhaoId != null) {
        condicoes.add(
          'EXISTS (SELECT 1 FROM servico_talhao st '
          'WHERE st.id_servico = s.id_servico AND st.id_talhao = :talhao)',
        );
        parametros['talhao'] = filtro.talhaoId;
      }
      if (filtro.pessoaId != null) {
        condicoes.add(
          'EXISTS (SELECT 1 FROM servico_pessoa sp '
          'WHERE sp.id_servico = s.id_servico AND sp.id_pessoa_equipe = :pessoa)',
        );
        parametros['pessoa'] = filtro.pessoaId;
      }
      final where = condicoes.isEmpty ? '' : 'WHERE ${condicoes.join(' AND ')}';
      final sql =
          'SELECT s.* FROM servico s ${joins.join(' ')} $where '
          'ORDER BY s.data_servico DESC, s.id_servico DESC';
      final r = await conexao.execute(sql, parametros);
      if (r.rows.isEmpty) {
        return <Servico>[];
      }
      return _carregarEmLote(conexao, [for (final l in r.rows) l.assoc()]);
    });
  }

  Future<List<Servico>> _carregarEmLote(
    MySQLConnection conexao,
    List<Map<String, dynamic>> cabecalhos,
  ) async {
    final ids = [for (final c in cabecalhos) inteiro(c['id_servico'])];
    // IDs são inteiros recém-lidos do próprio banco: seguro montar o IN (...).
    final inClause = ids.join(', ');

    final ops = {
      for (final o in await _operacoes.listarTodos())
        if (o.id != null) o.id!: o,
    };

    final talhoesPorServico = <int, List<int>>{};
    final talhoesRes = await conexao.execute(
      'SELECT id_servico, id_talhao FROM servico_talhao '
      'WHERE id_servico IN ($inClause) ORDER BY id_servico, id_talhao',
    );
    for (final linha in talhoesRes.rows) {
      final sid = inteiro(linha.colByName('id_servico'));
      talhoesPorServico
          .putIfAbsent(sid, () => <int>[])
          .add(inteiro(linha.colByName('id_talhao')));
    }

    final pessoasPorServico = <int, List<ProducaoPessoa>>{};
    final pessoasRes = await conexao.execute(
      'SELECT id_servico, id_pessoa_equipe, quantidade FROM servico_pessoa '
      'WHERE id_servico IN ($inClause) ORDER BY id_servico, id_servico_pessoa',
    );
    for (final linha in pessoasRes.rows) {
      final m = linha.assoc();
      final sid = inteiro(m['id_servico']);
      pessoasPorServico
          .putIfAbsent(sid, () => <ProducaoPessoa>[])
          .add(
            ProducaoPessoa(
              pessoaId: inteiro(m['id_pessoa_equipe']),
              quantidade: decimalOuNulo(m['quantidade']),
            ),
          );
    }

    return [
      for (final c in cabecalhos)
        Servico(
          id: inteiro(c['id_servico']),
          operacao: ops[inteiro(c['id_operacao'])]!,
          data: DateTime.parse(c['data_servico'].toString()),
          talhaoIds: talhoesPorServico[inteiro(c['id_servico'])] ?? const [],
          pessoas: pessoasPorServico[inteiro(c['id_servico'])] ?? const [],
          unidadeProducao: textoOuNulo(c['unidade_producao']),
          observacao: textoOuNulo(c['observacao']),
          lancamentoCampoId: c['id_lancamento_campo'] == null
              ? null
              : inteiro(c['id_lancamento_campo']),
          aplicacaoId: c['id_aplicacao'] == null
              ? null
              : inteiro(c['id_aplicacao']),
          criadoPor: c['criado_por'] == null ? null : inteiro(c['criado_por']),
          criadoEm: c['criado_em'] == null
              ? null
              : _parseDataHoraUtc(c['criado_em'].toString()),
        ),
    ];
  }

  static DateTime _parseDataHoraUtc(String texto) {
    final s = texto.trim().replaceFirst(' ', 'T');
    final temFuso =
        s.endsWith('Z') ||
        s.endsWith('z') ||
        RegExp(r'[+-]\d{2}:\d{2}$').hasMatch(s);
    return DateTime.parse(temFuso ? s : '${s}Z').toUtc();
  }
}
