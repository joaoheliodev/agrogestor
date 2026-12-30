import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/fotos_campo.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/copia/registro_copias.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/galpao/contagem_service.dart';
import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/logica/safra_cafe.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_correcoes.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_equipe.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_folha.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/carregador_colheita.dart';
import 'package:caderno_fazenda/painel_web/carregador_equipe.dart';
import 'package:caderno_fazenda/painel_web/carregador_gastos.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/nomes_do_campo.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_aprovacoes.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_copia.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_correcoes.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_folha.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_inicio.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_parametros.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_preco.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_servicos.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/servicos/consulta_servicos.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// Os cadastros da fazenda. São poucos e quase toda tela usa.
typedef _Cadastros = ({
  List<Area> areas,
  List<Talhao> talhoes,
  List<Insumo> insumos,
  List<Aplicador> aplicadores,
  List<Operacao> operacoes,
});

/// Busca no banco o que a tela pedida mostra, e só isso: com anos de
/// anotações, ler tudo em toda visita deixaria o painel lento.
class CarregadorDeTelas {
  final ResultadoInicializacaoBanco statusBanco;
  final ParametrosOperacionais Function() parametros;
  final CampoRepository campo;
  final FotosCampoRepository fotosCampo;
  final AprovacaoService aprovacao;
  final CarregadorColheita colheita;
  final CarregadorGastos gastos;
  final AcoesCorrecoes acoesCorrecoes;
  final AcoesFolha acoesFolha;
  final RegistroCopias copias;
  final GuardadoNoComputador? guardado;
  final bool online;
  final String? dono;
  final bool ajudaAtiva;

  /// Agora, no horário da fazenda.
  final DateTime Function() agora;

  const CarregadorDeTelas({
    required this.statusBanco,
    required this.parametros,
    required this.campo,
    required this.fotosCampo,
    required this.aprovacao,
    required this.colheita,
    required this.gastos,
    required this.acoesCorrecoes,
    required this.acoesFolha,
    required this.copias,
    this.guardado,
    required this.online,
    required this.dono,
    required this.ajudaAtiva,
    required this.agora,
  });

  Repositorios get _repos => statusBanco.repositorios;

  ConsultaFazendaService get _consultas =>
      ConsultaFazendaService(_repos, parametros);

