import 'dart:async';

import 'package:caderno_fazenda/util/um_por_vez.dart';
import 'package:test/test.dart';

void main() {
  test('faz na ordem em que pediram, mesmo que o primeiro demore', () async {
    final fila = UmPorVez();
    final liberar = Completer<void>();
    final ordem = <String>[];

    final primeiro = fila.fazer(() async {
      ordem.add('começou 1');
      await liberar.future;
      ordem.add('terminou 1');
      return 1;
    });
    final segundo = fila.fazer(() async {
      ordem.add('começou 2');
      return 2;
    });
    await pumpEventQueue();
    expect(ordem, ['começou 1']);

    liberar.complete();
    expect(await Future.wait([primeiro, segundo]), [1, 2]);
    expect(ordem, ['começou 1', 'terminou 1', 'começou 2']);
  });

  test('um erro volta para quem pediu e a fila continua', () async {
    final fila = UmPorVez();
    final ruim = fila.fazer<int>(() async => throw StateError('falhou'));
    final bom = fila.fazer(() async => 'ok');
    await expectLater(ruim, throwsStateError);
    expect(await bom, 'ok');
  });

  test('duas conferências seguidas de gravação não passam juntas', () async {
    final fila = UmPorVez();
    final nomes = <String>[];
    Future<bool> cadastrar(String nome) => fila.fazer(() async {
      final jaExiste = nomes.contains(nome);
      await Future<void>.delayed(Duration.zero);
      if (!jaExiste) {
        nomes.add(nome);
      }
      return !jaExiste;
    });
    expect(await Future.wait([cadastrar('Chico'), cadastrar('Chico')]), [
      true,
      false,
    ]);
    expect(nomes, ['Chico']);
  });
}
