import 'dart:io';

import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/notas/conferencia_notas.dart';
import 'package:caderno_fazenda/notas/consultas_compras.dart';
import 'package:caderno_fazenda/notas/ligacao_insumos.dart';
import 'package:caderno_fazenda/notas/planilha_csv.dart';
import 'package:test/test.dart';

void main() {
  final itens = lerPlanilha(
    File('test/notas/arquivos/planilha_exemplo.csv').readAsStringSync(),
  ).itens;

  group('conferirCompras', () {
    final problemas = conferirCompras(itens);
    List<ProblemaNota> doTipo(TipoProblema t) =>
        problemas.where((p) => p.tipo == t).toList();

    test('acha a compra lançada duas vezes', () {
      expect(doTipo(TipoProblema.duplicada).single.itens, hasLength(2));
    });
    test('acha a nota com datas diferentes (data arrastada)', () {
      expect(
        doTipo(TipoProblema.dataDivergente).single.detalhe,
        contains('4432'),
      );
    });
    test('confere a conta só em "Unidade"', () {
      final conta = doTipo(TipoProblema.contaNaoBate);
      expect(conta.single.itens.single.produto, 'Peça Z');
    });
    test('os mais graves vêm primeiro', () {
      expect(problemas.first.tipo, TipoProblema.duplicada);
    });
    test('só o que muda o total vira aviso na entrada de Compras', () {
      expect(TipoProblema.values.where((t) => t.mudaOTotal), [
        TipoProblema.duplicada,
        TipoProblema.dataDivergente,
        TipoProblema.semValor,
        TipoProblema.semData,
        TipoProblema.contaNaoBate,
      ]);
    });
    test('semDuplicadas deixa uma de cada', () {
      final (limpa, saiu) = semDuplicadas(itens);
      expect(saiu, 1);
      expect(limpa, hasLength(itens.length - 1));
    });
  });

  group('consultas', () {
    test('resumo soma o total, conta notas e acha a maior compra', () {
      final r = resumir(itens);
      expect(
        r.total,
        closeTo(1833.19 * 2 + 229.98 + 279.98 + 22880 + 20 + 99, 0.001),
      );
      expect(r.notas, 5);
      expect(r.maiorCompra!.produto, 'Herbicida X');
      expect(r.primeiraData, DateTime(2026, 2, 17));
    });

    test('período filtra por data, incluindo os dois dias das pontas', () {
      final marco = Periodo.mes(2026, 3).filtrar(itens);
      expect(marco.single.produto, 'Herbicida X');
      expect(Periodo.ano(2025).filtrar(itens), isEmpty);
      expect(
        Periodo.ultimos12Meses(DateTime(2026, 12, 11)).inicio,
        DateTime(2026, 1),
      );
    });

    test('gasto por mês preenche os meses sem compra', () {
      final meses = gastosPorMes(itens);
      expect(meses.first.rotulo, 'fev/2026');
      expect(meses.last.rotulo, 'set/2026');
      expect(meses, hasLength(8));
      expect(meses[3].total, 0); // maio
    });

    test('agrupa por loja do maior para o menor, com percentual', () {
      final lojas = agrupar(itens, (i) => i.loja);
      expect(lojas.first.nome, 'Loja A');
      expect(lojas.fold(0.0, (s, g) => s + g.percentual), closeTo(100, 0.001));
    });

    test('histórico de preço compara total ÷ quantidade', () {
      final h = historicoDePreco(itens, 'gasolina comum')!;
      expect(h.pontos, hasLength(2));
      expect(h.pontos.first.preco, closeTo(229.98 / 37.95, 0.0001));
      expect(h.variacaoTotal, greaterThan(0));
      expect(h.unidade, 'L');
    });

    test('procura sem ligar para acento e com várias palavras', () {
      expect(procurar(itens, 'rocadeira loja a'), hasLength(2));
      expect(procurar(itens, '4432'), hasLength(2));
      expect(produtosParecidos(itens, 'gasol').single.$2, 2);
    });

    test('notas fiscais agrupam por loja + número', () {
      final notas = notasFiscais(itens);
      expect(notas.first.numero, '100'); // 13/07, a mais recente
      expect(
        notas.firstWhere((n) => n.numero == '100').total,
        closeTo(3666.38, 0.001),
      );
    });
  });

  test('insumos comprados são ligados ao cadastro do Caderno pelo nome', () {
    final cadastro = [Insumo(nome: 'herbicida x', tipo: 'Herbicida', id: 7)];
    final lista = insumosComprados(itens, cadastro);
    expect(lista.single.produto, 'Herbicida X');
    expect(lista.single.cadastrado!.id, 7);
    expect(lista.single.quantidades, {'L': 4000});
    expect(insumosComprados(itens, []).single.cadastrado, isNull);
  });
}