  /// Os dados da tela [aba] com os filtros do endereço ([q]), para quem está
  /// [logado] (null no computador, sem login).
  Future<DadosTelaPainel> carregar(
    String aba,
    Map<String, String> q, {
    UsuarioCampo? logado,
    String? sessao,
  }) async {
    final hoje = agora();
    final cadastros = await _cadastros();
    final contagem = await campo.contarPorSituacao();
    final usuarios = const {'inicio', 'aprovacoes', 'equipe'}.contains(aba)
        ? await campo.listarUsuarios()
        : const <UsuarioCampo>[];
    final pessoas =
        const {
          'inicio',
          'aprovacoes',
          'equipe',
          'servicos',
          'colheita',
          'despesas',
        }.contains(aba)
        ? await _repos.pessoas.listar()
        : const <PessoaEquipe>[];
    final usaSafra = const {
      'consumo',
      'preco',
      'desperdicio',
      'historico',
    }.contains(aba);
    final safras = usaSafra
        ? await _consultas.listarSafras(comContagens: aba == 'desperdicio')
        : const <String>[];
    final safra = usaSafra ? _safraPedida(q['safra'], safras, hoje) : null;
    final areaId = int.tryParse(q['area_id'] ?? '');
    final talhaoId = int.tryParse(q['talhao_id'] ?? '');
    final insumoId = int.tryParse(q['insumo_id'] ?? '');
    final aplicacaoId = int.tryParse(q['aplicacao_id'] ?? '');
    final apenasAlertas = q['alertas'] == '1';
    final mudancasAntesDe = int.tryParse(q['mudancas_antes'] ?? '');
    final pagina = _pagina(q['pagina']);
    final aprovacoes = aba == 'aprovacoes'
        ? await _aprovacoes(q['situacao'], pagina, contagem, cadastros)
        : null;

    return DadosTelaPainel(
      abaAtiva: aba,
      usuarioLogado: logado?.nome,
      online: online,
      mostrarFolha: online && ehDonoDaFazenda(logado, dono),
      statusBanco: statusBanco,
      parametros: parametros(),
      mensagemOk: q['ok'],
      mensagemErro: q['erro'],
      hoje: hoje,
      areas: cadastros.areas,
      talhoes: cadastros.talhoes,
      insumos: cadastros.insumos,
      aplicadores: cadastros.aplicadores,
      operacoes: cadastros.operacoes,
      safras: safras,
      filtroSafra: safra,
      filtroAreaId: areaId,
      filtroTalhaoId: talhaoId,
      filtroInsumoId: insumoId,
      filtroMedida: q['medida'],
      filtroAplicacaoId: aplicacaoId,
      filtroApenasAlertas: apenasAlertas,
      mudancasAntesDe: mudancasAntesDe,
      pagina: aprovacoes?.pagina ?? pagina,
      ver: q['ver'],
      pedirConferencia: q['conferir'] == '1',
      conferirLancamento: aprovacoes == null
          ? null
          : int.tryParse(q['conferir'] ?? ''),
      contagemCampo: contagem,
      usuariosCampo: usuarios,
      pessoasEquipe: pessoas,
      ajudaAtiva: ajudaAtiva,
      filtroSituacaoCampo: aprovacoes?.situacao ?? 'pendente',
      lancamentosCampo: aprovacoes?.lancamentos ?? const [],
      fotosCampo: aprovacoes?.fotos ?? const {},
      sugestoesCampo: aprovacoes?.sugestoes ?? const {},
      medidasAlqueire: aprovacoes?.medidas ?? const [],
      servicosPorLancamento: aprovacoes?.servicos ?? const {},
      inicio: aba == 'inicio'
          ? await _inicio(contagem, cadastros, usuarios, pessoas, hoje)
          : null,
      servicosTela: aba == 'servicos'
          ? await _servicos(q, cadastros, pessoas, hoje, pagina)
          : null,
      colheita: aba == 'colheita'
          ? await colheita.carregar(
              q,
              hoje: hoje,
              talhoes: cadastros.talhoes,
              pessoas: pessoas,
              pagina: pagina,
            )
          : null,
      equipe: aba == 'equipe'
          ? await CarregadorEquipe(
              _repos,
              acoesFolha,
              logado: logado,
              dono: dono,
              online: online,
              estadoDaFolha: () => _estadoDaFolha(logado, sessao),
            ).carregar(q, agora: hoje, usuarios: usuarios, pessoas: pessoas)
          : null,
      estoque: aba == 'estoque'
          ? await _consultas.consultarEstoque(agora: hoje)
          : null,
      contagensDoProduto:
          aba == 'estoque' &&
              q['contar'] == '1' &&
              cadastros.insumos.any((i) => i.id == insumoId)
          ? await ContagemService(_repos).doProduto(insumoId!)
          : null,
      consumoTalhaoSafra: aba == 'consumo'
          ? await _consultas.consultarConsumoPorTalhaoESafra(
              safra: safra,
              areaId: areaId,
            )
          : null,
      preco: aba == 'preco' ? await _preco(safra, areaId, hoje) : null,
      desperdicio: aba == 'desperdicio'
          ? await _consultas.consultarDesperdicioDetalhado(safra: safra)
          : null,
      historico: aba != 'historico'
          ? null
          : aplicacaoId != null
          ? await _consultas.consultarAplicacao(aplicacaoId)
          : await _consultas.consultarHistorico(
              safra: safra,
              talhaoId: talhaoId,
              insumoId: insumoId,
              apenasAlertas: apenasAlertas,
              mudancasAntesDe: mudancasAntesDe,
            ),
      gastos: aba == 'despesas'
          ? await gastos.carregar(q, equipe: pessoas, pagina: pagina)
          : null,
      folha: aba == 'folha' ? await _folha(logado, sessao, q) : null,
      correcoes: aba == 'correcoes' ? await _correcoes(q, pagina) : null,
      parametrosTela: aba == 'parametros'
          ? DadosTelaParametros(parametros: parametros())
          : null,
      copia: aba == 'copia' ? await copiaDosDados(hoje) : null,
      guardado: aba == 'guardado' ? await guardado?.conferir() : null,
    );
  }

  Future<DadosTelaPreco> _preco(
    String? safra,
    int? areaId,
    DateTime hoje,
  ) async => DadosTelaPreco(
    consumo: await _consultas.consultarConsumoPorTalhaoESafra(
      safra: safra,
      areaId: areaId,
    ),
    precos: await _repos.precos.listar(),
    estoque: (await _consultas.consultarEstoque(agora: hoje)).itens,
  );

