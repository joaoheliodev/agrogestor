import 'dart:convert';

import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/linhas_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';
import 'package:mysql_client_plus/exception.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

const _contaDespesa = 'conta_despesa';
const _idConta = 'id_conta_despesa';
const _contaMes = 'conta_mes';
const _idGasto = 'id_conta_mes';
const _pessoa = 'conta_mes_pessoa';
const _pagamento = 'pagamento_despesa';
const _idPagamento = 'id_pagamento_despesa';
const _fixo = 'conta_fixa_valor';
const _idFixo = 'id_conta_fixa_valor';
const _explicacao = 'conta_fixa_explicacao';
const _idExplicacao = 'id_conta_fixa_explicacao';
const _saida = 'banco_lancamento';
const _idSaida = 'id_banco_lancamento';
const _saldo = 'saldo_banco';
const _idSaldo = 'id_saldo_banco';

/// Tudo o que [DespesasRepositoryMysql.carregar] lê.
const _tabelas = [
  _contaDespesa,
  _contaMes,
  _pessoa,
  _pagamento,
  _fixo,
  _explicacao,
  _saida,
  _saldo,
];

/// Gastos nas tabelas do MySQL (`banco/despesas.sql` e `banco/gastos.sql`).
///
/// [gravar] mexe só no que mudou, dentro de uma transação: ou grava tudo, ou
/// nada. Cada gasto, pagamento e valor fixo incluído, mudado ou apagado fica
/// em `historico_alteracoes`, com quem fez.
class DespesasRepositoryMysql implements DespesasRepository {
  final ConexaoMysql _banco;

  /// A última leitura e a soma das tabelas naquela hora. Ler tudo de novo a
  /// cada tela levava 3 segundos com dez anos de gastos.
  ({String soma, DadosDespesas dados})? _lidos;

  DespesasRepositoryMysql(this._banco);

  @override
  String get origem => 'MySQL na AWS (tabelas de despesas)';

  @override
  Future<DadosDespesas> carregar() =>
      _banco.usar('ler despesas', (conexao) async {
        final soma = await _somaDasTabelas(conexao);
        final lidos = _lidos;
        if (lidos != null && lidos.soma == soma) {
          return lidos.dados;
        }
        final dados = await _ler(conexao);
        _lidos = (soma: soma, dados: dados);
        return dados;
      });

  /// Muda quando qualquer linha muda, também se quem mexeu foi outro programa
  /// (uma cópia que voltou, por exemplo). Dentro de uma transação, vê só o que
  /// ela vê.
  static Future<String> _somaDasTabelas(MySQLConnection conexao) async {
    final somas = await conexao.execute(
      'CHECKSUM TABLE ${_tabelas.join(', ')}',
    );
    return [for (final l in somas.rows) l.assoc()['Checksum']].join(' ');
  }

  static Future<DadosDespesas> _ler(MySQLConnection conexao) async {
    Future<List<Linha>> linhas(String sql) async => [
      for (final linha in (await conexao.execute(sql)).rows) linha.assoc(),
    ];
    final pessoas = <int, List<PessoaDoGasto>>{};
    for (final l in await linhas(
      'SELECT $_idGasto, id_pessoa_equipe, valor FROM $_pessoa '
      'ORDER BY $_idGasto, id_pessoa_equipe',
    )) {
      (pessoas[inteiro(l[_idGasto])] ??= []).add(lerPessoaDoGasto(l));
    }
    return DadosDespesas(
      contas: [
        for (final l in await linhas('SELECT * FROM $_contaDespesa'))
          lerConta(l),
      ],
      contasDoMes: [
        for (final l in await linhas(
          'SELECT c.nome AS conta, m.* FROM $_contaMes m '
          'JOIN $_contaDespesa c ON c.$_idConta = m.$_idConta',
        ))
          lerGasto(l, pessoas: pessoas[inteiro(l[_idGasto])] ?? const []),
      ],
      pagamentos: [
        for (final l in await linhas(
          'SELECT c.nome AS conta, m.mes_referencia, m.numero, '
          'b.chave AS saida_do_banco, p.* FROM $_pagamento p '
          'JOIN $_contaMes m ON m.$_idGasto = p.$_idGasto '
          'JOIN $_contaDespesa c ON c.$_idConta = m.$_idConta '
          'LEFT JOIN $_saida b ON b.$_idSaida = p.$_idSaida',
        ))
          lerPagamento(l),
      ],
      valoresFixos: [
        for (final l in await linhas(
          'SELECT c.nome AS conta, f.* FROM $_fixo f '
          'JOIN $_contaDespesa c ON c.$_idConta = f.$_idConta',
        ))
          lerFixo(l),
      ],
      explicacoesFixos: [
        for (final l in await linhas(
          'SELECT c.nome AS conta, e.* FROM $_explicacao e '
          'JOIN $_contaDespesa c ON c.$_idConta = e.$_idConta',
        ))
          lerExplicacao(l),
      ],
      saidasDoBanco: [
        for (final l in await linhas('SELECT * FROM $_saida')) lerSaida(l),
      ],
      saldos: [
        for (final l in await linhas('SELECT * FROM $_saldo')) lerSaldo(l),
      ],
    ).paraLer();
  }

