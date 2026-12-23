import 'dart:io';

import 'package:caderno_fazenda/copia/copia_banco.dart';
import 'package:caderno_fazenda/exceptions/copia_recusada_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

import 'aplicar_sql.dart' show lerEscondido, usuarioAdministrador;

/// Põe uma cópia dos dados (o `.zip` da tela "Cópia dos dados") num banco
/// novo: a conta da AWS acabou, o banco se perdeu, o sistema mudou de lugar.
///
/// O banco é o do `.env` (`DB_HOST`, `DB_NAME`) e precisa estar vazio, logo
/// depois do `banco/systemagro.sql`. Se já houver dado da fazenda, nada é
/// mudado. Conecta como administrador, com a senha pedida no terminal. Uso, na
/// raiz do projeto:
///
/// ```
/// dart run tool/aplicar_sql.dart banco/systemagro.sql
/// dart run tool/voltar_copia.dart caminho/systemagro-2026-12-22.zip
/// dart run bin/campo.dart --mysql --usuarios      # senhas e PINs de novo
/// ```
Future<void> main(List<String> argumentos) async {
  if (argumentos.length != 1) {
    stderr.writeln('Uso: dart run tool/voltar_copia.dart caminho/da/copia.zip');
    exitCode = 64;
    return;
  }

  ConexaoMysql? banco;
  try {
    final zip = File(argumentos.single).readAsBytesSync();
    final base = ConfiguracaoBanco.carregar(
      ambiente: {
        'DB_USER': 'nao-usado',
        'DB_PASSWORD': 'nao-usado',
        ...Platform.environment,
      },
    );
    final usuario = usuarioAdministrador();
    stdout.writeln(
      'Vou pôr ${argumentos.single} no banco ${base.nomeBanco} em '
      '${base.host}.',
    );
    final senha = lerEscondido(
      'Senha do usuário $usuario (não aparece ao digitar): ',
    );
    banco = await ConexaoMysql.abrir(
      ConfiguracaoBanco(
        host: base.host,
        porta: base.porta,
        nomeBanco: base.nomeBanco,
        usuario: usuario,
        senha: senha,
        certificadoTls: base.certificadoTls,
        usarTls: base.usarTls,
        timeoutConexao: base.timeoutConexao,
      ),
      tempoLimiteConsulta: const Duration(hours: 1),
    );
    final linhas = await voltarCopia(
      banco,
      zip,
      aoGravar: (tabela, linhas) =>
          stdout.writeln('  ${'$linhas'.padLeft(7)}  $tabela'),
    );
    final total = linhas.values.fold(0, (soma, n) => soma + n);
    stdout.writeln(
      '\nPronto: $total linhas de volta, conferidas tabela por tabela.\n'
      'As senhas e os PINs não vêm na cópia. Cadastre de novo com\n'
      '  dart run bin/campo.dart --mysql --usuarios',
    );
  } on CopiaRecusadaException catch (erro) {
    stderr.writeln('NÃO VOLTOU: $erro');
    exitCode = 1;
  } on FileSystemException catch (erro) {
    stderr.writeln('Não consegui ler o arquivo: $erro');
    exitCode = 1;
  } on SystemAgroException catch (erro) {
    stderr.writeln('FALHOU: ${diagnosticarErroBanco(erro)}');
    if (erro is PersistenciaException) {
      stderr.writeln('Causa técnica: ${erro.causa}');
    }
    exitCode = 1;
  } finally {
    await banco?.fechar();
  }
}
