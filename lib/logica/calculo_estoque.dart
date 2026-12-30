import 'package:caderno_fazenda/logica/calculo_desperdicio.dart';
import 'package:caderno_fazenda/logica/calculos_calda.dart';

/// Situação física de um insumo no galpão da fazenda.
enum SituacaoEstoque {
  /// Ainda não há entrada física registrada para comparar com o consumo.
  semEntradaInformada('Sem entrada registrada'),

  /// Há saldo positivo suficiente após descontar o consumo e as reservas.
  disponivel('Disponível'),

  /// Saldo positivo, porém abaixo de 20% do movimento de referência (o que
  /// entrou ou foi usado nos últimos 12 meses).
  estoqueBaixo('Estoque baixo'),

  /// Saldo insuficiente para cobrir aplicações já realizadas ou planejadas.
  faltaRepor('Falta repor'),

  /// Acabou e ninguém compra nem usa há mais de dois anos: não é falta, é
  /// produto que a fazenda deixou de usar.
  semUso('Sem uso há mais de 2 anos');

  /// Descrição curta em português para o usuário rural.
  final String texto;

  const SituacaoEstoque(this.texto);
}

/// Resultado do cálculo de saldo físico de um insumo.
class ResumoCalculoEstoque {
  /// Total que entrou no galpão, na unidade base (`L` ou `kg`).
  final double entradas;

  /// Total consumido em aplicações com dose realizada informada.
  final double consumoRealizado;

  /// Total previsto em aplicações ainda sem dose realizada.
  final double reservadoPendente;

  /// Saldo físico atual (`entradas - consumoRealizado`).
  final double saldoAtual;

  /// Saldo projetado após cumprir aplicações pendentes (`saldoAtual - reservadoPendente`).
  final double saldoAposReservado;

  /// Quanto falta para cobrir o déficit ou as aplicações pendentes (`>= 0`).
  final double faltaParaReservado;

  /// Sugestão de compra aplicando o fator de compra da fazenda sobre a falta.
  final double sugestaoCompra;

  /// Situação resumida do estoque.
  final SituacaoEstoque situacao;

  const ResumoCalculoEstoque({
    required this.entradas,
    required this.consumoRealizado,
    required this.reservadoPendente,
    required this.saldoAtual,
    required this.saldoAposReservado,
    required this.faltaParaReservado,
    required this.sugestaoCompra,
    required this.situacao,
  });
}

/// As medidas em que a pessoa escreve o que chegou ou o que contou.
const medidasDoGalpao = ['L', 'mL', 'kg', 'g', 'ton'];

/// Converte uma [quantidade] recebida em estoque ou nota física para a base
/// usada nas doses (`L` para `'L/ha'`, `kg` para `'kg/ha'`).
///
/// Aceita `'l'`, `'litro'`, `'litros'`, `'ml'`, `'mililitro'`, `'mililitros'`,
/// `'kg'`, `'quilo'`, `'quilos'`, `'g'`, `'grama'`, `'gramas'`, `'ton'`,
/// `'tonelada'`, `'toneladas'`.
///
/// Devolve `null` para unidades sem fator fixo de conversão (`'galão'`,
/// `'unidade'`), porque a fazenda não informa o volume por embalagem.
///
/// Lança [CaldaException] se [quantidade] não for finita e maior que zero.
({double quantidadeBase, String unidadeDoseBase})? normalizarEntradaEstoque(
  double quantidade,
  String unidade,
) {
  if (!quantidade.isFinite || quantidade <= 0) {
    throw CaldaException('A quantidade deve ser maior que zero.');
  }
  switch (unidade.trim().toLowerCase()) {
    case 'l':
    case 'litro':
    case 'litros':
      return (quantidadeBase: quantidade, unidadeDoseBase: 'L/ha');
    case 'ml':
    case 'mililitro':
    case 'mililitros':
      return (quantidadeBase: quantidade / 1000, unidadeDoseBase: 'L/ha');
    case 'kg':
    case 'quilo':
    case 'quilos':
    case 'quilograma':
    case 'quilogramas':
      return (quantidadeBase: quantidade, unidadeDoseBase: 'kg/ha');
    case 'g':
    case 'grama':
    case 'gramas':
      return (quantidadeBase: quantidade / 1000, unidadeDoseBase: 'kg/ha');
    case 'ton':
    case 't':
    case 'tonelada':
    case 'toneladas':
      return (quantidadeBase: quantidade * 1000, unidadeDoseBase: 'kg/ha');
    default:
      return null;
  }
}

/// Calcula saldo atual, saldo projetado após reservas, sugestão de reposição
/// e a [SituacaoEstoque] de um insumo.
///
/// O estoque está baixo quando sobra menos de 20% de [referencia]. Quem chama
/// passa o movimento dos últimos 12 meses; sem ela, vale tudo o que já entrou.
/// Comparar com tudo o que já entrou só serve no primeiro ano: depois de dez
/// anos, até um galpão cheio fica abaixo de 20% da soma de todas as compras.
///
/// [paradoHaMuitoTempo] diz que ninguém compra nem usa o produto há mais de
/// dois anos. Aí a falta não pede compra (veja [SituacaoEstoque.semUso]).
ResumoCalculoEstoque calcularSaldoEstoque({
  required double entradas,
  required bool temEntradaRegistrada,
  required double consumoRealizado,
  required double reservadoPendente,
  double fatorCompra = fatorCompraPadrao,
  double? referencia,
  bool paradoHaMuitoTempo = false,
}) {
  if (!entradas.isFinite || entradas < 0) {
    throw DesperdicioException('As entradas não podem ser negativas.');
  }
  if (!consumoRealizado.isFinite || consumoRealizado < 0) {
    throw DesperdicioException('O consumo realizado não pode ser negativo.');
  }
  if (!reservadoPendente.isFinite || reservadoPendente < 0) {
    throw DesperdicioException('O reservado pendente não pode ser negativo.');
  }

  final saldoAtual = entradas - consumoRealizado;
  final saldoAposReservado = saldoAtual - reservadoPendente;
  final semUso =
      paradoHaMuitoTempo && reservadoPendente == 0 && saldoAtual <= 0;
  final falta = saldoAposReservado < 0 ? -saldoAposReservado : 0.0;
  final sugestao = falta > 0 && !semUso
      ? quantidadeAComprar(falta, fator: fatorCompra)
      : 0.0;
  final base = referencia ?? entradas;

  final SituacaoEstoque situacao;
  if (!temEntradaRegistrada && entradas == 0) {
    situacao = SituacaoEstoque.semEntradaInformada;
  } else if (semUso) {
    situacao = SituacaoEstoque.semUso;
  } else if (saldoAposReservado < 0) {
    situacao = SituacaoEstoque.faltaRepor;
  } else if (temEntradaRegistrada && saldoAposReservado <= base * 0.2) {
    situacao = SituacaoEstoque.estoqueBaixo;
  } else {
    situacao = SituacaoEstoque.disponivel;
  }

  return ResumoCalculoEstoque(
    entradas: entradas,
    consumoRealizado: consumoRealizado,
    reservadoPendente: reservadoPendente,
    saldoAtual: saldoAtual,
    saldoAposReservado: saldoAposReservado,
    faltaParaReservado: falta,
    sugestaoCompra: sugestao,
    situacao: situacao,
  );
}
