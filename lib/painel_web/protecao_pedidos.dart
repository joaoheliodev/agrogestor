/// Proteção do painel contra páginas de outros sites.
///
/// No computador do escritório o painel só escuta em 127.0.0.1 e não tem
/// login; online (atrás do Caddy, com `--dominio`) ele tem login, mas o
/// navegador de quem usa o painel visita outros sites do mesmo jeito. Sem esta
/// conferência, uma página qualquer podia ter um formulário escondido que
/// manda `POST http://127.0.0.1:8080/acao/...` (trocar PIN de trabalhador,
/// aprovar lançamento, apagar compra), ou apontar um domínio dela para
/// 127.0.0.1 e ler as telas ("DNS rebinding").
library;

import 'dart:io';

/// Nomes pelos quais o próprio computador abre o painel.
const nomesLocaisDoPainel = {'127.0.0.1', 'localhost', '::1'};

/// Devolve o motivo para recusar o pedido, ou `null` se ele pode seguir.
///
/// - [host]: cabeçalho `Host`. Quando o painel escuta só no próprio
///   computador ([soLocal]), ele precisa ser um dos [nomesLocaisDoPainel] ou
///   um dos [dominios] (online, o Caddy repassa o `Host` do endereço
///   público, por exemplo `fazenda.duckdns.org`). Com [dominios], pedido sem
///   `Host` também é recusado.
/// - [origem]: cabeçalho `Origin`. Em pedido que muda dados (tudo que não é
///   GET/HEAD/OPTIONS) precisa ser o próprio painel. O navegador sempre manda
///   `Origin` nesses pedidos; o curl e os testes não mandam e passam.
/// - [secFetchSite]: cabeçalho `Sec-Fetch-Site`, que os navegadores novos
///   mandam: `cross-site` e `same-site` (outra porta) são recusados.
String? motivoParaRecusarPedido({
  required String metodo,
  required bool soLocal,
  Set<String> dominios = const {},
  String? host,
  String? origem,
  String? secFetchSite,
}) {
  if (dominios.isNotEmpty && host == null) {
    return 'pedido sem o endereço do site';
  }
  if ((soLocal || dominios.isNotEmpty) && host != null) {
    final nome = Uri.tryParse('http://$host')?.host.toLowerCase();
    final aceitos = {
      ...nomesLocaisDoPainel,
      for (final d in dominios) d.toLowerCase(),
    };
    if (nome == null || !aceitos.contains(nome)) {
      return 'endereço "$host" não é deste painel';
    }
  }
  final soLeitura = const {'GET', 'HEAD', 'OPTIONS'}.contains(metodo);
  if (soLeitura) {
    return null;
  }
  if (secFetchSite != null &&
      secFetchSite != 'same-origin' &&
      secFetchSite != 'none') {
    return 'pedido feito por outro site ($secFetchSite)';
  }
  if (origem != null) {
    final uri = Uri.tryParse(origem);
    final mesmoEndereco =
        uri != null &&
        host != null &&
        uri.authority.toLowerCase() == host.toLowerCase();
    if (!mesmoEndereco) {
      return 'pedido feito por outro site ($origem)';
    }
  }
  return null;
}

/// Os cabeçalhos de toda página do painel: só roda script do próprio sistema,
/// a página não abre dentro de outra e não fica guardada no navegador, porque
/// tem dados da fazenda.
void porCabecalhosDePagina(HttpHeaders cabecalhos) {
  cabecalhos
    ..contentType = ContentType.html
    ..set(
      'Content-Security-Policy',
      "default-src 'self'; script-src 'self'; "
          "style-src 'self' 'unsafe-inline'; img-src 'self' data:; "
          "object-src 'none'; base-uri 'none'; form-action 'self'; "
          "frame-ancestors 'none'",
    )
    ..set('X-Content-Type-Options', 'nosniff')
    ..set('X-Frame-Options', 'DENY')
    ..set('Referrer-Policy', 'same-origin')
    ..set('Cache-Control', 'no-store');
}