  /// Quando a última cópia dos dados foi baixada.
  Future<DadosTelaCopia> copiaDosDados(DateTime hoje) async => DadosTelaCopia(
    temBanco: statusBanco.conexao != null,
    hoje: hoje,
    ultima: await copias.ultima(),
  );

  /// Só o que o menu precisa, para as telas que não passam por [carregar].
  Future<int> pendentesDoCampo() async =>
      (await campo.contarPorSituacao()).pendentes;

  Future<_Cadastros> _cadastros() async => (
    areas: await _repos.areas.listarTodos(),
    talhoes: await _repos.talhoes.listarTodos(),
    insumos: await _repos.insumos.listarTodos(),
    aplicadores: await _repos.aplicadores.listarTodos(),
    operacoes: await _repos.operacoes.listarTodos(),
  );

  static int _pagina(String? texto) {
    final numero = int.tryParse(texto ?? '') ?? 1;
    return numero < 1 ? 1 : numero;
  }

  /// Sem o parâmetro no endereço, a safra mais nova com aplicação; `null`
  /// quando pediram todas.
  static String? _safraPedida(
    String? pedida,
    List<String> safras,
    DateTime hoje,
  ) {
    if (pedida == null) {
      return safras.firstOrNull ?? safraDeCafe(hoje);
    }
    final limpa = pedida.trim();
    return limpa.isEmpty || limpa == todasAsSafras ? null : limpa;
  }

  Future<
    ({
      String situacao,
      int pagina,
      List<LancamentoCampo> lancamentos,
      Map<int, List<FotoCampo>> fotos,
      Map<int, SugestaoAprovacao> sugestoes,
      List<MedidaAlqueire> medidas,
      Map<int, int> servicos,
    })
  >
  _aprovacoes(
    String? pedida,
    int pagina,
    ContagemLancamentos contagem,
    _Cadastros cadastros,
  ) async {
    final situacao = const {'aprovado', 'recusado', 'todos'}.contains(pedida)
        ? pedida!
        : 'pendente';
    final pendentes = situacao == 'pendente';
    final porPagina = pendentes ? pendentesPorPagina : decididasPorPagina;
    final total = switch (situacao) {
      'pendente' => contagem.pendentes,
      'aprovado' => contagem.aprovados,
      'recusado' => contagem.recusados,
      _ => contagem.pendentes + contagem.aprovados + contagem.recusados,
    };
    // Aprovar o último de uma página não pode deixar a tela vazia.
    final ultima = total == 0 ? 1 : (total / porPagina).ceil();
    final atual = pagina > ultima ? ultima : pagina;
    final lancamentos = await campo.listarLancamentos(
      situacao: situacao == 'todos'
          ? null
          : SituacaoLancamento.values.firstWhere((s) => s.codigo == situacao),
      limite: porPagina,
      pular: (atual - 1) * porPagina,
      maisAntigosPrimeiro: pendentes,
    );
    final talhoes = _porId(cadastros.talhoes);
    final aplicadores = _porId(cadastros.aplicadores);
    final aprovados = [
      for (final l in lancamentos)
        if (l.situacao == SituacaoLancamento.aprovado) ?l.id,
    ];
    final medidas = pendentes
        ? await _repos.colheita.listarMedidas()
        : const <MedidaAlqueire>[];
    return (
      situacao: situacao,
      pagina: atual,
      lancamentos: lancamentos,
      fotos: await fotosCampo.listarPorLancamentos(
        lancamentos.map((l) => l.id!),
      ),
      sugestoes: {
        for (final l in lancamentos)
          if (l.situacao == SituacaoLancamento.pendente && l.id != null)
            l.id!: await aprovacao.sugerir(
              l,
              talhoesPorId: talhoes,
              aplicadoresPorId: aplicadores,
              medidas: medidas,
            ),
      },
      medidas: medidas,
      servicos: aprovados.isEmpty
          ? const <int, int>{}
          : await _repos.servicos.buscarIdsPorLancamentos(aprovados),
    );
  }

