import 'dart:math';

import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/galpao/contagem_galpao.dart';
import 'package:caderno_fazenda/galpao/contagem_service.dart';
import 'package:caderno_fazenda/logica/alertas_operacionais.dart';
import 'package:caderno_fazenda/logica/calculo_desperdicio.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/logica/calculos_calda.dart';
import 'package:caderno_fazenda/logica/safra_cafe.dart';
import 'package:caderno_fazenda/logica/totais_desperdicio.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';
import 'package:caderno_fazenda/repositories/memoria/estoque_auditoria_memoria.dart';
import 'package:caderno_fazenda/repositories/mysql/leitor_consulta_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';

/// Saldo físico de um insumo em uma unidade base (`L/ha` -> `L` ou `kg/ha` -> `kg`).
class ItemEstoqueInsumo {
  final Insumo insumo;

  /// `'L/ha'`, `'kg/ha'` ou `null` quando o insumo ainda não teve movimentação.
  final String? unidadeBase;

  /// Medida física para exibição: `'L'`, `'kg'` ou `''`.
  String get medida {
    if (unidadeBase == null) {
      return '';
    }
    return unidadeBase!.split('/').first;
  }

  /// A contagem do galpão que está valendo. Nula se ninguém contou ainda.
  final ContagemGalpao? contagem;

  /// O que entrou e o que foi aplicado: depois da [contagem], ou desde sempre.
  final double entradasFisicas;
  final double consumoAplicado;
  final double reservadoPendente;
  final double desperdicioAcumulado;
  final double saldoAtual;
  final double saldoAposReservado;
  final double sugestaoReposicao;
  final SituacaoEstoque situacao;

  /// Quantidade em unidades sem conversão fixa (ex.: `galão`, `unidade`).
  final double entradasNaoConvertidas;

  const ItemEstoqueInsumo({
    required this.insumo,
    required this.unidadeBase,
    this.contagem,
    required this.entradasFisicas,
    required this.consumoAplicado,
    required this.reservadoPendente,
    required this.desperdicioAcumulado,
    required this.saldoAtual,
    required this.saldoAposReservado,
    required this.sugestaoReposicao,
    required this.situacao,
    this.entradasNaoConvertidas = 0,
  });
}

/// Resumo consolidado do estoque físico da fazenda.
class ResumoEstoque {
  final List<ItemEstoqueInsumo> itens;
  final List<EntradaEstoqueRegistro> entradasSessao;
  final bool incluiEntradasBanco;

  const ResumoEstoque({
    required this.itens,
    required this.entradasSessao,
    required this.incluiEntradasBanco,
  });
}

/// Consumo de um insumo específico dentro de um talhão e safra.
class ConsumoInsumoNoTalhao {
  final Insumo insumo;
  final UnidadeDose unidade;
  final double quantidadePrevista;
  final double quantidadeAplicada;
  final double quantidadeDesperdicada;
  final int aplicacoesComRealizado;

  const ConsumoInsumoNoTalhao({
    required this.insumo,
    required this.unidade,
    required this.quantidadePrevista,
    required this.quantidadeAplicada,
    required this.quantidadeDesperdicada,
    required this.aplicacoesComRealizado,
  });
}

/// Consumo consolidado de um talhão dentro de uma safra cafeeira.
class ConsumoTalhaoSafra {
  final String safra;
  final Talhao talhao;
  final int quantidadeAplicacoes;
  final double totalPrevistoLitros;
  final double totalAplicadoLitros;
  final double totalDesperdicadoLitros;
  final double totalPrevistoKg;
  final double totalAplicadoKg;
  final double totalDesperdicadoKg;
  final List<ConsumoInsumoNoTalhao> insumos;

  const ConsumoTalhaoSafra({
    required this.safra,
    required this.talhao,
    required this.quantidadeAplicacoes,
    required this.totalPrevistoLitros,
    required this.totalAplicadoLitros,
    required this.totalDesperdicadoLitros,
    required this.totalPrevistoKg,
    required this.totalAplicadoKg,
    required this.totalDesperdicadoKg,
    required this.insumos,
  });

  /// Média aplicada em litros por hectare no talhão nesta safra.
  double get mediaLitrosPorHa =>
      talhao.hectares > 0 ? totalAplicadoLitros / talhao.hectares : 0;

  /// Média aplicada em quilos por hectare no talhão nesta safra.
  double get mediaKgPorHa =>
      talhao.hectares > 0 ? totalAplicadoKg / talhao.hectares : 0;
}

/// Desperdício agrupado por insumo e unidade.
class DesperdicioPorInsumo {
  final Insumo insumo;
  final UnidadeDose unidade;
  final double previsto;
  final double realizado;
  final double desperdicado;
  final int ocorrenciasAtencao;
  final int ocorrenciasCriticas;

  const DesperdicioPorInsumo({
    required this.insumo,
    required this.unidade,
    required this.previsto,
    required this.realizado,
    required this.desperdicado,
    required this.ocorrenciasAtencao,
    required this.ocorrenciasCriticas,
  });

