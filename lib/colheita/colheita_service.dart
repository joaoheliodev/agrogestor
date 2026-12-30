import 'dart:math' show min;

import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/colheita/gastos_da_colheita.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/equipe/chave_pix.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logica/limites_de_bom_senso.dart';
import 'package:caderno_fazenda/logica/retrato.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// A colheita de um dia em um talhão, como a secretária lança.
class NovaColheita {
  /// Serviço que está sendo corrigido, ou `null` para lançar um novo.
  final int? servicoId;

  /// Ao corrigir, o [retratoDoLancamento] que a tela mostrou.
  final String? visto;
  final DateTime data;
  final int talhaoId;
  final int operacaoId;

  /// `true` quando os números são quilos da balança; `false`, alqueires.
  final bool emQuilos;

  /// Quanto cada pessoa colheu, na chave o id dela.
  final Map<int, double> porPessoa;

  /// Quem a tela mostrou como já pago, sem deixar mexer. Fica como está.
  final Set<int> jaPagas;
  final String? observacao;

  const NovaColheita({
    this.servicoId,
    this.visto,
    required this.data,
    required this.talhaoId,
    required this.operacaoId,
    required this.emQuilos,
    required this.porPessoa,
    this.jaPagas = const {},
    this.observacao,
  });
}

/// O que a tela de corrigir mostra de um lançamento: o dia, o talhão, o
/// serviço e o número de cada um. O preço e quem já recebeu ficam de fora,
/// porque mudam sem ninguém corrigir o lançamento.
String retratoDoLancamento(Servico servico) => retrato([
  formatarData(servico.data),
  ...servico.talhaoIds,
  servico.operacao.id,
  for (final p in [
    ...servico.pessoas,
  ]..sort((a, b) => a.pessoaId.compareTo(b.pessoaId)))
    '${p.pessoaId} ${p.pesoKg == null ? 'alqueires' : 'quilos'} '
        '${centesimos(p.pesoKg ?? p.quantidade ?? 0)}',
]);

/// Como o pagamento foi feito, preenchido na tela.
class ComoPagou {
  final FormaPagamentoColheita? forma;

  /// Chave Pix digitada agora. Nova ou diferente, vai para o cadastro da
  /// pessoa. Vazia, vale a que já está lá.
  final String? chavePix;
  final ChequeColheita? cheque;

  const ComoPagou({this.forma, this.chavePix, this.cheque});
}

/// Um dia de colheita de uma pessoa.
class DiaColhido {
  final DateTime data;
  final List<LinhaColheita> linhas;

  const DiaColhido(this.data, this.linhas);

  double get alqueires =>
      somar([for (final l in linhas) l.producao.quantidade ?? 0]);

  /// Quanto vale o dia, ou `null` enquanto falta o peso ou o valor do
  /// alqueire de algum talhão.
  double? get valor => linhas.any((l) => l.producao.valor == null)
      ? null
      : somar([for (final l in linhas) l.producao.valor!]);

  static List<DiaColhido> agrupar(Iterable<LinhaColheita> linhas) {
    final dias = <DateTime, List<LinhaColheita>>{};
    for (final l in linhas) {
      dias.putIfAbsent(l.data, () => []).add(l);
    }
    return [for (final d in dias.entries) DiaColhido(d.key, d.value)];
  }
}

/// O que uma pessoa tem para receber.
class ContaDaPessoa {
  final PessoaEquipe pessoa;

  /// Dias colhidos e ainda não pagos, do mais antigo para o mais novo.
  final List<DiaColhido> dias;

  /// Adiantamento que falta descontar.
  final double adiantamento;

  const ContaDaPessoa({
    required this.pessoa,
    required this.dias,
    required this.adiantamento,
  });

  /// A mesma conta, só com os dias em que [entra] responde sim.
  ContaDaPessoa soDos(bool Function(DateTime dia) entra) => ContaDaPessoa(
    pessoa: pessoa,
    dias: [
      for (final d in dias)
        if (entra(d.data)) d,
    ],
    adiantamento: adiantamento,
  );

  /// As [contas] só com os dias de [de] a [ate], sem quem não tem nenhum.
  static List<ContaDaPessoa> doPeriodo(
    Iterable<ContaDaPessoa> contas,
    DateTime de,
    DateTime ate,
  ) => [
    for (final c in contas)
      if (c.soDos((dia) => !dia.isBefore(de) && !dia.isAfter(ate))
          case final conta when conta.dias.isNotEmpty)
        conta,
  ];

  double get alqueires => somar([for (final d in dias) d.alqueires]);

  /// Quanto valem os dias que já têm o peso e o valor do alqueire.
  double get colheita => somar([for (final d in dias) d.valor ?? 0]);

  /// O primeiro dia em que falta o peso ou o valor do alqueire.
  DiaColhido? get diaSemValor => dias.where((d) => d.valor == null).firstOrNull;

  /// Quanto do adiantamento cabe descontar da [colheita].
  double get desconto => min(adiantamento, colheita);

  double get aPagar => faltaPagar(colheita, adiantamento);
}

