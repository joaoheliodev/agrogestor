import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/ajuda/perfil_ajuda.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';

/// Endereço e modelo padrão da API da DeepSeek.
const endpointDeepSeekPadrao = 'https://api.deepseek.com/chat/completions';
const modeloDeepSeekPadrao = 'deepseek-flash';

/// Limite máximo da pergunta, contexto de tela e histórico aceitos pelo agente.
const tamanhoMaximoPergunta = 500;
const tamanhoMaximoContextoTela = 80;
const tamanhoMaximoMensagemHistorico = 600;
const maximoMensagensHistorico = 4;

final _padraoBlocoThink = RegExp(
  r'<think\b[^>]*>[\s\S]*?</think>',
  caseSensitive: false,
);
final _padraoThinkAberto = RegExp(
  r'<think\b[^>]*>[\s\S]*$',
  caseSensitive: false,
);
final _padraoFechamentoThink = RegExp(r'</think>', caseSensitive: false);
final _padraoEmbedWikilink = RegExp(r'!\[\[([^\]|]+)(?:\|([^\]]+))?\]\]');
final _padraoWikilinkComRotulo = RegExp(r'\[\[([^\]|]+)\|([^\]]+)\]\]');
final _padraoWikilinkSimples = RegExp(r'\[\[([^\]]+)\]\]');
final _padraoCercaCodigo = RegExp(r'```[^\n]*\n?');
final _padraoLinkMd = RegExp(r'\[([^\[\]\n]+)\]\(([^)\n]+)\)');
final _padraoBlockquoteMd = RegExp(r'^[ \t]*>[ \t]?', multiLine: true);
final _padraoCabecalhoMd = RegExp(r'^[ \t]*#{1,6}[ \t]+', multiLine: true);
final _padraoNegritoAsterisco = RegExp(r'\*\*([^\*\n]+?)\*\*');
final _padraoNegritoSublinhado = RegExp(r'__([^_\n]+?)__');
final _padraoTachadoMd = RegExp(r'~~([^~\n]+?)~~');
final _padraoItalicoAsterisco = RegExp(
  r'(?<!\w)\*([^\s\*](?:[^\*\n]*[^\s\*])?)\*(?!\w)',
);
final _padraoItalicoSublinhado = RegExp(
  r'(?<!\w)_([^\s_](?:[^_\n]*[^\s_])?)_(?!\w)',
);
final _padraoBrHtml = RegExp(r'<br\s*/?>', caseSensitive: false);
final _padraoTagHtmlComum = RegExp(
  r'</?(?:b|strong|i|em|u|s|del|code|pre|span|div|p|ul|ol|li|h[1-6]|table|thead|tbody|tr|th|td|blockquote|hr|small|mark|sup|sub)\b[^>]*>',
  caseSensitive: false,
);
final _padraoSeparadorTabelaMd = RegExp(r'^:?-{2,}:?$');
final _padraoListaMd = RegExp(r'^([ \t]*)[-*][ \t]+', multiLine: true);
final _padraoRegraHorizontal = RegExp(
  r'^[ \t]*[-*_]{3,}[ \t]*$',
  multiLine: true,
);

bool _ehLinhaSeparadorTabelaMd(String linha) {
  final aparada = linha.trim();
  if (!aparada.contains('|')) return false;
  final interna =
      aparada.startsWith('|') && aparada.endsWith('|') && aparada.length >= 2
      ? aparada.substring(1, aparada.length - 1)
      : aparada;
  final celulas = interna.split('|').map((c) => c.trim()).toList();
  return celulas.length >= 2 &&
      celulas.every((c) => c.isEmpty || _padraoSeparadorTabelaMd.hasMatch(c)) &&
      celulas.any((c) => _padraoSeparadorTabelaMd.hasMatch(c));
}

String _formatarLinhaTabelaMd(String linha) {
  final aparada = linha.trim();
  final interna =
      aparada.startsWith('|') && aparada.endsWith('|') && aparada.length >= 2
      ? aparada.substring(1, aparada.length - 1)
      : aparada;
  final preenchidas = interna
      .split('|')
      .map((c) => c.trim())
      .where((c) => c.isNotEmpty)
      .toList();
  return preenchidas.join(': ');
}