  double get percentual => previsto > 0 ? desperdicado / previsto * 100 : 0;
}

/// Desperdício agrupado por talhão.
class DesperdicioPorTalhao {
  final Talhao talhao;
  final double previstoLitros;
  final double realizadoLitros;
  final double desperdicadoLitros;
  final double previstoKg;
  final double realizadoKg;
  final double desperdicadoKg;

  const DesperdicioPorTalhao({
    required this.talhao,
    required this.previstoLitros,
    required this.realizadoLitros,
    required this.desperdicadoLitros,
    required this.previstoKg,
    required this.realizadoKg,
    required this.desperdicadoKg,
  });
}

/// Desperdício agrupado por tipo de equipamento (`drone`, `trator`, `bomba costal`).
class DesperdicioPorEquipamento {
  final String tipo;
  final int aplicacoes;
  final double previstoLitros;
  final double desperdicadoLitros;
  final double previstoKg;
  final double desperdicadoKg;

  const DesperdicioPorEquipamento({
    required this.tipo,
    required this.aplicacoes,
    required this.previstoLitros,
    required this.desperdicadoLitros,
    required this.previstoKg,
    required this.desperdicadoKg,
  });
}

/// Relatório detalhado de desperdício e reaplicações.
class RelatorioDesperdicio {
  final String? safraFiltrada;
  final Map<String, TotaisDesperdicio> totaisGerais;
  final List<DesperdicioPorInsumo> porInsumo;
  final List<DesperdicioPorTalhao> porTalhao;
  final List<DesperdicioPorEquipamento> porEquipamento;
  final Map<MotivoReaplicacao, int> reaplicacoesPorImprevisto;

  /// As contagens do galpão em que faltou produto, da mais nova para a mais
  /// antiga.
  final List<ContagemConferida> faltasNaContagem;

  const RelatorioDesperdicio({
    required this.safraFiltrada,
    required this.totaisGerais,
    required this.porInsumo,
    required this.porTalhao,
    required this.porEquipamento,
    required this.reaplicacoesPorImprevisto,
    required this.faltasNaContagem,
  });
}

/// Linha do histórico de aplicações com safra e alertas calculados.
class ItemHistoricoAplicacao {
  final Aplicacao aplicacao;
  final String safra;
  final DecisaoChuva? chuva;
  final bool precisaReaplicar;
  final bool temSobredose;
  final bool temDosePendente;
  final double totalPrevistoLitros;
  final double totalRealizadoLitros;
  final double totalPrevistoKg;
  final double totalRealizadoKg;

  const ItemHistoricoAplicacao({
    required this.aplicacao,
    required this.safra,
    required this.chuva,
    required this.precisaReaplicar,
    required this.temSobredose,
    required this.temDosePendente,
    required this.totalPrevistoLitros,
    required this.totalRealizadoLitros,
    required this.totalPrevistoKg,
    required this.totalRealizadoKg,
  });
}

/// Quantas mudanças o Histórico mostra de uma vez.
const mudancasPorVez = 30;

/// Resultado da aba Histórico: aplicações filtradas e trilha de auditoria.
class HistoricoFazenda {
  final List<ItemHistoricoAplicacao> aplicacoes;

  /// As mudanças, da mais nova para a mais antiga. Vem uma a mais que
  /// [mudancasPorVez] quando há outras mais antigas.
  final List<EventoAuditoria> auditoria;

  const HistoricoFazenda({required this.aplicacoes, required this.auditoria});
}

/// Serviço de consultas informativas da fazenda:
/// - estoque de insumos no galpão;
/// - consumo por talhão e por safra cafeeira;
/// - desperdício detalhado (insumo, talhão, equipamento e reaplicações);
/// - histórico completo de aplicações e auditoria.
class ConsultaFazendaService {
  final Repositorios _repositorios;
  final ParametrosOperacionais Function() _parametros;

  ConsultaFazendaService(this._repositorios, this._parametros);

