import 'package:caderno_fazenda/painel_web/protecao_pedidos.dart';
import 'package:test/test.dart';

void main() {
  String? conferir({
    String metodo = 'POST',
    bool soLocal = true,
    String? host = '127.0.0.1:8080',
    String? origem,
    String? secFetchSite,
  }) => motivoParaRecusarPedido(
    metodo: metodo,
    soLocal: soLocal,
    host: host,
    origem: origem,
    secFetchSite: secFetchSite,
  );

  group('formulário do próprio painel passa', () {
    test('POST com Origin igual ao endereço aberto', () {
      expect(conferir(origem: 'http://127.0.0.1:8080'), isNull);
      expect(
        conferir(host: 'localhost:8080', origem: 'http://localhost:8080'),
        isNull,
      );
      expect(
        conferir(host: 'LOCALHOST:8080', origem: 'http://localhost:8080'),
        isNull,
      );
      expect(conferir(host: '[::1]:8080', origem: 'http://[::1]:8080'), isNull);
    });

    test('Sec-Fetch-Site same-origin e none passam', () {
      expect(
        conferir(origem: 'http://127.0.0.1:8080', secFetchSite: 'same-origin'),
        isNull,
      );
      expect(conferir(secFetchSite: 'none'), isNull);
    });

    test('curl e testes, sem Origin, passam', () {
      expect(conferir(), isNull);
      expect(conferir(host: null), isNull);
    });

    test('GET de qualquer origem passa (só lê a tela)', () {
      expect(
        conferir(metodo: 'GET', origem: 'https://site-ruim.example'),
        isNull,
      );
      expect(conferir(metodo: 'HEAD', secFetchSite: 'cross-site'), isNull);
    });
  });

  group('página de outro site é recusada', () {
    test('POST com Origin de outro site', () {
      expect(conferir(origem: 'https://site-ruim.example'), isNotNull);
    });

    test('POST de outra porta do mesmo computador', () {
      expect(conferir(origem: 'http://127.0.0.1:3000'), isNotNull);
      expect(conferir(origem: 'http://localhost:8080'), isNotNull);
    });

    test('POST com Origin "null" (página sem endereço, iframe isolado)', () {
      expect(conferir(origem: 'null'), isNotNull);
    });

    test('Sec-Fetch-Site cross-site ou same-site, mesmo sem Origin', () {
      expect(conferir(secFetchSite: 'cross-site'), isNotNull);
      expect(conferir(secFetchSite: 'same-site'), isNotNull);
    });

    test(
      'domínio de fora apontado para 127.0.0.1 (DNS rebinding), até no GET',
      () {
        expect(
          conferir(metodo: 'GET', host: 'site-ruim.example:8080'),
          isNotNull,
        );
        expect(
          conferir(
            host: 'site-ruim.example:8080',
            origem: 'http://site-ruim.example:8080',
          ),
          isNotNull,
        );
        expect(
          conferir(metodo: 'GET', host: '127.0.0.1:8080@site-ruim.example'),
          isNotNull,
        );
      },
    );

    test('fora do modo só local, o Host não é conferido (Origin continua)', () {
      expect(
        conferir(soLocal: false, metodo: 'GET', host: '192.168.0.10:8080'),
        isNull,
      );
      expect(
        conferir(
          soLocal: false,
          host: '192.168.0.10:8080',
          origem: 'http://192.168.0.10:8080',
        ),
        isNull,
      );
      expect(
        conferir(
          soLocal: false,
          host: '192.168.0.10:8080',
          origem: 'https://site-ruim.example',
        ),
        isNotNull,
      );
    });
  });
}
