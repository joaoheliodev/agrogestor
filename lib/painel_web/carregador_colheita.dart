import 'package:caderno_fazenda/balanca/balanca_service.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_balanca.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_colheita.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show dataIso, lerDataIsoOpcional;
import 'package:caderno_fazenda/painel_web/acoes/em_espera.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/acerto_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/acerto_da_turma.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/arquivo_da_balanca.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/balanca_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/colhido.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/conferir_balanca.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/lancar_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/peso_e_valor.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/recibos_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// Busca no banco o que a parte aberta da tela **Colheita** mostra.
class CarregadorColheita {
  final Repositorios _repos;
  final ColheitaService servico;
  final BalancaService _balanca;

  /// Os arquivos da balança que alguém está conferindo.
  final EmEspera<ArquivoParaConferir> _emEspera;

  const CarregadorColheita(
    this._repos,
    this.servico,
    this._balanca,
    this._emEspera,
  );

  ColheitaRepository get _colheita => _repos.colheita;

  /// A parte pedida no endereço ([q]), ou Lançar.
  Future<ParteDaColheita> carregar(
    Map<String, String> q, {
    required DateTime hoje,
    required List<Talhao> talhoes,
    required List<PessoaEquipe> pessoas,
    required int pagina,
  }) async {
    final conferir = q['conferir'] == '1';
    return switch (q['ver']) {
      'balanca' => await _daBalanca(q, talhoes, pessoas, pagina, conferir),
      'acerto' => await _acerto(q, hoje, talhoes, pessoas),
      'turma' => await _acertoDaTurma(q, hoje, talhoes, conferir),
      'colhido' => await _colhido(q, hoje, talhoes, pessoas, pagina),
      'recibos' => await _recibos(q, pessoas, pagina, conferir),
      'medidas' => PesoEValor(
        hoje: hoje,
        talhoes: talhoes,
        medidas: await _colheita.listarMedidas(),
        desde: lerDataIsoOpcional(q['desde']),
        pagina: pagina,
        pedirConferencia: conferir,
      ),
      _ => await _lancar(q, hoje, talhoes, pessoas, conferir),
    };
  }

  // -------------------------------------------------------------- balança

  Future<ParteDaColheita> _daBalanca(
    Map<String, String> q,
    List<Talhao> talhoes,
    List<PessoaEquipe> pessoas,
    int pagina,
    bool conferir,
  ) async {
    final senha = q['previa'];
    if (_emEspera.ver(senha) case final conferindo?) {
      return _conferirBalanca(senha!, conferindo, talhoes, pessoas);
    }
    final aberto = await _balanca.abrir(int.tryParse(q['arquivo'] ?? '') ?? 0);
    if (aberto != null) {
      return ArquivoDaBalanca(
        aberto: aberto,
        talhoes: {for (final t in talhoes) t.id!: t},
        pessoas: {for (final p in pessoas) p.id!: p},
        filtro: (
          dia: lerDataIsoOpcional(q['dia']),
          talhaoId: int.tryParse(q['talhao_id'] ?? ''),
          pessoaId: int.tryParse(q['pessoa_id'] ?? ''),
        ),
        pagina: pagina,
        pedirConferencia: conferir,
      );
    }
    final total = await _repos.balanca.contarImportacoes();
    final atual = _ultimaPagina(pagina, total, arquivosPorPagina);
    return BalancaDaColheita(
      arquivos: await _repos.balanca.importacoes(
        limite: arquivosPorPagina,
        pular: (atual - 1) * arquivosPorPagina,
      ),
      total: total,
      pagina: atual,
      passouDaHora: senha != null,
    );
  }

  Future<ConferirBalanca> _conferirBalanca(
    String senha,
    ArquivoParaConferir conferindo,
    List<Talhao> talhoes,
    List<PessoaEquipe> pessoas,
  ) async {
    final previa = await _balanca.previa(
      conferindo.arquivo,
      conferindo.escolhas,
    );
    conferindo.repetidas = [for (final r in previa.repetidas) r.qual];
    final ultimo = await _repos.balanca.importacoes(limite: 1);
    return ConferirBalanca(
      senha: senha,
      conferindo: conferindo,
      previa: previa,
      pessoas: pessoas,
      talhoes: talhoes,
      servicos: await servico.servicosDeColheita(),
      servicoId:
          conferindo.escolhas.operacaoId ?? ultimo.firstOrNull?.operacaoId,
    );
  }

