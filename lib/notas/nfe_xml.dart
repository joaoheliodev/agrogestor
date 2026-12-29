import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:xml/xml.dart';

/// Um item (`det`) da NF-e, com os valores como estão no XML.
class ItemXml {
  final String numeroItem;
  final String descricaoOriginal;
  final String codigo;
  final String ncm;
  final String unidadeComercial;
  final double quantidade;
  final double valorUnitario;
  final double valorProdutos;
  final double desconto;

  const ItemXml({
    required this.numeroItem,
    required this.descricaoOriginal,
    required this.codigo,
    required this.ncm,
    required this.unidadeComercial,
    required this.quantidade,
    required this.valorUnitario,
    required this.valorProdutos,
    required this.desconto,
  });

  /// Valor pago pelo item: produtos menos desconto. É o "Valor total" da
  /// planilha (decisão do projeto: a soma dos itens bate com a nota).
  double get liquido => centavos(valorProdutos - desconto);
}

/// Os dados de uma NF-e lidos do XML.
class NotaXml {
  final String chave;
  final String numero;
  final DateTime? data;
  final String razaoSocial;
  final String fantasia;
  final String cnpj;

  /// 1 = normal, 2 = complementar, 3 = ajuste, 4 = devolução.
  final String finalidade;
  final double valorNota;
  final double frete;
  final double outrasDespesas;
  final double ipi;
  final double substituicao;
  final List<ItemXml> itens;

  const NotaXml({
    required this.chave,
    required this.numero,
    required this.data,
    required this.razaoSocial,
    required this.fantasia,
    required this.cnpj,
    required this.finalidade,
    required this.valorNota,
    required this.frete,
    required this.outrasDespesas,
    required this.ipi,
    required this.substituicao,
    required this.itens,
  });

  double get somaDosItens =>
      centavos(itens.fold(0.0, (soma, item) => soma + item.liquido));

  double get extras => centavos(frete + outrasDespesas + ipi + substituicao);

  bool get devolucao => finalidade == '4';

  /// O que a pessoa precisa saber antes de gravar.
  List<String> get avisos {
    final lista = <String>[];
    if (devolucao) {
      lista.add(
        'É uma nota de DEVOLUÇÃO: ela anula outra compra, não é gasto novo.',
      );
    }
    if ((somaDosItens + extras - valorNota).abs() > 0.02) {
      lista.add(
        'A soma dos itens (${reais(somaDosItens)}) mais frete/impostos '
        '(${reais(extras)}) não bate com o total da nota (${reais(valorNota)}).',
      );
    }
    if (extras > 0) {
      lista.add(
        'A nota tem ${reais(extras)} de frete/outras despesas/IPI/ST que '
        'não entram nas linhas dos produtos.',
      );
    }
    return lista;
  }
}

/// Erro de leitura de um arquivo que não é NF-e.
class NotaInvalidaException implements Exception {
  final String mensagem;

  const NotaInvalidaException(this.mensagem);

  @override
  String toString() => mensagem;
}

Iterable<XmlElement> _todos(XmlNode pai, String nome) {
  return pai.descendants.whereType<XmlElement>().where(
    (e) => e.name.local == nome,
  );
}

XmlElement? _primeiro(XmlNode? pai, String nome) {
  if (pai == null) {
    return null;
  }
  return _todos(pai, nome).firstOrNull;
}

String _texto(XmlNode? pai, String nome) {
  return _primeiro(pai, nome)?.innerText.trim() ?? '';
}

double _numero(XmlNode? pai, String nome) {
  final valor = double.tryParse(_texto(pai, nome));
  // "NaN" e "Infinity" o tryParse aceita; numa nota são lixo, como "abc".
  return valor == null || !valor.isFinite ? 0 : valor;
}

