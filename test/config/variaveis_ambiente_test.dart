import 'dart:io';

import 'package:caderno_fazenda/config/variaveis_ambiente.dart';
import 'package:test/test.dart';

void main() {
  for (final sufixo in ['DOMINIO', 'DONO', 'ASSETS']) {
    final nova = 'SYSTEMAGRO_$sufixo';
    final antiga = 'AGROGESTOR_$sufixo';

    group(nova, () {
      test('lê quando só o nome novo está preenchido', () {
        expect(
          lerVariavelSystemAgro({nova: '  valor-novo  '}, sufixo),
          'valor-novo',
        );
      });

      test('aceita o nome antigo como reserva', () {
        expect(
          lerVariavelSystemAgro({antiga: '  valor-antigo  '}, sufixo),
          'valor-antigo',
        );
      });

      test('quando os dois estão preenchidos, vale o nome novo', () {
        expect(
          lerVariavelSystemAgro({
            nova: 'valor-novo',
            antiga: 'valor-antigo',
          }, sufixo),
          'valor-novo',
        );
      });

      test('nome novo vazio cai para o nome antigo', () {
        expect(
          lerVariavelSystemAgro({nova: '   ', antiga: 'valor-antigo'}, sufixo),
          'valor-antigo',
        );
      });

      test('sem nenhum dos dois ou ambos vazios devolve null', () {
        expect(lerVariavelSystemAgro({}, sufixo), isNull);
        expect(lerVariavelSystemAgro({nova: ' ', antiga: ''}, sufixo), isNull);
      });
    });
  }

  group('SYSTEMAGRO_APK em deploy/apk/gerar_apk.sh', () {
    String avaliarPasta(Map<String, String> env) {
      final script = File('deploy/apk/gerar_apk.sh').readAsStringSync();
      final linha = script
          .split('\n')
          .firstWhere((l) => l.startsWith('PASTA='));
      final res = Process.runSync(
        'bash',
        ['-c', '$linha; echo "\$PASTA"'],
        environment: {'HOME': '/home/teste', ...env},
        includeParentEnvironment: false,
      );
      expect(res.exitCode, 0, reason: res.stderr.toString());
      return res.stdout.toString().trim();
    }

    test('lê quando só o nome novo está preenchido', () {
      expect(avaliarPasta({'SYSTEMAGRO_APK': '/tmp/novo'}), '/tmp/novo');
    });

    test('aceita o nome antigo como reserva', () {
      expect(avaliarPasta({'AGROGESTOR_APK': '/tmp/antigo'}), '/tmp/antigo');
    });

    test('quando os dois estão preenchidos, vale o nome novo', () {
      expect(
        avaliarPasta({
          'SYSTEMAGRO_APK': '/tmp/novo',
          'AGROGESTOR_APK': '/tmp/antigo',
        }),
        '/tmp/novo',
      );
    });

    test('sem nenhum dos dois usa ~/systemagro-apk', () {
      expect(avaliarPasta({}), '/home/teste/systemagro-apk');
    });
  });

  group('separarDominios', () {
    test('um endereço só', () {
      expect(separarDominios('systemagro.duckdns.org'), [
        'systemagro.duckdns.org',
      ]);
    });

    test('vários, na ordem, sem espaço, minúsculas e sem repetir', () {
      expect(
        separarDominios(
          ' AgroGestorOG.com.br , systemagro.duckdns.org,agrogestorog.com.br,',
        ),
        ['agrogestorog.com.br', 'systemagro.duckdns.org'],
      );
    });

    test('vazio ou nulo vira lista vazia (painel fora da internet)', () {
      expect(separarDominios(null), isEmpty);
      expect(separarDominios(''), isEmpty);
      expect(separarDominios(' , '), isEmpty);
    });
  });
}
