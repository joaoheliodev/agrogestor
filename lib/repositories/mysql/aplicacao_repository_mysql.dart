import 'dart:math';

import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/aplicacao_aplicador.dart';
import 'package:caderno_fazenda/models/aplicacao_insumo.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/repositories/interfaces/aplicacao_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/aplicador_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/insumo_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/operacao_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/talhao_repository.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Guarda as aplicações no MySQL.
///
/// Uma [Aplicacao] ocupa quatro tabelas: `aplicacao` (a linha principal),
/// `aplicacao_talhao` (os talhões), `aplicacao_insumo` (os insumos, com as
/// doses) e `aplicacao_aplicador` (quanto cada equipamento fez, quando foram
/// vários). O [salvar] e o [remover] rodam dentro de uma transação
/// (`START TRANSACTION` / `COMMIT` / `ROLLBACK`): ou gravam tudo ou não
/// gravam nada.
///
/// Para montar uma aplicação lida do banco, o repositório busca a operação, o
/// aplicador, os talhões e os insumos pelos repositórios correspondentes. Por
/// isso eles são recebidos no construtor, e tudo precisa estar salvo (com id)
/// antes de salvar uma aplicação.
///
/// Talhões e insumos têm triggers de auditoria: cada linha gravada ou apagada
/// gera uma linha em `historico_alteracoes`.
class AplicacaoRepositoryMysql implements AplicacaoRepository {
  final ConexaoMysql _banco;
  final OperacaoRepository _operacoes;
  final AplicadorRepository _aplicadores;
  final TalhaoRepository _talhoes;
  final InsumoRepository _insumos;

  /// Cria o repositório. Os repositórios de `operacoes`, `aplicadores`,
  /// `talhoes` e `insumos` precisam usar a mesma conexão.
  AplicacaoRepositoryMysql(
    this._banco, {
    required this._operacoes,
    required this._aplicadores,
    required this._talhoes,
    required this._insumos,
  });

  static const _selecao =
      'SELECT a.id_aplicacao, a.id_operacao, a.id_aplicador, '
      'a.data_aplicacao, a.observacao, a.horas_ate_chuva, '
      'a.motivo_reaplicacao, a.calda_total_l FROM aplicacao a';

  @override
  Future<Aplicacao> salvar(Aplicacao aplicacao) {
    return _banco.usar('salvar aplicação', (conexao) async {
      _exigirTudoSalvo(aplicacao);
      final idAtual = aplicacao.id;
      final valores = <String, Object?>{
        'id_operacao': aplicacao.operacao.id,
        'id_aplicador': aplicacao.aplicador.id,
        'data_aplicacao': dataSql(aplicacao.data),
        'observacao': aplicacao.observacao,
        'horas_ate_chuva': _duasCasas(aplicacao.horasAteChuva),
        'motivo_reaplicacao': aplicacao.motivoReaplicacao?.codigo,
        'calda_total_l': _duasCasas(aplicacao.caldaTotalL),
      };

      await conexao.execute('START TRANSACTION');
      try {
        final int id;
        if (idAtual == null) {
          id = await inserirLinha(conexao, 'aplicacao', valores);
        } else {
          id = idAtual;
          await atualizarLinha(
            conexao,
            'aplicacao',
            'id_aplicacao',
            id,
            valores,
            entidade: 'aplicação',
          );
          await _apagarFilhos(conexao, id);
        }
        await _gravarFilhos(conexao, aplicacao, id);
        await conexao.execute('COMMIT');
        // O id só é guardado depois do COMMIT: se der erro, a aplicação
        // continua sem id, como se nunca tivesse sido salva.
        if (idAtual == null) {
          aplicacao.definirId(id);
        }
      } catch (_) {
        await _desfazer(conexao);
        rethrow;
      }
      return aplicacao;
    });
  }

