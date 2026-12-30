import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/balanca/balanca_repository.dart';
import 'package:caderno_fazenda/balanca/contas_balanca.dart';
import 'package:caderno_fazenda/balanca/nomes_parecidos.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/temporarios.dart';
import 'package:caderno_fazenda/logica/limites_de_bom_senso.dart';
import 'package:caderno_fazenda/logica/retrato.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// Quem é uma pessoa da balança: alguém da equipe, alguém que vai ser
/// cadastrado agora ou ninguém, por enquanto.
class QuemE {
  final int? pessoaId;
  final String? nomeNovo;

  const QuemE.daEquipe(int this.pessoaId) : nomeNovo = null;
  const QuemE.nova(String this.nomeNovo) : pessoaId = null;
  const QuemE.deFora() : pessoaId = null, nomeNovo = null;

  bool get deFora => pessoaId == null && nomeNovo == null;
}

/// O que uma pessoa colheu em um dia e talhão.
typedef ColheitaDoDia = ({int pessoaId, int talhaoId, DateTime dia});

/// O que a secretária respondeu na prévia. O que não está aqui, falta
/// responder.
class EscolhasDaBalanca {
  final int? operacaoId;
  final Map<PessoaNaBalanca, QuemE> pessoas;

  /// Nulo deixa o talhão de fora, por enquanto.
  final Map<TalhaoNaBalanca, int?> talhoes;

  /// Do que já estava anotado à mão ou no celular: `true` é a mesma colheita
  /// da balança, e `false` é outra, para somar.
  final Map<ColheitaDoDia, bool> eAMesma;
  final bool semAsRecusadas;

  /// O [PreviaBalanca.visto] que a tela tinha.
  final String? visto;

  /// O [PreviaBalanca.vistoDosAvisos] que a pessoa conferiu.
  final String? conferi;

  const EscolhasDaBalanca({
    this.operacaoId,
    this.pessoas = const {},
    this.talhoes = const {},
    this.eAMesma = const {},
    this.semAsRecusadas = false,
    this.visto,
    this.conferi,
  });
}

/// Uma pessoa da balança na prévia.
class PessoaNaPrevia {
  final PessoaNaBalanca nome;
  final SomaDaBalanca soma;

  /// Nulo enquanto falta dizer.
  final QuemE? quem;

  /// Já era conhecida, de outro arquivo.
  final bool conhecida;

  /// Por que a escolha não serve.
  final String? problema;

  /// Quem pode ser, do mais parecido para o menos.
  final List<PessoaEquipe> parecidas;

  const PessoaNaPrevia({
    required this.nome,
    required this.soma,
    required this.quem,
    required this.conhecida,
    required this.problema,
    required this.parecidas,
  });

  bool get resolvida => quem != null && problema == null;
}

/// Um talhão da balança na prévia.
class TalhaoNaPrevia {
  final TalhaoNaBalanca nome;
  final SomaDaBalanca soma;
  final int? talhaoId;
  final bool deFora;

  /// Já era conhecido, de outro arquivo.
  final bool conhecido;
  final List<Talhao> parecidos;

  /// Os talhões que ficam com este nome quando a balança corta, se houver mais
  /// de um. O da outra vez pode não ser o de agora: a tela pergunta sempre.
  final List<Talhao> cortadosIguais;

  const TalhaoNaPrevia({
    required this.nome,
    required this.soma,
    required this.talhaoId,
    required this.deFora,
    required this.conhecido,
    required this.parecidos,
    required this.cortadosIguais,
  });

  bool get resolvido => deFora || talhaoId != null;
}

/// Uma pesagem que já estava guardada e voltou com outros dados.
typedef PesagemDiferente = ({Pesagem noArquivo, Pesagem guardada});

/// Alguém que já tinha colheita anotada, à mão ou no celular, no mesmo dia e
/// talhão da balança.
class ColheitaRepetida {
  final ColheitaDoDia qual;
  final SomaDaBalanca naBalanca;
  final List<ProducaoPessoa> anotadas;

