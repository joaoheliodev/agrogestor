/// O SystemAgro como app instalável (PWA) e a ligação com o APK do Android.
///
/// Online (com `--dominio`), o servidor entrega:
/// - `/manifest.webmanifest`: nome, ícones e cores do app; é o que faz o
///   navegador oferecer "Instalar app" (Android, PC) ou "Adicionar à Tela de
///   Início" (iPhone).
/// - `/sw.js`: o service worker, que guarda a tela do trabalhador (`/campo/`)
///   no aparelho para ela abrir mesmo sem sinal, desde a primeira vez.
///   Pedidos de dados (`/api/`, `/acao/`, entrar e sair) nunca passam pela
///   cópia guardada: vão sempre para o servidor.
/// - `/registrar-sw.js`: liga o service worker e mostra o botão "Instalar o
///   app" quando o navegador deixa.
/// - `/offline`: a página que aparece quando falta sinal numa tela que
///   precisa do servidor (o painel).
/// - `/.well-known/assetlinks.json`: prova ao Android que o APK é deste site
///   (sem ela o APK abre com a barra do navegador em cima).
library;

import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/web/arquivos_web.dart';
import 'package:caderno_fazenda/painel_web/ativos_painel.dart';
import 'package:caderno_fazenda/painel_web/logo.dart';

/// Dados do APK assinado, para o `assetlinks.json`.
///
/// [pacote] é o nome do pacote Android (ex.: `br.com.systemagro.app`) e
/// [impressoes] as impressões SHA-256 do certificado que assina o APK, no
/// formato `AA:BB:...` (o `deploy/apk/gerar_apk.sh` mostra no fim).
class ConfiguracaoApk {
  final String pacote;
  final List<String> impressoes;

  const ConfiguracaoApk({required this.pacote, required this.impressoes});

  /// Lê `APK_PACOTE` e `APK_SHA256` (várias separadas por vírgula) de
  /// [valores]. Devolve null se faltar algum ou se o formato estiver errado.
  static ConfiguracaoApk? deValores(Map<String, String> valores) {
    final pacote = valores['APK_PACOTE']?.trim() ?? '';
    final impressoes = [
      for (final parte in (valores['APK_SHA256'] ?? '').split(','))
        if (parte.trim().isNotEmpty) parte.trim().toUpperCase(),
    ];
    if (!RegExp(r'^[a-zA-Z][\w]*(\.[a-zA-Z][\w]*)+$').hasMatch(pacote) ||
        impressoes.isEmpty ||
        !impressoes.every(
          (i) => RegExp(r'^([0-9A-F]{2}:){31}[0-9A-F]{2}$').hasMatch(i),
        )) {
      return null;
    }
    return ConfiguracaoApk(pacote: pacote, impressoes: impressoes);
  }

  /// O conteúdo de `/.well-known/assetlinks.json`.
  String get assetLinks => jsonEncode([
    {
      'relation': ['delegate_permission/common.handle_all_urls'],
      'target': {
        'namespace': 'android_app',
        'package_name': pacote,
        'sha256_cert_fingerprints': impressoes,
      },
    },
  ]);
}

/// Cor das barras do app instalado: o verde da logo, que é também o do menu.
const corDoApp = '#1a3a2b';

/// Fundo da tela de abertura do app, igual ao fundo do ícone.
const corDaAbertura = '#f5f4ef';

/// Tags do `<head>` que ligam uma página ao app instalável.
const tagsDoAppInstalavel =
    '<link rel="manifest" href="/manifest.webmanifest">\n'
    '<meta name="theme-color" content="$corDoApp">\n'
    '<link rel="apple-touch-icon" href="/icones/icone-apple-180.png">\n'
    '<script src="/registrar-sw.js" defer></script>';

/// Põe as [tagsDoAppInstalavel] numa página pronta, antes do `</head>`.
String comAppInstalavel(String html) =>
    html.replaceFirst('</head>', '$tagsDoAppInstalavel\n</head>');

/// O manifesto do app.
const manifestoDoApp =
    '''
{
  "id": "/",
  "name": "SystemAgro - Caderno de Campo",
  "short_name": "SystemAgro",
  "description": "Anotar aplicações no campo, aprovar e acompanhar estoque, desperdício e compras da fazenda.",
  "lang": "pt-BR",
  "start_url": "/",
  "scope": "/",
  "display": "standalone",
  "orientation": "any",
  "background_color": "$corDaAbertura",
  "theme_color": "$corDoApp",
  "icons": [
    {"src": "/icones/icone-192.png", "sizes": "192x192", "type": "image/png"},
    {"src": "/icones/icone-512.png", "sizes": "512x512", "type": "image/png"},
    {"src": "/icones/icone-mascara-512.png", "sizes": "512x512", "type": "image/png", "purpose": "maskable"}
  ]
}
''';

