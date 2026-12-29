/// A folha de pagamento (abas "Folha 2026" e "Folha 2025" da planilha) dentro
/// do Caderno.
///
/// ATENÇÃO: são dados pessoais dos funcionários (salário, faltas,
/// afastamentos). Ficam só no computador da fazenda (`dados/folha/`, fora do
/// git) ou no MySQL com o usuário próprio da folha. Nunca em arquivo do
/// repositório, nem em teste ou exemplo com nome de verdade.
///
/// Da aba vêm três coisas; os resumos (tabelas 1 a 4) são calculados aqui:
/// - tabela 6, um lançamento por funcionário e mês ([LancamentoFolha]);
/// - tabela 5, as ocorrências (férias, afastamentos, demissões);
/// - da tabela 1, só as guias do mês (INSS total e FGTS), que não são de um
///   funcionário só ([GuiasDoMes]).
library;

import 'package:caderno_fazenda/despesas/modelos_despesas.dart'
    show Competencia;
import 'package:caderno_fazenda/notas/texto_simples.dart';

export 'package:caderno_fazenda/despesas/modelos_despesas.dart'
    show Competencia;

/// Uma linha da tabela 6: o holerite de um funcionário em um mês.
class LancamentoFolha {
  final Competencia mes;
  final String codigo;
  final String funcionario;
  final String cargo;
  final String vinculo;
  final String situacao;
  final double salarioBase;

  /// Proventos (bruto).
  final double proventos;

  /// Afastamento pago pelo INSS (doença/acidente acima de 15 dias): aparece
  /// como provento e desconto ao mesmo tempo e não é custo da fazenda.
  final double afastamentoInss;
  final double adiantamentoSalarial;
  final double adiantamentoFerias;
  final double inssDescontado;
  final double faltasValor;
  final int diasFalta;
  final double totalDescontos;
  final double liquido;

  /// Rescisão (TRCT) a pagar.
  final double rescisao;
  final double fgts;
  final String ocorrencia;

  /// Link do holerite em PDF, se houver.
  final String holerite;

  const LancamentoFolha({
    required this.mes,
    this.codigo = '',
    required this.funcionario,
    this.cargo = '',
    this.vinculo = '',
    this.situacao = '',
    this.salarioBase = 0,
    this.proventos = 0,
    this.afastamentoInss = 0,
    this.adiantamentoSalarial = 0,
    this.adiantamentoFerias = 0,
    this.inssDescontado = 0,
    this.faltasValor = 0,
    this.diasFalta = 0,
    this.totalDescontos = 0,
    this.liquido = 0,
    this.rescisao = 0,
    this.fgts = 0,
    this.ocorrencia = '',
    this.holerite = '',
  });

  /// Adiantamento salarial (vale) + adiantamento de férias, já pagos antes
  /// do fechamento.
  double get adiantamentos => adiantamentoSalarial + adiantamentoFerias;

  /// O que pagar no fechamento: líquido do holerite + rescisão.
  double get aPagarNoFechamento => liquido + rescisao;

  /// Tudo o que o funcionário recebeu no mês: adiantamentos + líquido +
  /// rescisão.
  double get totalRecebido => adiantamentos + liquido + rescisao;

  /// Custo da fazenda com o funcionário: bruto - afastamento pago pelo INSS
  /// + FGTS (o INSS da empresa entra no resumo do mês, pela guia).
  double get custo => proventos - afastamentoInss + fgts;

  String get chaveFuncionario => chaveDoFuncionario(funcionario);
}

/// Para comparar nomes sem ligar para acento, maiúscula e pontuação. Dois nomes
/// iguais para o banco têm a mesma chave: ele não guarda os dois.
String chaveDoFuncionario(String nome) => normalizar(comoNoBanco(nome));

/// As guias de um mês (tabela 1 da aba): não são de um funcionário só.
class GuiasDoMes {
  final Competencia mes;

  /// Guia do INSS do mês (DCTFWeb), o total.
  final double guiaInss;

  /// FGTS do mês (FGTS Digital).
  final double fgtsMes;
  final double fgtsRescisorio;

  /// Link do extrato/holerites do mês em PDF, se houver.
  final String holerite;

  const GuiasDoMes({
    required this.mes,
    this.guiaInss = 0,
    this.fgtsMes = 0,
    this.fgtsRescisorio = 0,
    this.holerite = '',
  });
}

/// Uma linha da tabela 5: férias, afastamento, licença, demissão.
class OcorrenciaFolha {
  final Competencia mes;
  final String funcionario;
  final String texto;

  const OcorrenciaFolha({
    required this.mes,
    required this.funcionario,
    required this.texto,
  });
}

/// Tudo o que a folha guarda.
class DadosFolha {
  final List<LancamentoFolha> lancamentos;
  final List<GuiasDoMes> guias;
  final List<OcorrenciaFolha> ocorrencias;

  DadosFolha({
    List<LancamentoFolha>? lancamentos,
    List<GuiasDoMes>? guias,
    List<OcorrenciaFolha>? ocorrencias,
  }) : lancamentos = lancamentos ?? [],
       guias = guias ?? [],
       ocorrencias = ocorrencias ?? [];

  bool get vazio => lancamentos.isEmpty && guias.isEmpty && ocorrencias.isEmpty;

  /// Os meses que têm algum lançamento, do mais antigo para o mais novo.
  List<Competencia> get meses =>
      {for (final l in lancamentos) l.mes}.toList()..sort();

  List<LancamentoFolha> doMes(Competencia mes) => [
    for (final l in lancamentos)
      if (l.mes == mes) l,
  ];

  GuiasDoMes? guiasDe(Competencia mes) {
    for (final g in guias) {
      if (g.mes == mes) {
        return g;
      }
    }
    return null;
  }

  /// Os nomes dos funcionários, em ordem alfabética, sem repetir.
  List<String> get funcionarios {
    final porChave = <String, String>{};
    for (final l in lancamentos) {
      porChave.putIfAbsent(l.chaveFuncionario, () => l.funcionario);
    }
    final nomes = porChave.values.toList()
      ..sort((a, b) => normalizar(a).compareTo(normalizar(b)));
    return nomes;
  }

  /// Junta [novos] a estes dados: os meses que vieram em [novos] substituem
  /// os mesmos meses daqui; os outros meses ficam como estão. Assim trazer a
  /// "Folha 2025" não apaga a 2026.
  DadosFolha juntar(DadosFolha novos) {
    final meses = {
      for (final l in novos.lancamentos) l.mes,
      for (final g in novos.guias) g.mes,
    };
    final mesesOcorrencias = {
      ...meses,
      for (final o in novos.ocorrencias) o.mes,
    };
    return DadosFolha(
      lancamentos: [
        for (final l in lancamentos)
          if (!meses.contains(l.mes)) l,
        ...novos.lancamentos,
      ]..sort((a, b) => a.mes.compareTo(b.mes)),
      guias: [
        for (final g in guias)
          if (!meses.contains(g.mes)) g,
        ...novos.guias,
      ]..sort((a, b) => a.mes.compareTo(b.mes)),
      ocorrencias: [
        for (final o in ocorrencias)
          if (!mesesOcorrencias.contains(o.mes)) o,
        ...novos.ocorrencias,
      ]..sort((a, b) => a.mes.compareTo(b.mes)),
    );
  }

  DadosFolha copiar() => DadosFolha(
    lancamentos: List.of(lancamentos),
    guias: List.of(guias),
    ocorrencias: List.of(ocorrencias),
  );
}
