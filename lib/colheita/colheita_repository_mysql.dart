import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/colheita/medir_colheita_mysql.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/exceptions/registro_nao_encontrado_exception.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/servicos/servico.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Repositório MySQL da colheita (`talhao_alqueire`, `pagamento_colheita` e as
/// colunas de colheita de `servico_pessoa`). Quem soma é o banco.
class ColheitaRepositoryMysql implements ColheitaRepository {
  final ConexaoMysql _banco;

  ColheitaRepositoryMysql(this._banco);

  static const _soma =
      'COUNT(DISTINCT sp.id_pessoa_equipe) AS pessoas, '
      'COUNT(DISTINCT s.data_servico) AS dias, '
      'COALESCE(SUM(sp.quantidade), 0) AS alqueires, '
      'COALESCE(ROUND(SUM(COALESCE(sp.peso_kg, '
      'sp.quantidade * sp.peso_alqueire_kg)), 2), 0) AS quilos, '
      'COALESCE(SUM(ROUND(sp.quantidade * sp.valor_alqueire, 2)), 0) AS valor, '
      'COALESCE(SUM(IF(sp.id_pagamento_colheita IS NULL, 0, '
      'ROUND(sp.quantidade * sp.valor_alqueire, 2))), 0) AS pago, '
      'COALESCE(SUM(sp.peso_alqueire_kg IS NULL), 0) AS sem_peso, '
      'COALESCE(SUM((sp.quantidade IS NULL OR sp.valor_alqueire IS NULL) '
      'AND NOT $daClt), 0) AS sem_valor';

  static const _linha =
      'SELECT s.id_servico, s.data_servico, s.id_importacao_balanca, '
      'st.id_talhao, '
      'sp.id_servico_pessoa, sp.id_pessoa_equipe, sp.quantidade, sp.peso_kg, '
      'sp.peso_alqueire_kg, sp.valor_alqueire, sp.id_pagamento_colheita '
      'FROM $linhasDaColheita';

  static TotalColheita _paraTotal(Map<String, dynamic> l) => TotalColheita(
    pessoas: inteiro(l['pessoas']),
    dias: inteiro(l['dias']),
    alqueires: decimal(l['alqueires']),
    quilos: decimal(l['quilos']),
    valor: decimal(l['valor']),
    pago: decimal(l['pago']),
    semPeso: inteiro(l['sem_peso']),
    semValor: inteiro(l['sem_valor']),
  );

  static LinhaColheita _paraLinha(Map<String, dynamic> l) => LinhaColheita(
    servicoId: inteiro(l['id_servico']),
    data: DateTime.parse(l['data_servico'].toString()),
    talhaoId: inteiro(l['id_talhao']),
    daBalanca: l['id_importacao_balanca'] != null,
    producao: ProducaoPessoa(
      pessoaId: inteiro(l['id_pessoa_equipe']),
      quantidade: decimalOuNulo(l['quantidade']),
      pesoKg: decimalOuNulo(l['peso_kg']),
      pesoAlqueireKg: decimalOuNulo(l['peso_alqueire_kg']),
      valorAlqueire: decimalOuNulo(l['valor_alqueire']),
      pagamentoId: l['id_pagamento_colheita'] == null
          ? null
          : inteiro(l['id_pagamento_colheita']),
    ),
  );

  static const _emAberto = 'sp.id_pagamento_colheita IS NULL AND NOT $daClt';

  /// O recorte em SQL. Só entram números e datas já conferidos.
  static String _onde(FiltroColheita f) {
    final partes = [
      if (f.de != null) "s.data_servico >= '${dataSql(f.de!)}'",
      if (f.ate != null) "s.data_servico <= '${dataSql(f.ate!)}'",
      if (f.talhaoId != null) 'st.id_talhao = ${f.talhaoId}',
      if (f.pessoaId != null) 'sp.id_pessoa_equipe = ${f.pessoaId}',
      if (f.soEmAberto) _emAberto,
    ];
    return partes.isEmpty ? '' : 'WHERE ${partes.join(' AND ')}';
  }

  @override
  Future<List<MedidaAlqueire>> listarMedidas() {
    return _banco.usar('ler peso e valor do alqueire', (conexao) async {
      final r = await conexao.execute(
        'SELECT id_talhao_alqueire, id_talhao, vale_desde, peso_kg, valor '
        'FROM talhao_alqueire ORDER BY vale_desde DESC, id_talhao',
      );
      return [for (final l in r.rows) _paraMedida(l.assoc())];
    });
  }

  static MedidaAlqueire _paraMedida(Map<String, dynamic> l) => MedidaAlqueire(
    id: inteiro(l['id_talhao_alqueire']),
    talhaoId: inteiro(l['id_talhao']),
    valeDesde: DateTime.parse(l['vale_desde'].toString()),
    pesoKg: decimalOuNulo(l['peso_kg']),
    valor: decimalOuNulo(l['valor']),
  );

  @override
  Future<int> salvarMedidas(List<MedidaAlqueire> medidas) {
    if (medidas.isEmpty) {
      return Future.value(0);
    }
    return _banco.usar('salvar peso e valor do alqueire', (conexao) {
      return conexao.transactional((t) async {
        for (final m in medidas) {
          await t.execute(
            'INSERT INTO talhao_alqueire (id_talhao, vale_desde, peso_kg, valor) '
            'VALUES (:talhao, :desde, :peso, :valor) AS nova '
            'ON DUPLICATE KEY UPDATE '
            'peso_kg = COALESCE(nova.peso_kg, talhao_alqueire.peso_kg), '
            'valor = COALESCE(nova.valor, talhao_alqueire.valor)',
            {
              'talhao': m.talhaoId,
              'desde': dataSql(m.valeDesde),
              'peso': m.pesoKg == null ? null : arredondar(m.pesoKg!, 2),
              'valor': m.valor == null ? null : arredondar(m.valor!, 2),
            },
          );
        }
        return medirColheita(
          t,
          talhaoIds: {for (final m in medidas) m.talhaoId},
        );
      });
    });
  }

  @override
  Future<int> removerMedida(int id) {
    return _banco.usar('tirar peso e valor do alqueire', (conexao) {
      return conexao.transactional((t) async {
        final r = await t.execute(
          'SELECT id_talhao FROM talhao_alqueire '
          'WHERE id_talhao_alqueire = :id FOR UPDATE',
          {'id': id},
        );
        if (r.rows.isEmpty) {
          throw RegistroNaoEncontradoException('peso e valor', id);
        }
        final talhaoId = inteiro(r.rows.first.colAt(0));
        final antes = await _quilosSemPeso(t, talhaoId);
        await t.execute(
          'DELETE FROM talhao_alqueire WHERE id_talhao_alqueire = :id',
          {'id': id},
        );
        final mudou = await medirColheita(t, talhaoIds: [talhaoId]);
        if (await _quilosSemPeso(t, talhaoId) > antes) {
          throw pesoEmUso();
        }
        return mudou;
      });
    });
  }

  @override
  Future<int> trocarSoClt(int pessoaId, {required bool soClt}) =>
      _banco.transacao('trocar quem recebe só CLT', (t) async {
        final r = await t.execute(
          'UPDATE $linhasDaColheita '
          'SET sp.valor_alqueire = ${soClt ? '0' : 'NULL'} '
          'WHERE sp.id_pessoa_equipe = $pessoaId '
          'AND sp.id_pagamento_colheita IS NULL '
          'AND ${soClt ? 'NOT ' : ''}$daClt',
        );
        if (!soClt) {
          await medirColheita(t, pessoaId: pessoaId);
        }
        return r.affectedRows.toInt();
      });

  /// Quantas produções em quilos deste talhão estão sem a conta em alqueires.
  Future<int> _quilosSemPeso(MySQLConnection t, int talhaoId) async {
    final r = await t.execute(
      'SELECT COUNT(*) FROM $linhasDaColheita '
      'WHERE st.id_talhao = $talhaoId AND sp.peso_kg IS NOT NULL '
      'AND sp.quantidade IS NULL',
    );
    return inteiro(r.rows.first.colAt(0));
  }

  @override
  Future<TotalColheita> total(FiltroColheita filtro) {
    return _banco.usar('somar a colheita', (conexao) async {
      final r = await conexao.execute(
        'SELECT $_soma FROM $linhasDaColheita ${_onde(filtro)}',
      );
      return _paraTotal(r.rows.first.assoc());
    });
  }

  @override
  Future<Map<int, TotalColheita>> porTalhao(FiltroColheita filtro) =>
      _somarPor('st.id_talhao', filtro);

  @override
  Future<Map<int, TotalColheita>> porPessoa(FiltroColheita filtro) =>
      _somarPor('sp.id_pessoa_equipe', filtro);

  Future<Map<int, TotalColheita>> _somarPor(
    String coluna,
    FiltroColheita filtro,
  ) {
    return _banco.usar('somar a colheita', (conexao) async {
      final r = await conexao.execute(
        'SELECT $coluna AS chave, $_soma FROM $linhasDaColheita '
        '${_onde(filtro)} GROUP BY $coluna',
      );
      return {
        for (final l in r.rows.map((l) => l.assoc()))
          inteiro(l['chave']): _paraTotal(l),
      };
    });
  }

  @override
  Future<List<LancamentoColhido>> lancamentos(
    FiltroColheita filtro, {
    required int limite,
    int pular = 0,
  }) {
    return _banco.usar('listar a colheita', (conexao) async {
      final r = await conexao.execute(
        'SELECT s.id_servico, s.data_servico, s.id_operacao, '
        's.id_lancamento_campo, s.id_importacao_balanca, '
        'MIN(st.id_talhao) AS id_talhao, '
        'SUM(sp.id_pagamento_colheita IS NOT NULL) AS pagas, $_soma '
        'FROM $linhasDaColheita ${_onde(filtro)} GROUP BY s.id_servico '
        'ORDER BY s.data_servico DESC, s.id_servico DESC '
        'LIMIT $limite OFFSET $pular',
      );
      return [
        for (final l in r.rows.map((l) => l.assoc()))
          LancamentoColhido(
            servicoId: inteiro(l['id_servico']),
            data: DateTime.parse(l['data_servico'].toString()),
            talhaoId: inteiro(l['id_talhao']),
            operacaoId: inteiro(l['id_operacao']),
            total: _paraTotal(l),
            pagas: inteiro(l['pagas']),
            lancamentoCampoId: l['id_lancamento_campo'] == null
                ? null
                : inteiro(l['id_lancamento_campo']),
            importacaoBalancaId: l['id_importacao_balanca'] == null
                ? null
                : inteiro(l['id_importacao_balanca']),
          ),
      ];
    });
  }

  @override
  Future<int> contarLancamentos(FiltroColheita filtro) {
    return _banco.usar('contar a colheita', (conexao) async {
      final r = await conexao.execute(
        'SELECT COUNT(DISTINCT s.id_servico) '
        'FROM $linhasDaColheita ${_onde(filtro)}',
      );
      return inteiro(r.rows.first.colAt(0));
    });
  }

  @override
  Future<List<int>> anos() {
    return _banco.usar('ler os anos de colheita', (conexao) async {
      final r = await conexao.execute(
        'SELECT DISTINCT YEAR(s.data_servico) AS ano '
        'FROM $linhasDaColheita ORDER BY ano DESC',
      );
      return [for (final l in r.rows) inteiro(l.colAt(0))];
    });
  }

  @override
  Future<List<LinhaColheita>> linhas(FiltroColheita filtro) =>
      _linhas(_onde(filtro));

  @override
  Future<List<LinhaColheita>> linhasDoPagamento(int pagamentoId) =>
      _linhas('WHERE sp.id_pagamento_colheita = $pagamentoId');

  Future<List<LinhaColheita>> _linhas(String onde) {
    return _banco.usar('ler o que cada um colheu', (conexao) async {
      final r = await conexao.execute(
        '$_linha $onde ORDER BY s.data_servico, s.id_servico',
      );
      return [for (final l in r.rows) _paraLinha(l.assoc())];
    });
  }

  @override
  Future<Set<int>> jaColheram({
    required DateTime data,
    required int talhaoId,
    required Iterable<int> pessoaIds,
    int? exceto,
  }) {
    if (pessoaIds.isEmpty) {
      return Future.value(const {});
    }
    return _banco.usar('conferir a colheita do dia', (conexao) async {
      final r = await conexao.execute(
        'SELECT DISTINCT sp.id_pessoa_equipe FROM $linhasDaColheita '
        "WHERE s.data_servico = '${dataSql(data)}' "
        'AND st.id_talhao = $talhaoId '
        'AND sp.id_pessoa_equipe IN (${pessoaIds.join(', ')})'
        '${exceto == null ? '' : ' AND s.id_servico <> $exceto'}',
      );
      return {for (final l in r.rows) inteiro(l.colAt(0))};
    });
  }

  static const _saldo =
      "SUM(IF(tipo = 'adiantamento', valor, -desconto_adiantamento))";

  @override
  Future<Map<int, double>> saldosDeAdiantamento() {
    return _banco.usar('ler adiantamentos', (conexao) async {
      final r = await conexao.execute(
        'SELECT id_pessoa_equipe, $_saldo AS saldo FROM pagamento_colheita '
        'WHERE desfeito_em IS NULL GROUP BY id_pessoa_equipe HAVING saldo > 0',
      );
      return {for (final l in r.rows) inteiro(l.colAt(0)): decimal(l.colAt(1))};
    });
  }

  /// Adiantamento em aberto da pessoa, com os pagamentos dela travados até o
  /// fim da transação.
  Future<double> _saldoDe(MySQLConnection t, int pessoaId) async {
    await t.execute(
      'SELECT id_pagamento_colheita FROM pagamento_colheita '
      'WHERE id_pessoa_equipe = $pessoaId FOR UPDATE',
    );
    final r = await t.execute(
      'SELECT COALESCE($_saldo, 0) FROM pagamento_colheita '
      'WHERE id_pessoa_equipe = $pessoaId AND desfeito_em IS NULL',
    );
    return decimal(r.rows.first.colAt(0));
  }

  @override
  Future<void> gravarAcertos(List<AcertoDeDias> acertos) {
    return _banco.usar('gravar o acerto', (conexao) async {
      final ids = await conexao.transactional((t) async {
        return [
          for (final (:acerto, :dias) in acertos)
            await _gravarAcerto(t, acerto, dias),
        ];
      });
      for (final (i, id) in ids.indexed) {
        acertos[i].acerto.definirId(id);
      }
    });
  }

  Future<int> _gravarAcerto(
    MySQLConnection t,
    PagamentoColheita acerto,
    Set<DateTime> dias,
  ) async {
    if (dias.isEmpty) {
      throw somaMudou();
    }
    final r = await t.execute(
      '$_linha WHERE sp.id_pessoa_equipe = ${acerto.pessoaId} '
      'AND $_emAberto '
      "AND s.data_servico IN (${dias.map((d) => "'${dataSql(d)}'").join(', ')}) "
      'FOR UPDATE OF sp',
    );
    final ids = <int>[];
    final alqueires = <double>[];
    final valores = <double>[];
    for (final l in r.rows.map((l) => l.assoc())) {
      final p = _paraLinha(l).producao;
      final valor = p.valor;
      if (valor == null) {
        throw somaMudou();
      }
      ids.add(inteiro(l['id_servico_pessoa']));
      alqueires.add(p.quantidade!);
      valores.add(valor);
    }
    if (ids.isEmpty ||
        somar(alqueires) != acerto.alqueires ||
        somar(valores) != acerto.valorColheita) {
      throw somaMudou();
    }
    if (acerto.desconto > 0 &&
        acerto.desconto > await _saldoDe(t, acerto.pessoaId)) {
      throw saldoMenor();
    }
    final novo = await _inserir(t, acerto);
    await t.execute(
      'UPDATE servico_pessoa SET id_pagamento_colheita = $novo '
      'WHERE id_servico_pessoa IN (${ids.join(', ')})',
    );
    return novo;
  }

  @override
  Future<void> gravarAdiantamento(PagamentoColheita adiantamento) {
    return _banco.usar('gravar o adiantamento', (conexao) async {
      adiantamento.definirId(await _inserir(conexao, adiantamento));
    });
  }

  Future<int> _inserir(MySQLConnection t, PagamentoColheita p) {
    return inserirLinha(t, 'pagamento_colheita', {
      'id_pessoa_equipe': p.pessoaId,
      'tipo': p.tipo.codigo,
      'data_pagamento': dataSql(p.data),
      'alqueires': p.alqueires,
      'valor_colheita': p.valorColheita,
      'desconto_adiantamento': p.desconto,
      'valor': p.valor,
      'forma': p.forma?.texto,
      'chave_pix': p.chavePix,
      'cheque_numero': p.cheque?.numero,
      'cheque_banco': p.cheque?.banco,
      'cheque_bom_para': p.cheque?.bomPara == null
          ? null
          : dataSql(p.cheque!.bomPara!),
      'criado_por': p.criadoPor,
      'criado_em': _dataHoraSql(p.criadoEm ?? DateTime.now()),
    });
  }

  @override
  Future<void> cancelarGravacao(Iterable<int> pagamentoIds) {
    if (pagamentoIds.isEmpty) {
      return Future.value();
    }
    final quais = 'WHERE id_pagamento_colheita IN (${pagamentoIds.join(', ')})';
    return _banco.usar('cancelar o pagamento', (conexao) {
      return conexao.transactional((t) async {
        await t.execute(
          'UPDATE servico_pessoa SET id_pagamento_colheita = NULL $quais',
        );
        await t.execute('DELETE FROM pagamento_colheita $quais');
      });
    });
  }

  @override
  Future<void> desfazer(
    Iterable<int> pagamentoIds, {
    required String por,
    required DateTime quando,
  }) {
    return _banco.usar('desfazer o pagamento', (conexao) {
      return conexao.transactional((t) async {
        for (final id in pagamentoIds) {
          await _desfazer(t, id, por, quando);
        }
      });
    });
  }

  Future<void> _desfazer(
    MySQLConnection t,
    int id,
    String por,
    DateTime quando,
  ) async {
    final r = await t.execute(
      '$_pagamento WHERE id_pagamento_colheita = $id FOR UPDATE',
    );
    if (r.rows.isEmpty) {
      throw RegistroNaoEncontradoException('pagamento', id);
    }
    final p = _paraPagamento(r.rows.first.assoc());
    if (p.desfeito) {
      return;
    }
    if (!p.acerto && p.valor > await _saldoDe(t, p.pessoaId)) {
      throw adiantamentoDescontado();
    }
    await t.execute(
      'UPDATE servico_pessoa SET id_pagamento_colheita = NULL '
      'WHERE id_pagamento_colheita = $id',
    );
    await medirColheita(t, pessoaId: p.pessoaId);
    await t.execute(
      'UPDATE pagamento_colheita '
      'SET desfeito_por = :por, desfeito_em = :quando '
      'WHERE id_pagamento_colheita = :id',
      {'por': por, 'quando': _dataHoraSql(quando), 'id': id},
    );
  }

  @override
  Future<PagamentoColheita?> buscarPagamento(int id) {
    return _banco.usar('buscar o pagamento', (conexao) async {
      final r = await conexao.execute(
        '$_pagamento WHERE id_pagamento_colheita = $id',
      );
      return r.rows.isEmpty ? null : _paraPagamento(r.rows.first.assoc());
    });
  }

  @override
  Future<List<PagamentoColheita>> pagamentos({
    int? pessoaId,
    required int limite,
    int pular = 0,
  }) {
    return _banco.usar('listar pagamentos da colheita', (conexao) async {
      final r = await conexao.execute(
        '$_pagamento ${_deQuem(pessoaId)} '
        'ORDER BY data_pagamento DESC, id_pagamento_colheita DESC '
        'LIMIT $limite OFFSET $pular',
      );
      return [for (final l in r.rows) _paraPagamento(l.assoc())];
    });
  }

  @override
  Future<int> contarPagamentos({int? pessoaId}) {
    return _banco.usar('contar pagamentos da colheita', (conexao) async {
      final r = await conexao.execute(
        'SELECT COUNT(*) FROM pagamento_colheita ${_deQuem(pessoaId)}',
      );
      return inteiro(r.rows.first.colAt(0));
    });
  }

  static String _deQuem(int? pessoaId) =>
      pessoaId == null ? '' : 'WHERE id_pessoa_equipe = $pessoaId';

  static const _pagamento = 'SELECT * FROM pagamento_colheita';

  static PagamentoColheita _paraPagamento(Map<String, dynamic> l) {
    final forma = textoOuNulo(l['forma']);
    final numero = textoOuNulo(l['cheque_numero']);
    final bomPara = textoOuNulo(l['cheque_bom_para']);
    final cheque = numero == null
        ? null
        : ChequeColheita(
            numero: numero,
            banco: textoOuNulo(l['cheque_banco']) ?? '',
            bomPara: bomPara == null ? null : DateTime.parse(bomPara),
          );
    final comum = (
      id: inteiro(l['id_pagamento_colheita']),
      pessoaId: inteiro(l['id_pessoa_equipe']),
      data: DateTime.parse(l['data_pagamento'].toString()),
      forma: forma == null ? null : FormaPagamentoColheita.deTexto(forma),
      chavePix: textoOuNulo(l['chave_pix']),
      criadoPor: textoOuNulo(l['criado_por']),
      criadoEm: _dataHoraUtc(l['criado_em']),
      desfeitoPor: textoOuNulo(l['desfeito_por']),
      desfeitoEm: _dataHoraUtc(l['desfeito_em']),
    );
    final tipo = TipoPagamentoColheita.deCodigo(l['tipo'].toString());
    if (tipo == TipoPagamentoColheita.adiantamento) {
      return PagamentoColheita.adiantamento(
        id: comum.id,
        pessoaId: comum.pessoaId,
        data: comum.data,
        valor: decimal(l['valor']),
        forma: comum.forma!,
        chavePix: comum.chavePix,
        cheque: cheque,
        criadoPor: comum.criadoPor,
        criadoEm: comum.criadoEm,
        desfeitoPor: comum.desfeitoPor,
        desfeitoEm: comum.desfeitoEm,
      );
    }
    return PagamentoColheita.acerto(
      id: comum.id,
      pessoaId: comum.pessoaId,
      data: comum.data,
      alqueires: decimal(l['alqueires']),
      valorColheita: decimal(l['valor_colheita']),
      desconto: decimal(l['desconto_adiantamento']),
      forma: comum.forma,
      chavePix: comum.chavePix,
      cheque: cheque,
      criadoPor: comum.criadoPor,
      criadoEm: comum.criadoEm,
      desfeitoPor: comum.desfeitoPor,
      desfeitoEm: comum.desfeitoEm,
    );
  }

  /// Hora em UTC, como o banco guarda.
  static String _dataHoraSql(DateTime quando) =>
      quando.toUtc().toIso8601String().substring(0, 19).replaceFirst('T', ' ');

  static DateTime? _dataHoraUtc(Object? valor) => valor == null
      ? null
      : DateTime.parse('${valor.toString().replaceFirst(' ', 'T')}Z');
}
