import 'dart:io';

import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/colheita/medir_colheita_mysql.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/repositories/interfaces/operacao_repository.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Maior produção aceita para uma pessoa em um serviço.
const double quantidadeProducaoMaxima = 1000000;

/// Confere a produção de uma pessoa, na medida do serviço ou em quilos, como
/// ela cabe no banco: com duas casas, até [quantidadeProducaoMaxima].
void conferirProducao(double? numero, String campo) {
  if (numero == null) {
    return;
  }
  if (numero > quantidadeProducaoMaxima) {
    throw DadoInvalidoException(
      campo,
      'número grande demais (máximo 1.000.000)',
    );
  }
  if (!numero.isFinite || numero <= 0) {
    throw DadoInvalidoException(campo, 'deve ser maior que zero');
  }
  cabeNaColuna(numero, campo, casas: 2, maximo: quantidadeProducaoMaxima);
}

/// Produção de uma pessoa da equipe em um serviço aprovado.
class ProducaoPessoa {
  final int pessoaId;

  /// Quantidade feita (ex.: 350 plantas), ou `null` quando não informada.
  ///
  /// Na colheita são alqueires. Quando a balança marcou quilos ([pesoKg]), é a
  /// conta com o peso do alqueire do talhão, e fica nula enquanto o talhão não
  /// tem esse peso.
  final double? quantidade;

  /// Colheita: quilos que a balança marcou, ou `null` quando foi contada
  /// direto em alqueires.
  final double? pesoKg;

  /// Colheita: quanto pesava e quanto valia 1 alqueire do talhão naquele dia.
  /// Quem preenche é o repositório, ao salvar. Valor zero é de quem recebe só
  /// o salário ([soClt]).
  final double? pesoAlqueireKg;
  final double? valorAlqueire;

  /// Colheita: pagamento em que esta produção já foi acertada.
  final int? pagamentoId;

  ProducaoPessoa({
    required this.pessoaId,
    this.quantidade,
    this.pesoKg,
    this.pesoAlqueireKg,
    this.valorAlqueire,
    this.pagamentoId,
  }) {
    if (pessoaId <= 0) {
      throw DadoInvalidoException('pessoa', 'id de pessoa inválido');
    }
    conferirProducao(quantidade, 'quantidade');
    conferirProducao(pesoKg, 'quilos');
  }

  /// `true` quando há produção anotada, em alqueires ou em quilos.
  bool get temProducao => quantidade != null || pesoKg != null;

  /// Colheita: quanto esta produção vale, ou `null` enquanto falta o peso ou o
  /// valor do alqueire do talhão.
  double? get valor {
    final q = quantidade;
    final v = valorAlqueire;
    return q == null || v == null ? null : valorDosAlqueires(q, v);
  }

  bool get pago => pagamentoId != null;

  /// Colheita: a pessoa recebia só CLT quando isto foi anotado. Conta na
  /// produção, mas não tem o que acertar.
  bool get soClt => valorAlqueire == 0;

  /// Colheita: esta mesma produção com o peso e o valor do alqueire em vigor.
  /// O que é só CLT continua sem valer nada.
  ProducaoPessoa medida({double? pesoAlqueireKg, double? valorAlqueire}) {
    final kg = pesoKg;
    return ProducaoPessoa(
      pessoaId: pessoaId,
      pesoKg: kg,
      quantidade: kg == null
          ? quantidade
          : pesoAlqueireKg == null
          ? null
          : alqueiresDosQuilos(kg, pesoAlqueireKg),
      pesoAlqueireKg: pesoAlqueireKg,
      valorAlqueire: soClt ? 0 : valorAlqueire,
    );
  }

  /// Colheita da balança: esta mesma produção com outro valor do alqueire. O
  /// peso é o de cada pesagem e não muda.
  ProducaoPessoa comValor(double? valorAlqueire) => ProducaoPessoa(
    pessoaId: pessoaId,
    quantidade: quantidade,
    pesoKg: pesoKg,
    pesoAlqueireKg: pesoAlqueireKg,
    valorAlqueire: valorAlqueire,
    pagamentoId: pagamentoId,
  );

  /// Colheita: esta mesma produção paga em [pagamentoId] (nulo = em aberto).
  ProducaoPessoa paga(int? pagamentoId) => ProducaoPessoa(
    pessoaId: pessoaId,
    quantidade: quantidade,
    pesoKg: pesoKg,
    pesoAlqueireKg: pesoAlqueireKg,
    valorAlqueire: valorAlqueire,
    pagamentoId: pagamentoId,
  );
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

  /// Arquivo da balança de onde este serviço veio (`lib/balanca/`). Os quilos,
  /// os alqueires e o peso do alqueire são a soma das pesagens dele.
  final int? importacaoBalancaId;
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
    this.importacaoBalancaId,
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

