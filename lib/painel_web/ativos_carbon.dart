import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:caderno_fazenda/config/variaveis_ambiente.dart';

/// Entrega estática offline dos arquivos CSS, JS, ícone e fontes IBM Plex do
/// IBM Carbon Design System a partir de `lib/painel_web/assets/`.
///
/// Usa whitelist explícita de caminhos para impedir traversal e evitar leitura
/// de arquivos arbitrários do disco.
final Map<String, ({String arquivo, String contentType})> _ativosPermitidos = {
  '/assets/carbon.min.css': (
    arquivo: 'carbon.min.css',
    contentType: 'text/css; charset=utf-8',
  ),
  '/assets/caderno-carbon.css': (
    arquivo: 'caderno-carbon.css',
    contentType: 'text/css; charset=utf-8',
  ),
  '/assets/ui-shell.js': (
    arquivo: 'ui-shell.js',
    contentType: 'application/javascript; charset=utf-8',
  ),
  '/assets/menu-mais.css': (
    arquivo: 'menu-mais.css',
    contentType: 'text/css; charset=utf-8',
  ),
  '/assets/menu-mais.js': (
    arquivo: 'menu-mais.js',
    contentType: 'application/javascript; charset=utf-8',
  ),
  '/assets/entrada.css': (
    arquivo: 'entrada.css',
    contentType: 'text/css; charset=utf-8',
  ),
  '/icones/icone-192.png': (
    arquivo: 'icones/icone-192.png',
    contentType: 'image/png',
  ),
  '/icones/icone-512.png': (
    arquivo: 'icones/icone-512.png',
    contentType: 'image/png',
  ),
  '/icones/icone-mascara-512.png': (
    arquivo: 'icones/icone-mascara-512.png',
    contentType: 'image/png',
  ),
  '/icones/icone-apple-180.png': (
    arquivo: 'icones/icone-apple-180.png',
    contentType: 'image/png',
  ),
  '/assets/favicon.svg': (
    arquivo: 'favicon.svg',
    contentType: 'image/svg+xml; charset=utf-8',
  ),
  '/favicon.svg': (
    arquivo: 'favicon.svg',
    contentType: 'image/svg+xml; charset=utf-8',
  ),
  '/favicon.ico': (
    arquivo: 'favicon.svg',
    contentType: 'image/svg+xml; charset=utf-8',
  ),
  '/assets/fonts/atkinson-hyperlegible-next-latin-400-normal.woff2': (
    arquivo: 'fonts/atkinson-hyperlegible-next-latin-400-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/atkinson-hyperlegible-next-latin-700-normal.woff2': (
    arquivo: 'fonts/atkinson-hyperlegible-next-latin-700-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/atkinson-hyperlegible-next-latin-ext-400-normal.woff2': (
    arquivo: 'fonts/atkinson-hyperlegible-next-latin-ext-400-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/atkinson-hyperlegible-next-latin-ext-700-normal.woff2': (
    arquivo: 'fonts/atkinson-hyperlegible-next-latin-ext-700-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-sans-latin-400-normal.woff2': (
    arquivo: 'fonts/ibm-plex-sans-latin-400-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-sans-latin-500-normal.woff2': (
    arquivo: 'fonts/ibm-plex-sans-latin-500-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-sans-latin-600-normal.woff2': (
    arquivo: 'fonts/ibm-plex-sans-latin-600-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-sans-latin-700-normal.woff2': (
    arquivo: 'fonts/ibm-plex-sans-latin-700-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-sans-latin-ext-400-normal.woff2': (
    arquivo: 'fonts/ibm-plex-sans-latin-ext-400-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-sans-latin-ext-500-normal.woff2': (
    arquivo: 'fonts/ibm-plex-sans-latin-ext-500-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-sans-latin-ext-600-normal.woff2': (
    arquivo: 'fonts/ibm-plex-sans-latin-ext-600-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-sans-latin-ext-700-normal.woff2': (
    arquivo: 'fonts/ibm-plex-sans-latin-ext-700-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-mono-latin-400-normal.woff2': (
    arquivo: 'fonts/ibm-plex-mono-latin-400-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-mono-latin-600-normal.woff2': (
    arquivo: 'fonts/ibm-plex-mono-latin-600-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-mono-latin-ext-400-normal.woff2': (
    arquivo: 'fonts/ibm-plex-mono-latin-ext-400-normal.woff2',
    contentType: 'font/woff2',
  ),
  '/assets/fonts/ibm-plex-mono-latin-ext-600-normal.woff2': (
    arquivo: 'fonts/ibm-plex-mono-latin-ext-600-normal.woff2',
    contentType: 'font/woff2',
  ),
};

final Map<String, Uint8List> _cacheAtivos = {};

/// Tenta responder uma requisição `GET` ou `HEAD` com um ativo local do Carbon.
///
/// Retorna `true` se o [caminho] pertence aos ativos estáticos e a resposta
/// já foi enviada (sem fechar ou após escrever os bytes).
Future<bool> tentarServirAtivoCarbon(HttpRequest req, String caminho) async {
  if (req.method != 'GET' && req.method != 'HEAD') {
    return false;
  }
  final spec = _ativosPermitidos[caminho];
  if (spec == null) {
    return false;
  }

  final bytes = await _lerBytesAtivo(spec.arquivo);
  if (bytes == null) {
    req.response.statusCode = HttpStatus.notFound;
    await req.response.close();
    return true;
  }

  req.response.statusCode = HttpStatus.ok;
  req.response.headers.set(HttpHeaders.contentTypeHeader, spec.contentType);
  req.response.headers.set(
    HttpHeaders.cacheControlHeader,
    'public, max-age=0, must-revalidate',
  );
  req.response.headers.contentLength = bytes.length;
  if (req.method == 'GET') {
    req.response.add(bytes);
  }
  await req.response.close();
  return true;
}

Future<Uint8List?> _lerBytesAtivo(String arquivoRelativo) async {
  final emCache = _cacheAtivos[arquivoRelativo];
  if (emCache != null) {
    return emCache;
  }

  final resolvido = await Isolate.resolvePackageUri(
    Uri.parse('package:caderno_fazenda/painel_web/assets/$arquivoRelativo'),
  );
  final candidatos = <File>[
    if (resolvido != null && resolvido.scheme == 'file')
      File.fromUri(resolvido),
    File('lib/painel_web/assets/$arquivoRelativo'),
    // Programa compilado no servidor (/opt/systemagro): os arquivos ficam
    // na pasta `assets` ao lado dele, ou onde SYSTEMAGRO_ASSETS mandar.
    if (lerVariavelSystemAgro(Platform.environment, 'ASSETS') case final pasta?)
      File('$pasta/$arquivoRelativo'),
    File(
      '${File(Platform.resolvedExecutable).parent.path}/assets/'
      '$arquivoRelativo',
    ),
  ];

  for (final file in candidatos) {
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      _cacheAtivos[arquivoRelativo] = bytes;
      return bytes;
    }
  }
  return null;
}
