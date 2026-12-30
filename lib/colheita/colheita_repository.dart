import 'dart:io';

import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/exceptions/registro_nao_encontrado_exception.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// Recorte da colheita. Campo nulo = sem limite.
class FiltroColheita {
  final DateTime? de;
  final DateTime? ate;
  final int? talhaoId;
  final int? pessoaId;

  /// Só o que ainda falta pagar: fora o que já foi pago e o que é de quem
  /// recebe só CLT.
  final bool soEmAberto;

  const FiltroColheita({
    this.de,
    this.ate,
    this.talhaoId,
    this.pessoaId,
    this.soEmAberto = false,
  });
}

/// Soma de um pedaço da colheita.
class TotalColheita {
  /// Quantas pessoas colheram e em quantos dias.
  final int pessoas;
  final int dias;
  final double alqueires;

  /// Quilos da balança; no que foi contado em alqueires, os alqueires vezes o
  /// peso do alqueire do talhão.
  final double quilos;

  /// Quanto vale o que já tem valor de alqueire.
  final double valor;

  /// Parte do [valor] que já foi paga em acertos.
  final double pago;

  /// Produções de talhão sem o peso do alqueire: as em quilos ficam fora dos
  /// [alqueires] e as contadas em alqueires, fora dos [quilos].
  final int semPeso;

  /// Produções sem valor, por faltar o valor do alqueire (ou o peso, no que
  /// veio em quilos). Não podem ser pagas ainda. O que é só CLT não entra.
  final int semValor;

  const TotalColheita({
    this.pessoas = 0,
    this.dias = 0,
    this.alqueires = 0,
    this.quilos = 0,
    this.valor = 0,
    this.pago = 0,
    this.semPeso = 0,
    this.semValor = 0,
  });

  double get aPagar => (centesimos(valor) - centesimos(pago)) / 100;

  bool get vazio => pessoas == 0;
}

/// Um lançamento da colheita na lista: um serviço, com o total de todas as
/// pessoas dele.
class LancamentoColhido {
  final int servicoId;
  final DateTime data;
  final int talhaoId;
  final int operacaoId;
  final TotalColheita total;

  /// Quantas pessoas deste lançamento já receberam por ele.
  final int pagas;

  /// Lançamento do celular que deu origem a este, quando houve.
  final int? lancamentoCampoId;

  /// Arquivo da balança de onde este veio, quando foi o caso.
  final int? importacaoBalancaId;

  const LancamentoColhido({
    required this.servicoId,
    required this.data,
    required this.talhaoId,
    required this.operacaoId,
    required this.total,
    required this.pagas,
    this.lancamentoCampoId,
    this.importacaoBalancaId,
  });
}

/// O que uma pessoa colheu em um serviço.
class LinhaColheita {
  final int servicoId;
  final DateTime data;
  final int talhaoId;
  final ProducaoPessoa producao;

  /// Veio do arquivo da balança, e não anotada à mão ou no celular.
  final bool daBalanca;

  const LinhaColheita({
    required this.servicoId,
    required this.data,
    required this.talhaoId,
    required this.producao,
    this.daBalanca = false,
  });
}

/// Um acerto para gravar e os dias que ele paga.
typedef AcertoDeDias = ({PagamentoColheita acerto, Set<DateTime> dias});

/// Onde ficam o peso e o valor dos alqueires e os pagamentos da colheita.
///
/// O que cada pessoa colheu mora nos serviços aprovados
/// (`lib/servicos/servico.dart`); aqui ficam as somas deles.
abstract interface class ColheitaRepository {
  /// Todas as medidas, da mais nova para a mais antiga.
  Future<List<MedidaAlqueire>> listarMedidas();

  /// Grava as [medidas] e refaz a conta do que ainda não foi pago nesses
  /// talhões. Uma medida do mesmo talhão no mesmo dia é trocada (só o que veio
  /// preenchido). Devolve quantas produções mudaram.
  Future<int> salvarMedidas(List<MedidaAlqueire> medidas);

