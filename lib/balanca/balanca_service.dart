import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/balanca/balanca_repository.dart';
import 'package:caderno_fazenda/balanca/contas_balanca.dart';
import 'package:caderno_fazenda/balanca/previa_balanca.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logica/limites_de_bom_senso.dart';
import 'package:caderno_fazenda/logica/retrato.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// O que ficou guardado de um arquivo.
typedef ArquivoGuardado = ({
  ImportacaoBalanca importacao,

  /// Quem foi cadastrado agora.
  List<PessoaEquipe> cadastradas,

  /// Quantas pesagens não somaram, porque a colheita já estava anotada.
  int jaAnotadas,

  /// Quantas pesagens esperam a pessoa ou o talhão que ficou de fora.
  int deFora,
});

/// Um arquivo guardado, com as pesagens.
class ArquivoAberto {
  final ImportacaoBalanca importacao;
  final List<PesagemGuardada> pesagens;

  /// Os números das pesagens de quem já recebeu por elas.
  final Set<int> pagas;

  /// Os talhões em que ainda falta o valor do alqueire.
  final Set<int> semValor;

  const ArquivoAberto({
    required this.importacao,
    required this.pesagens,
    required this.pagas,
    required this.semValor,
  });

  /// Muda quando alguém corrige ou desfaz o arquivo.
  String get visto =>
      retrato([importacao.desfeita, for (final p in pesagens) ..._partes(p)]);
}

List<Object?> _partes(PesagemGuardada p) => [
  p.id,
  p.pessoaId,
  p.talhaoId,
  p.pesoAlqueireKg,
  p.naConta,
];

/// Como a tela mostrou uma pesagem, para não corrigir por cima de outra
/// correção.
String retratoDaPesagem(PesagemGuardada pesagem) => retrato(_partes(pesagem));

/// Uma correção em pesagens de um arquivo. O que está nulo não muda.
class CorrecaoDaBalanca {
  final int importacaoId;

  /// O número de cada pesagem marcada, com o [retratoDaPesagem] que a tela
  /// tinha.
  final Map<int, String> marcadas;
  final int? pessoaId;
  final int? talhaoId;

  /// Quanto pesou 1 alqueire de verdade. A fazenda às vezes deixa na balança o
  /// último peso, até de outro talhão.
  final double? pesoAlqueireKg;
  final bool? naConta;
  final String motivo;

  /// Nos próximos arquivos, os nomes da balança que estão nas marcadas já vêm
  /// com a pessoa e o talhão escolhidos aqui.
  final bool nosProximos;

  const CorrecaoDaBalanca({
    required this.importacaoId,
    required this.marcadas,
    this.pessoaId,
    this.talhaoId,
    this.pesoAlqueireKg,
    this.naConta,
    required this.motivo,
    this.nosProximos = false,
  });
}

/// Um dia em um talhão. De cada arquivo, vira um serviço.
typedef _Lugar = ({DateTime dia, int talhaoId});

_Lugar? _lugarDe(PesagemGuardada p) =>
    p.naConta ? (dia: p.pesagem.dia, talhaoId: p.talhaoId!) : null;

ColheitaDoDia? _colheitaDe(PesagemGuardada p) => switch (p.talhaoId) {
  final talhaoId? => (
    pessoaId: p.pessoaId,
    talhaoId: talhaoId,
    dia: p.pesagem.dia,
  ),
  null => null,
};

/// Regras da balança: mostrar o que tem em um arquivo sem gravar nada, guardar
/// o que falta, corrigir e desfazer.
class BalancaService {
  final Repositorios _repos;
  final DateTime Function() _agora;

  BalancaService(this._repos, {DateTime Function()? agora})
    : _agora = agora ?? DateTime.now;

  BalancaRepository get _balanca => _repos.balanca;

  // ---------------------------------------------------------------- prévia

