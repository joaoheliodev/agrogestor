import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/repositories/memoria/estoque_auditoria_memoria.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/parametros_repository.dart';

/// Ações HTTP da aba **Parâmetros**.
///
/// Valida usando o próprio [ParametrosOperacionais], grava no
/// [ParametrosRepository], avisa o servidor para atualizar o valor em uso
/// imediatamente (sem reiniciar) e registra na auditoria.
class AcoesParametros {
  final ParametrosRepository _repo;
  final AuditoriaMemoria _auditoria;
  final void Function(ParametrosOperacionais novos) _aoAtualizar;
  final DateTime Function() _agora;

  AcoesParametros(
    this._repo,
    this._auditoria, {
    required this._aoAtualizar,
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now;

  String _origem(String? por) => por ?? 'painel do escritório';

  Future<String> salvar(
    Map<String, List<String>> form, {
    required ParametrosOperacionais atuais,
    String? por,
  }) async {
    final tolerancia = _numero(
      form,
      'tolerancia',
      'tolerância de sobredose (%)',
    );
    final limiteChuva = _numero(form, 'limite_chuva', 'limite de chuva (h)');
    final fatorCompra = _numero(form, 'fator_compra', 'fator de compra');

    final novos = ParametrosOperacionais(
      toleranciaSobredosePercentual: tolerancia,
      limiteChuvaHoras: limiteChuva,
      fatorCompra: fatorCompra,
      nomeFazenda: form['nome_fazenda']?.firstOrNull,
    );
    await _repo.gravar(novos);
    _aoAtualizar(novos);

    final resumo =
        'tolerância: ${formatarCompacto(atuais.toleranciaSobredosePercentual)}% -> '
        '${formatarCompacto(novos.toleranciaSobredosePercentual)}%; '
        'chuva: ${formatarCompacto(atuais.limiteChuvaHoras)} h -> '
        '${formatarCompacto(novos.limiteChuvaHoras)} h; '
        'fator: ${formatarCompacto(atuais.fatorCompra, 4)} -> '
        '${formatarCompacto(novos.fatorCompra, 4)}'
        '${novos.nomeFazenda == atuais.nomeFazenda ? '' : '; fazenda: ${atuais.nomeFazenda ?? 'sem nome'} -> ${novos.nomeFazenda ?? 'sem nome'}'}';
    _auditoria.registrar(
      tabela: 'parametros_fazenda',
      chaveRegistro: '1',
      acao: 'ALTERACAO',
      resumo: resumo,
      origem: _origem(por),
      dataHora: _agora(),
    );
    return 'Parâmetros atualizados e já em uso (inclusive nas aprovações do celular)!';
  }

  static double _numero(
    Map<String, List<String>> form,
    String chave,
    String rotulo,
  ) {
    final bruto = form[chave]?.firstOrNull?.trim() ?? '';
    if (bruto.isEmpty) {
      throw FormatException('Preencha o campo "$rotulo".');
    }
    final valor = lerNumero(bruto);
    if (valor == null) {
      throw FormatException('Número inválido para $rotulo (use 10 ou 0,95).');
    }
    return valor;
  }
}