  @override
  Future<DadosDespesas> gravar(
    DadosDespesas dados, {
    DadosDespesas? antes,
    String por = '',
  }) async {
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
    return _banco.usar('gravar despesas', (conexao) async {
      try {
        return await conexao.transactional((t) async {
          // O resultado só serve para as próximas telas se partiu do que está
          // no banco agora.
          final soma = await _somaDasTabelas(t);
          final lidos = _lidos;
          final emDia =
              antes == null ||
              (identical(antes, lidos?.dados) && soma == lidos?.soma);
          final gravacao = _Gravacao(t, antes ?? await _ler(t), dados, por);
          final depois = (await gravacao.fazer()).paraLer();
          _lidos = emDia
              ? (soma: await _somaDasTabelas(t), dados: depois)
              : null;
          return depois;
        });
      } on MySQLServerException catch (erro) {
        final paraArrumar = _oQueArrumar(erro.message);
        if (paraArrumar != null) {
          throw paraArrumar;
        }
        rethrow;
      }
    });
  }

  /// A recusa do banco que quem está lançando consegue arrumar. Null quando é
  /// defeito, e não algo que a pessoa escreveu.
  static DadoInvalidoException? _oQueArrumar(String recusa) => switch (recusa) {
    _ when recusa.contains('uq_conta_despesa_nome') => DadoInvalidoException(
      'tipo de gasto',
      'já existe um com esse nome. Escolha na lista ou escreva outro nome',
    ),
    _ when recusa.contains('fk_cmpessoa_pessoa') => DadoInvalidoException(
      'funcionário',
      'um dos marcados não está mais na equipe. Marque de novo',
    ),
    _ => null,
  };
}

/// Uma gravação: compara o que estava no banco com os dados novos e manda só
/// a diferença.
class _Gravacao {
  final MySQLConnection t;
  final DadosDespesas antes;
  final DadosDespesas dados;
  final String por;
  final IndiceDespesas _nomes;

  _Gravacao(this.t, this.antes, this.dados, this.por) : _nomes = dados.indice;

  String _nome(String conta) => _nomes.nome(conta);

  ChaveGasto _chaveDoGasto(ContaDoMes g) =>
      _nomes.chave(g.conta, g.mes, g.numero);

  static Diferenca<T> _comparar<T>(
    List<T> antes,
    List<T> depois, {
    required int? Function(T) id,
    required Object Function(T) chave,
    required Object Function(T) conteudo,
  }) => Diferenca(
    noBanco: [for (final linha in antes) (id: id(linha)!, linha: linha)],
    nova: depois,
    id: id,
    chave: chave,
    conteudo: conteudo,
  );

