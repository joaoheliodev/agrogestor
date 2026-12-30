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

const litros = UnidadeDose.litrosPorHectare;
const quilos = UnidadeDose.quilosPorHectare;

/// Dois talhões em áreas diferentes (10 ha e 2,5 ha) e três produtos.
class CenarioPreco {
  final Repositorios repos;
  final Talhao morro;
  final Talhao baixada;
  final Insumo fungicida;
  final Insumo adubo;
  final Insumo novo;
  final Operacao _operacao;
  final Aplicador _aplicador;

  CenarioPreco._(
    this.repos,
    this.morro,
    this.baixada,
    this.fungicida,
    this.adubo,
    this.novo,
    this._operacao,
    this._aplicador,
  );

  /// Com o [sufixo], os nomes não batem com os que já estão no banco.
  static Future<CenarioPreco> criar(
    Repositorios repos, {
    String sufixo = '',
  }) async {
    final sede = await repos.areas.salvar(Area(nome: 'Sede$sufixo'));
    final serra = await repos.areas.salvar(Area(nome: 'Serra$sufixo'));
    Future<Insumo> insumo(String nome) =>
        repos.insumos.salvar(Insumo(nome: '$nome$sufixo', tipo: 'Outro'));
    return CenarioPreco._(
      repos,
      await repos.talhoes.salvar(
        Talhao(nome: 'Morro$sufixo', hectares: 10, area: sede),
      ),
      await repos.talhoes.salvar(
        Talhao(nome: 'Baixada$sufixo', hectares: 2.5, area: serra),
      ),
      await insumo('Fungicida Azul'),
      await insumo('Adubo Verde'),
      await insumo('Produto Novo'),
      await repos.operacoes.salvar(Operacao(descricao: 'Pulverizar$sufixo')),
      await repos.aplicadores.salvar(Trator(capacidadeMaximaL: 600)),
    );
  }

  /// Uma aplicação de [doses] por hectare nos [talhoes]. Com [aplicada] falsa,
  /// é só o que está planejado.
  Future<Aplicacao> aplicou(
    Map<Insumo, (double, UnidadeDose)> doses, {
    required List<Talhao> talhoes,
    DateTime? dia,
    bool aplicada = true,
  }) => repos.aplicacoes.salvar(
    Aplicacao(
      data: dia ?? DateTime(2026, 12, 10),
      operacao: _operacao,
      aplicador: _aplicador,
      talhoes: talhoes,
      insumos: [
        for (final MapEntry(key: insumo, value: (dose, unidade))
            in doses.entries)
          AplicacaoInsumo(
            insumo: insumo,
            unidade: unidade,
            dosePrevista: dose,
            doseRealizada: aplicada ? dose : null,
          ),
      ],
    ),
  );
}
