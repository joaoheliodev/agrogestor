import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/cli/interacao.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/aplicacao_service.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/services/dose_informada.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/resultado_aplicacao.dart';

/// Telas rurais simplificadas para o terminal:
/// - Painel da fazenda com as 4 abas informativas (Estoque, Consumo por
///   Talhão/Safra, Desperdício e Histórico);
/// - Registro rápido em 3 passos simples para uso no campo.
class MenuPainelRural {
  final Interacao _ui;
  final Repositorios _repositorios;
  final ParametrosOperacionais Function() _parametros;
  final DateTime Function() _agora;
  final void Function(ResultadoAplicacao resultado) _mostrarResultado;

  MenuPainelRural(
    this._ui,
    this._repositorios, {
    required this._parametros,
    required this._agora,
    required this._mostrarResultado,
  });

  ConsultaFazendaService get _consultas =>
      ConsultaFazendaService(_repositorios, _parametros);

  AplicacaoService get _aplicacaoService => AplicacaoService(
    _repositorios.operacoes,
    _repositorios.aplicadores,
    _repositorios.talhoes,
    _repositorios.insumos,
    _repositorios.aplicacoes,
    _parametros(),
  );

  /// Abre o painel unificado com as 4 abas informativas da fazenda.
  Future<void> abrirPainelAbas() {
    return _ui.menu(
      'PAINEL DA FAZENDA (ABAS DE CONSULTA)',
      [
        OpcaoMenu('[Aba 1] Estoque no galpão e reposição', abaEstoque),
        OpcaoMenu(
          '[Aba 2] Consumo por talhão e por safra',
          abaConsumoTalhaoSafra,
        ),
        OpcaoMenu('[Aba 3] Desperdício detalhado e alertas', abaDesperdicio),
        OpcaoMenu('[Aba 4] Histórico completo e auditoria', abaHistorico),
      ],
      dica:
          'Escolha a aba que deseja consultar. '
          'Dados atuais: ${_repositorios.origem}.',
    );
  }

  /// Aba 1: Estoque físico dos insumos no galpão, consumo e reposição.
  Future<void> abaEstoque() async {
    final resumo = await _consultas.consultarEstoque();
    _ui.secao('ABA 1: ESTOQUE DE INSUMOS NO GALPÃO');
    if (resumo.itens.isEmpty) {
      _ui.aviso('Nenhum insumo cadastrado ainda.');
      _ui.linha(
        'Cadastre insumos na opção 1 ou carregue os exemplos (opção 7).',
      );
      return;
    }

    if (!resumo.incluiEntradasBanco) {
      _ui.linha(
        'Aviso: sem conexão com o banco AWS, o estoque começa com entradas '
        'zeradas até você registrar uma entrada do galpão abaixo.',
      );
      _ui.linha();
    }

    for (final item in resumo.itens) {
      final marca = item.insumo.marca == null ? '' : ' (${item.insumo.marca})';
      _ui.linha('  - ${item.insumo.nome}$marca [${item.insumo.tipo}]');
      if (item.unidadeBase == null) {
        _ui.linha('      Situação: ${item.situacao.texto} (sem movimentação)');
        if (item.entradasNaoConvertidas > 0) {
          _ui.linha(
            '      Entradas em unidade sem conversão direta: '
            '${formatarCompacto(item.entradasNaoConvertidas)}',
          );
        }
        _ui.linha();
        continue;
      }

      final u = item.medida;
      _ui.linha('      Situação: ${item.situacao.texto}');
      if (item.contagem case final contagem?) {
        _ui.linha(
          '      Contado em ${formatarData(contagem.dia)}: '
          '${formatarNumero(contagem.quantidade)} $u. Depois disso:',
        );
      }
      _ui.linha(
        '      Entrou no galpão: ${formatarNumero(item.entradasFisicas)} $u | '
        'Aplicado: ${formatarNumero(item.consumoAplicado)} $u | '
        'Planejado: ${formatarNumero(item.reservadoPendente)} $u',
      );
      _ui.linha(
        '      Saldo atual: ${formatarNumero(item.saldoAtual)} $u | '
        'Após planejado: ${formatarNumero(item.saldoAposReservado)} $u',
      );
      if (item.desperdicioAcumulado > 0) {
        _ui.linha(
          '      Desperdício acumulado: ${formatarNumero(item.desperdicioAcumulado)} $u',
        );
      }
      if (item.situacao == SituacaoEstoque.faltaRepor &&
          item.sugestaoReposicao > 0) {
        final fator = formatarCompacto(_parametros().fatorCompra, 2);
        _ui.linha(
          '      [!] Sugestão de reposição (fator $fator): '
          '${formatarNumero(item.sugestaoReposicao)} $u',
        );
      }
      _ui.linha();
    }

    if (_ui.confirmar('Quer anotar uma entrada física no galpão agora?')) {
      await _registrarEntradaGalpaoInterativa();
    }
  }

