import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/extrato_pdf/extrato_da_dona.dart';
import 'package:caderno_fazenda/extrato_pdf/graficos.dart';
import 'package:caderno_fazenda/extrato_pdf/lista_de_gastos.dart';
import 'package:caderno_fazenda/extrato_pdf/pdf_da_dona.dart';
import 'package:caderno_fazenda/extrato_pdf/pdf_da_lista.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:test/test.dart';

import 'fazenda_de_papel.dart';
import 'ler_pdf.dart';

const _dez = FazendaDePapel.dez;
const _nov = FazendaDePapel.nov;
const _titulos = 'Dia O que foi Como pagou Valor';

void main() {
  late FazendaDePapel fazenda;

  setUp(() => fazenda = FazendaDePapel());

  Future<List<String>> daDona({
    Competencia de = _dez,
    Competencia ate = _dez,
    List<PessoaEquipe> equipe = const [],
    ResumoColheita? colheita,
  }) async => textoDasPaginas(
    await pdfDaDona(
      montarExtratoDaDona(
        fazenda.dados,
        de: de,
        ate: ate,
        hoje: FazendaDePapel.hoje,
        equipe: equipe,
        colheita: colheita,
      ),
      letras: letrasDeTeste,
      pessoas: {for (final p in equipe) p.id!: p.nome},
    ),
  );

  Future<List<String>> daLista([
    FiltroGastos filtro = const FiltroGastos(de: _dez, ate: _dez),
  ]) async => textoDasPaginas(
    await pdfDaLista(
      montarExtrato(fazenda.dados, filtro, hoje: FazendaDePapel.hoje),
      titulo: 'Extrato de teste',
      hoje: FazendaDePapel.hoje,
      letras: letrasDeTeste,
      pessoas: const {1: 'Fulano', 2: 'Beltrano'},
    ),
  );

  group('o PDF da dona', () {
    test('começa pelo resumo e termina com todos os gastos', () async {
      fazenda
        ..gastou(_nov, 'Energia', 900)
        ..gastou(_dez, 'Energia', 800)
        ..gastou(_dez, 'Botas', 90, pessoas: [1], quem: 'Loja exemplo')
        ..gastou(
          _dez,
          'Adubo',
          12500.4,
          descricao: '8 toneladas',
          forma: FormaPagamento.cheque,
          cheque: '000131',
          quem: 'Cooperativa exemplo',
        )
        ..gastou(
          _dez,
          'Imposto',
          742.3,
          descricao: 'ITR',
          vencimento: DateTime(2026, 12, 19),
          forma: null,
        )
        ..gastou(_dez, 'Não identificado', 385, naoIdentificado: true)
        ..combinou('Energia', 800, dia: 10)
        ..saiuDoBanco(DateTime(2026, 12, 9), 540, 'PIX ENVIADO MERCADO')
        ..saiuDoBanco(
          DateTime(2026, 12, 11),
          2000,
          'TRANSFERENCIA',
          explicacao: 'Foi para a poupança',
        )
        ..temNoBanco(DateTime(2026, 12, 23), 20000);
      final paginas = await daDona(
        equipe: [PessoaEquipe(id: 1, nome: 'Fulano de Teste')],
      );

      for (final (i, p) in paginas.indexed) {
        expect(p, contains('Página ${i + 1} de ${paginas.length}'));
      }
      expect(
        paginas.first,
        allOf([
          contains('Extrato da fazenda'),
          contains('a fazenda gastou R\$ 14.517,70 .'),
          contains('Já foi pago'),
          contains('Pago em cheque que ninguém descontou ainda R\$ 12.500,40'),
          contains('Falta pagar R\$ 742,30'),
          contains('O salário dos funcionários não está nesta conta.'),
          contains('2 assuntos para resolver'),
          contains('R\$ 925,00 em 2 pagamentos que ninguém sabe'),
        ]),
        reason: 'a primeira página diz tudo o que importa',
      );
      final meio = paginas.skip(1).take(paginas.length - 2).join(' ');
      expect(
        meio,
        allOf([
          contains('De cada R\$ 100 gastos, R\$ 86 foram em Adubo.'),
          contains('Mês a mês'),
          contains('PIX ENVIADO MERCADO Saiu do banco e ninguém lançou.'),
          contains('Foi para a poupança TRANSFERENCIA R\$ 2.000,00'),
          contains('Neste mês Fulano de Teste R\$ 90,00 Contas'),
          contains('Venceu em 19/12/2026 R\$ 742,30'),
          contains('000131 Cooperativa exemplo Adubo 10/12/2026 R\$ 12.5'),
          contains('Sobra R\$ 7.499,60'),
        ]),
      );
      expect(
        paginas.last,
        allOf([
          contains('Todos os gastos'),
          contains(_titulos),
          contains('Botas para Loja exemplo De Fulano de Teste Pix R\$ 90,00'),
          contains('Cheque 000131, ainda não descontado R\$ 12.500,40'),
          contains('Falta pagar, venceu em 19/12 R\$ 742,30'),
          contains('Ninguém explicou o que foi.'),
          contains('Total de 5 gastos R\$ 14.517,70'),
        ]),
      );
    });

    test('sem gasto é uma página só', () async {
      final paginas = await daDona();
      expect(paginas, hasLength(1));
      expect(paginas.single, contains('nenhum gasto foi lançado'));
    });

    test('com um gasto só não desenha gráfico de uma barra', () async {
      fazenda.gastou(_dez, 'Energia', 312.4);
      final paginas = await daDona();
      expect(paginas, hasLength(2));
      expect(paginas.join(), isNot(contains('Para onde foi o dinheiro')));
      expect(paginas.last, contains('Total de 1 gasto R\$ 312,40'));
    });

    test('vários meses: os fixos que falharam e o ano no dia', () async {
      const out = Competencia(2025, 10);
      fazenda
        ..combinou('Energia', 800, aPartirDe: out)
        ..todoMes(out, const Competencia(2026, 10), 'Energia', 800)
        ..gastou(_nov, 'Energia', 950);
      final paginas = await daDona(de: out, ate: _nov);
      expect(
        paginas.join(' '),
        allOf([
          contains('Ano a ano'),
          contains(
            '13 vieram como combinado e 1 veio diferente ou não foi lançado.',
          ),
          contains('Energia de novembro de 2026 veio R\$ 950,00'),
          contains('10/10/25 Energia Pix R\$ 800,00'),
        ]),
      );
    });

    group('a colheita', () {
      Future<String> com(TotalColheita total, {double adiantado = 0}) async {
        final paginas = await daDona(
          colheita: ResumoColheita(
            de: DateTime(2026, 12),
            ate: DateTime(2026, 12, 31),
            total: total,
            adiantado: adiantado,
            porTalhao: [
              ColheitaDoTalhao(
                Talhao(
                  id: 1,
                  nome: 'Chico 1',
                  hectares: 2,
                  area: Area(id: 1, nome: 'Sede'),
                ),
                total,
              ),
            ],
          ),
        );
        return paginas.join(' ');
      }

      test('com o peso e o valor do alqueire', () async {
        const total = TotalColheita(
          pessoas: 17,
          alqueires: 1114.5,
          quilos: 34609,
          valor: 33435,
          pago: 12000,
        );
        final texto = await com(total);
        expect(
          texto,
          allOf([
            contains('17 pessoas colheram 1.114,5 alqueires, que pesaram '),
            contains(
              'A mão de obra custou R\$ 33.435,00 , em média R\$ 30,00 por '
              'alqueire.',
            ),
            contains('Ainda faltam R\$ 21.435,00 para acertar'),
            isNot(contains('adiantados')),
            contains('Chico 1 (Sede) 1.114,5 alqueires 34.609 kg'),
          ]),
        );
        expect(
          await com(total, adiantado: 1435),
          allOf([
            contains('Ainda faltam R\$ 20.000,00 para acertar'),
            contains('Outros R\$ 1.435,00 já foram adiantados.'),
          ]),
          reason: 'o adiantamento já entrou nos gastos',
        );
      });

      test('quando não falta pagar mais nada', () async {
        const total = TotalColheita(pessoas: 1, valor: 450, pago: 450);
        expect(await com(total), contains('Tudo já foi acertado'));
        expect(
          await com(
            const TotalColheita(pessoas: 1, valor: 450, pago: 320),
            adiantado: 130,
          ),
          contains('já recebeu tudo, uma parte como adiantamento.'),
        );
      });

      test('só com o peso da balança', () async {
        expect(
          await com(
            const TotalColheita(
              pessoas: 1,
              quilos: 640,
              semPeso: 4,
              semValor: 4,
            ),
          ),
          allOf([
            contains('1 pessoa colheu 640 kg.'),
            contains('Falta o peso ou o valor do alqueire'),
            contains('Chico 1 (Sede) 640 kg'),
            isNot(contains('A mão de obra')),
          ]),
        );
      });
    });

    test('muitos funcionários: os últimos vão juntos e a soma fecha', () async {
      final equipe = [
        for (var i = 1; i <= 20; i++) PessoaEquipe(id: i, nome: 'Pessoa $i'),
      ];
      fazenda.gastou(_nov, 'Farmácia', 100, pessoas: [20]);
      for (final p in equipe) {
        fazenda.gastou(_dez, 'Botas', p.id! * 10, pessoas: [p.id!]);
      }
      final texto = (await daDona(equipe: equipe)).join(' ');
      expect(texto, contains('foram R\$ 2.100,00 com 20 funcionários.'));
      expect(texto, contains('Pessoa 20 R\$ 200,00 R\$ 150,00'));
      expect(texto, contains('Outros 6 R\$ 210,00'));
      expect(
        texto,
        contains('A média é desde novembro de 2026, o primeiro mês anotado,'),
      );
    });
  });

  group('o PDF da lista', () {
    test('os totais, os tipos e o que ninguém lançou', () async {
      fazenda
        ..gastou(_dez, 'Energia', 800)
        ..gastou(_dez, 'Não identificado', 200, naoIdentificado: true)
        ..saiuDoBanco(DateTime(2026, 12, 9), 540, 'PIX ENVIADO MERCADO');
      final texto = (await daLista()).join(' ');
      expect(
        texto,
        allOf([
          contains('2 gastos, R\$ 1.000,00 no total.'),
          contains('Tudo isso já foi pago.'),
          contains('Ninguém explicou 1 gasto: R\$ 200,00'),
          contains('Energia R\$ 800,00 Não identificado R\$ 200,00'),
          contains('Saiu do banco e ninguém lançou'),
          contains('09/12/2026 PIX ENVIADO MERCADO R\$ 540,00'),
        ]),
      );
    });

    test('de um funcionário mostra a parte dele', () async {
      fazenda.gastou(_dez, 'Botas', 300, pessoas: [1, 2]);
      final texto = (await daLista(
        const FiltroGastos(de: _dez, ate: _dez, idPessoa: 1),
      )).join(' ');
      expect(texto, contains('1 gasto, R\$ 150,00 no total.'));
      expect(texto, contains('De Fulano e Beltrano Pix R\$ 150,00 de R\$ 300'));
      expect(texto, isNot(contains('já foi pago')));
    });

    test('nada para mostrar', () async {
      final paginas = await daLista();
      expect(paginas.single, contains('Nenhum gasto.'));
      expect(paginas.single, isNot(contains(_titulos)));
    });

    test('os títulos das colunas só voltam nas páginas com gastos', () async {
      for (var i = 0; i < 70; i++) {
        fazenda.gastou(_dez, 'Compra', 10);
      }
      for (var i = 0; i < 40; i++) {
        fazenda.saiuDoBanco(DateTime(2026, 12, 9), 5, 'Banco');
      }
      final paginas = await daLista();
      final comGasto = paginas.where((p) => p.contains('Compra'));
      expect(comGasto.length, greaterThan(2));
      expect(paginas.length, greaterThan(comGasto.length));
      for (final p in paginas) {
        expect(
          _titulos.allMatches(p).length,
          p.contains('Compra') ? 1 : 0,
          reason: p,
        );
      }
    });

    test('o total nunca fica sozinho em uma página', () async {
      for (var i = 0; i < 24; i++) {
        fazenda.gastou(_dez, 'Compra', 10);
      }
      for (var n = 25; n < 60; n++) {
        fazenda.gastou(_dez, 'Compra', 10);
        final ultima = (await daLista()).last;
        expect(ultima, contains('Total de $n gastos'));
        expect('Compra'.allMatches(ultima).length, greaterThan(1));
      }
    });

    test('gastos demais: manda baixar a planilha', () async {
      for (var i = 0; i <= gastosNoPdf; i++) {
        fazenda.gastou(_dez, 'Compra', 10);
      }
      final paginas = await daLista();
      expect(paginas, hasLength(1));
      expect(paginas.single, contains('São 5.001 gastos'));
      expect(paginas.single, contains('baixe a planilha'));
    });
  });

  test('texto comprido, sem espaço e com figurinha não trava', () async {
    final grande = 'W' * 255;
    final equipe = [
      for (var i = 1; i <= 25; i++) PessoaEquipe(id: i, nome: 'M' * 80),
    ];
    for (var i = 0; i < 12; i++) {
      final tipo = '$i${'M' * 90}';
      fazenda
        ..gastou(
          _dez,
          tipo,
          98765432.1,
          descricao: grande,
          observacao: grande,
          explicacao: grande,
          naoIdentificado: true,
          pessoas: [for (final p in equipe) p.id!],
          quem: grande,
          vezes: 40,
          forma: FormaPagamento.cheque,
          cheque: '1' * 20,
        )
        ..gastou(
          _dez,
          tipo,
          1,
          descricao: grande,
          observacao: grande,
          naoIdentificado: true,
          vencimento: DateTime(2026, 12, 3),
          forma: null,
        )
        ..combinou(tipo, 5)
        ..saiuDoBanco(DateTime(2026, 12, 9), 5, grande, explicacao: grande);
    }
    fazenda.gastou(_dez, 'Frete', 7, descricao: 'Frete 🚜 do café\n\tnovo');
    final paginas = await daDona(equipe: equipe);
    final texto = paginas.join(' ');
    expect(texto, contains('Frete do café novo'));
    expect(texto, contains('Mais 35 pagamentos: R\$ 86.419.753,09'));
    expect(texto, contains('Total de 25 gastos R\$ 1.185.185.204,20'));
    expect(paginas.length, lessThan(80));
    expect(await daLista(), isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('o valor curto embaixo de cada coluna', () {
    expect(
      [
        0.0,
        850.4,
        999.6,
        1000,
        2430,
        9949,
        9950,
        38200,
        999499,
        1234567,
      ].map((v) => valorCurto(v.toDouble())).toList(),
      [
        '0',
        '850',
        '1 mil',
        '1 mil',
        '2,4 mil',
        '9,9 mil',
        '10 mil',
        '38 mil',
        '999 mil',
        '1,2 mi',
      ],
    );
    expect(nomesJuntos(['a', 'b', 'c', 'd']), 'a, b e mais 2');
  });
}
