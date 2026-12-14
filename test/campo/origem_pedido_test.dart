import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:test/test.dart';

void main() {
  group('origemDoPedido (bloqueio por endereço)', () {
    test('sem proxy, vale o IP da conexão', () {
      expect(
        origemDoPedido('192.168.0.20', diretoEhLocal: false),
        '192.168.0.20',
      );
    });

    test('quem fala direto não consegue inventar outro IP', () {
      expect(
        origemDoPedido(
          '192.168.0.20',
          diretoEhLocal: false,
          repassado: '10.9.9.9',
        ),
        '192.168.0.20',
      );
    });

    test('atrás do Caddy na mesma máquina, vale o IP que o Caddy viu', () {
      expect(
        origemDoPedido(
          '127.0.0.1',
          diretoEhLocal: true,
          repassado: '177.10.20.30',
        ),
        '177.10.20.30',
      );
      // Se o celular mandou um X-Forwarded-For inventado e o proxy só
      // acrescentou, vale o último (o que o proxy viu).
      expect(
        origemDoPedido(
          '127.0.0.1',
          diretoEhLocal: true,
          repassado: '1.2.3.4, 177.10.20.30',
        ),
        '177.10.20.30',
      );
    });

    test('cabeçalho vazio ou só vírgulas cai no IP da conexão', () {
      expect(
        origemDoPedido('127.0.0.1', diretoEhLocal: true, repassado: ' , '),
        '127.0.0.1',
      );
    });
  });
}