  /// `true` quando é café colhido, contado em alqueires.
  bool get colheita => unidadeProducao == unidadeColheita;

  /// `true` quando veio do arquivo da balança.
  bool get daBalanca => importacaoBalancaId != null;

  /// Este serviço com outras [pessoas], mantendo o resto.
  Servico comPessoas(List<ProducaoPessoa> pessoas) => Servico(
    operacao: operacao,
    data: data,
    talhaoIds: talhaoIds,
    pessoas: pessoas,
    unidadeProducao: unidadeProducao,
    observacao: observacao,
    lancamentoCampoId: lancamentoCampoId,
    aplicacaoId: aplicacaoId,
    importacaoBalancaId: importacaoBalancaId,
    criadoPor: criadoPor,
    criadoEm: criadoEm,
    id: id,
  );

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

/// Um dia em que a pessoa está em algum serviço aprovado.
///
/// [porAlqueire] é quando nesse dia ela colheu e recebe pelos alqueires: o dia
/// já está pago pela colheita.
typedef DiaTrabalhado = ({int pessoaId, DateTime dia, bool porAlqueire});

/// Onde ficam os serviços aprovados (`servico`, `servico_talhao`, `servico_pessoa`).
abstract interface class ServicoRepository {
  /// Grava o serviço e devolve como ficou.
  ///
  /// Na colheita, cada pessoa volta com o peso e o valor do alqueire do dia e
  /// os alqueires calculados. No que veio da balança só entra o valor. Ao
  /// regravar um serviço, quem já recebeu fica como estava: só muda o que
  /// ainda não foi pago.
  Future<Servico> salvar(Servico servico);

  /// Apaga o serviço [id]. Devolve `false` se ele não existe e recusa quando
  /// alguém já recebeu por ele.
  Future<bool> remover(int id);

  Future<Servico?> buscarPorId(int id);

  Future<Servico?> buscarPorLancamentoCampo(int lancamentoCampoId);

  Future<Servico?> buscarPorAplicacao(int aplicacaoId);

  /// Retorna um mapa `lancamentoCampoId -> servicoId` para os lançamentos
  /// informados (consulta leve, sem carregar tabelas filhas nem operações).
  Future<Map<int, int>> buscarIdsPorLancamentos(List<int> lancamentoIds);

  Future<List<Servico>> listar([
    FiltroServicos filtro = const FiltroServicos(),
  ]);

  /// Os dias de [de] a [ate] em que cada pessoa (ou só a [pessoaId]) está em
  /// algum serviço, um de cada vez.
  Future<List<DiaTrabalhado>> diasTrabalhados({
    required DateTime de,
    required DateTime ate,
    int? pessoaId,
  });
}

DadoInvalidoException _jaPago() => DadoInvalidoException(
  'colheita',
  'alguém já recebeu por este lançamento; desfaça o acerto antes',
);

/// Com alguém já pago, o serviço continua no mesmo dia, talhão e trabalho.
void _exigirMesmoTrabalho(Servico antes, Servico depois) {
  if (antes.data != depois.data ||
      antes.operacao.id != depois.operacao.id ||
      antes.talhaoIds.length != depois.talhaoIds.length ||
      !antes.talhaoIds.toSet().containsAll(depois.talhaoIds)) {
    throw _jaPago();
  }
}

/// Repositório em memória de serviços aprovados.
class ServicoRepositoryMemoria implements ServicoRepository {
  final _registros = <int, Servico>{};
  int _proximoId = 1;
  bool bancoIndisponivel = false;

  /// Põe o peso e o valor do alqueire em um serviço de colheita. Quem liga é
  /// o repositório da colheita, dono dessas medidas.
  Servico Function(Servico servico)? medirColheita;

  /// Se a pessoa recebe só CLT hoje. Quem liga é o conjunto dos repositórios
  /// (`Repositorios`), que conhece a equipe.
  bool Function(int pessoaId) recebeSoClt = (_) => false;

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
    var gravado = servico;
    final pagos = [
      for (final p in _registros[id]?.pessoas ?? const <ProducaoPessoa>[])
        if (p.pago) p,
    ];
    if (pagos.isNotEmpty) {
      _exigirMesmoTrabalho(_registros[id]!, servico);
      final jaPagos = {for (final p in pagos) p.pessoaId};
      gravado = servico.comPessoas([
        ...pagos,
        for (final p in servico.pessoas)
          if (!jaPagos.contains(p.pessoaId)) p,
      ]);
    }
    if (gravado.colheita) {
      final antes = {
        if (_registros[id] case final s? when s.colheita)
          for (final p in s.pessoas) p.pessoaId: p.soClt,
      };
      gravado = gravado.comPessoas([
        for (final p in gravado.pessoas)
          p.pago
              ? p
              : p.comValor(
                  antes[p.pessoaId] ?? recebeSoClt(p.pessoaId) ? 0 : null,
                ),
      ]);
      gravado = medirColheita?.call(gravado) ?? gravado;
    }
    servico.definirId(id);
    gravado.definirId(id);
    _registros[id] = gravado;
    if (id >= _proximoId) {
      _proximoId = id + 1;
    }
    return gravado;
  }

