import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';

/// Os tipos de problema que a conferência acha, do mais grave ao mais leve.
enum TipoProblema {
  duplicada('Compra lançada duas vezes'),
  dataDivergente('Mesma nota com datas diferentes'),
  semValor('Sem valor total'),
  semData('Sem data'),
  contaNaoBate('Quantidade x valor unidade não dá o total'),
  semLoja('Sem loja'),
  semNumeroNf('Nota fiscal sem número'),
  semTipo('Sem espécie ou descrição');

  final String titulo;

  const TipoProblema(this.titulo);

  /// O que muda a conta do dinheiro. O resto (falta a loja, o número da nota
  /// ou o tipo) é só cadastro por completar, e não merece aviso na entrada.
  bool get mudaOTotal => switch (this) {
    duplicada || dataDivergente || semValor || semData || contaNaoBate => true,
    semLoja || semNumeroNf || semTipo => false,
  };
}

/// Um problema encontrado, com as linhas envolvidas.
class ProblemaNota {
  final TipoProblema tipo;
  final List<ItemNota> itens;
  final String detalhe;

  const ProblemaNota(this.tipo, this.itens, this.detalhe);
}

/// Confere a lista de compras e devolve os problemas, os mais graves primeiro.
///
/// São os erros que já apareceram na planilha de verdade: a mesma compra
/// lançada duas vezes, a mesma nota com datas diferentes (data "arrastada"
/// no Sheets), linha sem valor ou sem data.
///
/// A conta quantidade × valor unidade só é conferida quando a unidade é
/// "Unidade": em litros e kg a planilha guarda de propósito o preço da
/// embalagem, e a conta não fecha mesmo estando certa.
List<ProblemaNota> conferirCompras(List<ItemNota> itens) {
  final problemas = <ProblemaNota>[];

  final porChave = <String, List<ItemNota>>{};
  for (final item in itens) {
    porChave.putIfAbsent(item.chaveDuplicata, () => []).add(item);
  }
  for (final grupo in porChave.values.where((g) => g.length > 1)) {
    final a = grupo.first;
    problemas.add(
      ProblemaNota(
        TipoProblema.duplicada,
        grupo,
        '${a.produto} (${a.loja}, NF ${a.numeroNf}) aparece ${grupo.length} '
        'vezes com o mesmo valor.',
      ),
    );
  }

  final porNota = <String, List<ItemNota>>{};
  for (final item in itens.where((i) => i.numeroNf.isNotEmpty)) {
    porNota.putIfAbsent(item.chaveNota, () => []).add(item);
  }
  for (final grupo in porNota.values) {
    final datas = {
      for (final i in grupo)
        if (i.data != null) dataBr(i.data!),
    };
    if (datas.length > 1) {
      final a = grupo.first;
      problemas.add(
        ProblemaNota(
          TipoProblema.dataDivergente,
          grupo,
          'NF ${a.numeroNf} de ${a.loja}: ${datas.join(', ')}.',
        ),
      );
    }
  }

  for (final item in itens) {
    if (item.valorTotal == null) {
      problemas.add(ProblemaNota(TipoProblema.semValor, [item], item.produto));
    }
  }
  for (final item in itens) {
    if (item.data == null) {
      problemas.add(ProblemaNota(TipoProblema.semData, [item], item.produto));
    }
  }
  for (final item in itens) {
    final q = item.quantidade;
    final u = item.valorUnidade;
    final t = item.valorTotal;
    if (item.unidade == 'Unidade' && q != null && u != null && t != null) {
      final conta = q * u;
      if ((conta - t).abs() > 1 && (conta - t).abs() > t * 0.02) {
        problemas.add(
          ProblemaNota(
            TipoProblema.contaNaoBate,
            [item],
            '${item.produto}: ${quantidadeBr(q)} x ${reais(u)} = '
            '${reais(conta)}, mas o total é ${reais(t)}.',
          ),
        );
      }
    }
  }
  for (final item in itens) {
    if (item.loja.isEmpty) {
      problemas.add(ProblemaNota(TipoProblema.semLoja, [item], item.produto));
    }
  }
  for (final item in itens) {
    if (item.numeroNf.isEmpty && item.origem == origemNotaFiscal) {
      problemas.add(
        ProblemaNota(TipoProblema.semNumeroNf, [item], item.produto),
      );
    }
  }
  for (final item in itens) {
    if (item.especie.isEmpty || item.descricao.isEmpty) {
      problemas.add(ProblemaNota(TipoProblema.semTipo, [item], item.produto));
    }
  }
  return problemas;
}

/// Tira as linhas repetidas (mesma loja, NF, produto e total), ficando com a
/// primeira de cada. Devolve a lista limpa e quantas saíram.
(List<ItemNota>, int) semDuplicadas(List<ItemNota> itens) {
  final vistas = <String>{};
  final limpa = <ItemNota>[];
  for (final item in itens) {
    if (vistas.add(item.chaveDuplicata)) {
      limpa.add(item);
    }
  }
  return (limpa, itens.length - limpa.length);
}
