import 'dart:io';

import 'package:test/test.dart';

import '../../tool/aplicar_sql.dart';

void main() {
  group('senha de usuário novo no aplicar_sql', () {
    test('acha cada marcador uma vez, na ordem', () {
      final comandos = [
        "CREATE USER IF NOT EXISTS 'a'@'%' IDENTIFIED BY '<SENHA_DO_APP>'",
        "ALTER USER 'a'@'%' IDENTIFIED BY '<SENHA_DO_APP>'",
        "CREATE USER 'b'@'%' IDENTIFIED BY '<SENHA_DA_FOLHA_2>'",
        'GRANT SELECT ON x.* TO a',
      ];
      expect(marcadoresDeSenha(comandos), [
        '<SENHA_DO_APP>',
        '<SENHA_DA_FOLHA_2>',
      ]);
      expect(marcadoresDeSenha(['SELECT 1']), isEmpty);
    });

    test('troca o marcador pela senha e deixa o resto igual', () {
      final comando =
          "CREATE USER 'a'@'%' IDENTIFIED BY '<SENHA_DO_APP>' REQUIRE SSL";
      expect(
        trocarMarcadores(comando, {'<SENHA_DO_APP>': 'Senha-Boa-2026'}),
        "CREATE USER 'a'@'%' IDENTIFIED BY 'Senha-Boa-2026' REQUIRE SSL",
      );
      // Sem senha para o marcador, fica como estava (e o script recusa).
      expect(trocarMarcadores(comando, {}), comando);
    });

    test('escapa aspas e barra invertida para não quebrar o SQL', () {
      expect(
        trocarMarcadores("BY '<SENHA_X>'", {'<SENHA_X>': r"a'b\c"}),
        r"BY 'a''b\\c'",
      );
    });

    test('senha nova: 12 caracteres, sem espaço, aspas nem barra', () {
      expect(problemaNaSenhaNova('Senha-Boa-2026'), isNull);
      expect(problemaNaSenhaNova('curta-2026'), contains('12 caracteres'));
      for (final ruim in [
        'tem espaco no meio',
        "tem'aspas-simples",
        'tem"aspas-duplas',
        'tem`crase-aqui-x',
        r'tem\barra-invertida',
      ]) {
        expect(problemaNaSenhaNova(ruim), contains('não pode'), reason: ruim);
      }
    });

    test('roles.sql e folha_usuario.sql não têm senha, só o marcador', () {
      for (final caminho in ['banco/roles.sql', 'banco/folha_usuario.sql']) {
        final texto = File(caminho).readAsStringSync();
        final semComentario = texto
            .split('\n')
            .where((linha) => !linha.trimLeft().startsWith('--'))
            .join('\n');
        expect(
          RegExp(r"IDENTIFIED BY '([^']*)'")
              .allMatches(semComentario)
              .map((achado) => achado[1])
              .toSet(),
          hasLength(1),
          reason: caminho,
        );
        expect(
          RegExp(r"IDENTIFIED BY '<SENHA_[A-Z_]+>'").hasMatch(semComentario),
          isTrue,
          reason: caminho,
        );
        expect(semComentario, contains('REQUIRE SSL'), reason: caminho);
        // O programa só mexe em linhas: nada de CREATE, ALTER, DROP ou TRIGGER.
        expect(
          RegExp(r'GRANT SELECT, INSERT, UPDATE, DELETE ON \w+\.\* TO')
              .hasMatch(semComentario),
          isTrue,
          reason: caminho,
        );
        expect(semComentario, isNot(contains('ALL PRIVILEGES')));
      }
    });
  });
}
