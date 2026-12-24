/// O gasto fixo de cada mês comparado com o valor combinado: veio certo, veio
/// diferente ou não foi lançado.
library;

import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/logica/retrato.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Quantos meses para trás os avisos olham.
const int mesesDeAvisoDosFixos = 12;

enum EstadoFixo {
  /// Veio o valor combinado, ou perto o bastante.
  certo,

  /// Veio mais, veio menos ou foi lançado mais de uma vez.
  diferente,

  /// O mês (ou o vencimento) passou e ninguém lançou.
  faltou,

  /// Ainda não foi lançado, mas ainda dá tempo.
  esperado,
}

/// Um gasto fixo em um mês.
class FixoDoMes {
  final ValorFixo fixo;
  final Competencia mes;

  /// Quantas vezes foi lançado no mês e quanto somou.
  final int vezes;
  final double lancado;
  final EstadoFixo estado;

  /// Por que veio diferente. Null quando ninguém explicou, ou quando o valor
  /// do mês mudou depois da explicação.
  final ExplicacaoFixo? explicacao;

  /// O mês é o de hoje.
  final bool mesDeHoje;

  const FixoDoMes({
    required this.fixo,
    required this.mes,
    required this.vezes,
    required this.lancado,
    required this.estado,
    required this.explicacao,
    required this.mesDeHoje,
  });

  String get conta => fixo.conta;

  /// Maior que zero: veio a mais.
  double get diferenca => centavos(lancado - fixo.valor);

  DateTime? get vencimento => fixo.vencimentoEm(mes);

  /// Está diferente do combinado e ninguém disse por quê.
  bool get alerta =>
      explicacao == null &&
      (estado == EstadoFixo.diferente || estado == EstadoFixo.faltou);

  /// O que aconteceu, para quem não entende de sistema.
  String get frase {
    final quando = '$conta de ${mes.porExtenso}';
    final normal = 'O normal é ${reais(fixo.valor)}';
    final vence = vencimento;
    return switch (estado) {
      EstadoFixo.certo => '$quando veio ${reais(lancado)}, como combinado.',
      EstadoFixo.diferente when vezes > 1 =>
        '$quando foi lançado $vezes vezes e somou ${reais(lancado)}. $normal.',
      EstadoFixo.diferente =>
        '$quando veio ${reais(lancado)}. $normal: '
            '${reais(diferenca.abs())} a ${diferenca > 0 ? 'mais' : 'menos'}.',
      EstadoFixo.faltou when mesDeHoje && vence != null =>
        '$conta venceu dia ${vence.day} e ainda não foi lançado. $normal.',
      EstadoFixo.faltou => '$quando não foi lançado. $normal.',
      EstadoFixo.esperado when vence != null =>
        '$conta vence dia ${vence.day} e ainda não foi lançado.',
      EstadoFixo.esperado => '$conta ainda não foi lançado neste mês.',
    };
  }
}

/// Os gastos fixos de [DadosDespesas], prontos para perguntar mês a mês.
class GastosFixos {
  final DateTime hoje;
  final IndiceDespesas _indice;
  final _valores = <String, List<ValorFixo>>{};
  final _lancados = <(String, Competencia), (int, double)>{};
  final _explicacoes = <(String, Competencia), ExplicacaoFixo>{};
  final List<ContaDespesa> _contas;

  GastosFixos(DadosDespesas dados, this.hoje, {IndiceDespesas? indice})
    : _indice = indice ?? dados.indice,
      _contas = dados.contas {
    for (final f in dados.valoresFixos) {
      (_valores[_indice.nome(f.conta)] ??= []).add(f);
    }
    for (final lista in _valores.values) {
      lista.sort((a, b) => a.aPartirDe.compareTo(b.aPartirDe));
    }
    for (final g in dados.contasDoMes) {
      final nome = _indice.nome(g.conta);
      if (_valores.containsKey(nome)) {
        final (vezes, soma) = _lancados[(nome, g.mes)] ?? (0, 0.0);
        _lancados[(nome, g.mes)] = (vezes + 1, soma + g.valor);
      }
    }
    for (final e in dados.explicacoesFixos) {
      _explicacoes[(_indice.nome(e.conta), e.mes)] = e;
    }
  }

