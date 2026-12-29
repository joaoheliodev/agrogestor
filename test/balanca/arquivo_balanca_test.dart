import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_upload_csv.dart';
import 'package:test/test.dart';

/// Os bytes do arquivo de exemplo passando pelo mesmo caminho da tela.
ArquivoBalanca _lerBytes(List<int> bytes) => lerArquivoBalanca(
  lerArquivosCsv([
    ArquivoEnviado('arquivo', 'balanca.csv', Uint8List.fromList(bytes)),
  ]).single.conteudo,
);

Uint8List _bytes(String nome) => File('test/balanca/$nome').readAsBytesSync();

/// (pesagens, pessoas, quilos, alqueires), como no guia da balança.
(int, int, double, double) _totais(ArquivoBalanca a) => (
  a.pesagens.length,
  {for (final p in a.pesagens) p.pessoa}.length,
  somar(a.pesagens.map((p) => p.liquidoKg)),
  somar([
    for (final p in a.pesagens)
      alqueiresDosQuilos(p.liquidoKg, p.pesoAlqueireKg),
  ]),
);

const _boa =
    '10/08/2026;07:43:55;2;Beltrano;248;245,5;2.5;kg;102;Usuario 3;MORRO 12;32';

/// A linha boa com a coluna [n] (de 1 a 12) trocada por [valor].
String _com(int n, String valor) =>
    (_boa.split(';')..[n - 1] = valor).join(';');

/// O que a leitura diz da linha [ruim] no meio de um arquivo bom.
String _motivo(String ruim) {
  final outra = _com(9, '900');
  final a = lerArquivoBalanca('$outra\r\n$ruim\r\n');
  expect(a.pesagens.single.numero, 900);
  expect(a.recusadas.single.linha, 2);
  return a.recusadas.single.motivo;
}