/// O que a tela de acertar a turma mostra de uma pessoa: os dias, quanto vale
/// cada um, quanto vai descontar e a chave Pix.
String retratoDaConta(ContaDaPessoa conta) => retrato([
  for (final d in conta.dias)
    '${formatarData(d.data)} ${centesimos(d.alqueires)} '
        '${centesimos(d.valor ?? 0)}',
  centesimos(conta.desconto),
  conta.pessoa.chavePix,
]);

/// Quem vai receber no acerto da turma.
class PessoaDaTurma {
  final int pessoaId;

  /// O [retratoDaConta] que a tela mostrou.
  final String? visto;
  final ComoPagou como;

  const PessoaDaTurma({
    required this.pessoaId,
    required this.visto,
    required this.como,
  });
}

/// Um pagamento montado e conferido, pronto para gravar. No acerto, com os
/// dias que ele paga.
typedef _Pronto = ({
  PagamentoColheita pagamento,
  PessoaEquipe pessoa,
  List<DiaColhido> dias,
});

/// Um recibo para imprimir: o pagamento, quem recebeu e os dias pagos.
class ReciboColheita {
  final PagamentoColheita pagamento;
  final PessoaEquipe pessoa;
  final List<DiaColhido> dias;

  const ReciboColheita({
    required this.pagamento,
    required this.pessoa,
    required this.dias,
  });
}

/// A colheita de um talhão em um período.
class ColheitaDoTalhao {
  final Talhao talhao;
  final TotalColheita total;

  const ColheitaDoTalhao(this.talhao, this.total);
}

/// A colheita de um período, para a tela Colhido e para o extrato da fazenda.
class ResumoColheita {
  final DateTime de;
  final DateTime ate;
  final TotalColheita total;

  /// Do talhão que mais deu café para o que menos deu.
  final List<ColheitaDoTalhao> porTalhao;

  /// Parte do que falta acertar que as pessoas já receberam adiantado, e que
  /// já está nos gastos.
  final double adiantado;

  const ResumoColheita({
    required this.de,
    required this.ate,
    required this.total,
    required this.porTalhao,
    this.adiantado = 0,
  });

  /// Quanto ainda vai sair do banco para acertar com quem colheu.
  double get faltaPagar => somar([total.aPagar, -adiantado]);

  double get alqueires => total.alqueires;
  double get quilos => total.quilos;
  int get pessoas => total.pessoas;
  double get valor => total.valor;
}

/// Regras da colheita do café: lançar o que cada um colheu, guardar o peso e o
/// valor do alqueire de cada talhão, pagar por dias escolhidos e dar recibo.
class ColheitaService {
  final Repositorios _repos;

  /// Ligação com os gastos da fazenda. `null` quando essa parte não está
  /// ligada: o pagamento fica só na colheita.
  final GastosDaColheita? gastos;
  final DateTime Function() _agora;

  ColheitaService(this._repos, {this.gastos, DateTime Function()? agora})
    : _agora = agora ?? DateTime.now;

  ColheitaRepository get _colheita => _repos.colheita;

  DateTime get _hoje => hojeEmBrasilia(_agora());

  // ---------------------------------------------------------------- medidas

  /// Grava peso e valor do alqueire. Devolve quantas produções em aberto
  /// tiveram a conta refeita.
  Future<int> salvarMedidas(
    List<MedidaAlqueire> medidas, {
    bool confirmado = false,
  }) async {
    if (medidas.isEmpty) {
      throw DadoInvalidoException(
        'alqueire',
        'mude o peso ou o valor de pelo menos um talhão',
      );
    }
    final anotadas = await _colheita.listarMedidas();
    for (final m in medidas) {
      final talhao = await _repos.talhoes.exigirPorId(m.talhaoId, 'talhão');
      _conferirAno(m.valeDesde);
      final peso = m.pesoKg;
      if (peso != null && peso < 1) {
        // Um dia anotado em quilos poderia passar do máximo de alqueires, e
        // as telas da colheita não abririam mais.
        throw DadoInvalidoException(
          'peso do alqueire',
          'use pelo menos 1 quilo',
        );
      }
      if (confirmado) {
        continue;
      }
      _conferirSeValeMesmo(m, anotadas, talhao);
      if (peso != null &&
          (peso < pesoAlqueireMinimoComum || peso > pesoAlqueireMaximoComum)) {
        throw ValorForaDoComumException(
          'peso do alqueire',
          '${quantidadeBr(peso, 2)} kg no talhão ${talhao.nome} é fora do '
              'comum',
        );
      }
      final valor = m.valor;
      if (valor != null &&
          (valor < valorAlqueireMinimoComum ||
              valor > valorAlqueireMaximoComum)) {
        throw ValorForaDoComumException(
          'valor do alqueire',
          '${reais(valor)} no talhão ${talhao.nome} é fora do comum',
        );
      }
    }
    return _colheita.salvarMedidas(medidas);
  }