  /// Troca as pessoas do serviço [id] sem passar pelas regras de [salvar]
  /// (marcar como pago, refazer a conta).
  void trocarPessoas(int id, List<ProducaoPessoa> pessoas) {
    _exigirBanco('salvar serviço');
    _registros[id] = _registros[id]!.comPessoas(pessoas);
  }

  @override
  Future<bool> remover(int id) async {
    _exigirBanco('remover serviço');
    final servico = _registros[id];
    if (servico == null) {
      return false;
    }
    if (servico.pessoas.any((p) => p.pago)) {
      throw _jaPago();
    }
    _registros.remove(id);
    return true;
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

  @override
  Future<List<DiaTrabalhado>> diasTrabalhados({
    required DateTime de,
    required DateTime ate,
    int? pessoaId,
  }) async {
    final dias = <(int, DateTime), bool>{};
    final servicos = await listar(
      FiltroServicos(de: de, ate: ate, pessoaId: pessoaId),
    );
    for (final s in servicos) {
      for (final p in s.pessoas) {
        if (pessoaId == null || p.pessoaId == pessoaId) {
          final onde = (p.pessoaId, s.data);
          dias[onde] =
              (dias[onde] ?? false) ||
              (s.colheita && p.temProducao && !p.soClt);
        }
      }
    }
    return [
      for (final MapEntry(key: (pessoa, dia), value: porAlqueire)
          in dias.entries)
        (pessoaId: pessoa, dia: dia, porAlqueire: porAlqueire),
    ];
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
      final novoId = await _banco.transacao(
        'salvar serviço',
        (t) => _gravar(t, servico),
      );
      servico.definirId(novoId);
      if (!servico.colheita) {
        return servico;
      }
      final r = await conexao.execute(
        'SELECT * FROM servico WHERE id_servico = :id',
        {'id': novoId},
      );
      return (await _carregarEmLote(conexao, [r.rows.first.assoc()])).single;
    });
  }

  Future<int> _gravar(MySQLConnection t, Servico servico) async {
    final opId = servico.operacao.id;
    if (opId == null) {
      throw DadoInvalidoException('serviço', 'salve o tipo de serviço antes');
    }
    final valores = <String, dynamic>{
      'id_operacao': opId,
      'data_servico': dataSql(servico.data),
      'unidade_producao': servico.unidadeProducao,
      'observacao': servico.observacao,
      'id_lancamento_campo': servico.lancamentoCampoId,
      'id_aplicacao': servico.aplicacaoId,
      'id_importacao_balanca': servico.importacaoBalancaId,
      'criado_por': servico.criadoPor,
    };
    int id;
    var jaPagos = const <int>{};
    var antes = const <int, bool>{};
    if (servico.id == null) {
      id = await inserirLinha(t, 'servico', valores);
    } else {
      id = servico.id!;
      jaPagos = await _pessoasPagas(t, id);
      antes = await _quemEraSoClt(t, id);
      if (jaPagos.isNotEmpty) {
        final r = await t.execute(
          'SELECT * FROM servico WHERE id_servico = :id',
          {'id': id},
        );
        final atual = await _carregarEmLote(t, [r.rows.first.assoc()]);
        _exigirMesmoTrabalho(atual.single, servico);
      }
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
      await t.execute(
        'DELETE FROM servico_pessoa '
        'WHERE id_servico = :id AND id_pagamento_colheita IS NULL',
        {'id': id},
      );
    }
    double? duasCasas(double? valor) =>
        valor == null ? null : arredondar(valor, 2);
    final soClt = servico.colheita
        ? await _quemRecebeSoClt(t, servico.pessoas)
        : const <int>{};
    await inserirLinhas(t, 'servico_talhao', [
      for (final talhaoId in servico.talhaoIds)
        {'id_servico': id, 'id_talhao': talhaoId},
    ]);
    await inserirLinhas(t, 'servico_pessoa', [
      for (final p in servico.pessoas)
        if (!jaPagos.contains(p.pessoaId))
          {
            'id_servico': id,
            'id_pessoa_equipe': p.pessoaId,
            'quantidade': duasCasas(p.quantidade),
            'peso_kg': duasCasas(p.pesoKg),
            // No resto da colheita quem põe o peso é o medirColheita.
            'peso_alqueire_kg': servico.daBalanca
                ? duasCasas(p.pesoAlqueireKg)
                : null,
            // Quem já estava no serviço fica como estava: corrigir uma
            // colheita antiga não muda se ela é paga por alqueire ou não.
            'valor_alqueire':
                servico.colheita &&
                    (antes[p.pessoaId] ?? soClt.contains(p.pessoaId))
                ? 0
                : null,
          },
    ]);
    if (servico.colheita) {
      await medirColheita(t, servicoId: id);
    }
    return id;
  }

  /// Quem já está nesta colheita, e se foi anotado recebendo só CLT.
  Future<Map<int, bool>> _quemEraSoClt(MySQLConnection t, int servicoId) async {
    final r = await t.execute(
      'SELECT sp.id_pessoa_equipe, sp.valor_alqueire FROM servico_pessoa sp '
      'JOIN servico s ON s.id_servico = sp.id_servico '
      'WHERE s.id_servico = :id AND s.unidade_producao = :colheita',
      {'id': servicoId, 'colheita': unidadeColheita},
    );
    return {
      for (final l in r.rows)
        inteiro(l.colAt(0)): decimalOuNulo(l.colAt(1)) == 0,
    };
  }

  /// Quem, entre [pessoas], recebe só CLT hoje.
  Future<Set<int>> _quemRecebeSoClt(
    MySQLConnection t,
    List<ProducaoPessoa> pessoas,
  ) async {
    if (pessoas.isEmpty) {
      return const {};
    }
    final r = await t.execute(
      'SELECT id_pessoa_equipe FROM pessoa_equipe WHERE so_clt = 1 '
      'AND id_pessoa_equipe IN (${pessoas.map((p) => p.pessoaId).join(', ')})',
    );
    return {for (final l in r.rows) inteiro(l.colAt(0))};
  }

  @override
  Future<bool> remover(int id) {
    return _banco.transacao('remover serviço', (t) async {
      if ((await _pessoasPagas(t, id)).isNotEmpty) {
        throw _jaPago();
      }
      // Os talhões e as pessoas do serviço saem junto (ON DELETE CASCADE).
      final r = await t.execute('DELETE FROM servico WHERE id_servico = :id', {
        'id': id,
      });
      return r.affectedRows.toInt() > 0;
    });
  }

  /// Quem já recebeu por este serviço. Trava as linhas até o fim da transação.
  Future<Set<int>> _pessoasPagas(MySQLConnection t, int servicoId) async {
    final r = await t.execute(
      'SELECT id_pessoa_equipe FROM servico_pessoa '
      'WHERE id_servico = :id AND id_pagamento_colheita IS NOT NULL FOR UPDATE',
      {'id': servicoId},
    );
    return {for (final l in r.rows) inteiro(l.colAt(0))};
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

  @override
  Future<List<DiaTrabalhado>> diasTrabalhados({
    required DateTime de,
    required DateTime ate,
    int? pessoaId,
  }) => _banco.usar('ler os dias trabalhados', (conexao) async {
    final r = await conexao.execute(
      'SELECT sp.id_pessoa_equipe AS pessoa, s.data_servico AS dia, '
      "MAX(COALESCE(s.unidade_producao = '$unidadeColheita', 0) "
      'AND (sp.quantidade IS NOT NULL OR sp.peso_kg IS NOT NULL) '
      'AND NOT $daClt) AS por_alqueire '
      'FROM servico s JOIN servico_pessoa sp ON sp.id_servico = s.id_servico '
      "WHERE s.data_servico BETWEEN '${dataSql(de)}' AND '${dataSql(ate)}' "
      '${pessoaId == null ? '' : 'AND sp.id_pessoa_equipe = $pessoaId '}'
      'GROUP BY sp.id_pessoa_equipe, s.data_servico',
    );
    return [
      for (final l in r.rows.map((l) => l.assoc()))
        (
          pessoaId: inteiro(l['pessoa']),
          dia: DateTime.parse(l['dia'].toString()),
          porAlqueire: inteiro(l['por_alqueire']) == 1,
        ),
    ];
  });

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
      'SELECT id_servico, id_pessoa_equipe, quantidade, peso_kg, '
      'peso_alqueire_kg, valor_alqueire, id_pagamento_colheita '
      'FROM servico_pessoa '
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
              pesoKg: decimalOuNulo(m['peso_kg']),
              pesoAlqueireKg: decimalOuNulo(m['peso_alqueire_kg']),
              valorAlqueire: decimalOuNulo(m['valor_alqueire']),
              pagamentoId: m['id_pagamento_colheita'] == null
                  ? null
                  : inteiro(m['id_pagamento_colheita']),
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
          importacaoBalancaId: c['id_importacao_balanca'] == null
              ? null
              : inteiro(c['id_importacao_balanca']),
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