  /// O valor combinado de [conta] em [mes], ou null se ela não é fixa nesse
  /// mês.
  ValorFixo? valorEm(String conta, Competencia mes) {
    final valor = _valores[_indice.nome(conta)]
        ?.where((f) => f.aPartirDe.compareTo(mes) <= 0)
        .lastOrNull;
    return valor == null || valor.encerrado ? null : valor;
  }

  /// Os tipos marcados como fixos que ainda não têm o valor combinado.
  List<ContaDespesa> get semValor => [
    for (final c in _contas)
      if (c.emUso &&
          c.tipo == TipoConta.fixa &&
          valorEm(c.nome, Competencia.de(hoje)) == null)
        c,
  ];

  /// Como está cada gasto fixo em [mes], na ordem do vencimento.
  List<FixoDoMes> doMes(Competencia mes) {
    final atual = Competencia.de(hoje);
    final lista = [
      for (final c in _contas)
        if (c.emUso)
          if (valorEm(c.nome, mes) case final fixo?)
            _comparar(fixo, mes, atual),
    ];
    return lista..sort((a, b) {
      final porDia = (a.fixo.diaVencimento ?? 99).compareTo(
        b.fixo.diaVencimento ?? 99,
      );
      return porDia != 0
          ? porDia
          : _indice.nome(a.conta).compareTo(_indice.nome(b.conta));
    });
  }

  FixoDoMes _comparar(ValorFixo fixo, Competencia mes, Competencia atual) {
    final chave = (_indice.nome(fixo.conta), mes);
    final (vezes, soma) = _lancados[chave] ?? (0, 0.0);
    final lancado = centavos(soma);
    final vence = fixo.vencimentoEm(mes);
    final passou =
        mes.compareTo(atual) < 0 ||
        (mes == atual && vence != null && diasEntre(vence, hoje) > 0);
    final estado = vezes == 0
        ? (passou ? EstadoFixo.faltou : EstadoFixo.esperado)
        : (lancado - fixo.valor).abs() <= fixo.variacao + 0.005
        ? EstadoFixo.certo
        : EstadoFixo.diferente;
    final explicacao = _explicacoes[chave];
    final aindaVale =
        explicacao != null && (explicacao.valorVisto - lancado).abs() <= 0.005;
    return FixoDoMes(
      fixo: fixo,
      mes: mes,
      vezes: vezes,
      lancado: lancado,
      estado: estado,
      explicacao: aindaVale ? explicacao : null,
      mesDeHoje: mes == atual,
    );
  }

  /// Os que estão diferentes do combinado sem explicação, do mais novo para o
  /// mais antigo.
  List<FixoDoMes> get alertas {
    final lista = <FixoDoMes>[];
    var mes = Competencia.de(hoje);
    for (var i = 0; i <= mesesDeAvisoDosFixos; i++) {
      lista.addAll(doMes(mes).where((f) => f.alerta));
      mes = mes.anterior;
    }
    return lista;
  }

  /// Quanto [conta] somou no último mês em que foi lançada, para sugerir o
  /// valor combinado.
  static double? ultimoValor(DadosDespesas dados, String conta) {
    final indice = dados.indice;
    final nome = indice.nome(conta);
    final doTipo = dados.contasDoMes.where((g) => indice.nome(g.conta) == nome);
    if (doTipo.isEmpty) {
      return null;
    }
    final ultimo = doTipo
        .map((g) => g.mes)
        .reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    return centavos(
      doTipo.where((g) => g.mes == ultimo).fold(0.0, (s, g) => s + g.valor),
    );
  }
}

/// O que está combinado para [conta] a cada mês, como a tela de mudar mostra.
String retratoDoCombinado(DadosDespesas dados, String conta) => retrato(
  [
    for (final f in dados.valoresFixos)
      if (normalizar(f.conta) == normalizar(conta))
        '${f.aPartirDe.iso} ${centavos(f.valor)} ${f.diaVencimento} '
            '${centavos(f.variacao)}',
  ]..sort(),
);

/// Como um gasto fixo veio no mês e o que estava combinado.
String retratoDoFixo(FixoDoMes f) =>
    retrato([f.mes.iso, f.vezes, centavos(f.lancado), centavos(f.fixo.valor)]);
