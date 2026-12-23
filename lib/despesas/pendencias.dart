/// O que falta resolver nos gastos: a aba "Para resolver", o aviso do Início e
/// a página de atenção do PDF contam a partir daqui.
library;

import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';

/// Quantos dias antes do vencimento uma conta entra na lista do que pagar.
const int diasAntesDeVencer = 7;

class PendenciasDosGastos {
  /// Lançados como "Não sei o que foi", ainda sem explicação.
  final List<ContaDoMes> semExplicacao;

  /// Saíram do banco e ninguém lançou nem explicou.
  final List<SituacaoDaSaida> saidas;

  /// Gastos fixos que vieram diferentes do combinado ou que ninguém lançou.
  final List<FixoDoMes> fixos;

  /// Contas vencidas e as que vencem logo, da mais atrasada para a última.
  final List<Vencimento> aPagar;

  /// Fixos deste mês que vencem logo e ainda não foram lançados.
  final List<FixoDoMes> fixosChegando;

  /// Cheques parados há muito tempo.
  final List<ChequeAguardando> chequesParados;

  /// Tipos marcados como fixos sem o valor de todo mês.
  final List<ContaDespesa> fixosSemValor;

  /// Lançamentos que parecem errados.
  final List<ProblemaDespesa> paraConferir;

  const PendenciasDosGastos({
    this.semExplicacao = const [],
    this.saidas = const [],
    this.fixos = const [],
    this.aPagar = const [],
    this.fixosChegando = const [],
    this.chequesParados = const [],
    this.fixosSemValor = const [],
    this.paraConferir = const [],
  });

  Iterable<Vencimento> get atrasadas => aPagar.where((v) => v.atrasada);

  /// Quantas coisas pedem uma decisão agora. A conta que ainda vai vencer
  /// aparece na lista, mas não conta: não há nada errado com ela.
  int get total =>
      semExplicacao.length +
      saidas.length +
      fixos.length +
      atrasadas.length +
      chequesParados.length +
      fixosSemValor.length +
      paraConferir.length;

  bool get nada => total == 0 && aPagar.isEmpty && fixosChegando.isEmpty;
}

PendenciasDosGastos pendenciasDosGastos(DadosDespesas dados, DateTime hoje) {
  final indice = IndiceDespesas(dados);
  final fixos = GastosFixos(dados, hoje, indice: indice);
  return PendenciasDosGastos(
    semExplicacao: [
      for (final g in dados.contasDoMes)
        if (g.semExplicacao) g,
    ]..sort((a, b) => a.dia.compareTo(b.dia)),
    saidas: saidasPendentes(dados),
    fixos: fixos.alertas,
    aPagar: vencimentos(dados, hoje, dias: diasAntesDeVencer),
    fixosChegando: [
      for (final f in fixos.doMes(Competencia.de(hoje)))
        if (f.estado == EstadoFixo.esperado && _venceLogo(f, hoje)) f,
    ],
    chequesParados: [
      for (final c in chequesAguardando(dados, hoje))
        if (c.muitoTempo) c,
    ],
    fixosSemValor: fixos.semValor,
    paraConferir: [
      for (final p in conferirDespesas(dados, hoje))
        // Este já aparece em [chequesParados].
        if (p.tipo != TipoProblemaDespesa.chequeParado) p,
    ],
  );
}

bool _venceLogo(FixoDoMes fixo, DateTime hoje) {
  final vence = fixo.vencimento;
  return vence != null && diasEntre(hoje, vence) <= diasAntesDeVencer;
}
