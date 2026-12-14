import 'dart:async';
import 'dart:io';

import 'package:caderno_fazenda/util/encerramento.dart';
import 'package:test/test.dart';

void main() {
  test('volta quando chega o sinal de encerrar', () async {
    final sinais = StreamController<ProcessSignal>();
    var terminou = false;
    final espera = esperarPedidoDeEncerrar(sinais: sinais.stream)
        .then((s) => terminou = true);

    await Future<void>.delayed(Duration.zero);
    expect(terminou, isFalse);

    sinais.add(ProcessSignal.sigterm);
    await espera;
    expect(terminou, isTrue);
    // Um segundo sinal depois de encerrar não quebra nada.
    sinais.add(ProcessSignal.sigint);
    await sinais.close();
  });
}
