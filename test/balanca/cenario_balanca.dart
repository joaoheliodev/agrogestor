import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/balanca/balanca_repository.dart';
import 'package:caderno_fazenda/balanca/balanca_service.dart';
import 'package:caderno_fazenda/balanca/previa_balanca.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

import '../colheita/cenario_colheita.dart';

/// A fazenda dos arquivos de exemplo, no ano [ano]: quem está neles e os cinco
/// talhões. Hoje é 20 de agosto, e a balança ainda não conhece ninguém.
class CenarioBalanca {
  final Repositorios repos;
  final int ano;

  /// Vai no fim de cada nome, para os testes que dividem um banco só.
  final String sufixo;
  final GastosFalsos gastos;
  final ColheitaService colheita;
  final BalancaService balanca;
  final Operacao manual;
  final Map<String, PessoaEquipe> pessoas;

  /// Na chave, o "Usuario" da balança.
  final Map<String, Talhao> talhoes;

  CenarioBalanca._({
    required this.repos,
    required this.ano,
    required this.sufixo,
    required this.gastos,
    required this.colheita,
    required this.balanca,
    required this.manual,
    required this.pessoas,
    required this.talhoes,
  });

  /// O cenário [c] visto por outra pessoa, que usa os [repos] dela.
  factory CenarioBalanca.com(CenarioBalanca c, Repositorios repos) =>
      CenarioBalanca._(
        repos: repos,
        ano: c.ano,
        sufixo: c.sufixo,
        gastos: c.gastos,
        colheita: ColheitaService(
          repos,
          gastos: c.gastos,
          agora: _agora(c.ano),
        ),
        balanca: BalancaService(repos, agora: _agora(c.ano)),
        manual: c.manual,
        pessoas: c.pessoas,
        talhoes: c.talhoes,
      );

  static DateTime Function() _agora(int ano) =>
      () => DateTime.utc(ano, 8, 20, 15);

  static Future<CenarioBalanca> criar(
    Repositorios repos, {
    int ano = 2026,
    String sufixo = '',
  }) async {
    Future<Area> area(String nome) =>
        repos.areas.salvar(Area(nome: '$nome$sufixo'));
    final boaVista = await area('Boa Vista');
    final sede = await area('Sede');
    Future<Talhao> talhao(String nome, Area area) => repos.talhoes.salvar(
      Talhao(nome: '$nome$sufixo', hectares: 2, area: area),
    );
    final gastos = GastosFalsos();
    return CenarioBalanca._(
      repos: repos,
      ano: ano,
      sufixo: sufixo,
      gastos: gastos,
      colheita: ColheitaService(repos, gastos: gastos, agora: _agora(ano)),
      balanca: BalancaService(repos, agora: _agora(ano)),
      manual: await repos.operacoes.salvar(
        Operacao(
          descricao: 'Colheita manual$sufixo',
          categoria: 'Colheita',
          usaInsumo: false,
          equipamento: UsoEquipamento.nao,
          unidadeProducao: unidadeColheita,
        ),
      ),
      pessoas: {
        for (final nome in [
          'Fulano',
          'Beltrano',
          'Ciclana',
          'José Teste',
          'Maria Exemplo',
          'Sicrano',
          'Conceição',
        ])
          nome: await repos.pessoas.salvar(
            PessoaEquipe(
              nome: '$nome$sufixo',
              vinculo: VinculoPessoa.temporario,
            ),
          ),
      },
      talhoes: {
        'Usuario 3': await talhao('Jabuticaba', boaVista),
        'Usuario 4': await talhao('7 (sete) Cima', boaVista),
        'Usuario 5': await talhao('7 (sete) Baixo', boaVista),
        'Usuario 12': await talhao('Morro 12', sede),
        'Usuario 20': await talhao('Laranjeira', sede),
      },
    );
  }

  DateTime dia(int mes, int dia) => DateTime(ano, mes, dia);

