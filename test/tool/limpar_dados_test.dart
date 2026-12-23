import 'dart:io';

import 'package:test/test.dart';

import '../../tool/limpar_dados.dart';

RetratoDoBanco _retrato({
  Map<String, int>? linhas,
  int historico = 0,
  int operacoesExtras = 0,
  List<String> administradores = const ['Admin Teste'],
  List<String> trabalhadores = const [],
  List<String> outrasTabelas = const [],
}) => RetratoDoBanco(
  banco: 'systemagro',
  linhas: linhas ?? {for (final t in tabelasParaLimpar) t.nome: 0},
  historico: historico,
  operacoesExtras: operacoesExtras,
  administradores: administradores,
  trabalhadores: trabalhadores,
  outrasTabelas: outrasTabelas,
);

void main() {
  group('limpeza do banco', () {
    test('apaga quem aponta antes de quem é apontado (chaves do schema)', () {
      // Lê as chaves estrangeiras do banco/systemagro.sql: para cada tabela
      // filha, a tabela mãe tem que sair depois dela.
      final sql = File('banco/systemagro.sql').readAsStringSync();
      final ordem = [for (final t in tabelasParaLimpar) t.nome];
      final tabela = RegExp(r'CREATE TABLE IF NOT EXISTS (\w+) \(');
      final chave = RegExp(r'REFERENCES (\w+) \(');
      final inicios = tabela.allMatches(sql).toList();
      var conferidas = 0;
      for (var i = 0; i < inicios.length; i++) {
        final filha = inicios[i][1]!;
        final fim = i + 1 < inicios.length ? inicios[i + 1].start : sql.length;
        for (final ref in chave.allMatches(
          sql.substring(inicios[i].start, fim),
        )) {
          final mae = ref[1]!;
          if (!ordem.contains(filha) || !ordem.contains(mae)) continue;
          expect(
            ordem.indexOf(filha),
            lessThan(ordem.indexOf(mae)),
            reason: '$filha aponta para $mae',
          );
          conferidas++;
        }
      }
      expect(conferidas, greaterThan(15));
    });

    test('limpa todas as tabelas de dados do schema e nenhuma de fora', () {
      final sql = File('banco/systemagro.sql').readAsStringSync();
      final todas = [
        for (final m in RegExp(
          r'CREATE TABLE IF NOT EXISTS (\w+) \(',
        ).allMatches(sql))
          m[1]!,
      ];
      // Só ficam de fora as tabelas tratadas à parte.
      expect(tabelasDesconhecidas(todas), isEmpty);
      expect(
        todas.toSet().difference({for (final t in tabelasParaLimpar) t.nome}),
        {
          'operacao',
          'usuario_campo',
          'historico_alteracoes',
          'parametros_fazenda',
          'copia_dados',
        },
      );
    });

    test('mantém as mesmas operações que os scripts do banco criam', () {
      // Cada INSERT de operação do systemagro.sql (banco novo) e do
      // servicos_campo.sql (banco antigo) tem que estar em operacoesPadrao,
      // com o mesmo perfil: senão a limpeza apaga um serviço do café ou o
      // devolve com o perfil errado.
      final insert = RegExp(
        r"SELECT '([^']+)', '([^']+)', '([^']+)', ([01]), "
        r"'(obrigatorio|opcional|nao)', (NULL|'[^']+'), 1",
      );
      final esperado = {
        for (final o in operacoesPadrao)
          o.nome: [
            o.descricao,
            o.categoria,
            o.usaInsumo ? '1' : '0',
            o.equipamento,
            o.unidadeProducao == null ? 'NULL' : "'${o.unidadeProducao}'",
          ],
      };
      for (final arquivo in [
        'banco/systemagro.sql',
        'banco/servicos_campo.sql',
      ]) {
        final sql = File(arquivo).readAsStringSync();
        final achadas = {
          for (final m in insert.allMatches(sql))
            m[1]!: [m[2]!, m[3]!, m[4]!, m[5]!, m[6]!],
        };
        expect(achadas, esperado, reason: arquivo);
      }
      expect(operacoesPadrao, hasLength(14));
    });

    test('tabela que a limpeza não conhece aparece em "outras tabelas"', () {
      expect(tabelasDesconhecidas(['talhao', 'servico_novo', 'area', 'b']), [
        'b',
        'servico_novo',
      ]);
    });

    test('recusa o banco do PI e nome estranho', () {
      expect(problemaParaLimpar('systemagro'), isNull);
      expect(problemaParaLimpar('caderno_fazenda'), contains('Integrador'));
      expect(
        problemaParaLimpar('caderno_fazenda', permitirCadernoFazenda: true),
        isNull,
      );
      expect(problemaParaLimpar('sys-agro'), isNotNull);
      expect(problemaParaLimpar(''), isNotNull);
    });

    test('confirmação só com o nome exato do banco', () {
      expect(confirmacaoValida('systemagro', 'systemagro'), isTrue);
      expect(confirmacaoValida(' systemagro \n', 'systemagro'), isTrue);
      expect(confirmacaoValida('SYSTEMAGRO', 'systemagro'), isFalse);
      expect(confirmacaoValida('sim', 'systemagro'), isFalse);
      expect(confirmacaoValida(null, 'systemagro'), isFalse);
    });

    test('trabalhadores só saem com "s" ou "sim"', () {
      expect(respostaSim('s'), isTrue);
      expect(respostaSim(' Sim '), isTrue);
      expect(respostaSim(''), isFalse);
      expect(respostaSim('n'), isFalse);
      expect(respostaSim(null), isFalse);
    });

    test('prévia mostra o que sai, o que fica e as tabelas desconhecidas', () {
      final texto = textoDaPrevia(
        _retrato(
          linhas: {'talhao': 5, 'area': 4},
          historico: 43,
          operacoesExtras: 1,
          administradores: ['Admin Teste'],
          trabalhadores: ['Fulano Teste', 'Beltrano Teste'],
          outrasTabelas: ['servico_novo'],
        ),
        host: 'banco.exemplo',
      );
      expect(texto, contains('Banco systemagro em banco.exemplo'));
      expect(texto, contains('     5  talhões (talhao)'));
      expect(texto, contains('     4  áreas (area)'));
      expect(texto, contains('    43  histórico de alterações'));
      expect(texto, contains('operações além das 14 que vêm com o SystemAgro'));
      expect(texto, contains('administradores do site (1): Admin Teste'));
      expect(
        texto,
        contains('trabalhadores (2): Fulano Teste, Beltrano Teste'),
      );
      expect(texto, contains('outras tabelas: servico_novo'));
      // Tabela que não existe no banco não aparece na lista.
      expect(texto, isNot(contains('(compra)')));
      expect(texto.indexOf('(area)'), lessThan(texto.indexOf('(talhao)')));
    });

    test('total a apagar conta trabalhadores só se pedido', () {
      final r = _retrato(
        linhas: {'talhao': 5},
        historico: 2,
        operacoesExtras: 1,
        trabalhadores: ['Fulano Teste'],
      );
      expect(r.totalParaApagar(apagarTrabalhadores: false), 8);
      expect(r.totalParaApagar(apagarTrabalhadores: true), 9);
      expect(_retrato().totalParaApagar(apagarTrabalhadores: true), 0);
    });

    test('falha com chave estrangeira explica e aponta a tabela nova', () {
      final texto = mensagemDeFalhaAoApagar(
        'MySQLServerException [1451]: Cannot delete or update a parent row',
        _retrato(outrasTabelas: ['servico_novo']),
      );
      expect(texto, contains('Nada foi apagado'));
      expect(texto, contains('servico_novo'));
      expect(
        mensagemDeFalhaAoApagar('outro erro', _retrato()),
        contains('nada foi apagado'),
      );
    });
  });
}
