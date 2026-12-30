import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/dose_invalida_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logica/alertas_operacionais.dart';
import 'package:caderno_fazenda/logica/calculo_desperdicio.dart';
import 'package:caderno_fazenda/logica/calculos_calda.dart';
import 'package:caderno_fazenda/logica/limites_de_bom_senso.dart';
import 'package:caderno_fazenda/logica/normalizacao_dose.dart';
import 'package:caderno_fazenda/logica/totais_desperdicio.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/aplicacao_aplicador.dart';
import 'package:caderno_fazenda/models/aplicacao_insumo.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/repositories/interfaces/aplicacao_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/aplicador_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/insumo_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/operacao_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/talhao_repository.dart';
import 'package:caderno_fazenda/services/dose_informada.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/resultado_aplicacao.dart';

/// Quanto um dos equipamentos fez. A calda pode faltar quando o produto é
/// sólido.
typedef ParteDoEquipamento = ({
  int aplicadorId,
  double hectares,
  double? taxaLitrosPorHa,
});

/// A parte do equipamento [id], de quem escreveu o total de [litros] dele ou a
/// [taxa] já por hectare. [hectares] que não servem são recusados ao registrar,
/// antes de a conta valer.
ParteDoEquipamento parteDoEquipamento(
  int id, {
  required double hectares,
  double? litros,
  double? taxa,
}) => (
  aplicadorId: id,
  hectares: hectares,
  taxaLitrosPorHa: litros == null ? taxa : litros / hectares,
);

/// Caso de uso principal do sistema: registrar uma aplicação.
///
/// É aqui que as camadas se encontram. O serviço busca os dados pelos
/// repositórios (que escondem o banco), chama as funções puras de
/// `lib/logica` para decidir e calcular, monta o objeto de domínio e só então
/// grava. É também o serviço quem lança as exceções de negócio: as funções de
/// lógica apenas devolvem o resultado, e aqui ele vira exceção ou alerta.
class AplicacaoService {
  final OperacaoRepository _operacoes;
  final AplicadorRepository _aplicadores;
  final TalhaoRepository _talhoes;
  final InsumoRepository _insumos;
  final AplicacaoRepository _aplicacoes;

  /// Valores das regras da fazenda (tolerância, limite da chuva, fator de
  /// compra).
  final ParametrosOperacionais parametros;

  /// Cria o serviço com os repositórios necessários e os [parametros] das
  /// regras.
  AplicacaoService(
    this._operacoes,
    this._aplicadores,
    this._talhoes,
    this._insumos,
    this._aplicacoes,
    this.parametros,
  );