  @override
  Future<Aplicacao?> buscarPorId(int id) {
    return _banco.usar('buscar aplicação', (conexao) async {
      final lista = await _consultar(
        conexao,
        'WHERE a.id_aplicacao = :id',
        parametros: {'id': id},
      );
      return lista.firstOrNull;
    });
  }

  @override
  Future<List<Aplicacao>> listarTodos() {
    return _banco.usar('listar aplicação', (conexao) {
      return _consultar(conexao, '');
    });
  }

  @override
  Future<List<Aplicacao>> listarPorTalhao(int talhaoId) {
    return _banco.usar('listar aplicação', (conexao) {
      return _consultar(
        conexao,
        'WHERE a.id_aplicacao IN '
        '(SELECT id_aplicacao FROM aplicacao_talhao WHERE id_talhao = :talhao)',
        parametros: {'talhao': talhaoId},
      );
    });
  }

  @override
  Future<List<Aplicacao>> listarPorPeriodo(DateTime de, DateTime ate) {
    return _banco.usar('listar aplicação', (conexao) {
      return _consultar(
        conexao,
        'WHERE a.data_aplicacao BETWEEN :de AND :ate',
        parametros: {'de': dataSql(de), 'ate': dataSql(ate)},
      );
    });
  }

  @override
  Future<List<Aplicacao>> listarRecentes({required int limite, int pular = 0}) {
    return _banco.usar('listar aplicação', (conexao) {
      return _consultar(
        conexao,
        '',
        ordem: 'a.data_aplicacao DESC, a.id_aplicacao DESC',
        pagina: 'LIMIT ${limite.clamp(1, 1000)} OFFSET ${max(pular, 0)}',
      );
    });
  }

  @override
  Future<int> contar() {
    return _banco.usar('contar aplicação', (conexao) async {
      final r = await conexao.execute('SELECT COUNT(*) AS n FROM aplicacao');
      return inteiro(r.rows.first.colByName('n'));
    });
  }

  @override
  Future<List<DateTime>> listarMeses() {
    return _banco.usar('listar aplicação', (conexao) async {
      final r = await conexao.execute(
        'SELECT DISTINCT YEAR(data_aplicacao) AS ano, '
        'MONTH(data_aplicacao) AS mes FROM aplicacao ORDER BY ano, mes',
      );
      return [
        for (final linha in r.rows)
          DateTime(
            inteiro(linha.colByName('ano')),
            inteiro(linha.colByName('mes')),
          ),
      ];
    });
  }

  /// A soma é feita pelo MySQL: com dez anos de uso são dezenas de milhares
  /// de linhas, e trazer todas a cada visita ao Estoque deixaria a tela lenta.
  @override
  Future<List<SaidaDeInsumo>> somarSaidas({required DateTime recentesDesde}) {
    return _banco.usar('somar aplicação', (conexao) async {
      final r = await conexao.execute(
        'SELECT ai.id_insumo, ai.unidade_dose, '
        'SUM(ar.hectares * COALESCE(ai.dose_realizada, 0)) AS consumo, '
        'SUM(IF(a.data_aplicacao >= :desde, '
        'ar.hectares * COALESCE(ai.dose_realizada, 0), 0)) AS recente, '
        'SUM(IF(ai.dose_realizada IS NULL, '
        'ar.hectares * ai.dose_prevista, 0)) AS reservado, '
        'SUM(ar.hectares * GREATEST('
        'COALESCE(ai.dose_realizada, 0) - ai.dose_prevista, 0)) AS desperdicio, '
        'MAX(a.data_aplicacao) AS ultima '
        'FROM aplicacao_insumo ai '
        'JOIN aplicacao a ON a.id_aplicacao = ai.id_aplicacao '
        'JOIN (SELECT at.id_aplicacao, SUM(t.hectares) AS hectares '
        'FROM aplicacao_talhao at JOIN talhao t ON t.id_talhao = at.id_talhao '
        'GROUP BY at.id_aplicacao) ar ON ar.id_aplicacao = ai.id_aplicacao '
        'GROUP BY ai.id_insumo, ai.unidade_dose',
        {'desde': dataSql(recentesDesde)},
      );
      return [
        for (final linha in r.rows)
          (
            insumoId: inteiro(linha.colByName('id_insumo')),
            unidade: linha.colByName('unidade_dose').toString(),
            consumo: decimal(linha.colByName('consumo')),
            consumoRecente: decimal(linha.colByName('recente')),
            reservado: decimal(linha.colByName('reservado')),
            desperdicio: decimal(linha.colByName('desperdicio')),
            ultima: DateTime.parse(linha.colByName('ultima').toString()),
          ),
      ];
    });
  }

