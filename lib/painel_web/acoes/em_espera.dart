import 'package:caderno_fazenda/campo/segredo.dart';

/// Guarda por um tempo o que a pessoa mandou e ainda vai confirmar: a foto do
/// recibo de um gasto que voltou para corrigir, o extrato que ela vai conferir
/// antes de guardar.
///
/// Fica só na memória e é pouca coisa de cada vez: quem demora manda de novo.
class EmEspera<T> {
  final int maximo;
  final Duration validade;
  final DateTime Function() _agora;
  final _itens = <String, ({T item, DateTime desde})>{};

  EmEspera({
    required this.maximo,
    this.validade = const Duration(hours: 1),
    this._agora = DateTime.now,
  });

  /// Guarda [item] e devolve a senha para pegar de volta.
  String guardar(T item) {
    _tirarOsVelhos();
    while (_itens.length >= maximo) {
      _itens.remove(_itens.keys.first);
    }
    final senha = textoAleatorio();
    _itens[senha] = (item: item, desde: _agora());
    return senha;
  }

  T? ver(String? senha) {
    _tirarOsVelhos();
    return _itens[senha]?.item;
  }

  T? tirar(String? senha) {
    final item = ver(senha);
    _itens.remove(senha);
    return item;
  }

  void _tirarOsVelhos() {
    final agora = _agora();
    _itens.removeWhere((_, i) => agora.difference(i.desde) > validade);
  }
}