  // --------------------------------------------------------------- lançar

  Future<ParteDaColheita> _lancar(
    Map<String, String> q,
    DateTime hoje,
    List<Talhao> talhoes,
    List<PessoaEquipe> pessoas,
    bool conferir,
  ) async {
    final corrigindo = await _lancamento(int.tryParse(q['id'] ?? ''));
    if (corrigindo?.importacaoBalancaId case final arquivo?) {
      return _daBalanca(
        {
          'arquivo': '$arquivo',
          'dia': dataIso(corrigindo!.data),
          'talhao_id': '${corrigindo.talhaoIds.first}',
        },
        talhoes,
        pessoas,
        1,
        conferir,
      );
    }
    final pedido = lerDataIsoOpcional(q['dia']);
    final dia = pedido == null || pedido.isAfter(hoje)
        ? DateTime(hoje.year, hoje.month, hoje.day)
        : pedido;
    return LancarColheita(
      dia: dia,
      emQuilos: corrigindo == null
          ? switch (q['em']) {
              'quilos' => true,
              'alqueires' => false,
              _ => _emQuilos(await _ultimoLancamento()),
            }
          : _emQuilos(corrigindo),
      pedirConferencia: conferir,
      talhoes: talhoes,
      servicos: await servico.servicosDeColheita(),
      pessoas: pessoas,
      medidas: await _colheita.listarMedidas(),
      corrigindo: corrigindo,
      doDia: corrigindo == null
          ? await _colheita.lancamentos(
              FiltroColheita(de: dia, ate: dia),
              limite: 200,
            )
          : const [],
    );
  }

  Future<Servico?> _lancamento(int? id) async {
    final achado = id == null || id <= 0
        ? null
        : await _repos.servicos.buscarPorId(id);
    return achado != null && achado.colheita ? achado : null;
  }

  /// O último anotado à mão ou no celular, para a tela abrir na mesma medida.
  Future<Servico?> _ultimoLancamento() async {
    final ultimos = await _colheita.lancamentos(
      const FiltroColheita(),
      limite: 50,
    );
    return _lancamento(
      ultimos
          .where((l) => l.importacaoBalancaId == null)
          .firstOrNull
          ?.servicoId,
    );
  }

  static bool _emQuilos(Servico? servico) =>
      servico?.pessoas.any((p) => p.pesoKg != null) ?? false;

  Future<ParteDaColheita> _acerto(
    Map<String, String> q,
    DateTime hoje,
    List<Talhao> talhoes,
    List<PessoaEquipe> pessoas,
  ) async {
    final id = int.tryParse(q['pessoa_id'] ?? '');
    if (id != null && pessoas.any((p) => p.id == id)) {
      return _acertoDaPessoa(id, q['conferir'], hoje, talhoes);
    }
    final emAberto = await _colheita.porPessoa(
      const FiltroColheita(soEmAberto: true),
    );
    final adiantado = await _colheita.saldosDeAdiantamento();
    final porTalhao = await _colheita.porTalhao(
      const FiltroColheita(soEmAberto: true),
    );
    return ListaDoAcerto(
      pessoas: pessoas,
      semMedida: [
        for (final t in talhoes)
          if ((porTalhao[t.id]?.semValor ?? 0) > 0) t.nome,
      ],
      paraReceber: [
        for (final p in pessoas)
          if (emAberto.containsKey(p.id) || adiantado.containsKey(p.id))
            (
              pessoa: p,
              emAberto: emAberto[p.id] ?? const TotalColheita(),
              adiantamento: adiantado[p.id] ?? 0,
            ),
      ],
    );
  }

  Future<AcertoDaPessoa> _acertoDaPessoa(
    int pessoaId,
    String? conferir,
    DateTime hoje,
    List<Talhao> talhoes,
  ) async {
    final conta = await servico.conta(pessoaId);
    final linhas = conta.dias.isEmpty
        ? const <LinhaColheita>[]
        : await _colheita.linhas(
            FiltroColheita(
              pessoaId: pessoaId,
              de: conta.dias.first.data,
              ate: conta.dias.last.data,
            ),
          );
    return AcertoDaPessoa(
      hoje: hoje,
      conta: conta,
      talhoes: {for (final t in talhoes) t.id!: t},
      pagosEmParte: {
        for (final l in linhas)
          if (l.producao.pago) l.data,
      },
      bancoDoCheque: await _bancoDoUltimoCheque(),
      pedirConferencia: conferir != null,
      conferirAdiantamento: conferir == 'adiantamento',
    );
  }

