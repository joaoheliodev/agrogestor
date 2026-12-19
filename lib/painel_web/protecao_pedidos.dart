/// Proteção do painel (que não tem login) contra páginas de outros sites.
///
/// O painel só escuta em 127.0.0.1, mas o navegador de quem usa o painel
/// visita outros sites. Sem esta conferência, uma página qualquer podia ter
/// um formulário escondido que manda `POST http://127.0.0.1:8080/acao/...`
/// (trocar PIN de trabalhador, aprovar lançamento, apagar compra), ou apontar
/// um domínio dela para 127.0.0.1 e ler as telas ("DNS rebinding").
library;

/// Nomes pelos quais o próprio computador abre o painel.
const nomesLocaisDoPainel = {'127.0.0.1', 'localhost', '::1'};

/// Devolve o motivo para recusar o pedido, ou `null` se ele pode seguir.
///
/// - [host]: cabeçalho `Host`. Quando o painel escuta só no próprio
///   computador ([soLocal]), ele precisa ser um dos [nomesLocaisDoPainel].
/// - [origem]: cabeçalho `Origin`. Em pedido que muda dados (tudo que não é
///   GET/HEAD/OPTIONS) precisa ser o próprio painel. O navegador sempre manda
///   `Origin` nesses pedidos; o curl e os testes não mandam e passam.
/// - [secFetchSite]: cabeçalho `Sec-Fetch-Site`, que os navegadores novos
///   mandam: `cross-site` e `same-site` (outra porta) são recusados.
String? motivoParaRecusarPedido({
  required String metodo,
  required bool soLocal,
  String? host,
  String? origem,
  String? secFetchSite,
}) {
  if (soLocal && host != null) {
    final nome = Uri.tryParse('http://$host')?.host.toLowerCase();
    if (nome == null || !nomesLocaisDoPainel.contains(nome)) {
      return 'endereço "$host" não é deste computador';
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
