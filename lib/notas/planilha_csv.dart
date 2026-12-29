import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// O cabeçalho da planilha "Nf 2026", na ordem das colunas.
const List<String> cabecalhoDaPlanilha = [
  'Produto',
  'Data',
  'Quantidade',
  'Unidade medida',
  'Especie',
  'Descrição',
  'Loja',
  'Numero NF',
  'Valor unidade',
  'Valor total',
  'Origem',
  'Link',
];

/// O resultado de ler um CSV da planilha: as linhas que viraram compra e o
/// que ficou de fora (com o número da linha, para achar na planilha).
class LeituraPlanilha {
  final List<ItemNota> itens;

  /// Linhas sem nada escrito (o "buraco" no meio da tabela).
  final int linhasVazias;

  /// Avisos de linhas puladas ou com campo que não deu para ler.
  final List<String> avisos;

  const LeituraPlanilha(this.itens, this.linhasVazias, this.avisos);
}

/// Separa um texto CSV em linhas e colunas (padrão RFC 4180: aspas em volta
/// de campo com vírgula, aspas dobradas dentro de campo).
///
/// O separador é descoberto pela primeira linha: vírgula (Google Sheets) ou
/// ponto e vírgula (Excel em português).
List<List<String>> lerCsv(String texto) {
  if (texto.startsWith('\uFEFF')) {
    texto = texto.substring(1);
  }
  final primeiraLinha = texto.split('\n').first;
  final separador =
      ';'.allMatches(primeiraLinha).length >
          ','.allMatches(primeiraLinha).length
      ? ';'
      : ',';
  // Uma aspa aberta e nunca fechada (arquivo editado à mão) engoliria o
  // resto do arquivo num campo só. Quando isso acontece, aquela aspa passa a
  // valer como letra comum e o arquivo é lido de novo.
  final aspasComoLetra = <int>{};
  while (true) {
    final (linhas, aspaSemPar) = _lerCsv(texto, separador, aspasComoLetra);
    if (aspaSemPar == null) {
      return linhas;
    }
    aspasComoLetra.add(aspaSemPar);
  }
}

(List<List<String>>, int?) _lerCsv(
  String texto,
  String separador,
  Set<int> aspasComoLetra,
) {
  final linhas = <List<String>>[];
  var linha = <String>[];
  final campo = StringBuffer();
  var entreAspas = false;
  var inicioAspas = -1;
  for (var i = 0; i < texto.length; i++) {
    final c = texto[i];
    if (entreAspas) {
      if (c == '"') {
        if (i + 1 < texto.length && texto[i + 1] == '"') {
          campo.write('"');
          i++;
        } else {
          entreAspas = false;
        }
      } else {
        campo.write(c);
      }
    } else if (c == '"' && !aspasComoLetra.contains(i)) {
      entreAspas = true;
      inicioAspas = i;
    } else if (c == separador) {
      linha.add(campo.toString());
      campo.clear();
    } else if (c == '\n') {
      linha.add(campo.toString());
      campo.clear();
      linhas.add(linha);
      linha = <String>[];
    } else if (c != '\r') {
      campo.write(c);
    }
  }
  if (entreAspas) {
    return (linhas, inicioAspas);
  }
  if (campo.isNotEmpty || linha.isNotEmpty) {
    linha.add(campo.toString());
    linhas.add(linha);
  }
  return (linhas, null);
}

/// Põe aspas no campo se ele tiver vírgula, aspas ou quebra de linha.
String _curto(String texto) =>
    texto.length <= 60 ? texto : '${texto.substring(0, 59)}…';

String _campoCsv(String valor) {
  if (valor.contains(',') ||
      valor.contains('"') ||
      valor.contains('\n') ||
      valor.contains(';')) {
    return '"${valor.replaceAll('"', '""')}"';
  }
  return valor;
}

/// Descobre em que posição está cada coluna, pelo nome do cabeçalho (sem
/// ligar para acento, maiúscula ou espaço sobrando, como em "Numero NF ").
Map<String, int> _posicoes(List<String> cabecalho) {
  final nomes = [for (final c in cabecalho) normalizar(c)];
  final posicoes = <String, int>{};
  for (final coluna in cabecalhoDaPlanilha) {
    final indice = nomes.indexOf(normalizar(coluna));
    if (indice >= 0) {
      posicoes[coluna] = indice;
    }
  }
  return posicoes;
}

