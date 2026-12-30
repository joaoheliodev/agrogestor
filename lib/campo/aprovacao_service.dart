import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/temporarios.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/aplicacao_service.dart';
import 'package:caderno_fazenda/services/dose_informada.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/resultado_aplicacao.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// O que o administrador muda antes de aprovar. Campo nulo = fica como o
/// trabalhador mandou. O lançamento original não é alterado: a correção só
/// vale para a aplicação criada.
class CorrecaoLancamento {
  final DateTime? data;
  final int? operacaoId;
  final int? aplicadorId;
  final List<int>? aplicadorIds;
  final List<int>? talhaoIds;

  /// Todos os que trabalharam. Na colheita, quem vem só com o nome entra na
  /// equipe como temporário ao aprovar.
  final List<PessoaLancamento>? pessoas;
  final List<ItemLancamento>? itens;

  /// Quanto cada equipamento fez e a calda dele, quando foram vários e alguém
  /// soube dizer. Vale no lugar da calda única.
  final List<ParteDoEquipamento> divisao;

  const CorrecaoLancamento({
    this.data,
    this.operacaoId,
    this.aplicadorId,
    this.aplicadorIds,
    this.talhaoIds,
    this.pessoas,
    this.itens,
    this.divisao = const [],
  });

  /// Equipamentos efetivos da correção (`aplicadorIds` tem precedência sobre
  /// `aplicadorId`).
  List<int>? get aplicadorIdsEfetivos =>
      aplicadorIds ?? (aplicadorId == null ? null : [aplicadorId!]);
}

/// Resultado de aprovar um lançamento: sempre cria um [servico] e, quando o
/// serviço usa produto, também cria uma aplicação ([resultadoAplicacao]).
class ResultadoAprovacao {
  final Servico servico;
  final ResultadoAplicacao? resultadoAplicacao;
  final Aplicacao? aplicacaoReaproveitada;

  const ResultadoAprovacao({
    required this.servico,
    this.resultadoAplicacao,
    this.aplicacaoReaproveitada,
  });

  /// Aplicação criada (ou reaproveitada em nova tentativa), ou `null` quando
  /// o serviço não usa produto.
  Aplicacao? get aplicacao =>
      resultadoAplicacao?.aplicacao ?? aplicacaoReaproveitada;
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

  /// Total de calda estimado (tanques x capacidade), quando o trabalhador
  /// informou os tanques e o equipamento tem capacidade.
  final double? caldaSugeridaL;

  /// Quanto pesava e quanto valia 1 alqueire do talhão naquele dia, para
  /// conferir a colheita. Nula quando não há um talhão só.
  final MedidaDoDia? alqueire;