String _achatarTabelasMd(String texto) {
  final linhas = texto.split('\n');
  final saida = <String>[];
  var i = 0;

  while (i < linhas.length) {
    final aparada = linhas[i].trim();

    // Tabela com barras externas (`| a | b |`).
    if (aparada.startsWith('|') &&
        aparada.endsWith('|') &&
        aparada.length >= 2) {
      if (!_ehLinhaSeparadorTabelaMd(aparada)) {
        final formatada = _formatarLinhaTabelaMd(aparada);
        if (formatada.isNotEmpty) saida.add(formatada);
      }
      i++;
      continue;
    }

    // Tabela sem barras externas (`a | b` seguida de `--- | ---`).
    if (i + 1 < linhas.length &&
        aparada.contains('|') &&
        _ehLinhaSeparadorTabelaMd(linhas[i + 1])) {
      final cabecalho = _formatarLinhaTabelaMd(linhas[i]);
      if (cabecalho.isNotEmpty) saida.add(cabecalho);
      i += 2;
      while (i < linhas.length) {
        final prox = linhas[i].trim();
        if (prox.isEmpty || !prox.contains('|')) break;
        if (!_ehLinhaSeparadorTabelaMd(prox)) {
          final linhaFmt = _formatarLinhaTabelaMd(prox);
          if (linhaFmt.isNotEmpty) saida.add(linhaFmt);
        }
        i++;
      }
      continue;
    }

    saida.add(linhas[i]);
    i++;
  }
  return saida.join('\n');
}