  /// O que tem no [arquivo] e o que falta responder para guardar. Não grava.
  Future<PreviaBalanca> previa(
    ArquivoBalanca arquivo, [
    EscolhasDaBalanca escolhas = const EscolhasDaBalanca(),
  ]) async {
    final hoje = hojeEmBrasilia(_agora());
    final recusadas = [...arquivo.recusadas];
    final lidas = <Pesagem>[];
    for (final p in arquivo.pesagens) {
      if (p.dia.isAfter(hoje)) {
        recusadas.add((linha: p.linha, motivo: 'Dia: ainda não chegou'));
      } else if (p.dia.year < anoMinimoAplicacao) {
        recusadas.add((linha: p.linha, motivo: 'Dia: confira o ano'));
      } else {
        lidas.add(p);
      }
    }
    recusadas.sort((a, b) => a.linha.compareTo(b.linha));

    final guardadas = await _balanca.jaGuardadas([
      for (final p in lidas) p.chave,
    ]);
    final novas = [
      for (final p in lidas)
        if (!guardadas.containsKey(p.chave)) p,
    ];
    final diferentes = [
      for (final p in lidas)
        if (guardadas[p.chave] case final guardada?
            when !guardada.mesmosDados(p))
          (noArquivo: p, guardada: guardada),
    ];

    final equipe = await _repos.pessoas.listar();
    final pessoas = resolverPessoas(
      novas,
      escolhas: escolhas.pessoas,
      ligadas: await _balanca.pessoasLigadas(),
      equipe: equipe,
    );
    final talhoes = resolverTalhoes(
      novas,
      escolhas: escolhas.talhoes,
      ligados: await _balanca.talhoesLigados(),
      talhoes: await _repos.talhoes.listarTodos(),
    );
    final escolhidas = juntarEscolhas(novas, pessoas, talhoes);
    final dias = diasDe(novas);
    final ultimo = (await _balanca.importacoes(limite: 1)).firstOrNull;
    return PreviaBalanca(
      novas: novas,
      jaGuardadas: guardadas.length - diferentes.length,
      diferentes: diferentes,
      recusadas: recusadas,
      pessoas: pessoas,
      talhoes: talhoes,
      escolhidas: escolhidas,
      repetidas: dias.isEmpty
          ? const []
          : acharRepetidas(
              escolhidas,
              await _anotadas(dias.first, dias.last),
              escolhas.eAMesma,
            ),
      avisos: avisosDaBalanca(
        novas,
        pessoas,
        hoje: hoje,
        nomes: {for (final p in equipe) p.id!: p.nome},
      ),
      outraColheita:
          ultimo != null &&
          dias.isNotEmpty &&
          ultimo.ultimoDia.year != dias.last.year,
    );
  }

  /// O que já tem de colheita nesses dias sem ser da balança.
  Future<List<LinhaColheita>> _anotadas(DateTime de, DateTime ate) async => [
    for (final l in await _repos.colheita.linhas(
      FiltroColheita(de: de, ate: ate),
    ))
      if (!l.daBalanca) l,
  ];

  // --------------------------------------------------------------- guardar

  /// Guarda as pesagens novas do [arquivo] de quem já tem pessoa e talhão.
  /// Grava tudo ou nada.
  Future<ArquivoGuardado> guardar(
    ArquivoBalanca arquivo,
    EscolhasDaBalanca escolhas, {
    required String por,
    int? criadoPor,
  }) => _repos.juntos('guardar o arquivo da balança', () async {
    final previa = await this.previa(arquivo, escolhas);
    _conferirRespostas(previa, escolhas);
    final operacao = await _exigirServico(escolhas.operacaoId);

    final cadastradas = await _cadastrar(previa.escolhidas);
    final mesmas = {
      for (final r in previa.repetidas)
        if (r.eAMesma!) r.qual,
    };
    final pesagens = <PesagemGuardada>[];
    for (final (:pesagem, :quem, :talhaoId) in previa.escolhidas) {
      final pessoaId = quem.pessoaId ?? cadastradas[quem.nomeNovo]!.id!;
      final jaEstava = mesmas.contains((
        pessoaId: pessoaId,
        talhaoId: talhaoId,
        dia: pesagem.dia,
      ));
      pesagens.add(
        PesagemGuardada(
          pesagem: pesagem,
          pesoAlqueireKg: pesagem.pesoAlqueireKg,
          alqueires: alqueiresDaPesagem(pesagem),
          pessoaId: pessoaId,
          talhaoId: talhaoId,
          naConta: !jaEstava,
          motivo: jaEstava ? 'Já estava anotada' : null,
          mudadaPor: jaEstava ? por : null,
        ),
      );
    }
    final dias = diasDe(pesagens.map((p) => p.pesagem));
    final importacao = ImportacaoBalanca(
      operacaoId: operacao.id,
      primeiroDia: dias.first,
      ultimoDia: dias.last,
      soma: somarGuardadas(pesagens.where((p) => p.naConta)),
      por: por,
      quando: _agora(),
    );
    await _balanca.salvar(importacao);
    await _balanca.ligar(
      pessoas: {for (final p in pesagens) p.pesagem.pessoa: p.pessoaId},
      talhoes: {for (final p in pesagens) p.pesagem.talhao: p.talhaoId!},
    );
    final servicos = await _salvarServicos(
      importacao,
      operacao,
      pesagens,
      criadoPor: criadoPor,
    );
    await _balanca.incluirPesagens(importacao.id!, [
      for (final p in pesagens) p.com(servicoId: servicos[_lugarDe(p)]),
    ]);
    return (
      importacao: importacao,
      cadastradas: cadastradas.values.toList(),
      jaAnotadas: pesagens.where((p) => !p.naConta).length,
      deFora: previa.novas.length - previa.escolhidas.length,
    );
  });