  /// Registra uma aplicação e devolve o que foi calculado.
  ///
  /// Passos, na ordem em que acontecem (os mesmos do fluxograma em
  /// `docs/fluxograma/fluxo_dados.md`):
  /// 1. Confere a calda.
  /// 2. Busca operação, aplicador, talhões e insumos pelos ids.
  /// 3. Normaliza cada dose para L/ha (líquido) ou kg/ha (sólido).
  /// 4. Monta a aplicação, que garante as próprias regras.
  /// 5. Calcula o volume de calda e a massa de produtos sólidos.
  /// 6. Calcula quantas viagens o aplicador faz para levar a calda e os
  ///    sólidos.
  /// 7. Aplica a regra da chuva, se [horasAteChuva] foi informada. As horas e
  ///    o [motivoReaplicacao] (chuva, sol, vento...) ficam gravados na
  ///    aplicação, para o aviso de reaplicar aparecer nas consultas e o BI
  ///    agrupar por imprevisto. Se a regra mandar reaplicar e nenhum motivo
  ///    foi informado, o motivo gravado é [MotivoReaplicacao.chuva].
  /// 8. Calcula, por insumo, a quantidade prevista, a quantidade a comprar, o
  ///    desperdício e o status de sobredose.
  /// 9. Grava a aplicação.
  ///
  /// A capacidade do aplicador vale POR VIAGEM (voo do drone, enchida da bomba
  /// costal, carga do trator). Uma aplicação maior que a capacidade não é
  /// erro: ela é registrada inteira, como um lançamento só, e o resultado diz
  /// quantas viagens são necessárias. As viagens só são calculadas quando o
  /// aplicador tem a capacidade cadastrada (a do trator ainda não foi
  /// levantada); sem ela ficam nulas.
  ///
  /// A calda é o total de litros, água mais produto ([caldaTotalL]), ou já por
  /// hectare ([taxaLitrosPorHa]). Só o produto líquido precisa dela; o sólido
  /// que vai na água pode ter. O total fica gravado na aplicação.
  ///
  /// Quando vários equipamentos trabalharam, a [divisao] diz quantos hectares
  /// cada um fez e a calda dele: ela vale no lugar de [aplicadorId] e da calda,
  /// e precisa somar a área dos talhões.
  ///
  /// Lança `RegistroNaoEncontradoException` para id que não existe,
  /// `DadoInvalidoException` para dado inválido (taxa, unidade, lista vazia,
  /// horas negativas...) e [DoseInvalidaException] para dose inválida. Nada é
  /// gravado se alguma delas for lançada.
  Future<ResultadoAplicacao> registrar({
    required DateTime data,
    required int operacaoId,
    required int aplicadorId,
    required List<int> talhaoIds,
    required List<DoseInformada> doses,
    double? caldaTotalL,
    double? taxaLitrosPorHa,
    List<ParteDoEquipamento> divisao = const [],
    double? horasAteChuva,
    MotivoReaplicacao? motivoReaplicacao,
    String? observacao,
    bool confirmado = false,
  }) async {
    positivoOuNulo(caldaTotalL, 'total de calda');
    if (divisao.isEmpty && taxaLitrosPorHa != null) {
      _exigirTaxa(taxaLitrosPorHa);
    }
    conferirDataDaAplicacao(data);

    final operacao = await _operacoes.exigirPorId(operacaoId, 'operação');
    final talhoes = await _buscarTalhoes(talhaoIds);
    final equipamentos = await _montarDivisao(divisao, talhoes);
    final aplicador =
        equipamentos.firstOrNull?.aplicador ??
        await _aplicadores.exigirPorId(aplicadorId, 'aplicador');
    final area = talhoes.fold<double>(0, (s, t) => s + t.hectares);
    final (litros, taxa) = switch ((caldaTotalL, taxaLitrosPorHa)) {
      _ when equipamentos.isNotEmpty => _caldaDe(equipamentos),
      (final total?, _) => (total, total / area),
      (_, final porHa?) => (volumeCalda(area, porHa), porHa),
      _ => (null, null),
    };
    final itens = await _montarItens(doses, taxa ?? _semCalda);
    final precisaDeCalda = itens.any(_vaiEmCalda);
    if (taxa == null && precisaDeCalda) {
      throw equipamentos.isEmpty
          ? DadoInvalidoException(
              'total de calda',
              'escreva quantos litros foram, somando água e produto',
            )
          : DadoInvalidoException(
              'calda',
              'escreva quantos litros cada equipamento usou',
            );
    }

    final aplicacao = Aplicacao(
      data: data,
      operacao: operacao,
      aplicador: aplicador,
      equipamentos: equipamentos,
      talhoes: talhoes,
      insumos: itens,
      observacao: observacao,
      horasAteChuva: horasAteChuva,
      caldaTotalL:
          precisaDeCalda || caldaTotalL != null || equipamentos.isNotEmpty
          ? litros
          : null,
      motivoReaplicacao: motivoReaplicacao,
    );

    final carga = _carga(aplicacao);
    final chuva = decisaoDeChuva(aplicacao);
    if (chuva == DecisaoChuva.reaplicar) {
      aplicacao.motivoReaplicacao ??= MotivoReaplicacao.chuva;
    }

    if (!confirmado) {
      conferirCalda(aplicacao, aplicacao.caldaTotalL);
      for (final item in aplicacao.insumos) {
        conferirDosePrevista(item);
        conferirDoseRealizada(item, item.doseRealizada);
      }
      await _conferirRepetida(aplicacao);
    }

    final avaliacoes = <AvaliacaoInsumo>[];
    for (final item in aplicacao.insumos) {
      avaliacoes.add(_avaliar(item, aplicacao.areaTotalHa));
    }

    await _aplicacoes.salvar(aplicacao);
    return ResultadoAplicacao(
      aplicacao: aplicacao,
      insumos: avaliacoes,
      volumeCaldaL: carga.volumeCaldaL,
      massaProdutosKg: carga.massaProdutosKg,
      viagensCalda: carga.viagensCalda,
      viagensSolidos: carga.viagensSolidos,
      chuva: chuva,
    );
  }

