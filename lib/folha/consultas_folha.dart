/// Os resumos da folha que a planilha faz com fórmulas (tabelas 1 a 4),
/// calculados a partir dos lançamentos.
library;

import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// O 5º dia útil do mês seguinte a [mes], prazo do salário. Como na
/// planilha, sábado conta como dia útil e feriados não são descontados.
DateTime quintoDiaUtil(Competencia mes) {
  final seguinte = mes.seguinte;
  var dia = DateTime(seguinte.ano, seguinte.mes);
  var uteis = 0;
  while (true) {
    if (dia.weekday != DateTime.sunday) {
      uteis++;
      if (uteis == 5) {
        return dia;
      }
    }
    dia = DateTime(dia.year, dia.month, dia.day + 1);
  }
}

/// Vencimento do INSS (DCTFWeb) e do FGTS Digital: dia 20 do mês seguinte.
/// Se cair no fim de semana, paga antes (sexta-feira). Feriados não são
/// descontados.
DateTime vencimentoDasGuias(Competencia mes) {
  final seguinte = mes.seguinte;
  final dia20 = DateTime(seguinte.ano, seguinte.mes, 20);
  return switch (dia20.weekday) {
    DateTime.saturday => DateTime(seguinte.ano, seguinte.mes, 19),
    DateTime.sunday => DateTime(seguinte.ano, seguinte.mes, 18),
    _ => dia20,
  };
}

double _soma(Iterable<LancamentoFolha> l, double Function(LancamentoFolha) f) =>
    centavos(l.fold(0.0, (s, x) => s + f(x)));

/// A tabela 1 da aba: o resumo de um mês.
class ResumoMesFolha {
  final Competencia mes;

  /// Quantos lançamentos (pessoas na folha) o mês tem.
  final int funcionarios;
  final double proventos;
  final double afastamentoInss;
  final double adiantamentos;
  final double liquido;
  final double rescisoes;
  final double inssDescontado;
  final double fgtsFuncionarios;

  /// Null quando a guia do mês não foi informada.
  final GuiasDoMes? guias;

  const ResumoMesFolha({
    required this.mes,
    required this.funcionarios,
    required this.proventos,
    required this.afastamentoInss,
    required this.adiantamentos,
    required this.liquido,
    required this.rescisoes,
    required this.inssDescontado,
    required this.fgtsFuncionarios,
    required this.guias,
  });

  /// Líquido + rescisões: o que pagar no fechamento.
  double get aPagarNoFechamento => centavos(liquido + rescisoes);

  DateTime get pagarSalariosAte => quintoDiaUtil(mes);
  DateTime get vencimentoGuias => vencimentoDasGuias(mes);

  /// INSS da empresa: guia total - INSS descontado dos funcionários.
  double? get inssEmpresa =>
      guias == null ? null : centavos(guias!.guiaInss - inssDescontado);

  /// FGTS do mês: o da guia, se houver; senão a soma dos holerites.
  double get fgts =>
      guias == null || guias!.fgtsMes == 0 ? fgtsFuncionarios : guias!.fgtsMes;

  /// Custo do mês: bruto (sem o afastamento pago pelo INSS) + FGTS + FGTS
  /// rescisório + INSS da empresa.
  double get custoTotal => centavos(
    proventos -
        afastamentoInss +
        fgts +
        (guias?.fgtsRescisorio ?? 0) +
        (inssEmpresa ?? 0),
  );
}

ResumoMesFolha resumoDoMes(DadosFolha dados, Competencia mes) {
  final l = dados.doMes(mes);
  return ResumoMesFolha(
    mes: mes,
    funcionarios: l.length,
    proventos: _soma(l, (x) => x.proventos),
    afastamentoInss: _soma(l, (x) => x.afastamentoInss),
    adiantamentos: _soma(l, (x) => x.adiantamentos),
    liquido: _soma(l, (x) => x.liquido),
    rescisoes: _soma(l, (x) => x.rescisao),
    inssDescontado: _soma(l, (x) => x.inssDescontado),
    fgtsFuncionarios: _soma(l, (x) => x.fgts),
    guias: dados.guiasDe(mes),
  );
}

/// O resumo de cada mês do [ano] que tem lançamento.
List<ResumoMesFolha> resumoDoAno(DadosFolha dados, int ano) => [
  for (final m in dados.meses)
    if (m.ano == ano) resumoDoMes(dados, m),
];

/// A tabela 4 da aba: o ano de um funcionário.
class ResumoFuncionario {
  final String funcionario;
  final int meses;
  final double proventos;
  final double adiantamentos;
  final double liquido;
  final double rescisao;
  final double totalRecebido;
  final double custo;
  final int diasFalta;
  final double faltasValor;

  const ResumoFuncionario({
    required this.funcionario,
    required this.meses,
    required this.proventos,
    required this.adiantamentos,
    required this.liquido,
    required this.rescisao,
    required this.totalRecebido,
    required this.custo,
    required this.diasFalta,
    required this.faltasValor,
  });
}

