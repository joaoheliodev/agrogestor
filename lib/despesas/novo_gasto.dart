import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';

/// Um pagamento para lançar, junto com o gasto ou depois.
class NovoPagamento {
  final FormaPagamento forma;

  /// Null quando paga o gasto inteiro (ou o que falta dele).
  final double? valor;

  /// O dia do pagamento, ou da entrega do cheque. Null: o dia do gasto.
  final DateTime? data;
  final String numeroCheque;
  final String chequeBanco;
  final DateTime? bomPara;
  final String quemRecebeu;
  final String observacao;

  /// A linha do extrato do banco que é este pagamento, quando ele nasceu dela.
  final int? idSaida;

  const NovoPagamento({
    required this.forma,
    this.valor,
    this.data,
    this.numeroCheque = '',
    this.chequeBanco = '',
    this.bomPara,
    this.quemRecebeu = '',
    this.observacao = '',
    this.idSaida,
  });
}

/// Um gasto para lançar ou, na correção, como ele deve ficar.
class NovoGasto {
  /// O tipo do gasto (nome no cadastro).
  final String conta;

  /// O que foi comprado ou pago. Só pode faltar num tipo fixo (o nome já diz)
  /// ou quando ninguém sabe o que foi ([naoIdentificado]).
  final String descricao;
  final double valor;
  final DateTime data;

  /// De qual mês é o gasto. Null: o mês da [data].
  final Competencia? mes;
  final DateTime? vencimento;

  /// Os funcionários a quem o gasto se refere (`id_pessoa_equipe`). O valor é
  /// dividido em partes iguais.
  final List<int> pessoas;
  final String observacao;
  final bool naoIdentificado;
  final String explicacao;

  /// Cria o tipo [conta] se ele ainda não existe no cadastro.
  final bool contaNova;

  /// Null quando ainda não foi pago.
  final FormaPagamento? forma;

  /// O dia do pagamento, ou da entrega do cheque. Null: o dia do gasto.
  final DateTime? dataPagamento;
  final String numeroCheque;
  final String chequeBanco;
  final DateTime? bomPara;
  final String quemRecebeu;

  /// De onde veio, quando não foi digitado (o acerto da colheita). O tipo
  /// [conta] é criado se faltar.
  final OrigemGasto? origem;

  /// A linha do extrato do banco que é este gasto, quando ele nasceu dela.
  final int? idSaida;

  const NovoGasto({
    required this.conta,
    this.descricao = '',
    required this.valor,
    required this.data,
    this.mes,
    this.vencimento,
    this.pessoas = const [],
    this.observacao = '',
    this.naoIdentificado = false,
    this.explicacao = '',
    this.contaNova = false,
    this.forma,
    this.dataPagamento,
    this.numeroCheque = '',
    this.chequeBanco = '',
    this.bomPara,
    this.quemRecebeu = '',
    this.origem,
    this.idSaida,
  });

  /// O pagamento que vai junto. Null quando ainda não foi pago.
  NovoPagamento? get pagamento => forma == null
      ? null
      : NovoPagamento(
          forma: forma!,
          valor: valor,
          data: dataPagamento,
          numeroCheque: numeroCheque,
          chequeBanco: chequeBanco,
          bomPara: bomPara,
          quemRecebeu: quemRecebeu,
          idSaida: idSaida,
        );
}

/// O gasto lançado, com o pagamento quando já foi pago.
class ResultadoGasto {
  final ContaDoMes gasto;
  final Pagamento? pagamento;

  /// O gasto fixo do mês, quando o que está lançado dele não é o combinado.
  final FixoDoMes? fixoDiferente;

  const ResultadoGasto(this.gasto, this.pagamento, {this.fixoDiferente});
}