  late final _contas = _comparar(
    antes.contas,
    dados.contas,
    id: (c) => c.id,
    chave: (c) => _nome(c.nome),
    conteudo: (c) => conteudoDaLinha(colunasDaConta(c)),
  );
  late final _gastos = _comparar(
    antes.contasDoMes,
    dados.contasDoMes,
    id: (g) => g.id,
    chave: _chaveDoGasto,
    conteudo: (g) => (
      _nome(g.conta),
      conteudoDaLinha(colunasDoGasto(g)),
      _conteudoDasPessoas(g),
    ),
  );
  late final _pagamentos = _comparar(
    antes.pagamentos,
    dados.pagamentos,
    id: (p) => p.id,
    // O que não muda quando se dá baixa num cheque ou se corrige um nome.
    chave: (p) => (
      _nomes.chave(p.conta, p.mesDaConta, p.numeroDaConta),
      p.forma,
      arredondar(p.valor, 2),
      p.data,
      p.numeroCheque.trim(),
    ),
    conteudo: (p) => (
      _nomes.chave(p.conta, p.mesDaConta, p.numeroDaConta),
      conteudoDaLinha(colunasDoPagamento(p)),
      p.saidaDoBanco,
    ),
  );
  late final _fixos = _comparar(
    antes.valoresFixos,
    dados.valoresFixos,
    id: (f) => f.id,
    chave: (f) => (_nome(f.conta), f.aPartirDe),
    conteudo: (f) => (_nome(f.conta), conteudoDaLinha(colunasDoFixo(f))),
  );
  late final _explicacoes = _comparar(
    antes.explicacoesFixos,
    dados.explicacoesFixos,
    id: (e) => e.id,
    chave: (e) => (_nome(e.conta), e.mes),
    conteudo: (e) => (_nome(e.conta), conteudoDaLinha(colunasDaExplicacao(e))),
  );
  late final _saidas = _comparar(
    antes.saidasDoBanco,
    dados.saidasDoBanco,
    id: (s) => s.id,
    chave: (s) => s.chave,
    conteudo: (s) => conteudoDaLinha(colunasDaSaida(s)),
  );
  late final _saldos = _comparar(
    antes.saldos,
    dados.saldos,
    id: (s) => s.id,
    chave: (s) => s.lugar,
    conteudo: (s) => conteudoDaLinha(colunasDoSaldo(s)),
  );

  static String _conteudoDasPessoas(ContaDoMes g) =>
      [for (final p in g.pessoas) conteudoDaLinha(colunasDaPessoa(p))]
          .join('\u0002');

  Future<DadosDespesas> fazer() async {
    // As tabelas dependem uma da outra: apaga de baixo para cima e grava de
    // cima para baixo.
    await apagarLinhas(t, _pagamento, _idPagamento, _pagamentos.apagar);
    await apagarLinhas(t, _contaMes, _idGasto, _gastos.apagar);
    await apagarLinhas(t, _fixo, _idFixo, _fixos.apagar);
    await apagarLinhas(t, _explicacao, _idExplicacao, _explicacoes.apagar);
    await apagarLinhas(t, _contaDespesa, _idConta, _contas.apagar);
    await apagarLinhas(t, _saida, _idSaida, _saidas.apagar);
    await apagarLinhas(t, _saldo, _idSaldo, _saldos.apagar);

    final contas = _juntar(
      dados.contas,
      await _gravar(_contas, _contaDespesa, _idConta, colunasDaConta),
      (c, id) => c.id == id ? c : c.copiar(id: id),
    );
    final idDaConta = {for (final c in contas) _nome(c.nome): c.id};
    final saidas = _juntar(
      dados.saidasDoBanco,
      await _gravar(_saidas, _saida, _idSaida, colunasDaSaida),
      (s, id) => s.id == id ? s : s.comId(id),
    );
    final idDaSaida = {for (final s in saidas) s.chave: s.id};
    final gastos = _juntar(
      dados.contasDoMes,
      await _gravar(
        _gastos,
        _contaMes,
        _idGasto,
        (g) => {_idConta: idDaConta[_nome(g.conta)], ...colunasDoGasto(g)},
      ),
      (g, id) => g.id == id ? g : g.copiar(id: id),
    );
    await _gravarPessoas(gastos);
    final idDoGasto = {for (final g in gastos) _chaveDoGasto(g): g.id};
    final pagamentos = _juntar(
      dados.pagamentos,
      await _gravar(
        _pagamentos,
        _pagamento,
        _idPagamento,
        (p) => {
          _idGasto:
              idDoGasto[_nomes.chave(p.conta, p.mesDaConta, p.numeroDaConta)],
          ...colunasDoPagamento(p),
          _idSaida: idDaSaida[p.saidaDoBanco],
        },
      ),
      (p, id) => p.id == id ? p : p.copiar(id: id),
    );
    final fixos = _juntar(
      dados.valoresFixos,
      await _gravar(
        _fixos,
        _fixo,
        _idFixo,
        (f) => {_idConta: idDaConta[_nome(f.conta)], ...colunasDoFixo(f)},
      ),
      (f, id) => f.id == id ? f : f.comId(id),
    );
    final explicacoes = _juntar(
      dados.explicacoesFixos,
      await _gravar(
        _explicacoes,
        _explicacao,
        _idExplicacao,
        (e) => {_idConta: idDaConta[_nome(e.conta)], ...colunasDaExplicacao(e)},
      ),
      (e, id) => e.id == id ? e : e.comId(id),
    );
    final saldos = _juntar(
      dados.saldos,
      await _gravar(_saldos, _saldo, _idSaldo, colunasDoSaldo),
      (s, id) => s.id == id ? s : s.comId(id),
    );
    final depois = DadosDespesas(
      contas: contas,
      contasDoMes: gastos,
      pagamentos: pagamentos,
      valoresFixos: fixos,
      explicacoesFixos: explicacoes,
      saidasDoBanco: saidas,
      saldos: saldos,
    );
    await _anotarHistorico(depois);
    return depois;
  }