  Future<DadosTelaInicio> _inicio(
    ContagemLancamentos contagem,
    _Cadastros cadastros,
    List<UsuarioCampo> usuarios,
    List<PessoaEquipe> pessoas,
    DateTime hoje,
  ) async {
    final nomes = NomesDoCampo(
      talhoes: cadastros.talhoes,
      operacoes: cadastros.operacoes,
      aplicadores: cadastros.aplicadores,
      insumos: cadastros.insumos,
      pessoas: pessoas,
      usuarios: {
        for (final u in usuarios)
          if (u.id != null) u.id!: u.nome,
      },
    );
    final esperando = contagem.pendentes == 0
        ? const <LancamentoCampo>[]
        : await campo.listarLancamentos(
            situacao: SituacaoLancamento.pendente,
            limite: 5,
            maisAntigosPrimeiro: true,
          );
    final estoque = await _consultas.consultarEstoque(agora: hoje);
    final ultimas = await _consultas.consultarUltimas();
    final copia = await copiaDosDados(hoje);

    final consulta = ConsultaServicos.dosRepositorios(_repos);
    final semana = periodoEstaSemana(hoje);
    final filtro = FiltroServicos(de: semana.de, ate: semana.ate);
    return DadosTelaInicio(
      pendentesCampo: contagem.pendentes,
      pendentes: [
        for (final l in esperando)
          (
            id: l.id!,
            data: l.data,
            trabalho: nomes.trabalho(l),
            talhoes: nomesResumidos(nomes.nomesDosTalhoes(l)),
            autor: nomes.autor(l),
          ),
      ],
      paraRepor: [
        for (final item in estoque.itens)
          if (item.situacao == SituacaoEstoque.faltaRepor ||
              item.situacao == SituacaoEstoque.estoqueBaixo)
            item,
      ],
      ultimas: ultimas,
      servicosSemana: await calcularAndamentoTalhoes(
        consulta: consulta,
        servicosFiltrados: await consulta.listar(filtro),
        operacoes: cadastros.operacoes,
        talhoesPorId: _porId(cadastros.talhoes),
        filtro: filtro,
        hoje: hoje,
      ),
      // Numa fazenda que acabou de começar ainda não há o que perder.
      copiaAtrasada: copia.atrasada && ultimas.isNotEmpty ? copia : null,
      gastos: await gastos.paraResolver(),
      guardado: await guardado?.conferir(),
    );
  }

  Future<DadosTelaServicos> _servicos(
    Map<String, String> q,
    _Cadastros cadastros,
    List<PessoaEquipe> pessoas,
    DateTime hoje,
    int pagina,
  ) async {
    final filtro = lerFiltroServicos(q, hoje: hoje);
    final consulta = ConsultaServicos.dosRepositorios(_repos);
    final servicos = await consulta.listar(filtro);
    final talhoes = _porId(cadastros.talhoes);
    final porId = {
      for (final p in pessoas)
        if (p.id != null) p.id!: p,
    };
    return DadosTelaServicos(
      filtro: filtro,
      hoje: hoje,
      operacoes: cadastros.operacoes,
      talhoes: cadastros.talhoes,
      pessoas: pessoas,
      porPessoa: _producaoPorPessoa(servicos, porId),
      andamentoTalhoes: await calcularAndamentoTalhoes(
        consulta: consulta,
        servicosFiltrados: servicos,
        operacoes: cadastros.operacoes,
        talhoesPorId: talhoes,
        filtro: filtro,
        hoje: hoje,
      ),
      porSemana: _producaoPorSemana(servicos),
      servicos: servicos,
      pessoasPorId: porId,
      talhoesPorId: talhoes,
      pagina: pagina,
    );
  }

  /// Se a folha abre para quem está vendo, e o que falta quando não abre.
  /// Perguntar conta como uso dela.
  EstadoTelaFolha _estadoDaFolha(UsuarioCampo? logado, String? sessao) {
    if (!online) {
      return EstadoTelaFolha.soOnline;
    }
    if (!ehDonoDaFazenda(logado, dono)) {
      return EstadoTelaFolha.soDono;
    }
    if (!acoesFolha.ligada) {
      return EstadoTelaFolha.desligada;
    }
    return acoesFolha.aberta(sessao)
        ? EstadoTelaFolha.aberta
        : EstadoTelaFolha.fechada;
  }