  /// Os recados daqui vão no endereço da página, que o servidor anota: nada de
  /// nome neles. Quem é cada um, a tela mostra.
  static void _conferirRespostas(
    PreviaBalanca previa,
    EscolhasDaBalanca escolhas,
  ) {
    if (previa.novas.isEmpty) {
      throw DadoInvalidoException(
        'arquivo',
        'todas as pesagens dele já estão guardadas',
      );
    }
    if (escolhas.visto != previa.visto) {
      throw DadoInvalidoException(
        'arquivo',
        'alguém guardou ou desfez pesagens dele enquanto você conferia, e nada '
            'foi salvo; confira de novo',
      );
    }
    final pessoas = previa.pessoas.where((p) => !p.resolvida).length;
    final talhoes = previa.talhoes.where((t) => !t.resolvido).length;
    final repetidas = previa.repetidas.where((r) => r.eAMesma == null).length;
    final falta = [
      if (pessoas > 0)
        'dizer quem ${plural(pessoas, 'é 1 pessoa', 'são $pessoas pessoas')}',
      if (talhoes > 0)
        'dizer ${plural(talhoes, 'qual é 1 talhão', 'quais são $talhoes talhões')}',
      if (repetidas > 0)
        'responder sobre ${plural(repetidas, '1 colheita que já estava anotada', '$repetidas colheitas que já estavam anotadas')}',
      if (previa.recusadas.isNotEmpty && !escolhas.semAsRecusadas)
        'marcar que é para guardar sem as linhas que não deram para ler',
    ];
    if (falta.isNotEmpty) {
      throw DadoInvalidoException('falta', falta.join('; '));
    }
    if (previa.escolhidas.isEmpty) {
      throw DadoInvalidoException(
        'pesagens',
        'todas ficaram de fora, não sobrou nenhuma para guardar',
      );
    }
    if (previa.avisos.isNotEmpty && escolhas.conferi != previa.vistoDosAvisos) {
      throw ValorForaDoComumException(
        'arquivo',
        'tem número fora do comum; leia os avisos',
      );
    }
  }

  Future<Operacao> _exigirServico(int? id) async {
    if (id == null) {
      throw DadoInvalidoException('serviço', 'escolha qual foi');
    }
    final operacao = await _repos.operacoes.exigirPorId(id, 'serviço');
    if (!operacao.colheita) {
      throw DadoInvalidoException('serviço', 'não é contado em alqueires');
    }
    return operacao;
  }

  /// Põe na equipe quem é novo, como temporário que chegou no dia da primeira
  /// pesagem. Na chave, o nome escolhido.
  Future<Map<String, PessoaEquipe>> _cadastrar(
    List<PesagemEscolhida> escolhidas,
  ) async {
    final chegaram = <String, DateTime>{};
    for (final (:pesagem, :quem, talhaoId: _) in escolhidas) {
      if (quem.nomeNovo case final nome?) {
        final antes = chegaram[nome];
        if (antes == null || pesagem.dia.isBefore(antes)) {
          chegaram[nome] = pesagem.dia;
        }
      }
    }
    return {
      for (final MapEntry(key: nome, value: dia) in chegaram.entries)
        nome: await _repos.pessoas.salvar(
          PessoaEquipe(
            nome: nome,
            vinculo: VinculoPessoa.temporario,
            dataEntrada: dia,
          ),
        ),
    };
  }

