import 'dart:io';

import 'package:caderno_fazenda/copia/copia_banco.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

/// Baixa pelo terminal a mesma cópia da tela "Cópia dos dados": o banco
/// inteiro num `.zip` de planilhas CSV, sem depender da AWS.
///
/// Não substitui o backup automático do RDS. Uso, na raiz do projeto, com o
/// `.env` preenchido:
///
/// ```
/// dart run tool/copia_de_seguranca.dart                  # na pasta copias/
/// dart run tool/copia_de_seguranca.dart /media/pendrive
/// ```
///
/// Usa o usuário do aplicativo, só lendo. A folha de pagamento, as senhas e
/// os PINs não entram (ver [copiarBanco]). A pasta `copias/` fica fora do Git.
/// Para pôr a cópia num banco novo: `tool/voltar_copia.dart`.
Future<void> main(List<String> argumentos) async {
  ConexaoMysql? banco;
  try {
    banco = await ConexaoMysql.abrir(
      ConfiguracaoBanco.carregar(),
      tempoLimiteConsulta: const Duration(minutes: 10),
    );
    final copia = await copiarBanco(banco);
    final pasta = Directory(argumentos.firstOrNull ?? 'copias');
    await pasta.create(recursive: true);
    final arquivo = File('${pasta.path}/${copia.nome}');
    // Uma cópia cortada pela metade nunca fica com o nome de cópia pronta.
    final temporario = File('${arquivo.path}.tmp');
    await temporario.writeAsBytes(copia.zip, flush: true);
    await temporario.rename(arquivo.path);
    stdout.writeln(
      'Cópia pronta em ${arquivo.path}: '
      '${copia.linhasPorTabela.length} tabelas, ${copia.linhas} linhas.',
    );
  } on SystemAgroException catch (erro) {
    stderr.writeln('FALHOU: ${diagnosticarErroBanco(erro)}');
    if (erro is PersistenciaException) {
      stderr.writeln('Causa técnica: ${erro.causa}');
    }
    exitCode = 1;
  } on FileSystemException catch (erro) {
    stderr.writeln('FALHOU ao gravar o arquivo: $erro');
    exitCode = 1;
  } finally {
    await banco?.fechar();
  }
}