  Future<void> _registrarEntradaGalpaoInterativa() async {
    final insumos = await _repositorios.insumos.listarTodos();
    if (insumos.isEmpty) {
      return;
    }
    _ui.subtitulo('Entrada no galpão');
    final insumo = _ui.escolherPorId(
      'Número do insumo',
      insumos,
      descreverInsumo,
    );
    if (insumo == null) {
      return;
    }
    final posUnidade = _ui.escolherOpcao(
      'Unidade da embalagem',
      medidasDoGalpao,
    );
    if (posUnidade == null) {
      return;
    }
    final unidade = medidasDoGalpao[posUnidade];
    final quantidade = _ui.perguntarNumero(
      'Quantidade que entrou ($unidade)',
      minimo: 0,
      exclusivo: true,
    );
    if (quantidade == null) {
      return;
    }
    final obs = _ui.perguntarTexto('Observação [Enter = nenhuma]');
    final entrada = await _consultas.registrarEntradaGalpao(
      insumoId: insumo.id!,
      quantidade: quantidade,
      unidade: unidade,
      data: _agora(),
      observacao: obs,
    );
    final medida = entrada.unidadeBase.split('/').first;
    _ui.sucesso(
      'Entrada anotada: +${formatarNumero(entrada.quantidadeBase)} $medida '
      'de ${insumo.nome}.',
    );
  }

  /// Aba 2: Consumo por talhão e por safra cafeeira.
  Future<void> abaConsumoTalhaoSafra() async {
    final safras = await _consultas.listarSafras();
    _ui.secao('ABA 2: CONSUMO POR TALHÃO E SAFRA');
    if (safras.isEmpty) {
      _ui.aviso(
        'Nenhuma aplicação registrada para consultar por talhão e safra.',
      );
      return;
    }

    String? safraEscolhida;
    if (safras.length > 1) {
      _ui.linha('Safras disponíveis (Enter = mostrar todas):');
      final pos = _ui.escolherOpcao('Filtrar por safra', safras);
      if (pos != null) {
        safraEscolhida = safras[pos];
      }
    }

    final itens = await _consultas.consultarConsumoPorTalhaoESafra(
      safra: safraEscolhida,
    );
    if (itens.isEmpty) {
      _ui.aviso('Nenhum consumo encontrado para o filtro escolhido.');
      return;
    }

    for (final c in itens) {
      final apps = plural(c.quantidadeAplicacoes, 'aplicação', 'aplicações');
      _ui.linha();
      _ui.linha(
        '  Safra ${c.safra} | ${c.talhao.area.nome} / ${c.talhao.nome} '
        '(${formatarNumero(c.talhao.hectares)} ha) — ${c.quantidadeAplicacoes} $apps',
      );
      if (c.totalPrevistoLitros > 0 || c.totalAplicadoLitros > 0) {
        _ui.linha(
          '    Líquidos: aplicado ${formatarNumero(c.totalAplicadoLitros, 3)} L '
          '(${formatarNumero(c.mediaLitrosPorHa, 3)} L/ha) | '
          'previsto ${formatarNumero(c.totalPrevistoLitros, 3)} L | '
          'desperdício ${formatarNumero(c.totalDesperdicadoLitros, 3)} L',
        );
      }
      if (c.totalPrevistoKg > 0 || c.totalAplicadoKg > 0) {
        _ui.linha(
          '    Sólidos:  aplicado ${formatarNumero(c.totalAplicadoKg, 3)} kg '
          '(${formatarNumero(c.mediaKgPorHa, 3)} kg/ha) | '
          'previsto ${formatarNumero(c.totalPrevistoKg, 3)} kg | '
          'desperdício ${formatarNumero(c.totalDesperdicadoKg, 3)} kg',
        );
      }
      for (final ins in c.insumos) {
        final medida = ins.unidade.texto.split('/').first;
        _ui.linha(
          '      • ${ins.insumo.nome}: aplicado ${formatarNumero(ins.quantidadeAplicada, 3)} $medida '
          '(previsto ${formatarNumero(ins.quantidadePrevista, 3)} $medida)',
        );
      }
    }
  }

