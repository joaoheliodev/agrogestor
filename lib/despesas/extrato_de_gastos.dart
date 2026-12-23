/// O extrato dos gastos: o recorte que a pessoa escolheu, com as somas que a
/// tela, a planilha e o PDF mostram.
library;

import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Um jeito de separar os gastos que pedem alguma coisa.
enum SituacaoNoExtrato {
  faltaPagar('falta-pagar', 'Falta pagar'),
  chequePorCair('cheque', 'Cheque que ainda não caiu'),
  semExplicacao('sem-explicacao', 'Sem explicação'),
  semRecibo('sem-recibo', 'Sem recibo guardado');

  /// Como vai no endereço da tela.
  final String codigo;
  final String texto;

  const SituacaoNoExtrato(this.codigo, this.texto);

  static SituacaoNoExtrato? deCodigo(String? codigo) =>
      values.where((s) => s.codigo == codigo).firstOrNull;
}

/// O que entra no extrato. Os meses contam pelo mês do gasto; o resto só
/// estreita quando está preenchido.
class FiltroGastos {
  final Competencia de;
  final Competencia ate;

  /// O tipo do gasto, pelo nome.
  final String? conta;

  /// O funcionário (`id_pessoa_equipe`). A soma vira a parte dele.
  final int? idPessoa;
  final FormaPagamento? forma;
  final SituacaoNoExtrato? situacao;

  /// Um pedaço do que foi escrito: descrição, tipo, quem recebeu, cheque.
  final String texto;

  const FiltroGastos({
    required this.de,
    required this.ate,
    this.conta,
    this.idPessoa,
    this.forma,
    this.situacao,
    this.texto = '',
  });

  /// Só os meses foram escolhidos: o extrato mostra todos os gastos deles.
  bool get soOPeriodo =>
      conta == null &&
      idPessoa == null &&
      forma == null &&
      situacao == null &&
      texto.isEmpty;

  bool get umMesSo => de == ate;

  bool temOMes(Competencia mes) =>
      mes.compareTo(de) >= 0 && mes.compareTo(ate) <= 0;
}

/// Um gasto dentro do extrato, com o que já foi pago dele.
class GastoNoExtrato {
  final SituacaoConta situacao;
  final List<Pagamento> pagamentos;

  /// Quanto entra na soma: o gasto inteiro, ou só a parte do funcionário
  /// escolhido no filtro.
  final double valor;

  const GastoNoExtrato(this.situacao, this.pagamentos, this.valor);

  ContaDoMes get gasto => situacao.conta;

  double get falta => situacao.falta;

  /// Quanto foi pago com cheque que ninguém descontou ainda.
  double get chequesPorCair => centavos(
    pagamentos
        .where((p) => p.chequeAguardando)
        .fold(0.0, (soma, p) => soma + p.valor),
  );
}

/// O extrato pronto: os gastos do recorte e as somas.
class ExtratoDeGastos {
  final FiltroGastos filtro;

  /// Do mais antigo para o mais novo.
  final List<GastoNoExtrato> gastos;

  /// O que saiu do banco no período e ninguém lançou nem explicou. Fica fora
  /// da soma: ainda não se sabe se é gasto.
  final List<SituacaoDaSaida> semLancamento;

  /// O que saiu do banco e alguém explicou que não é gasto (foi para a
  /// poupança, por exemplo). Também fica fora da soma.
  final List<SituacaoDaSaida> naoSaoGasto;

  const ExtratoDeGastos({
    required this.filtro,
    required this.gastos,
    this.semLancamento = const [],
    this.naoSaoGasto = const [],
  });

  bool get vazio => gastos.isEmpty && semLancamento.isEmpty;

  double _soma(double Function(GastoNoExtrato) valor) =>
      centavos(gastos.fold(0.0, (soma, g) => soma + valor(g)));

  double get total => _soma((g) => g.valor);

  double get faltaPagar => _soma((g) => g.falta);

  double get chequesPorCair => _soma((g) => g.chequesPorCair);

  /// O que já foi pago e, se foi em cheque, já caiu. Somado com o que falta
  /// pagar e com os cheques por cair dá sempre o [total].
  double get pago => centavos(total - faltaPagar - chequesPorCair);

  /// Os gastos que ninguém sabe o que são.
  List<GastoNoExtrato> get semExplicacao => [
    for (final g in gastos)
      if (g.gasto.semExplicacao) g,
  ];

  /// Quanto foi em cada tipo de gasto, do maior para o menor.
  List<({String conta, double valor, int quantos})> get porTipo {
    final soma = <String, (double, int)>{};
    for (final g in gastos) {
      final (valor, quantos) = soma[g.gasto.conta] ?? (0.0, 0);
      soma[g.gasto.conta] = (valor + g.valor, quantos + 1);
    }
    return [
      for (final MapEntry(:key, :value) in soma.entries)
        (conta: key, valor: centavos(value.$1), quantos: value.$2),
    ]..sort((a, b) {
      final porValor = b.valor.compareTo(a.valor);
      return porValor != 0
          ? porValor
          : normalizar(a.conta).compareTo(normalizar(b.conta));
    });
  }
}