  @override
  Future<bool> remover(int id) {
    return _banco.usar('remover aplicação', (conexao) async {
      await conexao.execute('START TRANSACTION');
      try {
        await _apagarFilhos(conexao, id);
        final resultado = await conexao.execute(
          'DELETE FROM aplicacao WHERE id_aplicacao = :id',
          {'id': id},
        );
        await conexao.execute('COMMIT');
        return resultado.affectedRows.toInt() > 0;
      } catch (_) {
        await _desfazer(conexao);
        rethrow;
      }
    });
  }

  /// Confere, antes de abrir a transação, que tudo o que a aplicação usa já
  /// foi salvo (tem id). Sem isso o INSERT falharia no meio da gravação.
  void _exigirTudoSalvo(Aplicacao aplicacao) {
    const aviso = 'salve antes de registrar a aplicação';
    if (aplicacao.operacao.id == null) {
      throw DadoInvalidoException('operação', aviso);
    }
    if (aplicacao.aplicador.id == null) {
      throw DadoInvalidoException('aplicador', aviso);
    }
    for (final e in aplicacao.equipamentos) {
      if (e.aplicador.id == null) {
        throw DadoInvalidoException(e.aplicador.nome, aviso);
      }
    }
    for (final talhao in aplicacao.talhoes) {
      if (talhao.id == null) {
        throw DadoInvalidoException('talhão ${talhao.nome}', aviso);
      }
    }
    for (final item in aplicacao.insumos) {
      if (item.insumo.id == null) {
        throw DadoInvalidoException('insumo ${item.insumo.nome}', aviso);
      }
    }
  }

  Future<void> _gravarFilhos(
    MySQLConnection conexao,
    Aplicacao aplicacao,
    int id,
  ) async {
    for (final talhao in aplicacao.talhoes) {
      await conexao.execute(
        'INSERT INTO aplicacao_talhao (id_aplicacao, id_talhao) '
        'VALUES (:aplicacao, :talhao)',
        {'aplicacao': id, 'talhao': talhao.id},
      );
    }
    for (final item in aplicacao.insumos) {
      final realizada = item.doseRealizada;
      await conexao.execute(
        'INSERT INTO aplicacao_insumo (id_aplicacao, id_insumo, '
        'dose_prevista, dose_realizada, unidade_dose) '
        'VALUES (:aplicacao, :insumo, :prevista, :realizada, :unidade)',
        {
          'aplicacao': id,
          'insumo': item.insumo.id,
          'prevista': arredondar(
            item.dosePrevista,
            AplicacaoInsumo.casasNoBanco,
          ),
          'realizada': realizada == null
              ? null
              : arredondar(realizada, AplicacaoInsumo.casasNoBanco),
          'unidade': item.unidade.texto,
        },
      );
    }
    if (aplicacao.equipamentos.isNotEmpty) {
      await inserirLinhas(conexao, 'aplicacao_aplicador', [
        for (final e in aplicacao.equipamentos)
          {
            'id_aplicacao': id,
            'id_aplicador': e.aplicador.id,
            'hectares': arredondar(e.hectares, 2),
            'taxa_l_ha': _duasCasas(e.taxaLitrosPorHa),
          },
      ]);
    }
  }