  /// Altera e insere as linhas de [diferenca] e devolve o id de cada linha da
  /// lista nova, na ordem dela.
  Future<List<int>> _gravar<T>(
    Diferenca<T> diferenca,
    String tabela,
    String colunaId,
    Linha Function(T linha) colunas,
  ) async {
    for (final l in diferenca.alterar) {
      await atualizarLinha(
        t,
        tabela,
        colunaId,
        l.id,
        colunas(l.linha),
        entidade: tabela,
      );
    }
    final novos = await inserirLinhas(t, tabela, [
      for (final linha in diferenca.inserir) colunas(linha),
    ]);
    return diferenca.idsDepoisDeInserir(novos);
  }

  static List<T> _juntar<T>(
    List<T> linhas,
    List<int> ids,
    T Function(T linha, int id) comId,
  ) => [for (final (i, linha) in linhas.indexed) comId(linha, ids[i])];

  /// Regrava as pessoas dos gastos novos e dos que mudaram de pessoa ou de
  /// valor.
  Future<void> _gravarPessoas(List<ContaDoMes> gastos) async {
    final antigas = {
      for (final g in antes.contasDoMes)
        if (g.pessoas.isNotEmpty) g.id: _conteudoDasPessoas(g),
    };
    final mudaram = [
      for (final g in gastos)
        if (_conteudoDasPessoas(g) != (antigas[g.id] ?? '')) g,
    ];
    await apagarLinhas(t, _pessoa, _idGasto, [
      for (final g in mudaram)
        if (antigas.containsKey(g.id)) g.id!,
    ]);
    await inserirLinhas(t, _pessoa, [
      for (final g in mudaram)
        for (final p in g.pessoas) {_idGasto: g.id, ...colunasDaPessoa(p)},
    ]);
  }

  // -------------------------------------------------------------------------
  // Histórico
  // -------------------------------------------------------------------------

  /// Acima disto (trazer uma planilha inteira) o histórico guarda só um
  /// resumo.
  static const int _linhasNoHistorico = 200;

