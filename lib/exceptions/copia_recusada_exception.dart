import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';

/// Lançada quando uma cópia dos dados não pode voltar para o banco: o arquivo
/// está incompleto ou o banco já tem dados.
///
/// Exemplo: `O banco já tem dados na tabela talhao.`
class CopiaRecusadaException extends SystemAgroException {
  const CopiaRecusadaException(super.mensagem);
}
