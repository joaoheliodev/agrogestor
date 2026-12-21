import 'dart:io';

import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

/// Executa um arquivo `.sql` no MySQL da AWS, comando por comando.
///
/// Serve para o que o Workbench não roda bem, como os triggers (que usam
/// `DELIMITER`). Entende `DELIMITER`, comentários (`--`, `#` e `/* */`) e
/// textos entre aspas, então roda o arquivo do jeito que ele está.
///
/// Criar triggers e tabelas exige mais permissões do que o usuário do
/// aplicativo tem. Por isso o script conecta como administrador (`admin`, ou o
/// que estiver em `DB_ADMIN_USER`) e pede a senha no terminal, sem mostrá-la.
/// A senha não é gravada em lugar nenhum. Host, porta e nome do banco vêm das
/// mesmas variáveis `DB_*` do `.env`.
///
/// Uso, na raiz do projeto e com as variáveis do `.env` exportadas:
///
/// ```
/// dart run tool/aplicar_sql.dart triggers.local.sql
/// ```
///
/// O arquivo roda até o primeiro erro e para. Comandos `DROP DATABASE` e
/// `DROP SCHEMA` são recusados, a menos que se passe `--permitir-drop-database`.
///
/// Senha de usuário novo (como em `banco/roles.sql`) vai no arquivo como um
/// marcador, por exemplo `'<SENHA_DO_SYSTEMAGRO_APP>'`. O script pede essa
/// senha no terminal, duas vezes e sem mostrar, e troca o marcador só na hora
/// de mandar o comando ao banco. Assim a senha não fica em arquivo nenhum.
///
/// Nomes de banco vão como `<NOME_DO_BANCO>` (`DB_NAME`) e
/// `<NOME_DO_BANCO_DA_FOLHA>` (`DB_FOLHA_NAME`, ou `fazenda_folha` se faltar).
/// Só letras, números e `_` (até 64 caracteres) são aceitos.
Future<void> main(List<String> argumentos) async {
  final permitirDrop = argumentos.contains('--permitir-drop-database');
  final caminhos = argumentos.where((a) => !a.startsWith('--')).toList();
  if (caminhos.length != 1) {
    stderr.writeln(
      'Uso: dart run tool/aplicar_sql.dart <arquivo.sql> '
      '[--permitir-drop-database]',
    );
    exitCode = 64;
    return;
  }
  final arquivo = File(caminhos.single);
  if (!arquivo.existsSync()) {
    stderr.writeln('Arquivo não encontrado: ${arquivo.path}');
    exitCode = 66;
    return;
  }

  final comandos = _dividirSql(arquivo.readAsStringSync());
  if (comandos.isEmpty) {
    stderr.writeln('O arquivo não tem nenhum comando SQL.');
    exitCode = 65;
    return;
  }
  if (!permitirDrop && comandos.any(_dropBanco.hasMatch)) {
    stderr.writeln(
      'Recusado: o arquivo tem DROP DATABASE ou DROP SCHEMA, que apagaria o '
      'banco inteiro. Nada foi executado.\n'
      'Se é isso mesmo que você quer, rode de novo com '
      '--permitir-drop-database.',
    );
    exitCode = 1;
    return;
  }

  ConexaoMysql? banco;
  try {
    // Aqui quem entra é o administrador: DB_USER e DB_PASSWORD (o usuário do
    // programa) não são usados, e num banco novo esse usuário nem existe
    // ainda. Por isso podem faltar no .env.
    final base = ConfiguracaoBanco.carregar(
      ambiente: {
        'DB_USER': 'nao-usado',
        'DB_PASSWORD': 'nao-usado',
        ...Platform.environment,
      },
    );
    final marcadoresBanco = marcadoresDeBanco(comandos);
    final bancos = <String, String>{};
    for (final marcador in marcadoresBanco) {
      final nome = marcador == '<NOME_DO_BANCO_DA_FOLHA>'
          ? nomeBancoDaFolha()
          : base.nomeBanco;
      final problema = problemaNoNomeDoBanco(nome);
      if (problema != null) {
        stderr.writeln(
          'Recusado ($marcador = "$nome"): $problema Nada foi executado.',
        );
        exitCode = 1;
        return;
      }
      bancos[marcador] = nome;
      stdout.writeln('Usando banco $nome para $marcador.');
    }
    final comandosComBanco = [
      for (final comando in comandos) trocarMarcadoresDeBanco(comando, bancos),
    ];

    final usuario = usuarioAdministrador();
    final senha = _lerEscondido(
      'Senha do usuário $usuario (não aparece ao digitar): ',
    );
    if (senha.isEmpty) {
      stderr.writeln('Senha vazia. Nada foi executado.');
      exitCode = 1;
      return;
    }

    final senhasNovas = <String, String>{};
    for (final marcador in marcadoresDeSenha(comandosComBanco)) {
      stdout.writeln(
        'O arquivo cria um usuário com a senha $marcador. Escolha essa senha '
        '(pelo menos 12 caracteres, sem espaço, aspas nem barra invertida).',
      );
      final nova = _lerEscondido('Senha nova (não aparece ao digitar): ');
      final problema = problemaNaSenhaNova(nova);
      if (problema != null) {
        stderr.writeln('$problema Nada foi executado.');
        exitCode = 1;
        return;
      }
      if (_lerEscondido('Repita a mesma senha: ') != nova) {
        stderr.writeln('As duas senhas não são iguais. Nada foi executado.');
        exitCode = 1;
        return;
      }
      senhasNovas[marcador] = nova;
    }
    final paraExecutar = [
      for (final comando in comandosComBanco)
        trocarMarcadores(comando, senhasNovas),
    ];
    if (paraExecutar.any(_senhaDeModelo.hasMatch)) {
      stderr.writeln(
        'Recusado: o arquivo ainda tem uma senha de modelo (IDENTIFIED BY '
        "'<...>'). Use um marcador como '<SENHA_DO_SYSTEMAGRO_APP>', que este "
        'script pede no terminal. Nada foi executado.',
      );
      exitCode = 1;
      return;
    }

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
    );
    stdout.writeln(
      'Conectado como $usuario em ${base.host}. '
      '${comandos.length} comandos para executar.\n',
    );

    for (var i = 0; i < comandosComBanco.length; i++) {
      // Na tela vai o comando com o nome do banco, nunca com a senha.
      stdout.writeln(
        '[${i + 1}/${comandosComBanco.length}] '
        '${_resumo(comandosComBanco[i])}',
      );
      final comando = paraExecutar[i];
      try {
        await banco.usar(
          'executar o comando ${i + 1}',
          (conexao) => conexao.execute(comando),
        );
      } on PersistenciaException catch (erro) {
        final causa = _semSenhas('${erro.causa}', senhasNovas);
        stderr.writeln('\nFALHOU no comando ${i + 1}: $causa');
        if (causa.contains('1419') ||
            causa.contains('log_bin_trust_function_creators')) {
          stderr.writeln(
            '\nO RDS só deixa criar trigger com backup ligado se o grupo de '
            'parâmetros do banco tiver log_bin_trust_function_creators = 1. '
            'Veja "Banco novo do zero" em docs/deploy/LEIA-ME.md.',
          );
        }
        exitCode = 1;
        return;
      }
    }

    await banco.usar('conferir os triggers', (conexao) async {
      // O arquivo pode ter trocado de banco com USE (a folha faz isso).
      final resultado = await conexao.execute(
        'SELECT DATABASE() AS banco, (SELECT COUNT(1) FROM '
        'information_schema.triggers WHERE trigger_schema = DATABASE()) '
        'AS triggers',
      );
      for (final linha in resultado.rows) {
        final banco = linha.assoc()['banco'] ?? base.nomeBanco;
        final total = linha.assoc()['triggers'];
        stdout.writeln('\nOK. Triggers no schema $banco: $total');
      }
    });
  } on PersistenciaException catch (erro) {
    final texto = '${erro.causa}';
    if (texto.contains('1045') || texto.contains('Access denied')) {
      // Aqui quem entra é o administrador, não o DB_USER do programa.
      stderr.writeln(
        '\nFALHOU: o RDS recusou o administrador "${usuarioAdministrador()}" '
        'ou a senha digitada. Confira DB_ADMIN_USER (vazio = admin) e a senha '
        'do administrador do RDS.',
      );
    } else {
      stderr.writeln('\nFALHOU: ${diagnosticarErroBanco(erro)}');
    }
    stderr.writeln('Causa técnica: ${erro.causa}');
    exitCode = 1;
  } on SystemAgroException catch (erro) {
    stderr.writeln('\nFALHOU: ${diagnosticarErroBanco(erro)}');
    exitCode = 1;
  } finally {
    await banco?.fechar();
  }
}

