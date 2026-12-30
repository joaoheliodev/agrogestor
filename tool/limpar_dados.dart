import 'dart:io';

import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

import 'aplicar_sql.dart' show lerEscondido, usuarioAdministrador;

/// Deixa o banco do SystemAgro limpo para começar do zero: apaga os dados
/// (áreas, talhões, insumos, aplicadores, compras, aplicações, lançamentos do
/// celular, notas, gastos com os recibos e extrato do banco) e mantém a
/// estrutura.
///
/// Fica como está: as tabelas, os gatilhos, os usuários do MySQL, as contas
/// de administrador do site, as configurações (`parametros_fazenda`), a data
/// da última cópia dos dados (`copia_dados`), as 14 operações padrão (as
/// aplicações e os serviços do café que o `banco/systemagro.sql` cria, ver
/// [operacoesPadrao]) e o banco da folha, que é outro banco e nem é aberto
/// aqui. As contas de trabalhador só saem se você responder "s" na pergunta;
/// as que ficam voltam para a equipe (`pessoa_equipe`), para continuarem
/// aparecendo no celular.
///
/// Antes de apagar, mostra quantas linhas de cada tabela vão sair e pede que
/// você digite o nome do banco. Tudo é apagado numa transação só: se der
/// qualquer erro, nada é apagado. Depois zera o histórico de alterações e a
/// numeração (o próximo talhão volta a ser o nº 1).
///
/// Conecta como administrador (`admin`, ou o que estiver em `DB_ADMIN_USER`),
/// com a senha pedida no terminal, no banco do `DB_NAME`. Uso, na raiz do
/// projeto:
///
/// ```
/// dart run tool/limpar_dados.dart
/// ```
///
/// Recusa o banco `caderno_fazenda` (o do Projeto Integrador da equipe), a
/// menos que se passe `--permitir-caderno-fazenda`.
Future<void> main(List<String> argumentos) async {
  final permitirPi = argumentos.contains('--permitir-caderno-fazenda');
  final desconhecidos = argumentos.where(
    (a) => a != '--permitir-caderno-fazenda',
  );
  if (desconhecidos.isNotEmpty) {
    stderr.writeln(
      'Uso: dart run tool/limpar_dados.dart [--permitir-caderno-fazenda]',
    );
    exitCode = 64;
    return;
  }

  ConexaoMysql? banco;
  try {
    final base = ConfiguracaoBanco.carregar(
      ambiente: {
        'DB_USER': 'nao-usado',
        'DB_PASSWORD': 'nao-usado',
        ...Platform.environment,
      },
    );
    final recusa = problemaParaLimpar(
      base.nomeBanco,
      permitirCadernoFazenda: permitirPi,
    );
    if (recusa != null) {
      stderr.writeln('Recusado: $recusa Nada foi apagado.');
      exitCode = 1;
      return;
    }

    final usuario = usuarioAdministrador();
    final senha = lerEscondido(
      'Senha do usuário $usuario (não aparece ao digitar): ',
    );
    if (senha.isEmpty) {
      stderr.writeln('Senha vazia. Nada foi apagado.');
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

    final retrato = await _retratar(banco);
    if (retrato.banco != base.nomeBanco) {
      stderr.writeln(
        'Recusado: conectei no banco "${retrato.banco}", não em '
        '"${base.nomeBanco}". Nada foi apagado.',
      );
      exitCode = 1;
      return;
    }
    stdout.writeln(textoDaPrevia(retrato, host: base.host));

    var apagarTrabalhadores = false;
    if (retrato.trabalhadores.isNotEmpty) {
      stdout.write(
        '\nApagar também as ${retrato.trabalhadores.length} contas de '
        'trabalhador? [s/N] ',
      );
      apagarTrabalhadores = respostaSim(stdin.readLineSync());
    }
    if (retrato.totalParaApagar(apagarTrabalhadores: apagarTrabalhadores) ==
        0) {
      stdout.writeln('\nO banco já está limpo. Nada a fazer.');
      return;
    }

    stdout.write(
      '\nIsso não tem volta (só pelo snapshot do RDS). Para confirmar, '
      'digite o nome do banco (${retrato.banco}): ',
    );
    if (!confirmacaoValida(stdin.readLineSync(), retrato.banco)) {
      stdout.writeln('Não confirmado. Nada foi apagado.');
      return;
    }

    try {
      await _apagarDados(
        banco,
        retrato,
        apagarTrabalhadores: apagarTrabalhadores,
      );
    } on PersistenciaException catch (erro) {
      stderr.writeln('\n${mensagemDeFalhaAoApagar('${erro.causa}', retrato)}');
      exitCode = 1;
      return;
    }
    try {
      await _arrumarDepois(banco, retrato);
    } on PersistenciaException catch (erro) {
      stderr.writeln(
        '\nFALHOU depois de apagar os dados, ao zerar o histórico ou a '
        'numeração. Os dados já saíram; rode de novo para terminar.\n'
        'Causa técnica: ${erro.causa}',
      );
      exitCode = 1;
      return;
    }

    final depois = await _retratar(banco);
    stdout.writeln(
      '\nOK. Banco ${depois.banco} limpo: '
      '${depois.totalParaApagar(apagarTrabalhadores: apagarTrabalhadores)} '
      'linhas de dados, ${depois.administradores.length} administrador(es) e '
      '${depois.trabalhadores.length} trabalhador(es). O próximo talhão '
      'cadastrado será o nº 1.',
    );
  } on PersistenciaException catch (erro) {
    final texto = '${erro.causa}';
    if (texto.contains('1045') || texto.contains('Access denied')) {
      stderr.writeln(
        '\nFALHOU: o RDS recusou o administrador "${usuarioAdministrador()}" '
        'ou a senha digitada. Nada foi apagado.',
      );
    } else {
      stderr.writeln('\nFALHOU: ${diagnosticarErroBanco(erro)}');
      stderr.writeln('Causa técnica: ${erro.causa}');
    }
    exitCode = 1;
  } on SystemAgroException catch (erro) {
    stderr.writeln('\nFALHOU: ${diagnosticarErroBanco(erro)}');
    exitCode = 1;
  } finally {
    await banco?.fechar();
  }
}

/// Uma tabela de dados que a limpeza esvazia.
class TabelaDeDados {
  final String nome;
  final String descricao;
  const TabelaDeDados(this.nome, this.descricao);
}

/// Tabelas esvaziadas, na ordem em que são apagadas: quem aponta para outra
/// tabela (chave estrangeira) sai antes dela.
const tabelasParaLimpar = <TabelaDeDados>[
  TabelaDeDados('pesagem_balanca', 'pesagens da balança'),
  TabelaDeDados('balanca_pessoa', 'quem é quem na balança'),
  TabelaDeDados('balanca_talhao', 'talhões na balança'),
  TabelaDeDados('servico_pessoa', 'pessoas e produção dos serviços'),
  TabelaDeDados('pagamento_colheita', 'acertos e adiantamentos da colheita'),
  TabelaDeDados('talhao_alqueire', 'peso e valor do alqueire dos talhões'),
  TabelaDeDados('servico_talhao', 'talhões dos serviços'),
  TabelaDeDados('servico', 'serviços aprovados'),
  TabelaDeDados('importacao_balanca', 'arquivos da balança'),
  TabelaDeDados('lancamento_campo_item', 'insumos dos lançamentos do celular'),
  TabelaDeDados(
    'lancamento_campo_pessoa',
    'pessoas e produção dos lançamentos do celular',
  ),
  TabelaDeDados(
    'lancamento_campo_trabalhador',
    'trabalhadores dos lançamentos do celular',
  ),
  TabelaDeDados(
    'lancamento_campo_aplicador',
    'aplicadores dos lançamentos do celular',
  ),
  TabelaDeDados(
    'lancamento_campo_talhao',
    'talhões dos lançamentos do celular',
  ),
  TabelaDeDados(
    'lancamento_campo_foto_conteudo',
    'conteúdo das fotos do celular',
  ),
  TabelaDeDados('lancamento_campo_foto', 'fotos das anotações do celular'),
  TabelaDeDados('lancamento_campo', 'lançamentos do celular'),
  TabelaDeDados('aplicacao_insumo', 'insumos das aplicações'),
  TabelaDeDados('aplicacao_talhao', 'talhões das aplicações'),
  TabelaDeDados('aplicacao_aplicador', 'equipamentos das aplicações'),
  TabelaDeDados('aplicacao', 'aplicações'),
  TabelaDeDados('item_compra', 'itens das compras'),
  TabelaDeDados('compra', 'compras'),
  TabelaDeDados('nota_fiscal_item', 'itens de notas fiscais'),
  TabelaDeDados('gasto_anexo_conteudo', 'fotos dos recibos'),
  TabelaDeDados('gasto_anexo', 'recibos dos gastos'),
  TabelaDeDados('conta_mes_pessoa', 'funcionários dos gastos'),
  TabelaDeDados('pagamento_despesa', 'pagamentos e cheques'),
  TabelaDeDados('conta_mes', 'gastos'),
  TabelaDeDados('conta_fixa_explicacao', 'explicações dos gastos fixos'),
  TabelaDeDados('conta_fixa_valor', 'valores dos gastos fixos'),
  TabelaDeDados('conta_despesa', 'tipos de gasto'),
  TabelaDeDados('banco_lancamento', 'saídas do extrato do banco'),
  TabelaDeDados('saldo_banco', 'saldos do banco'),
  TabelaDeDados('atestado_conteudo', 'papéis dos atestados'),
  TabelaDeDados('atestado', 'atestados'),
  TabelaDeDados('presenca', 'dias que cada um foi ou faltou'),
  TabelaDeDados('pessoa_equipe', 'pessoas da equipe'),
  TabelaDeDados('talhao', 'talhões'),
  TabelaDeDados('area', 'áreas'),
  TabelaDeDados('contagem_galpao', 'contagens do galpão'),
  TabelaDeDados('preco_insumo', 'preços dos produtos'),
  TabelaDeDados('insumo', 'insumos'),
  TabelaDeDados('aplicador', 'aplicadores'),
];

/// Uma operação que vem com o SystemAgro e que a limpeza mantém.
class OperacaoPadrao {
  final String nome;
  final String descricao;
  final String categoria;
  final bool usaInsumo;

  /// `obrigatorio`, `opcional` ou `nao`.
  final String equipamento;

  /// Medida da produção por pessoa, ou `null` quando o serviço não conta.
  final String? unidadeProducao;

  const OperacaoPadrao(
    this.nome,
    this.descricao,
    this.categoria, {
    this.usaInsumo = false,
    this.equipamento = 'nao',
    this.unidadeProducao,
  });
}

/// Operações que o `banco/systemagro.sql` (banco novo) e o
/// `banco/servicos_campo.sql` (banco antigo) criam, com o mesmo perfil. Ficam
/// no banco; as outras saem com a limpeza.
const operacoesPadrao = <OperacaoPadrao>[
  OperacaoPadrao(
    'Pulverização',
    'Aplicação de defensivo ou foliar em calda',
    'Aplicação',
    usaInsumo: true,
    equipamento: 'obrigatorio',
  ),
  OperacaoPadrao(
    'Adubação',
    'Aplicação de fertilizante',
    'Aplicação',
    usaInsumo: true,
    equipamento: 'obrigatorio',
  ),
  OperacaoPadrao(
    'Formicida',
    'Controle de formigas cortadeiras',
    'Aplicação',
    usaInsumo: true,
    equipamento: 'obrigatorio',
  ),
  OperacaoPadrao(
    'Desbrota',
    'Retirada de brotos excedentes',
    'Tratos culturais',
    unidadeProducao: 'plantas',
  ),
  OperacaoPadrao(
    'Poda',
    'Esqueletamento, decote ou recepa',
    'Tratos culturais',
    equipamento: 'opcional',
    unidadeProducao: 'plantas',
  ),
  OperacaoPadrao(
    'Capina manual',
    'Controle manual de plantas daninhas',
    'Tratos culturais',
    unidadeProducao: 'linhas',
  ),
  OperacaoPadrao(
    'Roçada',
    'Roçada nas entrelinhas',
    'Tratos culturais',
    equipamento: 'opcional',
    unidadeProducao: 'linhas',
  ),
  OperacaoPadrao(
    'Plantio e replantio',
    'Plantio de mudas novas ou reposição de falhas',
    'Plantio',
    unidadeProducao: 'mudas',
  ),
  OperacaoPadrao(
    'Arruação',
    'Preparo do chão debaixo da saia do café',
    'Colheita',
    equipamento: 'opcional',
    unidadeProducao: 'linhas',
  ),
  OperacaoPadrao(
    'Colheita manual',
    'Derriça no pano',
    'Colheita',
    unidadeProducao: 'alqueires',
  ),
  OperacaoPadrao(
    'Colheita com derriçadeira',
    'Colheita semimecanizada no pano',
    'Colheita',
    equipamento: 'opcional',
    unidadeProducao: 'alqueires',
  ),
  OperacaoPadrao(
    'Repasse',
    'Colheita final dos grãos remanescentes',
    'Colheita',
    unidadeProducao: 'alqueires',
  ),
  OperacaoPadrao(
    'Varrição',
    'Recolhimento do café caído no chão',
    'Colheita',
    equipamento: 'opcional',
    unidadeProducao: 'alqueires',
  ),
  OperacaoPadrao(
    'Terreiro',
    'Esparramar, rodar e amontoar café no terreiro',
    'Pós-colheita',
    unidadeProducao: 'horas',
  ),
];

/// Nomes de [operacoesPadrao].
Iterable<String> get _nomesPadrao => operacoesPadrao.map((o) => o.nome);

/// Tabelas que a limpeza conhece e não esvazia por inteiro.
const _tabelasTratadasAParte = {
  'operacao',
  'usuario_campo',
  'historico_alteracoes',
  'parametros_fazenda',
  'copia_dados',
};

/// Por que não dá para limpar o banco [nomeBanco], ou `null` se dá.
String? problemaParaLimpar(
  String nomeBanco, {
  bool permitirCadernoFazenda = false,
}) {
  if (!RegExp(r'^[A-Za-z0-9_]{1,64}$').hasMatch(nomeBanco)) {
    return 'o nome do banco ("$nomeBanco") deve ter só letras, números e "_".';
  }
  if (nomeBanco.toLowerCase() == 'caderno_fazenda' && !permitirCadernoFazenda) {
    return 'caderno_fazenda é o banco do Projeto Integrador da equipe. Confira '
        'o DB_NAME do .env (o do SystemAgro é systemagro). Se é esse mesmo, '
        'rode com --permitir-caderno-fazenda.';
  }
  return null;
}

/// O que existe no banco antes (ou depois) da limpeza.
class RetratoDoBanco {
  final String banco;

  /// Linhas de cada tabela de [tabelasParaLimpar] que existe no banco.
  final Map<String, int> linhas;
  final int historico;
  final int operacoesExtras;
  final List<String> administradores;
  final List<String> trabalhadores;

  /// Tabelas do banco que a limpeza não conhece: ficam como estão.
  final List<String> outrasTabelas;

  const RetratoDoBanco({
    required this.banco,
    required this.linhas,
    required this.historico,
    required this.operacoesExtras,
    required this.administradores,
    required this.trabalhadores,
    required this.outrasTabelas,
  });

  int totalParaApagar({required bool apagarTrabalhadores}) =>
      linhas.values.fold(0, (soma, n) => soma + n) +
      historico +
      operacoesExtras +
      (apagarTrabalhadores ? trabalhadores.length : 0);
}

/// Tabelas do banco que a limpeza não conhece, em ordem alfabética.
List<String> tabelasDesconhecidas(Iterable<String> existentes) {
  final conhecidas = {
    for (final t in tabelasParaLimpar) t.nome,
    ..._tabelasTratadasAParte,
  };
  return existentes.where((t) => !conhecidas.contains(t)).toList()..sort();
}

/// O texto que mostra, antes de apagar, o que sai e o que fica.
String textoDaPrevia(RetratoDoBanco retrato, {required String host}) {
  final b = StringBuffer()
    ..writeln('\nBanco ${retrato.banco} em $host')
    ..writeln('\nVAI SER APAGADO:');
  for (final tabela in tabelasParaLimpar.reversed) {
    final n = retrato.linhas[tabela.nome];
    if (n == null) continue;
    b.writeln('  ${_contagem(n)}  ${tabela.descricao} (${tabela.nome})');
  }
  b.writeln(
    '  ${_contagem(retrato.historico)}  histórico de alterações '
    '(historico_alteracoes; recomeça vazio)',
  );
  if (retrato.operacoesExtras > 0) {
    b.writeln(
      '  ${_contagem(retrato.operacoesExtras)}  operações além das '
      '${operacoesPadrao.length} que vêm com o SystemAgro',
    );
  }
  b
    ..writeln('\nFICA COMO ESTÁ:')
    ..writeln(
      '  administradores do site (${retrato.administradores.length}): '
      '${_lista(retrato.administradores)}',
    )
    ..writeln(
      '  trabalhadores (${retrato.trabalhadores.length}): '
      '${_lista(retrato.trabalhadores)}  (vou perguntar)',
    )
    ..writeln(
      '  as ${operacoesPadrao.length} operações que vêm com o SystemAgro '
      '(aplicações e serviços do café)',
    )
    ..writeln('  configurações da fazenda (parametros_fazenda)')
    ..writeln('  quando foi baixada cada cópia dos dados (copia_dados)')
    ..writeln(
      '  tabelas, gatilhos, usuários do MySQL e o banco da folha '
      '(nem é aberto aqui)',
    );
  if (retrato.outrasTabelas.isNotEmpty) {
    b.writeln('  outras tabelas: ${retrato.outrasTabelas.join(', ')}');
  }
  return b.toString().trimRight();
}

String _contagem(int n) => n.toString().padLeft(6);

String _lista(List<String> nomes) => nomes.isEmpty ? '-' : nomes.join(', ');

/// O que dizer quando um DELETE da limpeza falha ([causa] é o erro do
/// MySQL). Os dados saem numa transação: com erro, nada saiu.
String mensagemDeFalhaAoApagar(String causa, RetratoDoBanco retrato) {
  final b = StringBuffer();
  if (causa.contains('1451')) {
    b.write(
      'FALHOU: outra tabela ainda aponta para estes dados, então o MySQL não '
      'deixou apagar. Nada foi apagado (a transação voltou atrás).',
    );
    if (retrato.outrasTabelas.isNotEmpty) {
      b.write(
        ' Tabelas que a limpeza não conhece: '
        '${retrato.outrasTabelas.join(', ')}. Ensine o '
        'tool/limpar_dados.dart a apagar essas também.',
      );
    }
  } else {
    b.write('FALHOU: nada foi apagado (a transação voltou atrás).');
  }
  b.write('\nCausa técnica: $causa');
  return b.toString();
}

/// `true` só para "s" ou "sim" (sem diferença de maiúsculas e espaços).
bool respostaSim(String? resposta) {
  final r = (resposta ?? '').trim().toLowerCase();
  return r == 's' || r == 'sim';
}

/// A confirmação vale só se o digitado for exatamente o nome do banco.
bool confirmacaoValida(String? digitado, String nomeBanco) =>
    (digitado ?? '').trim() == nomeBanco;

Future<RetratoDoBanco> _retratar(ConexaoMysql banco) {
  return banco.usar('ver o que há no banco', (conexao) async {
    final nome = await conexao.execute('SELECT DATABASE() AS banco');
    final nomeBanco = nome.rows.first.assoc()['banco'] ?? '';
    final tabelas = await conexao.execute(
      'SELECT CAST(table_name AS CHAR) AS nome FROM information_schema.tables '
      "WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE'",
    );
    final existentes = <String>{
      for (final linha in tabelas.rows) linha.assoc()['nome'] ?? '',
    };

    Future<int> contar(String sql) async {
      final r = await conexao.execute(sql);
      return int.parse(r.rows.first.colAt(0) ?? '0');
    }

    final linhas = <String, int>{};
    for (final tabela in tabelasParaLimpar) {
      if (existentes.contains(tabela.nome)) {
        linhas[tabela.nome] = await contar(
          'SELECT COUNT(*) FROM `${tabela.nome}`',
        );
      }
    }
    final historico = existentes.contains('historico_alteracoes')
        ? await contar('SELECT COUNT(*) FROM historico_alteracoes')
        : 0;
    final extras = existentes.contains('operacao')
        ? await contar(
            'SELECT COUNT(*) FROM operacao WHERE nome NOT IN '
            '(${_listaSql(_nomesPadrao)})',
          )
        : 0;

    Future<List<String>> nomes(String papel) async {
      if (!existentes.contains('usuario_campo')) return const [];
      final r = await conexao.execute(
        'SELECT nome FROM usuario_campo WHERE papel = :papel ORDER BY nome',
        {'papel': papel},
      );
      return [for (final linha in r.rows) linha.colAt(0) ?? ''];
    }

    return RetratoDoBanco(
      banco: nomeBanco,
      linhas: linhas,
      historico: historico,
      operacoesExtras: extras,
      administradores: await nomes('administrador'),
      trabalhadores: await nomes('trabalhador'),
      outrasTabelas: tabelasDesconhecidas(existentes),
    );
  });
}

String _listaSql(Iterable<String> textos) =>
    textos.map((t) => "'${t.replaceAll("'", "''")}'").join(', ');

Future<void> _apagarDados(
  ConexaoMysql banco,
  RetratoDoBanco retrato, {
  required bool apagarTrabalhadores,
}) async {
  stdout.writeln('\nApagando (numa transação: com erro, nada sai)...');
  await banco.usar('limpar os dados do banco', (conexao) async {
    await conexao.transactional((t) async {
      for (final tabela in tabelasParaLimpar) {
        if (!retrato.linhas.containsKey(tabela.nome)) continue;
        final r = await t.execute('DELETE FROM `${tabela.nome}`');
        stdout.writeln(
          '  ${_contagem(r.affectedRows.toInt())}  ${tabela.nome}',
        );
      }
      if (retrato.operacoesExtras > 0) {
        await t.execute(
          'DELETE FROM operacao WHERE nome NOT IN '
          '(${_listaSql(_nomesPadrao)})',
        );
      }
      if (apagarTrabalhadores) {
        final r = await t.execute(
          "DELETE FROM usuario_campo WHERE papel = 'trabalhador'",
        );
        stdout.writeln(
          '  ${_contagem(r.affectedRows.toInt())}  usuario_campo '
          '(trabalhadores)',
        );
      }
    });
  });
}

/// Depois dos dados: cada comando daqui grava sozinho (TRUNCATE e ALTER TABLE
/// não entram em transação). Só arruma o resto.
Future<void> _arrumarDepois(ConexaoMysql banco, RetratoDoBanco retrato) async {
  await banco.usar('zerar o histórico e a numeração', (conexao) async {
    // O histórico não aceita DELETE (gatilho de imutabilidade); o TRUNCATE
    // do administrador esvazia sem passar pelo gatilho.
    await conexao.execute('TRUNCATE TABLE historico_alteracoes');
    stdout.writeln('  histórico de alterações zerado');
    for (final tabela in tabelasParaLimpar) {
      if (!retrato.linhas.containsKey(tabela.nome)) continue;
      await conexao.execute('ALTER TABLE `${tabela.nome}` AUTO_INCREMENT = 1');
    }
    // Banco sem o perfil dos serviços (sem o servicos_campo.sql): só as
    // aplicações voltam. Um serviço gravado sem perfil viraria aplicação com
    // produto quando o servicos_campo.sql criasse as colunas.
    final perfil = await conexao.execute(
      'SELECT COUNT(*) FROM information_schema.columns '
      'WHERE table_schema = DATABASE() AND table_name = :t AND column_name = :c',
      {'t': 'operacao', 'c': 'categoria'},
    );
    final temPerfil = (int.tryParse(perfil.rows.first.colAt(0) ?? '') ?? 0) > 0;
    for (final o in operacoesPadrao) {
      if (temPerfil) {
        await conexao.execute(
          'INSERT INTO operacao (nome, descricao, categoria, usa_insumo, '
          'equipamento, unidade_producao, ativo) '
          'SELECT :nome, :descricao, :categoria, :usaInsumo, :equipamento, '
          ':unidade, 1 FROM DUAL '
          'WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = :nome)',
          {
            'nome': o.nome,
            'descricao': o.descricao,
            'categoria': o.categoria,
            'usaInsumo': o.usaInsumo ? 1 : 0,
            'equipamento': o.equipamento,
            'unidade': o.unidadeProducao,
          },
        );
      } else if (o.usaInsumo) {
        await conexao.execute(
          'INSERT INTO operacao (nome, descricao) SELECT :nome, :descricao '
          'FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = :nome)',
          {'nome': o.nome, 'descricao': o.descricao},
        );
      }
    }
    if (retrato.linhas.containsKey('pessoa_equipe')) {
      // Os trabalhadores que ficaram voltam para a equipe, como no
      // servicos_campo.sql: sem isso somem da lista "Quem trabalhou".
      final r = await conexao.execute(
        'INSERT INTO pessoa_equipe (nome, vinculo, ativo, id_usuario_campo) '
        "SELECT LEFT(u.nome, 80), 'fixo', u.ativo, u.id_usuario_campo "
        'FROM usuario_campo u '
        "WHERE u.papel = 'trabalhador' AND NOT EXISTS ("
        'SELECT 1 FROM pessoa_equipe p '
        'WHERE p.id_usuario_campo = u.id_usuario_campo '
        'OR p.nome = LEFT(u.nome, 80))',
      );
      if (r.affectedRows.toInt() > 0) {
        stdout.writeln(
          '  ${_contagem(r.affectedRows.toInt())}  trabalhadores de volta na '
          'equipe',
        );
      }
    }
    stdout.writeln('  numeração recomeçando do 1');
  });
}
