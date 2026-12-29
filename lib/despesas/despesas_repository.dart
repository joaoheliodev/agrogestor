import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/despesas/linhas_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/planilha_despesas_csv.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';

/// Pasta onde as despesas ficam quando o programa roda sem banco.
const String pastaPadraoDeDespesas = 'dados/despesas';

/// Onde ficam guardados os gastos, os pagamentos e o que veio do banco.
///
/// O repositório lê e grava tudo de uma vez: quem muda alguma coisa carrega
/// os [DadosDespesas], troca a linha e manda [gravar]. Três formas, trocáveis
/// sem mexer nas telas:
/// - [DespesasRepositoryMemoria]: testes e demonstração;
/// - [DespesasRepositoryArquivo]: arquivos no computador (funciona sem
///   internet);
/// - `DespesasRepositoryMysql`: as tabelas de `banco/gastos.sql`.
abstract interface class DespesasRepository {
  /// De onde vêm os dados, para mostrar na tela.
  String get origem;

  /// Tudo o que está guardado, só para ler ([DadosDespesas.paraLer]).
  Future<DadosDespesas> carregar();

  /// Grava [dados] e devolve como ficou, com o id de cada linha nova, também
  /// só para ler.
  ///
  /// Com [antes] (o que [carregar] devolveu), só a diferença entre os dois
  /// muda: o que outra pessoa lançou nesse meio tempo fica como está. Sem
  /// [antes], tudo o que está guardado é trocado por [dados].
  ///
  /// [por] é quem está mudando, para o histórico.
  Future<DadosDespesas> gravar(
    DadosDespesas dados, {
    DadosDespesas? antes,
    String por = '',
  });
}

/// Dá um id para cada linha que ainda não tem, sem nunca repetir um que já foi
/// usado (o recibo de um gasto apagado não pode ir parar em outro).
class _Numerador {
  final Map<Type, int> _ultimo = {};

  DadosDespesas numerar(DadosDespesas d) => DadosDespesas(
    contas: _lista(d.contas, (c) => c.id, (c, id) => c.copiar(id: id)),
    contasDoMes: _lista(
      d.contasDoMes,
      (g) => g.id,
      (g, id) => g.copiar(id: id),
    ),
    pagamentos: _lista(d.pagamentos, (p) => p.id, (p, id) => p.copiar(id: id)),
    valoresFixos: _lista(d.valoresFixos, (f) => f.id, (f, id) => f.comId(id)),
    explicacoesFixos: _lista(
      d.explicacoesFixos,
      (e) => e.id,
      (e, id) => e.comId(id),
    ),
    saidasDoBanco: _lista(d.saidasDoBanco, (s) => s.id, (s, id) => s.comId(id)),
    saldos: _lista(d.saldos, (s) => s.id, (s, id) => s.comId(id)),
  );

  List<T> _lista<T>(
    List<T> linhas,
    int? Function(T) id,
    T Function(T, int) comId,
  ) {
    var ultimo = linhas.fold(
      _ultimo[T] ?? 0,
      (maior, linha) => (id(linha) ?? 0) > maior ? id(linha)! : maior,
    );
    final prontas = [
      for (final linha in linhas)
        id(linha) == null ? comId(linha, ++ultimo) : linha,
    ];
    _ultimo[T] = ultimo;
    return prontas;
  }
}

/// Despesas em memória: somem quando o programa fecha.
class DespesasRepositoryMemoria implements DespesasRepository {
  final _numerador = _Numerador();
  late DadosDespesas _dados;

  DespesasRepositoryMemoria([DadosDespesas? dados]) {
    _dados = _numerador.numerar(dados ?? DadosDespesas()).paraLer();
  }

  @override
  String get origem => 'memória (some ao fechar)';

  @override
  Future<DadosDespesas> carregar() async => _dados;

  @override
  Future<DadosDespesas> gravar(
    DadosDespesas dados, {
    DadosDespesas? antes,
    String por = '',
  }) async => _dados = _numerador.numerar(dados).paraLer();
}

/// Despesas em arquivos numa pasta ([pastaPadraoDeDespesas]).
///
/// `gastos.json` guarda tudo. Junto vão três CSVs, um por aba da planilha do
/// Google, para abrir no Excel; eles são refeitos a cada gravação e só são
/// lidos de volta quando ainda não existe o `gastos.json` (pasta de uma versão
/// antiga).
///
/// A pasta `dados/` está no `.gitignore`: são dados reais da fazenda e não
/// vão para o GitHub. Cada gravação passa por um arquivo temporário, para uma
/// queda de luz no meio não corromper o arquivo.
class DespesasRepositoryArquivo implements DespesasRepository {
  final Directory pasta;
  final DateTime Function() _agora;
  final _numerador = _Numerador();

  DespesasRepositoryArquivo(String caminho, {DateTime Function()? agora})
    : pasta = Directory(caminho),
      _agora = agora ?? DateTime.now;

  File get _tudo => File('${pasta.path}/gastos.json');
  File get _cadastro => File('${pasta.path}/cadastro_de_contas.csv');
  File get _contas => File('${pasta.path}/contas_do_mes.csv');
  File get _pagamentos => File('${pasta.path}/pagamentos.csv');

  @override
  String get origem => 'arquivos em ${pasta.path}/';