  /// Tira a medida [id] e refaz a conta do que ainda não foi pago. Recusa se
  /// deixar sem peso uma colheita que veio em quilos.
  Future<int> removerMedida(int id);

  /// Troca se o que a [pessoaId] já colheu, e ainda não foi pago, é só CLT ou
  /// vale pelo alqueire. Devolve quantas produções mudaram.
  Future<int> trocarSoClt(int pessoaId, {required bool soClt});

  Future<TotalColheita> total(FiltroColheita filtro);

  /// Total de cada talhão, na chave o id dele.
  Future<Map<int, TotalColheita>> porTalhao(FiltroColheita filtro);

  /// Total de cada pessoa, na chave o id dela.
  Future<Map<int, TotalColheita>> porPessoa(FiltroColheita filtro);

  /// Os lançamentos, do mais novo para o mais antigo.
  Future<List<LancamentoColhido>> lancamentos(
    FiltroColheita filtro, {
    required int limite,
    int pular = 0,
  });

  Future<int> contarLancamentos(FiltroColheita filtro);

  /// Anos com colheita, do mais novo para o mais antigo.
  Future<List<int>> anos();

  /// O que cada pessoa colheu, do dia mais antigo para o mais novo.
  Future<List<LinhaColheita>> linhas(FiltroColheita filtro);

  /// O que foi pago no pagamento [pagamentoId], por dia.
  Future<List<LinhaColheita>> linhasDoPagamento(int pagamentoId);

  /// Quem, entre [pessoaIds], já tem colheita no talhão e no dia, sem contar o
  /// serviço [exceto].
  Future<Set<int>> jaColheram({
    required DateTime data,
    required int talhaoId,
    required Iterable<int> pessoaIds,
    int? exceto,
  });

  /// Adiantamento ainda não descontado de cada pessoa (só quem tem).
  Future<Map<int, double>> saldosDeAdiantamento();

  /// Grava os [acertos] e marca como pago o que cada pessoa colheu nos dias
  /// do seu. Entram todos, ou nenhum.
  ///
  /// Refaz as somas na hora de gravar: se uma não bater com a do acerto
  /// (entrou ou saiu colheita enquanto a tela estava aberta), nada é gravado.
  Future<void> gravarAcertos(List<AcertoDeDias> acertos);

  Future<void> gravarAdiantamento(PagamentoColheita adiantamento);

  /// Apaga pagamentos recém-gravados que não puderam ser concluídos.
  Future<void> cancelarGravacao(Iterable<int> pagamentoIds);

  /// Desfaz os pagamentos, todos ou nenhum: eles continuam na lista, os dias
  /// voltam a ficar em aberto e o adiantamento descontado volta para o saldo
  /// da pessoa.
  Future<void> desfazer(
    Iterable<int> pagamentoIds, {
    required String por,
    required DateTime quando,
  });

  Future<PagamentoColheita?> buscarPagamento(int id);

  /// Pagamentos do mais novo para o mais antigo, desfeitos inclusive.
  Future<List<PagamentoColheita>> pagamentos({
    int? pessoaId,
    required int limite,
    int pular = 0,
  });

  Future<int> contarPagamentos({int? pessoaId});
}

/// A soma mudou entre a tela e a gravação do acerto.
DadoInvalidoException somaMudou() => DadoInvalidoException(
  'acerto',
  'a colheita desses dias mudou enquanto você conferia; confira o valor e '
      'feche de novo',
);

/// O adiantamento a descontar é maior que o que a pessoa deve.
DadoInvalidoException saldoMenor() => DadoInvalidoException(
  'desconto do adiantamento',
  'é maior que o adiantamento que falta descontar',
);

/// Tirar a medida deixaria colheita em quilos sem conta.
DadoInvalidoException pesoEmUso() => DadoInvalidoException(
  'peso do alqueire',
  'há colheita em quilos que depende deste peso; corrija o número em vez de '
      'tirar',
);

