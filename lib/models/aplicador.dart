import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/validacoes.dart';

/// Equipamento usado para aplicar calda nos talhões.
///
/// A fazenda tem três tipos de aplicador: `Trator`, `Drone` e `BombaCostal`.
/// Cada subclasse define o próprio [tipo] (igual ao valor gravado no banco) e
/// implementa [descreverCapacidade] e [origemDoRegistro] do seu jeito.
///
/// A capacidade é um limite máximo POR VIAGEM, não um volume fixo: o tanque
/// nem sempre é cheio, e uma aplicação maior que ele é feita em mais de uma
/// viagem. O cálculo das viagens fica na frente de Lógica
/// (`viagensNecessarias`) e é aplicado pelo serviço; aqui o aplicador só expõe
/// a sua capacidade máxima e garante que, quando informada, ela é maior que
/// zero.
/// A capacidade pode ficar nula: a do trator ainda não foi levantada.
abstract class Aplicador extends Entidade {
  String? _modelo;
  double? _capacidadeMaximaL;
  double? _capacidadeMaximaKg;

  Aplicador({
    super.id,
    String? modelo,
    double? capacidadeMaximaL,
    double? capacidadeMaximaKg,
  }) {
    this.modelo = modelo;
    this.capacidadeMaximaL = capacidadeMaximaL;
    this.capacidadeMaximaKg = capacidadeMaximaKg;
  }

  /// Modelo ou número do aplicador (ex.: `DJI`); nulo se não foi informado.
  String? get modelo => _modelo;

  set modelo(String? valor) {
    _modelo = dentroDoLimite(textoOpcional(valor), 'modelo', 100);
  }

  /// Capacidade máxima em litros; nula quando ainda não foi levantada.
  double? get capacidadeMaximaL => _capacidadeMaximaL;

  set capacidadeMaximaL(double? valor) {
    _capacidadeMaximaL = _capacidade(valor, 'capacidade máxima (L)');
  }

  /// Capacidade máxima em quilos; nula quando ainda não foi levantada.
  double? get capacidadeMaximaKg => _capacidadeMaximaKg;

  set capacidadeMaximaKg(double? valor) {
    _capacidadeMaximaKg = _capacidade(valor, 'capacidade máxima (kg)');
  }

  static double? _capacidade(double? valor, String campo) => cabeNaColuna(
    positivoOuNulo(valor, campo),
    campo,
    casas: 2,
    maximo: 99999999.99,
  );

  /// Tipo do aplicador, com o mesmo texto usado no banco:
  /// `trator`, `drone` ou `bomba costal`.
  String get tipo;

  /// Descreve a capacidade máxima do aplicador do jeito do seu tipo.
  String descreverCapacidade();

  /// Onde a fazenda registra as aplicações feitas com este tipo de aplicador.
  String origemDoRegistro();

  /// Capacidade máxima em texto, ex.: `70 L / 70 kg`.
  /// Mostra `não informada` quando nenhuma capacidade foi cadastrada.
  String get capacidadeMaximaTexto {
    var partes = [
      if (capacidadeMaximaL != null) '${_numero(capacidadeMaximaL!)} L',
      if (capacidadeMaximaKg != null) '${_numero(capacidadeMaximaKg!)} kg',
    ];
    return partes.isEmpty ? 'não informada' : partes.join(' / ');
  }

  /// Mostra `70` em vez de `70.0` quando o valor não tem casas decimais.
  static String _numero(double valor) => valor == valor.truncateToDouble()
      ? valor.toInt().toString()
      : valor.toString();

  /// Nome curto, com o tipo na frente: `Trator Valtra`, `Bomba costal 3`.
  String get nome =>
      nomeComRotulo('${tipo[0].toUpperCase()}${tipo.substring(1)}');

  /// Nome para mostrar nas listas: o [rotulo] do tipo (ex.: `Drone`) seguido do
  /// modelo ou, se não houver modelo, do id.
  ///
  /// Não repete o [rotulo] quando o modelo já começa com ele. No banco os
  /// modelos vêm como `Drone DJI` e `Bomba costal Jacto 1`: o nome continua
  /// `Drone DJI`, e não `Drone Drone DJI`.
  String nomeComRotulo(String rotulo) {
    final identificacao = modelo ?? id?.toString();
    if (identificacao == null) {
      return rotulo;
    }
    final texto = identificacao.toLowerCase();
    final inicio = rotulo.toLowerCase();
    final jaTemRotulo = texto == inicio || texto.startsWith('$inicio ');
    return jaTemRotulo ? identificacao : '$rotulo $identificacao';
  }
}