  /// Registra uma entrada física no galpão convertendo para a base do
  /// sistema (`L` ou `kg`). Com o MySQL conectado, grava no banco (fica
  /// guardada); sem ele, vale só enquanto o programa está aberto.
  Future<EntradaEstoqueRegistro> registrarEntradaGalpao({
    required int insumoId,
    required double quantidade,
    required String unidade,
    DateTime? data,
    String? observacao,
  }) async {
    final insumo = await _repositorios.insumos.exigirPorId(insumoId, 'insumo');
    final ({double quantidadeBase, String unidadeDoseBase})? convertida;
    try {
      convertida = normalizarEntradaEstoque(quantidade, unidade);
    } on CaldaException catch (erro) {
      throw DadoInvalidoException('quantidade', erro.message);
    }
    if (convertida == null) {
      throw DadoInvalidoException(
        'unidade',
        'use L, mL, kg, g ou ton para entrada de estoque',
      );
    }
    cabeNaColuna(
      convertida.quantidadeBase,
      'quantidade',
      casas: 3,
      maximo: 999999999.999,
    );

    final medida = convertida.unidadeDoseBase.split('/').first;
    final textoQuantidade = quantidade == quantidade.truncateToDouble()
        ? quantidade.toInt().toString()
        : quantidade.toString();
    final comoInformada = '$textoQuantidade ${unidade.trim()}';
    final leitor = _repositorios.leitorConsultaMysql;
    final EntradaEstoqueRegistro registro;
    if (leitor == null) {
      registro = _repositorios.entradasEstoque.registrar(
        insumoId: insumo.id!,
        quantidadeBase: convertida.quantidadeBase,
        unidadeBase: convertida.unidadeDoseBase,
        comoInformada: comoInformada,
        data: data,
        observacao: observacao,
      );
    } else {
      // Com o MySQL, a entrada vai para o banco (compra + item_compra) e
      // passa a contar no estoque pela leitura de item_compra. Fica fora da
      // lista da sessão para não ser somada duas vezes.
      final agora = data ?? DateTime.now();
      final dia = DateTime(agora.year, agora.month, agora.day);
      final obs = observacao?.trim();
      final id = await leitor.gravarEntradaGalpao(
        insumoId: insumo.id!,
        quantidadeBase: convertida.quantidadeBase,
        unidadeBase: convertida.unidadeDoseBase,
        data: dia,
        observacao: obs,
      );
      registro = EntradaEstoqueRegistro(
        id: id,
        insumoId: insumo.id!,
        quantidadeBase: convertida.quantidadeBase,
        unidadeBase: convertida.unidadeDoseBase,
        comoInformada: comoInformada,
        data: dia,
        observacao: obs == null || obs.isEmpty ? null : obs,
      );
    }
    _repositorios.auditoria.registrar(
      tabela: 'estoque_galpao',
      chaveRegistro: '${registro.id}',
      acao: 'ENTRADA',
      resumo:
          'Entrada no galpão: ${insumo.nome} (+${convertida.quantidadeBase.toStringAsFixed(2)} $medida)',
    );
    return registro;
  }