  Future<void> _anotarHistorico(DadosDespesas depois) async {
    final linhas = [
      ..._historicoDe(
        _contaMes,
        antes.contasDoMes,
        depois.contasDoMes,
        _gastos,
        (g) => g.id,
        (g) => {
          'conta': g.conta,
          ...colunasDoGasto(g),
          'pessoas': [for (final p in g.pessoas) colunasDaPessoa(p)],
        },
      ),
      ..._historicoDe(
        _pagamento,
        antes.pagamentos,
        depois.pagamentos,
        _pagamentos,
        (p) => p.id,
        (p) => {
          'conta': p.conta,
          'mes_referencia': '${p.mesDaConta.iso}-01',
          'numero': p.numeroDaConta,
          ...colunasDoPagamento(p),
        },
      ),
      ..._historicoDe(
        _fixo,
        antes.valoresFixos,
        depois.valoresFixos,
        _fixos,
        (f) => f.id,
        (f) => {'conta': f.conta, ...colunasDoFixo(f)},
      ),
      // Do banco, só o que alguém escreveu: as linhas já dizem quem trouxe.
      ..._historicoDe(
        _saida,
        antes.saidasDoBanco,
        depois.saidasDoBanco,
        _saidas,
        (s) => s.id,
        colunasDaSaida,
      ).where((l) => l['acao'] == 'UPDATE'),
    ];
    if (linhas.length <= _linhasNoHistorico) {
      await inserirLinhas(t, 'historico_alteracoes', linhas);
      return;
    }
    await inserirLinhas(t, 'historico_alteracoes', [
      _linhaDoHistorico(_contaMes, 'vários', 'UPDATE', null, {
        'linhas_mudadas': linhas.length,
      }),
    ]);
  }

  Iterable<Linha> _historicoDe<T>(
    String tabela,
    List<T> antigas,
    List<T> novas,
    Diferenca<T> diferenca,
    int? Function(T) id,
    Linha Function(T) dados,
  ) sync* {
    final mudou = {for (final l in diferenca.alterar) l.id};
    final apagou = diferenca.apagar.toSet();
    final velhas = {
      for (final linha in antigas)
        if (mudou.contains(id(linha)) || apagou.contains(id(linha)))
          id(linha)!: linha,
    };
    for (final chave in apagou) {
      yield _linhaDoHistorico(
        tabela,
        '$chave',
        'DELETE',
        dados(velhas[chave] as T),
        null,
      );
    }
    for (final (i, linha) in novas.indexed) {
      final chave = id(linha)!;
      if (diferenca.ids[i] == null) {
        yield _linhaDoHistorico(tabela, '$chave', 'INSERT', null, dados(linha));
      } else if (mudou.contains(chave)) {
        yield _linhaDoHistorico(
          tabela,
          '$chave',
          'UPDATE',
          dados(velhas[chave] as T),
          dados(linha),
        );
      }
    }
  }

  Linha _linhaDoHistorico(
    String tabela,
    String chave,
    String acao,
    Linha? antes,
    Linha? depois,
  ) => {
    'tabela_afetada': tabela,
    'chave_registro': chave,
    'acao': acao,
    'dados_anteriores': antes == null ? null : jsonEncode(antes),
    'dados_novos': depois == null ? null : jsonEncode(depois),
    'usuario': por.isEmpty ? 'sistema' : por,
  };
}

/// O que impede gravar no banco: gasto sem tipo no cadastro, pagamento sem
/// gasto, saída do banco que não existe ou nome repetido.
List<String> ligacoesQueFaltam(DadosDespesas dados) {
  final indice = dados.indice;
  final faltam = <String>[];
  void conferirConta(String conta) {
    if (indice.conta(conta) == null) {
      faltam.add('conta "$conta" no cadastro');
    }
  }

  final vistos = <ChaveGasto>{};
  for (final g in dados.contasDoMes) {
    conferirConta(g.conta);
    if (!vistos.add(indice.chave(g.conta, g.mes, g.numero))) {
      faltam.add('"${g.chave}" aparece duas vezes em Contas do mês');
    }
  }
  final saidas = {for (final s in dados.saidasDoBanco) s.chave};
  for (final p in dados.pagamentos) {
    if (indice.gastoDe(p) == null) {
      faltam.add('"${p.chave}" em Contas do mês');
    }
    if (p.saidaDoBanco != null && !saidas.contains(p.saidaDoBanco)) {
      faltam.add('a saída do banco do pagamento de "${p.chave}"');
    }
  }
  for (final f in dados.valoresFixos) {
    conferirConta(f.conta);
  }
  for (final e in dados.explicacoesFixos) {
    conferirConta(e.conta);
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
/// arquivos de [pastaPadraoDeDespesas].
DespesasRepository escolherRepositorioDeDespesas(
  ConexaoMysql? conexao, {
  String pasta = pastaPadraoDeDespesas,
}) {
  return conexao == null
      ? DespesasRepositoryArquivo(pasta)
      : DespesasRepositoryMysql(conexao);
}