  /// `true` para a mesma, `false` para outra, nulo enquanto falta responder.
  final bool? eAMesma;

  const ColheitaRepetida({
    required this.qual,
    required this.naBalanca,
    required this.anotadas,
    required this.eAMesma,
  });
}

/// Uma pesagem com a pessoa e o talhão já escolhidos.
typedef PesagemEscolhida = ({Pesagem pesagem, QuemE quem, int talhaoId});

/// O que tem em um arquivo e o que falta responder para guardar.
class PreviaBalanca {
  /// As pesagens que ainda não estão guardadas.
  final List<Pesagem> novas;

  /// Quantas já estavam, iguais.
  final int jaGuardadas;

  /// Não são trocadas: a tela só mostra.
  final List<PesagemDiferente> diferentes;
  final List<LinhaRecusada> recusadas;
  final List<PessoaNaPrevia> pessoas;
  final List<TalhaoNaPrevia> talhoes;

  /// As pesagens que entram com o que já foi escolhido.
  final List<PesagemEscolhida> escolhidas;
  final List<ColheitaRepetida> repetidas;

  /// O que é possível, mas quase sempre é engano.
  final List<String> avisos;

  /// O último arquivo guardado foi de outra colheita: os códigos da balança
  /// podem ter mudado de dono.
  final bool outraColheita;

  const PreviaBalanca({
    required this.novas,
    required this.jaGuardadas,
    required this.diferentes,
    required this.recusadas,
    required this.pessoas,
    required this.talhoes,
    required this.escolhidas,
    required this.repetidas,
    required this.avisos,
    required this.outraColheita,
  });

  /// Muda se alguém guardar ou desfizer pesagens deste arquivo enquanto a tela
  /// está aberta.
  String get visto => retrato([for (final p in novas) p.linha]);

  String get vistoDosAvisos => retrato(avisos);
}

Map<K, List<Pesagem>> _agrupar<K>(
  Iterable<Pesagem> pesagens,
  K Function(Pesagem p) por,
) {
  final grupos = <K, List<Pesagem>>{};
  for (final p in pesagens) {
    grupos.putIfAbsent(por(p), () => []).add(p);
  }
  return grupos;
}

/// Os dias das [pesagens], em ordem.
List<DateTime> diasDe(Iterable<Pesagem> pesagens) =>
    {for (final p in pesagens) p.dia}.toList()..sort();

/// Quem é cada pessoa das pesagens [novas]: o que foi escolhido agora ou o que
/// já se sabia ([ligadas]).
///
/// O que já se sabia só vale para quem ainda não foi embora. Na outra
/// colheita, o mesmo código com o mesmo nome pode ser de outra pessoa.
List<PessoaNaPrevia> resolverPessoas(
  List<Pesagem> novas, {
  required Map<PessoaNaBalanca, QuemE> escolhas,
  required Map<PessoaNaBalanca, int> ligadas,
  required List<PessoaEquipe> equipe,
}) {
  final porId = {for (final p in equipe) p.id!: p};
  final nomesDaEquipe = {for (final p in equipe) normalizar(p.nome)};
  final nomesNovos = [
    for (final q in escolhas.values)
      if (q.nomeNovo case final nome?) normalizar(nome),
  ];

  String? problema(String? nomeNovo) {
    if (nomeNovo == null) {
      return null;
    }
    final nome = normalizar(nomeNovo);
    if (!Temporarios.pareceNome(nomeNovo) || nomeNovo.length > 80) {
      return 'Escreva só o nome, sem telefone nem documento.';
    }
    if (nomesDaEquipe.contains(nome)) {
      return 'Já tem alguém com esse nome na equipe. Escolha na lista, ou '
          'escreva também o sobrenome.';
    }
    if (nomesNovos.where((n) => n == nome).length > 1) {
      return 'Duas pessoas ficaram com esse nome. Escreva o sobrenome ou o '
          'apelido de cada uma.';
    }
    return null;
  }

  PessoaNaPrevia resolver(PessoaNaBalanca nome, List<Pesagem> delas) {
    final antes = porId[ligadas[nome]];
    final conhecida = antes != null && antes.estavaNoDia(diasDe(delas).last);
    final quem = switch (escolhas[nome]) {
      QuemE(:final pessoaId?) when !porId.containsKey(pessoaId) => null,
      null when conhecida => QuemE.daEquipe(antes.id!),
      final escolha => escolha,
    };
    return PessoaNaPrevia(
      nome: nome,
      soma: somarPesagens(delas),
      quem: quem,
      conhecida: conhecida,
      problema: problema(quem?.nomeNovo),
      parecidas: {
        ?antes,
        ...parecidosCom(nome.nome, equipe, (p) => [p.nome]),
      }.toList(),
    );
  }

  return [
    for (final MapEntry(key: nome, value: delas) in _agrupar(
      novas,
      (p) => p.pessoa,
    ).entries)
      resolver(nome, delas),
  ]..sort((a, b) => _emOrdem(a.nome.nome, b.nome.nome));
}

