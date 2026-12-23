import 'dart:async';

/// Faz uma coisa de cada vez, na ordem em que foram pedidas.
///
/// Quem confere e depois grava ("já existe?", "quanto falta pagar?") passa por
/// aqui: com duas abas abertas, os dois pedidos passariam pela conferência
/// antes de qualquer um gravar.
class UmPorVez {
  Future<void> _anterior = Future<void>.value();

  /// Roda [acao] depois que terminar o que já estava na fila. Um erro volta
  /// para quem pediu e não para a fila.
  Future<T> fazer<T>(Future<T> Function() acao) {
    final minhaVez = Completer<void>();
    final espera = _anterior;
    _anterior = minhaVez.future;
    return espera.then((_) => acao()).whenComplete(minhaVez.complete);
  }
}
