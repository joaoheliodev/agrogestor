import 'dart:io';

import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';

/// Dados de conexão com o MySQL, lidos de variáveis de ambiente ou de um arquivo
/// de configuração externo fora do Git (como `.env`).
///
/// As variáveis estão listadas no `.env.example` e explicadas em
/// `banco/RESERVADO_PARA_SQL.md`: `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER` e
/// `DB_PASSWORD`, além das opcionais `DB_SSL_CA`, `DB_SSL_ENABLED` e
/// `DB_TIMEOUT_SECONDS`. Nenhum valor fica escrito no código, e a senha nunca
/// aparece em mensagem de erro nem em [toString].
class ConfiguracaoBanco {
  /// Endereço do servidor MySQL (variável `DB_HOST`).
  final String host;

  /// Porta do servidor (variável `DB_PORT`).
  final int porta;

  /// Nome do schema (variável `DB_NAME`).
  final String nomeBanco;

  /// Usuário da aplicação, nunca o root (variável `DB_USER`).
  final String usuario;

  /// Senha do usuário (variável `DB_PASSWORD`). Nunca é impressa.
  final String senha;

  /// Caminho do certificado de autoridade certificadora TLS (`DB_SSL_CA`).
  final String certificadoTls;

  /// Se a conexão deve exigir TLS (`DB_SSL_ENABLED`, padrão `true`).
  final bool usarTls;

  /// Tempo máximo de espera ao abrir ou testar conexão (`DB_TIMEOUT_SECONDS`).
  final Duration timeoutConexao;

  /// Descrição legível de onde a configuração foi carregada (sem segredos).
  final String origemConfiguracao;

  /// Cria a configuração com os dados já conferidos.
  const ConfiguracaoBanco({
    required this.host,
    required this.porta,
    required this.nomeBanco,
    required this.usuario,
    required this.senha,
    this.certificadoTls = 'global-bundle.pem',
    this.usarTls = true,
    this.timeoutConexao = const Duration(seconds: 8),
    this.origemConfiguracao = 'variáveis de ambiente',
  });

  /// Lê a configuração das variáveis de ambiente.
  ///
  /// Sem argumento, usa as variáveis do sistema. Nos testes, passe um mapa em
  /// [ambiente].
  ///
  /// Lança [DadoInvalidoException] se alguma variável não estiver definida (ou
  /// estiver vazia) ou se a porta não for um número de 1 a 65535.
  factory ConfiguracaoBanco.doAmbiente([Map<String, String>? ambiente]) {
    final variaveis = ambiente ?? Platform.environment;
    return _montarDeMapa(variaveis, origem: 'variáveis de ambiente');
  }

  /// Lê a configuração combinando um arquivo externo fora do Git com as
  /// variáveis de ambiente do sistema.
  ///
  /// Ordem de busca do arquivo quando o parâmetro [caminhoArquivo] não é
  /// passado: variável `DB_CONFIG_FILE`, depois `.env.local`, depois `.env`.
  /// Variáveis já exportadas no ambiente do sistema têm prioridade sobre o
  /// arquivo.
  ///
  /// Lança [DadoInvalidoException] se alguma variável obrigatória faltar, se
  /// a porta for inválida ou se um arquivo explicitamente informado em
  /// [caminhoArquivo] ou `DB_CONFIG_FILE` não existir.
  factory ConfiguracaoBanco.carregar({
    Map<String, String>? ambiente,
    String? caminhoArquivo,
  }) {
    final baseAmbiente = ambiente ?? Platform.environment;
    final caminhoExplicito =
        caminhoArquivo ?? _textoOuNulo(baseAmbiente['DB_CONFIG_FILE']);

    final variaveis = <String, String>{};
    var origem = 'variáveis de ambiente';

    File? arquivoSelecionado;
    if (caminhoExplicito != null) {
      final arquivo = File(caminhoExplicito);
      if (!arquivo.existsSync()) {
        throw DadoInvalidoException(
          'DB_CONFIG_FILE',
          'arquivo de configuração não encontrado: $caminhoExplicito',
        );
      }
      arquivoSelecionado = arquivo;
    } else {
      for (final candidato in const ['.env.local', '.env']) {
        final arquivo = File(candidato);
        if (arquivo.existsSync()) {
          arquivoSelecionado = arquivo;
          break;
        }
      }
    }

    if (arquivoSelecionado != null) {
      variaveis.addAll(lerArquivoEnv(arquivoSelecionado.readAsStringSync()));
      origem = 'arquivo ${arquivoSelecionado.path} + ambiente';
    }

    for (final entrada in baseAmbiente.entries) {
      if (entrada.value.trim().isNotEmpty ||
          !variaveis.containsKey(entrada.key)) {
        variaveis[entrada.key] = entrada.value;
      }
    }

    return _montarDeMapa(variaveis, origem: origem);
  }

