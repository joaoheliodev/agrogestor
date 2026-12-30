import 'package:caderno_fazenda/exceptions/talhao_invalido_exception.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';

/// Pedaço de terra de uma [Area], medido em hectares.
///
/// O nome só precisa ser único dentro da própria área (essa regra fica no
/// serviço e no banco). A área do talhão não muda depois de criado; nome,
/// hectares e plantas podem ser corrigidos, sempre passando pela validação.
class Talhao extends Entidade {
  /// Área da propriedade a que o talhão pertence.
  final Area area;

  /// Maior número que cabe na coluna `INT` do banco.
  static const int _plantasMaximo = 2147483647;

  late String _nome;
  late double _hectares;
  int? _plantas;

  /// Cria o talhão.
  ///
  /// Lança [TalhaoInvalidoException] se [hectares] ou [plantas] (quando
  /// informado) não forem maiores que zero e `DadoInvalidoException` se [nome]
  /// estiver vazio.
  Talhao({
    required String nome,
    required double hectares,
    required this.area,
    int? plantas,
    super.id,
  }) {
    this.nome = nome;
    this.hectares = hectares;
    this.plantas = plantas;
  }

  /// Nome do talhão, sem espaços nas pontas.
  String get nome => _nome;

  set nome(String valor) {
    _nome = dentroDoLimite(
      textoObrigatorio(valor, 'nome do talhão'),
      'nome do talhão',
      100,
    )!;
  }

  /// Tamanho do talhão em hectares; sempre maior que zero.
  double get hectares => _hectares;

  set hectares(double valor) {
    if (!valor.isFinite || valor <= 0) {
      const motivo = 'área deve ser maior que zero';
      throw TalhaoInvalidoException(
        '${quantidadeBr(valor)} ha',
        motivo: motivo,
      );
    }
    cabeNaColuna(valor, 'hectares', casas: 2, maximo: 99999999.99);
    _hectares = valor;
  }

  /// Quantidade estimada de plantas (pés) no talhão; opcional.
  int? get plantas => _plantas;

  set plantas(int? valor) {
    if (valor != null && valor <= 0) {
      throw TalhaoInvalidoException(
        '$valor plantas',
        motivo: 'quantidade de plantas deve ser maior que zero',
      );
    }
    if (valor != null && valor > _plantasMaximo) {
      throw TalhaoInvalidoException(
        '$valor plantas',
        motivo: 'número grande demais',
      );
    }
    _plantas = valor;
  }

  // renomeado: o metodo devolve os dados do talhao, nao a area
  String obterDados() {
    return "nome:$nome - id:$id - hectares:$hectares - area:${area.nome}";
  }
}