  /// Calcula, sem gravar nada, o que a aplicação leva de calda e de sólidos e
  /// quantas viagens o aplicador faz.
  ///
  /// Serve para conferir antes de [registrar]. Como a capacidade do aplicador
  /// vale por viagem, uma taxa digitada errada não é mais barrada por um erro
  /// de capacidade: ela aparece aqui como um volume (ou um número de viagens)
  /// fora do esperado, e dá tempo de corrigir.
  ///
  /// Usa os mesmos dados e as mesmas regras de [registrar] que mexem na
  /// carga, então os números são os mesmos que ele vai devolver. Lança
  /// `RegistroNaoEncontradoException` para id que não existe,
  /// `DadoInvalidoException` para dado inválido (taxa, unidade, lista vazia,
  /// talhão ou insumo repetido) e [DoseInvalidaException] para dose inválida.
  Future<CargaAplicacao> calcularCarga({
    required int aplicadorId,
    required List<int> talhaoIds,
    required List<DoseInformada> doses,
    required double taxaLitrosPorHa,
  }) async {
    _exigirTaxa(taxaLitrosPorHa);
    final aplicador = await _aplicadores.exigirPorId(aplicadorId, 'aplicador');
    final talhoes = await _buscarTalhoes(talhaoIds);
    final itens = await _montarItens(doses, taxaLitrosPorHa);

    // A aplicação provisória só existe para reaproveitar as regras do modelo
    // (ao menos um talhão e um insumo, sem repetidos). Nada dela é gravado.
    final provisoria = Aplicacao(
      data: DateTime(2000),
      operacao: Operacao(descricao: 'Prévia da carga'),
      aplicador: aplicador,
      talhoes: talhoes,
      insumos: itens,
    );
    if (itens.any(_vaiEmCalda)) {
      provisoria.caldaTotalL = volumeCalda(
        provisoria.areaTotalHa,
        taxaLitrosPorHa,
      );
    }
    return _carga(provisoria);
  }

  /// Soma previsto, realizado e desperdício de todas as aplicações já
  /// gravadas, separando litros de quilos.
  ///
  /// É o equivalente em Dart das medidas do BI (Total Previsto, Total
  /// Realizado, Volume Desperdiçado e % Desperdício). Só entram os insumos
  /// que já têm dose realizada. A chave do mapa é a unidade (`L/ha` ou
  /// `kg/ha`).
  Future<Map<String, TotaisDesperdicio>> resumoDesperdicio() async {
    final todas = await _aplicacoes.listarTodos();
    final doses = <DoseNaArea>[];
    for (final aplicacao in todas) {
      final area = aplicacao.areaTotalHa;
      for (final item in aplicacao.insumos) {
        final dose = DoseNaArea(
          areaHa: area,
          dosePrevista: item.dosePrevista,
          doseRealizada: item.doseRealizada,
          unidade: item.unidade.texto,
        );
        doses.add(dose);
      }
    }
    return totalizarPorUnidade(doses);
  }

  /// Já existe uma aplicação igual (mesmo dia, operação, talhões e
  /// produtos)? Quase sempre é Enter duas vezes ou duas pessoas lançando a
  /// mesma ficha, e o estoque descontaria em dobro.
  Future<void> _conferirRepetida(Aplicacao nova) async {
    Set<int?> ids(Iterable<Object?> itens) => {
      for (final i in itens)
        switch (i) {
          Talhao t => t.id,
          AplicacaoInsumo a => a.insumo.id,
          _ => null,
        },
    };
    final talhoes = ids(nova.talhoes);
    final insumos = ids(nova.insumos);
    final doDia = await _aplicacoes.listarPorPeriodo(nova.data, nova.data);
    for (final a in doDia) {
      if (a.operacao.id == nova.operacao.id &&
          ids(a.talhoes).containsAll(talhoes) &&
          talhoes.containsAll(ids(a.talhoes)) &&
          ids(a.insumos).containsAll(insumos) &&
          insumos.containsAll(ids(a.insumos))) {
        throw ValorForaDoComumException(
          'aplicação',
          'já existe uma igual no mesmo dia (#${a.id}), com os mesmos '
              'talhões e produtos',
        );
      }
    }
  }

  void _exigirTaxa(double? taxa) {
    if (taxa == null || !taxa.isFinite || taxa <= 0) {
      throw DadoInvalidoException('taxa (L/ha)', 'deve ser maior que zero');
    }
  }

