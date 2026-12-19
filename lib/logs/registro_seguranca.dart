import 'dart:convert';
import 'dart:io';

/// Guarda os eventos de segurança do login do celular em JSON (uma linha por
/// evento), para o agente do CloudWatch levar à AWS e o Iosephus analisar.
///
/// O formato dos campos é um contrato com o leitor do Iosephus
/// (`api/app/normalizacao/agrogestor.py`): não renomeie campos nem valores sem
/// combinar antes.
///
/// Eventos válidos:
/// - `login_ok`
/// - `login_falhou` (com `motivo`: `pin_errado`, `usuario_inexistente`,
///   `bloqueado`, `travado` ou `limite_endereco`)
/// - `usuario_bloqueado`
/// - `conta_criada`
/// - `pin_trocado`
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
  }) {
    if (caminho == 'desligado') {
      return;
    }

    final dados = <String, Object>{
      'quando': (quando ?? DateTime.now()).toUtc().toIso8601String(),
      'origem': 'agrogestor-campo',
      'evento': evento,
      if (motivo != null) 'motivo': motivo,
      if (usuarioId != null) 'usuario_id': usuarioId,
      if (usuario != null) 'usuario': usuario,
      if (papel != null) 'papel': papel,
      if (porId != null) 'por_id': porId,
      if (por != null && por.isNotEmpty) 'por': por,
      if (ip != null && ip.isNotEmpty) 'ip': ip,
    };
    final linha = '${jsonEncode(dados)}\n';

    try {
      final arquivo = File(caminho);
      arquivo.parent.createSync(recursive: true);
      if (arquivo.existsSync() && arquivo.lengthSync() > tamanhoMaximo) {
        arquivo.renameSync('$caminho.1');
      }
      File(caminho).writeAsStringSync(linha, mode: FileMode.append, flush: true);
    } catch (_) {
      try {
        stderr.write('[log de segurança não gravado em $caminho] $linha');
      } catch (_) {
        // Sem terminal e sem disco não há onde avisar.
      }
    }
  }
}