  /// Uma medida com data mais velha que outra do mesmo talhão só vale até o
  /// dia da outra: quem quis trocar o número precisa saber.
  static void _conferirSeValeMesmo(
    MedidaAlqueire nova,
    List<MedidaAlqueire> anotadas,
    Talhao talhao,
  ) {
    final depois = [
      for (final m in anotadas)
        if (m.talhaoId == nova.talhaoId && m.valeDesde.isAfter(nova.valeDesde))
          m,
    ]..sort((a, b) => a.valeDesde.compareTo(b.valeDesde));
    bool outroNumero(double? novo, double? deDepois) =>
        novo != null &&
        deDepois != null &&
        centesimos(novo) != centesimos(deDepois);
    final peso = depois
        .where((m) => outroNumero(nova.pesoKg, m.pesoKg))
        .firstOrNull;
    final valor = depois
        .where((m) => outroNumero(nova.valor, m.valor))
        .firstOrNull;
    final outra = peso ?? valor;
    if (outra != null) {
      final numero = identical(outra, peso)
          ? '${quantidadeBr(outra.pesoKg!, 2)} kg'
          : reais(outra.valor!);
      throw ValorForaDoComumException(
        'data',
        'de ${formatarData(outra.valeDesde)} em diante, o talhão '
            '${talhao.nome} continua com $numero; para trocar esse número, '
            'use a data ${formatarData(outra.valeDesde)}',
      );
    }
  }

  /// Recusa o ano digitado errado (`0226`, `2062`), mesmo com "Conferi".
  void _conferirAno(DateTime dia, [String campo = 'data']) {
    if (dia.year < anoMinimoAplicacao) {
      throw DadoInvalidoException(campo, 'confira o ano');
    }
    if (dia.isAfter(
      _hoje.add(const Duration(days: diasNoFuturoMaximoAplicacao)),
    )) {
      throw DadoInvalidoException(campo, 'está longe demais no futuro');
    }
  }

  // --------------------------------------------------------------- lançar

  /// Serviços contados em alqueires, em ordem de nome.
  Future<List<Operacao>> servicosDeColheita() async => [
    for (final o in await _repos.operacoes.listarTodos())
      if (o.colheita && o.ativo) o,
  ]..sort((a, b) => a.descricao.compareTo(b.descricao));

  /// Lança (ou corrige) a colheita de um dia em um talhão.
  ///
  /// Ao corrigir, quem já recebeu fica como estava; se a correção mexer em
  /// quem já recebeu, é recusada.
  Future<Servico> lancar(
    NovaColheita nova, {
    int? criadoPor,
    bool confirmado = false,
  }) async {
    if (nova.porPessoa.isEmpty) {
      throw DadoInvalidoException(
        'colheita',
        'preencha quanto pelo menos uma pessoa colheu',
      );
    }
    if (nova.data.isAfter(_hoje)) {
      throw DadoInvalidoException('dia', 'ainda não chegou');
    }
    _conferirAno(nova.data);
    final operacao = await _repos.operacoes.exigirPorId(
      nova.operacaoId,
      'serviço',
    );
    if (!operacao.colheita) {
      throw DadoInvalidoException(
        'serviço',
        '${operacao.descricao} não é contado em alqueires',
      );
    }
    final talhao = await _repos.talhoes.exigirPorId(nova.talhaoId, 'talhão');
    final nomes = {
      for (final p in await _repos.pessoas.listar())
        if (p.id != null) p.id!: p.nome,
    };
    final antigo = nova.servicoId == null
        ? null
        : await _exigirLancamento(nova.servicoId!);
    final visto = nova.visto;
    if (antigo != null &&
        visto != null &&
        visto != retratoDoLancamento(antigo)) {
      throw DadoInvalidoException(
        'colheita',
        'este lançamento mudou depois que você abriu a tela e nada foi salvo; '
            'confira os números e corrija de novo',
      );
    }
    final pagos = {
      for (final p in antigo?.pessoas ?? const <ProducaoPessoa>[])
        if (p.pago) p.pessoaId: p,
    };

    // Um lançamento é todo em alqueires ou todo em quilos.
    if (pagos.values.any((p) => (p.pesoKg != null) != nova.emQuilos)) {
      throw DadoInvalidoException(
        'colheita',
        'alguém já recebeu por este dia; continue na mesma medida '
            '(${nova.emQuilos ? 'alqueires' : 'quilos'})',
      );
    }

    final pessoas = <ProducaoPessoa>[];
    for (final MapEntry(key: id, value: digitado) in nova.porPessoa.entries) {
      final nome = nomes[id];
      if (nome == null) {
        throw DadoInvalidoException('pessoa', 'uma delas não está na equipe');
      }
      if (digitado > quantidadeProducaoMaxima) {
        throw DadoInvalidoException(
          'colheita',
          'o número de $nome é grande demais; confira a vírgula',
        );
      }
      final quanto = somar([digitado]);
      final pago = pagos.remove(id);
      if (pago != null) {
        final antes = nova.emQuilos ? pago.pesoKg : pago.quantidade;
        if (antes == null || centesimos(antes) != centesimos(quanto)) {
          throw DadoInvalidoException(
            'colheita',
            '$nome já recebeu por este dia; desfaça o acerto antes de mudar',
          );
        }
        continue;
      }
      pessoas.add(
        ProducaoPessoa(
          pessoaId: id,
          quantidade: nova.emQuilos ? null : quanto,
          pesoKg: nova.emQuilos ? quanto : null,
        ),
      );
    }
    pagos.removeWhere((id, _) => nova.jaPagas.contains(id));
    if (pagos.isNotEmpty) {
      throw DadoInvalidoException(
        'colheita',
        '${nomes[pagos.keys.first]} já recebeu por este dia; desfaça o acerto '
            'antes de tirar',
      );
    }
    if (!confirmado) {
      await conferirBomSenso(
        data: nova.data,
        talhao: talhao,
        pessoas: pessoas,
        nomes: nomes,
        exceto: nova.servicoId,
      );
    }
    return _repos.servicos.salvar(
      Servico(
        id: antigo?.id,
        operacao: operacao,
        data: nova.data,
        talhaoIds: [nova.talhaoId],
        pessoas: pessoas,
        unidadeProducao: unidadeColheita,
        observacao: nova.observacao ?? antigo?.observacao,
        lancamentoCampoId: antigo?.lancamentoCampoId,
        aplicacaoId: antigo?.aplicacaoId,
        criadoPor: antigo?.criadoPor ?? criadoPor,
      ),
    );
  }