  /// No lugar da taxa quando só tem produto sólido, que não vai em calda.
  static const _semCalda = 1.0;

  /// O que cada equipamento fez. A soma tem que dar a área dos [talhoes].
  Future<List<AplicacaoAplicador>> _montarDivisao(
    List<ParteDoEquipamento> divisao,
    List<Talhao> talhoes,
  ) async {
    if (divisao.isEmpty) {
      return const [];
    }
    final partes = [
      for (final d in divisao)
        AplicacaoAplicador(
          aplicador: await _aplicadores.exigirPorId(
            d.aplicadorId,
            'equipamento',
          ),
          hectares: d.hectares,
          taxaLitrosPorHa: d.taxaLitrosPorHa,
        ),
    ];
    final soma = partes.fold<double>(0, (s, p) => s + p.hectares);
    final area = talhoes.fold<double>(0, (s, t) => s + t.hectares);
    if ((soma - area).abs() > folgaDaDivisaoHa + 1e-9) {
      throw DadoInvalidoException(
        'hectares de cada equipamento',
        'somam ${formatarCompacto(soma)} ha, e os talhões marcados têm '
            '${formatarCompacto(area)} ha',
      );
    }
    return partes;
  }

  /// Os litros de calda de todos os equipamentos juntos e quanto dá por hectare,
  /// ou nulos se faltou a de algum.
  static (double?, double?) _caldaDe(List<AplicacaoAplicador> equipamentos) {
    var litros = 0.0;
    var hectares = 0.0;
    for (final e in equipamentos) {
      final taxa = e.taxaLitrosPorHa;
      if (taxa == null) {
        return (null, null);
      }
      litros += taxa * e.hectares;
      hectares += e.hectares;
    }
    return (litros, litros / hectares);
  }

  Future<List<Talhao>> _buscarTalhoes(List<int> ids) async {
    final talhoes = <Talhao>[];
    for (final id in ids) {
      talhoes.add(await _talhoes.exigirPorId(id, 'talhão'));
    }
    return talhoes;
  }

  Future<List<AplicacaoInsumo>> _montarItens(
    List<DoseInformada> doses,
    double taxa,
  ) async {
    final itens = <AplicacaoInsumo>[];
    for (final dose in doses) {
      final insumo = await _insumos.exigirPorId(dose.insumoId, 'insumo');
      itens.add(_montarItem(insumo, dose, taxa));
    }
    return itens;
  }

  /// Passo 3: converte a dose da ficha para a base do banco.
  AplicacaoInsumo _montarItem(Insumo insumo, DoseInformada dose, double taxa) {
    final previsto = _normalizar(dose.dosePrevista, dose.unidade, taxa);
    final informada = dose.doseRealizada;
    double? realizado;
    if (informada != null) {
      realizado = _normalizar(informada, dose.unidade, taxa).valor;
    }
    final unidade = UnidadeDose.deTexto(previsto.unidade);
    AplicacaoInsumo.conferirSeCabeNoBanco(
      previsto.valor,
      unidade,
      'dose prevista',
    );
    if (realizado != null) {
      AplicacaoInsumo.conferirSeCabeNoBanco(
        realizado,
        unidade,
        'dose aplicada',
      );
    }
    return AplicacaoInsumo(
      insumo: insumo,
      unidade: unidade,
      dosePrevista: previsto.valor,
      doseRealizada: realizado,
    );
  }

  /// Traduz os erros da família `CaldaException` (lib/logica) para as
  /// exceções do domínio.
  DoseNormalizada _normalizar(double dose, String unidade, double taxa) {
    try {
      return normalizarDoseInformada(dose, unidade, taxa);
    } on UnidadeDesconhecidaException catch (e) {
      throw DadoInvalidoException('unidade da dose', e.message);
    } on CaldaException {
      throw DoseInvalidaException(dose, unidade);
    }
  }

  static bool _vaiEmCalda(AplicacaoInsumo item) =>
      item.unidade == UnidadeDose.litrosPorHectare;

  /// Passo 5: massa total, em kg, dos insumos sólidos; nula se não há sólido.
  double? _massaDeSolidos(Aplicacao aplicacao) {
    final area = aplicacao.areaTotalHa;
    var massa = 0.0;
    var temSolido = false;
    for (final item in aplicacao.insumos) {
      if (item.unidade == UnidadeDose.quilosPorHectare) {
        temSolido = true;
        massa += quantidadeProdutoPorHa(area, item.dosePrevista);
      }
    }
    return temSolido ? massa : null;
  }

