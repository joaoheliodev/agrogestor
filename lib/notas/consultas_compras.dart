import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Um intervalo de datas para as consultas. [inicio] e [fim] entram (o dia
/// todo). Sem início ou sem fim, o intervalo fica aberto daquele lado.
class Periodo {
  final DateTime? inicio;
  final DateTime? fim;
  final String descricao;

  const Periodo(this.inicio, this.fim, this.descricao);

  const Periodo.tudo() : inicio = null, fim = null, descricao = 'Tudo';

  factory Periodo.ano(int ano) {
    return Periodo(DateTime(ano), DateTime(ano, 12, 31), 'Ano de $ano');
  }

  factory Periodo.mes(int ano, int mes) {
    return Periodo(
      DateTime(ano, mes),
      DateTime(ano, mes + 1, 0),
      '${primeiraMaiuscula(nomesDosMeses[mes - 1])} de $ano',
    );
  }

  /// Os 12 meses que terminam no mês de [hoje] (inclusive).
  factory Periodo.ultimos12Meses(DateTime hoje) {
    return Periodo(
      DateTime(hoje.year, hoje.month - 11),
      DateTime(hoje.year, hoje.month + 1, 0),
      'Últimos 12 meses',
    );
  }

  factory Periodo.entre(DateTime inicio, DateTime fim) {
    return Periodo(inicio, fim, 'De ${dataBr(inicio)} a ${dataBr(fim)}');
  }

  /// Linha sem data só entra no período "Tudo".
  bool contem(DateTime? data) {
    if (data == null) {
      return inicio == null && fim == null;
    }
    final dia = DateTime(data.year, data.month, data.day);
    if (inicio != null && dia.isBefore(inicio!)) {
      return false;
    }
    if (fim != null && dia.isAfter(fim!)) {
      return false;
    }
    return true;
  }

  List<ItemNota> filtrar(List<ItemNota> itens) {
    return itens.where((i) => contem(i.data)).toList();
  }
}

double _total(Iterable<ItemNota> itens) {
  return itens.fold(0.0, (soma, i) => soma + (i.valorTotal ?? 0));
}

/// Uma linha de uma consulta agrupada: "Cooxupé: R$ 50.000,00 em 12 notas".
class Grupo {
  final String nome;
  final List<ItemNota> itens;
  final double total;

  /// Parte do total do período, de 0 a 100.
  final double percentual;

  Grupo(this.nome, this.itens, double totalGeral)
    : total = _total(itens),
      percentual = totalGeral > 0 ? _total(itens) / totalGeral * 100 : 0;

  int get quantidadeDeNotas {
    return {
      for (final i in itens)
        if (i.numeroNf.isNotEmpty) i.chaveNota,
    }.length;
  }

  /// Soma das quantidades, só quando todas as linhas usam a mesma unidade.
  ({double quantidade, String unidade})? get quantidadeTotal {
    final unidades = {for (final i in itens) i.unidade};
    if (unidades.length != 1 || itens.any((i) => i.quantidade == null)) {
      return null;
    }
    return (
      quantidade: itens.fold(0.0, (s, i) => s + i.quantidade!),
      unidade: itens.first.unidadeCurta,
    );
  }
}

/// Agrupa por um campo e ordena do maior gasto para o menor. Linha com o
/// campo vazio vai para "(sem ...)".
List<Grupo> agrupar(
  List<ItemNota> itens,
  String Function(ItemNota item) campo, {
  String vazio = '(não informado)',
}) {
  final totalGeral = _total(itens);
  final grupos = <String, List<ItemNota>>{};
  final nomes = <String, String>{};
  for (final item in itens) {
    final nome = campo(item).trim();
    final chave = normalizar(nome);
    nomes.putIfAbsent(chave, () => nome.isEmpty ? vazio : nome);
    grupos.putIfAbsent(chave, () => []).add(item);
  }
  final lista = [
    for (final e in grupos.entries) Grupo(nomes[e.key]!, e.value, totalGeral),
  ];
  lista.sort((a, b) => b.total.compareTo(a.total));
  return lista;
}

/// Agrupa espécie e descrição juntas: "Insumos > Herbicida".
List<Grupo> porTipo(List<ItemNota> itens) {
  return agrupar(itens, (i) {
    if (i.especie.isEmpty && i.descricao.isEmpty) {
      return '';
    }
    return i.descricao.isEmpty ? i.especie : '${i.especie} > ${i.descricao}';
  });
}

/// O gasto de um mês.
class GastoDoMes {
  final int ano;
  final int mes;
  final double total;
  final int linhas;

  const GastoDoMes(this.ano, this.mes, this.total, this.linhas);

  String get rotulo => mesCurto(ano, mes);
}

/// O gasto mês a mês, em ordem de data, incluindo os meses sem compra entre o
/// primeiro e o último (para o gráfico não pular meses).
List<GastoDoMes> gastosPorMes(List<ItemNota> itens) {
  final comData = itens.where((i) => i.data != null).toList();
  if (comData.isEmpty) {
    return [];
  }
  final somas = <int, double>{};
  final contagem = <int, int>{};
  for (final i in comData) {
    final chave = i.data!.year * 12 + i.data!.month - 1;
    somas[chave] = (somas[chave] ?? 0) + (i.valorTotal ?? 0);
    contagem[chave] = (contagem[chave] ?? 0) + 1;
  }
  final primeiro = somas.keys.reduce((a, b) => a < b ? a : b);
  final ultimo = somas.keys.reduce((a, b) => a > b ? a : b);
  return [
    for (var k = primeiro; k <= ultimo; k++)
      GastoDoMes(k ~/ 12, k % 12 + 1, somas[k] ?? 0, contagem[k] ?? 0),
  ];
}

/// O resumo que abre as consultas.
class ResumoGastos {
  final double total;
  final int linhas;
  final int notas;
  final DateTime? primeiraData;
  final DateTime? ultimaData;
  final ItemNota? maiorCompra;
  final double mediaPorMes;
  final List<Grupo> topEspecies;
  final List<Grupo> topLojas;

  const ResumoGastos({
    required this.total,
    required this.linhas,
    required this.notas,
    required this.primeiraData,
    required this.ultimaData,
    required this.maiorCompra,
    required this.mediaPorMes,
    required this.topEspecies,
    required this.topLojas,
  });
}

ResumoGastos resumir(List<ItemNota> itens) {
  final datas = [for (final i in itens) ?i.data]..sort();
  final meses = gastosPorMes(itens);
  ItemNota? maior;
  for (final i in itens) {
    if ((i.valorTotal ?? 0) > (maior?.valorTotal ?? -1)) {
      maior = i;
    }
  }
  final total = _total(itens);
  return ResumoGastos(
    total: total,
    linhas: itens.length,
    notas: {
      for (final i in itens)
        if (i.numeroNf.isNotEmpty) i.chaveNota,
    }.length,
    primeiraData: datas.firstOrNull,
    ultimaData: datas.lastOrNull,
    maiorCompra: maior,
    mediaPorMes: meses.isEmpty ? 0 : total / meses.length,
    topEspecies: agrupar(itens, (i) => i.especie).take(5).toList(),
    topLojas: agrupar(itens, (i) => i.loja).take(5).toList(),
  );
}

/// Uma compra no histórico de preço, com a variação em relação à anterior.
class PontoDePreco {
  final ItemNota item;
  final double preco;

  /// Variação em % sobre a compra anterior (null na primeira).
  final double? variacao;

  const PontoDePreco(this.item, this.preco, this.variacao);
}

/// O histórico de preço de um produto, em ordem de data.
class HistoricoDePreco {
  final String produto;
  final String unidade;
  final List<PontoDePreco> pontos;

  const HistoricoDePreco(this.produto, this.unidade, this.pontos);

  double get menor =>
      pontos.map((p) => p.preco).reduce((a, b) => a < b ? a : b);

  double get maior =>
      pontos.map((p) => p.preco).reduce((a, b) => a > b ? a : b);

  double get medio => pontos.fold(0.0, (s, p) => s + p.preco) / pontos.length;

  /// Variação do primeiro para o último preço, em %.
  double? get variacaoTotal {
    if (pontos.length < 2 || pontos.first.preco == 0) {
      return null;
    }
    return (pontos.last.preco / pontos.first.preco - 1) * 100;
  }
}

/// Produtos cujo nome contém todas as palavras da [busca] (sem ligar para
/// acento), com o número de compras de cada um, do mais comprado ao menos.
List<(String, int)> produtosParecidos(List<ItemNota> itens, String busca) {
  final termos = normalizar(busca).split(' ').where((t) => t.isNotEmpty);
  final contagem = <String, int>{};
  final nomes = <String, String>{};
  for (final i in itens) {
    final nome = normalizar(i.produto);
    if (termos.every(nome.contains)) {
      nomes.putIfAbsent(nome, () => i.produto);
      contagem[nome] = (contagem[nome] ?? 0) + 1;
    }
  }
  final lista = [for (final e in contagem.entries) (nomes[e.key]!, e.value)];
  lista.sort((a, b) => b.$2.compareTo(a.$2));
  return lista;
}

/// O histórico de preço de [produto] (nome exato, sem ligar para acento).
///
/// O preço comparado é total ÷ quantidade (por litro, por kg ou por unidade),
/// que vale para qualquer tamanho de embalagem. Compras sem quantidade ou sem
/// valor ficam de fora.
HistoricoDePreco? historicoDePreco(List<ItemNota> itens, String produto) {
  final alvo = normalizar(produto);
  final compras =
      itens
          .where(
            (i) =>
                normalizar(i.produto) == alvo &&
                i.precoPorMedida != null &&
                i.data != null,
          )
          .toList()
        ..sort((a, b) => a.data!.compareTo(b.data!));
  if (compras.isEmpty) {
    return null;
  }
  final pontos = <PontoDePreco>[];
  for (final c in compras) {
    final preco = c.precoPorMedida!;
    final anterior = pontos.lastOrNull?.preco;
    pontos.add(
      PontoDePreco(
        c,
        preco,
        anterior == null || anterior == 0 ? null : (preco / anterior - 1) * 100,
      ),
    );
  }
  return HistoricoDePreco(
    compras.first.produto,
    compras.first.unidadeCurta,
    pontos,
  );
}

/// Procura compras por produto, loja, descrição, espécie ou número da nota.
List<ItemNota> procurar(List<ItemNota> itens, String busca) {
  final termos = normalizar(busca).split(' ').where((t) => t.isNotEmpty);
  return itens.where((i) {
    final texto = normalizar(
      '${i.produto} ${i.loja} ${i.especie} ${i.descricao} ${i.numeroNf}',
    );
    return termos.every(texto.contains);
  }).toList()..sort(_maisRecentePrimeiro);
}

int _maisRecentePrimeiro(ItemNota a, ItemNota b) {
  final da = a.data;
  final db = b.data;
  if (da == null || db == null) {
    return da == null ? (db == null ? 0 : 1) : -1;
  }
  return db.compareTo(da);
}

/// Uma nota fiscal inteira (todas as linhas de mesma loja e número), ou uma
/// compra sem nota, com o [numero] vazio.
class NotaResumida {
  final String loja;
  final String numero;
  final DateTime? data;
  final List<ItemNota> itens;

  NotaResumida(this.loja, this.numero, this.data, this.itens);

  double get total => _total(itens);
}

/// As notas fiscais, da mais recente para a mais antiga.
List<NotaResumida> notasFiscais(List<ItemNota> itens) => [
  for (final nota in comprasPorNota(itens))
    if (nota.numero.isNotEmpty) nota,
];

/// Todas as compras, juntas por nota, da mais recente para a mais antiga. A
/// compra sem número de nota entra sozinha.
List<NotaResumida> comprasPorNota(List<ItemNota> itens) {
  final grupos = <String, List<ItemNota>>{};
  final notas = <NotaResumida>[];
  for (final i in itens) {
    if (i.numeroNf.isEmpty) {
      notas.add(NotaResumida(i.loja, '', i.data, [i]));
    } else {
      grupos.putIfAbsent(i.chaveNota, () => []).add(i);
    }
  }
  for (final g in grupos.values) {
    notas.add(
      NotaResumida(
        g.first.loja,
        g.first.numeroNf,
        ([for (final i in g) ?i.data]..sort()).firstOrNull,
        g,
      ),
    );
  }
  return notas..sort((a, b) {
    final (da, db) = (a.data, b.data);
    if (da == null || db == null) {
      return da == null ? (db == null ? 0 : 1) : -1;
    }
    final porData = db.compareTo(da);
    // Notas do mesmo dia ficam sempre na mesma ordem, para a página 2 não
    // repetir o que já apareceu na 1.
    return porData != 0
        ? porData
        : '${a.loja} ${a.numero}'.compareTo('${b.loja} ${b.numero}');
  });
}

/// As compras mais recentes primeiro.
List<ItemNota> maisRecentes(List<ItemNota> itens) {
  return [...itens]..sort(_maisRecentePrimeiro);
}
