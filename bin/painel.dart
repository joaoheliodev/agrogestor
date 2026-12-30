import 'dart:async';
import 'dart:io';

import 'package:caderno_fazenda/ajuda/agente_deepseek.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/config/variaveis_ambiente.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/folha_repository_mysql.dart';
import 'package:caderno_fazenda/notas/compras_repository.dart';
import 'package:caderno_fazenda/notas/compras_repository_mysql.dart';
import 'package:caderno_fazenda/painel_web/app_instalavel.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/util/encerramento.dart';

/// Abre o Painel Web Rural no navegador local com interface simples, botões
/// grandes, fluxo em 3 passos, aprovações do campo (`/campo/`), consultas e
/// compras/notas fiscais em `/compras/`.
///
/// Uso:
///   dart run bin/painel.dart             (dados em memória)
///   dart run bin/painel.dart --exemplo   (já inicia com dados e usuários de teste)
///   dart run bin/painel.dart --mysql     (tenta MySQL AWS; abre local se offline)
///   dart run bin/painel.dart --porta=8080
///   painel --dominio=fazenda.duckdns.org   (online, atrás do Caddy; veja
///                                          docs/deploy/LEIA-ME.md)
Future<void> main(List<String> argumentos) async {
  var porta = 8080;
  var arquivoCompras = arquivoPadraoDeCompras;
  String? dominio;
  for (final arg in argumentos) {
    if (arg.startsWith('--dominio=')) {
      dominio = arg.substring('--dominio='.length).trim();
      continue;
    }
    if (arg.startsWith('--arquivo=')) {
      arquivoCompras = arg.substring('--arquivo='.length);
      continue;
    }
    if (arg == '--ajuda' || arg == '-h') {
      stdout.writeln(_ajuda);
      return;
    }
    if (arg.startsWith('--porta=')) {
      final lida = int.tryParse(arg.substring('--porta='.length));
      if (lida == null || lida < 1 || lida > 65535) {
        stderr.writeln('Porta inválida: $arg (use um número de 1 a 65535).');
        exitCode = 64;
        return;
      }
      porta = lida;
    } else if (arg != '--mysql' &&
        arg != '--exigir-mysql' &&
        arg != '--exemplo') {
      stderr.writeln('Argumento desconhecido: $arg\n');
      stderr.writeln(_ajuda);
      exitCode = 64;
      return;
    }
  }

  final ambiente = _valoresDoAmbiente();
  final dominios = separarDominios(
    dominio ?? lerVariavelSystemAgro(ambiente, 'DOMINIO'),
  );
  if (dominio != null && dominios.isEmpty) {
    stderr.writeln('Não dá para abrir online: --dominio= está vazio.');
    exitCode = 64;
    return;
  }
  final online = dominios.isNotEmpty;
  final chaveSessao = _chaveCampoDoAmbiente();
  if (online) {
    final problema = _problemaParaFicarOnline(
      dominios,
      exemplo: argumentos.contains('--exemplo'),
      chaveSessao: chaveSessao,
    );
    if (problema != null) {
      stderr.writeln('Não dá para abrir online: $problema');
      exitCode = 64;
      return;
    }
  }
  final apk = ConfiguracaoApk.deValores(ambiente);
  if (apk == null &&
      ((ambiente['APK_PACOTE'] ?? '').isNotEmpty ||
          (ambiente['APK_SHA256'] ?? '').isNotEmpty)) {
    stderr.writeln(
      'Aviso: APK_PACOTE ou APK_SHA256 com formato errado no .env; o APK vai '
      'abrir com a barra do navegador até corrigir.',
    );
  }

  // Online, sempre no MySQL de verdade: nada de cair para a memória e perder
  // o que as pessoas anotarem.
  final tentarMysql = argumentos.contains('--mysql') || online;
  final exigirMysql = argumentos.contains('--exigir-mysql') || online;
  ResultadoInicializacaoBanco? inicio;
  ServidorPainel? servidor;
  InicioFolha? folha;

  try {
    if (tentarMysql) {
      stdout.writeln('Verificando conexão com o MySQL na AWS...');
    }
    inicio = await inicializarRepositorios(
      tentarMysql: tentarMysql,
      exigirMysql: exigirMysql,
    );
    stdout.writeln(inicio.mensagemStatus);

    final compras = escolherRepositorioDeCompras(
      inicio.conexao,
      arquivo: arquivoCompras,
    );
    final CampoRepository campo = inicio.conexao == null
        ? CampoRepositoryMemoria()
        : CampoRepositoryMysql(inicio.conexao!);

    // A folha (salários) só abre online, só no banco próprio dela e só para
    // o dono (SYSTEMAGRO_DONO). Nunca num arquivo do servidor.
    final dono = lerVariavelSystemAgro(ambiente, 'DONO');
    String? motivoFolha;
    if (online) {
      folha = await abrirRepositorioDaFolha(tentarMysql: true);
      if (folha.conexao == null) {
        final temUsuario =
            (ambiente['DB_FOLHA_USER'] ?? '').trim().isNotEmpty &&
            (ambiente['DB_FOLHA_PASSWORD'] ?? '').isNotEmpty;
        motivoFolha = temUsuario
            ? 'Não conectei no banco da folha. Confira DB_FOLHA_USER, '
                  'DB_FOLHA_PASSWORD e o banco fazenda_folha (detalhe no log '
                  'do serviço).'
            : 'Falta o banco da folha: rode banco/folha.sql e preencha '
                  'DB_FOLHA_USER e DB_FOLHA_PASSWORD no .env do servidor.';
        stdout.writeln('Folha de pagamento desligada: ${folha.aviso}');
      }
      if (dono == null || dono.isEmpty) {
        stdout.writeln(
          'Aviso: sem SYSTEMAGRO_DONO no .env, ninguém cria administradores '
          'pelo site e a folha fica fechada.',
        );
      }
    }
    servidor = ServidorPainel(
      inicio,
      compras: compras,
      campo: campo,
      chaveSessaoCampo: chaveSessao,
      agenteAjuda: AgenteAjuda.doAmbiente(),
      dominios: dominios.toSet(),
      apk: apk,
      dono: dono,
      folha: folha?.conexao == null ? null : folha!.repositorio,
      motivoFolhaDesligada: motivoFolha,
      // A cópia de segurança lê o banco inteiro: conexão só dela, com prazo
      // maior, para não segurar quem está usando o painel.
      abrirConexaoDaCopia: inicio.conexao == null
          ? null
          : () => ConexaoMysql.abrir(
              ConfiguracaoBanco.carregar(),
              tempoLimiteConsulta: const Duration(minutes: 5),
            ),
    );

    if (argumentos.contains('--exemplo')) {
      await garantirDadosExemplo(inicio.repositorios);
    }
    // Usuários de teste do celular só no modo em memória: no MySQL de
    // verdade um PIN conhecido seria uma porta aberta.
    if (argumentos.contains('--exemplo') && inicio.conexao == null) {
      final existentes = await campo.listarUsuarios();
      if (!existentes.any(
        (u) => u.papel == PapelUsuario.trabalhador && u.ativo,
      )) {
        await servidor.autenticacaoCampo.criarUsuario(
          nome: 'Trabalhador de teste',
          papel: PapelUsuario.trabalhador,
          segredo: '123456',
        );
      }
      if (!existentes.any((u) => u.administrador && u.ativo)) {
        await servidor.autenticacaoCampo.criarUsuario(
          nome: 'Administrador de teste',
          papel: PapelUsuario.administrador,
          segredo: 'admin1234',
        );
      }
    }

    await servidor.iniciar(porta: porta);
    if (online) {
      stdout.writeln('\nSystemAgro online em: https://${dominios.first}/');
      if (dominios.length > 1) {
        stdout.writeln(
          '  (também abre em: ${dominios.skip(1).map((d) => 'https://$d/').join(', ')})',
        );
      }
      stdout.writeln(
        '  (escutando em ${servidor.url}, atrás do Caddy; '
        'administradores: dart run bin/campo.dart --mysql --usuarios)',
      );
      if (apk != null) {
        stdout.writeln('  (APK ligado: ${apk.pacote})');
      }
      await esperarPedidoDeEncerrar();
      return;
    }
    stdout.writeln('\nPainel Web Rural pronto em: ${servidor.url}');
    stdout.writeln(
      'Aprovações do campo:        ${servidor.url}?aba=aprovacoes',
    );
    stdout.writeln('Compras e notas fiscais em: ${servidor.url}compras/');
    stdout.writeln('Tela do trabalhador (cel.): ${servidor.url}campo/');
    stdout.writeln('  (dados das compras: ${compras.origem})');
    stdout.writeln('  (dados do campo:    ${campo.origem})');
    if (inicio.conectadoAoBanco) {
      try {
        final comSenha = await servidor.pedeSenha();
        stdout.writeln(
          comSenha
              ? '  (senha no painel:   ligada — há administrador cadastrado)'
              : '  (senha no painel:   desligada — sem administrador ativo ainda)',
        );
      } catch (_) {
        stdout.writeln(
          '  (senha no painel:   ativa assim que o banco responder)',
        );
      }
    } else {
      stdout.writeln('  (senha no painel:   desligada — modo sem banco)');
    }
    stdout.writeln('Abra esse endereço no navegador.');
    stdout.writeln('Pressione Ctrl+C para encerrar.\n');

    await esperarPedidoDeEncerrar();
  } on PersistenciaException catch (erro) {
    stderr.writeln('\nFALHOU: ${diagnosticarErroBanco(erro)}');
    stderr.writeln('Causa técnica: ${erro.causa}');
    exitCode = 1;
  } on SystemAgroException catch (erro) {
    stderr.writeln('\nFALHOU: ${diagnosticarErroBanco(erro)}');
    exitCode = 1;
  } finally {
    await servidor?.fechar();
    await folha?.conexao?.fechar();
    await inicio?.conexao?.fechar();
  }
}

