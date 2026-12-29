import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show lerDataIsoOpcional;

/// O que a pessoa preencheu num formulário, lido campo a campo.
extension CamposDoFormulario on Map<String, List<String>> {
  /// O que está em [campo], sem espaço nas pontas. Null se ficou vazio.
  String? texto(String campo) {
    final valor = this[campo]?.firstOrNull?.trim();
    return valor == null || valor.isEmpty ? null : valor;
  }

  /// A caixa [campo] (com valor `sim`) está marcada.
  bool marcado(String campo) => texto(campo) == 'sim';

  /// A pessoa marcou "Conferi".
  bool get confirmado => marcado('confirmado');

  int id(String campo, String oQue) =>
      int.tryParse(texto(campo) ?? '') ??
      (throw FormatException('Escolha $oQue.'));

  DateTime data(String campo, String oQue) =>
      dataSeTiver(campo, oQue) ?? (throw FormatException('Preencha $oQue.'));

  /// Uma data que pode ficar em branco. Se foi escrita e não dá para entender,
  /// avisa em vez de esquecer dela.
  DateTime? dataSeTiver(String campo, String oQue) {
    final escrita = texto(campo);
    return escrita == null
        ? null
        : lerDataIsoOpcional(escrita) ??
              (throw FormatException('Confira $oQue: essa data não existe.'));
  }

  /// Um número escrito como `1.250,50`, com ou sem `R$`.
  double? numero(String campo, String para, {String exemplo = '3,5'}) {
    final escrito = texto(campo);
    if (escrito == null) {
      return null;
    }
    return lerNumero(escrito.replaceAll(RegExp(r'^R\$\s*'), '')) ??
        (throw FormatException(
          'Número inválido $para: ${entreAspas(escrito)}. Escreva como '
          '$exemplo.',
        ));
  }
}