/// O que o service worker guarda no aparelho ao ser instalado: tudo o que a
/// tela do funcionário e a página "sem conexão" precisam para abrir sem sinal.
final arquivosGuardadosNoAparelho = [
  '/offline',
  '/campo/',
  for (final arquivo in const ['campo.css', 'celular.js'])
    '/campo/${enderecoNoCelular(arquivo)}',
  for (final arquivo in const ['entrada.css', 'favicon.svg'])
    enderecoDoAtivo(arquivo),
  '/assets/cafezal.svg',
  for (final peso in const ['400', '700'])
    '/assets/fonts/atkinson-hyperlegible-next-latin-$peso-normal.woff2',
  '/registrar-sw.js',
  '/manifest.webmanifest',
  '/icones/icone-192.png',
];

const _modeloServiceWorker = r'''
// Service worker do SystemAgro. Gerado pelo servidor: não edite aqui.
const VERSAO = '__VERSAO__';
const CACHE = 'systemagro-' + VERSAO;
const GUARDADOS = __GUARDADOS__;
const AREA = '/__area-do-app';

self.addEventListener('install', (e) => {
  e.waitUntil(
    caches.open(CACHE)
      .then((c) => c.addAll(GUARDADOS.map((u) => new Request(u, { cache: 'reload' }))))
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys()
      .then((nomes) => Promise.all(nomes
        .filter((n) => n.startsWith('systemagro-') && n !== CACHE)
        .map((n) => caches.delete(n))))
      .then(() => self.clients.claim()),
  );
});

// Dados e ações vão sempre para o servidor, nunca para a cópia guardada.
function soPeloServidor(caminho) {
  return caminho.includes('/api/') || caminho.startsWith('/acao/') ||
    caminho === '/entrar' || caminho === '/sair' || caminho === '/sw.js' ||
    caminho.startsWith('/.well-known/');
}

self.addEventListener('fetch', (e) => {
  const pedido = e.request;
  if (pedido.method !== 'GET') return;
  const url = new URL(pedido.url);
  if (url.origin !== self.location.origin || soPeloServidor(url.pathname)) return;
  if (pedido.mode === 'navigate') {
    e.respondWith(abrirTela(pedido, url));
    return;
  }
  if (GUARDADOS.includes(url.pathname) || url.pathname.startsWith('/assets/') ||
      url.pathname.startsWith('/icones/')) {
    e.respondWith(guardadoOuServidor(pedido, url));
  }
});

async function lembrarArea(area) {
  const c = await caches.open(CACHE);
  await c.put(AREA, new Response(area));
}

async function ultimaArea() {
  const c = await caches.open(CACHE);
  const r = await c.match(AREA);
  return r ? r.text() : '';
}

function telaDoTrabalhador(caminho) {
  return caminho === '/campo/' || caminho === '/campo/index.html';
}

// Telas: tenta o servidor; sem sinal, abre a cópia da tela do trabalhador
// ou a página "sem conexão".
async function abrirTela(pedido, url) {
  try {
    const resposta = await fetch(pedido);
    const final = new URL(resposta.url || url.href);
    if (resposta.ok && telaDoTrabalhador(final.pathname)) {
      const c = await caches.open(CACHE);
      // Cópia "limpa": resposta que veio de um redirecionamento (de / para
      // /campo/) não pode ser usada depois para abrir uma tela.
      const copia = resposta.clone();
      await c.put('/campo/', new Response(await copia.blob(), {
        status: copia.status,
        statusText: copia.statusText,
        headers: copia.headers,
      }));
      await lembrarArea('campo');
    } else if (resposta.ok && !final.pathname.startsWith('/campo/') &&
        final.pathname !== '/entrar') {
      await lembrarArea('painel');
    }
    return resposta;
  } catch (erro) {
    const c = await caches.open(CACHE);
    if (telaDoTrabalhador(url.pathname)) {
      const tela = await c.match('/campo/');
      if (tela) return tela;
    }
    if (url.pathname === '/' && (await ultimaArea()) === 'campo') {
      return Response.redirect('/campo/', 302);
    }
    const semConexao = await c.match('/offline');
    return semConexao || new Response('Sem conexão com o servidor.', {
      status: 503,
      headers: { 'Content-Type': 'text/plain; charset=utf-8' },
    });
  }
}

// Arquivos do app: a cópia guardada abre na hora; o servidor atualiza a
// cópia por trás quando tem sinal.
async function guardadoOuServidor(pedido, url) {
  const c = await caches.open(CACHE);
  const guardado = await c.match(url.pathname);
  const doServidor = fetch(pedido)
    .then((r) => {
      if (r.ok) c.put(url.pathname, r.clone());
      return r;
    })
    .catch(() => guardado);
  return guardado || doServidor;
}
''';