/// Sanitiza a resposta da IA para exibição segura em `textContent` puro.
///
/// Remove blocos `<think>...</think>` (inclusive truncados), converte
/// wikilinks `[[Nota|Rótulo]]`/`[[Nota]]` e links `[rótulo](url)`, achata
/// tabelas Markdown (`| a | b |` -> `a: b`), remove blockquotes (`> `),
/// marcadores Markdown (`**`, `__`, `*itálico*`, `_itálico_`, `` ` ``, `#`)
/// e normaliza listas e linhas em branco sem afetar números como `1,5 L`,
/// contas como `2 * 3`, identificadores `snake_case` ou passos numerados.
String limparRespostaAjuda(String bruto) {
  var texto = bruto.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  texto = texto.replaceAll(_padraoBlocoThink, '');
  texto = texto.replaceAll(_padraoThinkAberto, '');
  texto = texto.replaceAll(_padraoFechamentoThink, '');

  texto = texto.replaceAllMapped(
    _padraoEmbedWikilink,
    (m) => (m.group(2) ?? m.group(1) ?? '').trim(),
  );
  texto = texto.replaceAllMapped(
    _padraoWikilinkComRotulo,
    (m) => (m.group(2) ?? '').trim(),
  );
  texto = texto.replaceAllMapped(
    _padraoWikilinkSimples,
    (m) => (m.group(1) ?? '').trim(),
  );
  texto = texto.replaceAll('[[', '').replaceAll(']]', '');
  texto = texto.replaceAllMapped(
    _padraoLinkMd,
    (m) => (m.group(1) ?? '').trim(),
  );

  texto = texto.replaceAll(_padraoBrHtml, '\n');
  texto = texto.replaceAll(_padraoTagHtmlComum, '');
  texto = texto.replaceAll(_padraoCercaCodigo, '');
  texto = texto.replaceAll('`', '');
  texto = texto.replaceAll(_padraoBlockquoteMd, '');
  texto = _achatarTabelasMd(texto);
  texto = texto.replaceAll(_padraoCabecalhoMd, '');
  texto = texto.replaceAllMapped(_padraoTachadoMd, (m) => m.group(1) ?? '');
  texto = texto.replaceAllMapped(
    _padraoNegritoAsterisco,
    (m) => m.group(1) ?? '',
  );
  texto = texto.replaceAllMapped(
    _padraoNegritoSublinhado,
    (m) => m.group(1) ?? '',
  );
  texto = texto.replaceAllMapped(
    _padraoItalicoAsterisco,
    (m) => m.group(1) ?? '',
  );
  // Segunda passada para negrito envolvendo itálico (`**Use *Produto* aqui**`).
  texto = texto.replaceAllMapped(
    _padraoNegritoAsterisco,
    (m) => m.group(1) ?? '',
  );
  texto = texto.replaceAllMapped(
    _padraoItalicoSublinhado,
    (m) => m.group(1) ?? '',
  );
  texto = texto.replaceAll(_padraoRegraHorizontal, '');
  texto = texto.replaceAllMapped(_padraoListaMd, (m) => '${m.group(1)}• ');

  texto = texto
      .split('\n')
      .map((l) => l.replaceFirst(RegExp(r'[ \t]+$'), ''))
      .join('\n');
  return texto.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

const _rotulosContextoTela = <String, String>{
  'meus': 'aba Meus lançamentos',
  'ajuda': 'aba Ajuda',
  'nova_aplicacao': 'tela de anotar aplicação com produto',
  'novo_servico': 'tela de anotar serviço',
  'servico_producao': 'tela de anotar serviço com contagem de produção',
  'cadastros_campo': 'parte Cadastros da tela Aprovações do campo',
  'fila_aprovacoes': 'parte Aprovações da tela Aprovações do campo',
};

String _sanitizarContextoTela(String? contextoTela) {
  if (contextoTela == null) return '';
  final limpo = contextoTela
      .replaceAll(RegExp(r'[\r\n\t\x00-\x1F\x7F]+'), ' ')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();
  if (limpo.isEmpty) return '';
  final traduzido = _traduzirContextoTela(limpo);
  return traduzido.length > tamanhoMaximoContextoTela
      ? traduzido.substring(0, tamanhoMaximoContextoTela).trim()
      : traduzido;
}

String _traduzirContextoTela(String limpo) {
  final direto = _rotulosContextoTela[limpo];
  if (direto != null) return direto;
  if (limpo.endsWith('_producao') &&
      RegExp(r'^[a-z0-9_]+_producao$').hasMatch(limpo)) {
    final servico = limpo
        .substring(0, limpo.length - '_producao'.length)
        .replaceAll('_', ' ')
        .trim();
    if (servico.isNotEmpty) {
      return 'tela de anotar $servico com contagem de produção';
    }
  }
  return limpo;
}

/// Resposta crua de uma chamada HTTP POST (injetável nos testes).
class RespostaHttpAjuda {
  final int status;
  final String corpo;

  const RespostaHttpAjuda(this.status, this.corpo);
}

/// Função HTTP usada pelo [AgenteAjuda].
typedef EnviarPostAjuda = Future<RespostaHttpAjuda> Function(
  Uri url,
  Map<String, String> cabecalhos,
  String corpoJson,
);

/// Uma mensagem curta do histórico enviada pelo navegador (append-only).
class MensagemHistoricoAjuda {
  final String papel;
  final String texto;

  const MensagemHistoricoAjuda(this.papel, this.texto);

  Map<String, String> toJson() => {'role': papel, 'content': texto};
}

/// Resultado pronto para devolver em JSON à tela do celular ou do painel.
class RespostaAgenteAjuda {
  final String texto;
  final bool usouIa;
  final bool cacheHit;
  final String? aviso;

  const RespostaAgenteAjuda({
    required this.texto,
    required this.usouIa,
    this.cacheHit = false,
    this.aviso,
  });

  Map<String, Object?> toJson() => {
    'resposta': texto,
    'usouIa': usouIa,
    'cacheHit': cacheHit,
    if (aviso != null) 'aviso': aviso,
  };
}

/// Configuração da chamada à API da DeepSeek (sempre vinda do ambiente ou
/// `.env`, nunca gravada no repositório ou nas notas).
class ConfiguracaoDeepSeek {
  final String? apiKey;
  final String modelo;
  final Uri endpoint;
  final Duration timeout;

  const ConfiguracaoDeepSeek({
    this.apiKey,
    this.modelo = modeloDeepSeekPadrao,
    required this.endpoint,
    this.timeout = const Duration(seconds: 20),
  });

  bool get ativa => apiKey != null && apiKey!.trim().isNotEmpty;

  /// Carrega de `Platform.environment` (prioridade) ou do arquivo `.env`.
  factory ConfiguracaoDeepSeek.doAmbiente({
    Map<String, String>? ambiente,
    String caminhoEnv = '.env',
  }) {
    final env = ambiente ?? Platform.environment;
    final doArquivo = <String, String>{};
    if (ambiente == null) {
      final arquivo = File(caminhoEnv);
      if (arquivo.existsSync()) {
        doArquivo.addAll(lerArquivoEnv(arquivo.readAsStringSync()));
      }
    }
    String? ler(String chave) {
      final a = env[chave]?.trim();
      if (a != null && a.isNotEmpty) return a;
      final b = doArquivo[chave]?.trim();
      if (b != null && b.isNotEmpty) return b;
      return null;
    }

    final endpointTexto = ler('DEEPSEEK_ENDPOINT') ?? endpointDeepSeekPadrao;
    final endpoint =
        Uri.tryParse(endpointTexto) ?? Uri.parse(endpointDeepSeekPadrao);
    return ConfiguracaoDeepSeek(
      apiKey: ler('DEEPSEEK_API_KEY'),
      modelo: ler('DEEPSEEK_MODEL') ?? modeloDeepSeekPadrao,
      endpoint: endpoint,
    );
  }
}

/// Agente de ajuda apoiado na API da DeepSeek com:
/// - separação estrita de perfil ([PerfilAjuda.trabalhador] vs
///   [PerfilAjuda.administrador]);
/// - prefixo fixo para aproveitar o cache automático de contexto da DeepSeek;
/// - limite simples de perguntas por usuário (protege o saldo);
/// - fallback educado para o FAQ offline quando não há chave ou rede.
class AgenteAjuda {
  final ConfiguracaoDeepSeek configuracao;
  final EnviarPostAjuda _enviarPost;
  final DateTime Function() _agora;
  final int limitePorMinuto;
  final int limitePorHora;

  final Map<String, List<DateTime>> _chamadasPorChave = {};

  AgenteAjuda({
    ConfiguracaoDeepSeek? configuracao,
    EnviarPostAjuda? enviarPost,
    DateTime Function()? agora,
    this.limitePorMinuto = 10,
    this.limitePorHora = 60,
  }) : configuracao =
           configuracao ??
           ConfiguracaoDeepSeek(endpoint: Uri.parse(endpointDeepSeekPadrao)),
       _enviarPost = enviarPost ?? _postPadrao,
       _agora = agora ?? DateTime.now;

  /// Agente sem chave (modo FAQ-only, padrão em testes).
  factory AgenteAjuda.semChave() => AgenteAjuda(
    configuracao: ConfiguracaoDeepSeek(
      endpoint: Uri.parse(endpointDeepSeekPadrao),
    ),
  );

  /// Agente configurado a partir das variáveis de ambiente / `.env`.
  factory AgenteAjuda.doAmbiente() =>
      AgenteAjuda(configuracao: ConfiguracaoDeepSeek.doAmbiente());

  bool get ativo => configuracao.ativa;

  /// Valida, limita e responde a [pergunta] usando somente o manual do
  /// [perfil] informado.
  ///
  /// Quando [contextoTela] é informado, é anexado apenas na mensagem `user`
  /// (nunca em `system`) para preservar o cache de prefixo da DeepSeek.
  Future<RespostaAgenteAjuda> responder({
    required PerfilAjuda perfil,
    required String pergunta,
    required String chaveUsuario,
    List<MensagemHistoricoAjuda> historico = const [],
    String? contextoTela,
  }) async {
    final limpa = pergunta.trim();
    if (limpa.isEmpty) {
      throw const FormatException('Escreva a sua dúvida antes de enviar.');
    }
    if (limpa.length > tamanhoMaximoPergunta) {
      throw const FormatException(
        'A pergunta está grande demais. Resuma em até $tamanhoMaximoPergunta '
        'caracteres.',
      );
    }

    if (!ativo) {
      final complemento = perfil == PerfilAjuda.trabalhador
          ? 'Use as perguntas rápidas desta tela ou fale com o administrador.'
          : 'Use as perguntas rápidas desta tela.';
      return RespostaAgenteAjuda(
        texto:
            'O ajudante com IA ainda não está ativado neste servidor. '
            '$complemento',
        usouIa: false,
        aviso: 'sem_chave',
      );
    }

    if (!_permitirChamada('${perfil.codigo}:$chaveUsuario')) {
      return const RespostaAgenteAjuda(
        texto:
            'Muitas perguntas seguidas. Aguarde um minuto e tente de novo, '
            'ou veja as perguntas rápidas acima.',
        usouIa: false,
        aviso: 'limite',
      );
    }

    final telaLimpa = _sanitizarContextoTela(contextoTela);
    final mensagemUsuario = telaLimpa.isEmpty
        ? limpa
        : '[Tela atual: $telaLimpa]\n$limpa';

    final mensagens = <Map<String, String>>[
      {'role': 'system', 'content': perfil.promptSistema},
      for (final m in _limparHistorico(historico)) m.toJson(),
      {'role': 'user', 'content': mensagemUsuario},
    ];

    final payload = jsonEncode({
      'model': configuracao.modelo,
      'messages': mensagens,
      'stream': false,
      'temperature': 0.15,
      'max_tokens': 700,
    });

    try {
      final resposta = await _enviarPost(configuracao.endpoint, {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${configuracao.apiKey!.trim()}',
      }, payload).timeout(configuracao.timeout);

      if (resposta.status != 200) {
        RegistroErros.registrar(
          'agente ajuda deepseek',
          'http_${resposta.status}',
        );
        return RespostaAgenteAjuda(
          texto:
              'Não consegui consultar o ajudante agora. Use as perguntas '
              'rápidas acima ou tente de novo em instantes.',
          usouIa: false,
          aviso: 'http_${resposta.status}',
        );
      }

      final lido = jsonDecode(resposta.corpo);
      if (lido is! Map) {
        throw const FormatException('Resposta inesperada da API.');
      }
      final escolhas = lido['choices'];
      final primeira = escolhas is List && escolhas.isNotEmpty
          ? escolhas.first
          : null;
      final msg = primeira is Map ? primeira['message'] : null;
      final conteudo = msg is Map ? msg['content'] : null;
      final textoLimpo = conteudo is String
          ? limparRespostaAjuda(conteudo)
          : '';
      if (textoLimpo.isEmpty) {
        return const RespostaAgenteAjuda(
          texto:
              'O ajudante devolveu uma resposta vazia. Tente perguntar de '
              'outro jeito ou veja as perguntas rápidas acima.',
          usouIa: false,
          aviso: 'resposta_vazia',
        );
      }

      final uso = lido['usage'];
      final cacheTokens = uso is Map ? uso['prompt_cache_hit_tokens'] : null;
      final cacheHit = cacheTokens is num && cacheTokens > 0;

      return RespostaAgenteAjuda(
        texto: textoLimpo,
        usouIa: true,
        cacheHit: cacheHit,
      );
    } on TimeoutException {
      return const RespostaAgenteAjuda(
        texto:
            'O ajudante demorou para responder (internet lenta?). Use as '
            'perguntas rápidas acima ou tente de novo.',
        usouIa: false,
        aviso: 'timeout',
      );
    } catch (erro) {
      RegistroErros.registrar(
        'agente ajuda deepseek',
        erro.runtimeType.toString(),
      );
      return const RespostaAgenteAjuda(
        texto:
            'Não foi possível falar com o ajudante agora. Confira a internet '
            'ou use as perguntas rápidas acima.',
        usouIa: false,
        aviso: 'erro_rede',
      );
    }
  }

  /// Lê com segurança o campo `historico` vindo de um JSON externo.
  static List<MensagemHistoricoAjuda> lerHistoricoJson(Object? bruto) {
    if (bruto is! List) {
      return const [];
    }
    final itens = <MensagemHistoricoAjuda>[];
    for (final e in bruto) {
      if (e is! Map) continue;
      final papel = (e['papel'] ?? e['role'])?.toString().trim();
      final texto = (e['texto'] ?? e['content'])?.toString().trim();
      if ((papel == 'user' || papel == 'assistant') &&
          texto != null &&
          texto.isNotEmpty) {
        itens.add(MensagemHistoricoAjuda(papel!, texto));
      }
    }
    return itens;
  }

  List<MensagemHistoricoAjuda> _limparHistorico(
    List<MensagemHistoricoAjuda> historico,
  ) {
    final validos = <MensagemHistoricoAjuda>[];
    for (final m in historico) {
      if (m.papel != 'user' && m.papel != 'assistant') continue;
      final t = m.texto.trim();
      if (t.isEmpty) continue;
      final cortado = t.length > tamanhoMaximoMensagemHistorico
          ? t.substring(0, tamanhoMaximoMensagemHistorico)
          : t;
      validos.add(MensagemHistoricoAjuda(m.papel, cortado));
    }
    if (validos.length <= maximoMensagensHistorico) {
      return validos;
    }
    return validos.sublist(validos.length - maximoMensagensHistorico);
  }

  bool _permitirChamada(String chave) {
    final agora = _agora();
    final limiteHora = agora.subtract(const Duration(hours: 1));
    final limiteMinuto = agora.subtract(const Duration(minutes: 1));
    final registro = (_chamadasPorChave[chave] ?? const <DateTime>[])
        .where((t) => t.isAfter(limiteHora))
        .toList();
    final noMinuto = registro.where((t) => t.isAfter(limiteMinuto)).length;
    if (noMinuto >= limitePorMinuto || registro.length >= limitePorHora) {
      _chamadasPorChave[chave] = registro;
      return false;
    }
    registro.add(agora);
    _chamadasPorChave[chave] = registro;
    return true;
  }

  static Future<RespostaHttpAjuda> _postPadrao(
    Uri url,
    Map<String, String> cabecalhos,
    String corpoJson,
  ) async {
    final cliente = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await cliente.postUrl(url);
      cabecalhos.forEach(req.headers.set);
      final bytes = utf8.encode(corpoJson);
      req.headers.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close();
      final texto = await utf8.decoder.bind(res).join();
      return RespostaHttpAjuda(res.statusCode, texto);
    } finally {
      cliente.close(force: true);
    }
  }
}