  /// Confere o que é possível, mas quase sempre é engano: dia muito antigo,
  /// quantidade grande demais, sozinha ou perto do resto da turma, alqueires
  /// escritos como quilos, e gente que já tem colheita naquele talhão e dia.
  /// Vale para o painel e para o que chega do celular.
  ///
  /// [exceto] é o lançamento que está sendo corrigido.
  Future<void> conferirBomSenso({
    required DateTime data,
    required Talhao talhao,
    required List<ProducaoPessoa> pessoas,
    required Map<int, String> nomes,
    int? exceto,
  }) async {
    if (_fazMuitoTempo(data)) {
      throw ValorForaDoComumException('dia', _muitoVelho(data));
    }
    await _conferirQuantidades(pessoas, talhao.id!, data, nomes);
    _conferirTurma(pessoas, nomes);
    final repetidas = await _colheita.jaColheram(
      data: data,
      talhaoId: talhao.id!,
      pessoaIds: [
        for (final p in pessoas)
          if (p.temProducao) p.pessoaId,
      ],
      exceto: exceto,
    );
    if (repetidas.isNotEmpty) {
      final quem = [for (final id in repetidas) nomes[id]!]..sort();
      throw ValorForaDoComumException(
        'colheita',
        '${nomesJuntos(quem)} já ${quem.length == 1 ? 'tem' : 'têm'} colheita '
            'no talhão ${talhao.nome} em ${formatarData(data)}; confirme '
            'só se for outra pesagem',
      );
    }
  }

  Future<void> _conferirQuantidades(
    List<ProducaoPessoa> pessoas,
    int talhaoId,
    DateTime data,
    Map<int, String> nomes,
  ) async {
    final peso = pessoas.any((p) => p.pesoKg != null)
        ? MedidaDoDia.em(await _colheita.listarMedidas(), talhaoId, data).pesoKg
        : null;
    for (final p in pessoas) {
      final kg = p.pesoKg;
      final alqueires = kg == null
          ? p.quantidade
          : kg / (peso ?? pesoAlqueireMaximoComum);
      if (alqueires != null && alqueires > alqueiresPorDiaMaximoComum) {
        final quanto = kg == null
            ? '${quantidadeBr(p.quantidade!, 2)} alqueires'
            : '${quantidadeBr(kg, 2)} kg';
        throw ValorForaDoComumException(
          'colheita',
          '$quanto num dia só para ${nomes[p.pessoaId] ?? 'uma pessoa'} é '
              'fora do comum',
        );
      }
    }
    // Num dia de colheita quase todo mundo passa de 1 alqueire. Se nem isso
    // deu, os alqueires foram escritos como quilos, e a turma receberia uma
    // parte pequena do que colheu.
    final quilos = [for (final p in pessoas) ?p.pesoKg]..sort();
    if (quilos.isNotEmpty &&
        _doMeio(quilos) < (peso ?? pesoAlqueireMinimoComum)) {
      throw ValorForaDoComumException(
        'colheita',
        'os números estão em quilos, mas parecem alqueires; confira a medida',
      );
    }
  }

  /// O número do meio de uma lista [emOrdem]: metade está abaixo dele.
  static double _doMeio(List<double> emOrdem) {
    final metade = emOrdem.length ~/ 2;
    return emOrdem.length.isOdd
        ? emOrdem[metade]
        : (emOrdem[metade - 1] + emOrdem[metade]) / 2;
  }