  Future<void> _apagarFilhos(MySQLConnection conexao, int id) async {
    for (final tabela in const [
      'aplicacao_insumo',
      'aplicacao_talhao',
      'aplicacao_aplicador',
    ]) {
      await conexao.execute('DELETE FROM $tabela WHERE id_aplicacao = :id', {
        'id': id,
      });
    }
  }

  /// Desfaz a transação. Se até o ROLLBACK falhar (a conexão caiu), o erro
  /// original é o que importa, então este é ignorado.
  Future<void> _desfazer(MySQLConnection conexao) async {
    try {
      await conexao.execute('ROLLBACK');
    } catch (_) {
      // Sem conexão não há o que desfazer; o servidor descarta a transação.
    }
  }

  /// Roda o SELECT padrão com o [filtro] (texto fixo do código com parâmetros
  /// nomeados) e monta as aplicações na [ordem] pedida (a normal é por id).
  Future<List<Aplicacao>> _consultar(
    MySQLConnection conexao,
    String filtro, {
    Map<String, dynamic>? parametros,
    String ordem = 'a.id_aplicacao',
    String pagina = '',
  }) async {
    final resultado = await conexao.execute(
      '$_selecao $filtro ORDER BY $ordem $pagina',
      parametros,
    );
    final linhas = <Map<String, dynamic>>[
      for (final linha in resultado.rows) linha.assoc(),
    ];
    return _montar(conexao, linhas);
  }

