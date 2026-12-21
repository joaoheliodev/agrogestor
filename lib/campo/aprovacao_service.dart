import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/aplicacao_service.dart';
import 'package:caderno_fazenda/services/dose_informada.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/resultado_aplicacao.dart';

/// O que o administrador muda antes de aprovar. Campo nulo = fica como o
/// trabalhador mandou. O lançamento original não é alterado: a correção só
/// vale para a aplicação criada.
class CorrecaoLancamento {
  final DateTime? data;
  final int? operacaoId;
  final int? aplicadorId;
  final List<int>? aplicadorIds;
  final List<int>? talhaoIds;
  final List<ItemLancamento>? itens;

  const CorrecaoLancamento({
    this.data,
    this.operacaoId,
    this.aplicadorId,
    this.aplicadorIds,
    this.talhaoIds,
    this.itens,
  });

  /// Equipamentos efetivos da correção (`aplicadorIds` tem precedência sobre
  /// `aplicadorId`).
  List<int>? get aplicadorIdsEfetivos =>
      aplicadorIds ?? (aplicadorId == null ? null : [aplicadorId!]);
}

/// Dose calculada para um produto do lançamento.
class DoseSugerida {
  final ItemLancamento item;

  /// Dose por hectare: total gasto dividido pela área dos talhões. Nula
  /// enquanto não há talhão do cadastro marcado (área zero).
  final double? dosePorHa;

  /// `L/ha` ou `kg/ha`.
  final String unidade;

  const DoseSugerida(this.item, this.dosePorHa, this.unidade);
}

/// Contas que ajudam o administrador a conferir o lançamento.
class SugestaoAprovacao {
  /// Soma da área dos talhões, em hectares.
  final double areaTotalHa;

  /// Dose por hectare de cada produto.
  final List<DoseSugerida> doses;

  /// Calda por hectare estimada (tanques x capacidade ÷ área), quando o
  /// trabalhador informou os tanques e o equipamento tem capacidade.
  final double? taxaSugeridaLPorHa;

  const SugestaoAprovacao({
    required this.areaTotalHa,
    required this.doses,
    this.taxaSugeridaLPorHa,
  });
}

/// Recebe os lançamentos do celular e faz a aprovação.
///
/// Aprovar chama o mesmo [AplicacaoService.registrar] do registro rápido,
/// com todas as validações e contas (dose, sobredose, chuva, viagens). Só aí
/// a aplicação entra nas tabelas que o estoque e o BI leem.
class AprovacaoService {
  final CampoRepository _campo;
  final Repositorios _repos;

  /// Regras da fazenda em vigor (tolerância, chuva, fator de compra).
  final ParametrosOperacionais Function() parametros;
  final DateTime Function() _agora;

