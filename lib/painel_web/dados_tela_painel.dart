import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/fotos_campo.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/galpao/contagem_galpao.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/painel_web/moldura_painel.dart';
import 'package:caderno_fazenda/painel_web/nomes_do_campo.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_copia.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_correcoes.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe.dart';
import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_folha.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_inicio.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_parametros.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_preco.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_servicos.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';

/// O que vai no endereço para pedir todas as safras. Sem o parâmetro `safra`,
/// a tela abre na safra mais nova: a fazenda usa o sistema por anos, e somar
/// tudo em toda visita ficaria lento e pouco útil.
const todasAsSafras = 'todas';

/// Dados já carregados para desenhar qualquer tela do painel.
class DadosTelaPainel {
  final String abaAtiva;

  /// Nome do administrador logado (painel online); `null` no computador do
  /// escritório, onde o painel não tem login.
  final String? usuarioLogado;
  final ResultadoInicializacaoBanco statusBanco;
  final ParametrosOperacionais parametros;
  final String? mensagemOk;
  final String? mensagemErro;

  /// O dia de hoje na fazenda, para o título da tela Início.
  final DateTime? hoje;

  final List<Area> areas;
  final List<Talhao> talhoes;
  final List<Insumo> insumos;
  final List<Aplicador> aplicadores;
  final List<Operacao> operacoes;
  final List<String> safras;

  /// Safra escolhida, ou `null` para todas (veja [todasAsSafras]).
  final String? filtroSafra;
  final int? filtroAreaId;
  final int? filtroTalhaoId;
  final int? filtroInsumoId;

  /// A medida do produto escolhido no Estoque (`L` ou `kg`).
  final String? filtroMedida;
  final int? filtroAplicacaoId;
  final bool filtroApenasAlertas;

  /// O Histórico mostra as mudanças que vieram antes desta.
  final int? mudancasAntesDe;

  /// Página da lista (a primeira é 1).
  final int pagina;

  /// O tipo escolhido dentro de Cadastros (`ver=talhoes`).
  final String? ver;

  /// O servidor achou um valor fora do comum e pediu para conferir: a tela
  /// mostra a caixa "Conferi".
  final bool pedirConferencia;

  /// O mesmo, mas para um lançamento do celular na tela Aprovações.
  final int? conferirLancamento;

  final ResumoEstoque? estoque;

  /// As contagens do produto que a pessoa está contando no Estoque, da mais
  /// nova para a mais antiga. Nula quando ela não está contando.
  final List<ContagemConferida>? contagensDoProduto;
  final List<ConsumoTalhaoSafra>? consumoTalhaoSafra;
  final DadosTelaPreco? preco;
  final RelatorioDesperdicio? desperdicio;
  final HistoricoFazenda? historico;

  final String filtroSituacaoCampo;
  final List<LancamentoCampo> lancamentosCampo;
  final Map<int, List<FotoCampo>> fotosCampo;
  final Map<int, SugestaoAprovacao> sugestoesCampo;

  /// Peso e valor do alqueire de cada talhão, para aprovar a colheita.
  final List<MedidaAlqueire> medidasAlqueire;
  final ContagemLancamentos contagemCampo;
  final List<UsuarioCampo> usuariosCampo;
  final bool ajudaAtiva;
  final TelaGastos? gastos;
  final DadosTelaCorrecoes? correcoes;
  final DadosTelaParametros? parametrosTela;
  final DadosTelaEquipe? equipe;
  final DadosTelaFolha? folha;
  final DadosTelaInicio? inicio;
  final DadosTelaServicos? servicosTela;

  /// A parte aberta da tela Colheita.
  final ParteDaColheita? colheita;
  final DadosTelaCopia? copia;
  final ResumoGuardado? guardado;
  final List<PessoaEquipe> pessoasEquipe;
  final Map<int, int> servicosPorLancamento;

  /// Painel na internet, com login.
  final bool online;

  /// Mostra a aba Folha no menu (só para o dono, online).
  final bool mostrarFolha;

  const DadosTelaPainel({
    required this.abaAtiva,
    this.usuarioLogado,
    required this.statusBanco,
    required this.parametros,
    required this.areas,
    required this.talhoes,
    required this.insumos,
    required this.aplicadores,
    required this.operacoes,
    this.safras = const [],
    this.mensagemOk,
    this.mensagemErro,
    this.hoje,
    this.filtroSafra,
    this.filtroAreaId,
    this.filtroTalhaoId,
    this.filtroInsumoId,
    this.filtroMedida,
    this.filtroAplicacaoId,
    this.filtroApenasAlertas = false,
    this.mudancasAntesDe,
    this.pagina = 1,
    this.ver,
    this.pedirConferencia = false,
    this.conferirLancamento,
    this.estoque,
    this.contagensDoProduto,
    this.consumoTalhaoSafra,
    this.preco,
    this.desperdicio,
    this.historico,
    this.filtroSituacaoCampo = 'pendente',
    this.lancamentosCampo = const [],
    this.fotosCampo = const {},
    this.sugestoesCampo = const {},
    this.medidasAlqueire = const [],
    this.contagemCampo = (pendentes: 0, aprovados: 0, recusados: 0),
    this.usuariosCampo = const [],
    this.ajudaAtiva = false,
    this.gastos,
    this.correcoes,
    this.parametrosTela,
    this.equipe,
    this.folha,
    this.inicio,
    this.servicosTela,
    this.colheita,
    this.copia,
    this.guardado,
    this.pessoasEquipe = const [],
    this.servicosPorLancamento = const {},
    this.online = false,
    this.mostrarFolha = false,
  });

  ContextoMenu get menu => (
    usuarioLogado: usuarioLogado,
    pendentesCampo: contagemCampo.pendentes,
    mostrarFolha: mostrarFolha,
  );

  NomesDoCampo get nomesDoCampo => NomesDoCampo(
    talhoes: talhoes,
    operacoes: operacoes,
    aplicadores: aplicadores,
    insumos: insumos,
    pessoas: pessoasEquipe,
    usuarios: {
      for (final u in usuariosCampo)
        if (u.id != null) u.id!: u.nome,
    },
  );

  /// Os filtros do Histórico, para os links de página não perderem a escolha.
  Map<String, String?> get filtrosDoHistorico => {
    'safra': filtroSafra ?? todasAsSafras,
    'talhao_id': filtroTalhaoId?.toString(),
    'insumo_id': filtroInsumoId?.toString(),
    'alertas': filtroApenasAlertas ? '1' : null,
  };
}

/// O campo "Safra" dos filtros, com a escolhida marcada.
String campoSafra(DadosTelaPainel dados, {required String id}) {
  final buffer = StringBuffer('''
  <div class="cc-field">
    <label class="cc-label" for="$id">Safra</label>
    <select id="$id" class="cc-select" name="safra">
''');
  final escolhida = dados.filtroSafra;
  escreverOpcoes(
    buffer,
    [
      if (escolhida != null && !dados.safras.contains(escolhida)) escolhida,
      ...dados.safras,
    ],
    valor: (s) => s,
    texto: (s) => s,
    escolhida: escolhida,
  );
  buffer.write(
    '<option value="$todasAsSafras"${escolhida == null ? ' selected' : ''}>Todas</option>'
    '</select></div>',
  );
  return buffer.toString();
}
