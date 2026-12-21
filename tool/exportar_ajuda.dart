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
    final bruto = arq.readAsStringSync();
    final limpo = limparNotaObsidian(bruto);
    _conferirSegredos(nome, limpo);
    if (limpo.isNotEmpty) {
      partes.add(limpo);
    }
  }

  return '${partes.join('\n\n---\n\n')}\n';
}

/// Limpa uma nota crua do Obsidian antes de embutir no prompt do agente.
///
/// Remove frontmatter YAML, seções meta que poluem o contexto (como ligações
/// e mapas de navegação), converte wikilinks `[[Nota|Rótulo]]`/`[[Nota]]` e
/// callouts `> [!nota]` em texto limpo, e normaliza linhas em branco.
String limparNotaObsidian(String bruto) {
  var texto = bruto.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  texto = _removerFrontmatter(texto);
  texto = _removerSecoesMeta(texto);
  texto = _converterCallouts(texto);
  texto = _converterWikilinks(texto);
  texto = _limparEspacosELinhas(texto);
  return texto;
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

const _titulosSecoesRemovidas = <String>{
  'instrução do sistema',
  'o que fica fora desta base',
  'ligações',
  'mapa da rede de ajuda',
  'mapa da rede de ajuda do administrador',
};

const _titulosSecoesSoLinks = <String>{'atualização systemagro'};

bool _tituloComecaCom(String titulo, Set<String> prefixos) {
  for (final prefixo in prefixos) {
    if (titulo == prefixo || titulo.startsWith(prefixo)) {
      return true;
    }
  }
  return false;
}

final _padraoLinhaSoLink = RegExp(
  r'^\s*[-*]\s*(?:[^:\n]{0,40}:\s*)?(?:!?\[\[[^\]]+\]\]\s*[·,;/]?\s*)+$',
);

final _padraoLinhaMetaAutoria = RegExp(
  r'^\s*(?:Esta pasta guarda \*\*todo e somente\*\* o contexto|Respostas curtas para as dúvidas mais comuns na roça\.\s+Esta nota também serve)',
);
final _padraoRespostaPronta = RegExp(r'^\s*\*\*Resposta pronta:\*\*\s*$');

/// Remove seções meta (`## Instrução do sistema`, `## O que fica FORA desta
/// base`, `## Ligações`, mapas de navegação), linhas de meta-autoria do índice,
/// blockquotes `**Resposta pronta:**` e descarta seções de atualização que só
/// contenham listas puras de wikilinks.
String _removerSecoesMeta(String texto) {
  final linhas = texto.split('\n');
  final saida = <String>[];
  var pulando = false;
  var pulandoRespostaPronta = false;
  var bufferSecao = <String>[];
  var emSecaoSoLinks = false;

  void descarregarSecaoSoLinks() {
    if (!emSecaoSoLinks) return;
    final cabecalho = bufferSecao.first;
    final corpo = bufferSecao
        .sublist(1)
        .where((l) => !_padraoLinhaSoLink.hasMatch(l))
        .toList();
    if (corpo.any((l) => l.trim().isNotEmpty)) {
      saida
        ..add(cabecalho)
        ..addAll(corpo);
    }
    bufferSecao = <String>[];
    emSecaoSoLinks = false;
  }

  for (final linha in linhas) {
    if (linha.startsWith('## ')) {
      descarregarSecaoSoLinks();
      pulandoRespostaPronta = false;
      final titulo = linha.substring(3).trim().toLowerCase();
      if (_tituloComecaCom(titulo, _titulosSecoesRemovidas)) {
        pulando = true;
        continue;
      }
      pulando = false;
      if (_tituloComecaCom(titulo, _titulosSecoesSoLinks)) {
        emSecaoSoLinks = true;
        bufferSecao = <String>[linha];
        continue;
      }
    }
    if (pulando) {
      continue;
    }
    if (pulandoRespostaPronta) {
      if (linha.trim().isEmpty || linha.trimLeft().startsWith('>')) {
        continue;
      }
      pulandoRespostaPronta = false;
    }
    if (_padraoRespostaPronta.hasMatch(linha)) {
      pulandoRespostaPronta = true;
      continue;
    }
    if (_padraoLinhaMetaAutoria.hasMatch(linha)) {
      continue;
    }
    if (emSecaoSoLinks) {
      bufferSecao.add(linha);
    } else {
      saida.add(linha);
    }
  }
  descarregarSecaoSoLinks();
  return saida.join('\n');
}

final _padraoInicioCallout = RegExp(r'^>\s*\[![A-Za-z0-9_-]+\][+-]?\s*(.*)$');

/// Converte callouts do Obsidian (`> [!note] Título`) em texto simples sem
/// o marcador `[!...]` nem prefixo `>`.
String _converterCallouts(String texto) {
  final linhas = texto.split('\n');
  final saida = <String>[];
  var dentroCallout = false;

  for (final linha in linhas) {
    final inicio = _padraoInicioCallout.firstMatch(linha);
    if (inicio != null) {
      dentroCallout = true;
      final resto = (inicio.group(1) ?? '').trim();
      if (resto.isNotEmpty) {
        saida.add(resto);
      }
      continue;
    }
    if (dentroCallout && linha.startsWith('>')) {
      saida.add(linha.replaceFirst(RegExp(r'^>\s?'), ''));
      continue;
    }
    dentroCallout = false;
    saida.add(linha);
  }
  return saida.join('\n');
}

final _padraoEmbedWikilink = RegExp(r'!\[\[([^\]|]+)(?:\|([^\]]+))?\]\]');
final _padraoWikilinkComRotulo = RegExp(r'\[\[([^\]|]+)\|([^\]]+)\]\]');
final _padraoWikilinkSimples = RegExp(r'\[\[([^\]]+)\]\]');

/// Converte `[[Nome|Rótulo]]` em `Rótulo` e `[[Nome]]` em `Nome`, sem deixar
/// `[[` ou `]]` no manual exportado.
String _converterWikilinks(String texto) {
  var limpo = texto.replaceAllMapped(
    _padraoEmbedWikilink,
    (m) => (m.group(2) ?? m.group(1) ?? '').trim(),
  );
  limpo = limpo.replaceAllMapped(
    _padraoWikilinkComRotulo,
    (m) => (m.group(2) ?? '').trim(),
  );
  limpo = limpo.replaceAllMapped(
    _padraoWikilinkSimples,
    (m) => (m.group(1) ?? '').trim(),
  );
  return limpo.replaceAll('[[', '').replaceAll(']]', '');
}

String _limparEspacosELinhas(String texto) {
  final linhas = texto
      .split('\n')
      .map((l) => l.replaceFirst(RegExp(r'[ \t]+$'), ''))
      .toList();

  final normalizadas = <String>[];
  var ultimoFoiSeparador = true;
  for (final linha in linhas) {
    final ehSeparador = RegExp(r'^---+$').hasMatch(linha.trim());
    if (ehSeparador) {
      if (!ultimoFoiSeparador) {
        normalizadas.add('---');
        ultimoFoiSeparador = true;
      }
      continue;
    }
    if (linha.trim().isNotEmpty) {
      ultimoFoiSeparador = false;
    }
    normalizadas.add(linha);
  }
  while (normalizadas.isNotEmpty &&
      (normalizadas.last.trim().isEmpty ||
          RegExp(r'^---+$').hasMatch(normalizadas.last.trim()))) {
    normalizadas.removeLast();
  }
  return normalizadas
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .replaceAll(RegExp(r'(?:\n+---\n+){2,}'), '\n\n---\n\n')
      .trim();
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