  /// Aba 3: Desperdício detalhado por insumo, talhão, equipamento e imprevisto.
  Future<void> abaDesperdicio() async {
    final safras = await _consultas.listarSafras();
    _ui.secao('ABA 3: DESPERDÍCIO DETALHADO');
    if (safras.isEmpty) {
      _ui.aviso('Ainda não há aplicações registradas.');
      return;
    }

    String? safraEscolhida;
    if (safras.length > 1) {
      final pos = _ui.escolherOpcao(
        'Filtrar por safra [Enter = todas]',
        safras,
      );
      if (pos != null) {
        safraEscolhida = safras[pos];
      }
    }

    final relatorio = await _consultas.consultarDesperdicioDetalhado(
      safra: safraEscolhida,
    );

    if (relatorio.totaisGerais.isEmpty &&
        relatorio.reaplicacoesPorImprevisto.isEmpty) {
      _ui.aviso('Ainda não há dose realizada ou reaplicação para detalhar.');
      return;
    }

    if (relatorio.totaisGerais.isNotEmpty) {
      _ui.subtitulo('Totais gerais');
      for (final t in relatorio.totaisGerais.values) {
        final medida = t.unidade.split('/').first;
        _ui.linha(
          '  ${t.unidade}: previsto ${formatarNumero(t.totalPrevisto, 3)} $medida | '
          'realizado ${formatarNumero(t.totalRealizado, 3)} $medida | '
          'desperdiçado ${formatarNumero(t.volumeDesperdicado, 3)} $medida '
          '(${formatarNumero(t.percentual, 1)}%)',
        );
      }
    }

    if (relatorio.porInsumo.isNotEmpty) {
      _ui.subtitulo('Por produto (do maior desperdício para o menor)');
      for (final d in relatorio.porInsumo) {
        final medida = d.unidade.texto.split('/').first;
        _ui.linha(
          '  • ${d.insumo.nome}: desperdiçado ${formatarNumero(d.desperdicado, 3)} $medida '
          '(${formatarNumero(d.percentual, 1)}%) | '
          'crítico: ${d.ocorrenciasCriticas} | atenção: ${d.ocorrenciasAtencao}',
        );
      }
    }

    if (relatorio.porTalhao.isNotEmpty) {
      _ui.subtitulo('Por talhão');
      for (final d in relatorio.porTalhao) {
        _ui.linha(
          '  • ${d.talhao.area.nome} / ${d.talhao.nome}: '
          '${formatarNumero(d.desperdicadoLitros, 3)} L | '
          '${formatarNumero(d.desperdicadoKg, 3)} kg',
        );
      }
    }

    if (relatorio.porEquipamento.isNotEmpty) {
      _ui.subtitulo('Por equipamento');
      for (final d in relatorio.porEquipamento) {
        _ui.linha(
          '  • ${d.tipo}: ${d.aplicacoes} '
          '${plural(d.aplicacoes, 'aplicação', 'aplicações')} | '
          'desperdício ${formatarNumero(d.desperdicadoLitros, 3)} L / '
          '${formatarNumero(d.desperdicadoKg, 3)} kg',
        );
      }
    }

    if (relatorio.reaplicacoesPorImprevisto.isNotEmpty) {
      _ui.subtitulo('Reaplicações por imprevisto');
      for (final motivo in MotivoReaplicacao.values) {
        final qtd = relatorio.reaplicacoesPorImprevisto[motivo];
        if (qtd != null && qtd > 0) {
          _ui.linha('  • ${motivo.texto}: $qtd');
        }
      }
    }
  }