  /// O [nome] de alguém que ainda não está na equipe. O sufixo vai em letras:
  /// número comprido no nome parece telefone.
  String nomeNovo(String nome) =>
      nome +
      sufixo.replaceAllMapped(
        RegExp(r'\d'),
        (m) => 'abcdefghij'[int.parse(m[0]!)],
      );

  /// O arquivo de exemplo no ano deste cenário.
  late final exemplo = doAno(_ler('exemplo_balanca.csv'));

  /// O mesmo arquivo exportado mais tarde, com quatro pesagens novas.
  late final exemplo2 = doAno(_ler('exemplo_balanca_2.csv'));

  static ArquivoBalanca _ler(String nome) => lerArquivoBalanca(
    latin1.decode(File('test/balanca/$nome').readAsBytesSync()),
  );

  ArquivoBalanca doAno(ArquivoBalanca arquivo) => ArquivoBalanca(
    pesagens: [
      for (final p in arquivo.pesagens)
        mudar(
          p,
          quando: p.quando.copyWith(year: ano),
          sufixo: sufixo,
        ),
    ],
    recusadas: arquivo.recusadas,
  );

  /// A mesma pesagem, com o que vier preenchido trocado.
  Pesagem mudar(
    Pesagem p, {
    int? linha,
    DateTime? quando,
    int? numero,
    String? codigo,
    String? nome,
    String? usuario,
    String? talhao,
    double? liquido,
    double? peso,
    String sufixo = '',
  }) => Pesagem(
    linha: linha ?? p.linha,
    quando: quando ?? p.quando,
    numero: numero ?? p.numero,
    codigoPessoa: codigo ?? p.codigoPessoa,
    nomePessoa: '${nome ?? p.nomePessoa}$sufixo',
    usuario: '${usuario ?? p.usuario}$sufixo',
    nomeTalhao: '${talhao ?? p.nomeTalhao}$sufixo',
    brutoKg: (liquido ?? p.liquidoKg) + p.taraKg,
    liquidoKg: liquido ?? p.liquidoKg,
    taraKg: p.taraKg,
    pesoAlqueireKg: peso ?? p.pesoAlqueireKg,
  );

  /// Um arquivo com pesagens inventadas de Fulano no talhão Morro 12, em
  /// agosto.
  ArquivoBalanca arquivo(
    List<({int dia, int numero, double quilos, double peso})> pesagens, {
    int? ano,
  }) {
    final modelo = _ler('exemplo_balanca.csv').pesagens[11];
    return ArquivoBalanca(
      pesagens: [
        for (final (i, p) in pesagens.indexed)
          mudar(
            modelo,
            linha: i + 1,
            quando: DateTime(ano ?? this.ano, 8, p.dia, 8, i),
            numero: p.numero,
            liquido: p.quilos,
            peso: p.peso,
            sufixo: sufixo,
          ),
      ],
      recusadas: const [],
    );
  }

  /// O que a secretária responde quando sabe tudo: cada nome é o do cadastro.
  Future<EscolhasDaBalanca> respostas(
    ArquivoBalanca arquivo, {
    Map<String, QuemE> pessoas = const {},
    Map<String, int?> talhoes = const {},
    Map<ColheitaDoDia, bool> eAMesma = const {},
    bool semAsRecusadas = false,
    bool conferi = false,
  }) async {
    EscolhasDaBalanca com({String? visto, String? avisos}) => EscolhasDaBalanca(
      operacaoId: manual.id,
      pessoas: {
        for (final p in arquivo.pesagens)
          p.pessoa: switch (_semSufixo(p.nomePessoa)) {
            final nome when pessoas.containsKey(nome) => pessoas[nome]!,
            final nome => QuemE.daEquipe(this.pessoas[nome]!.id!),
          },
      },
      talhoes: {
        for (final p in arquivo.pesagens)
          p.talhao: switch (_semSufixo(p.usuario)) {
            final usuario when talhoes.containsKey(usuario) => talhoes[usuario],
            final usuario => this.talhoes[usuario]!.id,
          },
      },
      eAMesma: eAMesma,
      semAsRecusadas: semAsRecusadas,
      visto: visto,
      conferi: avisos,
    );
    final previa = await balanca.previa(arquivo, com());
    return com(
      visto: previa.visto,
      avisos: conferi ? previa.vistoDosAvisos : null,
    );
  }

