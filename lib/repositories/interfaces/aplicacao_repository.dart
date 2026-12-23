import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';

/// O que saiu do galpão de um insumo, somando todas as aplicações que o usaram.
///
/// As quantidades estão na medida física de [unidade]: `L/ha` conta em litros
/// e `kg/ha` em quilos.
typedef SaidaDeInsumo = ({
  int insumoId,
  String unidade,

  /// Aplicado, com a dose realizada já informada.
  double consumo,

  /// A parte do [consumo] que é recente (veja `somarSaidas`).
  double consumoRecente,

  /// Previsto em aplicações ainda sem a dose realizada.
  double reservado,

  /// Quanto do [consumo] passou da dose prevista.
  double desperdicio,

  /// Dia da aplicação mais nova que usou o insumo.
  DateTime ultima,
});

/// Persistência das aplicações (tabelas `aplicacao`, `aplicacao_talhao` e
/// `aplicacao_insumo`).
///
/// Uma [Aplicacao] ocupa três tabelas. Na versão MySQL, `salvar` precisa
/// gravar as três dentro de uma transação: ou grava tudo, ou não grava nada.
abstract interface class AplicacaoRepository implements Repository<Aplicacao> {
  /// Lista as aplicações que incluem o talhão [talhaoId], em ordem crescente
  /// de id.
  Future<List<Aplicacao>> listarPorTalhao(int talhaoId);

  /// Lista as aplicações feitas entre os dias [de] e [ate], inclusive.
  /// O horário dos dois parâmetros é ignorado.
  Future<List<Aplicacao>> listarPorPeriodo(DateTime de, DateTime ate);

  /// Lista as aplicações da mais nova para a mais antiga, uma página por vez:
  /// pula as [pular] primeiras e devolve até [limite].
  Future<List<Aplicacao>> listarRecentes({required int limite, int pular = 0});

  /// Quantas aplicações existem.
  Future<int> contar();

  /// O primeiro dia de cada mês em que houve aplicação, em ordem crescente.
  /// Serve para saber as safras sem ler as aplicações todas.
  Future<List<DateTime>> listarMeses();

  /// Soma, por insumo e medida, tudo o que já saiu do galpão. O que foi
  /// aplicado a partir de [recentesDesde] vem também em `consumoRecente`.
  Future<List<SaidaDeInsumo>> somarSaidas({required DateTime recentesDesde});
}
