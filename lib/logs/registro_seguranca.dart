import 'dart:convert';
import 'dart:io';

/// Guarda os eventos de segurança do login do celular em JSON (uma linha por
/// evento), para o agente do CloudWatch levar à AWS e o Iosephus analisar.
///
/// O formato dos campos é um contrato com o leitor do Iosephus
/// (`api/app/normalizacao/systemagro.py`): não renomeie campos nem valores sem
/// combinar antes.
///
/// Eventos válidos:
/// - `login_ok` (com `aparelho_conhecido`: `true` ou `false`, conforme o
///   cookie `campo_aparelho`)
/// - `login_falhou` (com `motivo`: `pin_errado`, `usuario_inexistente`,
///   `bloqueado`, `travado`, `limite_endereco` ou `formato_invalido` quando o
///   usuário não é número ou o PIN do celular tem algo além de dígitos —
///   **nunca** grave o texto digitado)
/// - `usuario_bloqueado`
/// - `conta_criada`
/// - `conta_desativada`
/// - `conta_reativada`
/// - `pin_trocado`
/// - `senha_confirmada`
/// - `folha_importada` (com `motivo`: `linhas:<N>`, **nunca** salários,
///   valores ou nomes de funcionários da planilha)
/// - `sessoes_encerradas` (encerramento avulso de sessões, sem trocar PIN ou
///   senha; inclui `por`, `por_id`, `ip` e `motivo` quando informados)
///
/// No aparelho conhecido (cookie de aparelho), os erros usam os mesmos
/// eventos: `pin_errado` e, com o aparelho bloqueado, `bloqueado`. Bloquear
/// só aquele aparelho não gera `usuario_bloqueado` (a conta não bloqueou).
///
/// **Nunca** grave PIN, senha, hash do segredo, chave de sessão ou cookie.
///
/// Quando o arquivo passa de 5 MB ele vira `seguranca.log.1` e começa um novo,
/// então a pasta nunca cresce mais que uns 10 MB.
///
/// Nunca lança erro: se não conseguir escrever (disco cheio, pasta sem
/// permissão), escreve no `stderr` e segue.
class RegistroSeguranca {
  RegistroSeguranca._();

  /// Arquivo onde os eventos são guardados. Fica fora do Git (`.gitignore`).
  /// Pode ser trocado pela variável de ambiente `CAMPO_LOG_SEGURANCA`; com o
  /// valor `desligado`, nada é gravado em arquivo.
  static String caminho =
      Platform.environment['CAMPO_LOG_SEGURANCA'] ?? 'logs/seguranca.log';

  /// Tamanho em que o arquivo é trocado por um novo.
  static int tamanhoMaximo = 5 * 1024 * 1024;

  /// Registra um [evento] de segurança em uma única linha JSON terminada por
  /// `\n`. Campos nulos (e `por`/`ip` vazios) ficam de fora da linha.
  static void registrar(
    String evento, {
    DateTime? quando,
    String? motivo,
    int? usuarioId,
    String? usuario,
    String? papel,
    String? ip,
    int? porId,
    String? por,
    bool? aparelhoConhecido,
  }) {
    if (caminho == 'desligado') {
      return;
    }

    final dados = <String, Object>{
      'quando': (quando ?? DateTime.now()).toUtc().toIso8601String(),
      'origem': 'systemagro-campo',
      'evento': evento,
      'motivo': ?motivo,
      'usuario_id': ?usuarioId,
      'usuario': ?usuario,
      'papel': ?papel,
      'por_id': ?porId,
      if (por != null && por.isNotEmpty) 'por': por,
      if (ip != null && ip.isNotEmpty) 'ip': ip,
      'aparelho_conhecido': ?aparelhoConhecido,
    };
    final linha = '${jsonEncode(dados)}\n';

    try {
      final arquivo = File(caminho);
      arquivo.parent.createSync(recursive: true);
      if (arquivo.existsSync() && arquivo.lengthSync() > tamanhoMaximo) {
        arquivo.renameSync('$caminho.1');
      }
      File(caminho)
          .writeAsStringSync(linha, mode: FileMode.append, flush: true);
    } catch (_) {
      try {
        stderr.write('[log de segurança não gravado em $caminho] $linha');
      } catch (_) {
        // Sem terminal e sem disco não há onde avisar.
      }
    }
  }
}