  @override
  Future<DadosDespesas> carregar() async {
    final texto = await _lerSeExistir(_tudo);
    if (texto == null) {
      return _numerador.numerar(await _carregarCsvs()).paraLer();
    }
    try {
      return _numerador.numerar(dadosDoJson(texto)).paraLer();
    } on FormatException catch (erro) {
      throw PersistenciaException('ler ${_tudo.path}', causa: erro.message);
    }
  }

  Future<DadosDespesas> _carregarCsvs() async {
    final dados = DadosDespesas();
    for (final arquivo in [_cadastro, _contas, _pagamentos]) {
      final texto = await _lerSeExistir(arquivo);
      if (texto == null) {
        continue;
      }
      try {
        final leitura = lerAbaDespesas(texto);
        dados.contas.addAll(leitura.contas);
        dados.contasDoMes.addAll(leitura.contasDoMes);
        dados.pagamentos.addAll(leitura.pagamentos);
      } on FormatException catch (erro) {
        throw PersistenciaException('ler ${arquivo.path}', causa: erro.message);
      }
    }
    return dados;
  }

  /// Null se o arquivo não existe ou está vazio.
  static Future<String?> _lerSeExistir(File arquivo) async {
    try {
      if (!await arquivo.exists()) {
        return null;
      }
      final texto = await arquivo.readAsString();
      return texto.trim().isEmpty ? null : texto;
    } on FileSystemException catch (erro) {
      throw PersistenciaException('ler ${arquivo.path}', causa: erro.message);
    }
  }

  Future<void> _escrever(File arquivo, String texto) async {
    final temporario = File('${arquivo.path}.tmp');
    await temporario.writeAsString(texto, flush: true);
    await temporario.rename(arquivo.path);
  }

  @override
  Future<DadosDespesas> gravar(
    DadosDespesas dados, {
    DadosDespesas? antes,
    String por = '',
  }) async {
    final hoje = _agora();
    final prontos = _numerador.numerar(dados).paraLer();
    try {
      await pasta.create(recursive: true);
      await _escrever(_cadastro, escreverCadastro(prontos));
      await _escrever(_contas, escreverContasDoMes(prontos, hoje));
      await _escrever(_pagamentos, escreverPagamentos(prontos, hoje));
      // Por último: é ele que vale.
      await _escrever(_tudo, dadosEmJson(prontos));
    } on FileSystemException catch (erro) {
      throw PersistenciaException('gravar ${pasta.path}', causa: erro.message);
    }
    return prontos;
  }
}

/// Tudo num texto JSON, para o arquivo usado sem banco.
String dadosEmJson(DadosDespesas dados) =>
    const JsonEncoder.withIndent(' ').convert({
      'contas': [
        for (final c in dados.contas)
          {'id_conta_despesa': c.id, ...colunasDaConta(c)},
      ],
      'gastos': [
        for (final g in dados.contasDoMes)
          {
            'id_conta_mes': g.id,
            'conta': g.conta,
            ...colunasDoGasto(g),
            'pessoas': [for (final p in g.pessoas) colunasDaPessoa(p)],
          },
      ],
      'pagamentos': [
        for (final p in dados.pagamentos)
          {
            'id_pagamento_despesa': p.id,
            'conta': p.conta,
            'mes_referencia': '${p.mesDaConta.iso}-01',
            'numero': p.numeroDaConta,
            ...colunasDoPagamento(p),
            'saida_do_banco': p.saidaDoBanco,
          },
      ],
      'fixos': [
        for (final f in dados.valoresFixos)
          {'id_conta_fixa_valor': f.id, 'conta': f.conta, ...colunasDoFixo(f)},
      ],
      'explicacoes': [
        for (final e in dados.explicacoesFixos)
          {
            'id_conta_fixa_explicacao': e.id,
            'conta': e.conta,
            ...colunasDaExplicacao(e),
          },
      ],
      'saidas_do_banco': [
        for (final s in dados.saidasDoBanco)
          {'id_banco_lancamento': s.id, ...colunasDaSaida(s)},
      ],
      'saldos': [
        for (final s in dados.saldos)
          {'id_saldo_banco': s.id, ...colunasDoSaldo(s)},
      ],
    });

/// Lê o que [dadosEmJson] escreveu. Lança [FormatException] se o arquivo foi
/// cortado ou mexido.
DadosDespesas dadosDoJson(String texto) {
  final Object? raiz = jsonDecode(texto);
  if (raiz is! Map<String, dynamic>) {
    throw const FormatException('o arquivo não é do controle de gastos');
  }
  List<T> lista<T>(String nome, T Function(Linha) ler) => [
    for (final linha in raiz[nome] as List? ?? const []) ler(linha as Linha),
  ];
  try {
    return DadosDespesas(
      contas: lista('contas', lerConta),
      contasDoMes: lista(
        'gastos',
        (l) => lerGasto(
          l,
          pessoas: [
            for (final p in l['pessoas'] as List? ?? const [])
              lerPessoaDoGasto(p as Linha),
          ],
        ),
      ),
      pagamentos: lista('pagamentos', lerPagamento),
      valoresFixos: lista('fixos', lerFixo),
      explicacoesFixos: lista('explicacoes', lerExplicacao),
      saidasDoBanco: lista('saidas_do_banco', lerSaida),
      saldos: lista('saldos', lerSaldo),
    );
  } on TypeError {
    throw const FormatException('o arquivo tem uma linha incompleta');
  }
}