/// O adiantamento já foi descontado em um acerto.
DadoInvalidoException adiantamentoDescontado() => DadoInvalidoException(
  'adiantamento',
  'já foi descontado em um acerto; desfaça o acerto antes',
);

/// Repositório em memória da colheita, para a demonstração e os testes.
class ColheitaRepositoryMemoria implements ColheitaRepository {
  final ServicoRepositoryMemoria _servicos;
  final _medidas = <int, MedidaAlqueire>{};
  final _pagamentos = <int, PagamentoColheita>{};
  int _proximaMedida = 1;
  int _proximoPagamento = 1;
  bool bancoIndisponivel = false;

  ColheitaRepositoryMemoria(this._servicos) {
    _servicos.medirColheita = _medir;
  }

  void _exigirBanco(String operacao) {
    if (bancoIndisponivel) {
      throw PersistenciaException(
        operacao,
        causa: const SocketException('banco fora do ar (simulado)'),
      );
    }
  }

  Servico _medir(Servico servico) {
    if (servico.talhaoIds.length != 1) {
      return servico;
    }
    final medida = MedidaDoDia.em(
      _medidas.values,
      servico.talhaoIds.single,
      servico.data,
    );
    return servico.comPessoas([
      for (final p in servico.pessoas)
        p.pago || !p.temProducao
            ? p
            : servico.daBalanca
            ? p.comValor(p.soClt ? 0 : medida.valor)
            : p.medida(
                pesoAlqueireKg: medida.pesoKg,
                valorAlqueire: medida.valor,
              ),
    ]);
  }

  /// Refaz a conta do que está em aberto e devolve quantas produções mudaram.
  Future<int> _refazer({Set<int>? talhaoIds, int? pessoaId}) async {
    var mudaram = 0;
    for (final s in await _servicos.listar()) {
      if (!s.colheita ||
          s.talhaoIds.length != 1 ||
          (talhaoIds != null && !talhaoIds.contains(s.talhaoIds.single))) {
        continue;
      }
      final medido = _medir(s);
      final pessoas = <ProducaoPessoa>[];
      for (var i = 0; i < s.pessoas.length; i++) {
        final antes = s.pessoas[i];
        final depois = medido.pessoas[i];
        if (pessoaId != null && antes.pessoaId != pessoaId) {
          pessoas.add(antes);
          continue;
        }
        pessoas.add(depois);
        if (antes.pesoAlqueireKg != depois.pesoAlqueireKg ||
            antes.valorAlqueire != depois.valorAlqueire) {
          mudaram++;
        }
      }
      _servicos.trocarPessoas(s.id!, pessoas);
    }
    return mudaram;
  }

  Future<List<LinhaColheita>> _linhas(FiltroColheita filtro) async {
    _exigirBanco('ler a colheita');
    final servicos = await _servicos.listar(
      FiltroServicos(de: filtro.de, ate: filtro.ate, talhaoId: filtro.talhaoId),
    );
    return [
      for (final s in servicos)
        if (s.colheita && s.talhaoIds.length == 1)
          for (final p in s.pessoas)
            if (p.temProducao &&
                (filtro.pessoaId == null || p.pessoaId == filtro.pessoaId) &&
                (!filtro.soEmAberto || (!p.pago && !p.soClt)))
              LinhaColheita(
                servicoId: s.id!,
                data: s.data,
                talhaoId: s.talhaoIds.single,
                producao: p,
                daBalanca: s.daBalanca,
              ),
    ];
  }