  Future<DadosTelaFolha> _folha(
    UsuarioCampo? logado,
    String? sessao,
    Map<String, String> q,
  ) async {
    final estado = _estadoDaFolha(logado, sessao);
    if (estado != EstadoTelaFolha.aberta) {
      return DadosTelaFolha(
        estado: estado,
        dono: dono,
        motivoDesligada: acoesFolha.motivoDesligada,
      );
    }
    final token = q['previa'];
    return DadosTelaFolha(
      estado: EstadoTelaFolha.aberta,
      dados: await acoesFolha.carregar(),
      mesPedido: q['mes'],
      anoPedido: q['ano'],
      funcionarioPedido: q['func'],
      ver: q['ver'],
      previa: acoesFolha.previa(token, sessao),
      previaToken: token,
    );
  }

  Future<DadosTelaCorrecoes> _correcoes(
    Map<String, String> q,
    int pagina,
  ) async {
    final tipo =
        TipoRegistroCorrecao.deCodigo(q['tipo']) ??
        TipoRegistroCorrecao.naOrdemDaTela.first;
    final id = int.tryParse(q['id'] ?? '');
    final token = q['previa'];
    final previa = acoesCorrecoes.buscarPrevia(token);
    final pediuRegistro = previa == null && id != null && id > 0;
    final registro = pediuRegistro
        ? await acoesCorrecoes.buscarRegistro(tipo, id)
        : null;
    return DadosTelaCorrecoes(
      tipo: previa?.tipo ?? tipo,
      limiteChuvaHoras: parametros().limiteChuvaHoras,
      lista: previa == null && registro == null
          ? await acoesCorrecoes.listar(tipo, pagina: pagina)
          : const PaginaCorrecoes.vazia(),
      registro: registro,
      naoAchou: pediuRegistro && registro == null,
      previaToken: token,
      previa: previa,
      conferenciaExclusao: registro != null && q['acao'] == 'excluir'
          ? await acoesCorrecoes.conferirExclusao(tipo, id!)
          : null,
    );
  }
}

Map<int, T> _porId<T extends Entidade>(Iterable<T> itens) => {
  for (final item in itens)
    if (item.id != null) item.id!: item,
};

class _Producao {
  double total = 0;
  final Set<DateTime> dias = {};
  int servicos = 0;
  int semQuantidade = 0;
}

List<ProducaoPorPessoa> _producaoPorPessoa(
  List<Servico> servicos,
  Map<int, PessoaEquipe> pessoasPorId,
) {
  final agrupado = <({int pessoaId, String? unidade}), _Producao>{};
  for (final s in servicos) {
    final unidade = s.unidadeProducao ?? s.operacao.unidadeProducao;
    final dia = DateTime(s.data.year, s.data.month, s.data.day);
    for (final sp in s.pessoas) {
      final acc = agrupado.putIfAbsent((
        pessoaId: sp.pessoaId,
        unidade: unidade,
      ), _Producao.new);
      acc.servicos++;
      acc.dias.add(dia);
      final q = sp.quantidade;
      if (q == null) {
        acc.semQuantidade++;
      } else {
        acc.total += q;
      }
    }
  }
  return [
    for (final MapEntry(:key, :value) in agrupado.entries)
      if (pessoasPorId[key.pessoaId] case final pessoa?)
        ProducaoPorPessoa(
          pessoa: pessoa,
          unidade: key.unidade,
          total: value.total,
          dias: value.dias.length,
          servicos: value.servicos,
          semQuantidade: value.semQuantidade,
        ),
  ]..sort((a, b) {
    final porNome = a.pessoa.nome.toLowerCase().compareTo(
      b.pessoa.nome.toLowerCase(),
    );
    return porNome != 0
        ? porNome
        : (a.unidade ?? '').compareTo(b.unidade ?? '');
  });
}

List<TotalSemana> _producaoPorSemana(List<Servico> servicos) {
  final agrupado = <({DateTime semana, String? unidade}), double>{};
  for (final s in servicos) {
    final total = s.totalProducao;
    if (total == null) {
      continue;
    }
    final chave = (
      semana: DateTime(
        s.data.year,
        s.data.month,
        s.data.day - (s.data.weekday - DateTime.monday),
      ),
      unidade: s.unidadeProducao ?? s.operacao.unidadeProducao,
    );
    agrupado[chave] = (agrupado[chave] ?? 0) + total;
  }
  return [
    for (final MapEntry(:key, :value) in agrupado.entries)
      TotalSemana(semana: key.semana, unidade: key.unidade, total: value),
  ]..sort((a, b) {
    final porSemana = a.semana.compareTo(b.semana);
    return porSemana != 0
        ? porSemana
        : (a.unidade ?? '').compareTo(b.unidade ?? '');
  });
}