/// Lê o texto de um XML de NF-e (com ou sem o envelope `nfeProc`).
///
/// Lança [NotaInvalidaException] se o arquivo não for XML ou não tiver
/// `infNFe`.
NotaXml lerNotaXml(String conteudo) {
  final XmlDocument documento;
  try {
    documento = XmlDocument.parse(conteudo.trim());
  } on XmlException {
    throw const NotaInvalidaException(
      'O arquivo não é um XML ou veio cortado. Baixe a nota de novo.',
    );
  }
  final inf = _primeiro(documento, 'infNFe');
  if (inf == null) {
    throw const NotaInvalidaException(
      'Não parece um XML de NF-e (não tem a parte "infNFe").',
    );
  }
  final ide = _primeiro(inf, 'ide');
  final emit = _primeiro(inf, 'emit');
  final total = _primeiro(inf, 'ICMSTot');
  final textoData = _texto(ide, 'dhEmi').isNotEmpty
      ? _texto(ide, 'dhEmi')
      : _texto(ide, 'dEmi');
  final itens = <ItemXml>[];
  var contador = 0;
  for (final det in _todos(inf, 'det')) {
    contador++;
    final prod = _primeiro(det, 'prod');
    itens.add(
      ItemXml(
        numeroItem: det.getAttribute('nItem') ?? '$contador',
        descricaoOriginal: _texto(prod, 'xProd'),
        codigo: _texto(prod, 'cProd'),
        ncm: _texto(prod, 'NCM'),
        unidadeComercial: _texto(prod, 'uCom'),
        quantidade: _numero(prod, 'qCom'),
        valorUnitario: _numero(prod, 'vUnCom'),
        valorProdutos: _numero(prod, 'vProd'),
        desconto: _numero(prod, 'vDesc'),
      ),
    );
  }
  final cnpj = _texto(emit, 'CNPJ');
  return NotaXml(
    chave: (inf.getAttribute('Id') ?? '').replaceFirst('NFe', ''),
    numero: _texto(ide, 'nNF'),
    data: lerDataBr(textoData),
    razaoSocial: _texto(emit, 'xNome'),
    fantasia: _texto(emit, 'xFant'),
    cnpj: cnpj.isNotEmpty ? cnpj : _texto(emit, 'CPF'),
    finalidade: _texto(ide, 'finNFe'),
    valorNota: _numero(total, 'vNF'),
    frete: _numero(total, 'vFrete'),
    outrasDespesas: _numero(total, 'vOutro'),
    ipi: _numero(total, 'vIPI'),
    substituicao: _numero(total, 'vST'),
    itens: itens,
  );
}

// ---------------------------------------------------------------------------
// Da nota para as linhas da planilha
// ---------------------------------------------------------------------------

/// Unidade comercial da NF -> unidade da planilha. `null` = precisa de conta
/// (tonelada) ou não existe na planilha (metro).
const Map<String, String> _unidades = {
  'UN': 'Unidade', 'UND': 'Unidade', 'UNID': 'Unidade', 'PC': 'Unidade', //
  'PEC': 'Unidade', 'PCT': 'Unidade', 'CA': 'Unidade', 'CX': 'Unidade',
  'RL': 'Unidade', 'JG': 'Unidade', 'KIT': 'Unidade', 'GL': 'Unidade',
  'BD': 'Unidade', 'SC': 'Unidade', 'FR': 'Unidade', 'PR': 'Unidade',
  'KG': 'Kg', 'G': 'Gramas', 'GR': 'Gramas', //
  'L': 'Litros', 'LT': 'Litros', 'LTS': 'Litros', 'LITRO': 'Litros',
};

/// Regras por NCM (classificação fiscal do produto) -> Espécie e Descrição.
final List<(RegExp, String, String)> _regrasNcm = [
  (RegExp(r'^3808\.?93'), 'Insumos', 'Herbicida'),
  (RegExp(r'^3808\.?92'), 'Insumos', 'Fungicida'),
  (RegExp(r'^3808\.?91'), 'Insumos', 'Inceticida'),
  (RegExp(r'^310[1-5]'), 'Insumos', 'Fertilizante'),
  (RegExp(r'^3402'), 'Insumos', 'Adjuvante'),
  (RegExp(r'^271012'), 'Carros', 'Gasolina'),
  (RegExp(r'^271019'), 'tratores', 'Oléo Disel'),
  (RegExp(r'^4011'), 'tratores', 'Pneu'),
  (RegExp(r'^4013'), 'tratores', 'Camara de ar'),
  (RegExp(r'^640[23]'), 'Pessoais', 'Botina'),
  (RegExp(r'^32(08|09|10)|^3814'), 'Pintura', 'tintas'),
  (RegExp(r'^8421(31|23)'), 'tratores', 'Filtro de oléo'),
];

final RegExp _litrosNoNome = RegExp(
  r'(?:(\d+(?:[.,]\d+)?)\s*|\b)(L|LT|LTS|LITROS?)\b',
);
final RegExp _quilosNoNome = RegExp(r'(\d+(?:[.,]\d+)?)\s*(KG|KGS|QUILOS?)\b');
final RegExp _embalagemSemMedida = RegExp(
  r'\b(BD|BALDE|GL|GALAO|SC|SACO)\s*\d+',
);
final RegExp _parenteses = RegExp(r'\(.*?\)');
final RegExp _medidaNoNome = RegExp(
  r'\b\d+([.,]\d+)?\s*(L|LT|LTS|ML|KG|G|GR)\b',
  caseSensitive: false,
);
final RegExp _siglaEmbalagem = RegExp(r'\b(LT|GL|BD)\b', caseSensitive: false);
final RegExp _sobraNoFim = RegExp(r'[\s/+-]+$');