  Future<String?> _bancoDoUltimoCheque() async =>
      [for (final p in await _colheita.pagamentos(limite: 50)) ?p.cheque?.banco]
          .firstOrNull;

  /// Sem período no endereço, mostra tudo o que ninguém pagou ainda.
  Future<AcertoDaTurma> _acertoDaTurma(
    Map<String, String> q,
    DateTime hoje,
    List<Talhao> talhoes,
    bool conferir,
  ) async {
    final todas = await servico.contasEmAberto();
    final dias = [for (final c in todas) ...c.dias.map((d) => d.data)]..sort();
    final um = lerDataIsoOpcional(q['de']) ?? dias.firstOrNull ?? hoje;
    final outro = lerDataIsoOpcional(q['ate']) ?? dias.lastOrNull ?? hoje;
    final (de, ate) = um.isAfter(outro) ? (outro, um) : (um, outro);
    final contas = ContaDaPessoa.doPeriodo(todas, de, ate);
    final semValor = {
      for (final c in contas)
        for (final d in c.dias)
          for (final l in d.linhas)
            if (l.producao.valor == null) l.talhaoId,
    };
    return AcertoDaTurma(
      hoje: hoje,
      de: de,
      ate: ate,
      contas: contas,
      semMedida: [
        for (final t in talhoes)
          if (semValor.contains(t.id)) t.nome,
      ],
      bancoDoCheque: await _bancoDoUltimoCheque(),
      pedirConferencia: conferir,
    );
  }

  Future<Colhido> _colhido(
    Map<String, String> q,
    DateTime hoje,
    List<Talhao> talhoes,
    List<PessoaEquipe> pessoas,
    int pagina,
  ) async {
    final anos = await _colheita.anos();
    final filtro = lerFiltroColheita(
      q,
      anoPadrao: anos.firstOrNull ?? hoje.year,
    );
    final quantos = await _colheita.contarLancamentos(filtro);
    final atual = _ultimaPagina(pagina, quantos, lancamentosPorPagina);
    return Colhido(
      hoje: hoje,
      filtro: filtro,
      anos: anos,
      total: await _colheita.total(filtro),
      porTalhao: await _colheita.porTalhao(filtro),
      porPessoa: await _colheita.porPessoa(filtro),
      adiantado: await _colheita.saldosDeAdiantamento(),
      lancamentos: await _colheita.lancamentos(
        filtro,
        limite: lancamentosPorPagina,
        pular: (atual - 1) * lancamentosPorPagina,
      ),
      totalDeLancamentos: quantos,
      pagina: atual,
      talhoes: {for (final t in talhoes) t.id!: t},
      pessoas: {for (final p in pessoas) p.id!: p},
    );
  }

  Future<RecibosDaColheita> _recibos(
    Map<String, String> q,
    List<PessoaEquipe> pessoas,
    int pagina,
    bool conferir,
  ) async {
    final porId = {for (final p in pessoas) p.id!: p};
    final pagamentoId = int.tryParse(q['pagamento'] ?? '');
    final pedida = int.tryParse(q['pessoa_id'] ?? '');
    final pessoaId = pagamentoId == null && porId.containsKey(pedida)
        ? pedida
        : null;
    final total = pagamentoId == null
        ? await _colheita.contarPagamentos(pessoaId: pessoaId)
        : 1;
    final atual = _ultimaPagina(pagina, total, recibosPorPagina);
    final pagamentos = pagamentoId == null
        ? await _colheita.pagamentos(
            pessoaId: pessoaId,
            limite: recibosPorPagina,
            pular: (atual - 1) * recibosPorPagina,
          )
        : [?await _colheita.buscarPagamento(pagamentoId)];
    return RecibosDaColheita(
      pagamentos: pagamentos,
      total: total,
      pagina: atual,
      pessoaId: pessoaId,
      pagamentoId: pagamentoId,
      pessoas: porId,
      foraDosGastos: await servico.foraDosGastos(pagamentos),
      pedirConferencia: conferir,
    );
  }

  /// A página pedida, ou a última quando a lista diminuiu.
  static int _ultimaPagina(int pedida, int itens, int porPagina) {
    final ultima = itens == 0 ? 1 : (itens / porPagina).ceil();
    return pedida > ultima ? ultima : pedida;
  }
}