  /// Aba 4: Histórico completo de aplicações (com alertas) e auditoria.
  Future<void> abaHistorico() async {
    _ui.secao('ABA 4: HISTÓRICO DE APLICAÇÕES E AUDITORIA');
    final apenasAlertas = _ui.confirmar(
      'Mostrar só aplicações com alerta (chuva/sobredose)?',
    );
    final historico = await _consultas.consultarHistorico(
      apenasAlertas: apenasAlertas,
    );

    if (historico.aplicacoes.isEmpty) {
      _ui.aviso('Nenhuma aplicação encontrada para esse filtro.');
    } else {
      _ui.subtitulo('Aplicações (mais recentes primeiro)');
      for (final item in historico.aplicacoes) {
        final app = item.aplicacao;
        final alertas = <String>[
          if (item.precisaReaplicar) 'REAPLICAR',
          if (item.temSobredose) 'SOBREDOSE',
          if (item.temDosePendente) 'DOSE PENDENTE',
        ];
        final marca = alertas.isEmpty ? 'OK' : alertas.join(', ');
        _ui.linha(
          '  [${app.id}] ${formatarData(app.data)} (Safra ${item.safra}) | '
          '${app.operacao.descricao} | ${tiposDeEquipamento(app)} | '
          '${app.talhoes.map((t) => t.nome).join(', ')} '
          '(${formatarNumero(app.areaTotalHa)} ha) -> $marca',
        );
        if (item.totalPrevistoLitros > 0 || item.totalRealizadoLitros > 0) {
          _ui.linha(
            '       Líquidos: previsto ${formatarNumero(item.totalPrevistoLitros, 3)} L | '
            'aplicado ${formatarNumero(item.totalRealizadoLitros, 3)} L',
          );
        }
        if (item.totalPrevistoKg > 0 || item.totalRealizadoKg > 0) {
          _ui.linha(
            '       Sólidos:  previsto ${formatarNumero(item.totalPrevistoKg, 3)} kg | '
            'aplicado ${formatarNumero(item.totalRealizadoKg, 3)} kg',
          );
        }
      }
    }

    if (historico.auditoria.isNotEmpty) {
      _ui.subtitulo('Últimas alterações registradas (auditoria)');
      for (final evento in historico.auditoria.take(10)) {
        _ui.linha(
          '  • ${formatarData(evento.dataHora)} [${evento.acao}] '
          '${evento.resumo} (${evento.origem})',
        );
      }
    }
  }