  /// Consulta o saldo físico de cada insumo combinando entradas do banco
  /// (quando conectado ao MySQL), entradas manuais no galpão e saídas das
  /// aplicações registradas. Produto que já foi contado parte da contagem.
  ///
  /// Quem soma é o banco. [agora] só muda nos testes.
  Future<ResumoEstoque> consultarEstoque({DateTime? agora}) async {
    final hoje = agora ?? DateTime.now();
    final recentesDesde = DateTime(hoje.year - 1, hoje.month, hoje.day);
    final paradoAntesDe = DateTime(hoje.year - 2, hoje.month, hoje.day);
    final insumos = await _repositorios.insumos.listarTodos();
    final leitor = _repositorios.leitorConsultaMysql;
    final entradasBanco = leitor == null
        ? const <EntradaDeInsumo>[]
        : await leitor.somarEntradas(recentesDesde: recentesDesde);
    final entradasSessao = _repositorios.entradasEstoque.listar();

    final entradasPorChave = <(int, String), _EntradaSomada>{};
    final naoConvertidasPorInsumo = <int, double>{};

    for (final entrada in entradasBanco) {
      final convertida = normalizarEntradaEstoque(
        entrada.quantidade,
        entrada.unidadeMedida,
      );
      if (convertida == null) {
        naoConvertidasPorInsumo[entrada.insumoId] =
            (naoConvertidasPorInsumo[entrada.insumoId] ?? 0) +
            entrada.quantidade;
        continue;
      }
      final fatorDaUnidade = convertida.quantidadeBase / entrada.quantidade;
      entradasPorChave
          .putIfAbsent((
            entrada.insumoId,
            convertida.unidadeDoseBase,
          ), _EntradaSomada.new)
          .somar(
            convertida.quantidadeBase,
            recente: entrada.quantidadeRecente * fatorDaUnidade,
            dia: entrada.ultima,
          );
    }

    for (final entrada in entradasSessao) {
      entradasPorChave
          .putIfAbsent((
            entrada.insumoId,
            entrada.unidadeBase,
          ), _EntradaSomada.new)
          .somar(
            entrada.quantidadeBase,
            recente: entrada.data.isBefore(recentesDesde)
                ? 0
                : entrada.quantidadeBase,
            dia: entrada.data,
          );
    }

    final saidasPorChave = {
      for (final saida in await _repositorios.aplicacoes.somarSaidas(
        recentesDesde: recentesDesde,
      ))
        (saida.insumoId, saida.unidade): saida,
    };

    final contagens = {
      for (final c in await _repositorios.contagens.valendo())
        (c.insumoId, '${c.medida}/ha'): c,
    };
    // Só o que veio depois da contagem mais velha que ainda vale.
    final movimentos = contagens.isEmpty
        ? const <MovimentoGalpao>[]
        : await movimentosDoGalpao(
            _repositorios,
            {for (final c in contagens.values) c.insumoId},
            desde: contagens.values
                .map((c) => c.dia)
                .reduce((a, b) => a.isBefore(b) ? a : b),
          );

    final fator = _parametros().fatorCompra;
    final itens = <ItemEstoqueInsumo>[];

    for (final insumo in insumos) {
      final id = insumo.id;
      if (id == null) {
        continue;
      }
      final unidades = <String>{
        for (final unidade in const ['L/ha', 'kg/ha'])
          if ((entradasPorChave[(id, unidade)]?.total ?? 0) > 0 ||
              (saidasPorChave[(id, unidade)]?.consumo ?? 0) > 0 ||
              (saidasPorChave[(id, unidade)]?.reservado ?? 0) > 0 ||
              contagens.containsKey((id, unidade)))
            unidade,
      };

      if (unidades.isEmpty) {
        final naoConv = naoConvertidasPorInsumo[id] ?? 0;
        itens.add(
          ItemEstoqueInsumo(
            insumo: insumo,
            unidadeBase: null,
            entradasFisicas: 0,
            consumoAplicado: 0,
            reservadoPendente: 0,
            desperdicioAcumulado: 0,
            saldoAtual: 0,
            saldoAposReservado: 0,
            sugestaoReposicao: 0,
            situacao: SituacaoEstoque.semEntradaInformada,
            entradasNaoConvertidas: naoConv,
          ),
        );
        continue;
      }

      for (final unidade in unidades) {
        final entrada = entradasPorChave[(id, unidade)];
        final saida = saidasPorChave[(id, unidade)];
        final contagem = contagens[(id, unidade)];
        final depois = contagem == null
            ? (entrou: entrada?.total ?? 0.0, usou: saida?.consumo ?? 0.0)
            : depoisDaContagem(contagem, movimentos);
        final entradas = depois.entrou;
        final consumo = depois.usou;
        final reservado = saida?.reservado ?? 0;
        final contado = contagem?.quantidade ?? 0;
        final resumo = calcularSaldoEstoque(
          entradas: contado + entradas,
          // Contar zero de um produto que nunca entrou nem saiu não diz que
          // ele acabou.
          temEntradaRegistrada:
              contado + entradas > 0 ||
              (contagem != null && (entrada != null || saida != null)),
          consumoRealizado: consumo,
          reservadoPendente: reservado,
          fatorCompra: fator,
          referencia: max(entrada?.recente ?? 0, saida?.consumoRecente ?? 0),
          paradoHaMuitoTempo: ![
            entrada?.ultima,
            saida?.ultima,
          ].nonNulls.any((dia) => !dia.isBefore(paradoAntesDe)),
        );
        itens.add(
          ItemEstoqueInsumo(
            insumo: insumo,
            unidadeBase: unidade,
            contagem: contagem,
            entradasFisicas: entradas,
            consumoAplicado: consumo,
            reservadoPendente: reservado,
            desperdicioAcumulado: saida?.desperdicio ?? 0,
            saldoAtual: resumo.saldoAtual,
            saldoAposReservado: resumo.saldoAposReservado,
            sugestaoReposicao: resumo.sugestaoCompra,
            situacao: resumo.situacao,
            entradasNaoConvertidas: naoConvertidasPorInsumo[id] ?? 0,
          ),
        );
      }
    }

    // Ordena priorizando quem precisa repor / estoque baixo, depois por nome.
    itens.sort((a, b) {
      final ordemA = _prioridadeSituacao(a.situacao);
      final ordemB = _prioridadeSituacao(b.situacao);
      if (ordemA != ordemB) {
        return ordemA.compareTo(ordemB);
      }
      return a.insumo.nome.toLowerCase().compareTo(b.insumo.nome.toLowerCase());
    });

    return ResumoEstoque(
      itens: itens,
      entradasSessao: entradasSessao,
      incluiEntradasBanco: leitor != null,
    );
  }

  /// Lista as safras cafeeiras presentes nas aplicações, da mais recente para a
  /// mais antiga.
  Future<List<String>> listarSafras({bool comContagens = false}) async {
    final meses = await _repositorios.aplicacoes.listarMeses();
    final contagens = comContagens
        ? await _repositorios.contagens.listar()
        : const <ContagemGalpao>[];
    final safras = <String>{
      for (final mes in meses) safraDeCafe(mes),
      for (final c in contagens) safraDeCafe(c.dia),
    }.toList();
    safras.sort((a, b) => b.compareTo(a));
    return safras;
  }

  /// As aplicações de uma [safra], ou todas quando ela é `null`. Pede ao banco
  /// só o período da safra, para a tela não ficar mais lenta a cada ano.
  Future<List<Aplicacao>> _aplicacoesDaSafra(String? safra) {
    final periodo = safra == null ? null : periodoDaSafra(safra);
    return periodo == null
        ? _repositorios.aplicacoes.listarTodos()
        : _repositorios.aplicacoes.listarPorPeriodo(
            periodo.inicio,
            periodo.fim,
          );
  }