/// Valores do `.env` da pasta atual, com as variáveis de ambiente por cima.
Map<String, String> _valoresDoAmbiente() {
  final arquivo = File('.env');
  return {
    if (arquivo.existsSync()) ...lerArquivoEnv(arquivo.readAsStringSync()),
    ...Platform.environment,
  };
}

/// Por que o painel não pode abrir online, ou `null` se pode.
String? _problemaParaFicarOnline(
  List<String> dominios, {
  required bool exemplo,
  required String? chaveSessao,
}) {
  for (final dominio in dominios) {
    if (!RegExp(
      r'^(?=.{1,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$',
    ).hasMatch(dominio)) {
      return 'o domínio "$dominio" não parece um endereço de site '
          '(ex.: fazenda.duckdns.org, sem https:// e sem barra; vários '
          'separados por vírgula).';
    }
  }
  if (exemplo) {
    return '--exemplo cria usuários de teste com senha conhecida e não pode '
        'ser usado na internet.';
  }
  if (chaveSessao == null) {
    return 'falta CAMPO_CHAVE_SESSAO no .env (pelo menos 16 letras). Sem ela, '
        'todo mundo teria que entrar de novo a cada reinício do servidor.';
  }
  return null;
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

const _ajuda = '''
Painel Web Rural do Caderno de Campo.

Uso:
  dart run bin/painel.dart              abre o painel em memória (porta 8080)
  dart run bin/painel.dart --exemplo    carrega dados e usuários de teste
  dart run bin/painel.dart --mysql      tenta conectar na AWS (abre local se offline)
  dart run bin/painel.dart --porta=9000 escolhe outra porta
  dart run bin/painel.dart --arquivo=x.csv  outro arquivo de compras
                                        (padrão: dados/notas_fiscais.csv)
  painel --dominio=fazenda.duckdns.org  online, atrás do Caddy: pede senha
                                        de administrador, só MySQL
                                        (ou SYSTEMAGRO_DOMINIO no .env; vários
                                        endereços separados por vírgula, o
                                        primeiro é o principal)
  dart run bin/painel.dart --ajuda      mostra esta mensagem''';