/// Versão do app: muda quando muda uma tela, um arquivo fixo ou o service
/// worker, e aí o aparelho baixa a cópia nova sozinho e apaga a velha.
final versaoDoApp = versaoDoConteudo(
  utf8.encode(
    [
      _modeloServiceWorker,
      arquivoWeb('/')!.conteudo,
      ...arquivosGuardadosNoAparelho,
      versaoDosAtivos(),
      paginaSemConexao,
      scriptRegistrarApp,
      manifestoDoApp,
    ].join('\u0000'),
  ),
);

/// O service worker pronto, com a [versaoDoApp].
final serviceWorker = _modeloServiceWorker
    .replaceFirst('__VERSAO__', versaoDoApp)
    .replaceFirst('__GUARDADOS__', jsonEncode(arquivosGuardadosNoAparelho));

/// Liga o service worker e cuida do botão "Instalar o app".
///
/// Botões com `data-instalar` aparecem quando o navegador oferece instalar
/// (Chrome e Edge no Android e no PC). Elementos com `data-dica-iphone`
/// aparecem no iPhone, que só instala pelo "Compartilhar".
const scriptRegistrarApp = r'''
(function () {
  'use strict';
  if ('serviceWorker' in navigator) {
    window.addEventListener('load', function () {
      navigator.serviceWorker.register('/sw.js', { scope: '/' }).catch(function () {});
    });
  }
  var pedidoDeInstalar = null;
  function mostrar(seletor, sim) {
    document.querySelectorAll(seletor).forEach(function (el) { el.hidden = !sim; });
  }
  window.addEventListener('beforeinstallprompt', function (e) {
    e.preventDefault();
    pedidoDeInstalar = e;
    mostrar('[data-instalar]', true);
  });
  window.addEventListener('appinstalled', function () {
    pedidoDeInstalar = null;
    mostrar('[data-instalar]', false);
  });
  document.addEventListener('click', function (e) {
    var botao = e.target.closest ? e.target.closest('[data-instalar]') : null;
    if (!botao || !pedidoDeInstalar) return;
    pedidoDeInstalar.prompt();
    pedidoDeInstalar.userChoice.finally(function () {
      pedidoDeInstalar = null;
      mostrar('[data-instalar]', false);
    });
  });
  document.addEventListener('DOMContentLoaded', function () {
    var iphone = /iphone|ipad|ipod/i.test(navigator.userAgent);
    var instalado = window.navigator.standalone === true ||
      window.matchMedia('(display-mode: standalone)').matches;
    mostrar('[data-dica-iphone]', iphone && !instalado);
  });
})();
''';

/// Página "sem conexão" (guardada no aparelho pelo service worker), com a cara
/// da tela inicial.
final paginaSemConexao =
    '''<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="theme-color" content="$corDoApp">
<title>Sem conexão | SystemAgro</title>
<link rel="icon" type="image/svg+xml" href="${enderecoDoAtivo('favicon.svg')}">
<link rel="stylesheet" href="${enderecoDoAtivo('entrada.css')}">
</head>
<body class="porta">
<main class="porta__quadro">
<p class="porta__marca">${logoSystemAgro(classe: 'porta__sinal')} SystemAgro</p>
<h1 class="porta__titulo">Sem conexão</h1>
<p>Esta tela precisa de internet. Para anotar serviço, não: o que você anotar fica guardado no aparelho e vai sozinho quando o sinal voltar.</p>
<p class="porta__acoes">
<a class="porta__botao" href="/campo/">Anotar serviço</a>
<a class="porta__botao porta__botao--secundario" href="/">Tentar de novo</a>
</p>
</main>
</body>
</html>
''';

/// Arquivos do app instalável servidos pelo painel online. Devolve `true`
/// se respondeu o pedido.
Future<bool> tentarServirAppInstalavel(
  HttpRequest req, {
  ConfiguracaoApk? apk,
}) async {
  if (req.method != 'GET' && req.method != 'HEAD') {
    return false;
  }
  final (String? texto, ContentType? tipo) = switch (req.uri.path) {
    '/manifest.webmanifest' => (
      manifestoDoApp,
      ContentType('application', 'manifest+json', charset: 'utf-8'),
    ),
    '/sw.js' => (
      serviceWorker,
      ContentType('text', 'javascript', charset: 'utf-8'),
    ),
    '/registrar-sw.js' => (
      scriptRegistrarApp,
      ContentType('text', 'javascript', charset: 'utf-8'),
    ),
    '/offline' => (paginaSemConexao, ContentType.html),
    '/.well-known/assetlinks.json' when apk != null => (
      apk.assetLinks,
      ContentType.json,
    ),
    _ => (null, null),
  };
  if (texto == null || tipo == null) {
    return false;
  }
  final resposta = req.response;
  resposta.headers
    ..contentType = tipo
    ..set('X-Content-Type-Options', 'nosniff')
    // O service worker e o manifesto precisam vir sempre do servidor para o
    // aparelho perceber uma versão nova.
    ..set('Cache-Control', 'no-cache');
  if (req.method == 'GET') {
    resposta.write(texto);
  }
  await resposta.close();
  return true;
}
