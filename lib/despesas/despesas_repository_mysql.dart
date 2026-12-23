import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Despesas nas tabelas `conta_despesa`, `conta_mes` e `pagamento_despesa`
/// do MySQL (script `banco/despesas.sql`).
///
/// [gravar] deixa o banco igual aos dados recebidos mexendo só no que mudou,
/// dentro de uma transação: ou grava tudo, ou nada.
class DespesasRepositoryMysql implements DespesasRepository {
  final ConexaoMysql _banco;

  DespesasRepositoryMysql(this._banco);

  @override
  String get origem => 'MySQL na AWS (tabelas de despesas)';

  @override
  Future<DadosDespesas> carregar() {
    return _banco.usar('ler despesas', (conexao) async {
      final gravadas = await _ler(conexao);
      return DadosDespesas(
        contas: [for (final c in gravadas.contas) c.linha],
        contasDoMes: [for (final m in gravadas.meses) m.linha],
        pagamentos: [for (final p in gravadas.pagamentos) p.linha],
      );
    });
  }

  static Future<_Gravadas> _ler(MySQLConnection conexao) async {
    final contas = await conexao.execute(
      'SELECT id_conta_despesa, nome, tipo, em_uso, observacao '
      'FROM conta_despesa ORDER BY nome',
    );
    final meses = await conexao.execute(
      'SELECT m.id_conta_mes, c.nome, m.mes_referencia, m.valor, '
      'm.vencimento, m.observacao FROM conta_mes m '
      'JOIN conta_despesa c ON c.id_conta_despesa = m.id_conta_despesa '
      'ORDER BY m.mes_referencia, c.nome',
    );
    final pagamentos = await conexao.execute(
      'SELECT p.id_pagamento_despesa, c.nome, m.mes_referencia, p.forma, '
      'p.valor, p.data_pagamento, p.numero_cheque, p.quem_recebeu, '
      'p.data_desconto, p.observacao '
      'FROM pagamento_despesa p '
      'JOIN conta_mes m ON m.id_conta_mes = p.id_conta_mes '
      'JOIN conta_despesa c ON c.id_conta_despesa = m.id_conta_despesa '
      'ORDER BY p.data_pagamento, p.id_pagamento_despesa',
    );
    return (
      contas: [
        for (final l in contas.rows.map((r) => r.assoc()))
          (
            id: inteiro(l['id_conta_despesa']),
            linha: ContaDespesa(
              nome: l['nome'].toString(),
              tipo: TipoConta.ler(l['tipo'].toString()) ?? TipoConta.variavel,
              emUso: l['em_uso'].toString() != '0',
              observacao: textoOuNulo(l['observacao']) ?? '',
            ),
          ),
      ],
      meses: [
        for (final l in meses.rows.map((r) => r.assoc()))
          (
            id: inteiro(l['id_conta_mes']),
            linha: ContaDoMes(
              conta: l['nome'].toString(),
              mes: _mes(l['mes_referencia']),
              valor: decimal(l['valor']),
              vencimento: _data(l['vencimento']),
              observacao: textoOuNulo(l['observacao']) ?? '',
            ),
          ),
      ],
      pagamentos: [
        for (final l in pagamentos.rows.map((r) => r.assoc()))
          (
            id: inteiro(l['id_pagamento_despesa']),
            linha: Pagamento(
              conta: l['nome'].toString(),
              mesDaConta: _mes(l['mes_referencia']),
              forma:
                  FormaPagamento.ler(l['forma'].toString()) ??
                  FormaPagamento.pix,
              valor: decimal(l['valor']),
              data: _data(l['data_pagamento']),
              numeroCheque: textoOuNulo(l['numero_cheque']) ?? '',
              quemRecebeu: textoOuNulo(l['quem_recebeu']) ?? '',
              dataDesconto: _data(l['data_desconto']),
              observacao: textoOuNulo(l['observacao']) ?? '',
            ),
          ),
      ],
    );
  }

