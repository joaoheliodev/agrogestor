import 'dart:math';

import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// As unidades aceitas pelo dropdown "Unidade medida" da planilha.
const List<String> unidadesDaPlanilha = ['Unidade', 'Litros', 'Kg', 'Gramas'];

/// Origem padrão de uma linha que veio de nota fiscal.
const String origemNotaFiscal = 'Nota fiscal';

/// Uma linha da planilha "Nf 2026": um produto comprado em uma nota.
///
/// As colunas são as mesmas da planilha, na mesma ordem:
/// Produto | Data | Quantidade | Unidade medida | Especie | Descrição | Loja |
/// Numero NF | Valor unidade | Valor total | Origem | Link.
///
/// Convenção da planilha (mantida de propósito): em insumo de embalagem a
/// [quantidade] é o volume ou o peso total (litros, kg) e o [valorUnidade] é o
/// preço da EMBALAGEM. Por isso `quantidade × valorUnidade` nem sempre dá o
/// [valorTotal]. Para comparar preços use [precoPorMedida], que divide o total
/// pela quantidade (preço por litro, por kg ou por unidade).
class ItemNota extends Entidade {
  final String produto;
  final DateTime? data;
  final double? quantidade;
  final String unidade;

  /// Grupo grande do gasto (Insumos, Carros, tratores, Geral...).
  final String especie;

  /// Tipo dentro da espécie (Herbicida, Gasolina, Oficina...).
  final String descricao;
  final String loja;
  final String numeroNf;
  final double? valorUnidade;
  final double? valorTotal;
  final String origem;
  final String link;

  ItemNota({
    required String produto,
    this.data,
    this.quantidade,
    String unidade = 'Unidade',
    String especie = '',
    String descricao = '',
    String loja = '',
    String numeroNf = '',
    this.valorUnidade,
    this.valorTotal,
    String origem = origemNotaFiscal,
    String link = '',
    super.id,
  }) : produto = produto.trim(),
       unidade = unidade.trim(),
       especie = especie.trim(),
       descricao = descricao.trim(),
       loja = loja.trim(),
       numeroNf = numeroNf.trim(),
       origem = origem.trim(),
       link = link.trim() {
    if (this.produto.isEmpty) {
      throw DadoInvalidoException('produto', 'não pode ficar vazio');
    }
    if (quantidade != null && quantidade! < 0) {
      throw DadoInvalidoException('quantidade', 'não pode ser negativa');
    }
    if (valorTotal != null && valorTotal! < 0) {
      throw DadoInvalidoException('valor total', 'não pode ser negativo');
    }
    if (valorUnidade != null && valorUnidade! < 0) {
      throw DadoInvalidoException('valor unidade', 'não pode ser negativo');
    }
    // O que cabe na tabela nota_fiscal_item.
    dentroDoLimite(this.produto, 'nome do produto', 150);
    dentroDoLimite(this.unidade, 'unidade', 20);
    dentroDoLimite(this.especie, 'tipo', 60);
    dentroDoLimite(this.descricao, 'detalhe', 80);
    dentroDoLimite(this.loja, 'loja', 120);
    dentroDoLimite(this.numeroNf, 'número da nota', 50);
    dentroDoLimite(this.origem, 'origem', 40);
    dentroDoLimite(this.link, 'link', 500);
    if ((quantidade ?? 0) > 9999999999.9999) {
      throw DadoInvalidoException('quantidade', 'número grande demais');
    }
    if (max(valorTotal ?? 0, valorUnidade ?? 0) > 999999999999.99) {
      throw DadoInvalidoException('valor', 'número grande demais');
    }
  }

  /// Preço por litro, por kg ou por unidade: total ÷ quantidade.
  double? get precoPorMedida {
    final q = quantidade;
    final t = valorTotal;
    if (q == null || t == null || q <= 0) {
      return null;
    }
    return t / q;
  }

  /// Como a unidade aparece depois do preço: "por litro", "por kg"...
  String get unidadeCurta {
    switch (unidade) {
      case 'Litros':
        return 'L';
      case 'Kg':
        return 'kg';
      case 'Gramas':
        return 'g';
      default:
        return 'un';
    }
  }

  /// A nota a que a linha pertence: loja + número (o número sozinho se repete
  /// entre lojas diferentes).
  String get chaveNota => '${normalizar(loja)}|$numeroNf';

  /// Duas linhas com a mesma chave são a mesma compra lançada duas vezes.
  String get chaveDuplicata {
    final total = valorTotal == null ? '' : valorTotal!.toStringAsFixed(2);
    return '$chaveNota|${normalizar(produto)}|$total';
  }

  /// Cópia com os campos trocados. O id vai junto.
  ItemNota copiar({
    String? produto,
    DateTime? data,
    double? quantidade,
    String? unidade,
    String? especie,
    String? descricao,
    String? loja,
    String? numeroNf,
    double? valorUnidade,
    double? valorTotal,
    String? origem,
    String? link,
    bool semId = false,
  }) {
    return ItemNota(
      produto: produto ?? this.produto,
      data: data ?? this.data,
      quantidade: quantidade ?? this.quantidade,
      unidade: unidade ?? this.unidade,
      especie: especie ?? this.especie,
      descricao: descricao ?? this.descricao,
      loja: loja ?? this.loja,
      numeroNf: numeroNf ?? this.numeroNf,
      valorUnidade: valorUnidade ?? this.valorUnidade,
      valorTotal: valorTotal ?? this.valorTotal,
      origem: origem ?? this.origem,
      link: link ?? this.link,
      id: semId ? null : id,
    );
  }

  @override
  String toString() => 'ItemNota($produto, $loja, NF $numeroNf, $valorTotal)';
}
