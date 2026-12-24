import 'dart:io';

import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/notas/planilha_csv.dart';
import 'package:test/test.dart';

void main() {
  final texto = File('test/notas/arquivos/planilha_exemplo.csv')
      .readAsStringSync();

  test('lê a planilha, pula linhas vazias e avisa linha sem produto', () {
    final leitura = lerPlanilha(texto);
    expect(leitura.itens, hasLength(7));
    expect(leitura.linhasVazias, 2);
    expect(leitura.avisos.single, contains('sem Produto'));
    final gasolina = leitura.itens[2];
    expect(gasolina.produto, 'Gasolina Comum');
    expect(gasolina.quantidade, 37.95);
    expect(gasolina.unidade, 'Litros');
    expect(gasolina.valorTotal, 229.98);
    expect(gasolina.data, DateTime(2026, 2, 17));
    // "4.000" na planilha é quatro mil, não quatro.
    expect(leitura.itens[4].quantidade, 4000);
  });

  test('cabeçalho com espaço sobrando e acento diferente ainda é achado', () {
    final leitura = lerPlanilha(
      'produto;DATA;Valor Total;Numero NF\nMilho;01/02/2026;10,00;5\n',
    );
    expect(leitura.itens.single.valorTotal, 10);
    expect(leitura.itens.single.numeroNf, '5');
  });

  test('sem cabeçalho dá FormatException', () {
    expect(() => lerPlanilha('a,b\n1,2\n'), throwsFormatException);
  });

  test('campo com vírgula e aspas vai e volta igual', () {
    final item = ItemNota(
      produto: 'Cabo "triplex", 2x25',
      data: DateTime(2026, 11, 10),
      quantidade: 100,
      valorUnidade: 13.09,
      valorTotal: 1309.12,
      loja: 'Engener',
      numeroNf: '4617',
    );
    final volta = lerPlanilha(escreverPlanilha([item])).itens.single;
    expect(volta.produto, item.produto);
    expect(volta.valorTotal, 1309.12);
    expect(volta.quantidade, 100);
    expect(volta.data, item.data);
  });

  test('a linha que o banco não guarda fica de fora, com o motivo', () {
    final lida = lerPlanilha(
      'Produto,Quantidade,Valor total\n'
      '${'P' * 200},1,10\n'
      'Diesel,99999999999999,10\n'
      'Adubo,2,20\n',
    );
    expect([for (final i in lida.itens) i.produto], ['Adubo']);
    expect(lida.avisos, [
      allOf(startsWith('Linha 2 (PPP'), contains('use até 150 letras')),
      'Linha 3 (Diesel): ficou de fora, quantidade: número grande demais.',
    ]);
  });

  test('escreve na ordem de colunas da planilha', () {
    final csv = escreverPlanilha(lerPlanilha(texto).itens);
    expect(csv.split('\n').first, cabecalhoDaPlanilha.join(','));
    expect(csv, contains('"R\$ 1.833,19"'));
  });
}
