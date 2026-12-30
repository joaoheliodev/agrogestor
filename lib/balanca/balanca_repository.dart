import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/entidade.dart';

/// A soma de um punhado de pesagens.
typedef SomaDaBalanca = ({
  int pesagens,
  int pessoas,
  double quilos,
  double alqueires,
});

/// Um arquivo da balança que foi guardado.
class ImportacaoBalanca extends Entidade {
  /// O serviço escolhido para o arquivo todo. Nulo se ele saiu do cadastro.
  final int? operacaoId;
  final DateTime primeiroDia;
  final DateTime ultimoDia;

  /// O que está na conta. Num arquivo desfeito, o que estava.
  SomaDaBalanca soma;
  final String por;
  final DateTime quando;
  String? desfeitaPor;
  DateTime? desfeitaEm;

  ImportacaoBalanca({
    required this.operacaoId,
    required this.primeiroDia,
    required this.ultimoDia,
    required this.soma,
    required this.por,
    required this.quando,
    this.desfeitaPor,
    this.desfeitaEm,
    super.id,
  });

  bool get desfeita => desfeitaEm != null;
}

/// Uma pesagem guardada: o que a balança escreveu, de quem é e em que talhão
/// e serviço entrou.
class PesagemGuardada {
  final int? id;
  final Pesagem pesagem;

  /// Quanto pesa 1 alqueire na conta desta pesagem. É o que a balança
  /// escreveu, até alguém corrigir.
  final double pesoAlqueireKg;
  final double alqueires;
  final int pessoaId;

  /// Só fica nulo em pesagem fora da conta, quando o talhão sai do cadastro.
  final int? talhaoId;

  /// Se entra na colheita. Fora da conta, continua guardada com o [motivo].
  final bool naConta;

  /// O serviço em que entrou.
  final int? servicoId;

  /// Por que foi mudada ou ficou fora da conta, e quem fez isso.
  final String? motivo;
  final String? mudadaPor;

  const PesagemGuardada({
    this.id,
    required this.pesagem,
    required this.pesoAlqueireKg,
    required this.alqueires,
    required this.pessoaId,
    required this.talhaoId,
    this.naConta = true,
    this.servicoId,
    this.motivo,
    this.mudadaPor,
  });

  /// Esta pesagem com o que vier preenchido no lugar do que tinha.
  PesagemGuardada com({
    int? id,
    double? pesoAlqueireKg,
    double? alqueires,
    int? pessoaId,
    int? talhaoId,
    bool? naConta,
    int? servicoId,
    String? motivo,
    String? mudadaPor,
  }) {
    final conta = naConta ?? this.naConta;
    return PesagemGuardada(
      id: id ?? this.id,
      pesagem: pesagem,
      pesoAlqueireKg: pesoAlqueireKg ?? this.pesoAlqueireKg,
      alqueires: alqueires ?? this.alqueires,
      pessoaId: pessoaId ?? this.pessoaId,
      talhaoId: talhaoId ?? this.talhaoId,
      naConta: conta,
      servicoId: conta ? servicoId ?? this.servicoId : null,
      motivo: motivo ?? this.motivo,
      mudadaPor: mudadaPor ?? this.mudadaPor,
    );
  }
}

/// Onde ficam os arquivos da balança, as pesagens e quem é quem.
///
/// Só guarda. As regras são do `BalancaService`, que junta o que ele grava
/// aqui, nos serviços e na equipe em um `Repositorios.juntos`.
abstract interface class BalancaRepository {
  /// Quem é cada nome da balança, do jeito que ela escreve.
  Future<Map<PessoaNaBalanca, int>> pessoasLigadas();

  Future<Map<TalhaoNaBalanca, int>> talhoesLigados();

  /// Guarda quem é quem para os próximos arquivos, no lugar do que havia.
  Future<void> ligar({
    Map<PessoaNaBalanca, int> pessoas = const {},
    Map<TalhaoNaBalanca, int> talhoes = const {},
  });

  /// Das pesagens com essas [chaves], as que já estão guardadas.
  Future<Map<ChaveDaPesagem, Pesagem>> jaGuardadas(
    Iterable<ChaveDaPesagem> chaves,
  );

  /// Grava o arquivo, novo ou mudado, sem as pesagens.
  Future<void> salvar(ImportacaoBalanca importacao);