final _dropBanco = RegExp(r'^DROP\s+(DATABASE|SCHEMA)\b', caseSensitive: false);

/// Senha de modelo que sobrou num comando, como `IDENTIFIED BY '<senha>'`.
final _senhaDeModelo = RegExp(r"IDENTIFIED\s+BY\s+'<", caseSensitive: false);

/// Marcador de nome de banco (`<NOME_DO_BANCO>` ou `<NOME_DO_BANCO_DA_FOLHA>`).
final _marcadorDeBanco = RegExp(r'<NOME_DO_BANCO(?:_DA_FOLHA)?>');

/// Marcadores de nome de banco nos [comandos], sem repetir, na ordem.
List<String> marcadoresDeBanco(Iterable<String> comandos) {
  final vistos = <String>{};
  for (final comando in comandos) {
    for (final achado in _marcadorDeBanco.allMatches(comando)) {
      vistos.add(achado[0]!);
    }
  }
  return vistos.toList();
}

/// Por que [nome] não serve como nome de banco MySQL, ou `null` se serve.
///
/// Aceita apenas letras, números e `_` (de 1 a 64 caracteres).
String? problemaNoNomeDoBanco(String nome) {
  if (!RegExp(r'^[A-Za-z0-9_]{1,64}$').hasMatch(nome)) {
    return 'O nome do banco deve ter só letras, números e "_" (até 64 caracteres).';
  }
  return null;
}

