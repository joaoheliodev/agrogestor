import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logica/limites_de_bom_senso.dart';
import 'package:caderno_fazenda/exceptions/talhao_invalido_exception.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/interfaces/area_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/talhao_repository.dart';

/// Regras de negócio dos talhões.
///
/// Conhece só as interfaces de repositório, nunca o banco. A regra principal
/// é a de unicidade: o nome do talhão só pode se repetir em áreas diferentes.
class TalhaoService {
  final AreaRepository _areas;
  final TalhaoRepository _talhoes;

  /// Cria o serviço com os repositórios de áreas e de talhões.
  TalhaoService(this._areas, this._talhoes);

  /// Cadastra um talhão numa área que já existe.
  ///
  /// Lança `RegistroNaoEncontradoException` se a área não existir,
  /// [TalhaoInvalidoException] se já houver um talhão com o mesmo nome na área
  /// ou se os hectares não forem maiores que zero, e `DadoInvalidoException`
  /// se o nome estiver vazio.
  Future<Talhao> cadastrar({
    required int areaId,
    required String nome,
    required double hectares,
    int? plantas,
    int? id,
    bool confirmado = false,
  }) async {
    if (!confirmado) {
      _conferirHectares(hectares);
    }
    final area = await _areas.exigirPorId(areaId, 'área');
    final existente = await _talhoes.buscarPorAreaENome(areaId, nome);
    if (existente != null) {
      throw TalhaoInvalidoException(nome, motivo: 'já existe nesta área');
    }
    final talhao = Talhao(
      nome: nome,
      hectares: hectares,
      plantas: plantas,
      area: area,
      id: id,
    );
    return _talhoes.salvar(talhao);
  }

  /// Lista os talhões de uma área. Lança `RegistroNaoEncontradoException` se
  /// a área não existir.
  Future<List<Talhao>> listarPorArea(int areaId) async {
    await _areas.exigirPorId(areaId, 'área');
    return _talhoes.listarPorArea(areaId);
  }

  /// Corrige o nome e/ou o tamanho de um talhão.
  ///
  /// O que não for informado fica como está, e a área do talhão não muda. Tudo
  /// é conferido antes de gravar: se algum valor for recusado, o talhão
  /// continua exatamente como estava.
  ///
  /// Lança [TalhaoInvalidoException] se os hectares não forem maiores que zero
  /// ou se já houver outro talhão com o mesmo nome na área,
  /// `DadoInvalidoException` se o nome ficar vazio e
  /// `RegistroNaoEncontradoException` se o talhão não existir.
  Future<Talhao> corrigir(
    int talhaoId, {
    String? nome,
    double? hectares,
    int? plantas,
    bool limparPlantas = false,
    bool confirmado = false,
  }) async {
    if (!confirmado && hectares != null) {
      _conferirHectares(hectares);
    }
    final talhao = await _talhoes.exigirPorId(talhaoId, 'talhão');
    final novasPlantas = limparPlantas ? null : (plantas ?? talhao.plantas);
    // Um talhão montado só para conferir os valores novos: se algum for
    // inválido, o erro sai aqui, antes de mexer no talhão gravado.
    final conferido = Talhao(
      nome: nome ?? talhao.nome,
      hectares: hectares ?? talhao.hectares,
      plantas: novasPlantas,
      area: talhao.area,
    );
    final areaId = talhao.area.id;
    final outro = areaId == null
        ? null
        : await _talhoes.buscarPorAreaENome(areaId, conferido.nome);
    if (outro != null && !outro.mesmoRegistro(talhao)) {
      throw TalhaoInvalidoException(
        conferido.nome,
        motivo: 'já existe nesta área',
      );
    }
    final nomeAnterior = talhao.nome;
    final hectaresAnteriores = talhao.hectares;
    final plantasAnteriores = talhao.plantas;
    talhao.nome = conferido.nome;
    talhao.hectares = conferido.hectares;
    talhao.plantas = conferido.plantas;
    try {
      return await _talhoes.salvar(talhao);
    } catch (_) {
      talhao.nome = nomeAnterior;
      talhao.hectares = hectaresAnteriores;
      talhao.plantas = plantasAnteriores;
      rethrow;
    }
  }

  /// Corrige o tamanho de um talhão. Lança [TalhaoInvalidoException] se os
  /// hectares não forem maiores que zero.
  Future<Talhao> corrigirHectares(
    int talhaoId,
    double hectares, {
    bool confirmado = false,
  }) {
    return corrigir(talhaoId, hectares: hectares, confirmado: confirmado);
  }

  /// Talhão grande demais quase sempre é vírgula esquecida (28000 em vez de
  /// 2,8): lança [ValorForaDoComumException] para quem chamou perguntar.
  static void _conferirHectares(double hectares) {
    if (hectares.isFinite && hectares > hectaresMaximoComum) {
      throw ValorForaDoComumException(
        'tamanho do talhão',
        '${hectares.toStringAsFixed(2)} ha é muito grande; confira se não '
            'faltou a vírgula',
      );
    }
  }
}