  /// Grava as pesagens novas de um arquivo. Recusa se alguma já existe.
  Future<void> incluirPesagens(
    int importacaoId,
    List<PesagemGuardada> pesagens,
  );

  /// Grava de quem é, o talhão, o peso do alqueire, o serviço e o motivo de
  /// cada pesagem.
  Future<void> mudarPesagens(List<PesagemGuardada> mudadas);

  Future<void> apagarPesagens(int importacaoId);

  /// Os arquivos, do mais novo para o mais antigo, desfeitos inclusive.
  Future<List<ImportacaoBalanca>> importacoes({
    required int limite,
    int pular = 0,
  });

  Future<int> contarImportacoes();

  Future<ImportacaoBalanca?> buscar(int id);

  /// As pesagens de um arquivo, na ordem em que foram feitas.
  Future<List<PesagemGuardada>> pesagens(int importacaoId);
}

/// Duas pessoas guardaram a mesma pesagem ao mesmo tempo.
DadoInvalidoException pesagemRepetida() => DadoInvalidoException(
  'arquivo',
  'alguém guardou estas mesmas pesagens agora há pouco; mande o arquivo de '
      'novo para ver o que falta',
);

/// Repositório em memória da balança, para a demonstração e os testes.
class BalancaRepositoryMemoria implements BalancaRepository {
  final _pessoas = <PessoaNaBalanca, int>{};
  final _talhoes = <TalhaoNaBalanca, int>{};
  final _importacoes = <int, ImportacaoBalanca>{};
  final _pesagens = <int, List<PesagemGuardada>>{};
  int _proximaPesagem = 1;

  @override
  Future<Map<PessoaNaBalanca, int>> pessoasLigadas() async => {..._pessoas};

  @override
  Future<Map<TalhaoNaBalanca, int>> talhoesLigados() async => {..._talhoes};

  @override
  Future<void> ligar({
    Map<PessoaNaBalanca, int> pessoas = const {},
    Map<TalhaoNaBalanca, int> talhoes = const {},
  }) async {
    _pessoas.addAll(pessoas);
    _talhoes.addAll(talhoes);
  }

  @override
  Future<Map<ChaveDaPesagem, Pesagem>> jaGuardadas(
    Iterable<ChaveDaPesagem> chaves,
  ) async {
    final procuradas = chaves.toSet();
    return {
      for (final lista in _pesagens.values)
        for (final PesagemGuardada(:pesagem) in lista)
          if (procuradas.contains(pesagem.chave)) pesagem.chave: pesagem,
    };
  }

  @override
  Future<void> salvar(ImportacaoBalanca importacao) async {
    if (importacao.id == null) {
      importacao.definirId(_importacoes.length + 1);
    }
    _importacoes[importacao.id!] = importacao;
  }

  @override
  Future<void> incluirPesagens(
    int importacaoId,
    List<PesagemGuardada> pesagens,
  ) async {
    final repetidas = await jaGuardadas(pesagens.map((p) => p.pesagem.chave));
    if (repetidas.isNotEmpty) {
      throw pesagemRepetida();
    }
    _pesagens[importacaoId] = [
      for (final p in pesagens) p.com(id: _proximaPesagem++),
    ];
  }

  @override
  Future<void> mudarPesagens(List<PesagemGuardada> mudadas) async {
    final porId = {for (final p in mudadas) p.id: p};
    for (final lista in _pesagens.values) {
      for (final (i, p) in lista.indexed) {
        lista[i] = porId[p.id] ?? p;
      }
    }
  }

  @override
  Future<void> apagarPesagens(int importacaoId) async {
    _pesagens.remove(importacaoId);
  }

  @override
  Future<List<ImportacaoBalanca>> importacoes({
    required int limite,
    int pular = 0,
  }) async =>
      _importacoes.values.toList().reversed.skip(pular).take(limite).toList();

  @override
  Future<int> contarImportacoes() async => _importacoes.length;

  @override
  Future<ImportacaoBalanca?> buscar(int id) async => _importacoes[id];

  @override
  Future<List<PesagemGuardada>> pesagens(int importacaoId) async =>
      [...?_pesagens[importacaoId]]..sort(
        (a, b) => switch (a.pesagem.quando.compareTo(b.pesagem.quando)) {
          0 => a.pesagem.numero.compareTo(b.pesagem.numero),
          final ordem => ordem,
        },
      );
}
