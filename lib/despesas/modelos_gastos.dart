/// O que acompanha cada gasto além da conta e do valor: de quem é, de onde
/// veio, o valor combinado dos gastos fixos e as saídas do extrato do banco.
library;

import 'package:caderno_fazenda/despesas/competencia.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Quanto de um gasto cabe a um funcionário (`pessoa_equipe`).
class PessoaDoGasto {
  final int idPessoa;
  final double valor;

  const PessoaDoGasto(this.idPessoa, this.valor);

  @override
  bool operator ==(Object other) =>
      other is PessoaDoGasto &&
      other.idPessoa == idPessoa &&
      other.valor == valor;

  @override
  int get hashCode => Object.hash(idPessoa, valor);
}

/// Divide [valor] em partes iguais entre as [pessoas], sem perder centavo:
/// R$ 100,00 entre três dá 33,34, 33,33 e 33,33.
List<PessoaDoGasto> dividirEntre(double valor, Iterable<int> pessoas) {
  final ids = pessoas.toSet().toList()..sort();
  if (ids.isEmpty) {
    return const [];
  }
  final centavos = (valor * 100).round();
  final parte = centavos ~/ ids.length;
  final sobra = centavos % ids.length;
  return [
    for (final (i, id) in ids.indexed)
      PessoaDoGasto(id, (parte + (i < sobra ? 1 : 0)) / 100),
  ];
}

/// De onde veio um gasto que não foi digitado em "Lançar gasto".
///
/// O par [tipo] + [id] não se repete: lançar duas vezes o mesmo acerto da
/// colheita é recusado.
class OrigemGasto {
  /// `planilha`, `colheita`...
  final String tipo;

  /// O número do registro de origem. Null para o que veio da planilha.
  final int? id;

  const OrigemGasto(this.tipo, [this.id]);

  /// Trazido da planilha do Google: a planilha pode trocar ou tirar.
  static const OrigemGasto planilha = OrigemGasto('planilha');

  /// O [tipo] do gasto lançado pelo acerto da colheita: só muda por lá.
  static const String colheita = 'colheita';

  bool get daPlanilha => tipo == planilha.tipo;

  bool get daColheita => tipo == colheita;

  @override
  bool operator ==(Object other) =>
      other is OrigemGasto && other.tipo == tipo && other.id == id;

  @override
  int get hashCode => Object.hash(tipo, id);

  @override
  String toString() => id == null ? tipo : '$tipo $id';
}

/// O valor combinado de um gasto fixo, a partir de um mês.
///
/// Quando o aluguel sobe entra outra linha: os meses passados continuam
/// comparados com o valor da época.
class ValorFixo {
  final int? id;
  final String conta;
  final Competencia aPartirDe;

  /// Zero quando a conta deixou de ser fixa neste mês.
  final double valor;

  /// Dia do mês em que costuma vencer, se tiver.
  final int? diaVencimento;

  /// Quanto pode variar para mais ou para menos sem avisar (a luz nunca vem
  /// igual). Zero: qualquer diferença avisa.
  final double variacao;

  const ValorFixo({
    this.id,
    required this.conta,
    required this.aPartirDe,
    required this.valor,
    this.diaVencimento,
    this.variacao = 0,
  });

  /// Deixou de ser fixa a partir deste mês.
  bool get encerrado => valor <= 0;

  /// O vencimento em [mes]: dia 31 em mês curto vira o último dia dele.
  DateTime? vencimentoEm(Competencia mes) {
    final dia = diaVencimento;
    if (dia == null) {
      return null;
    }
    final ultimo = DateTime(mes.ano, mes.mes + 1, 0).day;
    return DateTime(mes.ano, mes.mes, dia > ultimo ? ultimo : dia);
  }

  ValorFixo comId(int id) => ValorFixo(
    id: id,
    conta: conta,
    aPartirDe: aPartirDe,
    valor: valor,
    diaVencimento: diaVencimento,
    variacao: variacao,
  );
}

/// Por que um gasto fixo veio diferente (ou não veio) em um mês.
class ExplicacaoFixo {
  final int? id;
  final String conta;
  final Competencia mes;
  final String texto;

  /// Quanto estava lançado quando foi explicado. Se o mês mudar depois, a
  /// explicação deixa de valer e o aviso volta.
  final double valorVisto;
  final String por;
  final DateTime? em;

  const ExplicacaoFixo({
    this.id,
    required this.conta,
    required this.mes,
    required this.texto,
    required this.valorVisto,
    this.por = '',
    this.em,
  });

  ExplicacaoFixo comId(int id) => ExplicacaoFixo(
    id: id,
    conta: conta,
    mes: mes,
    texto: texto,
    valorVisto: valorVisto,
    por: por,
    em: em,
  );
}

/// Uma saída de dinheiro do extrato do banco. As entradas não ficam
/// guardadas: aqui é só controle de gasto.
class SaidaDoBanco {
  final int? id;

  /// Qual conta do banco ("Banco 1, conta 12345-6").
  final String contaBanco;
  final DateTime data;

  /// Quanto saiu, sempre maior que zero.
  final double valor;

  /// O que o banco escreveu ("Pix enviado Fulano", "Cheque compensado").
  final String historico;
  final String documento;

  /// Identifica a linha, para o mesmo extrato importado de novo não repetir.
  final String chave;

  /// Por que esta saída não é um gasto ("transferência para a poupança").
  final String explicacao;
  final String explicadoPor;
  final DateTime? explicadoEm;
  final String importadoPor;
  final DateTime importadoEm;

  const SaidaDoBanco({
    this.id,
    this.contaBanco = '',
    required this.data,
    required this.valor,
    this.historico = '',
    this.documento = '',
    required this.chave,
    this.explicacao = '',
    this.explicadoPor = '',
    this.explicadoEm,
    this.importadoPor = '',
    required this.importadoEm,
  });

  bool get explicada => explicacao.isNotEmpty;

  SaidaDoBanco comId(int id) => _com(id, explicacao, explicadoPor, explicadoEm);

  /// A mesma saída com a [explicacao] nova. Vazia tira a que tinha.
  SaidaDoBanco explicadaCom(
    String explicacao, {
    String por = '',
    DateTime? em,
  }) => _com(id, explicacao, por, em);

  SaidaDoBanco _com(
    int? id,
    String explicacao,
    String explicadoPor,
    DateTime? explicadoEm,
  ) => SaidaDoBanco(
    id: id,
    contaBanco: contaBanco,
    data: data,
    valor: valor,
    historico: historico,
    documento: documento,
    chave: chave,
    explicacao: explicacao,
    explicadoPor: explicadoPor,
    explicadoEm: explicadoEm,
    importadoPor: importadoPor,
    importadoEm: importadoEm,
  );
}

/// Quanto havia na conta do banco no fim de um dia.
class SaldoDoBanco {
  final int? id;
  final String contaBanco;
  final DateTime data;
  final double valor;

  /// Veio do arquivo do extrato (`true`) ou foi digitado.
  final bool doExtrato;
  final String por;

  const SaldoDoBanco({
    this.id,
    this.contaBanco = '',
    required this.data,
    required this.valor,
    this.doExtrato = false,
    this.por = '',
  });

  /// A conta e o dia, sem se importar com acento nem maiúscula: só cabe um
  /// saldo em cada.
  (String, DateTime) get lugar => (normalizar(contaBanco), data);

  SaldoDoBanco comId(int id) => SaldoDoBanco(
    id: id,
    contaBanco: contaBanco,
    data: data,
    valor: valor,
    doExtrato: doExtrato,
    por: por,
  );
}
