/// A cópia de segurança dos dados: o banco inteiro num `.zip` de planilhas
/// CSV, e o caminho de volta para um banco novo.
///
/// O backup automático da AWS some junto com a conta da AWS. Esta cópia fica
/// com o dono da fazenda, abre em qualquer programa de planilha e volta para
/// um banco MySQL vazio com `dart run tool/voltar_copia.dart`.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:caderno_fazenda/copia/arquivo_zip.dart';
import 'package:caderno_fazenda/exceptions/copia_recusada_exception.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Colunas que saem em branco na cópia. O hash do PIN (6 números) num
/// pendrive perdido deixaria descobrir o PIN por tentativa; ao voltar uma
/// cópia, senhas e PINs são cadastrados de novo.
const colunasForaDaCopia = {'segredo_hash'};

/// Tabelas que não vão na cópia. As fotos dos recibos, das anotações do
/// celular e dos atestados encheriam a memória do servidor de uma vez.
const tabelasForaDaCopia = {
  'gasto_anexo_conteudo',
  'lancamento_campo_foto_conteudo',
  'atestado_conteudo',
};

/// Quantas linhas são lidas do banco por vez.
const _linhasPorPedaco = 5000;

/// O arquivo, dentro da cópia, que diz quantas linhas cada tabela tem.
const _arquivoIndice = 'indice.json';

/// Uma cópia pronta para guardar.
class CopiaPronta {
  final Uint8List zip;
  final DateTime feitaEm;
  final Map<String, int> linhasPorTabela;

  const CopiaPronta(this.zip, this.feitaEm, this.linhasPorTabela);

  int get linhas => linhasPorTabela.values.fold(0, (soma, n) => soma + n);

  /// `systemagro-2026-12-22.zip`.
  String get nome => 'systemagro-${dataSql(feitaEm)}.zip';
}

/// Copia todas as tabelas do banco em [banco] para um `.zip`.
///
/// Lê tudo na mesma "foto" do banco: o que for gravado enquanto a cópia é
/// feita fica de fora dela, e nenhuma tabela sai em desacordo com a outra.
/// Use uma conexão só para isto (com um limite de tempo maior), para o site
/// não esperar a cópia terminar.
///
/// A folha de pagamento fica em outro banco, com outro usuário, e **não**
/// entra: salário não pode ir parar num pendrive por engano.
Future<CopiaPronta> copiarBanco(ConexaoMysql banco, {DateTime? agora}) {
  final feitaEm = agora ?? DateTime.now();
  return banco.usar('copiar os dados', (conexao) async {
    await conexao.execute(
      'START TRANSACTION WITH CONSISTENT SNAPSHOT, READ ONLY',
    );
    try {
      final zip = EscritorZip(quando: feitaEm);
      final linhas = <String, int>{};
      for (final tabela in await _tabelasDoBanco(conexao)) {
        if (!tabelasForaDaCopia.contains(tabela)) {
          linhas[tabela] = await _copiarTabela(conexao, zip, tabela);
        }
      }
      zip
        ..escreverTexto(
          _arquivoIndice,
          const JsonEncoder.withIndent('  ').convert({
            'sistema': 'SystemAgro',
            'formato': 1,
            'feita_em': feitaEm.toIso8601String(),
            'linhas': linhas,
          }),
        )
        ..escreverTexto('LEIA-ME.txt', _leiaMe(feitaEm, linhas));
      return CopiaPronta(zip.terminar(), feitaEm, linhas);
    } finally {
      await conexao.execute('ROLLBACK');
    }
  });
}

Future<List<String>> _tabelasDoBanco(MySQLConnection conexao) async {
  final r = await conexao.execute(
    'SELECT CONVERT(table_name USING utf8mb4) FROM information_schema.tables '
    "WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE' "
    'ORDER BY table_name',
  );
  return [for (final linha in r.rows) linha.colAt(0).toString()];
}