  /// Consolida o consumo de insumos por talhão e por safra cafeeira.
  ///
  /// Numa aplicação com vários talhões, cada talhão recebe exatamente
  /// `talhao.hectares * dose`, garantindo que a soma de todos os talhões bata
  /// com o total da fazenda.
  Future<List<ConsumoTalhaoSafra>> consultarConsumoPorTalhaoESafra({
    String? safra,
    int? areaId,
    int? talhaoId,
  }) async {
    final filtroSafra = _textoOpcional(safra);
    final aplicacoes = await _aplicacoesDaSafra(filtroSafra);
    final grupos = <(String, int), _AcumuladorTalhaoSafra>{};

    for (final aplicacao in aplicacoes) {
      final safraAplicacao = safraDeCafe(aplicacao.data);
      if (filtroSafra != null && safraAplicacao != filtroSafra) {
        continue;
      }
      for (final talhao in aplicacao.talhoes) {
        final idTalhao = talhao.id;
        if (idTalhao == null) {
          continue;
        }
        if (areaId != null && talhao.area.id != areaId) {
          continue;
        }
        if (talhaoId != null && idTalhao != talhaoId) {
          continue;
        }

        final acc = grupos.putIfAbsent((
          safraAplicacao,
          idTalhao,
        ), () => _AcumuladorTalhaoSafra(safraAplicacao, talhao));
        acc.quantidadeAplicacoes++;

        for (final item in aplicacao.insumos) {
          final idInsumo = item.insumo.id;
          if (idInsumo == null) {
            continue;
          }
          final area = talhao.hectares;
          final previsto = quantidadeProdutoPorHa(area, item.dosePrevista);
          final realizada = item.doseRealizada;
          final aplicado = realizada == null
              ? 0.0
              : quantidadeProdutoPorHa(area, realizada);
          final desperdicio = realizada == null
              ? 0.0
              : quantidadeDesperdicadaNaArea(
                  area,
                  item.dosePrevista,
                  realizada,
                );

          if (item.unidade == UnidadeDose.litrosPorHectare) {
            acc.previstoL += previsto;
            acc.aplicadoL += aplicado;
            acc.desperdicadoL += desperdicio;
          } else {
            acc.previstoKg += previsto;
            acc.aplicadoKg += aplicado;
            acc.desperdicadoKg += desperdicio;
          }

          final accInsumo = acc.insumos.putIfAbsent((
            idInsumo,
            item.unidade,
          ), () => _AcumuladorInsumoTalhao(item.insumo, item.unidade));
          accInsumo.previsto += previsto;
          if (realizada != null) {
            accInsumo.aplicado += aplicado;
            accInsumo.desperdicado += desperdicio;
            accInsumo.aplicacoesComRealizado++;
          }
        }
      }
    }

    final resultado = [for (final acc in grupos.values) acc.construir()];
    resultado.sort((a, b) {
      final cmpSafra = b.safra.compareTo(a.safra);
      if (cmpSafra != 0) {
        return cmpSafra;
      }
      final cmpArea = a.talhao.area.nome.compareTo(b.talhao.area.nome);
      if (cmpArea != 0) {
        return cmpArea;
      }
      return a.talhao.nome.compareTo(b.talhao.nome);
    });
    return resultado;
  }