  /// Fluxo simplificado em 3 passos grandes para o usuário rural no campo.
  Future<void> registroRapidoCampo() async {
    final operacoes = await _repositorios.operacoes.listarTodos();
    final aplicadores = await _repositorios.aplicadores.listarTodos();
    final talhoes = await _repositorios.talhoes.listarTodos();
    final insumos = await _repositorios.insumos.listarTodos();

    final faltam = [
      if (operacoes.isEmpty) 'operação',
      if (aplicadores.isEmpty) 'equipamento',
      if (talhoes.isEmpty) 'talhão',
      if (insumos.isEmpty) 'produto/insumo',
    ];
    if (faltam.isNotEmpty) {
      _ui.aviso('Antes de anotar a aplicação, cadastre: ${faltam.join(', ')}.');
      _ui.linha('Dica: use a opção 7 para carregar os dados de exemplo.');
      return;
    }

    _ui.secao('ANOTAR APLICAÇÃO RÁPIDA (3 PASSOS)');
    _ui.linha('Data de hoje usada automaticamente: ${formatarData(_agora())}.');
    _ui.linha('Aperte Enter sem digitar para cancelar a qualquer momento.');

    // PASSO 1: Onde e com qual equipamento
    _ui.etapa(1, 3, 'Onde e com qual equipamento');
    final Operacao operacao;
    if (operacoes.length == 1) {
      operacao = operacoes.first;
      _ui.linha(
        '  Trabalho selecionado automaticamente: ${operacao.descricao}',
      );
    } else {
      final escolhida = _ui.escolherPorId(
        'Número do trabalho (operação)',
        operacoes,
        (o) => o.descricao,
      );
      if (escolhida == null) {
        return;
      }
      operacao = escolhida;
    }

    final Aplicador aplicador;
    if (aplicadores.length == 1) {
      aplicador = aplicadores.first;
      _ui.linha(
        '  Equipamento selecionado automaticamente: '
        '${aplicador.descreverCapacidade()}',
      );
    } else {
      final escolhido = _ui.escolherPorId(
        'Número do equipamento (trator/drone/bomba)',
        aplicadores,
        (a) => a.descreverCapacidade(),
      );
      if (escolhido == null) {
        return;
      }
      aplicador = escolhido;
    }

    final escolhidos = _ui.escolherVariosPorId(
      'Talhões onde aplicou (ex.: 1 ou 1,2)',
      talhoes,
      descreverTalhao,
    );
    if (escolhidos == null) {
      return;
    }

    // PASSO 2: Produto e quantidades
    _ui.etapa(2, 3, 'Produto usado e quantidades');
    final taxa = _ui.perguntarNumero(
      'Água/calda por hectare (L/ha)',
      minimo: 0,
      exclusivo: true,
    );
    if (taxa == null) {
      return;
    }

    final insumo = _ui.escolherPorId(
      'Número do produto usado',
      insumos,
      descreverInsumo,
    );
    if (insumo == null) {
      return;
    }
    const unidades = ['mL/ha', 'L/ha', 'L/1000L', 'g/ha', 'kg/ha'];
    final posUnidade = _ui.escolherOpcao('Medida do produto', unidades);
    if (posUnidade == null) {
      return;
    }
    final unidade = unidades[posUnidade];
    final prevista = _ui.perguntarNumero(
      'Quanto o agrônomo pediu? ($unidade)',
      minimo: 0,
      exclusivo: true,
    );
    if (prevista == null) {
      return;
    }
    final realizada = _ui.perguntarNumero(
      'Quanto foi aplicado de verdade? ($unidade) [Enter = ainda vai aplicar]',
      minimo: 0,
    );

    // PASSO 3: Chuva e confirmar
    _ui.etapa(3, 3, 'Chuva e gravação');
    double? horasChuva;
    MotivoReaplicacao? motivo;
    if (_ui.confirmar('Choveu logo depois de aplicar?')) {
      horasChuva = _ui.perguntarNumero(
        'Quantas horas depois choveu? (ex.: 2)',
        minimo: 0,
      );
    }

    final doses = [
      DoseInformada(
        insumoId: insumo.id!,
        dosePrevista: prevista,
        doseRealizada: realizada,
        unidade: unidade,
      ),
    ];
    final talhaoIds = [for (final t in escolhidos) t.id!];

    final carga = await _aplicacaoService.calcularCarga(
      aplicadorId: aplicador.id!,
      talhaoIds: talhaoIds,
      doses: doses,
      taxaLitrosPorHa: taxa,
    );

    _ui.subtitulo('Confira antes de salvar');
    _ui.linha('  Talhões: ${escolhidos.map((t) => t.nome).join(', ')}');
    _ui.linha('  Produto: ${insumo.nome} ($prevista $unidade)');
    if (carga.volumeCaldaL != null) {
      _ui.linha('  Calda: ${formatarNumero(carga.volumeCaldaL!)} L');
    }
    if (carga.massaProdutosKg != null) {
      _ui.linha('  Sólidos: ${formatarNumero(carga.massaProdutosKg!)} kg');
    }

    if (!_ui.confirmar('Salvar agora?', padrao: true)) {
      _ui.aviso('Cancelado. Nada foi gravado.');
      return;
    }

    final resultado = await _ui.comConfirmacao(
      (confirmado) => _aplicacaoService.registrar(
        data: _agora(),
        operacaoId: operacao.id!,
        aplicadorId: aplicador.id!,
        talhaoIds: talhaoIds,
        doses: doses,
        taxaLitrosPorHa: taxa,
        horasAteChuva: horasChuva,
        motivoReaplicacao: motivo,
        confirmado: confirmado,
      ),
    );
    if (resultado == null) {
      return;
    }
    _repositorios.auditoria.registrar(
      tabela: 'aplicacao',
      chaveRegistro: '${resultado.aplicacao.id}',
      acao: 'CADASTRO',
      resumo: 'Aplicação rápida #${resultado.aplicacao.id} (${insumo.nome})',
    );
    _mostrarResultado(resultado);
  }
}
