import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/aplicacao_aplicador.dart';
import 'package:caderno_fazenda/models/aplicacao_insumo.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/models/validacoes.dart';

/// Maior número de horas até a chuva que cabe no banco (`DECIMAL(6,2)`).
const double horasAteChuvaMaximo = 9999;

/// Uma aplicação feita na fazenda: o que foi aplicado, onde, com o quê, quando.
///
/// É a classe central do domínio e é feita por composição: uma [Operacao], um
/// [Aplicador], uma lista de [Talhao] (relação N:N, a ficha de papel chega a
/// somar dois talhões no mesmo lançamento) e uma lista de [AplicacaoInsumo]
/// (N:N com os insumos, porque a calda mistura várias marcas).
///
/// Regras que a própria classe garante: a data fica sem horário (no banco é
/// DATE), há ao menos um talhão e um insumo, e nenhum talhão ou insumo se
/// repete.
///
/// Guarda também o que pode obrigar a refazer o serviço: as horas entre o fim
/// da aplicação e a chuva e o imprevisto que obriga a reaplicar (chuva, sol,
/// vento...). O aviso de reaplicar é calculado com o limite de chuva em vigor.
/// O motivo fica gravado e é o que o BI agrupa.
class Aplicacao extends Entidade {
  /// Tipo de trabalho feito (ex.: pulverização).
  final Operacao operacao;

  /// Equipamento usado na aplicação. Quando foram vários, o primeiro.
  final Aplicador aplicador;

  /// Quanto cada equipamento fez, quando foram vários e alguém soube dizer. O
  /// primeiro é o [aplicador]. Vazia nas outras aplicações.
  final List<AplicacaoAplicador> equipamentos;

  final List<Talhao> _talhoes = [];
  final List<AplicacaoInsumo> _insumos = [];
  late DateTime _data;
  String? _observacao;
  double? _horasAteChuva;
  double? _caldaTotalL;

  /// Cria a aplicação. Lança `DadoInvalidoException` se faltar talhão ou
  /// insumo, ou se algum deles ou dos equipamentos estiver repetido.
  Aplicacao({
    required DateTime data,
    required this.operacao,
    required this.aplicador,
    required List<Talhao> talhoes,
    required List<AplicacaoInsumo> insumos,
    List<AplicacaoAplicador> equipamentos = const [],
    String? observacao,
    double? horasAteChuva,
    double? caldaTotalL,
    this.motivoReaplicacao,
    super.id,
  }) : equipamentos = List.unmodifiable(equipamentos) {
    this.data = data;
    this.observacao = observacao;
    this.horasAteChuva = horasAteChuva;
    this.caldaTotalL = caldaTotalL;
    for (final talhao in talhoes) {
      adicionarTalhao(talhao);
    }
    for (final insumo in insumos) {
      adicionarInsumo(insumo);
    }
    for (final (i, e) in equipamentos.indexed) {
      if (equipamentos
          .take(i)
          .any((x) => x.aplicador.mesmoRegistro(e.aplicador))) {
        throw DadoInvalidoException(
          'equipamentos',
          '${e.aplicador.nome} repetido',
        );
      }
    }
    if (_talhoes.isEmpty) {
      throw DadoInvalidoException('talhões', 'informe ao menos um talhão');
    }
    if (_insumos.isEmpty) {
      throw DadoInvalidoException('insumos', 'informe ao menos um insumo');
    }
  }

  /// Dia da aplicação, sem horário.
  DateTime get data => _data;

  set data(DateTime valor) {
    _data = DateTime(valor.year, valor.month, valor.day);
  }

  /// Observação livre; nula quando não há nada a anotar.
  String? get observacao => _observacao;

  set observacao(String? valor) {
    _observacao = dentroDoLimite(textoOpcional(valor), 'observação', 255);
  }

  /// Horas entre o fim da aplicação e a chuva; nulo quando não choveu ou não
  /// se sabe.
  double? get horasAteChuva => _horasAteChuva;

  /// Lança `DadoInvalidoException` se for negativo ou não for um número.
  set horasAteChuva(double? valor) {
    if (valor != null && !valor.isFinite) {
      throw DadoInvalidoException('chuva (horas)', 'precisa ser um número');
    }
    if (valor != null && valor < 0) {
      throw DadoInvalidoException('chuva (horas)', 'não pode ser negativa');
    }
    if (valor != null && valor > horasAteChuvaMaximo) {
      // A coluna do banco é DECIMAL(6,2). Mais que isso é mais de um ano.
      throw DadoInvalidoException(
        'chuva (horas)',
        'use até ${horasAteChuvaMaximo.toInt()} horas',
      );
    }
    _horasAteChuva = valor;
  }

  /// Litros de calda ao todo, água mais produto; nulo quando ninguém disse (as
  /// aplicações de antes de 30/12/2026) ou o produto é sólido.
  double? get caldaTotalL => _caldaTotalL;

  /// Lança `DadoInvalidoException` se não for maior que zero ou não couber no
  /// banco.
  set caldaTotalL(double? valor) {
    const campo = 'total de calda';
    _caldaTotalL = cabeNaColuna(
      positivoOuNulo(valor, campo),
      campo,
      casas: 2,
      maximo: 9999999999.99,
    );
  }

  /// Imprevisto que obriga a reaplicar; nulo quando nada pede para refazer a
  /// aplicação. É a categoria que o BI agrupa no banco.
  MotivoReaplicacao? motivoReaplicacao;

  /// Talhões da aplicação (cópia que não pode ser alterada de fora).
  List<Talhao> get talhoes => List.unmodifiable(_talhoes);

  /// Insumos da aplicação, cada um com a sua dose (cópia somente leitura).
  List<AplicacaoInsumo> get insumos => List.unmodifiable(_insumos);

  /// Soma dos hectares de todos os talhões da aplicação.
  double get areaTotalHa {
    var total = 0.0;
    for (final talhao in _talhoes) {
      total += talhao.hectares;
    }
    return total;
  }

  /// Que parte da aplicação cada equipamento fez: 1 é ela inteira.
  List<({Aplicador aplicador, double parte})> get partes {
    if (equipamentos.isEmpty) {
      return [(aplicador: aplicador, parte: 1)];
    }
    // A soma dos hectares, e não a área dos talhões, que pode ser corrigida
    // depois.
    final total = equipamentos.fold<double>(0, (s, e) => s + e.hectares);
    return [
      for (final e in equipamentos)
        (aplicador: e.aplicador, parte: e.hectares / total),
    ];
  }

  /// Inclui um talhão. Lança `DadoInvalidoException` se ele já estiver na
  /// aplicação.
  void adicionarTalhao(Talhao talhao) {
    if (_talhoes.any(talhao.mesmoRegistro)) {
      throw DadoInvalidoException('talhões', '${talhao.nome} repetido');
    }
    _talhoes.add(talhao);
  }

  /// Inclui um insumo com a sua dose. Lança `DadoInvalidoException` se o
  /// insumo já estiver na aplicação.
  void adicionarInsumo(AplicacaoInsumo item) {
    final repetido = _insumos.any((x) => x.insumo.mesmoRegistro(item.insumo));
    if (repetido) {
      throw DadoInvalidoException('insumos', '${item.insumo.nome} repetido');
    }
    _insumos.add(item);
  }
}
