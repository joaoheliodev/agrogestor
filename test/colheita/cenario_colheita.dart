import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/gastos_da_colheita.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// Os gastos da fazenda de mentira: guarda o que a colheita lançou.
class GastosFalsos implements GastosDaColheita {
  final descricoes = <int, String>{};
  final valores = <int, double>{};

  /// O que eles perguntam antes de lançar.
  List<String> avisos = const [];
  Exception? erroAoLancar;
  bool conferidoNoExtrato = false;

  @override
  Future<List<String>> conferir(List<GastoDaColheita> gastos) async => avisos;

  @override
  Future<void> lancar(
    List<GastoDaColheita> gastos, {
    required String por,
    bool confirmado = false,
  }) async {
    if (erroAoLancar case final erro?) {
      throw erro;
    }
    for (final g in gastos) {
      descricoes[g.pagamento.id!] = g.descricao;
      valores[g.pagamento.id!] = g.pagamento.valor;
    }
  }

  @override
  Future<void> cancelar(
    Iterable<int> pagamentoIds, {
    required String por,
  }) async {
    if (conferidoNoExtrato) {
      throw DadoInvalidoException('gasto', 'já foi conferido no extrato');
    }
    pagamentoIds
      ..forEach(descricoes.remove)
      ..forEach(valores.remove);
  }

  @override
  Future<Set<int>> lancados() async => descricoes.keys.toSet();
}

/// Uma fazenda pequena em plena colheita, no ano [ano]: dois talhões, três
/// pessoas e nenhum peso ou valor de alqueire ainda.
class CenarioColheita {
  final Repositorios repos;
  final int ano;
  final GastosFalsos gastos;
  final ColheitaService colheita;
  final Talhao baixada;
  final Talhao morro;
  final Operacao manual;
  final PessoaEquipe ana;
  final PessoaEquipe bento;
  final PessoaEquipe cida;

  CenarioColheita._({
    required this.repos,
    required this.ano,
    required this.gastos,
    required this.colheita,
    required this.baixada,
    required this.morro,
    required this.manual,
    required this.ana,
    required this.bento,
    required this.cida,
  });

  static Future<CenarioColheita> criar(
    Repositorios repos, {
    int ano = 2026,
    String sufixo = '',
  }) async {
    final area = await repos.areas.salvar(Area(nome: 'Sede$sufixo'));
    Future<Talhao> talhao(String nome) => repos.talhoes.salvar(
      Talhao(nome: '$nome$sufixo', hectares: 2, area: area),
    );
    Future<PessoaEquipe> pessoa(String nome) => repos.pessoas.salvar(
      PessoaEquipe(nome: '$nome$sufixo', vinculo: VinculoPessoa.temporario),
    );
    final gastos = GastosFalsos();
    return CenarioColheita._(
      repos: repos,
      ano: ano,
      gastos: gastos,
      // Hoje é 20 de julho, ao meio-dia em Brasília.
      colheita: ColheitaService(
        repos,
        gastos: gastos,
        agora: () => DateTime.utc(ano, 7, 20, 15),
      ),
      baixada: await talhao('Baixada'),
      morro: await talhao('Morro'),
      manual: await repos.operacoes.salvar(
        Operacao(
          descricao: 'Colheita manual$sufixo',
          categoria: 'Colheita',
          usaInsumo: false,
          equipamento: UsoEquipamento.nao,
          unidadeProducao: unidadeColheita,
        ),
      ),
      ana: await pessoa('Ana'),
      bento: await pessoa('Bento'),
      cida: await pessoa('Cida'),
    );
  }

  DateTime dia(int mes, int dia) => DateTime(ano, mes, dia);

  Future<int> medida(
    Talhao talhao, {
    double? peso,
    double? valor,
    DateTime? desde,
    bool confirmado = false,
  }) => colheita.salvarMedidas([
    MedidaAlqueire(
      talhaoId: talhao.id!,
      valeDesde: desde ?? dia(1, 1),
      pesoKg: peso,
      valor: valor,
    ),
  ], confirmado: confirmado);

  Future<Servico> lancar(
    Map<PessoaEquipe, double> quanto, {
    required DateTime data,
    Talhao? talhao,
    bool emQuilos = false,
    int? corrigindo,
    String? visto,
    bool confirmado = false,
  }) => colheita.lancar(
    NovaColheita(
      servicoId: corrigindo,
      visto: visto,
      data: data,
      talhaoId: (talhao ?? baixada).id!,
      operacaoId: manual.id!,
      emQuilos: emQuilos,
      porPessoa: {for (final q in quanto.entries) q.key.id!: q.value},
    ),
    confirmado: confirmado,
  );

  Future<PagamentoColheita> acertar(
    PessoaEquipe pessoa,
    Iterable<DateTime> dias, {
    ComoPagou como = const ComoPagou(forma: FormaPagamentoColheita.dinheiro),
    DateTime? data,
    double desconto = 0,
    double? totalVisto,
    bool confirmado = false,
  }) => colheita.fecharAcerto(
    pessoaId: pessoa.id!,
    dias: dias.toSet(),
    data: data ?? dia(7, 20),
    como: como,
    por: 'Secretária',
    desconto: desconto,
    totalVisto: totalVisto,
    confirmado: confirmado,
  );

  /// O que a tela de acertar a turma manda, com o que ela mostra agora de cada
  /// pessoa no ano inteiro ou de [de] a [ate].
  Future<List<PessoaDaTurma>> turma(
    Map<PessoaEquipe, ComoPagou> como, {
    DateTime? de,
    DateTime? ate,
  }) async => [
    for (final conta in ContaDaPessoa.doPeriodo(
      await colheita.contasEmAberto(),
      de ?? dia(1, 1),
      ate ?? dia(12, 31),
    ))
      for (final MapEntry(key: pessoa, value: como) in como.entries)
        if (conta.pessoa.id == pessoa.id)
          PessoaDaTurma(
            pessoaId: pessoa.id!,
            visto: retratoDaConta(conta),
            como: como,
          ),
  ];

  Future<List<PagamentoColheita>> acertarTurma(
    List<PessoaDaTurma> turma, {
    DateTime? de,
    DateTime? ate,
    DateTime? data,
    bool confirmado = false,
  }) => colheita.fecharTurma(
    turma,
    de: de ?? dia(1, 1),
    ate: ate ?? dia(12, 31),
    data: data ?? dia(7, 20),
    por: 'Secretária',
    confirmado: confirmado,
  );

  /// O recibo do [pagamento], lido de novo.
  Future<ReciboColheita> recibo(PagamentoColheita pagamento) async =>
      (await colheita.recibos([pagamento.id!])).single;

  Future<PagamentoColheita> adiantar(
    PessoaEquipe pessoa,
    double valor, {
    DateTime? data,
    bool confirmado = false,
  }) => colheita.adiantar(
    pessoaId: pessoa.id!,
    data: data ?? dia(7, 1),
    valor: valor,
    como: const ComoPagou(forma: FormaPagamentoColheita.dinheiro),
    por: 'Secretária',
    confirmado: confirmado,
  );
}
