import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:caderno_fazenda/config/variaveis_ambiente.dart';
import 'package:crypto/crypto.dart';

/// Entrega dos arquivos fixos do sistema (CSS, JavaScript, imagens e a letra
/// Atkinson Hyperlegible Next) a partir de `lib/painel_web/assets/`. Tudo sai
/// do próprio servidor: nenhuma tela depende de outro site.
///
/// Só sai o que está nesta lista: assim um endereço inventado não chega a
/// nenhum outro arquivo do disco.
final Map<String, ({String arquivo, String tipo})> _ativosPermitidos = {
  for (final folha in const ['painel.css', 'entrada.css'])
    '/assets/$folha': (arquivo: folha, tipo: 'text/css; charset=utf-8'),
  for (final script in const ['ui-shell.js', 'compras.js'])
    '/assets/$script': (
      arquivo: script,
      tipo: 'application/javascript; charset=utf-8',
    ),
  for (final desenho in const ['cafezal.svg', 'logo.svg', 'favicon.svg'])
    '/assets/$desenho': (
      arquivo: desenho,
      tipo: 'image/svg+xml; charset=utf-8',
    ),
  for (final caminho in const ['/favicon.svg', '/favicon.ico'])
    caminho: (arquivo: 'favicon.svg', tipo: 'image/svg+xml; charset=utf-8'),
  for (final icone in const [
    'icone-192.png',
    'icone-512.png',
    'icone-mascara-512.png',
    'icone-apple-180.png',
  ])
    '/icones/$icone': (arquivo: 'icones/$icone', tipo: 'image/png'),
  for (final letra in const [
    'latin-400',
    'latin-700',
    'latin-ext-400',
    'latin-ext-700',
  ])
    '/assets/fonts/atkinson-hyperlegible-next-$letra-normal.woff2': (
      arquivo: 'fonts/atkinson-hyperlegible-next-$letra-normal.woff2',
      tipo: 'font/woff2',
    ),
};

/// `/assets/painel.1a2b3c4d.css`: o arquivo com a versão no nome.
final _comVersao = RegExp(r'^(.*/[a-z-]+)\.([0-9a-f]{8})(\.[a-z]+)$');

typedef _Ativo = ({Uint8List bytes, String versao});

final Map<String, _Ativo> _lidos = {};

/// A versão de um conteúdo, para pôr no endereço do arquivo: mudou uma letra,
/// mudou a versão.
String versaoDoConteudo(List<int> bytes) =>
    sha256.convert(bytes).toString().substring(0, 8);

/// `painel.css` com a versão `1a2b3c4d` vira `painel.1a2b3c4d.css`.
String nomeComVersao(String arquivo, String versao) {
  final ponto = arquivo.lastIndexOf('.');
  return '${arquivo.substring(0, ponto)}.$versao${arquivo.substring(ponto)}';
}

/// O contrário de [nomeComVersao], a partir do caminho pedido.
({String semVersao, String? versao}) separarVersao(String caminho) {
  final partes = _comVersao.firstMatch(caminho);
  return partes == null
      ? (semVersao: caminho, versao: null)
      : (
          semVersao: '${partes.group(1)}${partes.group(3)}',
          versao: partes.group(2),
        );
}

/// A versão de todos os arquivos fixos juntos: muda quando qualquer um muda.
String versaoDosAtivos() => versaoDoConteudo([
  for (final ativo in _ativosPermitidos.values)
    ...?_ler(ativo.arquivo)?.versao.codeUnits,
]);

/// O endereço de um arquivo de `assets/` para pôr numa página, com a versão
/// dele no nome (ex.: `/assets/painel.1a2b3c4d.css`).
///
/// Sem isso, depois de publicar, a página nova abria com o estilo velho que
/// ficou guardado no aparelho. Com a versão no nome, cada página pede o
/// arquivo com que foi feita, e ele pode ficar guardado para sempre.
String enderecoDoAtivo(String arquivo) {
  final versao = _ler(arquivo)?.versao;
  return '/assets/${versao == null ? arquivo : nomeComVersao(arquivo, versao)}';
}

/// O conteúdo de um arquivo de `assets/`, para o programa usar (a letra do
/// PDF). Pela internet ele só sai se estiver na lista lá de cima.
Uint8List lerAtivo(String arquivo) =>
    _ler(arquivo)?.bytes ??
    (throw StateError('Falta o arquivo $arquivo na pasta assets'));

/// Tenta responder um pedido `GET` ou `HEAD` com um arquivo fixo.
///
/// Devolve `true` se o [caminho] é de um deles e a resposta já foi enviada.
Future<bool> tentarServirAtivo(HttpRequest req, String caminho) async {
  if (req.method != 'GET' && req.method != 'HEAD') {
    return false;
  }
  final (:semVersao, :versao) = separarVersao(caminho);
  final permitido = _ativosPermitidos[semVersao];
  if (permitido == null) {
    return false;
  }

  final resposta = req.response;
  final ativo = _ler(permitido.arquivo);
  if (ativo == null) {
    resposta.statusCode = HttpStatus.notFound;
    await resposta.close();
    return true;
  }

  final etiqueta = '"${ativo.versao}"';
  resposta.headers
    ..set(HttpHeaders.contentTypeHeader, permitido.tipo)
    ..set('X-Content-Type-Options', 'nosniff')
    ..set(HttpHeaders.etagHeader, etiqueta)
    ..set(HttpHeaders.cacheControlHeader, switch (versao) {
      // Página aberta antes de publicar pedindo a versão antiga: recebe a
      // nova, que não pode ficar guardada com o nome da outra.
      final pedida? when pedida != ativo.versao => 'no-store',
      != null => 'public, max-age=31536000, immutable',
      _ when semVersao.startsWith('/assets/fonts/') =>
        'public, max-age=31536000, immutable',
      _ => 'public, max-age=0, must-revalidate',
    });
  if (req.headers.value(HttpHeaders.ifNoneMatchHeader) == etiqueta) {
    resposta.statusCode = HttpStatus.notModified;
    await resposta.close();
    return true;
  }
  resposta.headers.contentLength = ativo.bytes.length;
  if (req.method == 'GET') {
    resposta.add(ativo.bytes);
  }
  await resposta.close();
  return true;
}

_Ativo? _ler(String arquivo) {
  final guardado = _lidos[arquivo];
  if (guardado != null) {
    return guardado;
  }
  final noPacote = Isolate.resolvePackageUriSync(
    Uri.parse('package:caderno_fazenda/painel_web/assets/$arquivo'),
  );
  final candidatos = [
    if (noPacote != null && noPacote.scheme == 'file') File.fromUri(noPacote),
    File('lib/painel_web/assets/$arquivo'),
    // Programa compilado no servidor (/opt/systemagro): os arquivos ficam
    // na pasta `assets` ao lado dele, ou onde SYSTEMAGRO_ASSETS mandar.
    if (lerVariavelSystemAgro(Platform.environment, 'ASSETS') case final pasta?)
      File('$pasta/$arquivo'),
    File('${File(Platform.resolvedExecutable).parent.path}/assets/$arquivo'),
  ];
  for (final candidato in candidatos) {
    if (candidato.existsSync()) {
      final bytes = candidato.readAsBytesSync();
      return _lidos[arquivo] = (bytes: bytes, versao: versaoDoConteudo(bytes));
    }
  }
  return null;
}
