import 'dart:async';
import 'dart:io';

import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:mysql_client_plus/exception.dart';
import 'package:test/test.dart';

void main() {
  late Directory pastaTemp;

  setUp(() {
    pastaTemp = Directory.systemTemp.createTempSync('caderno_banco_test_');
  });

  tearDown(() {
    if (pastaTemp.existsSync()) {
      pastaTemp.deleteSync(recursive: true);
    }
  });

  group('lerArquivoEnv e ConfiguracaoBanco.carregar', () {
    test('faz parser de comentarios, linhas vazias, export e aspas', () {
      final mapa = lerArquivoEnv('''
# Comentario inicial
DB_HOST=rds.exemplo.internal

export DB_PORT="3306"
DB_NAME='fazenda_cafe'
DB_USER = app_fazenda
DB_PASSWORD="segredo=com=igual"
''');

      expect(mapa['DB_HOST'], 'rds.exemplo.internal');
      expect(mapa['DB_PORT'], '3306');
      expect(mapa['DB_NAME'], 'fazenda_cafe');
      expect(mapa['DB_USER'], 'app_fazenda');
      expect(mapa['DB_PASSWORD'], 'segredo=com=igual');
    });

    test(
      'carrega arquivo externo e prioriza variaveis do sistema nao vazias',
      () {
        final arquivo = File('${pastaTemp.path}${Platform.pathSeparator}.env');
        arquivo.writeAsStringSync('''
DB_HOST=host-do-arquivo
DB_PORT=3306
DB_NAME=banco_arquivo
DB_USER=usuario_arquivo
DB_PASSWORD=senha-super-secreta
DB_SSL_CA=cert/custom.pem
DB_SSL_ENABLED=false
DB_TIMEOUT_SECONDS=15
''');

        final config = ConfiguracaoBanco.carregar(
          caminhoArquivo: arquivo.path,
          ambiente: {
            'DB_HOST': 'host-do-ambiente',
            'DB_USER': '   ', // nao deve apagar o valor valido do .env
          },
        );

        expect(config.host, 'host-do-ambiente');
        expect(config.porta, 3306);
        expect(config.nomeBanco, 'banco_arquivo');
        expect(config.usuario, 'usuario_arquivo');
        expect(config.senha, 'senha-super-secreta');
        expect(config.certificadoTls, 'cert/custom.pem');
        expect(config.usarTls, isFalse);
        expect(config.timeoutConexao, const Duration(seconds: 15));
        expect(config.toString(), isNot(contains('senha-super-secreta')));
        expect(config.toString(), contains('***'));
      },
    );

    test(
      'rejeita arquivo explicito ausente e parametros opcionais invalidos',
      () {
        expect(
          () => ConfiguracaoBanco.carregar(
            caminhoArquivo: '${pastaTemp.path}/inexistente.env',
            ambiente: const {},
          ),
          throwsA(isA<DadoInvalidoException>()),
        );

        expect(
          () => ConfiguracaoBanco.doAmbiente({
            'DB_HOST': 'h',
            'DB_PORT': '3306',
            'DB_NAME': 'b',
            'DB_USER': 'u',
            'DB_PASSWORD': 's',
            'DB_SSL_ENABLED': 'talvez',
          }),
          throwsA(isA<DadoInvalidoException>()),
        );

        expect(
          () => ConfiguracaoBanco.doAmbiente({
            'DB_HOST': 'h',
            'DB_PORT': '3306',
            'DB_NAME': 'b',
            'DB_USER': 'u',
            'DB_PASSWORD': 's',
            'DB_TIMEOUT_SECONDS': '999',
          }),
          throwsA(isA<DadoInvalidoException>()),
        );
      },
    );
  });

  group('diagnosticarErroBanco', () {
    test(
      'traduz principais erros de configuracao e AWS em portugues claro',
      () {
        expect(
          diagnosticarErroBanco(
            DadoInvalidoException(
              'DB_HOST',
              'variável de ambiente não definida',
            ),
          ),
          allOf(
            contains('DB_HOST'),
            contains('.env.example'),
            contains('.env'),
          ),
        );

        expect(
          diagnosticarErroBanco(
            Exception('Certificado global-bundle.pem não encontrado'),
          ),
          contains('global-bundle.pem'),
        );

        expect(
          diagnosticarErroBanco(TimeoutException('tempo esgotado')),
          allOf(contains('offline/desconectado'), contains('modo local')),
        );

        expect(
          diagnosticarErroBanco(const SocketException('Connection refused')),
          allOf(contains('offline/desconectado'), contains('modo local')),
        );

        expect(
          diagnosticarErroBanco(
            Exception('Error 1045: Access denied for user'),
          ),
          allOf(contains('DB_USER'), contains('DB_PASSWORD')),
        );

        expect(
          diagnosticarErroBanco(Exception('Error 1049: Unknown database')),
          contains('DB_NAME'),
        );
      },
    );
  });

  group('inicializarRepositorios', () {
    test('abre em memoria local quando tentarMysql=false', () async {
      final res = await inicializarRepositorios(tentarMysql: false);
      expect(res.modo, ModoConexaoBanco.memoriaLocal);
      expect(res.conectadoAoBanco, isFalse);
      expect(res.repositorios.avisoOffline, isNull);
    });

    test('abre em fallback offline com aviso claro quando AWS falha', () async {
      final arquivo = File('${pastaTemp.path}${Platform.pathSeparator}.env');
      arquivo.writeAsStringSync('''
DB_HOST=aws-offline.exemplo
DB_PORT=3306
DB_NAME=caderno
DB_USER=app
DB_PASSWORD=123
''');

      final res = await inicializarRepositorios(
        tentarMysql: true,
        caminhoArquivoEnv: arquivo.path,
        ambiente: const {},
        abridorConexao: (_) async => throw TimeoutException('AWS desligada'),
      );

      expect(res.modo, ModoConexaoBanco.mysqlOfflineFallback);
      expect(res.conectadoAoBanco, isFalse);
      expect(res.repositorios.avisoOffline, isNotNull);
      expect(res.repositorios.avisoOffline, contains('offline/desconectado'));
      expect(res.instrucaoReconexao, isNotNull);
      expect(res.instrucaoReconexao, contains('.env'));
    });

    test('repropaga falha quando exigirMysql=true', () async {
      final arquivo = File('${pastaTemp.path}${Platform.pathSeparator}.env');
      arquivo.writeAsStringSync('''
DB_HOST=aws-offline.exemplo
DB_PORT=3306
DB_NAME=caderno
DB_USER=app
DB_PASSWORD=123
''');

      expect(
        () => inicializarRepositorios(
          tentarMysql: true,
          exigirMysql: true,
          caminhoArquivoEnv: arquivo.path,
          ambiente: const {},
          abridorConexao: (_) async => throw TimeoutException('AWS desligada'),
        ),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('exigirMysql sozinho também tenta o MySQL e falha', () async {
      final arquivo = File('${pastaTemp.path}${Platform.pathSeparator}.env');
      arquivo.writeAsStringSync('''
DB_HOST=aws-offline.exemplo
DB_PORT=3306
DB_NAME=caderno
DB_USER=app
DB_PASSWORD=123
''');
      var tentou = false;

      await expectLater(
        inicializarRepositorios(
          tentarMysql: false,
          exigirMysql: true,
          caminhoArquivoEnv: arquivo.path,
          ambiente: const {},
          abridorConexao: (_) async {
            tentou = true;
            throw TimeoutException('AWS desligada');
          },
        ),
        throwsA(isA<TimeoutException>()),
      );
      expect(tentou, isTrue);
    });
  });

  group('falhaDeConexaoComBanco', () {
    test('banco desligado, rede e tempo esgotado são falha de conexão', () {
      expect(
        falhaDeConexaoComBanco(
          PersistenciaException(
            'salvar lançamento',
            causa: const SocketException('Connection refused'),
          ),
        ),
        isTrue,
      );
      expect(
        falhaDeConexaoComBanco(
          PersistenciaException('listar', causa: TimeoutException('lento')),
        ),
        isTrue,
      );
      expect(
        falhaDeConexaoComBanco(PersistenciaException('reconectar ao banco')),
        isTrue,
      );
      expect(
        falhaDeConexaoComBanco(
          PersistenciaException('salvar', causa: 'MySQL: connection closed'),
        ),
        isTrue,
      );
      expect(
        falhaDeConexaoComBanco(
          PersistenciaException(
            'salvar',
            causa: const MySQLServerException('server lost', 2013),
          ),
        ),
        isTrue,
      );
      expect(
        falhaDeConexaoComBanco(
          PersistenciaException('salvar', causa: 'MySQL error 2006'),
        ),
        isTrue,
      );
      expect(
        falhaDeConexaoComBanco(
          PersistenciaException('salvar', causa: 'errno: 2055'),
        ),
        isTrue,
      );
    });

    test('dado recusado pelo banco não é falha de conexão', () {
      expect(
        falhaDeConexaoComBanco(
          PersistenciaException(
            'salvar insumo',
            causa: "Data too long for column 'nome' at row 1",
          ),
        ),
        isFalse,
      );
      expect(
        falhaDeConexaoComBanco(
          PersistenciaException('salvar', causa: "Duplicate entry 'x'"),
        ),
        isFalse,
      );
      expect(
        falhaDeConexaoComBanco(
          PersistenciaException(
            'salvar',
            causa: "Duplicate entry 'Talhao 2013'",
          ),
        ),
        isFalse,
      );
      expect(
        falhaDeConexaoComBanco(
          PersistenciaException('salvar', causa: "Valor inválido: 2006 / 2055"),
        ),
        isFalse,
      );
      expect(
        falhaDeConexaoComBanco(
          PersistenciaException(
            'salvar',
            causa: const MySQLServerException("Duplicate entry '2013'", 1062),
          ),
        ),
        isFalse,
      );
    });
  });

  group('fraseNaTela', () {
    test('banco que caiu: diz o que fazer, sem prometer que nada entrou', () {
      final frase = fraseNaTela(
        PersistenciaException(
          'salvar talhão',
          causa: const SocketException('Connection reset by peer'),
        ),
      );
      expect(frase, semConexaoComOBanco);
      expect(frase, isNot(contains('persistência')));
      expect(frase, isNot(contains('nada foi')));
    });

    test('outro erro do banco também não mostra texto técnico', () {
      final frase = fraseNaTela(
        PersistenciaException('salvar talhão', causa: 'Data too long'),
      );
      expect(frase, isNot(contains('persistência')));
      expect(frase, contains('tente de novo'));
    });

    test('erro que a pessoa pode arrumar continua com a frase dele', () {
      final erro = DadoInvalidoException('hectares', 'deve ser maior que zero');
      expect(fraseNaTela(erro), erro.mensagem);
    });
  });
}
