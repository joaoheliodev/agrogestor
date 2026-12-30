import 'dart:async';
import 'dart:io';

import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/campo_repository_mysql.dart';
import 'package:caderno_fazenda/cli/menu_caderno.dart';
import 'package:caderno_fazenda/cli/terminal.dart';
import 'package:caderno_fazenda/despesas/despesas_repository_mysql.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/folha_repository_mysql.dart';
import 'package:caderno_fazenda/notas/compras_repository_mysql.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/util/encerramento.dart';

/// Menu interativo do Caderno de Campo.
///
/// Sem argumento (`dart run bin/caderno.dart`), usa os repositórios em memória:
/// não precisa de banco, mas tudo o que for cadastrado some quando o programa
/// termina. Com `--mysql` (`dart run bin/caderno.dart --mysql`), tenta ler o
/// `.env` (ou variáveis `DB_*`) e gravar no MySQL da AWS. Se o banco estiver
/// offline, exibe um aviso claro e abre normalmente em modo local temporário
/// (a menos que `--exigir-mysql` seja passado).
Future<void> main(List<String> argumentos) async {
  var portaWeb = 8080;
  for (final argumento in argumentos) {
    if (argumento.startsWith('--porta=')) {
      final lida = int.tryParse(argumento.substring('--porta='.length));
      if (lida == null || lida < 1 || lida > 65535) {
        stderr.writeln('Porta inválida: $argumento\n');
        stderr.writeln(_ajuda);
        exitCode = 64;
        return;
      }
      portaWeb = lida;
      continue;
    }
    if (!_argumentosConhecidos.contains(argumento)) {
      stderr.writeln('Argumento desconhecido: $argumento\n');
      stderr.writeln(_ajuda);
      exitCode = 64;
      return;
    }
  }
  if (argumentos.contains('--ajuda') || argumentos.contains('-h')) {
    stdout.writeln(_ajuda);
    return;
  }

  const terminal = TerminalConsole();
  // A pausa "Aperte Enter" só faz sentido com uma pessoa na frente da tela:
  // com as respostas vindas de um arquivo ou de um pipe, ela só atrapalharia.
  final pausas = stdin.hasTerminal && !argumentos.contains('--sem-pausa');
  final tentarMysql = argumentos.contains('--mysql');
  final exigirMysql = argumentos.contains('--exigir-mysql');
  final abrirWeb = argumentos.contains('--web');

  ResultadoInicializacaoBanco? inicio;
  InicioFolha? folha;
  ServidorPainel? servidorWeb;
  try {
    if (tentarMysql) {
      stdout.writeln('Verificando conexão com o MySQL na AWS...');
    }
    inicio = await inicializarRepositorios(
      tentarMysql: tentarMysql,
      exigirMysql: exigirMysql,
    );
    if (tentarMysql) {
      stdout.writeln('${inicio.mensagemStatus}\n');
    }
    if (abrirWeb) {
      final CampoRepository? campo = inicio.conexao == null
          ? null
          : CampoRepositoryMysql(inicio.conexao!);
      servidorWeb = ServidorPainel(
        inicio,
        compras: escolherRepositorioDeCompras(inicio.conexao),
        campo: campo,
        chaveSessaoCampo: _chaveCampoDoAmbiente(),
      );
      await servidorWeb.iniciar(porta: portaWeb);
      stdout.writeln('Painel Web Rural pronto em: ${servidorWeb.url}');
      if (inicio.conectadoAoBanco) {
        try {
          final comSenha = await servidorWeb.pedeSenha();
          stdout.writeln(
            comSenha
                ? 'Senha no painel: ligada (há administrador cadastrado).'
                : 'Senha no painel: desligada (sem administrador ativo ainda).',
          );
        } catch (_) {
          stdout.writeln('Senha no painel: ativa assim que o banco responder.');
        }
      }
      stdout.writeln('Pressione Ctrl+C para encerrar.');
      await esperarPedidoDeEncerrar();
      return;
    }
    // A folha (salários) usa um usuário próprio do banco, nunca o do app.
    folha = await abrirRepositorioDaFolha(tentarMysql: tentarMysql);
    await MenuCaderno(
      inicio.repositorios,
      terminal,
      pausas: pausas,
      // Compras (planilha de notas): no MySQL se conectado; senão em
      // dados/notas_fiscais.csv, para não sumirem ao fechar.
      compras: escolherRepositorioDeCompras(inicio.conexao),
      // Despesas e cheques: no MySQL se conectado; senão em dados/despesas/.
      despesas: escolherRepositorioDeDespesas(inicio.conexao),
      folha: folha.repositorio,
      avisoFolha: folha.aviso,
    ).executar();
  } on PersistenciaException catch (erro) {
    stderr.writeln('\nFALHOU: ${erro.mensagem}');
    stderr.writeln('Causa técnica: ${erro.causa}');
    stderr.writeln(_dicaDeConexao);
    exitCode = 1;
  } on SystemAgroException catch (erro) {
    stderr.writeln('\nFALHOU: $erro');
    stderr.writeln(_dicaDeConexao);
    exitCode = 1;
  } finally {
    await servidorWeb?.fechar();
    await inicio?.conexao?.fechar();
    await folha?.conexao?.fechar();
  }
}

String? _chaveCampoDoAmbiente() {
  final env = Platform.environment['CAMPO_CHAVE_SESSAO'];
  if (env != null && env.length >= 16) {
    return env;
  }
  final arquivo = File('.env');
  if (arquivo.existsSync()) {
    final chave = lerArquivoEnv(
      arquivo.readAsStringSync(),
    )['CAMPO_CHAVE_SESSAO'];
    if (chave != null && chave.length >= 16) {
      return chave;
    }
  }
  return null;
}

const _argumentosConhecidos = {
  '--mysql',
  '--exigir-mysql',
  '--web',
  '--sem-pausa',
  '--ajuda',
  '-h',
};

const _dicaDeConexao =
    'Confira o arquivo .env (baseado no .env.example) ou as variáveis '
    'DB_HOST, DB_PORT, DB_NAME, DB_USER e DB_PASSWORD, o arquivo '
    'global-bundle.pem na raiz do projeto e se o seu IP está liberado no '
    'banco (README, "Rodando no MySQL").';

const _ajuda = '''
Menu do Caderno de Campo.

Uso:
  dart run bin/caderno.dart                dados em memória (somem ao sair);
                                           as compras/notas ficam em
                                           dados/notas_fiscais.csv e as
                                           despesas em dados/despesas/
  dart run bin/caderno.dart --mysql        tenta MySQL da AWS (abre local se offline)
  dart run bin/caderno.dart --web          abre o Painel Web Rural no navegador
  dart run bin/caderno.dart --mysql --exigir-mysql   falha se AWS estiver offline
  dart run bin/caderno.dart --ajuda        mostra esta mensagem

Opção extra:
  --sem-pausa   não espera o Enter depois de cada opção do menu

No menu, digite o número da opção e Enter. Em qualquer pergunta, Enter sem
escrever nada cancela ou pula o campo opcional. Depois de cada opção o
programa espera um Enter, para dar tempo de ler o resultado (só quando o
teclado está ligado; com as respostas vindas de um arquivo não espera).''';