  /// Passos 5 e 6: o que a aplicação leva e quantas viagens isso dá.
  CargaAplicacao _carga(Aplicacao aplicacao) {
    final volume = aplicacao.caldaTotalL;
    final massa = _massaDeSolidos(aplicacao);
    final aplicador = aplicacao.aplicador;
    final equipamentos = aplicacao.equipamentos;
    return CargaAplicacao(
      volumeCaldaL: volume,
      massaProdutosKg: massa,
      viagensCalda: equipamentos.isEmpty || volume == null
          ? _viagens(volume, aplicador.capacidadeMaximaL, 'L')
          : _somarViagens([
              for (final e in equipamentos)
                _viagens(
                  e.hectares * e.taxaLitrosPorHa!,
                  e.aplicador.capacidadeMaximaL,
                  'L',
                ),
            ]),
      viagensSolidos: _somarViagens([
        for (final (:aplicador, :parte) in aplicacao.partes)
          _viagens(
            massa == null ? null : massa * parte,
            aplicador.capacidadeMaximaKg,
            'kg',
          ),
      ]),
    );
  }

  /// As viagens de todos os equipamentos, ou nula se faltou a conta de algum.
  static int? _somarViagens(List<int?> viagens) => viagens.contains(null)
      ? null
      : viagens.fold<int>(0, (soma, v) => soma + v!);

  /// Passo 6: quantas viagens o aplicador faz para levar a [quantidade]. É
  /// nulo quando não há o que levar ou quando o aplicador não tem a
  /// [capacidade] cadastrada, porque aí não dá para calcular.
  int? _viagens(double? quantidade, double? capacidade, String unidade) {
    if (quantidade == null || capacidade == null) {
      return null;
    }
    try {
      return viagensNecessarias(quantidade, capacidade);
    } on CaldaException {
      throw DadoInvalidoException('capacidade ($unidade)', 'valor inválido');
    }
  }

  /// Passo 7: aplica a regra da chuva, com o limite configurado, às horas
  /// gravadas na [aplicacao]. Devolve null se a chuva não foi informada.
  ///
  /// A decisão não é gravada: é calculada de novo a cada consulta, com o
  /// limite em vigor. Se a fazenda mudar o limite, as consultas passam a usar
  /// o novo.
  DecisaoChuva? decisaoDeChuva(Aplicacao aplicacao) {
    final horas = aplicacao.horasAteChuva;
    if (horas == null) {
      return null;
    }
    final decisao = avaliarChuva(
      horas,
      limiteHoras: parametros.limiteChuvaHoras,
    );
    if (decisao == DecisaoChuva.entradaInvalida) {
      throw DadoInvalidoException('chuva (horas)', 'não pode ser negativa');
    }
    return decisao;
  }

  /// Passo 8: números de um insumo (previsto, realizado, desperdício, a comprar
  /// e status de sobredose).
  AvaliacaoInsumo _avaliar(AplicacaoInsumo item, double areaHa) {
    final prevista = quantidadeProdutoPorHa(areaHa, item.dosePrevista);
    final fator = parametros.fatorCompra;
    final compra = quantidadeAComprar(prevista, fator: fator);

    double? quantidadeRealizada;
    double? quantidadeDesperdicada;
    double? percentual;
    StatusSobredose? status;
    final realizada = item.doseRealizada;
    if (realizada != null) {
      quantidadeRealizada = quantidadeProdutoPorHa(areaHa, realizada);
      quantidadeDesperdicada = quantidadeDesperdicadaNaArea(
        areaHa,
        item.dosePrevista,
        realizada,
      );
      percentual = percentualDesperdicio(item.dosePrevista, realizada);
      status = avaliarSobredose(
        item.dosePrevista,
        realizada,
        toleranciaPercentual: parametros.toleranciaSobredosePercentual,
      );
    }
    return AvaliacaoInsumo(
      item: item,
      quantidadePrevista: prevista,
      quantidadeRealizada: quantidadeRealizada,
      quantidadeDesperdicada: quantidadeDesperdicada,
      quantidadeAComprar: compra,
      percentualDesperdicio: percentual,
      statusSobredose: status,
    );
  }
}