  static Competencia _mes(Object? valor) =>
      Competencia.de(DateTime.parse(valor.toString()));

  static DateTime? _data(Object? valor) {
    final texto = textoOuNulo(valor);
    return texto == null ? null : DateTime.tryParse(texto);
  }

  @override
  Future<void> gravar(DadosDespesas dados) async {
    final faltando = ligacoesQueFaltam(dados);
    if (faltando.isNotEmpty) {
      throw PersistenciaException(
        'gravar despesas',
        causa:
            'o banco exige que toda conta esteja no cadastro e todo pagamento '
            'tenha a sua linha em "Contas do mês". Falta: '
            '${faltando.take(5).join('; ')}'
            '${faltando.length > 5 ? ' (e mais ${faltando.length - 5})' : ''}',
      );
    }
    await _banco.usar('gravar despesas', (conexao) async {
      await conexao.transactional((t) => _gravarDiferenca(t, dados));
    });
  }

  static Future<void> _gravarDiferenca(
    MySQLConnection t,
    DadosDespesas dados,
  ) async {
    final antes = await _ler(t);
    final contas = Diferenca(
      noBanco: antes.contas,
      nova: dados.contas,
      chave: (c) => normalizar(c.nome),
      conteudo: (c) => conteudoDaLinha(_colunasDaConta(c)),
    );
    final meses = Diferenca(
      noBanco: antes.meses,
      nova: dados.contasDoMes,
      chave: (m) => _chave(m.conta, m.mes),
      conteudo: (m) =>
          (_chave(m.conta, m.mes), conteudoDaLinha(_colunasDoMes(m))),
    );
    final pagamentos = Diferenca(
      noBanco: antes.pagamentos,
      nova: dados.pagamentos,
      // O que não muda quando se dá baixa num cheque ou se corrige um nome.
      chave: (p) => (
        _chave(p.conta, p.mesDaConta),
        p.forma,
        arredondar(p.valor, 2),
        p.data,
        p.numeroCheque.trim(),
      ),
      conteudo: (p) => (
        _chave(p.conta, p.mesDaConta),
        conteudoDaLinha(_colunasDoPagamento(p)),
      ),
    );

    // As tabelas dependem uma da outra: apaga de baixo para cima e grava de
    // cima para baixo.
    await apagarLinhas(t, _pagamento, _idPagamento, pagamentos.apagar);
    await apagarLinhas(t, _contaMes, _idContaMes, meses.apagar);
    await apagarLinhas(t, _contaDespesa, _idConta, contas.apagar);

    final idDaConta = {
      for (final c in antes.contas) normalizar(c.linha.nome): c.id,
    };
    for (final c in contas.alterar) {
      await _alterar(
        t,
        _contaDespesa,
        _idConta,
        c.id,
        _colunasDaConta(c.linha),
      );
    }
    final contasNovas = await inserirLinhas(t, _contaDespesa, [
      for (final c in contas.inserir) _colunasDaConta(c),
    ]);
    for (final (i, c) in contas.inserir.indexed) {
      idDaConta[normalizar(c.nome)] = contasNovas[i];
    }

    final idDoMes = {
      for (final m in antes.meses) _chave(m.linha.conta, m.linha.mes): m.id,
    };
    for (final m in meses.alterar) {
      await _alterar(t, _contaMes, _idContaMes, m.id, _colunasDoMes(m.linha));
    }
    final mesesNovos = await inserirLinhas(t, _contaMes, [
      for (final m in meses.inserir)
        {_idConta: idDaConta[normalizar(m.conta)], ..._colunasDoMes(m)},
    ]);
    for (final (i, m) in meses.inserir.indexed) {
      idDoMes[_chave(m.conta, m.mes)] = mesesNovos[i];
    }

    for (final p in pagamentos.alterar) {
      await _alterar(
        t,
        _pagamento,
        _idPagamento,
        p.id,
        _colunasDoPagamento(p.linha),
      );
    }
    await inserirLinhas(t, _pagamento, [
      for (final p in pagamentos.inserir)
        {
          _idContaMes: idDoMes[_chave(p.conta, p.mesDaConta)],
          ..._colunasDoPagamento(p),
        },
    ]);
  }