/// Lê o CSV baixado da planilha (Arquivo > Fazer download > CSV).
///
/// Procura a linha do cabeçalho (precisa ter pelo menos "Produto" e "Valor
/// total"). Linha totalmente vazia é contada e pulada. Linha com dados mas sem
/// Produto é pulada com aviso, para alguém completar na planilha.
LeituraPlanilha lerPlanilha(String texto) {
  final linhas = lerCsv(texto);
  var inicio = -1;
  Map<String, int> pos = const {};
  for (var i = 0; i < linhas.length && i < 10; i++) {
    final p = _posicoes(linhas[i]);
    if (p.containsKey('Produto') && p.containsKey('Valor total')) {
      inicio = i;
      pos = p;
      break;
    }
  }
  if (inicio < 0) {
    throw const FormatException(
      'Não achei o cabeçalho da planilha (colunas "Produto" e "Valor total").',
    );
  }
  String campo(List<String> linha, String coluna) {
    final i = pos[coluna];
    if (i == null || i >= linha.length) {
      return '';
    }
    return linha[i].trim();
  }

  final itens = <ItemNota>[];
  final avisos = <String>[];
  var vazias = 0;
  for (var i = inicio + 1; i < linhas.length; i++) {
    final linha = linhas[i];
    final numeroDaLinha = i + 1;
    if (linha.every((c) => c.trim().isEmpty)) {
      vazias++;
      continue;
    }
    final produto = campo(linha, 'Produto');
    if (produto.isEmpty) {
      avisos.add('Linha $numeroDaLinha: tem dados mas está sem Produto.');
      continue;
    }
    final textoData = campo(linha, 'Data');
    final data = lerDataBr(textoData);
    if (textoData.isNotEmpty && data == null) {
      avisos.add(
        'Linha $numeroDaLinha ($produto): data "$textoData" inválida.',
      );
    }
    double? numero(String coluna) {
      final bruto = campo(linha, coluna);
      final valor = lerValorBr(bruto);
      if (bruto.isNotEmpty && valor == null) {
        avisos.add(
          'Linha $numeroDaLinha ($produto): $coluna "$bruto" não é número.',
        );
      }
      if (valor != null && valor < 0) {
        avisos.add(
          'Linha $numeroDaLinha ($produto): $coluna "$bruto" é negativo e '
          'ficou em branco. Se é devolução ou desconto, lance como uma linha '
          'à parte ou corrija na planilha.',
        );
        return null;
      }
      return valor;
    }

    final unidade = campo(linha, 'Unidade medida');
    try {
      itens.add(
        ItemNota(
          produto: produto,
          data: data,
          quantidade: numero('Quantidade'),
          unidade: unidade.isEmpty ? 'Unidade' : unidade,
          especie: campo(linha, 'Especie'),
          descricao: campo(linha, 'Descrição'),
          loja: campo(linha, 'Loja'),
          numeroNf: campo(linha, 'Numero NF'),
          valorUnidade: numero('Valor unidade'),
          valorTotal: numero('Valor total'),
          origem: campo(linha, 'Origem'),
          link: campo(linha, 'Link'),
        ),
      );
    } on DadoInvalidoException catch (erro) {
      avisos.add(
        'Linha $numeroDaLinha (${_curto(produto)}): ficou de fora, '
        '${erro.campo}: ${erro.motivo}.',
      );
    }
  }
  return LeituraPlanilha(itens, vazias, avisos);
}

/// Monta o CSV no formato da planilha, pronto para Arquivo > Importar no
/// Google Sheets (ou para abrir no Excel).
String escreverPlanilha(List<ItemNota> itens) {
  final saida = StringBuffer()..writeln(cabecalhoDaPlanilha.join(','));
  for (final item in itens) {
    final colunas = [
      item.produto,
      item.data == null ? '' : dataBr(item.data!),
      item.quantidade == null ? '' : quantidadeParaPlanilha(item.quantidade!),
      item.unidade,
      item.especie,
      item.descricao,
      item.loja,
      item.numeroNf,
      item.valorUnidade == null ? '' : reais(item.valorUnidade!),
      item.valorTotal == null ? '' : reais(item.valorTotal!),
      item.origem,
      item.link,
    ];
    saida.writeln(colunas.map(_campoCsv).join(','));
  }
  return saida.toString();
}