  /// Gera a visão detalhada de desperdício (totais gerais, por insumo,
  /// por talhão, por tipo de equipamento, reaplicações por imprevisto e o que
  /// faltou quando o galpão foi contado).
  Future<RelatorioDesperdicio> consultarDesperdicioDetalhado({
    String? safra,
  }) async {
    final filtroSafra = _textoOpcional(safra);
    final aplicacoes = await _aplicacoesDaSafra(filtroSafra);
    final parametros = _parametros();

    final dosesParaTotal = <DoseNaArea>[];
    final porInsumo = <(int, UnidadeDose), _AcumuladorDesperdicioInsumo>{};
    final porTalhao = <int, _AcumuladorDesperdicioTalhao>{};
    final porEquipamento = <String, _AcumuladorDesperdicioEquipamento>{};
    final porImprevisto = <MotivoReaplicacao, int>{};

    for (final aplicacao in aplicacoes) {
      if (filtroSafra != null && safraDeCafe(aplicacao.data) != filtroSafra) {
        continue;
      }

      final motivo = _imprevistoDe(aplicacao, parametros.limiteChuvaHoras);
      if (motivo != null) {
        porImprevisto[motivo] = (porImprevisto[motivo] ?? 0) + 1;
      }

      // Dois tratores na mesma aplicação são uma aplicação de trator.
      final equipamentos = <String, double>{};
      for (final (:aplicador, :parte) in aplicacao.partes) {
        equipamentos.update(
          aplicador.tipo,
          (soma) => soma + parte,
          ifAbsent: () => parte,
        );
      }
      for (final tipo in equipamentos.keys) {
        porEquipamento
            .putIfAbsent(tipo, () => _AcumuladorDesperdicioEquipamento(tipo))
            .aplicacoes++;
      }

      final areaTotal = aplicacao.areaTotalHa;
      for (final item in aplicacao.insumos) {
        dosesParaTotal.add(
          DoseNaArea(
            areaHa: areaTotal,
            dosePrevista: item.dosePrevista,
            doseRealizada: item.doseRealizada,
            unidade: item.unidade.texto,
          ),
        );

        final realizada = item.doseRealizada;
        if (realizada == null) {
          continue;
        }

        final previsto = quantidadeProdutoPorHa(areaTotal, item.dosePrevista);
        final aplicado = quantidadeProdutoPorHa(areaTotal, realizada);
        final desperdicio = quantidadeDesperdicadaNaArea(
          areaTotal,
          item.dosePrevista,
          realizada,
        );
        final status = avaliarSobredose(
          item.dosePrevista,
          realizada,
          toleranciaPercentual: parametros.toleranciaSobredosePercentual,
        );

        final idInsumo = item.insumo.id;
        if (idInsumo != null) {
          final accIns = porInsumo.putIfAbsent((
            idInsumo,
            item.unidade,
          ), () => _AcumuladorDesperdicioInsumo(item.insumo, item.unidade));
          accIns.previsto += previsto;
          accIns.realizado += aplicado;
          accIns.desperdicado += desperdicio;
          if (status == StatusSobredose.atencao) {
            accIns.atencao++;
          } else if (status == StatusSobredose.critico) {
            accIns.critico++;
          }
        }

        for (final MapEntry(key: tipo, value: parte) in equipamentos.entries) {
          final accEquip = porEquipamento[tipo]!;
          if (item.unidade == UnidadeDose.litrosPorHectare) {
            accEquip.previstoL += previsto * parte;
            accEquip.desperdicadoL += desperdicio * parte;
          } else {
            accEquip.previstoKg += previsto * parte;
            accEquip.desperdicadoKg += desperdicio * parte;
          }
        }

        for (final talhao in aplicacao.talhoes) {
          final idTalhao = talhao.id;
          if (idTalhao == null) {
            continue;
          }
          final accTal = porTalhao.putIfAbsent(
            idTalhao,
            () => _AcumuladorDesperdicioTalhao(talhao),
          );
          final prevT = quantidadeProdutoPorHa(
            talhao.hectares,
            item.dosePrevista,
          );
          final realT = quantidadeProdutoPorHa(talhao.hectares, realizada);
          final despT = quantidadeDesperdicadaNaArea(
            talhao.hectares,
            item.dosePrevista,
            realizada,
          );
          if (item.unidade == UnidadeDose.litrosPorHectare) {
            accTal.previstoL += prevT;
            accTal.realizadoL += realT;
            accTal.desperdicadoL += despT;
          } else {
            accTal.previstoKg += prevT;
            accTal.realizadoKg += realT;
            accTal.desperdicadoKg += despT;
          }
        }
      }
    }

    final listaInsumos = [for (final acc in porInsumo.values) acc.construir()]
      ..sort((a, b) => b.desperdicado.compareTo(a.desperdicado));

    final listaTalhoes = [for (final acc in porTalhao.values) acc.construir()]
      ..sort((a, b) {
        final totalB = b.desperdicadoLitros + b.desperdicadoKg;
        final totalA = a.desperdicadoLitros + a.desperdicadoKg;
        return totalB.compareTo(totalA);
      });

    final listaEquipamentos = [
      for (final acc in porEquipamento.values) acc.construir(),
    ]..sort((a, b) => b.aplicacoes.compareTo(a.aplicacoes));

    final periodo = filtroSafra == null ? null : periodoDaSafra(filtroSafra);
    return RelatorioDesperdicio(
      safraFiltrada: filtroSafra,
      totaisGerais: totalizarPorUnidade(dosesParaTotal),
      porInsumo: listaInsumos,
      porTalhao: listaTalhoes,
      porEquipamento: listaEquipamentos,
      reaplicacoesPorImprevisto: porImprevisto,
      faltasNaContagem: await ContagemService(_repositorios)
          .comFalta(inicio: periodo?.inicio, fim: periodo?.fim),
    );
  }