  /// Grava o serviço de cada dia e talhão das [pesagens], só dos lugares em
  /// [mudaram] (ou de todos), por cima dos que já [existem]. Devolve o número
  /// de cada um. Lugar que ficou sem pesagem não aparece.
  Future<Map<_Lugar, int>> _salvarServicos(
    ImportacaoBalanca importacao,
    Operacao operacao,
    Iterable<PesagemGuardada> pesagens, {
    Set<_Lugar>? mudaram,
    Map<_Lugar, int> existem = const {},
    int? criadoPor,
  }) async {
    final lugares = <_Lugar, Map<int, List<PesagemGuardada>>>{};
    for (final p in pesagens) {
      final lugar = _lugarDe(p);
      if (lugar != null && (mudaram == null || mudaram.contains(lugar))) {
        lugares
            .putIfAbsent(lugar, () => {})
            .putIfAbsent(p.pessoaId, () => [])
            .add(p);
      }
    }
    final ids = <_Lugar, int>{};
    for (final MapEntry(key: lugar, value: porPessoa) in lugares.entries) {
      final id = existem[lugar];
      final antes = id == null ? null : await _repos.servicos.buscarPorId(id);
      final salvo = await _repos.servicos.salvar(
        Servico(
          id: id,
          operacao: antes?.operacao ?? operacao,
          data: lugar.dia,
          talhaoIds: [lugar.talhaoId],
          pessoas: [
            for (final MapEntry(key: pessoaId, value: delas)
                in porPessoa.entries)
              producaoDaBalanca(pessoaId, delas),
          ],
          unidadeProducao: unidadeColheita,
          importacaoBalancaId: importacao.id,
          criadoPor: antes?.criadoPor ?? criadoPor,
        ),
      );
      ids[lugar] = salvo.id!;
    }
    return ids;
  }

  // -------------------------------------------------- arquivos guardados

  /// O arquivo [id] com as pesagens, ou nulo se ele não existe.
  Future<ArquivoAberto?> abrir(int id) async {
    final importacao = await _balanca.buscar(id);
    if (importacao == null) {
      return null;
    }
    final pesagens = await _balanca.pesagens(id);
    final servicos = {for (final p in pesagens) ?p.servicoId};
    final colhido = [
      for (final l in await _repos.colheita.linhas(
        FiltroColheita(de: importacao.primeiroDia, ate: importacao.ultimoDia),
      ))
        if (servicos.contains(l.servicoId)) l,
    ];
    final receberam = {
      for (final l in colhido)
        if (l.producao.pago) (l.servicoId, l.producao.pessoaId),
    };
    return ArquivoAberto(
      importacao: importacao,
      pesagens: pesagens,
      pagas: {
        for (final p in pesagens)
          if (receberam.contains((p.servicoId, p.pessoaId))) p.id!,
      },
      semValor: {
        for (final l in colhido)
          if (l.producao.valor == null) l.talhaoId,
      },
    );
  }

  Future<ArquivoAberto> _exigirValendo(int id) async {
    final aberto = await abrir(id);
    if (aberto == null) {
      throw DadoInvalidoException('arquivo', 'não existe mais');
    }
    if (aberto.importacao.desfeita) {
      throw DadoInvalidoException('arquivo', 'já foi desfeito');
    }
    return aberto;
  }

