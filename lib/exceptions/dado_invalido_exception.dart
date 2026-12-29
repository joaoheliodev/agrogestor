import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';

/// Lançada quando um campo de uma entidade não é aceito pela regra de negócio
/// (por exemplo, nome vazio, tipo de aplicador desconhecido ou capacidade
/// negativa).
///
/// Mensagem: `Dado inválido: <campo> (<motivo>)`.
/// Exemplo: `Dado inválido: nome da área (não pode ser vazio)`.
class DadoInvalidoException extends SystemAgroException {
  /// Nome do campo recusado (ex.: `nome da área`).
  final String campo;

  /// Explicação de por que o valor foi recusado.
  final String motivo;

  /// Cria a exceção com o [campo] recusado e o [motivo] da recusa.
  DadoInvalidoException(this.campo, this.motivo)
    : super('Dado inválido: $campo ($motivo)');

  /// O mesmo com as palavras da tela: `Chave Pix: o CPF não confere`.
  String get frase => '${campo[0].toUpperCase()}${campo.substring(1)}: $motivo';
}
