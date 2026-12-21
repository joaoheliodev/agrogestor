import 'dart:async';
import 'dart:io';

import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';
import 'package:test/test.dart';

class _ConexaoFalsa implements MySQLConnection {
  final String nome;
  bool fechada = false;
  int chamadasClose = 0;

  _ConexaoFalsa(this.nome);

  @override
  bool get connected => !fechada;

  @override
  Future<void> close() async {
    fechada = true;
    chamadasClose++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('ConexaoMysql timeout de consulta', () {
    test(
      'timeout fecha a conexão, lança falha reconhecida e reconecta na próxima',
      () async {
        final abertas = <_ConexaoFalsa>[];
        _ConexaoFalsa criar() {
          final c = _ConexaoFalsa('conn-${abertas.length + 1}');
          abertas.add(c);
          return c;
        }

        final primeira = criar();
        final conexao = ConexaoMysql.paraTeste(
          primeira,
          reabrir: () async => criar(),
          tempoLimiteConsulta: const Duration(milliseconds: 50),
        );

        Object? erroCapturado;
        try {
          await conexao.usar<void>('consulta lenta', (_) async {
            await Completer<void>().future;
          });
        } catch (e) {
          erroCapturado = e;
        }

        expect(erroCapturado, isA<PersistenciaException>());
        final p = erroCapturado as PersistenciaException;
        expect(p.causa, isA<TimeoutException>());
        expect(falhaDeConexaoComBanco(p), isTrue);
        expect(primeira.fechada, isTrue);
        expect(primeira.chamadasClose, 1);

        // Próxima consulta deve reabrir e funcionar normalmente.
        String? usada;
        await conexao.usar('consulta rápida', (c) async {
          usada = (c as _ConexaoFalsa).nome;
        });
        expect(usada, 'conn-2');
        expect(abertas, hasLength(2));
      },
    );

    test(
      'falhaDeConexaoComBanco reconhece timeout textual e TimeoutException',
      () {
        expect(
          falhaDeConexaoComBanco(
            PersistenciaException('ler', causa: TimeoutException('passou')),
          ),
          isTrue,
        );
        expect(
          falhaDeConexaoComBanco(
            PersistenciaException('ler', causa: 'tempo limite excedido'),
          ),
          isTrue,
        );
        expect(
          falhaDeConexaoComBanco(
            PersistenciaException('ler', causa: 'MySQL server has gone away'),
          ),
          isTrue,
        );
        expect(
          falhaDeConexaoComBanco(
            PersistenciaException('ler', causa: 'Error 2006'),
          ),
          isTrue,
        );
        expect(
          falhaDeConexaoComBanco(
            PersistenciaException('ler', causa: 'Error 2013'),
          ),
          isTrue,
        );
        expect(
          falhaDeConexaoComBanco(
            PersistenciaException('ler', causa: 'Error 2055'),
          ),
          isTrue,
        );
        expect(
          falhaDeConexaoComBanco(
            PersistenciaException('ler', causa: 'socket closed'),
          ),
          isTrue,
        );
      },
    );

    test(
      'erro assíncrono tardio após timeout não escapa como unhandled error',
      () async {
        final errosNaoTratados = <Object>[];
        final c = _ConexaoFalsa('lenta');
        final conexao = ConexaoMysql.paraTeste(
          c,
          reabrir: () async => _ConexaoFalsa('nova'),
          tempoLimiteConsulta: const Duration(milliseconds: 30),
        );
        await runZonedGuarded(
          () async {
            final completer = Completer<void>();
            await expectLater(
              conexao.usar<void>('lenta', (_) => completer.future),
              throwsA(isA<PersistenciaException>()),
            );
            completer.completeError(const SocketException('socket fechado'));
            await Future<void>.delayed(const Duration(milliseconds: 20));
          },
          (erro, _) {
            errosNaoTratados.add(erro);
          },
        );

        expect(errosNaoTratados, isEmpty);
      },
    );

    test(
      'falha de conexão sem timeout marca reconexão na próxima chamada',
      () async {
        final primeira = _ConexaoFalsa('c1');
        final segunda = _ConexaoFalsa('c2');
        var reabriu = 0;
        final conexao = ConexaoMysql.paraTeste(
          primeira,
          reabrir: () async {
            reabriu++;
            return segunda;
          },
        );

        await expectLater(
          conexao.usar<void>(
            'consulta',
            (_) async => throw Exception('MySQL server has gone away (2006)'),
          ),
          throwsA(isA<PersistenciaException>()),
        );
        final nome = await conexao.usar(
          'seguinte',
          (c) async => (c as _ConexaoFalsa).nome,
        );
        expect(reabriu, 1);
        expect(nome, 'c2');
      },
    );

    test('consulta normal dentro do prazo não fecha a conexão', () async {
      final c = _ConexaoFalsa('unica');
      var reconexoes = 0;
      final conexao = ConexaoMysql.paraTeste(
        c,
        reabrir: () async {
          reconexoes++;
          return _ConexaoFalsa('outra');
        },
        tempoLimiteConsulta: const Duration(seconds: 2),
      );

      final r = await conexao.usar('rápida', (_) async => 42);
      expect(r, 42);
      expect(c.fechada, isFalse);
      expect(reconexoes, 0);
    });

    test(
      'usar aninhado dentro do mesmo prazo não fecha antes da hora',
      () async {
        final c = _ConexaoFalsa('aninhada');
        final conexao = ConexaoMysql.paraTeste(
          c,
          reabrir: () async => _ConexaoFalsa('nova'),
          tempoLimiteConsulta: const Duration(milliseconds: 200),
        );

        final r = await conexao.usar('externa', (_) async {
          return await conexao.usar('interna', (_) async {
            await Future<void>.delayed(const Duration(milliseconds: 30));
            return 'ok';
          });
        });
        expect(r, 'ok');
        expect(c.fechada, isFalse);
      },
    );
  });

  final amb = Platform.environment;
  final podeMysql = (amb['DB_HOST'] ?? '').isNotEmpty;

  group(
    'ConexaoMysql timeout no MySQL real',
    tags: ['mysql'],
    skip: podeMysql ? null : 'precisa de DB_HOST',
    () {
      test(
        'SELECT SLEEP(20) estoura em 15 s, fecha e reconecta na seguinte',
        () async {
          final conexao = await ConexaoMysql.abrir(
            ConfiguracaoBanco.doAmbiente(),
            tempoLimiteConsulta: const Duration(seconds: 15),
          );
          addTearDown(() => conexao.fechar());

          final inicio = DateTime.now();
          Object? erro;
          try {
            await conexao.usar(
              'sleep lento',
              (c) => c.execute('SELECT SLEEP(20)'),
            );
          } catch (e) {
            erro = e;
          }
          final duracao = DateTime.now().difference(inicio);

          expect(erro, isA<PersistenciaException>());
          expect(falhaDeConexaoComBanco(erro!), isTrue);
          expect(duracao.inSeconds, lessThan(19));

          final r = await conexao.usar('depois do timeout', (c) async {
            final res = await c.execute('SELECT 1 AS ok');
            return res.rows.first.colAt(0);
          });
          expect(r, '1');
        },
        timeout: const Timeout(Duration(seconds: 40)),
      );
    },
  );
}