  static ConfiguracaoBanco _montarDeMapa(
    Map<String, String> variaveis, {
    required String origem,
  }) {
    final porta = int.tryParse(_ler(variaveis, 'DB_PORT').trim());
    if (porta == null || porta < 1 || porta > 65535) {
      throw DadoInvalidoException('DB_PORT', 'use um número de 1 a 65535');
    }

    final certificado =
        _textoOuNulo(variaveis['DB_SSL_CA']) ?? 'global-bundle.pem';
    final usarTls = _lerBooleanoOpcional(
      variaveis['DB_SSL_ENABLED'],
      campo: 'DB_SSL_ENABLED',
      padrao: true,
    );
    final timeoutSegundos = _lerInteiroPositivoOpcional(
      variaveis['DB_TIMEOUT_SECONDS'],
      campo: 'DB_TIMEOUT_SECONDS',
      padrao: 8,
    );

    return ConfiguracaoBanco(
      host: _ler(variaveis, 'DB_HOST').trim(),
      porta: porta,
      nomeBanco: _ler(variaveis, 'DB_NAME').trim(),
      usuario: _ler(variaveis, 'DB_USER').trim(),
      senha: _ler(variaveis, 'DB_PASSWORD'),
      certificadoTls: certificado,
      usarTls: usarTls,
      timeoutConexao: Duration(seconds: timeoutSegundos),
      origemConfiguracao: origem,
    );
  }

  static String _ler(Map<String, String> variaveis, String nome) {
    final valor = variaveis[nome] ?? '';
    if (valor.trim().isEmpty) {
      throw DadoInvalidoException(nome, 'variável de ambiente não definida');
    }
    return valor;
  }

  static String? _textoOuNulo(String? valor) {
    final limpo = valor?.trim();
    return limpo == null || limpo.isEmpty ? null : limpo;
  }

  static bool _lerBooleanoOpcional(
    String? valor, {
    required String campo,
    required bool padrao,
  }) {
    final limpo = _textoOuNulo(valor)?.toLowerCase();
    if (limpo == null) {
      return padrao;
    }
    switch (limpo) {
      case 'true':
      case '1':
      case 'sim':
      case 's':
        return true;
      case 'false':
      case '0':
      case 'nao':
      case 'não':
      case 'n':
        return false;
      default:
        throw DadoInvalidoException(campo, 'use true ou false');
    }
  }

  static int _lerInteiroPositivoOpcional(
    String? valor, {
    required String campo,
    required int padrao,
  }) {
    final limpo = _textoOuNulo(valor);
    if (limpo == null) {
      return padrao;
    }
    final numero = int.tryParse(limpo);
    if (numero == null || numero <= 0 || numero > 120) {
      throw DadoInvalidoException(campo, 'use um número inteiro de 1 a 120');
    }
    return numero;
  }

  @override
  String toString() {
    return 'ConfiguracaoBanco($usuario@$host:$porta/$nomeBanco, '
        'tls: $usarTls, senha: ***)';
  }
}

/// Faz o parser de um arquivo `.env` simples (`CHAVE=VALOR`).
///
/// Ignora linhas vazias e comentários começando com `#`, aceita prefixo
/// `export ` e remove aspas simples ou duplas externas quando presentes.
Map<String, String> lerArquivoEnv(String conteudo) {
  final mapa = <String, String>{};
  for (final linhaBruta in conteudo.split(RegExp(r'\r?\n'))) {
    final linha = linhaBruta.trim();
    if (linha.isEmpty || linha.startsWith('#')) {
      continue;
    }
    final semExport = linha.startsWith('export ')
        ? linha.substring('export '.length).trimLeft()
        : linha;
    final separador = semExport.indexOf('=');
    if (separador <= 0) {
      continue;
    }
    final chave = semExport.substring(0, separador).trim();
    if (chave.isEmpty) {
      continue;
    }
    var valor = semExport.substring(separador + 1).trim();
    if (valor.length >= 2) {
      final primeiro = valor[0];
      final ultimo = valor[valor.length - 1];
      if ((primeiro == '"' && ultimo == '"') ||
          (primeiro == "'" && ultimo == "'")) {
        valor = valor.substring(1, valor.length - 1);
      }
    }
    mapa[chave] = valor;
  }
  return mapa;
}

/// A chave que assina as sessões de quem entra com senha ou PIN
/// (`CAMPO_CHAVE_SESSAO`), da máquina ou do `.env` da pasta atual. `null`
/// quando falta ou tem menos de 16 letras.
String? chaveDaSessaoDoAmbiente() {
  final arquivo = File('.env');
  return [
    Platform.environment['CAMPO_CHAVE_SESSAO'],
    if (arquivo.existsSync())
      lerArquivoEnv(arquivo.readAsStringSync())['CAMPO_CHAVE_SESSAO'],
  ].nonNulls.where((chave) => chave.length >= 16).firstOrNull;
}