  /// Transforma as [linhas] de `aplicacao` em objetos [Aplicacao].
  ///
  /// Os talhões, os insumos e os equipamentos de todas as linhas vêm em três
  /// consultas (e não por aplicação), e cada operação, aplicador, talhão e
  /// insumo é buscado uma única vez, mesmo que várias aplicações o usem. Isso
  /// importa porque cada ida ao banco na AWS leva uma fração de segundo.
  Future<List<Aplicacao>> _montar(
    MySQLConnection conexao,
    List<Map<String, dynamic>> linhas,
  ) async {
    if (linhas.isEmpty) {
      return [];
    }
    // Só números que acabaram de sair do banco: seguro colar no IN (...).
    final ids = [for (final linha in linhas) inteiro(linha['id_aplicacao'])];
    final lista = ids.join(', ');

    final porTalhao = await conexao.execute(
      'SELECT id_aplicacao, id_talhao FROM aplicacao_talhao '
      'WHERE id_aplicacao IN ($lista) ORDER BY id_aplicacao, id_talhao',
    );
    final talhaoIds = <int, List<int>>{};
    for (final linha in porTalhao.rows) {
      final dados = linha.assoc();
      talhaoIds
          .putIfAbsent(inteiro(dados['id_aplicacao']), () => [])
          .add(inteiro(dados['id_talhao']));
    }

    final porInsumo = await conexao.execute(
      'SELECT id_aplicacao, id_insumo, dose_prevista, dose_realizada, '
      'unidade_dose FROM aplicacao_insumo '
      'WHERE id_aplicacao IN ($lista) ORDER BY id_aplicacao, id_insumo',
    );
    final doses = <int, List<Map<String, dynamic>>>{};
    for (final linha in porInsumo.rows) {
      final dados = linha.assoc();
      doses.putIfAbsent(inteiro(dados['id_aplicacao']), () => []).add(dados);
    }

    // O principal vem primeiro, como a pessoa marcou.
    final porEquipamento = await conexao.execute(
      'SELECT e.id_aplicacao, e.id_aplicador, e.hectares, e.taxa_l_ha '
      'FROM aplicacao_aplicador e '
      'JOIN aplicacao a ON a.id_aplicacao = e.id_aplicacao '
      'WHERE e.id_aplicacao IN ($lista) ORDER BY e.id_aplicacao, '
      'e.id_aplicador = a.id_aplicador DESC, e.id_aplicador',
    );
    final divisoes = <int, List<Map<String, dynamic>>>{};
    for (final linha in porEquipamento.rows) {
      final dados = linha.assoc();
      divisoes.putIfAbsent(inteiro(dados['id_aplicacao']), () => []).add(dados);
    }

    final operacoes = <int, Operacao>{};
    final aplicadores = <int, Aplicador>{};
    Future<Aplicador> buscarAplicador(Object? id) async {
      final chave = inteiro(id);
      return aplicadores[chave] ??= await _aplicadores.exigirPorId(
        chave,
        'aplicador',
      );
    }

    final talhoes = <int, Talhao>{};
    final insumos = <int, Insumo>{};

    final aplicacoes = <Aplicacao>[];
    for (final linha in linhas) {
      final id = inteiro(linha['id_aplicacao']);

      final idOperacao = inteiro(linha['id_operacao']);
      final operacao = operacoes[idOperacao] ??= await _operacoes.exigirPorId(
        idOperacao,
        'operação',
      );

      final dosesDaAplicacao = <AplicacaoInsumo>[];
      for (final dados in doses[id] ?? const <Map<String, dynamic>>[]) {
        final idInsumo = inteiro(dados['id_insumo']);
        final insumo = insumos[idInsumo] ??= await _insumos.exigirPorId(
          idInsumo,
          'insumo',
        );
        dosesDaAplicacao.add(
          AplicacaoInsumo(
            insumo: insumo,
            unidade: UnidadeDose.deTexto(dados['unidade_dose'].toString()),
            dosePrevista: _dosePedida(dados['dose_prevista']),
            doseRealizada: decimalOuNulo(dados['dose_realizada']),
          ),
        );
      }

      final talhoesDaAplicacao = <Talhao>[];
      for (final idTalhao in talhaoIds[id] ?? const <int>[]) {
        talhoesDaAplicacao.add(
          talhoes[idTalhao] ??= await _talhoes.exigirPorId(idTalhao, 'talhão'),
        );
      }

      aplicacoes.add(
        Aplicacao(
          id: id,
          data: DateTime.parse(linha['data_aplicacao'].toString()),
          operacao: operacao,
          aplicador: await buscarAplicador(linha['id_aplicador']),
          equipamentos: [
            for (final d in divisoes[id] ?? const <Map<String, dynamic>>[])
              AplicacaoAplicador(
                aplicador: await buscarAplicador(d['id_aplicador']),
                hectares: decimal(d['hectares']),
                taxaLitrosPorHa: decimalOuNulo(d['taxa_l_ha']),
              ),
          ],
          talhoes: talhoesDaAplicacao,
          insumos: dosesDaAplicacao,
          observacao: textoOuNulo(linha['observacao']),
          horasAteChuva: decimalOuNulo(linha['horas_ate_chuva']),
          caldaTotalL: decimalOuNulo(linha['calda_total_l']),
          motivoReaplicacao: _motivoOuNulo(linha['motivo_reaplicacao']),
        ),
      );
    }
    return aplicacoes;
  }

  /// A dose pedida. A versão de antes de 24/12/2026 gravava como zero uma dose
  /// menor que 0,5 mL ou 0,5 g por hectare; ela é lida como 1 mL ou 1 g, porque
  /// recusar uma linha dessas fechava o Início e o Histórico inteiros.
  static double _dosePedida(Object? valor) {
    final dose = decimal(valor);
    return dose == 0 ? 0.001 : dose;
  }

  /// O [valor] com as duas casas da coluna, para não mandar ruído de ponto
  /// flutuante.
  double? _duasCasas(double? valor) {
    return valor == null ? null : arredondar(valor, 2);
  }

  /// Converte o texto da coluna `motivo_reaplicacao`; vazio ou NULL é sem
  /// motivo.
  MotivoReaplicacao? _motivoOuNulo(Object? valor) {
    final texto = textoOuNulo(valor)?.trim();
    return texto == null || texto.isEmpty
        ? null
        : MotivoReaplicacao.deCodigo(texto);
  }
}