  /// Vírgula esquecida (1185 em vez de 118,5) aparece perto dos outros: quem
  /// passa de três vezes o meio da turma. Com menos de quatro pessoas não dá
  /// para saber: quem foi embora cedo já muda a conta.
  static void _conferirTurma(
    List<ProducaoPessoa> pessoas,
    Map<int, String> nomes,
  ) {
    final emQuilos = pessoas.any((p) => p.pesoKg != null);
    final quantos = [
      for (final p in pessoas)
        if (p.pesoKg ?? p.quantidade case final quanto?) (p.pessoaId, quanto),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    if (quantos.length < 4) {
      return;
    }
    final meio = _doMeio([for (final (_, quanto) in quantos) quanto]);
    String escrito(double q) =>
        '${quantidadeBr(q, 2)} ${emQuilos ? 'kg' : 'alqueires'}';
    final longe = [
      for (final (id, quanto) in quantos)
        if (quanto > 3 * meio)
          '${nomes[id] ?? 'uma pessoa'} com ${escrito(quanto)}',
    ];
    if (longe.isNotEmpty) {
      throw ValorForaDoComumException(
        'colheita',
        '${nomesJuntos(longe)}, mais do que o triplo do resto da turma '
            '(perto de ${escrito(meio)} cada um)',
      );
    }
  }

  Future<Servico> _exigirLancamento(int id) async {
    final servico = await _repos.servicos.buscarPorId(id);
    if (servico == null || !servico.colheita) {
      throw DadoInvalidoException(
        'colheita',
        'esse lançamento não existe mais',
      );
    }
    if (servico.daBalanca) {
      throw DadoInvalidoException(
        'colheita',
        'este lançamento veio da balança; corrija ou desfaça na parte Balança',
      );
    }
    return servico;
  }

  /// Apaga um lançamento em que ninguém recebeu ainda. Devolve o que saiu.
  Future<Servico> excluir(int servicoId) async {
    final servico = await _exigirLancamento(servicoId);
    await _repos.servicos.remover(servicoId);
    return servico;
  }

  // --------------------------------------------------------------- consulta

  /// Alqueires, quilos, pessoas e valor da colheita de [de] até [ate], no
  /// total e por talhão.
  Future<ResumoColheita> resumo({
    required DateTime de,
    required DateTime ate,
  }) async {
    final filtro = FiltroColheita(de: de, ate: ate);
    final total = await _colheita.total(filtro);
    final porTalhao = await _colheita.porTalhao(filtro);
    final porPessoa = await _colheita.porPessoa(filtro);
    final saldos = await _colheita.saldosDeAdiantamento();
    final talhoes = {
      for (final t in await _repos.talhoes.listarTodos()) t.id!: t,
    };
    return ResumoColheita(
      de: de,
      ate: ate,
      total: total,
      adiantado: somar([
        for (final MapEntry(key: id, value: soma) in porPessoa.entries)
          min(soma.aPagar, saldos[id] ?? 0),
      ]),
      porTalhao: [
        for (final MapEntry(key: id, value: soma) in porTalhao.entries)
          ColheitaDoTalhao(talhoes[id]!, soma),
      ]..sort((a, b) => b.total.alqueires.compareTo(a.total.alqueires)),
    );
  }

  // ----------------------------------------------------------------- acerto

  /// O que a pessoa tem para receber, dia por dia.
  Future<ContaDaPessoa> conta(int pessoaId) async {
    final pessoa = await _exigirPessoa(pessoaId);
    final linhas = await _colheita.linhas(
      FiltroColheita(pessoaId: pessoaId, soEmAberto: true),
    );
    final saldos = await _colheita.saldosDeAdiantamento();
    return ContaDaPessoa(
      pessoa: pessoa,
      dias: DiaColhido.agrupar(linhas),
      adiantamento: saldos[pessoaId] ?? 0,
    );
  }

  /// A conta de cada pessoa que tem dia colhido e não pago.
  Future<List<ContaDaPessoa>> contasEmAberto() async {
    final porPessoa = <int, List<LinhaColheita>>{};
    for (final l in await _colheita.linhas(
      const FiltroColheita(soEmAberto: true),
    )) {
      porPessoa.putIfAbsent(l.producao.pessoaId, () => []).add(l);
    }
    final saldos = await _colheita.saldosDeAdiantamento();
    return [
      for (final p in await _repos.pessoas.listar())
        if (porPessoa[p.id] case final linhas?)
          ContaDaPessoa(
            pessoa: p,
            dias: DiaColhido.agrupar(linhas),
            adiantamento: saldos[p.id] ?? 0,
          ),
    ];
  }

  Future<PessoaEquipe> _exigirPessoa(int id) async {
    final pessoa = await _repos.pessoas.buscarPorId(id);
    if (pessoa == null) {
      throw DadoInvalidoException('pessoa', 'escolha quem vai receber');
    }
    return pessoa;
  }

  /// Fecha o acerto dos [dias] escolhidos: grava o pagamento, marca os dias
  /// como pagos e lança o valor nos gastos.
  ///
  /// [totalVisto] é o valor da colheita que estava na tela. Se mudou desde
  /// então, nada é gravado.
  Future<PagamentoColheita> fecharAcerto({
    required int pessoaId,
    required Set<DateTime> dias,
    required DateTime data,
    required ComoPagou como,
    required String por,
    double desconto = 0,
    double? totalVisto,
    bool confirmado = false,
  }) async {
    if (dias.isEmpty) {
      throw DadoInvalidoException('dias', 'marque pelo menos um');
    }
    final escolhida = (await conta(pessoaId)).soDos(dias.contains);
    if (escolhida.dias.length != dias.length) {
      throw somaMudou();
    }
    final acerto = _montarAcerto(
      escolhida,
      desconto: desconto,
      data: data,
      como: como,
      por: por,
    );
    if (totalVisto != null &&
        centesimos(totalVisto) != centesimos(escolhida.colheita)) {
      throw somaMudou();
    }
    final fechados = await _fechar([acerto], por: por, confirmado: confirmado);
    return fechados.single;
  }

  /// Fecha de uma vez o acerto de cada pessoa da [turma], de todos os dias de
  /// [de] a [ate] que ela ainda não recebeu, já sem o adiantamento. Cada uma
  /// fica com o seu pagamento. Fecham todos, ou nenhum.
  Future<List<PagamentoColheita>> fecharTurma(
    List<PessoaDaTurma> turma, {
    required DateTime de,
    required DateTime ate,
    required DateTime data,
    required String por,
    bool confirmado = false,
  }) async {
    if (turma.isEmpty) {
      throw DadoInvalidoException('turma', 'marque pelo menos uma pessoa');
    }
    final contas = {
      for (final c in ContaDaPessoa.doPeriodo(await contasEmAberto(), de, ate))
        c.pessoa.id: c,
    };
    final mudaram = {
      for (final p in turma)
        if (contas[p.pessoaId] == null ||
            retratoDaConta(contas[p.pessoaId]!) != p.visto)
          p.pessoaId,
    };
    if (mudaram.isNotEmpty) {
      final nomes = [
        for (final p in await _repos.pessoas.listar())
          if (mudaram.contains(p.id)) p.nome,
      ];
      throw DadoInvalidoException(
        'acerto',
        'a conta de ${nomesJuntos(nomes)} mudou enquanto você conferia e nada '
            'foi salvo; confira e feche de novo',
      );
    }
    return _fechar(
      [
        for (final p in turma)
          _montarAcerto(
            contas[p.pessoaId]!,
            desconto: contas[p.pessoaId]!.desconto,
            data: data,
            como: p.como,
            por: por,
          ),
      ],
      por: por,
      confirmado: confirmado,
    );
  }

  /// O acerto dos dias da [conta], ou o recado do que falta, com o nome.
  _Pronto _montarAcerto(
    ContaDaPessoa conta, {
    required double desconto,
    required DateTime data,
    required ComoPagou como,
    required String por,
  }) {
    final pessoa = conta.pessoa;
    try {
      if (conta.diaSemValor case final dia?) {
        throw DadoInvalidoException(
          'dia ${formatarData(dia.data)}',
          'falta o peso ou o valor do alqueire do talhão; preencha em Peso e '
              'valor',
        );
      }
      if (centesimos(desconto) > centesimos(conta.adiantamento)) {
        throw saldoMenor();
      }
      return (
        pagamento: PagamentoColheita.acerto(
          pessoaId: pessoa.id!,
          data: data,
          alqueires: conta.alqueires,
          valorColheita: conta.colheita,
          desconto: desconto,
          forma: como.forma,
          chavePix: _chaveDoPix(como, pessoa),
          cheque: como.cheque,
          criadoPor: por,
          criadoEm: _agora(),
        ),
        pessoa: pessoa,
        dias: conta.dias,
      );
    } on DadoInvalidoException catch (e) {
      throw DadoInvalidoException('${e.campo} de ${pessoa.nome}', e.motivo);
    }
  }

  Future<List<PagamentoColheita>> _fechar(
    List<_Pronto> acertos, {
    required String por,
    required bool confirmado,
  }) async {
    var ultimo = acertos.first.dias.last.data;
    for (final a in acertos) {
      _conferirDatas(a.pagamento);
      final dia = a.dias.last.data;
      ultimo = dia.isAfter(ultimo) ? dia : ultimo;
    }
    final data = acertos.first.pagamento.data;
    await _pagar(
      acertos,
      avisos: [
        if (data.isBefore(ultimo))
          'O dia do pagamento (${formatarData(data)}) é antes do último dia '
              'colhido neste acerto (${formatarData(ultimo)})',
      ],
      por: por,
      confirmado: confirmado,
      gravar: () => _colheita.gravarAcertos([
        for (final a in acertos)
          (acerto: a.pagamento, dias: {for (final d in a.dias) d.data}),
      ]),
    );
    return [for (final a in acertos) a.pagamento];
  }

  /// Registra dinheiro entregue antes do acerto.
  Future<PagamentoColheita> adiantar({
    required int pessoaId,
    required DateTime data,
    required double valor,
    required ComoPagou como,
    required String por,
    bool confirmado = false,
  }) async {
    final pessoa = await _exigirPessoa(pessoaId);
    final forma = como.forma;
    if (forma == null) {
      throw DadoInvalidoException(
        'forma de pagamento',
        'escolha Pix, cheque, dinheiro ou transferência',
      );
    }
    // Primeiro o que não pode; depois o que só é fora do comum.
    final adiantamento = PagamentoColheita.adiantamento(
      pessoaId: pessoaId,
      data: data,
      valor: valor,
      forma: forma,
      chavePix: _chaveDoPix(como, pessoa),
      cheque: como.cheque,
      criadoPor: por,
      criadoEm: _agora(),
    );
    _conferirDatas(adiantamento);
    await _pagar(
      [(pagamento: adiantamento, pessoa: pessoa, dias: const [])],
      avisos: [
        if (valor > adiantamentoMaximoComum)
          'O adiantamento de ${reais(valor)} é fora do comum',
        if (await _jaAdiantou(adiantamento))
          '${pessoa.nome} já tem um adiantamento de ${reais(valor)} em '
              '${formatarData(data)}; confirme só se for outro',
      ],
      por: por,
      confirmado: confirmado,
      gravar: () => _colheita.gravarAdiantamento(adiantamento),
    );
    return adiantamento;
  }

  Future<bool> _jaAdiantou(PagamentoColheita novo) async {
    final ultimos = await _colheita.pagamentos(
      pessoaId: novo.pessoaId,
      limite: 20,
    );
    return ultimos.any(
      (p) =>
          !p.desfeito &&
          !p.acerto &&
          p.data == novo.data &&
          centesimos(p.valor) == centesimos(novo.valor),
    );
  }

  /// O dia do pagamento e, quando é cheque, o "bom para" combinado.
  void _conferirDatas(PagamentoColheita p) {
    if (p.data.isAfter(_hoje)) {
      throw DadoInvalidoException('dia do pagamento', 'ainda não chegou');
    }
    _conferirAno(p.data);
    if (p.cheque?.bomPara case final dia?) {
      _conferirAno(dia, 'bom para do cheque');
    }
  }

  bool _fazMuitoTempo(DateTime dia) => dia.isBefore(
    _hoje.subtract(const Duration(days: diasAtrasColheitaComum)),
  );

  static String _muitoVelho(DateTime dia) =>
      '${formatarData(dia)} já faz muito tempo; confira o ano';

  static String? _chaveDoPix(ComoPagou como, PessoaEquipe pessoa) =>
      como.forma == FormaPagamentoColheita.pix
      ? chavePixValida(como.chavePix) ?? pessoa.chavePix
      : null;

  /// Pergunta se está certo o que parece engano, grava os pagamentos com
  /// [gravar] e lança nos gastos. Entram todos, ou nenhum.
  Future<void> _pagar(
    List<_Pronto> prontos, {
    required List<String> avisos,
    required String por,
    required bool confirmado,
    required Future<void> Function() gravar,
  }) async {
    if (!confirmado) {
      final data = prontos.first.pagamento.data;
      _perguntar({
        if (_fazMuitoTempo(data)) 'No dia do pagamento, ${_muitoVelho(data)}',
        ...avisos,
        ...?await gastos?.conferir(_paraOsGastos(prontos)),
      });
    }
    for (final p in prontos) {
      await _guardarChave(p.pagamento.chavePix, p.pessoa, por);
    }
    await gravar();
    await _lancarNosGastos(prontos, por: por, confirmado: confirmado);
    for (final p in prontos) {
      _auditar(p.pagamento, p.pessoa, 'CADASTRO', por);
    }
  }

  /// Todos os [avisos] em uma pergunta só, porque "Conferi" vale para todos.
  static void _perguntar(Set<String> avisos) {
    if (avisos.isEmpty) {
      return;
    }
    const cabem = 3;
    final outros = avisos.length - cabem;
    throw ValorForaDoComumException(
      'confira',
      [
        ...avisos.take(cabem).map(comPonto),
        if (outros > 0)
          'E mais $outros ${plural(outros, 'aviso', 'avisos')} como '
              '${plural(outros, 'esse', 'esses')}.',
      ].join(' '),
    );
  }

  /// Uma chave nova digitada no pagamento passa a ser a do cadastro.
  Future<void> _guardarChave(
    String? chave,
    PessoaEquipe pessoa,
    String por,
  ) async {
    if (chave == null || chave == pessoa.chavePix) {
      return;
    }
    pessoa.chavePix = chave;
    await _repos.pessoas.salvar(pessoa);
    _repos.auditoria.registrar(
      tabela: 'pessoa_equipe',
      chaveRegistro: '${pessoa.id}',
      acao: 'ALTERACAO',
      resumo: 'Chave Pix de ${pessoa.nome} trocada',
      origem: por,
    );
  }

  /// Lança os pagamentos nos gastos. Se não der, tira o que acabou de gravar:
  /// ou ficam nos dois lugares, ou em nenhum.
  Future<void> _lancarNosGastos(
    List<_Pronto> prontos, {
    required String por,
    required bool confirmado,
  }) async {
    final novos = _paraOsGastos(prontos);
    if (novos.isEmpty) {
      return;
    }
    try {
      await gastos?.lancar(novos, por: por, confirmado: confirmado);
    } catch (_) {
      final ids = [for (final p in prontos) p.pagamento.id!];
      try {
        await _colheita.cancelarGravacao(ids);
      } catch (erro, pilha) {
        // Ficam pagos na colheita e fora dos gastos: a tela Recibos mostra o
        // aviso e deixa lançar de novo.
        RegistroErros.registrar(
          'tirar os pagamentos da colheita $ids que não entraram nos gastos',
          erro,
          pilha,
        );
      }
      rethrow;
    }
  }

  /// O que o adiantamento cobriu inteiro não tirou dinheiro da fazenda.
  static List<GastoDaColheita> _paraOsGastos(List<_Pronto> prontos) => [
    for (final p in prontos)
      if (p.pagamento.valor > 0)
        (
          pagamento: p.pagamento,
          descricao: _descricao(p),
          quemRecebeu: p.pessoa.nome,
        ),
  ];

  static String _descricao(_Pronto pronto) {
    final (:pagamento, :pessoa, :dias) = pronto;
    if (!pagamento.acerto) {
      return 'Adiantamento da colheita: ${pessoa.nome}';
    }
    final alqueires = pagamento.alqueires!;
    final periodo = dias.length == 1
        ? formatarData(dias.single.data)
        : '${dias.length} dias, de ${formatarData(dias.first.data)} a '
              '${formatarData(dias.last.data)}';
    return 'Colheita: ${pessoa.nome}, ${quantidadeBr(alqueires, 2)} '
        '${alqueires == 1 ? 'alqueire' : 'alqueires'} ($periodo)';
  }

  void _auditar(
    PagamentoColheita p,
    PessoaEquipe pessoa,
    String acao,
    String por,
  ) {
    final forma = p.forma == null ? '' : ' (${p.forma!.texto})';
    _repos.auditoria.registrar(
      tabela: 'pagamento_colheita',
      chaveRegistro: '${p.id}',
      acao: acao,
      resumo:
          '${acao == 'EXCLUSAO' ? 'Desfeito: ' : ''}'
          '${p.acerto ? 'Acerto da colheita' : 'Adiantamento da colheita'} '
          '${pessoa.nome}, ${reais(p.valor)}$forma',
      origem: por,
    );
  }

  // ---------------------------------------------------------------- recibos

  /// Desfaz pagamentos errados, todos ou nenhum: saem dos gastos e os dias
  /// voltam a ficar em aberto. Devolve os que desfez, sem os que já estavam
  /// desfeitos.
  Future<List<PagamentoColheita>> desfazer(
    Iterable<int> ids, {
    required String por,
  }) async {
    final pagamentos = [for (final id in ids) await _exigirPagamento(id)];
    final valendo = [
      for (final p in pagamentos)
        if (!p.desfeito) p,
    ];
    if (valendo.isEmpty) {
      throw DadoInvalidoException(
        'recibo',
        ids.length == 1
            ? 'o número ${ids.single} já foi desfeito'
            : 'todos já foram desfeitos',
      );
    }
    // Antes de mexer nos gastos: depois, a recusa deixaria só eles desfeitos.
    final saldos = await _colheita.saldosDeAdiantamento();
    for (final p in valendo.where((p) => !p.acerto)) {
      final sobra = centesimos(saldos[p.pessoaId] ?? 0) - centesimos(p.valor);
      if (sobra < 0) {
        throw adiantamentoDescontado();
      }
      saldos[p.pessoaId] = sobra / 100;
    }
    final quais = [for (final p in valendo) p.id!];
    final agora = _agora();
    await gastos?.cancelar(quais, por: por);
    await _colheita.desfazer(quais, por: por, quando: agora);
    for (final p in valendo) {
      _auditar(p, await _exigirPessoa(p.pessoaId), 'EXCLUSAO', por);
    }
    return [for (final p in valendo) p.desfeitoPorAlguem(por, agora)];
  }

  /// Lança de novo nos gastos um pagamento que ficou fora deles.
  Future<void> relancarNosGastos(
    int id, {
    required String por,
    bool confirmado = false,
  }) async {
    final ligados = gastos;
    final pagamento = await _exigirPagamento(id);
    if (ligados == null || pagamento.desfeito || pagamento.valor == 0) {
      return;
    }
    if ((await ligados.lancados()).contains(id)) {
      return;
    }
    await ligados.lancar(
      _paraOsGastos([
        (
          pagamento: pagamento,
          pessoa: await _exigirPessoa(pagamento.pessoaId),
          dias: DiaColhido.agrupar(await _colheita.linhasDoPagamento(id)),
        ),
      ]),
      por: por,
      confirmado: confirmado,
    );
  }

  /// Entre os [pagamentos], os que deviam estar nos gastos e não estão.
  Future<Set<int>> foraDosGastos(Iterable<PagamentoColheita> pagamentos) async {
    final ligados = gastos;
    final devidos = {
      for (final p in pagamentos)
        if (!p.desfeito && p.valor > 0) p.id!,
    };
    if (ligados == null || devidos.isEmpty) {
      return const {};
    }
    return devidos.difference(await ligados.lancados());
  }

  Future<PagamentoColheita> _exigirPagamento(int id) async {
    final pagamento = await _colheita.buscarPagamento(id);
    if (pagamento == null) {
      throw DadoInvalidoException('recibo', 'o número $id não existe');
    }
    return pagamento;
  }

  /// Os recibos dos pagamentos [ids], na mesma ordem. O que não existe fica de
  /// fora.
  Future<List<ReciboColheita>> recibos(Iterable<int> ids) async => [
    for (final id in ids)
      if (await _colheita.buscarPagamento(id) case final pagamento?)
        ReciboColheita(
          pagamento: pagamento,
          pessoa: await _exigirPessoa(pagamento.pessoaId),
          dias: DiaColhido.agrupar(await _colheita.linhasDoPagamento(id)),
        ),
  ];
}