  /// Consulta o histórico de aplicações (mais recentes primeiro) com filtros e
  /// a trilha de auditoria disponível (triggers do MySQL ou eventos locais), a
  /// partir da mudança [mudancasAntesDe] para trás.
  Future<HistoricoFazenda> consultarHistorico({
    String? safra,
    int? talhaoId,
    int? insumoId,
    DateTime? de,
    DateTime? ate,
    bool apenasAlertas = false,
    int? mudancasAntesDe,
  }) async {
    final inicio = de == null ? null : DateTime(de.year, de.month, de.day);
    final fim = ate == null ? null : DateTime(ate.year, ate.month, ate.day);
    if (inicio != null && fim != null && inicio.isAfter(fim)) {
      throw DadoInvalidoException(
        'período',
        'a data inicial não pode ser maior que a final',
      );
    }

    final filtroSafra = _textoOpcional(safra);
    final aplicacoesBase = (inicio != null && fim != null)
        ? await _repositorios.aplicacoes.listarPorPeriodo(inicio, fim)
        : await _aplicacoesDaSafra(filtroSafra);
    final parametros = _parametros();
    final itens = <ItemHistoricoAplicacao>[];

    for (final aplicacao in aplicacoesBase) {
      if (inicio != null && aplicacao.data.isBefore(inicio)) {
        continue;
      }
      if (fim != null && aplicacao.data.isAfter(fim)) {
        continue;
      }
      final safraAplicacao = safraDeCafe(aplicacao.data);
      if (filtroSafra != null && safraAplicacao != filtroSafra) {
        continue;
      }
      if (talhaoId != null &&
          !aplicacao.talhoes.any((talhao) => talhao.id == talhaoId)) {
        continue;
      }
      if (insumoId != null &&
          !aplicacao.insumos.any((item) => item.insumo.id == insumoId)) {
        continue;
      }

      final item = _itemDoHistorico(aplicacao, parametros);
      if (apenasAlertas && !item.precisaReaplicar && !item.temSobredose) {
        continue;
      }
      itens.add(item);
    }

    itens.sort((a, b) {
      final cmpData = b.aplicacao.data.compareTo(a.aplicacao.data);
      if (cmpData != 0) {
        return cmpData;
      }
      return (b.aplicacao.id ?? 0).compareTo(a.aplicacao.id ?? 0);
    });

    final leitor = _repositorios.leitorConsultaMysql;
    final auditoria = leitor != null
        ? await leitor.lerHistoricoAlteracoes(
            limite: mudancasPorVez + 1,
            antesDe: mudancasAntesDe,
          )
        : _repositorios.auditoria.listar(
            limite: mudancasPorVez + 1,
            antesDe: mudancasAntesDe,
          );

    return HistoricoFazenda(aplicacoes: itens, auditoria: auditoria);
  }

  /// As [limite] aplicações mais novas, com os mesmos alertas do histórico.
  Future<List<ItemHistoricoAplicacao>> consultarUltimas({
    int limite = 5,
  }) async {
    final parametros = _parametros();
    return [
      for (final aplicacao in await _repositorios.aplicacoes.listarRecentes(
        limite: limite,
      ))
        _itemDoHistorico(aplicacao, parametros),
    ];
  }

  /// Só a aplicação [id], como ela aparece no histórico; vazio se não existe.
  Future<HistoricoFazenda> consultarAplicacao(int id) async {
    final aplicacao = await _repositorios.aplicacoes.buscarPorId(id);
    return HistoricoFazenda(
      aplicacoes: [
        if (aplicacao != null) _itemDoHistorico(aplicacao, _parametros()),
      ],
      auditoria: const [],
    );
  }

  ItemHistoricoAplicacao _itemDoHistorico(
    Aplicacao aplicacao,
    ParametrosOperacionais parametros,
  ) {
    final chuva = aplicacao.horasAteChuva == null
        ? null
        : avaliarChuva(
            aplicacao.horasAteChuva!,
            limiteHoras: parametros.limiteChuvaHoras,
          );
    final precisaReaplicar =
        chuva == DecisaoChuva.reaplicar || aplicacao.motivoReaplicacao != null;

    var temSobredose = false;
    var temPendente = false;
    var prevL = 0.0;
    var realL = 0.0;
    var prevKg = 0.0;
    var realKg = 0.0;
    final area = aplicacao.areaTotalHa;

    for (final item in aplicacao.insumos) {
      final prev = quantidadeProdutoPorHa(area, item.dosePrevista);
      final realizada = item.doseRealizada;
      final real = realizada == null
          ? 0.0
          : quantidadeProdutoPorHa(area, realizada);
      if (item.unidade == UnidadeDose.litrosPorHectare) {
        prevL += prev;
        realL += real;
      } else {
        prevKg += prev;
        realKg += real;
      }

      if (realizada == null) {
        temPendente = true;
      } else {
        final status = avaliarSobredose(
          item.dosePrevista,
          realizada,
          toleranciaPercentual: parametros.toleranciaSobredosePercentual,
        );
        if (status == StatusSobredose.atencao ||
            status == StatusSobredose.critico) {
          temSobredose = true;
        }
      }
    }

    return ItemHistoricoAplicacao(
      aplicacao: aplicacao,
      safra: safraDeCafe(aplicacao.data),
      chuva: chuva,
      precisaReaplicar: precisaReaplicar,
      temSobredose: temSobredose,
      temDosePendente: temPendente,
      totalPrevistoLitros: prevL,
      totalRealizadoLitros: realL,
      totalPrevistoKg: prevKg,
      totalRealizadoKg: realKg,
    );
  }

  MotivoReaplicacao? _imprevistoDe(Aplicacao aplicacao, double limiteChuva) {
    final gravado = aplicacao.motivoReaplicacao;
    if (gravado != null) {
      return gravado;
    }
    final horas = aplicacao.horasAteChuva;
    if (horas == null) {
      return null;
    }
    return avaliarChuva(horas, limiteHoras: limiteChuva) ==
            DecisaoChuva.reaplicar
        ? MotivoReaplicacao.chuva
        : null;
  }