  const SugestaoAprovacao({
    required this.areaTotalHa,
    required this.doses,
    this.caldaSugeridaL,
    this.alqueire,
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
      final operacao = await _repos.operacoes.exigirPorId(
        lancamento.operacaoId!,
        'trabalho',
      );
      lancamento.validarComOperacao(operacao);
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
    for (final p in lancamento.pessoas) {
      if (p.pessoaId != null) {
        final pessoa = await _repos.pessoas.buscarPorId(p.pessoaId!);
        if (pessoa == null) {
          throw DadoInvalidoException(
            'pessoas',
            'uma das pessoas marcadas não está mais cadastrada na equipe',
          );
        }
        // Pessoa existente porém inativa: aceita para não perder lançamento
        // vindo da fila offline; o administrador resolve na aprovação.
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
  /// Quando [talhoesPorId], [aplicadoresPorId] e [medidas] são passados (como
  /// na fila do administrador), evita uma consulta ao banco por lançamento.
  Future<SugestaoAprovacao> sugerir(
    LancamentoCampo lancamento, {
    CorrecaoLancamento correcao = const CorrecaoLancamento(),
    Map<int, Talhao>? talhoesPorId,
    Map<int, Aplicador>? aplicadoresPorId,
    List<MedidaAlqueire>? medidas,
  }) async {
    final talhaoIds = correcao.talhaoIds ?? lancamento.talhaoIds;
    final area = await _area(talhaoIds, talhoesPorId: talhoesPorId);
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
      caldaSugeridaL: tanques != null && capacidade != null
          ? tanques * capacidade
          : null,
      alqueire: talhaoIds.length == 1
          ? MedidaDoDia.em(
              medidas ?? await _repos.colheita.listarMedidas(),
              talhaoIds.single,
              correcao.data ?? lancamento.data,
            )
          : null,
    );
  }

  /// Aprova o lançamento [id]: grava o [Servico] (com talhões e produção por
  /// pessoa) e, quando o serviço usa produto, cria também a aplicação.
  ///
  /// [caldaTotalL] são os litros de água mais produto, divididos aqui pela
  /// área dos talhões. É obrigatória apenas quando o serviço usa produto e a
  /// correção não diz a calda de cada equipamento. [taxaLitrosPorHa] é a mesma
  /// calda já por hectare: é o que manda a tela que ficou aberta desde antes de
  /// a pergunta mudar.
  Future<ResultadoAprovacao> aprovar(
    int id,
    UsuarioCampo administrador, {
    double? caldaTotalL,
    double? taxaLitrosPorHa,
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
    final operacao = await _repos.operacoes.exigirPorId(operacaoId, 'trabalho');
    final talhaoIds = correcao.talhaoIds ?? lancamento.talhaoIds;
    if (talhaoIds.isEmpty) {
      throw DadoInvalidoException('talhões', 'marque ao menos um talhão');
    }
    final talhoesPorId = <int, Talhao>{};
    for (final tid in talhaoIds) {
      talhoesPorId[tid] = await _repos.talhoes.exigirPorId(tid, 'talhão');
    }

    final dataEfetiva = correcao.data ?? lancamento.data;
    if (operacao.colheita && dataEfetiva.isAfter(hojeEmBrasilia(_agora()))) {
      throw DadoInvalidoException('dia', 'ainda não chegou');
    }
    final equipe = {
      for (final p in await _repos.pessoas.listar())
        if (p.id != null) p.id!: p,
    };
    var corrigidas = correcao.pessoas;
    var chegando = const <int, String>{};
    if (operacao.colheita && corrigidas != null) {
      (corrigidas, chegando) = _ligarPeloNome(corrigidas, equipe, dataEfetiva);
    }
    final pessoasEfetivas = _resolverPessoasParaServico(
      lancamento,
      corrigidas,
      equipe,
    );
    final temQuantidade = pessoasEfetivas.any((p) => p.temProducao);
    if (temQuantidade) {
      if (!operacao.contaProducao) {
        throw DadoInvalidoException(
          'quantidade',
          '${operacao.descricao} não conta produção; deixe as quantidades em branco',
        );
      }
      if (talhaoIds.length > 1) {
        throw DadoInvalidoException(
          'talhões',
          'para anotar quanto cada um fez, marque um talhão só',
        );
      }
      if (operacao.colheita) {
        if (!confirmado) {
          await ColheitaService(_repos, agora: _agora).conferirBomSenso(
            data: dataEfetiva,
            talhao: talhoesPorId[talhaoIds.single]!,
            pessoas: pessoasEfetivas,
            nomes: {for (final p in equipe.entries) p.key: p.value.nome},
          );
        }
      } else if (pessoasEfetivas.any((p) => p.pesoKg != null)) {
        throw DadoInvalidoException(
          'quantidade',
          '${operacao.descricao} não é anotado em quilos da balança',
        );
      }
    }

    final idsAplicadores =
        (correcao.aplicadorIdsEfetivos ?? lancamento.aplicadorIds)
            .toSet()
            .toList();
    final exigeEquipamento =
        operacao.usaInsumo ||
        operacao.equipamento == UsoEquipamento.obrigatorio;
    if (exigeEquipamento && idsAplicadores.isEmpty) {
      throw DadoInvalidoException(
        'equipamentos',
        'escolha ao menos um equipamento',
      );
    }
    if (operacao.equipamento == UsoEquipamento.nao &&
        idsAplicadores.isNotEmpty) {
      throw DadoInvalidoException(
        'equipamentos',
        '${operacao.descricao} não usa equipamento',
      );
    }
    final aplicadores = <Aplicador>[
      for (final aid in idsAplicadores)
        await _repos.aplicadores.exigirPorId(aid, 'equipamento'),
    ];
    final aplicadoresPorId = <int, Aplicador>{
      for (final a in aplicadores)
        if (a.id != null) a.id!: a,
    };

    // Sem produto não há aplicação, onde a divisão fica guardada.
    final divisao = operacao.usaInsumo
        ? correcao.divisao
        : const <ParteDoEquipamento>[];
    if (divisao.isNotEmpty) {
      final divididos = {for (final d in divisao) d.aplicadorId};
      if (divididos.length != idsAplicadores.length ||
          !divididos.containsAll(idsAplicadores)) {
        throw DadoInvalidoException(
          'equipamentos',
          'diga quantos hectares fez cada um dos que estão marcados',
        );
      }
    }

    final itensEfetivos = correcao.itens ?? lancamento.itens;
    final doses = <DoseInformada>[];
    var taxa = taxaLitrosPorHa;
    if (operacao.usaInsumo) {
      positivoOuNulo(caldaTotalL, 'total de calda');
      if (caldaTotalL == null && taxa == null && divisao.isEmpty) {
        throw DadoInvalidoException(
          'total de calda',
          'escreva quantos litros foram, somando água e produto',
        );
      }
      final sugestao = await sugerir(
        lancamento,
        correcao: correcao,
        talhoesPorId: talhoesPorId,
        aplicadoresPorId: aplicadoresPorId,
      );
      if (caldaTotalL != null) {
        taxa = caldaTotalL / sugestao.areaTotalHa;
      }
      if (!confirmado) {
        _conferirCalda(
          divisao.isEmpty ? caldaTotalL : _litrosDaDivisao(divisao),
          itensEfetivos,
        );
      }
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
    } else if (itensEfetivos.isNotEmpty) {
      throw DadoInvalidoException(
        'produtos',
        '${operacao.descricao} não usa produto',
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
    final obsTexto = await _observacao(
      lancamento,
      autor,
      divisao.isEmpty ? aplicadores : const [],
    );
    ResultadoAplicacao? resultadoAplicacao;
    Aplicacao? aplicacaoEfetiva;
    int? appIdParaCompensar;
    var servicoGravado = false;
    Servico servico;
    try {
      if (operacao.usaInsumo) {
        final appIdAnterior = lancamento.aplicacaoId;
        if (appIdAnterior != null) {
          aplicacaoEfetiva = await _repos.aplicacoes.buscarPorId(appIdAnterior);
        }
        if (aplicacaoEfetiva == null) {
          resultadoAplicacao = await _servicoAplicacao().registrar(
            data: dataEfetiva,
            operacaoId: operacaoId,
            aplicadorId: idsAplicadores.first,
            talhaoIds: talhaoIds,
            doses: doses,
            taxaLitrosPorHa: taxa,
            divisao: divisao,
            horasAteChuva: lancamento.horasAteChuva,
            observacao: obsTexto,
            confirmado: confirmado,
          );
          aplicacaoEfetiva = resultadoAplicacao.aplicacao;
          appIdParaCompensar = aplicacaoEfetiva.id;
        }
      }
      final existente =
          await _repos.servicos.buscarPorLancamentoCampo(id) ??
          (aplicacaoEfetiva?.id != null
              ? await _repos.servicos.buscarPorAplicacao(aplicacaoEfetiva!.id!)
              : null);
      if (existente != null) {
        servico = existente;
      } else {
        servico = await _repos.servicos.salvar(
          Servico(
            operacao: operacao,
            data: dataEfetiva,
            talhaoIds: talhaoIds,
            pessoas: await _porNaEquipe(
              pessoasEfetivas,
              chegando,
              dataEfetiva,
              'colheita do celular, lançamento #$id, por ${administrador.nome}',
            ),
            unidadeProducao: operacao.contaProducao
                ? operacao.unidadeProducao
                : null,
            observacao: obsTexto,
            lancamentoCampoId: id,
            aplicacaoId: aplicacaoEfetiva?.id,
            criadoPor: administrador.id,
          ),
        );
      }
      servicoGravado = true;

      lancamento
        ..situacao = SituacaoLancamento.aprovado
        ..decididoPor = administrador.id
        ..decididoEm = decididoEm
        ..aplicacaoId = aplicacaoEfetiva?.id;
      await _campo.salvarDecisao(lancamento);
    } catch (erro, pilha) {
      if (servicoGravado) {
        // Aplicação e serviço já foram gravados: NÃO volta para pendente para
        // não gerar duplicata no retry. Registra para inspeção e reconciliação.
        final appId = aplicacaoEfetiva?.id;
        final detalheReconciliacao = appId == null
            ? ''
            : ' — reconciliar lancamento_campo.id_aplicacao com servico.id_aplicacao (#$appId)';
        RegistroErros.registrar(
          'gravar decisão do lançamento #$id após criar serviço'
          '$detalheReconciliacao',
          erro,
          pilha,
        );
        rethrow;
      }
      var manterIdAplicacao = false;
      final idOrfao = appIdParaCompensar ?? lancamento.aplicacaoId;
      if (idOrfao != null) {
        var removeuOrfa = false;
        if (appIdParaCompensar != null) {
          try {
            removeuOrfa = await _repos.aplicacoes.remover(appIdParaCompensar);
          } catch (erroComp, pilhaComp) {
            RegistroErros.registrar(
              'remover aplicação órfã #$appIdParaCompensar do lançamento #$id',
              erroComp,
              pilhaComp,
            );
          }
        }
        if (!removeuOrfa) {
          // Não chama voltarParaPendente(id): ele grava id_aplicacao = NULL e
          // apagaria o vínculo com a aplicação órfã, gerando duplicata no retry.
          manterIdAplicacao = true;
          try {
            lancamento
              ..situacao = SituacaoLancamento.pendente
              ..decididoPor = null
              ..decididoEm = null
              ..motivoRecusa = null
              ..aplicacaoId = idOrfao;
            await _campo.salvarDecisao(lancamento);
          } catch (erroDec, pilhaDec) {
            RegistroErros.registrar(
              'preservar id_aplicacao #$idOrfao no lançamento #$id',
              erroDec,
              pilhaDec,
            );
          }
        }
      }
      if (!manterIdAplicacao) {
        try {
          await _campo.voltarParaPendente(id);
        } catch (erroVoltar, pilhaVoltar) {
          RegistroErros.registrar(
            'voltar lançamento #$id para pendente',
            erroVoltar,
            pilhaVoltar,
          );
        }
      }
      rethrow;
    }
    if (resultadoAplicacao != null) {
      _repos.auditoria.registrar(
        tabela: 'aplicacao',
        chaveRegistro: '${resultadoAplicacao.aplicacao.id}',
        acao: 'CADASTRO',
        resumo:
            'Aplicação #${resultadoAplicacao.aplicacao.id} aprovada do celular '
            '(lançamento #$id, por ${administrador.nome})',
      );
    }
    _repos.auditoria.registrar(
      tabela: 'servico',
      chaveRegistro: '${servico.id}',
      acao: 'CADASTRO',
      resumo:
          'Serviço #${servico.id} (${operacao.descricao}) aprovado do celular '
          '(lançamento #$id, por ${administrador.nome})',
    );
    return ResultadoAprovacao(
      servico: servico,
      resultadoAplicacao: resultadoAplicacao,
      aplicacaoReaproveitada: resultadoAplicacao == null
          ? aplicacaoEfetiva
          : null,
    );
  }

  /// Números que nenhum cadastro tem, para quem ainda vai entrar na equipe.
  static const _primeiroProvisorio = 1 << 30;

  /// Liga à [equipe] quem veio só com o nome. Devolve também quem ainda
  /// precisa chegar (ou voltar): quem é novo fica com um número provisório,
  /// também posto em [equipe], até [_porNaEquipe]. Assim ninguém é cadastrado
  /// antes de o lançamento passar em todas as conferências.
  static (List<PessoaLancamento>, Map<int, String>) _ligarPeloNome(
    List<PessoaLancamento> pessoas,
    Map<int, PessoaEquipe> equipe,
    DateTime dia,
  ) {
    final porNome = {
      for (final p in equipe.entries) normalizar(p.value.nome): p.key,
    };
    final chegando = <int, String>{};
    int ligar(String nome) {
      final id = porNome.putIfAbsent(normalizar(nome), () {
        final provisorio = _primeiroProvisorio + chegando.length;
        equipe[provisorio] = PessoaEquipe(
          nome: nome,
          vinculo: VinculoPessoa.temporario,
        );
        chegando[provisorio] = nome;
        return provisorio;
      });
      if (!equipe[id]!.estavaNoDia(dia)) {
        chegando[id] = nome;
      }
      return id;
    }

    return (
      [
        for (final p in pessoas)
          if (p.nomeOutro case final nome?)
            PessoaLancamento(
              pessoaId: ligar(nome),
              quantidade: p.quantidade,
              pesoKg: p.pesoKg,
            )
          else
            p,
      ],
      chegando,
    );
  }

  /// Põe na equipe, como temporário que chegou no [dia], cada um de
  /// [chegando], e troca o número provisório pelo do cadastro.
  Future<List<ProducaoPessoa>> _porNaEquipe(
    List<ProducaoPessoa> pessoas,
    Map<int, String> chegando,
    DateTime dia,
    String deOnde,
  ) async {
    if (chegando.isEmpty) {
      return pessoas;
    }
    final chegada = await Temporarios(_repos.pessoas)
        .chegaram([...chegando.values], dia);
    for (final p in [...chegada.novos, ...chegada.voltaram]) {
      _repos.auditoria.registrar(
        tabela: 'pessoa_equipe',
        chaveRegistro: '${p.id}',
        acao: chegada.novos.contains(p) ? 'CADASTRO' : 'ALTERACAO',
        resumo: 'Chegou: ${p.nome} (temporário), da $deOnde',
      );
    }
    final porNome = {
      for (final p in [
        ...chegada.novos,
        ...chegada.voltaram,
        ...chegada.jaEstavam,
      ])
        normalizar(p.nome): p.id!,
    };
    return [
      for (final p in pessoas)
        if (chegando[p.pessoaId] case final nome?)
          ProducaoPessoa(
            pessoaId: porNome[normalizar(nome)]!,
            quantidade: p.quantidade,
            pesoKg: p.pesoKg,
          )
        else
          p,
    ];
  }

  static List<ProducaoPessoa> _resolverPessoasParaServico(
    LancamentoCampo lancamento,
    List<PessoaLancamento>? corrigidas,
    Map<int, PessoaEquipe> equipe,
  ) {
    if (corrigidas != null) {
      if (corrigidas.isEmpty && lancamento.formatoNovo) {
        throw DadoInvalidoException('pessoas', 'marque ao menos uma pessoa');
      }
      conferirUmaMedidaSo(corrigidas);
      final vistos = <int>{};
      final lista = <ProducaoPessoa>[];
      for (final p in corrigidas) {
        final pid = p.pessoaId;
        if (pid == null) {
          throw DadoInvalidoException(
            'pessoas',
            'cadastre "${p.nomeOutro}" na equipe antes de aprovar',
          );
        }
        if (!vistos.add(pid)) {
          throw DadoInvalidoException(
            'pessoas',
            '${equipe[pid]?.nome ?? 'a mesma pessoa'} aparece duas vezes; '
                'some as quantidades em uma linha só',
          );
        }
        lista.add(_producao(p, pid, equipe));
      }
      return lista;
    }

    if (lancamento.formatoNovo) {
      final lista = <ProducaoPessoa>[];
      for (final p in lancamento.pessoas) {
        final pid = p.pessoaId;
        if (pid == null) {
          throw DadoInvalidoException(
            'pessoas',
            'veio "${p.nomeOutro}", fora da equipe: cadastre a pessoa e '
                'escolha na lista antes de aprovar',
          );
        }
        lista.add(_producao(p, pid, equipe));
      }
      return lista;
    }

    // Formato antigo: tenta ligar cada usuário do celular à sua PessoaEquipe.
    final pessoaPorUsuario = <int, PessoaEquipe>{
      for (final p in equipe.values)
        if (p.usuarioCampoId != null) p.usuarioCampoId!: p,
    };
    final lista = <ProducaoPessoa>[];
    final vistos = <int>{};
    for (final uid in lancamento.trabalhadorIds) {
      final pessoa = pessoaPorUsuario[uid];
      if (pessoa?.id != null && vistos.add(pessoa!.id!)) {
        lista.add(ProducaoPessoa(pessoaId: pessoa.id!));
      }
    }
    return lista;
  }

  static ProducaoPessoa _producao(
    PessoaLancamento p,
    int pessoaId,
    Map<int, PessoaEquipe> equipe,
  ) {
    if (!equipe.containsKey(pessoaId)) {
      throw DadoInvalidoException(
        'pessoas',
        'pessoa #$pessoaId não encontrada na equipe',
      );
    }
    return ProducaoPessoa(
      pessoaId: pessoaId,
      quantidade: p.quantidade,
      pesoKg: p.pesoKg,
    );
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

  /// Os litros de calda de todos os equipamentos juntos, ou nulo se faltou a
  /// de algum.
  static double? _litrosDaDivisao(List<ParteDoEquipamento> divisao) {
    var litros = 0.0;
    for (final d in divisao) {
      final taxa = d.taxaLitrosPorHa;
      if (taxa == null) {
        return null;
      }
      litros += taxa * d.hectares;
    }
    return litros;
  }

  /// O produto faz parte da calda. Menos [litros] que o produto gasto é quase
  /// sempre a calda por hectare, ou uma vírgula, no lugar do total.
  static void _conferirCalda(double? litros, List<ItemLancamento> itens) {
    // Zero ou menos é recusado depois, com a frase de cada campo.
    if (litros == null || litros <= 0) {
      return;
    }
    final produto = itens
        .where((i) => i.liquido)
        .fold<double>(0, (soma, i) => soma + i.quantidadeBase);
    if (litros < produto - 1e-6) {
      throw ValorForaDoComumException(
        'total de calda',
        '${quantidadeBr(litros)} L é menos que os ${quantidadeBr(produto)} L '
            'de produto. O total é a água mais o produto',
      );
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

  /// O que o lançamento tem e a aplicação não guarda em outro lugar. Os
  /// [aplicadores] entram quando foram vários e ninguém disse quanto cada um
  /// fez.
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
    if (l.pessoas.any((p) => p.pessoaId == null) && c.pessoas == null) {
      final primeiro = l.pessoas.firstWhere((p) => p.pessoaId == null);
      throw DadoInvalidoException(
        'pessoas',
        'veio "${primeiro.nomeOutro}", fora da equipe: cadastre e marque '
            'antes de aprovar',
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