Future<List<String>> _colunasDaChave(
  MySQLConnection conexao,
  String tabela,
) async {
  final r = await conexao.execute(
    'SELECT CONVERT(column_name USING utf8mb4) '
    'FROM information_schema.key_column_usage '
    'WHERE table_schema = DATABASE() AND table_name = :tabela '
    "AND constraint_name = 'PRIMARY' ORDER BY ordinal_position",
    {'tabela': tabela},
  );
  return [for (final linha in r.rows) linha.colAt(0).toString()];
}

Future<int> _copiarTabela(
  MySQLConnection conexao,
  EscritorZip zip,
  String tabela,
) async {
  final chave = await _colunasDaChave(conexao, tabela);
  final ordem = chave.isEmpty
      ? ''
      : 'ORDER BY ${chave.map((c) => '`$c`').join(', ')}';
  final arquivo = zip.abrir('$tabela.csv');
  var total = 0;
  while (true) {
    // Os nomes vêm do próprio banco; as crases protegem.
    final r = await conexao.execute(
      'SELECT * FROM `$tabela` $ordem LIMIT $_linhasPorPedaco OFFSET $total',
    );
    final nomes = [for (final coluna in r.cols) coluna.name];
    final texto = StringBuffer();
    if (total == 0) {
      // O BOM faz o Excel abrir os acentos certos.
      texto
        ..write('\uFEFF')
        ..write(nomes.map(campoCsv).join(','))
        ..write('\r\n');
    }
    var lidas = 0;
    for (final linha in r.rows) {
      texto
        ..writeAll([
          for (var i = 0; i < nomes.length; i++)
            campoCsv(
              colunasForaDaCopia.contains(nomes[i])
                  ? ''
                  : _texto(linha.colAt(i)),
            ),
        ], ',')
        ..write('\r\n');
      lidas++;
    }
    arquivo.escrever(utf8.encode(texto.toString()));
    total += lidas;
    if (lidas < _linhasPorPedaco) {
      arquivo.concluir();
      return total;
    }
  }
}

/// Uma coluna JSON chega como mapa: vira texto JSON de novo.
String? _texto(Object? valor) =>
    valor == null || valor is String ? valor as String? : jsonEncode(valor);

/// Um campo de CSV. Vazio (`NULL`) sai sem nada, e texto vazio sai como `""`,
/// para a volta saber a diferença.
String campoCsv(String? valor) {
  if (valor == null) {
    return '';
  }
  if (valor.isEmpty || valor.contains(RegExp(r'[",\n\r]'))) {
    return '"${valor.replaceAll('"', '""')}"';
  }
  return valor;
}

/// Lê um CSV escrito com [campoCsv]: `null` onde não havia nada e texto vazio
/// onde havia `""`.
List<List<String?>> lerCsvDaCopia(String texto) {
  final linhas = <List<String?>>[];
  var campos = <String?>[];
  final campo = StringBuffer();
  var entreAspas = false;
  var teveAspas = false;

  void fecharCampo() {
    campos.add(campo.isEmpty && !teveAspas ? null : campo.toString());
    campo.clear();
    teveAspas = false;
  }

  void fecharLinha() {
    fecharCampo();
    linhas.add(campos);
    campos = [];
  }

  var i = texto.startsWith('\uFEFF') ? 1 : 0;
  for (; i < texto.length; i++) {
    final letra = texto[i];
    if (entreAspas) {
      if (letra != '"') {
        campo.write(letra);
      } else if (i + 1 < texto.length && texto[i + 1] == '"') {
        campo.write('"');
        i++;
      } else {
        entreAspas = false;
      }
      continue;
    }
    switch (letra) {
      case '"':
        entreAspas = true;
        teveAspas = true;
      case ',':
        fecharCampo();
      case '\n':
        fecharLinha();
      case '\r':
        break;
      default:
        campo.write(letra);
    }
  }
  if (campo.isNotEmpty || teveAspas || campos.isNotEmpty) {
    fecharLinha();
  }
  return linhas;
}