  static TotalColheita _somar(Iterable<LinhaColheita> linhas) {
    final pessoas = <int>{};
    final dias = <DateTime>{};
    final alqueires = <double>[];
    var quilosVezesCem = 0.0;
    final valores = <double>[];
    final pagos = <double>[];
    var semPeso = 0;
    var semValor = 0;
    for (final l in linhas) {
      final p = l.producao;
      pessoas.add(p.pessoaId);
      dias.add(l.data);
      alqueires.add(p.quantidade ?? 0);
      final kg = p.pesoKg;
      final peso = p.pesoAlqueireKg;
      if (kg != null) {
        quilosVezesCem += centesimos(kg) * 100;
      } else if (peso != null) {
        quilosVezesCem += centesimos(p.quantidade!) * centesimos(peso);
      }
      if (peso == null) {
        semPeso++;
      }
      final valor = p.soClt ? 0.0 : p.valor;
      if (valor == null) {
        semValor++;
      } else {
        valores.add(valor);
        if (p.pago) {
          pagos.add(valor);
        }
      }
    }
    return TotalColheita(
      pessoas: pessoas.length,
      dias: dias.length,
      alqueires: somar(alqueires),
      quilos: (quilosVezesCem / 100).round() / 100,
      valor: somar(valores),
      pago: somar(pagos),
      semPeso: semPeso,
      semValor: semValor,
    );
  }

  static Map<int, TotalColheita> _somarPor(
    Iterable<LinhaColheita> linhas,
    int Function(LinhaColheita linha) chave,
  ) {
    final grupos = <int, List<LinhaColheita>>{};
    for (final l in linhas) {
      grupos.putIfAbsent(chave(l), () => []).add(l);
    }
    return {for (final g in grupos.entries) g.key: _somar(g.value)};
  }

  @override
  Future<List<MedidaAlqueire>> listarMedidas() async {
    _exigirBanco('ler peso e valor do alqueire');
    return _medidas.values.toList()..sort((a, b) {
      final porDia = b.valeDesde.compareTo(a.valeDesde);
      return porDia != 0 ? porDia : a.talhaoId.compareTo(b.talhaoId);
    });
  }

  @override
  Future<int> salvarMedidas(List<MedidaAlqueire> medidas) async {
    _exigirBanco('salvar peso e valor do alqueire');
    for (final nova in medidas) {
      final antiga = _medidas.values
          .where(
            (m) => m.talhaoId == nova.talhaoId && m.valeDesde == nova.valeDesde,
          )
          .firstOrNull;
      final id = antiga?.id ?? _proximaMedida++;
      _medidas[id] = MedidaAlqueire(
        id: id,
        talhaoId: nova.talhaoId,
        valeDesde: nova.valeDesde,
        pesoKg: nova.pesoKg ?? antiga?.pesoKg,
        valor: nova.valor ?? antiga?.valor,
      );
    }
    return _refazer(talhaoIds: {for (final m in medidas) m.talhaoId});
  }

  @override
  Future<int> removerMedida(int id) async {
    _exigirBanco('tirar peso e valor do alqueire');
    final medida = _medidas.remove(id);
    if (medida == null) {
      throw RegistroNaoEncontradoException('peso e valor', id);
    }
    final linhas = await _linhas(FiltroColheita(talhaoId: medida.talhaoId));
    final semConta = linhas.any(
      (l) =>
          !l.producao.pago &&
          !l.daBalanca &&
          l.producao.pesoKg != null &&
          l.producao.pesoAlqueireKg != null &&
          MedidaDoDia.em(_medidas.values, l.talhaoId, l.data).pesoKg == null,
    );
    if (semConta) {
      _medidas[id] = medida;
      throw pesoEmUso();
    }
    return _refazer(talhaoIds: {medida.talhaoId});
  }

  @override
  Future<int> trocarSoClt(int pessoaId, {required bool soClt}) async {
    final linhas = [
      for (final l in await _linhas(FiltroColheita(pessoaId: pessoaId)))
        if (!l.producao.pago && l.producao.soClt != soClt) l,
    ];
    await _marcar({for (final l in linhas) l.servicoId}, pessoaId, (p) {
      return p.pago ? p : p.comValor(soClt ? 0 : null);
    });
    await _refazer(pessoaId: pessoaId);
    return linhas.length;
  }

  @override
  Future<TotalColheita> total(FiltroColheita filtro) async =>
      _somar(await _linhas(filtro));

  @override
  Future<Map<int, TotalColheita>> porTalhao(FiltroColheita filtro) async =>
      _somarPor(await _linhas(filtro), (l) => l.talhaoId);