int _emOrdem(String a, String b) => normalizar(a).compareTo(normalizar(b));

/// Em quantas letras a balança corta o nome do talhão.
const _corteDoTalhao = 15;

/// Qual é cada talhão das pesagens [novas]: o que foi escolhido agora ou o que
/// já se sabia ([ligados]).
///
/// Um nome conhecido vale também com outro "Usuario", se até hoje foi sempre o
/// mesmo talhão.
List<TalhaoNaPrevia> resolverTalhoes(
  List<Pesagem> novas, {
  required Map<TalhaoNaBalanca, int?> escolhas,
  required Map<TalhaoNaBalanca, int> ligados,
  required List<Talhao> talhoes,
}) {
  final porId = {for (final t in talhoes) t.id!: t};
  final porNome = <String, Set<int>>{};
  for (final MapEntry(key: talhao, value: id) in ligados.entries) {
    porNome.putIfAbsent(talhao.nome, () => {}).add(id);
  }

  TalhaoNaPrevia resolver(TalhaoNaBalanca nome, List<Pesagem> dele) {
    final antes = porId[ligados[nome] ?? porNome[nome.nome]?.singleOrNull];
    final iguais = _cortadosIguais(nome.nome, talhoes);
    final conhecido = antes != null && iguais.isEmpty;
    final escolhido = escolhas.containsKey(nome)
        ? escolhas[nome]
        : conhecido
        ? antes.id
        : null;
    return TalhaoNaPrevia(
      nome: nome,
      soma: somarPesagens(dele),
      talhaoId: porId[escolhido]?.id,
      deFora: escolhas.containsKey(nome) && escolhido == null,
      conhecido: conhecido,
      parecidos: {
        ?antes,
        ...parecidosCom(nome.nome, talhoes, _nomesDoTalhao),
      }.toList(),
      cortadosIguais: iguais,
    );
  }

  return [
    for (final MapEntry(key: nome, value: dele) in _agrupar(
      novas,
      (p) => p.talhao,
    ).entries)
      resolver(nome, dele),
  ]..sort((a, b) => _emOrdem(a.nome.nome, b.nome.nome));
}

/// Na balança o talhão pode estar com ou sem o nome da área na frente.
List<String> _nomesDoTalhao(Talhao t) => [t.nome, '${t.area.nome} ${t.nome}'];

List<Talhao> _cortadosIguais(String nome, List<Talhao> talhoes) {
  if (nome.length < _corteDoTalhao) {
    return const [];
  }
  final iguais = [
    for (final t in talhoes)
      if (_nomesDoTalhao(t).any((n) => cortadoFicaIgual(n, nome))) t,
  ];
  return iguais.length > 1 ? iguais : const [];
}