  int _prioridadeSituacao(SituacaoEstoque situacao) {
    return switch (situacao) {
      SituacaoEstoque.faltaRepor => 0,
      SituacaoEstoque.estoqueBaixo => 1,
      SituacaoEstoque.disponivel => 2,
      SituacaoEstoque.semEntradaInformada => 3,
      SituacaoEstoque.semUso => 4,
    };
  }

  String? _textoOpcional(String? valor) {
    final limpo = valor?.trim();
    return limpo == null || limpo.isEmpty ? null : limpo;
  }
}

/// Entradas de um insumo somadas numa unidade só (litro ou quilo).
class _EntradaSomada {
  double total = 0;
  double recente = 0;
  DateTime? ultima;

  void somar(double quantidade, {required double recente, DateTime? dia}) {
    total += quantidade;
    this.recente += recente;
    final antes = ultima;
    if (dia != null && (antes == null || dia.isAfter(antes))) {
      ultima = dia;
    }
  }
}

class _AcumuladorTalhaoSafra {
  final String safra;
  final Talhao talhao;
  int quantidadeAplicacoes = 0;
  double previstoL = 0;
  double aplicadoL = 0;
  double desperdicadoL = 0;
  double previstoKg = 0;
  double aplicadoKg = 0;
  double desperdicadoKg = 0;
  final Map<(int, UnidadeDose), _AcumuladorInsumoTalhao> insumos = {};

  _AcumuladorTalhaoSafra(this.safra, this.talhao);

  ConsumoTalhaoSafra construir() {
    final listaInsumos = [for (final acc in insumos.values) acc.construir()]
      ..sort((a, b) => a.insumo.nome.compareTo(b.insumo.nome));
    return ConsumoTalhaoSafra(
      safra: safra,
      talhao: talhao,
      quantidadeAplicacoes: quantidadeAplicacoes,
      totalPrevistoLitros: previstoL,
      totalAplicadoLitros: aplicadoL,
      totalDesperdicadoLitros: desperdicadoL,
      totalPrevistoKg: previstoKg,
      totalAplicadoKg: aplicadoKg,
      totalDesperdicadoKg: desperdicadoKg,
      insumos: listaInsumos,
    );
  }
}

class _AcumuladorInsumoTalhao {
  final Insumo insumo;
  final UnidadeDose unidade;
  double previsto = 0;
  double aplicado = 0;
  double desperdicado = 0;
  int aplicacoesComRealizado = 0;

  _AcumuladorInsumoTalhao(this.insumo, this.unidade);

  ConsumoInsumoNoTalhao construir() {
    return ConsumoInsumoNoTalhao(
      insumo: insumo,
      unidade: unidade,
      quantidadePrevista: previsto,
      quantidadeAplicada: aplicado,
      quantidadeDesperdicada: desperdicado,
      aplicacoesComRealizado: aplicacoesComRealizado,
    );
  }
}

class _AcumuladorDesperdicioInsumo {
  final Insumo insumo;
  final UnidadeDose unidade;
  double previsto = 0;
  double realizado = 0;
  double desperdicado = 0;
  int atencao = 0;
  int critico = 0;

  _AcumuladorDesperdicioInsumo(this.insumo, this.unidade);

  DesperdicioPorInsumo construir() {
    return DesperdicioPorInsumo(
      insumo: insumo,
      unidade: unidade,
      previsto: previsto,
      realizado: realizado,
      desperdicado: desperdicado,
      ocorrenciasAtencao: atencao,
      ocorrenciasCriticas: critico,
    );
  }
}

class _AcumuladorDesperdicioTalhao {
  final Talhao talhao;
  double previstoL = 0;
  double realizadoL = 0;
  double desperdicadoL = 0;
  double previstoKg = 0;
  double realizadoKg = 0;
  double desperdicadoKg = 0;

  _AcumuladorDesperdicioTalhao(this.talhao);

  DesperdicioPorTalhao construir() {
    return DesperdicioPorTalhao(
      talhao: talhao,
      previstoLitros: previstoL,
      realizadoLitros: realizadoL,
      desperdicadoLitros: desperdicadoL,
      previstoKg: previstoKg,
      realizadoKg: realizadoKg,
      desperdicadoKg: desperdicadoKg,
    );
  }
}

class _AcumuladorDesperdicioEquipamento {
  final String tipo;
  int aplicacoes = 0;
  double previstoL = 0;
  double desperdicadoL = 0;
  double previstoKg = 0;
  double desperdicadoKg = 0;

  _AcumuladorDesperdicioEquipamento(this.tipo);

  DesperdicioPorEquipamento construir() {
    return DesperdicioPorEquipamento(
      tipo: tipo,
      aplicacoes: aplicacoes,
      previstoLitros: previstoL,
      desperdicadoLitros: desperdicadoL,
      previstoKg: previstoKg,
      desperdicadoKg: desperdicadoKg,
    );
  }
}
