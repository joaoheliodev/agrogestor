import 'dart:async';
import 'dart:io';

/// Espera o pedido para encerrar um servidor: Ctrl+C no terminal (SIGINT) ou
/// `systemctl stop` / `kill` (SIGTERM, só fora do Windows).
///
/// Sem tratar o SIGTERM, o systemd mata o programa no meio e a conexão com o
/// MySQL não é fechada direito. Com ele, quem chamou fecha o servidor e o
/// banco antes de sair.
Future<String> esperarPedidoDeEncerrar({Stream<ProcessSignal>? sinais}) async {
  final encerrar = Completer<String>();
  final assinaturas = <StreamSubscription<ProcessSignal>>[];
  void ouvir(Stream<ProcessSignal> fluxo) {
    assinaturas.add(
      fluxo.listen((sinal) {
        if (!encerrar.isCompleted) {
          encerrar.complete(sinal.toString());
        }
      }),
    );
  }

  if (sinais != null) {
    ouvir(sinais);
  } else {
    ouvir(ProcessSignal.sigint.watch());
    if (!Platform.isWindows) {
      ouvir(ProcessSignal.sigterm.watch());
    }
  }
  try {
    return await encerrar.future;
  } finally {
    for (final a in assinaturas) {
      await a.cancel();
    }
  }
}
