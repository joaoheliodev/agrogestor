/// Ações da tela **Mandar para o sistema** (`/?aba=guardado`).
///
/// O recado vai no endereço da página: nunca leva nome, valor nem documento.
library;

import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart'
    show contar;

class AcoesGuardado {
  final GuardadoNoComputador guardado;

  const AcoesGuardado(this.guardado);

  Future<({String? ok, String? erro})> mandar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final r = await guardado.mandar(
      por: por,
      duvidasEscolhidas: {...?form['duvida']},
    );
    final foram = [
      if (r.gastosEnviados > 0) contar(r.gastosEnviados, 'gasto', 'gastos'),
      if (r.notasEnviadas > 0)
        contar(r.notasEnviadas, 'nota de compra', 'notas de compra'),
    ];
    final verbo = r.gastosEnviados + r.notasEnviadas == 1 ? 'foi' : 'foram';
    final ficaram = r.conflitosRestantes + r.duvidasNaoMarcadas;
    return (
      ok: [
        foram.isEmpty
            ? 'Nada novo foi mandado.'
            : '${foram.join(' e ')} $verbo para o sistema.',
        if (ficaram > 0)
          '${contar(ficaram, 'gasto continua', 'gastos continuam')} neste '
              'computador para você conferir.',
        if (r.avisosNotas > 0)
          'O arquivo das notas continua neste computador, porque tem linhas '
              'com problema.',
        if (r.pastaDestino case final pasta?)
          // Quando só uma parte sai do lugar, o recado diz qual.
          switch ((r.gastosMovidos, r.notasMovidas)) {
            (false, true) => 'O arquivo das notas ficou guardado em $pasta.',
            (true, false) =>
              'Os arquivos dos gastos ficaram guardados em $pasta.',
            _ => _ficaramGuardados(pasta),
          },
      ].join(' '),
      erro: r.avisoMovimento,
    );
  }

  Future<({String? ok, String? erro})> guardarArquivos() async {
    final (:pasta, :aviso) = await guardado.guardarArquivos();
    return (ok: pasta == null ? null : _ficaramGuardados(pasta), erro: aviso);
  }

  static String _ficaramGuardados(String pasta) =>
      'Os arquivos ficaram guardados em $pasta.';
}