/// Nome do banco da folha: `DB_FOLHA_NAME` do ambiente ou do `.env`;
/// sem nada, `fazenda_folha` (mesmo padrão de `FolhaRepositoryMysql`).
String nomeBancoDaFolha({Map<String, String>? ambiente}) {
  final doAmbiente = (ambiente ?? Platform.environment)['DB_FOLHA_NAME'];
  if (doAmbiente != null && doAmbiente.trim().isNotEmpty) {
    return doAmbiente.trim();
  }
  if (ambiente != null) {
    return 'fazenda_folha';
  }
  for (final nome in const ['.env.local', '.env']) {
    final arquivo = File(nome);
    if (arquivo.existsSync()) {
      final valor = lerArquivoEnv(arquivo.readAsStringSync())['DB_FOLHA_NAME'];
      if (valor != null && valor.trim().isNotEmpty) {
        return valor.trim();
      }
    }
  }
  return 'fazenda_folha';
}

/// Troca cada marcador de [bancos] no [comando] pelo nome do banco.
/// Marcador ausente em [bancos] fica como está.
String trocarMarcadoresDeBanco(String comando, Map<String, String> bancos) {
  return comando.replaceAllMapped(_marcadorDeBanco, (achado) {
    return bancos[achado[0]] ?? achado[0]!;
  });
}

/// Marcador de senha num arquivo `.sql`, como `<SENHA_DO_SYSTEMAGRO_APP>`.
final _marcadorDeSenha = RegExp(r'<SENHA_[A-Z0-9_]+>');

/// Marcadores de senha dos [comandos], cada um uma vez, na ordem em que
/// aparecem. Os comentários já saíram na divisão dos comandos, então um
/// marcador citado só em comentário não conta.
List<String> marcadoresDeSenha(Iterable<String> comandos) {
  final vistos = <String>{};
  for (final comando in comandos) {
    for (final achado in _marcadorDeSenha.allMatches(comando)) {
      vistos.add(achado[0]!);
    }
  }
  return vistos.toList();
}

/// Por que a [senha] não serve para um usuário novo, ou `null` se serve.
///
/// Espaço, aspas e barra invertida são recusados porque a mesma senha vai
/// para o `.env` do servidor, onde eles mudam o valor lido.
String? problemaNaSenhaNova(String senha) {
  if (senha.length < 12) {
    return 'A senha precisa ter pelo menos 12 caracteres.';
  }
  if (RegExp(r'''[\s'"`\\]''').hasMatch(senha)) {
    return 'A senha não pode ter espaço, aspas nem barra invertida.';
  }
  return null;
}