/// Recusa a data de aplicação absurda: antes de [anoMinimoAplicacao] ou mais
/// de [diasNoFuturoMaximoAplicacao] dias no futuro (01/01/0026, 2099...).
/// Uma aplicação assim some da safra certa sem ninguém perceber.
void conferirDataDaAplicacao(DateTime data, {DateTime? hoje}) {
  final agora = hoje ?? DateTime.now();
  final limite = DateTime(
    agora.year,
    agora.month,
    agora.day + diasNoFuturoMaximoAplicacao,
  );
  if (data.year < anoMinimoAplicacao || data.isAfter(limite)) {
    throw DadoInvalidoException(
      'data da aplicação',
      '${data.day}/${data.month}/${data.year} não parece certa; use uma data '
          'de $anoMinimoAplicacao até ${limite.year}',
    );
  }
}

/// Calda acima de [taxaCaldaMaximaComum] é quase sempre um zero a mais. Os
/// [litros] ao todo menores que o produto, que faz parte da calda, são quase
/// sempre a calda por hectare no lugar do total: lança
/// [ValorForaDoComumException]. As [doses] trocam as da aplicação, pelo id do
/// insumo, para quem vai mudar as duas coisas juntas.
void conferirCalda(
  Aplicacao aplicacao,
  double? litros, {
  Map<int, double> doses = const {},
}) {
  if (litros == null) {
    return;
  }
  final area = aplicacao.areaTotalHa;
  final equipamentos = aplicacao.equipamentos;
  for (final taxa in [
    if (equipamentos.isEmpty) litros / area,
    for (final e in equipamentos) ?e.taxaLitrosPorHa,
  ]) {
    if (taxa > taxaCaldaMaximaComum) {
      throw ValorForaDoComumException(
        'calda',
        '${taxa.toStringAsFixed(0)} L/ha é muito; drone usa 10 a 20 e '
            'trator 200 a 600. Confira se não sobrou um zero',
      );
    }
  }
  var produto = 0.0;
  for (final item in aplicacao.insumos) {
    if (item.unidade == UnidadeDose.litrosPorHectare) {
      final dose =
          doses[item.insumo.id] ?? item.doseRealizada ?? item.dosePrevista;
      produto += dose * area;
    }
  }
  if (litros < produto - 1e-6) {
    throw ValorForaDoComumException(
      'total de calda',
      '${quantidadeBr(litros)} L é menos que os ${quantidadeBr(produto)} L '
          'de produto. O total é a água mais o produto',
    );
  }
}

/// Por que a [dose] (já em [unidade]) parece pequena demais, ou null se é uma
/// dose comum. Quase sempre é a medida errada: mL no lugar de L.
String? porQueADoseEPequena(double dose, UnidadeDose unidade) {
  if (dose <= 0 || dose >= doseMinimaComum) {
    return null;
  }
  final grande = unidade == UnidadeDose.litrosPorHectare ? 'litros' : 'quilos';
  return '${escreverDose(dose * 1000)} ${unidade.medidaPequena} por hectare é '
      'muito pouco; confira se não era em $grande';
}

/// Dose pedida menor que [doseMinimaComum]: lança [ValorForaDoComumException].
void conferirDosePrevista(AplicacaoInsumo item) {
  final motivo = porQueADoseEPequena(item.dosePrevista, item.unidade);
  if (motivo != null) {
    throw ValorForaDoComumException('dose de ${item.insumo.nome}', motivo);
  }
}

/// Dose aplicada mais de [doseVezesPrevistaMaximaComum] vezes a prevista é
/// quase sempre vírgula esquecida, e a pequena demais, a medida errada: lança
/// [ValorForaDoComumException]. Se a pedida já era pequena, não pergunta de
/// novo.
void conferirDoseRealizada(AplicacaoInsumo item, double? realizada) {
  if (realizada != null && item.dosePrevista >= doseMinimaComum) {
    final motivo = porQueADoseEPequena(realizada, item.unidade);
    if (motivo != null) {
      throw ValorForaDoComumException(
        'dose aplicada de ${item.insumo.nome}',
        motivo,
      );
    }
  }
  if (realizada != null &&
      realizada > item.dosePrevista * doseVezesPrevistaMaximaComum) {
    throw ValorForaDoComumException(
      'dose de ${item.insumo.nome}',
      'a aplicada (${escreverDose(realizada)} ${item.unidade.texto}) é mais de '
          '${doseVezesPrevistaMaximaComum.toInt()} vezes a prevista '
          '(${escreverDose(item.dosePrevista)}); confira a vírgula',
    );
  }
}
