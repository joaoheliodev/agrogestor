/// Ações HTTP da tela **Mandar para o sistema** (`/?aba=guardado`).
library;

import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart'
    show contar;

/// Resultado do envio em texto curto e seguro para `?ok=` ou `?erro=`.
///
/// Nunca inclui nomes de pessoas, contas, documentos, chaves Pix ou valores.
class AcoesGuardado {
  final GuardadoNoComputador guardado;

  const AcoesGuardado(this.guardado);

  Future<({String? ok, String? erro})> mandar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final duvidasEscolhidas = {
      for (final raw in form['duvida'] ?? const <String>[])
        if (raw.trim().isNotEmpty) raw.trim(),
    };
    final r = await guardado.mandar(
      por: por,
      duvidasEscolhidas: duvidasEscolhidas,
    );
    return (ok: _montarMensagemOk(r), erro: _montarMensagemErro(r));
  }

  static String? _montarMensagemOk(ResultadoEnvioGuardado r) {
    final enviados = [
      if (r.gastosEnviados > 0) contar(r.gastosEnviados, 'gasto', 'gastos'),
      if (r.notasEnviadas > 0)
        contar(r.notasEnviadas, 'nota de compra', 'notas de compra'),
    ];
    final partes = <String>[];
    if (enviados.isNotEmpty) {
      partes.add('Mandamos ${enviados.join(' e ')} para o sistema.');
    } else if (r.gastosMovidos || r.notasMovidas) {
      final quais = switch ((r.gastosMovidos, r.notasMovidas)) {
        (true, true) => 'Os arquivos já enviados foram guardados em',
        (true, false) => 'Os arquivos de gastos já enviados foram guardados em',
        (false, true) => 'O arquivo de notas já enviado foi guardado em',
        _ => '',
      };
      partes.add('Não havia itens novos. $quais ${r.pastaDestino}.');
    } else if (r.erros.isEmpty &&
        r.avisosNotas == 0 &&
        r.conflitosRestantes == 0 &&
        r.duvidasNaoMarcadas == 0) {
      partes.add('Não havia nada novo para mandar.');
    }

    final ficaram = [
      if (r.conflitosRestantes > 0)
        contar(
          r.conflitosRestantes,
          'gasto para conferir à mão',
          'gastos para conferir à mão',
        ),
      if (r.duvidasNaoMarcadas > 0)
        contar(
          r.duvidasNaoMarcadas,
          'gasto em dúvida não marcado',
          'gastos em dúvida não marcados',
        ),
    ];
    if (ficaram.isNotEmpty) {
      partes.add(
        'Ficaram de fora ${ficaram.join(' e ')}. Os arquivos de gastos '
        'continuam neste computador para você conferir.',
      );
    }
    if (r.notasMovidas &&
        !r.gastosMovidos &&
        r.pastaDestino != null &&
        enviados.isNotEmpty) {
      partes.add('O arquivo de notas foi guardado em ${r.pastaDestino}.');
    }
    return partes.isEmpty ? null : partes.join(' ');
  }

  static String? _montarMensagemErro(ResultadoEnvioGuardado r) {
    final avisos = <String>[
      ?r.avisoMovimento,
      if (r.avisosNotas > 0)
        'O arquivo de notas teve '
            '${contar(r.avisosNotas, 'aviso', 'avisos')} e continua neste '
            'computador para você conferir.',
      if (r.erros.isNotEmpty)
        'Não deu para ler ${contar(r.erros.length, 'arquivo', 'arquivos')}. '
            'Veja qual é na lista abaixo.',
    ];
    return avisos.isEmpty ? null : avisos.join(' ');
  }
}
