import 'dart:io';

import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conferencia_esquema.dart';

/// Testa só a conexão com o MySQL, sem tocar em nenhum dado.
///
/// Antes de rodar, exporte as variáveis do `.env` e deixe o
/// `global-bundle.pem` na raiz do projeto:
///
/// ```
/// set -a; source .env; set +a
/// dart run bin/testar_conexao.dart
/// ```
///
/// Se der certo, mostra a versão do servidor, o usuário e confere se o banco
/// tem todas as tabelas e colunas que esta versão do programa usa; se faltar
/// alguma, diz qual script de `banco/` rodar. Se falhar, mostra o erro
/// técnico (que a aplicação normal esconde).
Future<void> main() async {
  ConexaoMysql? banco;
  try {
    final config = ConfiguracaoBanco.carregar();
    print('Conectando (${config.origemConfiguracao}): $config');

    banco = await ConexaoMysql.abrir(config);
    print('Conexão aberta com TLS=${config.usarTls}.');

    await banco.usar('consultar o servidor', (conexao) async {
      final info = await conexao.execute(
        'SELECT VERSION() AS versao, CURRENT_USER() AS usuario, '
        'DATABASE() AS banco',
      );
      for (final linha in info.rows) {
        print('Servidor: ${linha.assoc()}');
      }
    });

    final conferencia = await conferirEsquema(banco);
    print(
      'Triggers de auditoria: ${conferencia.triggers} (esperado: 14; o '
      'usuário do aplicativo só enxerga os triggers se tiver permissão '
      'TRIGGER, então 0 aqui pode ser só falta de permissão)',
    );
    print('Fuso horário do MySQL: ${conferencia.fusoServidor}');
    for (final p in conferencia.faltando) {
      print(
        '${p.obrigatoria ? 'FALTA' : 'Não tem (só se usar)'}: ${p.nome} '
        '(${p.paraQue}) -> rode banco/${p.script}',
      );
    }
    if (!conferencia.completo) {
      stderr.writeln(
        'O banco está atrasado em relação ao programa. Rode, nesta ordem: '
        '${conferencia.scriptsQueFaltam.map((s) => 'banco/$s').join(', ')} '
        '(dart run tool/aplicar_sql.dart <arquivo>).',
      );
      exitCode = 2;
      return;
    }
    print('OK: tudo certo com a conexão.');
  } on PersistenciaException catch (erro) {
    stderr.writeln('FALHOU: ${diagnosticarErroBanco(erro)}');
    stderr.writeln('Erro técnico: ${erro.causa}');
    exitCode = 1;
  } on SystemAgroException catch (erro) {
    stderr.writeln('FALHOU: ${diagnosticarErroBanco(erro)}');
    exitCode = 1;
  } finally {
    await banco?.fechar();
  }
}
