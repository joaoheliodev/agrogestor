import 'package:caderno_fazenda/models/entidade.dart';

/// Quanto a pessoa contou de um produto, olhando o galpão. Dali em diante o
/// saldo é o contado, mais o que entrar, menos o que for aplicado.
class ContagemGalpao extends Entidade {
  final int insumoId;

  /// `L` ou `kg`. Produto que se mede dos dois jeitos tem uma contagem de cada.
  final String medida;
  final double quantidade;
  final DateTime dia;

  /// Contou antes do serviço do [dia]: o que foi aplicado nele vem depois da
  /// contagem.
  final bool antesDoServico;

  /// Número da última entrada que já estava no galpão, para saber qual das
  /// entradas do mesmo dia veio depois.
  final int ultimaEntrada;
  final String por;
  final DateTime quando;

  ContagemGalpao({
    super.id,
    required this.insumoId,
    required this.medida,
    required this.quantidade,
    required this.dia,
    required this.antesDoServico,
    required this.ultimaEntrada,
    required this.por,
    required this.quando,
  });

  /// Se o [movimento] já tinha acontecido quando o galpão foi contado.
  ///
  /// O que foi aplicado vale pelo dia do serviço: a anotação que o celular
  /// mandou atrasada não sai duas vezes. Entrada do mesmo dia vale pela ordem
  /// em que foi anotada, senão o caminhão da tarde sumiria da conta.
  bool jaInclui(MovimentoGalpao movimento) {
    if (movimento.dia != dia) {
      return movimento.dia.isBefore(dia);
    }
    final entrada = movimento.entrada;
    return entrada == null ? !antesDoServico : entrada <= ultimaEntrada;
  }

  /// A ordem em que as contagens de um produto valem. A que ainda não foi
  /// guardada é a última do dia.
  int compararCom(ContagemGalpao outra) {
    final porDia = dia.compareTo(outra.dia);
    if (porDia != 0) {
      return porDia;
    }
    if (antesDoServico != outra.antesDoServico) {
      return antesDoServico ? -1 : 1;
    }
    final (meu, dela) = (id, outra.id);
    return meu == null ? 1 : (dela == null ? -1 : meu.compareTo(dela));
  }
}

/// Uma entrada no galpão, ou o que foi aplicado de um produto num dia.
class MovimentoGalpao {
  final int insumoId;
  final String medida;
  final DateTime dia;

  /// Número da entrada. Nulo no que foi aplicado.
  final int? entrada;
  final double quantidade;

  const MovimentoGalpao({
    required this.insumoId,
    required this.medida,
    required this.dia,
    this.entrada,
    required this.quantidade,
  });
}

/// O que entrou e o que foi aplicado.
typedef EntrouEUsou = ({double entrou, double usou});

/// O que mudou no galpão depois da [contagem] do produto.
EntrouEUsou depoisDaContagem(
  ContagemGalpao contagem,
  Iterable<MovimentoGalpao> movimentos,
) {
  var entrou = 0.0;
  var usou = 0.0;
  for (final m in movimentos) {
    if (m.insumoId != contagem.insumoId ||
        m.medida != contagem.medida ||
        contagem.jaInclui(m)) {
      continue;
    }
    if (m.entrada == null) {
      usou += m.quantidade;
    } else {
      entrou += m.quantidade;
    }
  }
  return (entrou: entrou, usou: usou);
}

/// Uma contagem ao lado do que a conta do sistema dava naquela hora.
///
/// A conta é refeita toda vez: quando chega uma anotação atrasada, a falta que
/// ela explica some sozinha.
class ContagemConferida {
  final ContagemGalpao contagem;

  /// Nulo quando o sistema não sabia nada do produto até ali.
  final double? esperado;

  /// Quanto do [esperado] entrou no mesmo dia da contagem.
  final double entrouNoDia;

  const ContagemConferida(
    this.contagem,
    this.esperado, {
    required this.entrouNoDia,
  });

  /// Quanto sobrou (positivo) ou faltou (negativo) em relação ao [esperado].
  double get diferenca => contagem.quantidade - (esperado ?? 0);

  /// Menos que meio centésimo de diferença é arredondamento.
  bool get bateu => esperado != null && diferenca.abs() < 0.005;

  double get faltou =>
      esperado != null && !bateu && diferenca < 0 ? -diferenca : 0;
}

/// Põe cada uma das [contagens] ao lado da conta do sistema, na ordem em que
/// valem. Cada produto e medida é uma conta à parte.
List<ContagemConferida> conferirContagens(
  Iterable<ContagemGalpao> contagens,
  Iterable<MovimentoGalpao> movimentos,
) {
  final porProduto = <(int, String), List<MovimentoGalpao>>{};
  for (final m in movimentos) {
    (porProduto[(m.insumoId, m.medida)] ??= []).add(m);
  }
  final valendo = <(int, String), ContagemGalpao>{};
  final conferidas = <ContagemConferida>[];
  for (final c in contagens.toList()..sort((a, b) => a.compararCom(b))) {
    final chave = (c.insumoId, c.medida);
    final anterior = valendo[chave];
    valendo[chave] = c;
    var esperado = anterior?.quantidade ?? 0;
    var sabia = anterior != null;
    var entrouNoDia = 0.0;
    for (final m in porProduto[chave] ?? const <MovimentoGalpao>[]) {
      if (c.jaInclui(m) && !(anterior?.jaInclui(m) ?? false)) {
        esperado += m.entrada == null ? -m.quantidade : m.quantidade;
        entrouNoDia += m.entrada != null && m.dia == c.dia ? m.quantidade : 0;
        sabia = true;
      }
    }
    conferidas.add(
      ContagemConferida(c, sabia ? esperado : null, entrouNoDia: entrouNoDia),
    );
  }
  return conferidas;
}

/// Onde as contagens do galpão ficam guardadas.
abstract interface class ContagemRepository {
  /// As contagens na ordem em que valem: todas, ou as do [insumoId].
  Future<List<ContagemGalpao>> listar({int? insumoId});

  /// A que está valendo de cada produto e medida.
  Future<List<ContagemGalpao>> valendo();

  /// Guarda uma contagem nova do produto chamado [produto].
  Future<void> incluir(ContagemGalpao contagem, {required String produto});

  /// Apaga a contagem. A anterior volta a valer.
  Future<void> remover(
    ContagemGalpao contagem, {
    required String produto,
    required String por,
  });
}

/// Contagens na memória: somem quando o programa fecha.
class ContagemRepositoryMemoria implements ContagemRepository {
  final _contagens = <ContagemGalpao>[];
  int _proximoId = 1;

  @override
  Future<List<ContagemGalpao>> listar({int? insumoId}) async => [
    for (final c in _contagens)
      if (insumoId == null || c.insumoId == insumoId) c,
  ]..sort((a, b) => a.compararCom(b));

  @override
  Future<List<ContagemGalpao>> valendo() async =>
      {for (final c in await listar()) (c.insumoId, c.medida): c}.values
          .toList();

  @override
  Future<void> incluir(
    ContagemGalpao contagem, {
    required String produto,
  }) async {
    contagem.definirId(_proximoId++);
    _contagens.add(contagem);
  }

  @override
  Future<void> remover(
    ContagemGalpao contagem, {
    required String produto,
    required String por,
  }) async => _contagens.removeWhere((c) => c.id == contagem.id);
}
