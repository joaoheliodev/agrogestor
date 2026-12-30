import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';
import 'package:test/test.dart';

import '../colheita/cenario_colheita.dart';
import 'painel_de_teste.dart';

/// A secretária confere em Aprovações a colheita que veio do celular.
void main() {
  late Repositorios repos;
  late CampoRepositoryMemoria campo;
  late PainelDeTeste painel;
  late CenarioColheita c;
  late int fulanoId;

  final hoje = hojeEmBrasilia();
  final ontem = DateTime(hoje.year, hoje.month, hoje.day - 1);

  setUp(() async {
    repos = Repositorios.memoria();
    campo = CampoRepositoryMemoria();
    c = await CenarioColheita.criar(repos);
    painel = await PainelDeTeste.ligar(repos, campo: campo);
    final fulano = await painel.servidor.autenticacaoCampo.criarUsuario(
      nome: 'Fulano',
      papel: PapelUsuario.trabalhador,
      segredo: '123456',
    );
    fulanoId = fulano.id!;
  });

  tearDown(() => painel.desligar());

  Future<void> medidas({double? peso, double? valor}) =>
      repos.colheita.salvarMedidas([
        MedidaAlqueire(
          talhaoId: c.baixada.id!,
          valeDesde: DateTime(hoje.year, hoje.month, hoje.day - 30),
          pesoKg: peso,
          valor: valor,
        ),
      ]);

  Future<int> anotar(
    List<PessoaLancamento> pessoas, {
    List<int>? talhoes,
    String? talhaoOutro,
  }) async {
    final l = await campo.inserirLancamento(
      LancamentoCampo(
        codigo: 'colheita-de-teste-${pessoas.length}',
        usuarioId: fulanoId,
        data: hoje,
        operacaoId: c.manual.id,
        talhaoIds: talhoes ?? [c.baixada.id!],
        talhaoOutro: talhaoOutro,
        pessoas: pessoas,
        itens: const [],
        enviadoEm: DateTime.now(),
      ),
    );
    return l.id!;
  }

  PessoaLancamento quilos(Object quem, double? kg) => PessoaLancamento(
    pessoaId: quem is PessoaEquipe ? quem.id : null,
    nomeOutro: quem is String ? quem : null,
    pesoKg: kg,
  );

  /// Manda o formulário do lançamento [id]: em cada linha, quem é e quanto.
  Future<Uri> aprovar(
    int id,
    List<(Object, String)> linhas, {
    String em = 'quilos',
    Map<String, String> mais = const {},
  }) => painel.mandar('aprovar-campo', {
    'lancamento_id': '$id',
    'operacao_id': '${c.manual.id}',
    'talhao_ids': '${c.baixada.id}',
    'data': dataIso(hoje),
    'em': em,
    'pessoa_count': '${linhas.length}',
    for (final (i, (quem, quanto)) in linhas.indexed) ...{
      'pessoa_id_$i': quem is PessoaEquipe ? '${quem.id}' : '$quem',
      'pessoa_qtd_$i': quanto,
    },
    ...mais,
  });

  Future<Servico> aprovado() async => (await repos.servicos.listar()).single;

  test('a tela já traz quanto cada um colheu e a conta do dia', () async {
    await medidas(peso: 30, valor: 32);
    await anotar([quilos(c.ana, 120), quilos(c.bento, 97.5)]);

    final tela = await painel.abrir('/?aba=aprovacoes');

    expect(tela, contains('name="pessoa_qtd_0"'));
    expect(tela, contains('value="120"'));
    expect(tela, contains('value="97,5"'));
    // 4 alqueires de Ana e 3,25 de Bento, a R$ 32 cada um.
    expect(tela, contains('<dt>Alqueires</dt><dd>7,25</dd>'));
    expect(tela, contains('<dt>Quilos</dt><dd>217,5</dd>'));
    expect(tela, contains('R\$ 232,00'));
    expect(tela, contains('Aprovar colheita'));
    // A colheita não tem calda nem produto.
    expect(tela, isNot(contains('name="taxa"')));
  });

  test('aprovar com as correções e ver na Colheita', () async {
    await medidas(peso: 30, valor: 32);
    await repos.colheita.salvarMedidas([
      MedidaAlqueire(
        talhaoId: c.morro.id!,
        valeDesde: DateTime(hoje.year, hoje.month, hoje.day - 30),
        pesoKg: 40,
        valor: 36,
      ),
    ]);
    final id = await anotar([
      quilos(c.ana, 120),
      quilos(c.bento, 1000),
      quilos(c.cida, 50),
    ]);

    final foi = await aprovar(
      id,
      [(c.ana, '120'), (c.bento, '100,5'), (c.cida, '0')],
      mais: {'talhao_ids': '${c.morro.id}', 'data': dataIso(ontem)},
    );

    expect(
      foi.queryParameters['ok'],
      'Anotação aprovada: já está na Colheita.',
    );
    final servico = await aprovado();
    expect(servico.data, ontem);
    expect(servico.talhaoIds, [c.morro.id]);
    expect(
      [for (final p in servico.pessoas) (p.pesoKg, p.quantidade)],
      // Zero é o mesmo que em branco: Cida trabalhou, mas não colheu.
      [(120, 3), (100.5, 2.51), (null, null)],
    );
    final decididas = await painel.abrir('/?aba=aprovacoes&situacao=aprovado');
    expect(
      decididas,
      contains(
        '?aba=colheita&amp;ver=lancar&amp;id=${servico.id}">Ver na Colheita',
      ),
    );
  });

  test('os números eram alqueires, e não quilos', () async {
    await medidas(peso: 30, valor: 32);
    final id = await anotar([quilos(c.ana, 4), quilos(c.bento, 3.5)]);

    await aprovar(id, [(c.ana, '4'), (c.bento, '3,5')], em: 'alqueires');

    expect(
      [for (final p in (await aprovado()).pessoas) (p.pesoKg, p.quantidade)],
      [(null, 4), (null, 3.5)],
    );
  });

  test('quem recebe só CLT conta nos alqueires e não no dinheiro', () async {
    final elias = await repos.pessoas.salvar(
      PessoaEquipe(nome: 'Elias Teste', soClt: true),
    );
    await medidas(peso: 34, valor: 30);
    final id = await anotar([quilos(c.ana, 68), quilos(elias, 340)]);
    final tela = await painel.abrir('/?aba=aprovacoes');
    expect(tela, contains('Elias Teste</strong><small>Só CLT</small>'));
    expect(tela, contains(r'R$ 60,00'));
    expect(tela, isNot(contains(r'R$ 360,00')));

    await aprovar(id, [(c.ana, '68'), (elias, '340')]);
    final servico = await aprovado();
    expect(
      {for (final p in servico.pessoas) p.pessoaId: (p.quantidade, p.valor)},
      {c.ana.id: (2, 60), elias.id: (10, 0)},
    );
  });

  test('sem peso nem valor avisa o que falta e aprova assim mesmo', () async {
    final id = await anotar([quilos(c.ana, 120)]);
    expect(
      await painel.abrir('/?aba=aprovacoes'),
      contains(
        'data-falta-medida>Falta o <span data-o-que-falta>peso e o valor',
      ),
    );

    final foi = await aprovar(id, [(c.ana, '120')]);

    expect(foi.queryParameters['erro'], isNull);
    expect((await aprovado()).pessoas.single.quantidade, isNull);
  });

  test('número fora do comum volta com a caixa Conferi', () async {
    await medidas(peso: 30, valor: 32);
    final id = await anotar([quilos(c.ana, 1200)]);
    final antes = await painel.abrir('/?aba=aprovacoes');
    expect(antes, isNot(contains('Conferi, pode aprovar')));

    final foi = await aprovar(id, [(c.ana, '4000')]);

    expect(foi.fragment, 'lancamento-$id');
    expect(
      foi.queryParameters['erro'],
      'Colheita: 4.000 kg num dia só para Ana é fora do comum. Se está certo, '
      'marque "Conferi" e aprove de novo.',
    );
    expect(await painel.abrir('$foi'), contains('Conferi, pode aprovar'));
    expect(await repos.servicos.listar(), isEmpty);

    await aprovar(id, [(c.ana, '4000')], mais: {'confirmado': 'sim'});
    expect((await aprovado()).pessoas.single.pesoKg, 4000);
  });

  test('o erro diz o que fazer, com o nome da pessoa', () async {
    final id = await anotar([quilos(c.ana, 120), quilos('Zeca', 90)]);
    Future<String?> erro(
      List<(Object, String)> linhas, [
      Map<String, String> mais = const {},
    ]) async => (await aprovar(id, linhas, mais: mais)).queryParameters['erro'];

    expect(
      await erro([(c.ana, 'cem'), ('nome', '90')]),
      startsWith('Número inválido para Ana'),
    );
    expect(await erro([(c.ana, '120'), ('', '90')]), 'Escolha quem é Zeca.');
    expect(
      await erro([(c.ana, '120'), (c.ana, '90')]),
      'Pessoas: Ana aparece duas vezes; some as quantidades em uma linha só.',
    );
    expect(
      await erro([(c.ana, '120'), ('nome', '90')], {'data': ''}),
      'Preencha o dia.',
    );
    final amanha = DateTime(hoje.year, hoje.month, hoje.day + 1);
    expect(
      await erro([(c.ana, '120'), ('nome', '90')], {'data': dataIso(amanha)}),
      'Dia: ainda não chegou.',
    );
    expect(await repos.servicos.listar(), isEmpty);
    expect(await repos.pessoas.buscarPorNome('Zeca'), isNull);
  });

  group('quem veio escrito à mão', () {
    /// O campo "quem é" da linha [i].
    Future<String> quemE(int i) async => RegExp(
      '<select[^>]*name="pessoa_id_$i".*?</select>',
      dotAll: true,
    ).firstMatch(await painel.abrir('/?aba=aprovacoes'))!.group(0)!;

    test('pessoa nova já vem escolhida e entra como temporário', () async {
      final id = await anotar([quilos('Zeca do Morro', 90)]);
      expect(
        await painel.abrir('/?aba=aprovacoes'),
        contains('Zeca do Morro ainda não está na equipe'),
      );
      expect(await quemE(0), contains('value="nome" selected>Pessoa nova'));

      await aprovar(id, [('nome', '90')]);

      final zeca = (await repos.pessoas.buscarPorNome('Zeca do Morro'))!;
      expect(zeca.vinculo, VinculoPessoa.temporario);
      expect(zeca.dataEntrada, hoje);
      expect((await aprovado()).pessoas.single.pessoaId, zeca.id);
    });

    test('com alguém de mesmo primeiro nome, a secretária escolhe', () async {
      final anaPaula = await repos.pessoas.salvar(
        PessoaEquipe(nome: 'Rita Paula', vinculo: VinculoPessoa.temporario),
      );
      final id = await anotar([quilos('Rita', 90), quilos('Cida', 80)]);
      final rita = await quemE(0);
      expect(rita, isNot(contains('selected')));
      expect(rita, contains('>É Rita Paula<'));
      // O nome inteiro igual é a mesma pessoa.
      expect(
        await quemE(1),
        contains('value="nome" selected>Já está na equipe'),
      );

      await aprovar(id, [(anaPaula, '90'), ('nome', '80')]);

      expect(
        [for (final p in (await aprovado()).pessoas) p.pessoaId],
        [anaPaula.id, c.cida.id],
      );
      expect(await repos.pessoas.buscarPorNome('Rita'), isNull);
    });

    test('tirar da lista, e quem já trabalhou aqui volta', () async {
      c.bento.sair(DateTime(hoje.year, hoje.month - 2, 1));
      await repos.pessoas.salvar(c.bento);
      final id = await anotar([quilos('Bento', 90), quilos('Engano', 80)]);
      expect(
        await quemE(0),
        contains('value="nome" selected>Já trabalhou aqui'),
      );

      await aprovar(id, [('nome', '90'), ('tirar', '80')]);

      expect((await aprovado()).pessoas.single.pessoaId, c.bento.id);
      expect((await repos.pessoas.buscarPorNome('Bento'))!.ativo, isTrue);
      expect(await repos.pessoas.buscarPorNome('Engano'), isNull);
    });

    test('nome com sinal de HTML não vira página', () async {
      await anotar([quilos('<b>Zeca</b> "x"', 90)]);
      final tela = await painel.abrir('/?aba=aprovacoes');
      expect(tela, isNot(contains('<b>Zeca')));
      expect(tela, contains('&lt;b&gt;Zeca'));
    });
  });

  test('talhão que não está no cadastro precisa ser escolhido', () async {
    final id = await anotar(
      [quilos(c.ana, 120)],
      talhoes: const [],
      talhaoOutro: 'Grota',
    );
    final tela = await painel.abrir('/?aba=aprovacoes');
    expect(tela, contains('Escolha (veio: &quot;Grota&quot;'));
    expect(tela, contains('<details class="cc-corrigir" open>'));

    final sem = await aprovar(id, [(c.ana, '120')], mais: {'talhao_ids': ''});
    expect(sem.queryParameters['erro'], 'Marque pelo menos um talhão.');
    await aprovar(id, [(c.ana, '120')]);
    expect((await aprovado()).talhaoIds, [c.baixada.id]);
  });

  test('excluir na Colheita devolve a anotação para Aprovações', () async {
    final id = await anotar([quilos(c.ana, 120)]);
    await aprovar(id, [(c.ana, '120')]);
    expect(
      (await campo.buscarLancamento(id))!.situacao,
      SituacaoLancamento.aprovado,
    );

    final foi = await painel.mandar('colheita/excluir', {
      'servico_id': '${(await aprovado()).id}',
    });

    expect(
      foi.queryParameters['ok'],
      contains('A anotação do celular voltou para Aprovações.'),
    );
    expect(await repos.servicos.listar(), isEmpty);
    expect(
      (await campo.buscarLancamento(id))!.situacao,
      SituacaoLancamento.pendente,
    );
    await aprovar(id, [(c.ana, '110')]);
    expect((await aprovado()).pessoas.single.pesoKg, 110);
  });
}