/// As [novas] que já têm pessoa e talhão.
List<PesagemEscolhida> juntarEscolhas(
  List<Pesagem> novas,
  List<PessoaNaPrevia> pessoas,
  List<TalhaoNaPrevia> talhoes,
) {
  final quem = {
    for (final p in pessoas)
      if (p.resolvida && !p.quem!.deFora) p.nome: p.quem!,
  };
  final onde = {for (final t in talhoes) t.nome: ?t.talhaoId};
  return [
    for (final p in novas)
      if ((quem[p.pessoa], onde[p.talhao]) case (final quem?, final talhaoId?))
        (pesagem: p, quem: quem, talhaoId: talhaoId),
  ];
}

/// De quem já está na equipe, o que também está [anotadas] sem ser da balança.
List<ColheitaRepetida> acharRepetidas(
  List<PesagemEscolhida> escolhidas,
  List<LinhaColheita> anotadas,
  Map<ColheitaDoDia, bool> respostas,
) {
  final jaTem = <ColheitaDoDia, List<ProducaoPessoa>>{};
  for (final l in anotadas) {
    if (!l.daBalanca) {
      final qual = (
        pessoaId: l.producao.pessoaId,
        talhaoId: l.talhaoId,
        dia: l.data,
      );
      jaTem.putIfAbsent(qual, () => []).add(l.producao);
    }
  }
  final daBalanca = <ColheitaDoDia, List<Pesagem>>{};
  for (final (:pesagem, :quem, :talhaoId) in escolhidas) {
    if (quem.pessoaId case final pessoaId?) {
      final qual = (pessoaId: pessoaId, talhaoId: talhaoId, dia: pesagem.dia);
      if (jaTem.containsKey(qual)) {
        daBalanca.putIfAbsent(qual, () => []).add(pesagem);
      }
    }
  }
  return [
    for (final MapEntry(key: qual, value: pesagens) in daBalanca.entries)
      ColheitaRepetida(
        qual: qual,
        naBalanca: somarPesagens(pesagens),
        anotadas: jaTem[qual]!,
        eAMesma: respostas[qual],
      ),
  ];
}

/// O que é possível, mas quase sempre é engano. Os nomes só aparecem na
/// página, nunca no endereço dela.
List<String> avisosDaBalanca(
  List<Pesagem> novas,
  List<PessoaNaPrevia> pessoas, {
  required DateTime hoje,
  required Map<int, String> nomes,
}) {
  final velhos = [
    for (final d in diasDe(novas))
      if (hoje.difference(d).inDays > diasAtrasColheitaComum) d,
  ];
  final pesos = {
    for (final p in novas)
      if (p.pesoAlqueireKg < pesoAlqueireMinimoComum ||
          p.pesoAlqueireKg > pesoAlqueireMaximoComum)
        p.pesoAlqueireKg,
  }.toList()..sort();
  final quem = {for (final p in pessoas) p.nome: p.quem};
  String nome(PessoaNaBalanca p) =>
      nomes[quem[p]?.pessoaId] ?? quem[p]?.nomeNovo ?? p.nome;
  final porDia = _agrupar(
    novas.where((p) => !(quem[p.pessoa]?.deFora ?? false)),
    (p) => (p.dia, quem[p.pessoa]?.pessoaId ?? p.pessoa),
  );
  return [
    if (velhos.isNotEmpty)
      'Tem dia de mais de $diasAtrasColheitaComum dias atrás: '
          '${formatarData(velhos.first)}'
          '${velhos.length == 1 ? '' : ' até ${formatarData(velhos.last)}'}. '
          'Confira se não é um arquivo antigo: colheita que já foi paga '
          'apareceria para pagar de novo.',
    if (pesos.isNotEmpty)
      'Alqueire de ${nomesJuntos([for (final p in pesos) '${quantidadeBr(p, 2)} kg'])} '
          'é fora do comum. Confira o peso que a balança estava usando.',
    for (final MapEntry(key: (dia, _), value: delas) in porDia.entries)
      if (somarPesagens(delas).alqueires case final alqueires
          when alqueires > alqueiresPorDiaMaximoComum)
        '${nome(delas.first.pessoa)} com ${quantidadeBr(alqueires, 2)} '
            'alqueires em ${formatarData(dia)}: é muito para um dia só.',
  ];
}