  @override
  Future<Map<int, TotalColheita>> porPessoa(FiltroColheita filtro) async =>
      _somarPor(await _linhas(filtro), (l) => l.producao.pessoaId);

  @override
  Future<List<LancamentoColhido>> lancamentos(
    FiltroColheita filtro, {
    required int limite,
    int pular = 0,
  }) async {
    final porServico = <int, List<LinhaColheita>>{};
    for (final l in await _linhas(filtro)) {
      porServico.putIfAbsent(l.servicoId, () => []).add(l);
    }
    final lista = <LancamentoColhido>[];
    for (final linhas in porServico.values.skip(pular).take(limite)) {
      final servico = (await _servicos.buscarPorId(linhas.first.servicoId))!;
      lista.add(
        LancamentoColhido(
          servicoId: servico.id!,
          data: servico.data,
          talhaoId: servico.talhaoIds.single,
          operacaoId: servico.operacao.id!,
          total: _somar(linhas),
          pagas: linhas.where((l) => l.producao.pago).length,
          lancamentoCampoId: servico.lancamentoCampoId,
          importacaoBalancaId: servico.importacaoBalancaId,
        ),
      );
    }
    return lista;
  }

  @override
  Future<int> contarLancamentos(FiltroColheita filtro) async =>
      {for (final l in await _linhas(filtro)) l.servicoId}.length;

  @override
  Future<List<int>> anos() async =>
      {for (final l in await _linhas(const FiltroColheita())) l.data.year}
          .toList()
        ..sort((a, b) => b.compareTo(a));

  @override
  Future<List<LinhaColheita>> linhas(FiltroColheita filtro) async =>
      await _linhas(filtro)
        ..sort((a, b) {
          final porDia = a.data.compareTo(b.data);
          return porDia != 0 ? porDia : a.servicoId.compareTo(b.servicoId);
        });

  @override
  Future<List<LinhaColheita>> linhasDoPagamento(int pagamentoId) async => [
    for (final l in await linhas(const FiltroColheita()))
      if (l.producao.pagamentoId == pagamentoId) l,
  ];

  @override
  Future<Set<int>> jaColheram({
    required DateTime data,
    required int talhaoId,
    required Iterable<int> pessoaIds,
    int? exceto,
  }) async {
    final procuradas = pessoaIds.toSet();
    return {
      for (final l in await _linhas(
        FiltroColheita(de: data, ate: data, talhaoId: talhaoId),
      ))
        if (l.servicoId != exceto && procuradas.contains(l.producao.pessoaId))
          l.producao.pessoaId,
    };
  }

  @override
  Future<Map<int, double>> saldosDeAdiantamento() async {
    _exigirBanco('ler adiantamentos');
    final saldos = <int, int>{};
    for (final p in _pagamentos.values) {
      if (!p.desfeito) {
        saldos[p.pessoaId] =
            (saldos[p.pessoaId] ?? 0) +
            (p.acerto ? -centesimos(p.desconto) : centesimos(p.valor));
      }
    }
    return {
      for (final s in saldos.entries)
        if (s.value > 0) s.key: s.value / 100,
    };
  }

  Future<double> _saldo(int pessoaId) async =>
      (await saldosDeAdiantamento())[pessoaId] ?? 0;

  @override
  Future<void> gravarAcertos(List<AcertoDeDias> acertos) async {
    _exigirBanco('gravar o acerto');
    final gravados = <int>[];
    try {
      for (final (:acerto, :dias) in acertos) {
        await _gravarAcerto(acerto, dias);
        gravados.add(acerto.id!);
      }
    } catch (_) {
      await cancelarGravacao(gravados);
      rethrow;
    }
  }