  static const _contaDespesa = 'conta_despesa';
  static const _idConta = 'id_conta_despesa';
  static const _contaMes = 'conta_mes';
  static const _idContaMes = 'id_conta_mes';
  static const _pagamento = 'pagamento_despesa';
  static const _idPagamento = 'id_pagamento_despesa';

  static Future<void> _alterar(
    MySQLConnection t,
    String tabela,
    String colunaId,
    int id,
    Map<String, Object?> valores,
  ) => atualizarLinha(t, tabela, colunaId, id, valores, entidade: tabela);

  static Map<String, Object?> _colunasDaConta(ContaDespesa c) => {
    'nome': c.nome,
    'tipo': c.tipo.texto,
    'em_uso': c.emUso ? 1 : 0,
    'observacao': c.observacao,
  };

  static Map<String, Object?> _colunasDoMes(ContaDoMes m) => {
    'mes_referencia': dataSql(DateTime(m.mes.ano, m.mes.mes)),
    'valor': arredondar(m.valor, 2),
    'vencimento': m.vencimento == null ? null : dataSql(m.vencimento!),
    'observacao': m.observacao,
  };

  static Map<String, Object?> _colunasDoPagamento(Pagamento p) => {
    'forma': p.forma.texto,
    'valor': arredondar(p.valor, 2),
    'data_pagamento': p.data == null ? null : dataSql(p.data!),
    'numero_cheque': p.eCheque && p.numeroCheque.trim().isNotEmpty
        ? p.numeroCheque.trim()
        : null,
    'quem_recebeu': p.quemRecebeu,
    'data_desconto': p.eCheque && p.dataDesconto != null
        ? dataSql(p.dataDesconto!)
        : null,
    'observacao': p.observacao,
  };

  static ChaveContaMes _chave(String conta, Competencia mes) =>
      (normalizar(conta), mes);
}

/// O que está nas três tabelas, com o id de cada linha.
typedef _Gravadas = ({
  List<LinhaGravada<ContaDespesa>> contas,
  List<LinhaGravada<ContaDoMes>> meses,
  List<LinhaGravada<Pagamento>> pagamentos,
});

/// O que impede gravar no banco: conta do mês sem cadastro, pagamento sem
/// conta do mês, ou a mesma conta duas vezes no mesmo mês.
List<String> ligacoesQueFaltam(DadosDespesas dados) {
  final indice = IndiceDespesas(dados);
  final faltam = <String>[];
  final vistas = <ChaveContaMes>{};
  for (final m in dados.contasDoMes) {
    if (indice.conta(m.conta) == null) {
      faltam.add('conta "${m.conta}" no cadastro');
    }
    if (!vistas.add(indice.chave(m.conta, m.mes))) {
      faltam.add('"${m.chave}" aparece duas vezes em Contas do mês');
    }
  }
  for (final p in dados.pagamentos) {
    if (indice.contaDoMes(p.conta, p.mesDaConta) == null) {
      faltam.add('"${p.chave}" em Contas do mês');
    }
  }
  final nomes = <String>{};
  for (final c in dados.contas) {
    if (!nomes.add(normalizar(c.nome))) {
      faltam.add('conta "${c.nome}" repetida no cadastro');
    }
  }
  return faltam.toSet().toList();
}

/// Onde guardar as despesas: no MySQL quando ele está conectado; senão nos
/// CSVs de [pastaPadraoDeDespesas].
DespesasRepository escolherRepositorioDeDespesas(
  ConexaoMysql? conexao, {
  String pasta = pastaPadraoDeDespesas,
}) {
  return conexao == null
      ? DespesasRepositoryArquivo(pasta)
      : DespesasRepositoryMysql(conexao);
}
