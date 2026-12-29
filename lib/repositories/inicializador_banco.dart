import 'dart:async';
import 'dart:io';

import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:mysql_client_plus/exception.dart';

/// Situação da conexão com o banco escolhida ao abrir o aplicativo.
enum ModoConexaoBanco {
  /// Usuário iniciou sem `--mysql`: uso local em memória.
  memoriaLocal,

  /// Conectado ao banco MySQL (AWS RDS).
  mysqlConectado,

  /// Usuário pediu `--mysql`, mas o banco AWS está offline/incompleto; o app
  /// abriu em modo local temporário com aviso claro.
  mysqlOfflineFallback,
}

/// Resultado da inicialização da camada de persistência.
class ResultadoInicializacaoBanco {
  final Repositorios repositorios;
  final ModoConexaoBanco modo;
  final String mensagemStatus;
  final String? instrucaoReconexao;
  final ConexaoMysql? conexao;

  const ResultadoInicializacaoBanco({
    required this.repositorios,
    required this.modo,
    required this.mensagemStatus,
    this.instrucaoReconexao,
    this.conexao,
  });

  /// `true` quando está conectado ao MySQL na AWS.
  bool get conectadoAoBanco => modo == ModoConexaoBanco.mysqlConectado;
}

/// Tipo da função que abre a conexão MySQL (injetável nos testes).
typedef AbridorConexaoMysql = Future<ConexaoMysql> Function(
  ConfiguracaoBanco config,
);

/// Inicializa os repositórios do app de forma resiliente.
///
/// Quando [tentarMysql] é `false`, abre direto em memória. Quando é `true`,
/// lê a configuração externa (`.env` e variáveis de ambiente) e tenta abrir a
/// conexão com a AWS. Se falhar e [exigirMysql] for `false`, **não fecha o
/// aplicativo**: devolve repositórios em memória com [ModoConexaoBanco.mysqlOfflineFallback]
/// e uma mensagem clara explicando que o banco está offline.
Future<ResultadoInicializacaoBanco> inicializarRepositorios({
  required bool tentarMysql,
  bool exigirMysql = false,
  Map<String, String>? ambiente,
  String? caminhoArquivoEnv,
  AbridorConexaoMysql? abridorConexao,
}) async {
  // Exigir o MySQL já é pedir o MySQL: `--exigir-mysql` sozinho nunca abre
  // em memória (antes abria e os dados sumiam ao fechar).
  if (!tentarMysql && !exigirMysql) {
    return ResultadoInicializacaoBanco(
      repositorios: Repositorios.memoria(),
      modo: ModoConexaoBanco.memoriaLocal,
      mensagemStatus: 'Modo local em memória (os dados somem ao sair).',
    );
  }

  final abrir = abridorConexao ?? ConexaoMysql.abrir;
  try {
    final config = ConfiguracaoBanco.carregar(
      ambiente: ambiente,
      caminhoArquivo: caminhoArquivoEnv,
    );
    final conexao = await abrir(config);
    return ResultadoInicializacaoBanco(
      repositorios: Repositorios.mysql(conexao),
      modo: ModoConexaoBanco.mysqlConectado,
      mensagemStatus:
          'Conectado ao banco MySQL na AWS (${config.host}/${config.nomeBanco}).',
      conexao: conexao,
    );
  } catch (erro) {
    if (exigirMysql) {
      rethrow;
    }
    final diagnostico = diagnosticarErroBanco(erro);
    return ResultadoInicializacaoBanco(
      repositorios: Repositorios.memoria(avisoOffline: diagnostico),
      modo: ModoConexaoBanco.mysqlOfflineFallback,
      mensagemStatus: diagnostico,
      instrucaoReconexao:
          'Quando o banco da AWS voltar ao ar, configure o arquivo .env '
          '(baseado no .env.example) com global-bundle.pem na raiz e rode '
          'com --mysql.',
    );
  }
}