  AprovacaoService(
    this._campo,
    this._repos, {
    required this.parametros,
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now;

  /// Grava um lançamento vindo do celular, como pendente.
  ///
  /// Confere se talhões, produtos, operação e equipamento existem no
  /// cadastro. Se o [LancamentoCampo.codigo] já foi recebido, devolve o
  /// lançamento gravado antes, sem duplicar. Lança
  /// `RegistroNaoEncontradoException` para id que não existe.
  Future<LancamentoCampo> receber(LancamentoCampo lancamento) async {
    if (lancamento.operacaoId != null) {
      await _repos.operacoes.exigirPorId(lancamento.operacaoId!, 'trabalho');
    }
    for (final id in lancamento.aplicadorIds) {
      await _repos.aplicadores.exigirPorId(id, 'equipamento');
    }
    if (lancamento.areaId != null) {
      await _repos.areas.exigirPorId(lancamento.areaId!, 'área');
    }
    for (final id in lancamento.talhaoIds) {
      final talhao = await _repos.talhoes.exigirPorId(id, 'talhão');
      if (lancamento.areaId != null && talhao.area.id != lancamento.areaId) {
        throw DadoInvalidoException(
          'talhão',
          '${talhao.nome} não é da área escolhida; confira a área',
        );
      }
    }
    for (final id in lancamento.trabalhadorIds) {
      final pessoa = await _campo.buscarUsuario(id);
      if (pessoa == null || !pessoa.ativo) {
        throw DadoInvalidoException(
          'quem aplicou',
          'uma das pessoas marcadas não está mais cadastrada',
        );
      }
    }
    for (final item in lancamento.itens) {
      if (item.insumoId != null) {
        await _repos.insumos.exigirPorId(item.insumoId!, 'produto');
      }
    }
    final gravado = await _campo.inserirLancamento(lancamento);
    if (gravado.usuarioId != lancamento.usuarioId) {
      // Código repetido de outra pessoa: não devolve o lançamento alheio.
      throw DadoInvalidoException(
        'código',
        'código do celular já usado; anote de novo',
      );
    }
    return gravado;
  }

  /// Faz as contas de conferência para o lançamento (sem gravar nada).
  ///
  /// Quando [talhoesPorId] e/ou [aplicadoresPorId] são passados (como na fila
  /// do administrador), evita uma consulta ao banco por lançamento.
  Future<SugestaoAprovacao> sugerir(
    LancamentoCampo lancamento, {
    CorrecaoLancamento correcao = const CorrecaoLancamento(),
    Map<int, Talhao>? talhoesPorId,
    Map<int, Aplicador>? aplicadoresPorId,
  }) async {
    final area = await _area(
      correcao.talhaoIds ?? lancamento.talhaoIds,
      talhoesPorId: talhoesPorId,
    );
    final itens = correcao.itens ?? lancamento.itens;
    final idsAplicadores =
        (correcao.aplicadorIdsEfetivos ?? lancamento.aplicadorIds)
            .toSet()
            .toList();
    final aplicadores = <Aplicador?>[
      for (final aid in idsAplicadores)
        aplicadoresPorId != null
            ? aplicadoresPorId[aid]
            : await _repos.aplicadores.buscarPorId(aid),
    ];
    final capacidade = _capacidadeUniformeL(aplicadores);
    final tanques = lancamento.tanques;
    return SugestaoAprovacao(
      areaTotalHa: area,
      doses: [
        for (final item in itens)
          DoseSugerida(
            item,
            area > 0 ? item.quantidadeBase / area : null,
            item.liquido ? 'L/ha' : 'kg/ha',
          ),
      ],
      taxaSugeridaLPorHa: (tanques != null && capacidade != null && area > 0)
          ? tanques * capacidade / area
          : null,
    );
  }

  /// Aprova o lançamento [id]: cria a aplicação e marca como aprovado.
  ///
  /// [taxaLitrosPorHa] é a calda por hectare (o registro de aplicação
  /// precisa dela). [dosesPrevistas] é o que o agrônomo pediu, por id do
  /// insumo, em L/ha ou kg/ha; sem ela, a prevista é igual à aplicada (sem
  /// desperdício). Lança [DadoInvalidoException] se o lançamento não estiver
  /// pendente ou se algum produto não for do cadastro; as exceções do
  /// registro de aplicação passam sem mudança, e aí nada é gravado.
  ///
  /// O que veio como "Outro" (área, talhão, trabalho, equipamento) precisa
  /// estar resolvido na [correcao]: o administrador escolhe o item do
  /// cadastro (ou cadastra um novo). Valor fora do comum (calda alta, dose
  /// dez vezes maior) lança `ValorForaDoComumException`; para gravar assim
  /// mesmo, chame de novo com [confirmado] `true`.
  Future<ResultadoAplicacao> aprovar(
    int id,
    UsuarioCampo administrador, {
    required double taxaLitrosPorHa,
    Map<int, double> dosesPrevistas = const {},
    CorrecaoLancamento correcao = const CorrecaoLancamento(),
    bool confirmado = false,
  }) async {
    _exigirAdministrador(administrador);
    final lancamento = await _exigirPendente(id);
    _exigirOutrosResolvidos(lancamento, correcao);
    final operacaoId = correcao.operacaoId ?? lancamento.operacaoId;
    if (operacaoId == null) {
      throw DadoInvalidoException('trabalho', 'escolha o trabalho feito');
    }
    final talhaoIds = correcao.talhaoIds ?? lancamento.talhaoIds;
    if (talhaoIds.isEmpty) {
      throw DadoInvalidoException('talhões', 'marque ao menos um talhão');
    }
    final idsAplicadores =
        (correcao.aplicadorIdsEfetivos ?? lancamento.aplicadorIds)
            .toSet()
            .toList();
    if (idsAplicadores.isEmpty) {
      throw DadoInvalidoException(
        'equipamentos',
        'escolha ao menos um equipamento',
      );
    }
    final aplicadores = <Aplicador>[
      for (final aid in idsAplicadores)
        await _repos.aplicadores.exigirPorId(aid, 'equipamento'),
    ];
    final sugestao = await sugerir(lancamento, correcao: correcao);

    final doses = <DoseInformada>[];
    for (final dose in sugestao.doses) {
      final insumoId = dose.item.insumoId;
      if (insumoId == null) {
        throw DadoInvalidoException(
          'produto',
          '"${dose.item.produtoOutro}" não está no cadastro: cadastre o '
              'produto e corrija o lançamento antes de aprovar',
        );
      }
      doses.add(
        DoseInformada(
          insumoId: insumoId,
          dosePrevista: dosesPrevistas[insumoId] ?? dose.dosePorHa!,
          doseRealizada: dose.dosePorHa!,
          unidade: dose.unidade,
        ),
      );
    }

    // Reserva antes de registrar: se dois pedidos aprovarem ao mesmo tempo
    // (duplo clique, duas abas), só um passa daqui.
    final decididoEm = _agora();
    final reservado = await _campo.reservarDecisao(
      id,
      SituacaoLancamento.aprovado,
      decididoPor: administrador.id!,
      decididoEm: decididoEm,
    );
    if (!reservado) {
      throw DadoInvalidoException('lançamento', 'o número $id já foi decidido');
    }

    final autor = await _campo.buscarUsuario(lancamento.usuarioId);
    final ResultadoAplicacao resultado;
    try {
      resultado = await _servicoAplicacao().registrar(
        data: correcao.data ?? lancamento.data,
        operacaoId: operacaoId,
        aplicadorId: idsAplicadores.first,
        talhaoIds: talhaoIds,
        doses: doses,
        taxaLitrosPorHa: taxaLitrosPorHa,
        horasAteChuva: lancamento.horasAteChuva,
        observacao: await _observacao(lancamento, autor, aplicadores),
        confirmado: confirmado,
      );
    } catch (_) {
      await _campo.voltarParaPendente(id);
      rethrow;
    }

    lancamento
      ..situacao = SituacaoLancamento.aprovado
      ..decididoPor = administrador.id
      ..decididoEm = decididoEm
      ..aplicacaoId = resultado.aplicacao.id;
    await _campo.salvarDecisao(lancamento);
    _repos.auditoria.registrar(
      tabela: 'aplicacao',
      chaveRegistro: '${resultado.aplicacao.id}',
      acao: 'CADASTRO',
      resumo:
          'Aplicação #${resultado.aplicacao.id} aprovada do celular '
          '(lançamento #$id, por ${administrador.nome})',
    );
    return resultado;
  }

  /// Recusa o lançamento [id] com um [motivo] que o trabalhador vai ver.
  Future<LancamentoCampo> recusar(
    int id,
    UsuarioCampo administrador,
    String motivo,
  ) async {
    _exigirAdministrador(administrador);
    final texto = motivo.trim();
    if (texto.isEmpty) {
      throw DadoInvalidoException('motivo', 'diga por que está recusando');
    }
    if (texto.length > 255) {
      throw DadoInvalidoException('motivo', 'use até 255 letras');
    }
    await _exigirPendente(id);
    final reservado = await _campo.reservarDecisao(
      id,
      SituacaoLancamento.recusado,
      decididoPor: administrador.id!,
      decididoEm: _agora(),
      motivoRecusa: texto,
    );
    if (!reservado) {
      throw DadoInvalidoException('lançamento', 'o número $id já foi decidido');
    }
    return (await _campo.buscarLancamento(id))!;
  }

  AplicacaoService _servicoAplicacao() {
    return AplicacaoService(
      _repos.operacoes,
      _repos.aplicadores,
      _repos.talhoes,
      _repos.insumos,
      _repos.aplicacoes,
      parametros(),
    );
  }

  Future<double> _area(
    List<int> talhaoIds, {
    Map<int, Talhao>? talhoesPorId,
  }) async {
    var total = 0.0;
    for (final id in talhaoIds) {
      if (talhoesPorId != null) {
        final talhao = talhoesPorId[id];
        if (talhao != null) {
          total += talhao.hectares;
        }
      } else {
        total += (await _repos.talhoes.exigirPorId(id, 'talhão')).hectares;
      }
    }
    return total;
  }

  Future<LancamentoCampo> _exigirPendente(int id) async {
    final lancamento = await _campo.buscarLancamento(id);
    if (lancamento == null) {
      throw DadoInvalidoException('lançamento', 'número $id não existe');
    }
    if (!lancamento.pendente) {
      throw DadoInvalidoException(
        'lançamento',
        'o número $id já foi ${lancamento.situacao.codigo}',
      );
    }
    return lancamento;
  }

  static void _exigirAdministrador(UsuarioCampo usuario) {
    if (!usuario.administrador || !usuario.ativo) {
      throw DadoInvalidoException('usuário', 'só o administrador decide');
    }
  }

  static double? _capacidadeUniformeL(List<Aplicador?> aplicadores) {
    if (aplicadores.isEmpty || aplicadores.any((a) => a == null)) {
      return null;
    }
    final primeira = aplicadores.first!.capacidadeMaximaL;
    if (primeira == null) {
      return null;
    }
    for (final a in aplicadores.skip(1)) {
      if (a!.capacidadeMaximaL != primeira) {
        return null;
      }
    }
    return primeira;
  }

  Future<String> _observacao(
    LancamentoCampo l,
    UsuarioCampo? autor,
    List<Aplicador> aplicadores,
  ) async {
    final pessoas = <String>[
      for (final id in l.trabalhadorIds)
        if (id != l.usuarioId) (await _campo.buscarUsuario(id))?.nome ?? '#$id',
      ?l.trabalhadorOutro,
    ];
    final partes = [
      'Celular #${l.id}${autor == null ? '' : ' (${autor.nome})'}',
      if (pessoas.isNotEmpty) 'Junto: ${pessoas.join(', ')}',
      if (aplicadores.length > 1)
        'Equipamentos: ${aplicadores.map(_nomeCurtoAplicador).join(', ')}',
      if (l.tanques != null) '${_numero(l.tanques!)} tanque(s)',
      ?l.observacao,
    ];
    final texto = partes.join(' - ');
    return texto.length <= 255 ? texto : '${texto.substring(0, 252)}...';
  }

  /// Confere se o administrador resolveu o que veio como "Outro". Mandar a
  /// lista na correção é a confirmação: ela substitui o que veio do celular.
  static void _exigirOutrosResolvidos(LancamentoCampo l, CorrecaoLancamento c) {
    if ((l.talhaoOutro != null || l.areaOutro != null) && c.talhaoIds == null) {
      throw DadoInvalidoException(
        'talhão',
        'veio "${l.talhaoOutro ?? l.areaOutro}", fora do cadastro: marque o '
            'talhão certo (ou cadastre) antes de aprovar',
      );
    }
    if (l.operacaoOutro != null && c.operacaoId == null) {
      throw DadoInvalidoException(
        'trabalho',
        'veio "${l.operacaoOutro}", fora do cadastro: escolha o trabalho '
            '(ou cadastre) antes de aprovar',
      );
    }
    if (l.aplicadorOutro != null && c.aplicadorIdsEfetivos == null) {
      throw DadoInvalidoException(
        'equipamento',
        'veio "${l.aplicadorOutro}", fora do cadastro: marque o equipamento '
            '(ou cadastre) antes de aprovar',
      );
    }
  }

  static String _nomeCurtoAplicador(Aplicador a) {
    final modelo = a.modelo;
    return modelo == null ? a.tipo : '${a.tipo} $modelo';
  }

  static String _numero(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}