  /// Corrige as pesagens marcadas: troca a pessoa, o talhão ou o peso do
  /// alqueire, tira da conta ou põe de volta. Devolve quantas mudaram.
  ///
  /// Quem já recebeu não muda: nem perde nem ganha pesagem naquele dia e
  /// talhão.
  Future<int> corrigir(
    CorrecaoDaBalanca correcao, {
    required String por,
    bool confirmado = false,
  }) => _repos.juntos('corrigir as pesagens', () async {
    final motivo = textoOpcional(correcao.motivo);
    if (motivo == null) {
      throw DadoInvalidoException('motivo', 'escreva por que está corrigindo');
    }
    dentroDoLimite(motivo, 'motivo', 255);
    final aberto = await _exigirValendo(correcao.importacaoId);
    final mudadas = await _aplicar(correcao, aberto, motivo, por);
    _conferirPagas(aberto, mudadas);

    final importacao = aberto.importacao;
    final antes = {for (final p in aberto.pesagens) p.id!: p};
    if (!confirmado) {
      await _perguntarSobre(correcao, importacao, [
        for (final MapEntry(key: id, value: depois) in mudadas.entries)
          (antes: antes[id]!, depois: depois),
      ]);
    }
    final servicos = {
      for (final p in aberto.pesagens) ?_lugarDe(p): p.servicoId!,
    };
    final mudaram = {
      for (final MapEntry(key: id, value: depois) in mudadas.entries) ...{
        ?_lugarDe(antes[id]!),
        ?_lugarDe(depois),
      },
    };
    final todas = [for (final p in aberto.pesagens) mudadas[p.id] ?? p];
    final operacao = await _repos.operacoes.buscarPorId(
      importacao.operacaoId ?? 0,
    );
    if (operacao == null) {
      throw DadoInvalidoException(
        'serviço',
        'o deste arquivo saiu do cadastro; desfaça o arquivo e mande de novo',
      );
    }
    final salvos = await _salvarServicos(
      importacao,
      operacao,
      todas,
      mudaram: mudaram,
      existem: servicos,
    );
    await _balanca.mudarPesagens([
      for (final p in mudadas.values) p.com(servicoId: salvos[_lugarDe(p)]),
    ]);
    for (final lugar in mudaram.difference(salvos.keys.toSet())) {
      await _repos.servicos.remover(servicos[lugar]!);
    }
    importacao.soma = somarGuardadas(todas.where((p) => p.naConta));
    await _balanca.salvar(importacao);
    if (correcao.nosProximos) {
      final marcadas = [
        for (final p in todas)
          if (correcao.marcadas.containsKey(p.id)) p.pesagem,
      ];
      await _balanca.ligar(
        pessoas: {
          if (correcao.pessoaId case final id?)
            for (final p in marcadas) p.pessoa: id,
        },
        talhoes: {
          if (correcao.talhaoId case final id?)
            for (final p in marcadas) p.talhao: id,
        },
      );
    }
    return mudadas.length;
  });

  /// Como fica cada pesagem marcada, na chave o número dela.
  Future<Map<int, PesagemGuardada>> _aplicar(
    CorrecaoDaBalanca correcao,
    ArquivoAberto aberto,
    String motivo,
    String por,
  ) async {
    if (correcao.marcadas.isEmpty) {
      throw DadoInvalidoException('pesagens', 'marque pelo menos uma');
    }
    final CorrecaoDaBalanca(:pessoaId, :talhaoId, :naConta) = correcao;
    final peso = _pesoCerto(correcao.pesoAlqueireKg);
    if (pessoaId != null &&
        await _repos.pessoas.buscarPorId(pessoaId) == null) {
      throw DadoInvalidoException('pessoa', 'escolha alguém da lista');
    }
    final talhoes = {for (final t in await _repos.talhoes.listarTodos()) t.id!};
    final porId = {for (final p in aberto.pesagens) p.id!: p};
    final mudadas = <int, PesagemGuardada>{};
    for (final MapEntry(key: id, value: visto) in correcao.marcadas.entries) {
      final antes = porId[id];
      if (antes == null || retratoDaPesagem(antes) != visto) {
        throw DadoInvalidoException(
          'pesagens',
          'uma das marcadas mudou depois que você abriu a tela, e nada foi '
              'salvo; confira e corrija de novo',
        );
      }
      var depois = antes.com(
        pessoaId: pessoaId,
        talhaoId: talhaoId,
        naConta: naConta,
        motivo: motivo,
        mudadaPor: por,
      );
      if (peso != null) {
        depois = comPesoDoAlqueire(depois, peso);
      }
      // O da pesagem pode ter saído do cadastro enquanto ela não contava.
      if ((talhaoId != null || depois.naConta) &&
          !talhoes.contains(depois.talhaoId)) {
        throw DadoInvalidoException('talhão', 'escolha um da lista');
      }
      if (retratoDaPesagem(depois) != visto) {
        mudadas[id] = depois;
      }
    }
    if (mudadas.isEmpty) {
      throw DadoInvalidoException(
        'correção',
        pessoaId == null && talhaoId == null && peso == null && naConta == null
            ? 'escolha a pessoa ou o talhão certo, escreva o peso do alqueire '
                  'ou diga se a pesagem conta'
            : 'as pesagens marcadas já estão assim',
      );
    }
    return mudadas;
  }