  String _semSufixo(String nome) =>
      nome.substring(0, nome.length - sufixo.length);

  /// Guarda o [arquivo] (ou o exemplo) com todo mundo ligado.
  Future<ArquivoGuardado> guardar([
    ArquivoBalanca? arquivo,
    EscolhasDaBalanca? escolhas,
  ]) async {
    final qual = arquivo ?? exemplo;
    return balanca.guardar(
      qual,
      escolhas ?? await respostas(qual),
      por: 'Secretária',
    );
  }

  Future<ArquivoAberto> abrir(int id) async => (await balanca.abrir(id))!;

  /// A pesagem de número [numero] do arquivo [id].
  Future<PesagemGuardada> pesagem(int id, int numero) async =>
      (await abrir(id)).pesagens.firstWhere((p) => p.pesagem.numero == numero);

  Future<int> corrigir(
    int id,
    List<int> numeros, {
    PessoaEquipe? pessoa,
    Talhao? talhao,
    double? peso,
    bool? naConta,
    String motivo = 'Trocaram o cartão',
    bool nosProximos = false,
    bool confirmado = false,
  }) async => balanca.corrigir(
    CorrecaoDaBalanca(
      importacaoId: id,
      marcadas: {
        for (final p in (await abrir(id)).pesagens)
          if (numeros.contains(p.pesagem.numero)) p.id!: retratoDaPesagem(p),
      },
      pessoaId: pessoa?.id,
      talhaoId: talhao?.id,
      pesoAlqueireKg: peso,
      naConta: naConta,
      motivo: motivo,
      nosProximos: nosProximos,
    ),
    por: 'Secretária',
    confirmado: confirmado,
  );

  Future<ImportacaoBalanca> desfazer(int id) async =>
      balanca.desfazer(id, visto: (await abrir(id)).visto, por: 'Secretária');

  FiltroColheita get noAno => FiltroColheita(de: dia(1, 1), ate: dia(12, 31));

  /// O que a [nome] colheu em cada dia e talhão, da balança ou não.
  Future<List<LinhaColheita>> linhasDe(String nome) => repos.colheita.linhas(
    FiltroColheita(
      pessoaId: pessoas[nome]!.id,
      de: dia(1, 1),
      ate: dia(12, 31),
    ),
  );

  Future<int> medida(
    Talhao talhao, {
    double? peso,
    double? valor,
    DateTime? desde,
  }) => colheita.salvarMedidas([
    MedidaAlqueire(
      talhaoId: talhao.id!,
      valeDesde: desde ?? dia(1, 1),
      pesoKg: peso,
      valor: valor,
    ),
  ]);

  /// Anota à mão o que a [nome] colheu, em alqueires.
  Future<Servico> anotar(
    String nome,
    double alqueires, {
    required DateTime data,
    required Talhao talhao,
  }) => colheita.lancar(
    NovaColheita(
      data: data,
      talhaoId: talhao.id!,
      operacaoId: manual.id!,
      emQuilos: false,
      porPessoa: {pessoas[nome]!.id!: alqueires},
    ),
  );

  Future<PagamentoColheita> acertar(String nome, List<DateTime> dias) =>
      colheita.fecharAcerto(
        pessoaId: pessoas[nome]!.id!,
        dias: dias.toSet(),
        data: dia(8, 20),
        como: const ComoPagou(forma: FormaPagamentoColheita.dinheiro),
        por: 'Secretária',
      );
}
