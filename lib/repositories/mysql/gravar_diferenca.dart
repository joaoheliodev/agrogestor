/// Gravar só o que mudou.
///
/// Despesas, folha e compras são listas que a tela lê, muda uma linha e manda
/// gravar inteiras. Apagar e escrever tudo de novo a cada clique passava de 8
/// segundos com dez anos de dados. Aqui a lista é comparada com o que está no
/// banco, e só a diferença vira comando.
///
/// Como em `ajuda_mysql.dart`, nome de tabela e de coluna vem sempre de
/// constante do repositório; o que a pessoa digitou passa por [literalSql].
library;

import 'dart:math';

import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Uma linha que já está no banco.
typedef LinhaGravada<T> = ({int id, T linha});

/// O que falta fazer para uma tabela ficar igual a uma lista.
class Diferenca<T> {
  /// Os ids das linhas que saíram da lista.
  final List<int> apagar = [];

  /// As linhas que continuam, com algum valor trocado.
  final List<LinhaGravada<T>> alterar = [];

  /// As linhas que ainda não estão no banco.
  final List<T> inserir = [];

  /// Compara o que está [noBanco] com a lista [nova].
  ///
  /// [conteudo] é tudo o que se grava da linha: conteúdo igual não gera
  /// comando. [chave] diz quando é a mesma linha com um valor trocado (a mesma
  /// conta no mesmo mês). Linhas repetidas contam uma a uma: com duas iguais
  /// no banco e uma na lista, sai uma.
  Diferenca({
    required Iterable<LinhaGravada<T>> noBanco,
    required Iterable<T> nova,
    required Object Function(T linha) chave,
    required Object Function(T linha) conteudo,
  }) {
    final porConteudo = _agrupar(noBanco, conteudo);
    final semIgual = [
      for (final linha in nova)
        if (_tirarUma(porConteudo[conteudo(linha)]) == null) linha,
    ];
    final porChave = _agrupar(porConteudo.values.expand((l) => l), chave);
    for (final linha in semIgual) {
      final antiga = _tirarUma(porChave[chave(linha)]);
      if (antiga == null) {
        inserir.add(linha);
      } else {
        alterar.add((id: antiga.id, linha: linha));
      }
    }
    apagar.addAll(porChave.values.expand((l) => l).map((l) => l.id));
  }

  static Map<Object, List<LinhaGravada<T>>> _agrupar<T>(
    Iterable<LinhaGravada<T>> linhas,
    Object Function(T linha) por,
  ) {
    final grupos = <Object, List<LinhaGravada<T>>>{};
    for (final l in linhas) {
      (grupos[por(l.linha)] ??= []).add(l);
    }
    return grupos;
  }

  static LinhaGravada<T>? _tirarUma<T>(List<LinhaGravada<T>>? grupo) =>
      grupo == null || grupo.isEmpty ? null : grupo.removeLast();
}

/// Os valores de uma linha num texto só, para comparar com outra. O separador
/// é um caractere que não se digita.
String conteudoDaLinha(Map<String, Object?> valores) =>
    valores.values.join('\u0001');

/// Quantas linhas vão num mesmo comando.
const int _linhasPorComando = 500;

/// Insere as [linhas], todas com as mesmas colunas, e devolve os ids gerados,
/// na mesma ordem.
Future<List<int>> inserirLinhas(
  MySQLConnection conexao,
  String tabela,
  List<Map<String, Object?>> linhas,
) async {
  final ids = <int>[];
  for (final lote in _emLotes(linhas)) {
    final colunas = lote.first.keys;
    final valores = [
      for (final linha in lote)
        '(${[for (final c in colunas) literalSql(linha[c])].join(', ')})',
    ];
    final resultado = await conexao.execute(
      'INSERT INTO $tabela (${colunas.join(', ')}) VALUES ${valores.join(', ')}',
    );
    // Num INSERT de várias linhas o MySQL numera em sequência e devolve o
    // primeiro número.
    final primeiro = resultado.lastInsertID.toInt();
    ids.addAll([for (var n = 0; n < lote.length; n++) primeiro + n]);
  }
  return ids;
}

/// Apaga as linhas de [tabela] com esses [ids].
Future<void> apagarLinhas(
  MySQLConnection conexao,
  String tabela,
  String colunaId,
  List<int> ids,
) async {
  for (final lote in _emLotes(ids)) {
    await conexao.execute(
      'DELETE FROM $tabela WHERE $colunaId IN (${lote.join(', ')})',
    );
  }
}

Iterable<List<T>> _emLotes<T>(List<T> itens) sync* {
  for (var i = 0; i < itens.length; i += _linhasPorComando) {
    yield itens.sublist(i, min(i + _linhasPorComando, itens.length));
  }
}