/// O que o histórico da planilha ensina: nomes já usados, lojas e notas que
/// já estão lá (para não lançar duas vezes).
class HistoricoCompras {
  final List<ItemNota> itens;
  final Set<String> notasExistentes;
  final List<String> lojas;

  HistoricoCompras(this.itens)
    : notasExistentes = {for (final i in itens) i.chaveNota},
      lojas = {for (final i in itens) i.loja}
          .where((l) => l.isNotEmpty)
          .toList();
}

/// Uma linha sugerida para a planilha, com as explicações para a prévia.
class LinhaSugerida {
  ItemNota item;
  final String textoOriginal;

  /// De onde veio o nome e o tipo: "histórico", "NCM 38089399"...
  final String fonte;
  final List<String> observacoes;
  final bool notaJaExiste;

  LinhaSugerida({
    required this.item,
    required this.textoOriginal,
    required this.fonte,
    required this.observacoes,
    required this.notaJaExiste,
  });
}

/// Nome curto e legível: tira códigos entre parênteses, o que vem depois de
/// " - ", medidas ("5L", "20 KG") e fica com até cinco palavras.
String nomeCurto(String descricao) {
  var s = descricao.split(' - ').first.replaceAll(_parenteses, ' ');
  s = s.replaceAll(_medidaNoNome, ' ').replaceAll(_siglaEmbalagem, ' ');
  final partes = s.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(5);
  s = partes.join(' ').replaceAll(_sobraNoFim, '');
  return primeiraMaiuscula(s.isEmpty ? descricao : s);
}

double _decimal(String texto) =>
    double.tryParse(texto.replaceAll(',', '.')) ?? 0;

String _r4(double v) => quantidadeBr(v, 4);

/// Quantidade e unidade no padrão da planilha.
///
/// - Embalagem com volume ou peso no nome ("HERBICIDA X 20L", 3 unidades) vira
///   60 Litros, e o valor unidade fica sendo o preço da embalagem.
/// - Tonelada vira kg (2 t = 2.000 kg) e o valor unidade fica por tonelada,
///   como o adubo já está na planilha.
/// - Metro não existe no dropdown: fica "Unidade" com observação.
({double quantidade, String unidade, double valorUnidade, List<String> obs})
quantidadeDaPlanilha(ItemXml item) {
  final sigla = item.unidadeComercial.toUpperCase().trim();
  final nome = item.descricaoOriginal.toUpperCase();
  final obs = <String>[];
  var quantidade = item.quantidade;
  var unidade = _unidades[sigla];
  if (sigla == 'TON' || sigla == 'T' || sigla == 'TN') {
    quantidade = item.quantidade * 1000;
    unidade = 'Kg';
    obs.add('${_r4(item.quantidade)} t = ${_r4(quantidade)} kg');
  } else if (sigla == 'M' || sigla == 'MT' || sigla == 'MTS') {
    unidade = 'Unidade';
    obs.add('vendido em metros (${_r4(item.quantidade)} m)');
  } else if (unidade == null) {
    unidade = 'Unidade';
    if (sigla.isNotEmpty) {
      obs.add('unidade "$sigla" da nota virou "Unidade": conferir');
    }
  }
  if (unidade == 'Unidade' && !obs.any((o) => o.contains('metros'))) {
    final litros = _litrosNoNome.firstMatch(nome);
    final quilos = _quilosNoNome.firstMatch(nome);
    if (litros != null) {
      final volume = _decimal(litros.group(1) ?? '1');
      quantidade = item.quantidade * volume;
      unidade = 'Litros';
      obs.add('${_r4(item.quantidade)} emb. x ${_r4(volume)} L');
    } else if (quilos != null) {
      final peso = _decimal(quilos.group(1)!);
      quantidade = item.quantidade * peso;
      unidade = 'Kg';
      obs.add('${_r4(item.quantidade)} emb. x ${_r4(peso)} kg');
    } else if (_embalagemSemMedida.hasMatch(nome)) {
      obs.add('embalagem sem medida clara (kg ou L?): conferir');
    }
  }
  final valorUnidade = item.quantidade > 0
      ? centavos(item.liquido / item.quantidade)
      : item.liquido;
  return (
    quantidade: (quantidade * 10000).roundToDouble() / 10000,
    unidade: unidade,
    valorUnidade: valorUnidade,
    obs: obs,
  );
}

bool _palavraCombina(String a, String b) {
  return a == b ||
      (a.length >= 5 && b.startsWith(a)) ||
      (b.length >= 5 && a.startsWith(b));
}