/// Troca cada marcador de [senhas] no [comando] pela senha, escapada para
/// ficar dentro de aspas simples do SQL. Marcador sem senha fica como está.
String trocarMarcadores(String comando, Map<String, String> senhas) {
  return comando.replaceAllMapped(_marcadorDeSenha, (achado) {
    final senha = senhas[achado[0]];
    if (senha == null) {
      return achado[0]!;
    }
    return senha.replaceAll(r'\', r'\\').replaceAll("'", "''");
  });
}

/// Tira do [texto] (uma mensagem de erro) qualquer senha de [senhas].
String _semSenhas(String texto, Map<String, String> senhas) {
  var limpo = texto;
  senhas.forEach((marcador, senha) {
    limpo = limpo.replaceAll(senha, marcador);
  });
  return limpo;
}

/// Primeira linha do [comando], cortada para caber na tela.
String _resumo(String comando) {
  final primeira = comando.split('\n').first.trim();
  return primeira.length > 70 ? '${primeira.substring(0, 67)}...' : primeira;
}

/// Lê uma linha no terminal sem mostrar o que é digitado.
String _lerEscondido(String pergunta) {
  stdout.write(pergunta);
  final temTerminal = stdin.hasTerminal;
  try {
    if (temTerminal) {
      stdin.echoMode = false;
    }
    return stdin.readLineSync() ?? '';
  } finally {
    if (temTerminal) {
      stdin.echoMode = true;
    }
    stdout.writeln();
  }
}

/// Divide o texto de um arquivo SQL em comandos.
///
/// Respeita o comando `DELIMITER` (usado nos triggers), textos entre aspas
/// simples, duplas ou crases, e remove os comentários. Comandos vazios são
/// descartados.
List<String> _dividirSql(String texto) {
  final comandos = <String>[];
  final atual = StringBuffer();
  final fimDoTexto = texto.length;
  final comandoDelimiter = RegExp(r'delimiter[ \t]', caseSensitive: false);
  var delimitador = ';';
  var i = 0;

  void fecharComando() {
    final comando = atual.toString().trim();
    if (comando.isNotEmpty) {
      comandos.add(comando);
    }
    atual.clear();
  }

  // Verdadeiro se, da última quebra de linha até a posição i, só há espaços.
  bool noInicioDaLinha(int posicao) {
    for (var k = posicao - 1; k >= 0 && texto[k] != '\n'; k--) {
      if (texto[k] != ' ' && texto[k] != '\t' && texto[k] != '\r') {
        return false;
      }
    }
    return true;
  }

  while (i < fimDoTexto) {
    final c = texto[i];

    // "DELIMITER $$": comando do cliente, não vai para o servidor.
    if ((c == 'd' || c == 'D') &&
        atual.toString().trim().isEmpty &&
        noInicioDaLinha(i) &&
        texto.startsWith(comandoDelimiter, i)) {
      var fimDaLinha = texto.indexOf('\n', i);
      if (fimDaLinha == -1) {
        fimDaLinha = fimDoTexto;
      }
      final novo = texto.substring(i + 'delimiter'.length, fimDaLinha).trim();
      if (novo.isNotEmpty) {
        delimitador = novo;
      }
      i = fimDaLinha;
      continue;
    }

    // Comentário de linha: "-- " (com espaço ou fim de linha depois) ou "#".
    final doisTracos =
        c == '-' &&
        texto.startsWith('--', i) &&
        (i + 2 >= fimDoTexto || ' \t\r\n'.contains(texto[i + 2]));
    if (c == '#' || doisTracos) {
      var fimDaLinha = texto.indexOf('\n', i);
      if (fimDaLinha == -1) {
        fimDaLinha = fimDoTexto;
      }
      i = fimDaLinha;
      continue;
    }

    // Comentário de bloco (menos os executáveis, que começam com "/*!").
    if (c == '/' && texto.startsWith('/*', i) && !texto.startsWith('/*!', i)) {
      final fim = texto.indexOf('*/', i + 2);
      i = fim == -1 ? fimDoTexto : fim + 2;
      atual.write(' ');
      continue;
    }

    // Texto entre aspas: copia inteiro, sem procurar o delimitador dentro.
    if (c == "'" || c == '"' || c == '`') {
      var j = i + 1;
      while (j < fimDoTexto) {
        final d = texto[j];
        if (d == r'\' && c != '`') {
          j += 2;
          continue;
        }
        if (d == c) {
          if (j + 1 < fimDoTexto && texto[j + 1] == c) {
            j += 2;
            continue;
          }
          break;
        }
        j++;
      }
      final fim = j < fimDoTexto ? j + 1 : fimDoTexto;
      atual.write(texto.substring(i, fim));
      i = fim;
      continue;
    }

    if (texto.startsWith(delimitador, i)) {
      fecharComando();
      i += delimitador.length;
      continue;
    }

    atual.write(c);
    i++;
  }
  fecharComando();
  return comandos;
}

/// Usuário administrador do RDS: `DB_ADMIN_USER` do ambiente ou do `.env`
/// (vazio conta como não preenchido); sem nada, `admin`.
String usuarioAdministrador({Map<String, String>? ambiente}) {
  final doAmbiente = (ambiente ?? Platform.environment)['DB_ADMIN_USER'];
  if (doAmbiente != null && doAmbiente.trim().isNotEmpty) {
    return doAmbiente.trim();
  }
  if (ambiente != null) {
    return 'admin';
  }
  for (final nome in const ['.env.local', '.env']) {
    final arquivo = File(nome);
    if (arquivo.existsSync()) {
      final valor = lerArquivoEnv(arquivo.readAsStringSync())['DB_ADMIN_USER'];
      if (valor != null && valor.trim().isNotEmpty) {
        return valor.trim();
      }
    }
  }
  return 'admin';
}