/// Diz se o erro é de conexão com o banco (desligado, rede, tempo
/// esgotado): tentar de novo depois resolve. Dado recusado pelo banco (texto
/// grande demais, chave repetida) não é: tentar de novo dá o mesmo erro.
bool falhaDeConexaoComBanco(Object erro) {
  final causa = erro is PersistenciaException ? (erro.causa ?? erro) : erro;
  if (causa is SocketException ||
      causa is TimeoutException ||
      causa is HandshakeException) {
    return true;
  }
  if (causa is MySQLServerException &&
      const {2006, 2013, 2055}.contains(causa.errorCode)) {
    return true;
  }
  if (erro is PersistenciaException && erro.operacao.contains('conectar')) {
    return true;
  }
  final texto = causa.toString().toLowerCase();
  if (RegExp(r'(?:(?:error|errno|code)[\s:#=]*|\[)(?:2006|2013|2055)(?:\b|\])')
      .hasMatch(texto)) {
    return true;
  }
  return const [
    'socket',
    'connection',
    'timed out',
    'timeout',
    'tempo limite',
    'tempo esgotado',
    'broken pipe',
    'not connected',
    'gone away',
    'closed',
  ].any(texto.contains);
}

/// O que a tela diz quando o banco não responde. Não promete que nada foi
/// gravado: a conexão pode cair depois de o banco guardar e antes de ele
/// responder.
const semConexaoComOBanco =
    'O sistema ficou sem conexão com o banco. Espere um minuto e, antes de '
    'salvar de novo, veja se já ficou guardado.';

/// A frase de um [erro] para quem usa o site. O texto de
/// [PersistenciaException] ("Erro de persistência: salvar talhão") serve para
/// o terminal, e o detalhe dele já está em `logs/erros.log`.
String fraseNaTela(SystemAgroException erro) => switch (erro) {
  PersistenciaException() when falhaDeConexaoComBanco(erro) =>
    semConexaoComOBanco,
  PersistenciaException() =>
    'Não deu certo agora. O problema ficou anotado; tente de novo.',
  _ => erro.mensagem,
};

/// Traduz falhas técnicas de configuração ou conexão AWS em mensagem clara em
/// português para o usuário rural e para a equipe.
String diagnosticarErroBanco(Object erro) {
  if (erro is DadoInvalidoException) {
    if (erro.campo.startsWith('DB_')) {
      return 'Banco da AWS ainda não configurado (${erro.campo}: ${erro.motivo}). '
          'Copie .env.example para .env e preencha os dados da AWS.';
    }
    return 'Configuração do banco inválida: ${erro.mensagem}.';
  }

  final causa = erro is PersistenciaException ? (erro.causa ?? erro) : erro;
  final texto = causa.toString().toLowerCase();

  if (texto.contains('certificado') ||
      texto.contains('global-bundle.pem') ||
      (texto.contains('no such file') && texto.contains('.pem'))) {
    return 'Certificado TLS da AWS (global-bundle.pem) não encontrado na '
        'raiz do projeto. Baixe o arquivo antes de conectar na AWS.';
  }

  if (causa is TimeoutException ||
      causa is SocketException ||
      texto.contains('timeout') ||
      texto.contains('timed out') ||
      texto.contains('connection refused') ||
      texto.contains('failed host lookup') ||
      texto.contains('network is unreachable') ||
      texto.contains('socket')) {
    return 'Banco de dados na AWS está offline/desconectado no momento '
        '(servidor inacessível ou IP não liberado). O app abriu em modo '
        'local temporário.';
  }

  if (texto.contains('access denied') || texto.contains('1045')) {
    return 'Usuário ou senha do banco recusados pela AWS. Confira DB_USER e '
        'DB_PASSWORD no seu arquivo .env.';
  }

  if (texto.contains('unknown database') || texto.contains('1049')) {
    return 'O banco informado em DB_NAME não foi encontrado no servidor MySQL.';
  }

  return 'Não foi possível conectar ao banco da AWS no momento. '
      'O app abriu em modo local temporário.';
}