/// Sugere nome curto, Espécie e Descrição para um item, nesta ordem:
/// 1. um produto do histórico com todas as palavras batendo;
/// 2. a regra do NCM;
/// 3. o tipo mais comprado naquela loja.
({String produto, String especie, String descricao, String fonte}) sugerir(
  ItemXml item,
  String loja,
  List<ItemNota> historico,
) {
  final doItem = palavras(item.descricaoOriginal);
  ItemNota? melhor;
  var melhorNota = 0.0;
  for (final h in historico) {
    final deles = palavras(h.produto);
    if (deles.isEmpty) {
      continue;
    }
    final acertos = deles
        .where((p) => doItem.any((q) => _palavraCombina(p, q)))
        .length;
    final nota = acertos / deles.length + (h.loja == loja ? 0.1 : 0);
    if (acertos > 0 && nota > melhorNota) {
      melhorNota = nota;
      melhor = h;
    }
  }
  if (melhor != null &&
      melhorNota >= 0.99 &&
      (palavras(melhor.produto).length >= 2 || melhor.loja == loja)) {
    return (
      produto: melhor.produto,
      especie: melhor.especie,
      descricao: melhor.descricao,
      fonte: 'igual a "${melhor.produto}" da planilha',
    );
  }
  final curto = nomeCurto(item.descricaoOriginal);
  for (final (regra, especie, descricao) in _regrasNcm) {
    if (regra.hasMatch(item.ncm)) {
      return (
        produto: curto,
        especie: especie,
        descricao: descricao,
        fonte: 'pela classificação fiscal (NCM ${item.ncm})',
      );
    }
  }
  final contagem = <String, int>{};
  for (final h in historico) {
    if (h.loja == loja && h.especie.isNotEmpty) {
      final chave = '${h.especie}|${h.descricao}';
      contagem[chave] = (contagem[chave] ?? 0) + 1;
    }
  }
  if (contagem.isNotEmpty) {
    final topo = contagem.entries.reduce((a, b) => b.value > a.value ? b : a);
    final partes = topo.key.split('|');
    return (
      produto: curto,
      especie: partes[0],
      descricao: partes[1],
      fonte: 'o que mais se compra em $loja',
    );
  }
  return (produto: curto, especie: '', descricao: '', fonte: 'sem sugestão');
}

/// O nome da loja como já aparece na planilha; se for loja nova, o nome
/// fantasia (ou a razão social) com cada palavra maiúscula.
String nomeDaLoja(NotaXml nota, List<String> lojasConhecidas) {
  final candidatos = [
    nota.fantasia,
    nota.razaoSocial,
  ].where((c) => c.isNotEmpty).map(normalizar).toList();
  for (final loja in lojasConhecidas) {
    final l = normalizar(loja);
    if (l.isEmpty) {
      continue;
    }
    for (final c in candidatos) {
      if (c == l ||
          (l.length >= 4 && c.split(' ').first == l.split(' ').first)) {
        return loja;
      }
    }
  }
  final nome = nota.fantasia.isNotEmpty ? nota.fantasia : nota.razaoSocial;
  return cadaPalavraMaiuscula(nome);
}

/// Monta as linhas da planilha para uma nota, usando o [historico] para
/// sugerir nomes e para avisar se a nota já foi lançada.
List<LinhaSugerida> linhasDaNota(
  NotaXml nota,
  HistoricoCompras historico, {
  String link = '',
}) {
  final loja = nomeDaLoja(nota, historico.lojas);
  final jaExiste = historico.notasExistentes.contains(
    '${normalizar(loja)}|${nota.numero}',
  );
  return [
    for (final item in nota.itens)
      () {
        final q = quantidadeDaPlanilha(item);
        final s = sugerir(item, loja, historico.itens);
        final obs = [...q.obs];
        if (item.desconto > 0) {
          obs.add('desconto de ${reais(item.desconto)} já abatido');
        }
        if (jaExiste) {
          obs.add('esta nota JÁ ESTÁ na planilha');
        }
        // Valor ilegível no XML (vira 0) com desconto daria total negativo.
        final total = item.liquido < 0 ? null : item.liquido;
        if (total == null) {
          obs.add('valor do produto ilegível no XML: confira na nota');
        }
        return LinhaSugerida(
          item: ItemNota(
            produto: s.produto,
            data: nota.data,
            quantidade: q.quantidade,
            unidade: q.unidade,
            especie: s.especie,
            descricao: s.descricao,
            loja: loja,
            numeroNf: nota.numero,
            valorUnidade: total == null ? null : q.valorUnidade,
            valorTotal: total,
            link: link,
          ),
          textoOriginal: item.descricaoOriginal,
          fonte: s.fonte,
          observacoes: obs,
          notaJaExiste: jaExiste,
        );
      }(),
  ];
}