  /// O [peso] com duas casas, como o banco guarda.
  static double? _pesoCerto(double? peso) {
    if (peso == null) {
      return null;
    }
    final certo = centesimos(peso) / 100;
    if (certo < 1) {
      throw DadoInvalidoException('peso do alqueire', 'use pelo menos 1 quilo');
    }
    if (certo > 9999.99) {
      throw DadoInvalidoException('peso do alqueire', 'número grande demais');
    }
    return certo;
  }

  static void _conferirPagas(
    ArquivoAberto aberto,
    Map<int, PesagemGuardada> mudadas,
  ) {
    final receberam = {
      for (final p in aberto.pesagens)
        if (aberto.pagas.contains(p.id)) _colheitaDe(p),
    };
    final mexe = mudadas.entries.any(
      (m) =>
          aberto.pagas.contains(m.key) ||
          m.value.naConta && receberam.contains(_colheitaDe(m.value)),
    );
    if (mexe) {
      throw DadoInvalidoException(
        'pesagens',
        'alguém já recebeu por esse dia e talhão; desfaça o acerto antes de '
            'corrigir',
      );
    }
  }

  /// O que é possível, mas quase sempre é engano: o peso do alqueire fora do
  /// comum, e a pessoa certa que já tinha a colheita anotada à mão.
  Future<void> _perguntarSobre(
    CorrecaoDaBalanca correcao,
    ImportacaoBalanca importacao,
    List<({PesagemGuardada antes, PesagemGuardada depois})> mudadas,
  ) async {
    final peso = correcao.pesoAlqueireKg;
    final chegaram = {
      for (final (:antes, :depois) in mudadas)
        if (depois.naConta &&
            !(antes.naConta && _colheitaDe(antes) == _colheitaDe(depois)))
          _colheitaDe(depois),
    };
    final jaTinha =
        chegaram.isNotEmpty &&
        (await _anotadas(importacao.primeiroDia, importacao.ultimoDia)).any(
          (l) => chegaram.contains((
            pessoaId: l.producao.pessoaId,
            talhaoId: l.talhaoId,
            dia: l.data,
          )),
        );
    final perguntas = {
      if (peso != null &&
          (peso < pesoAlqueireMinimoComum || peso > pesoAlqueireMaximoComum))
        'peso do alqueire': '${quantidadeBr(peso, 2)} kg é fora do comum',
      if (jaTinha)
        'colheita':
            'essa pessoa já tem colheita anotada fora da balança nesse dia e '
            'talhão; confirme só se for outra',
    };
    if (perguntas.isNotEmpty) {
      throw ValorForaDoComumException(
        perguntas.keys.first,
        perguntas.values.join('; '),
      );
    }
  }

  /// Tira da colheita tudo o que veio do arquivo [id], que continua na lista
  /// como desfeito. Recusa se alguém já recebeu por ele.
  Future<ImportacaoBalanca> desfazer(
    int id, {
    required String? visto,
    required String por,
  }) => _repos.juntos('desfazer o arquivo da balança', () async {
    final aberto = await _exigirValendo(id);
    if (aberto.visto != visto) {
      throw DadoInvalidoException(
        'arquivo',
        'mudou depois que você abriu a tela, e nada foi desfeito; confira e '
            'desfaça de novo',
      );
    }
    if (aberto.pagas.isNotEmpty) {
      throw DadoInvalidoException(
        'arquivo',
        'alguém já recebeu por ele; desfaça o acerto antes',
      );
    }
    await _balanca.apagarPesagens(id);
    for (final servico in {for (final p in aberto.pesagens) ?p.servicoId}) {
      await _repos.servicos.remover(servico);
    }
    final importacao = aberto.importacao
      ..desfeitaPor = por
      ..desfeitaEm = _agora();
    await _balanca.salvar(importacao);
    return importacao;
  });
}
