import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/validacoes.dart';

/// O que é um pagamento da colheita.
enum TipoPagamentoColheita {
  /// Paga os dias escolhidos.
  acerto('acerto'),

  /// Dinheiro entregue antes, descontado em um acerto depois.
  adiantamento('adiantamento');

  /// Texto gravado no banco.
  final String codigo;

  const TipoPagamentoColheita(this.codigo);

  static TipoPagamentoColheita deCodigo(String codigo) => values.firstWhere(
    (t) => t.codigo == codigo.trim().toLowerCase(),
    orElse: () => throw DadoInvalidoException('pagamento', 'tipo desconhecido'),
  );
}

/// Como a pessoa recebeu.
enum FormaPagamentoColheita {
  pix('Pix'),
  cheque('Cheque'),
  dinheiro('Dinheiro'),
  transferencia('Transferência');

  /// Texto gravado no banco e mostrado na tela.
  final String texto;

  const FormaPagamentoColheita(this.texto);

  static FormaPagamentoColheita deTexto(String texto) => values.firstWhere(
    (f) => f.texto == texto.trim(),
    orElse: () => throw DadoInvalidoException(
      'forma de pagamento',
      'escolha Pix, cheque, dinheiro ou transferência',
    ),
  );
}

/// O cheque entregue à pessoa.
class ChequeColheita {
  final String numero;
  final String banco;

  /// Dia combinado para descontar, quando existe. O desconto de verdade só se
  /// sabe quando a pessoa vai ao banco.
  final DateTime? bomPara;

  ChequeColheita({
    required String numero,
    required String banco,
    DateTime? bomPara,
  }) : numero = dentroDoLimite(
         textoObrigatorio(numero, 'número do cheque'),
         'número do cheque',
         20,
       )!,
       banco = dentroDoLimite(
         textoObrigatorio(banco, 'banco do cheque'),
         'banco do cheque',
         60,
       )!,
       bomPara = bomPara == null
           ? null
           : DateTime(bomPara.year, bomPara.month, bomPara.day);
}

/// Dinheiro pago a uma pessoa pela colheita (tabela `pagamento_colheita`).
///
/// Um pagamento errado não é apagado: ele é desfeito, continua na lista de
/// recibos com quem desfez e quando, e deixa de contar nas somas.
class PagamentoColheita extends Entidade {
  final int pessoaId;
  final TipoPagamentoColheita tipo;
  final DateTime data;

  /// Acerto: alqueires dos dias escolhidos.
  final double? alqueires;

  /// Acerto: quanto valeu a colheita dos dias escolhidos.
  final double? valorColheita;

  /// Acerto: quanto foi descontado de adiantamentos anteriores.
  final double desconto;

  /// Quanto a pessoa recebeu de fato.
  final double valor;

  /// Nula só quando o adiantamento cobriu o acerto inteiro.
  final FormaPagamentoColheita? forma;

  /// Chave usada neste Pix. O cadastro da pessoa pode mudar depois.
  final String? chavePix;
  final ChequeColheita? cheque;

  final String? criadoPor;
  final DateTime? criadoEm;
  final String? desfeitoPor;
  final DateTime? desfeitoEm;

  PagamentoColheita._({
    required this.pessoaId,
    required this.tipo,
    required DateTime data,
    required this.valor,
    this.alqueires,
    this.valorColheita,
    this.desconto = 0,
    this.forma,
    String? chavePix,
    this.cheque,
    this.criadoPor,
    this.criadoEm,
    this.desfeitoPor,
    this.desfeitoEm,
    super.id,
  }) : data = DateTime(data.year, data.month, data.day),
       chavePix = dentroDoLimite(textoOpcional(chavePix), 'chave Pix', 77) {
    if (pessoaId <= 0) {
      throw DadoInvalidoException('pessoa', 'escolha quem vai receber');
    }
    if (valor > 0 && forma == null) {
      throw DadoInvalidoException(
        'forma de pagamento',
        'escolha Pix, cheque, dinheiro ou transferência',
      );
    }
    if (forma == FormaPagamentoColheita.pix && this.chavePix == null) {
      throw DadoInvalidoException('chave Pix', 'preencha a chave da pessoa');
    }
    if (forma == FormaPagamentoColheita.cheque && cheque == null) {
      throw DadoInvalidoException('cheque', 'preencha o número e o banco');
    }
  }