/// Põe a cópia [zip] num banco novo e devolve quantas linhas cada tabela
/// recebeu.
///
/// O banco precisa ter as tabelas (`banco/systemagro.sql`) e nenhum dado da
/// fazenda: se já houver aplicação, talhão, lançamento, nota ou conta, nada é
/// mudado e a volta é recusada. Precisa do administrador do banco, porque
/// esvazia o histórico de alterações, que os gatilhos não deixam apagar.
///
/// Lança [CopiaRecusadaException] se o arquivo não for uma cópia inteira do
/// SystemAgro ou se o banco não estiver vazio.
Future<Map<String, int>> voltarCopia(
  ConexaoMysql banco,
  Uint8List zip, {
  void Function(String tabela, int linhas)? aoGravar,
}) async {
  final Map<String, Uint8List> arquivos;
  try {
    arquivos = lerZip(zip);
  } on FormatException catch (erro) {
    throw CopiaRecusadaException(erro.message);
  }
  final esperadas = _lerIndice(arquivos);
  return banco.usar('voltar a cópia dos dados', (conexao) async {
    final tabelas = await _tabelasDoBanco(conexao);
    final faltam = [
      for (final MapEntry(key: tabela, value: linhas) in esperadas.entries)
        if (linhas > 0 && !tabelas.contains(tabela)) tabela,
    ];
    if (faltam.isNotEmpty) {
      throw CopiaRecusadaException(
        'O banco não tem ${faltam.join(', ')}. Rode banco/systemagro.sql '
        'antes de voltar a cópia.',
      );
    }
    for (final tabela in _soComDadosDaFazenda) {
      if (tabelas.contains(tabela) && await _contar(conexao, tabela) > 0) {
        throw CopiaRecusadaException(
          'O banco já tem dados na tabela $tabela. A cópia só volta para um '
          'banco vazio, para não misturar nem apagar nada.',
        );
      }
    }

    final gravar = [
      for (final tabela in tabelas)
        if (esperadas.containsKey(tabela)) tabela,
    ];
    await conexao.execute('SET FOREIGN_KEY_CHECKS = 0');
    try {
      await conexao.transactional((t) async {
        for (final tabela in gravar) {
          if (tabela != _historico) {
            // As linhas que o systemagro.sql já cria (operações, parâmetros).
            await t.execute('DELETE FROM `$tabela`');
          }
        }
        for (final tabela in gravar) {
          if (tabela != _historico) {
            await _gravarTabela(t, tabela, arquivos, esperadas[tabela]!);
            aoGravar?.call(tabela, esperadas[tabela]!);
          }
        }
      });
      if (gravar.contains(_historico)) {
        // Os gatilhos anotaram a própria volta: o histórico recomeça do que
        // estava na cópia.
        await conexao.execute('TRUNCATE TABLE `$_historico`');
        await conexao.transactional(
          (t) => _gravarTabela(t, _historico, arquivos, esperadas[_historico]!),
        );
        aoGravar?.call(_historico, esperadas[_historico]!);
      }
    } finally {
      await conexao.execute('SET FOREIGN_KEY_CHECKS = 1');
    }

    for (final tabela in gravar) {
      final gravadas = await _contar(conexao, tabela);
      if (gravadas != esperadas[tabela]) {
        throw CopiaRecusadaException(
          'A tabela $tabela ficou com $gravadas linhas e a cópia tem '
          '${esperadas[tabela]}. Comece de novo num banco vazio.',
        );
      }
    }
    return {for (final tabela in gravar) tabela: esperadas[tabela]!};
  });
}

const _historico = 'historico_alteracoes';

/// Se alguma destas tiver linha, o banco está em uso.
const _soComDadosDaFazenda = [
  'talhao',
  'insumo',
  'aplicacao',
  'lancamento_campo',
  'servico',
  'compra',
  'nota_fiscal_item',
  'conta_despesa',
];

