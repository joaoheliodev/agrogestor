import 'package:caderno_fazenda/galpao/contagem_galpao.dart';
import 'package:caderno_fazenda/galpao/contagem_service.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/aplicacao_insumo.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/models/trator.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/services/parametros_repository.dart';

/// Um galpão com dois produtos e um talhão de 10 hectares, em dezembro de 2026.
class CenarioGalpao {
  final Repositorios repos;
  final Insumo fungicida;
  final Insumo adubo;
  final Talhao talhao;
  final Operacao _operacao;
  final Aplicador _aplicador;

  CenarioGalpao._(
    this.repos,
    this.fungicida,
    this.adubo,
    this.talhao,
    this._operacao,
    this._aplicador,
  );

  /// Com o [sufixo], os nomes não batem com os que já estão no banco.
  static Future<CenarioGalpao> criar(
    Repositorios repos, {
    String sufixo = '',
  }) async {
    final area = await repos.areas.salvar(Area(nome: 'Sede$sufixo'));
    return CenarioGalpao._(
      repos,
      await repos.insumos.salvar(
        Insumo(nome: 'Fungicida Azul$sufixo', tipo: 'Fungicida'),
      ),
      await repos.insumos.salvar(
        Insumo(nome: 'Adubo Verde$sufixo', tipo: 'Fertilizante'),
      ),
      await repos.talhoes.salvar(
        Talhao(nome: 'Morro$sufixo', hectares: 10, area: area),
      ),
      await repos.operacoes.salvar(Operacao(descricao: 'Pulverizar$sufixo')),
      await repos.aplicadores.salvar(Trator(capacidadeMaximaL: 600)),
    );
  }

  /// Agora: 20 de dezembro, no fim do dia.
  final agora = DateTime(2026, 12, 20, 18, 30);

  DateTime dia(int dia) => DateTime(2026, 12, dia);

  late final contagem = ContagemService(repos);
  late final _consultas = ConsultaFazendaService(
    repos,
    parametrosPadraoFazenda,
  );

  Future<void> entrou(
    double quantidade, {
    required int no,
    Insumo? produto,
    String unidade = 'L',
  }) => _consultas.registrarEntradaGalpao(
    insumoId: (produto ?? fungicida).id!,
    quantidade: quantidade,
    unidade: unidade,
    data: dia(no),
  );

  /// Usou essa [quantidade] no talhão todo. Com [aplicada] falsa, é só o que
  /// está planejado.
  Future<Aplicacao> usou(
    double quantidade, {
    required int no,
    Insumo? produto,
    UnidadeDose unidade = UnidadeDose.litrosPorHectare,
    bool aplicada = true,
  }) => repos.aplicacoes.salvar(
    Aplicacao(
      data: dia(no),
      operacao: _operacao,
      aplicador: _aplicador,
      talhoes: [talhao],
      insumos: [
        AplicacaoInsumo(
          insumo: produto ?? fungicida,
          unidade: unidade,
          dosePrevista: quantidade / talhao.hectares,
          doseRealizada: aplicada ? quantidade / talhao.hectares : null,
        ),
      ],
    ),
  );

  PedidoDeContagem _pedido(
    double quantidade, {
    int no = 20,
    bool antes = false,
    Insumo? produto,
    String unidade = 'L',
  }) => (
    insumoId: (produto ?? fungicida).id!,
    quantidade: quantidade,
    unidade: unidade,
    dia: dia(no),
    antesDoServico: antes,
  );

  Future<PreviaDaContagem> previa(
    double quantidade, {
    int no = 20,
    bool antes = false,
    Insumo? produto,
    String unidade = 'L',
  }) => contagem.conferir(
    _pedido(
      quantidade,
      no: no,
      antes: antes,
      produto: produto,
      unidade: unidade,
    ),
    agora: agora,
  );

  Future<PreviaDaContagem> contou(
    double quantidade, {
    int no = 20,
    bool antes = false,
    Insumo? produto,
    String unidade = 'L',
    bool confirmado = true,
  }) => contagem.guardar(
    _pedido(
      quantidade,
      no: no,
      antes: antes,
      produto: produto,
      unidade: unidade,
    ),
    agora: agora,
    por: 'Secretária Teste',
    confirmado: confirmado,
  );

  Future<ItemEstoqueInsumo> estoque({
    Insumo? produto,
    String medida = 'L',
  }) async => (await _consultas.consultarEstoque(agora: agora)).itens
      .firstWhere(
        (i) => i.insumo.id == (produto ?? fungicida).id && i.medida == medida,
      );

  Future<double> saldo({Insumo? produto, String medida = 'L'}) async =>
      (await estoque(produto: produto, medida: medida)).saldoAtual;

  Future<List<ContagemConferida>> contagens({Insumo? produto}) =>
      contagem.doProduto((produto ?? fungicida).id!);

  /// Quanto faltou em cada contagem dos dois produtos, entre os dias [de] e
  /// [ate].
  Future<List<double>> faltas({int? de, int? ate}) async => [
    for (final c in await contagem.comFalta(
      inicio: de == null ? null : dia(de),
      fim: ate == null ? null : dia(ate),
    ))
      if ({fungicida.id, adubo.id}.contains(c.contagem.insumoId)) c.faltou,
  ];
}
