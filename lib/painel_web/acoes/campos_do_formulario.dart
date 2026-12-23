import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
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
      lerDataIsoOpcional(texto(campo)) ??
      (throw FormatException('Preencha $oQue.'));

  /// Um número escrito como `1.250,50`, com ou sem `R$`.
  double? numero(String campo, String para, {String exemplo = '3,5'}) {
    final escrito = texto(campo);
    if (escrito == null) {
      return null;
    }
    return lerNumero(escrito.replaceAll(RegExp(r'^R\$\s*'), '')) ??
        (throw FormatException(
          'Número inválido $para: "$escrito". Escreva como $exemplo.',
        ));
  }
}

/// O erro com as palavras da tela: "Chave Pix: o CPF não confere".
String fraseDoErro(DadoInvalidoException erro) {
  final campo = erro.campo;
  return '${campo[0].toUpperCase()}${campo.substring(1)}: ${erro.motivo}';
}