  /// Acerto de dias colhidos: [alqueires] que valeram [valorColheita], menos o
  /// [desconto] de adiantamento.
  factory PagamentoColheita.acerto({
    required int pessoaId,
    required DateTime data,
    required double alqueires,
    required double valorColheita,
    double desconto = 0,
    FormaPagamentoColheita? forma,
    String? chavePix,
    ChequeColheita? cheque,
    String? criadoPor,
    DateTime? criadoEm,
    String? desfeitoPor,
    DateTime? desfeitoEm,
    int? id,
  }) {
    if (alqueires <= 0 || valorColheita <= 0) {
      throw DadoInvalidoException('acerto', 'marque dias com colheita');
    }
    if (desconto < 0 || centesimos(desconto) > centesimos(valorColheita)) {
      throw DadoInvalidoException(
        'desconto do adiantamento',
        'não pode passar do valor da colheita',
      );
    }
    final valor = (centesimos(valorColheita) - centesimos(desconto)) / 100;
    return PagamentoColheita._(
      pessoaId: pessoaId,
      tipo: TipoPagamentoColheita.acerto,
      data: data,
      alqueires: alqueires,
      valorColheita: valorColheita,
      desconto: desconto,
      valor: valor,
      forma: valor > 0 ? forma : null,
      chavePix: valor > 0 && forma == FormaPagamentoColheita.pix
          ? chavePix
          : null,
      cheque: valor > 0 && forma == FormaPagamentoColheita.cheque
          ? cheque
          : null,
      criadoPor: criadoPor,
      criadoEm: criadoEm,
      desfeitoPor: desfeitoPor,
      desfeitoEm: desfeitoEm,
      id: id,
    );
  }

  /// Dinheiro entregue antes do acerto.
  factory PagamentoColheita.adiantamento({
    required int pessoaId,
    required DateTime data,
    required double valor,
    required FormaPagamentoColheita forma,
    String? chavePix,
    ChequeColheita? cheque,
    String? criadoPor,
    DateTime? criadoEm,
    String? desfeitoPor,
    DateTime? desfeitoEm,
    int? id,
  }) {
    if (!valor.isFinite || valor < 0.01) {
      throw DadoInvalidoException('valor', 'deve ser maior que zero');
    }
    if (valor > 99999999.99) {
      throw DadoInvalidoException('valor', 'número grande demais');
    }
    return PagamentoColheita._(
      pessoaId: pessoaId,
      tipo: TipoPagamentoColheita.adiantamento,
      data: data,
      valor: valor,
      forma: forma,
      chavePix: forma == FormaPagamentoColheita.pix ? chavePix : null,
      cheque: forma == FormaPagamentoColheita.cheque ? cheque : null,
      criadoPor: criadoPor,
      criadoEm: criadoEm,
      desfeitoPor: desfeitoPor,
      desfeitoEm: desfeitoEm,
      id: id,
    );
  }

  bool get acerto => tipo == TipoPagamentoColheita.acerto;

  bool get desfeito => desfeitoEm != null;

  /// Este pagamento marcado como desfeito.
  PagamentoColheita desfeitoPorAlguem(String por, DateTime quando) =>
      PagamentoColheita._(
        pessoaId: pessoaId,
        tipo: tipo,
        data: data,
        alqueires: alqueires,
        valorColheita: valorColheita,
        desconto: desconto,
        valor: valor,
        forma: forma,
        chavePix: chavePix,
        cheque: cheque,
        criadoPor: criadoPor,
        criadoEm: criadoEm,
        desfeitoPor: por,
        desfeitoEm: quando,
        id: id,
      );
}