/// Os lançamentos de um funcionário no [ano], mês a mês.
List<LancamentoFolha> historicoDoFuncionario(
  DadosFolha dados,
  String funcionario,
  int ano,
) {
  final chave = chaveDoFuncionario(funcionario);
  return [
    for (final l in dados.lancamentos)
      if (l.mes.ano == ano && l.chaveFuncionario == chave) l,
  ]..sort((a, b) => a.mes.compareTo(b.mes));
}

/// O resumo do [ano] de cada funcionário, em ordem alfabética.
List<ResumoFuncionario> resumoPorFuncionario(DadosFolha dados, int ano) {
  final grupos = <String, List<LancamentoFolha>>{};
  for (final l in dados.lancamentos) {
    if (l.mes.ano == ano) {
      grupos.putIfAbsent(l.chaveFuncionario, () => []).add(l);
    }
  }
  final lista = [
    for (final g in grupos.values)
      ResumoFuncionario(
        funcionario: g.first.funcionario,
        meses: g.length,
        proventos: _soma(g, (x) => x.proventos),
        adiantamentos: _soma(g, (x) => x.adiantamentos),
        liquido: _soma(g, (x) => x.liquido),
        rescisao: _soma(g, (x) => x.rescisao),
        totalRecebido: _soma(g, (x) => x.totalRecebido),
        custo: _soma(g, (x) => x.custo),
        diasFalta: g.fold(0, (s, x) => s + x.diasFalta),
        faltasValor: _soma(g, (x) => x.faltasValor),
      ),
  ];
  lista.sort(
    (a, b) => normalizar(a.funcionario).compareTo(normalizar(b.funcionario)),
  );
  return lista;
}

/// Procura funcionários pelo pedaço do nome (sem ligar para acento).
List<String> procurarFuncionario(DadosFolha dados, String texto) {
  final busca = normalizar(texto);
  if (busca.isEmpty) {
    return const [];
  }
  return [
    for (final nome in dados.funcionarios)
      if (normalizar(nome).contains(busca)) nome,
  ];
}

/// Os erros que a conferência da folha acha.
enum TipoProblemaFolha {
  liquidoNaoBate('Líquido diferente de bruto - descontos'),
  funcionarioRepetido('Funcionário lançado duas vezes no mesmo mês'),
  semGuias('Mês sem as guias de INSS e FGTS'),
  guiaSemLancamento('Guias de um mês sem nenhum lançamento');

  final String titulo;

  const TipoProblemaFolha(this.titulo);
}

class ProblemaFolha {
  final TipoProblemaFolha tipo;
  final String texto;

  const ProblemaFolha(this.tipo, this.texto);
}

/// Confere as contas de cada holerite e se cada mês tem as guias.
List<ProblemaFolha> conferirFolha(DadosFolha dados) {
  final problemas = <ProblemaFolha>[];
  final vistos = <String>{};
  for (final l in dados.lancamentos) {
    final esperado = l.proventos - l.totalDescontos;
    if ((esperado - l.liquido).abs() > 0.01) {
      problemas.add(
        ProblemaFolha(
          TipoProblemaFolha.liquidoNaoBate,
          '${l.mes.curto} ${l.funcionario}: bruto ${reais(l.proventos)} - '
          'descontos ${reais(l.totalDescontos)} = ${reais(esperado)}, mas o '
          'líquido é ${reais(l.liquido)}',
        ),
      );
    }
    if (!vistos.add('${l.mes.iso}|${l.chaveFuncionario}')) {
      problemas.add(
        ProblemaFolha(
          TipoProblemaFolha.funcionarioRepetido,
          '${l.mes.curto} ${l.funcionario}',
        ),
      );
    }
  }
  for (final m in dados.meses) {
    if (dados.guiasDe(m) == null) {
      problemas.add(ProblemaFolha(TipoProblemaFolha.semGuias, m.curto));
    }
  }
  final meses = dados.meses.toSet();
  for (final g in dados.guias) {
    if (!meses.contains(g.mes)) {
      problemas.add(
        ProblemaFolha(TipoProblemaFolha.guiaSemLancamento, g.mes.curto),
      );
    }
  }
  return problemas;
}

/// O que impede gravar a folha no banco: o mesmo funcionário duas vezes no
/// mesmo mês, ou duas linhas de guias para o mesmo mês. Vazio = pode gravar.
List<String> ligacoesDaFolhaQueFaltam(DadosFolha dados) {
  final repetidos = <String>[];
  final vistos = <String>{};
  for (final l in dados.lancamentos) {
    if (!vistos.add('${l.mes.iso}|${l.chaveFuncionario}')) {
      repetidos.add('${l.funcionario} duas vezes em ${l.mes.curto}');
    }
  }
  final meses = <String>{};
  for (final g in dados.guias) {
    if (!meses.add(g.mes.iso)) {
      repetidos.add('guias de ${g.mes.curto} duas vezes');
    }
  }
  return repetidos.toSet().toList();
}