/// Monta o extrato de [dados] com o que o [filtro] pede.
///
/// [comRecibo] são os gastos que têm foto guardada: só faz falta quando o
/// filtro é [SituacaoNoExtrato.semRecibo].
ExtratoDeGastos montarExtrato(
  DadosDespesas dados,
  FiltroGastos filtro, {
  required DateTime hoje,
  Set<int> comRecibo = const {},
}) {
  final indice = IndiceDespesas(dados);
  final conta = filtro.conta == null ? null : indice.nome(filtro.conta!);
  final procurado = normalizar(filtro.texto);
  final gastos = <GastoNoExtrato>[];
  for (final s in situacaoDeTodos(dados, hoje, indice: indice)) {
    final gasto = s.conta;
    if (!filtro.temOMes(gasto.mes) ||
        (conta != null && indice.nome(gasto.conta) != conta)) {
      continue;
    }
    final parte = filtro.idPessoa == null
        ? gasto.valor
        : gasto.pessoas
              .where((p) => p.idPessoa == filtro.idPessoa)
              .firstOrNull
              ?.valor;
    if (parte == null) {
      continue;
    }
    final pagamentos = indice.pagamentosDe(gasto);
    final linha = GastoNoExtrato(s, pagamentos, parte);
    if ((filtro.forma == null ||
            pagamentos.any((p) => p.forma == filtro.forma)) &&
        _naSituacao(linha, filtro.situacao, comRecibo) &&
        (procurado.isEmpty || _escrito(linha).contains(procurado))) {
      gastos.add(linha);
    }
  }
  gastos.sort((a, b) {
    final porDia = a.gasto.dia.compareTo(b.gasto.dia);
    return porDia != 0 ? porDia : (a.gasto.id ?? 0).compareTo(b.gasto.id ?? 0);
  });

  // As linhas do banco sem lançamento não têm tipo nem funcionário: num
  // extrato filtrado por um deles, elas não cabem.
  final comBanco =
      filtro.soOPeriodo ||
      (filtro.situacao == SituacaoNoExtrato.semExplicacao &&
          filtro.conta == null &&
          filtro.idPessoa == null &&
          filtro.forma == null &&
          filtro.texto.isEmpty);
  final saidas = [
    if (comBanco)
      for (final s in situacaoDasSaidas(dados))
        if (filtro.temOMes(Competencia.de(s.saida.data))) s,
  ];
  return ExtratoDeGastos(
    filtro: filtro,
    gastos: gastos,
    semLancamento: [
      for (final s in saidas)
        if (s.pendente) s,
    ],
    naoSaoGasto: [
      if (filtro.soOPeriodo)
        for (final s in saidas)
          if (s.saida.explicada) s,
    ],
  );
}

bool _naSituacao(
  GastoNoExtrato g,
  SituacaoNoExtrato? situacao,
  Set<int> comRecibo,
) => switch (situacao) {
  null => true,
  SituacaoNoExtrato.faltaPagar => g.falta > 0,
  SituacaoNoExtrato.chequePorCair => g.chequesPorCair > 0,
  SituacaoNoExtrato.semExplicacao => g.gasto.semExplicacao,
  SituacaoNoExtrato.semRecibo => !comRecibo.contains(g.gasto.id),
};

/// Tudo o que se pode procurar num gasto, sem acento e em maiúsculas.
String _escrito(GastoNoExtrato g) => normalizar(
  [
    g.gasto.descricao,
    g.gasto.conta,
    g.gasto.observacao,
    g.gasto.explicacao,
    for (final p in g.pagamentos) ...[
      p.quemRecebeu,
      p.numeroCheque,
      p.chequeBanco,
      p.observacao,
    ],
  ].join(' '),
);

/// Um pagamento em uma frase: "Pix em 05/12/2026", "Cheque 000123 de
/// 05/12/2026, ainda não caiu".
String descreverPagamento(Pagamento p) {
  final data = p.data;
  if (!p.eCheque) {
    return data == null
        ? '${p.forma.texto}, sem o dia'
        : '${p.forma.texto} em ${dataBr(data)}';
  }
  final numero = p.numeroCheque.isEmpty ? 'sem número' : p.numeroCheque;
  final caiu = p.dataDesconto;
  return caiu == null
      ? 'Cheque $numero${data == null ? '' : ' de ${dataBr(data)}'}, ainda não '
            'caiu'
      : 'Cheque $numero, caiu em ${dataBr(caiu)}';
}