Map<String, int> _lerIndice(Map<String, Uint8List> arquivos) {
  final indice = arquivos[_arquivoIndice];
  if (indice == null) {
    throw const CopiaRecusadaException(
      'Este .zip não é uma cópia do SystemAgro (falta o indice.json).',
    );
  }
  final dados = jsonDecode(utf8.decode(indice)) as Map<String, dynamic>;
  final linhas = (dados['linhas'] as Map<String, dynamic>).cast<String, int>();
  for (final tabela in linhas.keys) {
    if (!RegExp(r'^[a-z0-9_]+$').hasMatch(tabela)) {
      throw CopiaRecusadaException(
        'Nome de tabela estranho na cópia: "$tabela".',
      );
    }
    if (!arquivos.containsKey('$tabela.csv')) {
      throw CopiaRecusadaException('Falta o arquivo $tabela.csv na cópia.');
    }
  }
  return linhas;
}

Future<int> _contar(MySQLConnection conexao, String tabela) async {
  final r = await conexao.execute('SELECT COUNT(*) FROM `$tabela`');
  return inteiro(r.rows.first.colAt(0));
}

Future<void> _gravarTabela(
  MySQLConnection conexao,
  String tabela,
  Map<String, Uint8List> arquivos,
  int esperadas,
) async {
  final linhas = lerCsvDaCopia(utf8.decode(arquivos['$tabela.csv']!));
  if (linhas.length - 1 != esperadas) {
    throw CopiaRecusadaException(
      '$tabela.csv tem ${linhas.length - 1} linhas e o índice da cópia diz '
      '$esperadas. A cópia foi mexida ou está incompleta.',
    );
  }
  final colunas = [for (final nome in linhas.first) nome ?? ''];
  if (colunas.any((c) => !RegExp(r'^[A-Za-z0-9_]+$').hasMatch(c))) {
    throw CopiaRecusadaException('$tabela.csv tem uma coluna sem nome.');
  }
  final cabeca =
      'INSERT INTO `$tabela` (${colunas.map((c) => '`$c`').join(', ')}) VALUES ';

  // Muitas linhas por comando: do computador da fazenda até a AWS, cada
  // comando leva um quinto de segundo só para ir e voltar.
  final valores = StringBuffer();
  Future<void> enviar() async {
    if (valores.isNotEmpty) {
      await conexao.execute('$cabeca$valores');
      valores.clear();
    }
  }

  for (final linha in linhas.skip(1)) {
    if (linha.length != colunas.length) {
      throw CopiaRecusadaException(
        '$tabela.csv tem uma linha com colunas a menos.',
      );
    }
    if (valores.isNotEmpty) {
      valores.write(',');
    }
    valores
      ..write('(')
      ..writeAll(linha.map(literalSql), ',')
      ..write(')');
    if (valores.length > 512 * 1024) {
      await enviar();
    }
  }
  await enviar();
}

String _leiaMe(DateTime feitaEm, Map<String, int> linhas) {
  String dois(int n) => n.toString().padLeft(2, '0');
  final quando =
      '${dois(feitaEm.day)}/${dois(feitaEm.month)}/${feitaEm.year} às '
      '${dois(feitaEm.hour)}h${dois(feitaEm.minute)}';
  final total = linhas.values.fold(0, (soma, n) => soma + n);
  return [
    'Cópia dos dados do SystemAgro feita em $quando.',
    '',
    'Cada arquivo .csv é uma tabela do sistema e abre no Excel, no LibreOffice',
    'ou no Google Planilhas. São ${linhas.length} tabelas e $total linhas.',
    '',
    'O que não vai aqui: a folha de pagamento, as senhas e os PINs. As fotos',
    'dos recibos e dos atestados também não: continue guardando os papéis.',
    '',
    'As chaves Pix, o preço das diárias e os dias de atestado da equipe vão',
    'aqui: guarde o arquivo onde só você abre.',
    '',
    'Para voltar esta cópia num banco novo e vazio, na pasta do projeto:',
    '  dart run tool/aplicar_sql.dart banco/systemagro.sql',
    '  dart run tool/voltar_copia.dart caminho/deste/arquivo.zip',
    'Depois, cadastre de novo a senha do administrador e os PINs:',
    '  dart run bin/campo.dart --mysql --usuarios',
    '',
    'Guarde o arquivo fechado, do jeito que veio: se você salvar um .csv pelo',
    'Excel, ele pode mudar datas e números e a cópia não volta mais.',
    '',
  ].join('\r\n');
}
