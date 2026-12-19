import 'dart:io';

import 'package:path/path.dart' as p;

/// Junta as notas aprovadas do cofre do Obsidian em dois manuais estáticos e
/// separados (um só do trabalhador rural e outro só do administrador), para
/// alimentar o agente de ajuda da DeepSeek com prefixo fixo (cache automático).
///
/// Uso:
///   dart run tool/exportar_ajuda.dart --cofre=/home/joaoh/obsidian
///
/// Gera:
///   - `docs/ajuda/manual_trabalhador.md`
///   - `docs/ajuda/manual_admin.md`
///   - `lib/ajuda/manuais_embutidos.dart`
Future<void> main(List<String> argumentos) async {
  var caminhoCofre = '/home/joaoh/obsidian';
  for (final arg in argumentos) {
    if (arg.startsWith('--cofre=')) {
      caminhoCofre = arg.substring('--cofre='.length);
    } else if (arg == '--ajuda' || arg == '-h') {
      stdout.writeln(
        'Uso: dart run tool/exportar_ajuda.dart [--cofre=/caminho/do/cofre]',
      );
      return;
    } else {
      stderr.writeln('Argumento desconhecido: $arg');
      exitCode = 64;
      return;
    }
  }

  final pastaProjeto = p.join(caminhoCofre, 'Projetos', 'Fazenda');
  final manualTrab = _compilarPasta(
    p.join(pastaProjeto, '8 Ajuda do trabalhador'),
    indiceEsperado: 'Ajuda - Índice do trabalhador.md',
    prefixoProibido: 'Admin Ajuda -',
    rotulo: 'trabalhador',
  );
  final manualAdmin = _compilarPasta(
    p.join(pastaProjeto, '9 Ajuda do administrador'),
    indiceEsperado: 'Admin Ajuda - Índice do administrador.md',
    prefixoProibido: null,
    rotulo: 'administrador',
  );

  Directory('docs/ajuda').createSync(recursive: true);
  Directory('lib/ajuda').createSync(recursive: true);

  File('docs/ajuda/manual_trabalhador.md').writeAsStringSync(manualTrab);
  File('docs/ajuda/manual_admin.md').writeAsStringSync(manualAdmin);
  File('lib/ajuda/manuais_embutidos.dart')
      .writeAsStringSync(_gerarDart(manualTrab, manualAdmin));

  stdout
    ..writeln('Manuais exportados com sucesso:')
    ..writeln(
      '  - docs/ajuda/manual_trabalhador.md (${manualTrab.length} bytes)',
    )
    ..writeln(
      '  - docs/ajuda/manual_admin.md       (${manualAdmin.length} bytes)',
    )
    ..writeln('  - lib/ajuda/manuais_embutidos.dart');
}

String _compilarPasta(
  String caminhoPasta, {
  required String indiceEsperado,
  required String? prefixoProibido,
  required String rotulo,
}) {
  final dir = Directory(caminhoPasta);
  if (!dir.existsSync()) {
    stderr.writeln('Pasta não encontrada para $rotulo: $caminhoPasta');
    exit(2);
  }
  final arquivos = dir
      .listSync()
      .whereType<File>()
      .where((f) => p.extension(f.path).toLowerCase() == '.md')
      .toList();
  if (arquivos.isEmpty) {
    stderr.writeln('Nenhum .md encontrado em: $caminhoPasta');
    exit(2);
  }

  arquivos.sort((a, b) {
    final na = p.basename(a.path);
    final nb = p.basename(b.path);
    if (na == indiceEsperado) return -1;
    if (nb == indiceEsperado) return 1;
    return na.compareTo(nb);
  });

  final partes = <String>[];
  for (final arq in arquivos) {
    final nome = p.basename(arq.path);
    if (prefixoProibido != null && nome.startsWith(prefixoProibido)) {
      stderr.writeln(
        'Recusado: "$nome" não pode entrar na base do trabalhador.',
      );
      exit(3);
    }
    final bruto = arq.readAsStringSync().replaceAll('\r\n', '\n');
    final limpo = _removerFrontmatter(_removerBlocoPrompt(bruto)).trim();
    _conferirSegredos(nome, limpo);
    partes.add(limpo);
  }

  return '${partes.join('\n\n---\n\n')}\n';
}

/// Remove propriedades YAML do topo (`---\n...\n---`).
String _removerFrontmatter(String texto) {
  if (!texto.startsWith('---\n')) {
    return texto;
  }
  final fim = texto.indexOf('\n---\n', 4);
  if (fim == -1) {
    return texto;
  }
  return texto.substring(fim + 5);
}

/// Remove a seção de meta-instrução do índice (ela vai em `instrucaoSistema`
/// no código, sem repetir no corpo do manual).
String _removerBlocoPrompt(String texto) {
  final inicio = texto.indexOf('\n## Instrução do sistema');
  if (inicio == -1) {
    return texto;
  }
  final proximo = texto.indexOf('\n## ', inicio + 4);
  if (proximo == -1) {
    return texto.substring(0, inicio);
  }
  return '${texto.substring(0, inicio)}\n${texto.substring(proximo)}';
}

final _padroesSegredo = <RegExp>[
  RegExp(r'sk-[A-Za-z0-9]{16,}'),
  RegExp(r'-----BEGIN [A-Z ]*PRIVATE KEY-----'),
  RegExp(
    r'(DEEPSEEK_API_KEY|DB_PASSWORD|DB_FOLHA_PASSWORD|CAMPO_CHAVE_SESSAO)\s*=\s*\S+',
  ),
  RegExp(r'AKIA[0-9A-Z]{16}'),
];

void _conferirSegredos(String nome, String texto) {
  for (final padrao in _padroesSegredo) {
    if (padrao.hasMatch(texto)) {
      stderr.writeln(
        'Recusado: possível segredo encontrado em "$nome". '
        'Limpe a nota antes de exportar.',
      );
      exit(4);
    }
  }
}

String _gerarDart(String manualTrab, String manualAdmin) {
  final dTrab = _literalRaw(manualTrab);
  final dAdmin = _literalRaw(manualAdmin);
  return '''// GERADO POR `dart run tool/exportar_ajuda.dart` — NÃO EDITE À MÃO.
//
// Estes dois manuais são deliberadamente separados:
// - [manualTrabalhador]: vem só de `8 Ajuda do trabalhador/` no Obsidian.
// - [manualAdministrador]: vem só de `9 Ajuda do administrador/` no Obsidian.
library;

/// Manual compilado do trabalhador rural (celular `/`).
const String manualTrabalhador = $dTrab;

/// Manual compilado do administrador (`/aprovacoes` e painel do escritório).
const String manualAdministrador = $dAdmin;
''';
}

String _literalRaw(String texto) {
  if (!texto.contains("'''")) {
    return "r'''\n$texto'''";
  }
  if (!texto.contains('"""')) {
    return 'r"""\n$texto"""';
  }
  final escapado = texto
      .replaceAll(r'\', r'\\')
      .replaceAll(r'$', r'\$')
      .replaceAll("'''", r"\'\'\'");
  return "'''\n$escapado'''";
}