  Future<void> _gravarAcerto(
    PagamentoColheita acerto,
    Set<DateTime> dias,
  ) async {
    final linhas = [
      for (final l in await _linhas(
        FiltroColheita(pessoaId: acerto.pessoaId, soEmAberto: true),
      ))
        if (dias.contains(l.data)) l,
    ];
    final soma = _somar(linhas);
    if (soma.semValor > 0 ||
        soma.alqueires != acerto.alqueires ||
        soma.valor != acerto.valorColheita) {
      throw somaMudou();
    }
    if (acerto.desconto > await _saldo(acerto.pessoaId)) {
      throw saldoMenor();
    }
    acerto.definirId(_proximoPagamento++);
    _pagamentos[acerto.id!] = acerto;
    await _marcar({for (final l in linhas) l.servicoId}, acerto.pessoaId, (p) {
      return p.pago ? p : p.paga(acerto.id);
    });
  }

  Future<void> _marcar(
    Set<int> servicoIds,
    int pessoaId,
    ProducaoPessoa Function(ProducaoPessoa p) mudar,
  ) async {
    for (final id in servicoIds) {
      final servico = (await _servicos.buscarPorId(id))!;
      _servicos.trocarPessoas(id, [
        for (final p in servico.pessoas) p.pessoaId == pessoaId ? mudar(p) : p,
      ]);
    }
  }

  Future<void> _soltar(PagamentoColheita pagamento) async {
    final linhas = await linhasDoPagamento(pagamento.id!);
    await _marcar(
      {for (final l in linhas) l.servicoId},
      pagamento.pessoaId,
      (p) => p.pagamentoId == pagamento.id ? p.paga(null) : p,
    );
    await _refazer(pessoaId: pagamento.pessoaId);
  }

  @override
  Future<void> gravarAdiantamento(PagamentoColheita adiantamento) async {
    _exigirBanco('gravar o adiantamento');
    adiantamento.definirId(_proximoPagamento++);
    _pagamentos[adiantamento.id!] = adiantamento;
  }

  @override
  Future<void> cancelarGravacao(Iterable<int> pagamentoIds) async {
    _exigirBanco('cancelar o pagamento');
    for (final id in pagamentoIds) {
      if (_pagamentos[id] case final pagamento?) {
        await _soltar(pagamento);
        _pagamentos.remove(id);
      }
    }
  }

  @override
  Future<void> desfazer(
    Iterable<int> pagamentoIds, {
    required String por,
    required DateTime quando,
  }) async {
    _exigirBanco('desfazer o pagamento');
    final antes = {..._pagamentos};
    try {
      for (final id in pagamentoIds) {
        final p =
            _pagamentos[id] ??
            (throw RegistroNaoEncontradoException('pagamento', id));
        if (p.desfeito) {
          continue;
        }
        if (!p.acerto && p.valor > await _saldo(p.pessoaId)) {
          throw adiantamentoDescontado();
        }
        _pagamentos[id] = p.desfeitoPorAlguem(por, quando);
      }
    } catch (_) {
      _pagamentos.addAll(antes);
      rethrow;
    }
    for (final id in pagamentoIds) {
      await _soltar(_pagamentos[id]!);
    }
  }

  @override
  Future<PagamentoColheita?> buscarPagamento(int id) async {
    _exigirBanco('buscar o pagamento');
    return _pagamentos[id];
  }

  Iterable<PagamentoColheita> _pagamentosDe(int? pessoaId) => _pagamentos.values
      .where((p) => pessoaId == null || p.pessoaId == pessoaId);

  @override
  Future<List<PagamentoColheita>> pagamentos({
    int? pessoaId,
    required int limite,
    int pular = 0,
  }) async {
    _exigirBanco('listar pagamentos');
    final lista = _pagamentosDe(pessoaId).toList()
      ..sort((a, b) {
        final porDia = b.data.compareTo(a.data);
        return porDia != 0 ? porDia : b.id!.compareTo(a.id!);
      });
    return lista.skip(pular).take(limite).toList();
  }

  @override
  Future<int> contarPagamentos({int? pessoaId}) async {
    _exigirBanco('listar pagamentos');
    return _pagamentosDe(pessoaId).length;
  }
}