void main() {
  group('os arquivos de exemplo', () {
    test('o primeiro dá os totais do guia', () {
      final a = _lerBytes(_bytes('exemplo_balanca.csv'));

      expect(_totais(a), (16, 7, 3968.0, 131.7));
      expect(a.recusadas, isEmpty);
      final p = a.pesagens[4];
      expect(p.linha, 5);
      expect(p.quando, DateTime(2026, 8, 10, 10, 16, 48));
      expect(p.dia, DateTime(2026, 8, 10));
      expect(p.numero, 105);
      expect(p.pessoa, (codigo: '4', nome: 'José Teste'));
      expect(p.talhao, (usuario: 'Usuario 3', nome: 'BOA VISTA JABUT'));
      expect((p.brutoKg, p.liquidoKg, p.taraKg), (304.0, 301.5, 2.5));
      expect(p.pesoAlqueireKg, 32);
    });

    test('o segundo repete quatro pesagens do primeiro, iguais', () {
      final um = _lerBytes(_bytes('exemplo_balanca.csv'));
      final dois = _lerBytes(_bytes('exemplo_balanca_2.csv'));

      expect(_totais(dois), (8, 6, 2595.0, 83.86));
      final antes = {for (final p in um.pesagens) p.chave: p};
      final repetidas = [
        for (final p in dois.pesagens)
          if (antes[p.chave] case final igual?) p.mesmosDados(igual),
      ];
      expect(repetidas, [true, true, true, true]);
    });

    test('tanto faz a codificação, a quebra de linha e o fim do arquivo', () {
      final latin = _bytes('exemplo_balanca.csv');
      final texto = latin1.decode(latin);
      expect(texto, contains('José'));
      for (final bytes in [
        utf8.encode(texto),
        [0xEF, 0xBB, 0xBF, ...utf8.encode(texto)],
        latin1.encode(texto.replaceAll('\r\n', '\n')),
        latin1.encode(texto.trimRight()),
        latin1.encode('$texto\r\n\r\n   \r\n'),
        latin1.encode('\r\n$texto'),
      ]) {
        final a = _lerBytes(bytes);
        expect(_totais(a), (16, 7, 3968.0, 131.7));
        expect(a.recusadas, isEmpty);
        expect(a.pesagens[4].nomePessoa, 'José Teste');
      }
    });
  });

  group('números', () {
    Pesagem ler(String linha) => lerArquivoBalanca(linha).pesagens.single;

    test('mil quilos ou mais, com ou sem ponto de milhar', () {
      final semPonto = ler(_com(5, '1015').replaceFirst('245,5', '1012,5'));
      final comPonto = ler(_com(5, '1.015,0').replaceFirst('245,5', '1.012,5'));
      expect(semPonto.liquidoKg, 1012.5);
      expect(comPonto.liquidoKg, 1012.5);
      expect(comPonto.brutoKg, 1015);
    });

    test('na tara o ponto é a vírgula, mesmo com três casas', () {
      expect(ler(_com(7, '2.500')).taraKg, 2.5);
      expect(ler(_com(7, '2,5')).taraKg, 2.5);
    });

    test('o ponto de milhar sem vírgula não passa por quilo quebrado', () {
      // 1.015 só pode ser mil e quinze, mas nesta coluna a balança escreve a
      // decimal com vírgula. Bruto menos tara não fecha, e a linha aparece.
      expect(
        _motivo(_com(5, '1.015').replaceFirst('245,5', '1.012')),
        contains('bruto menos tara'),
      );
    });

    test('um centésimo de diferença é arredondamento da balança', () {
      expect(ler(_com(6, '245,51')).liquidoKg, 245.51);
      expect(_motivo(_com(6, '245,52')), contains('bruto menos tara'));
    });
  });

  group('linha que não dá para ler', () {
    test('diz o número da linha e o que está errado', () {
      expect(_motivo(_com(1, '31/02/2026')), 'Dia: essa data não existe');
      expect(_motivo(_com(1, '')), startsWith('Dia: '));
      expect(_motivo(_com(2, '24:00:00')), 'Hora: essa hora não existe');
      expect(_motivo(_com(2, '07:43')), startsWith('Hora: '));
      expect(_motivo(_com(3, ' ')), startsWith('Código da pessoa: '));
      expect(_motivo(_com(3, '1' * 21)), startsWith('Código da pessoa: '));
      expect(_motivo(_com(4, '')), startsWith('Nome da pessoa: '));
      expect(_motivo(_com(4, 'a' * 81)), startsWith('Nome da pessoa: '));
      expect(_motivo(_com(5, 'abc')), 'Peso bruto: não é um número');
      expect(_motivo(_com(6, '-245,5')), 'Peso líquido: não é um número');
      expect(_motivo(_com(6, '1e3')), 'Peso líquido: não é um número');
      expect(_motivo(_com(7, '')), 'Tara: não é um número');
      expect(_motivo(_com(8, 'lb')), 'Unidade: não é kg');
      expect(_motivo(_com(9, '10,5')), startsWith('Número da pesagem: '));
      expect(_motivo(_com(9, '9999999999')), startsWith('Número da pesagem: '));
      expect(_motivo(_com(10, '')), startsWith('Usuário: '));
      expect(_motivo(_com(11, '')), startsWith('Talhão: '));
      expect(_motivo(_com(12, '0')), startsWith('Peso do alqueire: '));
      expect(_motivo(_com(12, '0,5')), startsWith('Peso do alqueire: '));
      expect(_motivo(_com(12, '10000')), startsWith('Peso do alqueire: '));
      expect(_motivo('$_boa;'), contains('13'));
    });

    test('nada na balança: zero quilo não é colheita', () {
      final vazia = _com(5, '2,5').replaceFirst('245,5', '0');
      expect(_motivo(vazia), startsWith('Peso líquido: '));
    });

    test('bruto e tara absurdos, mesmo com o líquido certo', () {
      final absurda = _com(5, '900000245,5').replaceFirst('2.5', '900000000');
      expect(_motivo(absurda), startsWith('Peso bruto: '));
    });

    test('arquivo cortado no meio de uma linha', () {
      final cortada = _boa.substring(0, 40);
      expect(_motivo(cortada), startsWith('Colunas: '));
    });

    test('colunas trocadas', () {
      final c = _boa.split(';');
      expect(
        _motivo([...c.sublist(0, 4), c[5], c[4], ...c.sublist(6)].join(';')),
        contains('bruto menos tara'),
      );
      expect(_motivo([c[1], c[0], ...c.sublist(2)].join(';')), contains('Dia'));
    });

    test('o motivo não repete o que está escrito na linha', () {
      const nome = 'Zebedeu Sobrenome';
      for (var coluna = 1; coluna <= 12; coluna++) {
        for (final ruim in ['x9y9', '-77', '']) {
          final linha =
              (_boa.replaceFirst('Beltrano', nome).split(';')
                    ..[coluna - 1] = ruim)
                  .join(';');
          final a = lerArquivoBalanca('${_com(9, '900')}\n$linha');
          for (final r in a.recusadas) {
            expect(r.motivo, isNot(contains('Zebedeu')));
            expect(r.motivo, isNot(contains('x9y9')));
            expect(r.motivo, isNot(contains('77')));
            expect(r.motivo, isNot(contains('245')));
          }
        }
      }
    });

    test('uma aspa no apelido não engole as linhas de baixo', () {
      final a = lerArquivoBalanca(
        [
          _com(4, 'Zé "Baixinho'),
          _com(9, '103'),
          _com(9, '104').replaceFirst('Beltrano', 'Tião "Preto'),
        ].join('\r\n'),
      );
      expect(a.recusadas, isEmpty);
      expect(
        [for (final p in a.pesagens) p.nomePessoa],
        ['Zé "Baixinho', 'Beltrano', 'Tião "Preto'],
      );
    });
  });

  group('a mesma pesagem no mesmo arquivo', () {
    test('igual, conta uma vez só', () {
      final a = lerArquivoBalanca([_boa, _com(9, '103'), _boa].join('\n'));
      expect([for (final p in a.pesagens) p.numero], [102, 103]);
      expect(a.recusadas, isEmpty);
    });

    test('com outros dados, nenhuma das duas entra', () {
      final a = lerArquivoBalanca(
        [_boa, _com(9, '103'), _com(4, 'Ciclana'), _boa].join('\n'),
      );
      expect([for (final p in a.pesagens) p.numero], [103]);
      expect([for (final r in a.recusadas) r.linha], [1, 3, 4]);
      expect(a.recusadas.first.motivo, contains('linha 3'));
      expect(a.recusadas.last.motivo, contains('linha 3'));
      expect(a.recusadas[1].motivo, contains('linha 1'));
      expect(a.recusadas[1].motivo, isNot(contains('Ciclana')));
    });

    test('o mesmo número em outra hora é outra pesagem', () {
      final a = lerArquivoBalanca([_boa, _com(2, '15:00:00')].join('\n'));
      expect(a.pesagens, hasLength(2));
    });
  });

  group('arquivo que não é da balança', () {
    test('avisa em vez de mostrar uma prévia vazia', () {
      for (final conteudo in [
        '',
        '\r\n\r\n',
        'Produto,Data,Quantidade\nAdubo,10/08/2026,3',
        'qualquer coisa',
        _boa.replaceAll(';', ','),
      ]) {
        expect(
          () => lerArquivoBalanca(conteudo),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'recado',
              contains('Não achei nenhuma pesagem'),
            ),
          ),
        );
      }
    });

    test('gente demais ou talhão demais não é a balança da fazenda', () {
      String com(int coluna, int quantos) => [
        for (var i = 0; i < quantos; i++)
          (_com(9, '${i + 1}').split(';')..[coluna - 1] = 'N$i').join(';'),
      ].join('\n');

      expect(lerArquivoBalanca(com(4, 300)).pesagens, hasLength(300));
      expect(lerArquivoBalanca(com(11, 300)).pesagens, hasLength(300));
      for (final (coluna, trecho) in [
        (4, '301 pessoas diferentes'),
        (11, '301 talhões diferentes'),
      ]) {
        expect(
          () => lerArquivoBalanca(com(coluna, 301)),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'recado',
              contains(trecho),
            ),
          ),
        );
      }
    });
  });
}
