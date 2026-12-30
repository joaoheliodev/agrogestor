import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import 'cenario_colheita.dart';

Matcher recusa(String trecho) => throwsA(
  isA<DadoInvalidoException>()
      .having((e) => e, 'tipo', isNot(isA<ValorForaDoComumException>()))
      .having((e) => e.mensagem, 'mensagem', contains(trecho)),
);

Matcher pergunta(String trecho) => throwsA(
  isA<ValorForaDoComumException>().having(
    (e) => e.mensagem,
    'mensagem',
    contains(trecho),
  ),
);

/// As regras da colheita, iguais na memória e no MySQL: cada um chama isto
/// com o seu [novos]. Cada teste usa um cenário (e um [ano]) só dele.
void regrasDaColheita({
  required Repositorios Function() novos,
  Future<int> Function()? ano,
  String Function()? sufixo,
}) {
  late CenarioColheita c;

  setUp(() async {
    c = await CenarioColheita.criar(
      novos(),
      ano: await ano?.call() ?? 2026,
      sufixo: sufixo?.call() ?? '',
    );
  });

  FiltroColheita noAno() => FiltroColheita(de: c.dia(1, 1), ate: c.dia(12, 31));

  group('peso e valor do alqueire', () {
    test('cada talhão tem o seu', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      await c.medida(c.morro, peso: 34, valor: 35);
      await c.lancar({c.ana: 10}, data: c.dia(6, 1));
      await c.lancar({c.ana: 10}, data: c.dia(6, 1), talhao: c.morro);

      final porTalhao = await c.repos.colheita.porTalhao(noAno());
      expect(porTalhao[c.baixada.id]!.valor, 300);
      expect(porTalhao[c.baixada.id]!.quilos, 300);
      expect(porTalhao[c.morro.id]!.valor, 350);
      expect(porTalhao[c.morro.id]!.quilos, 340);
    });

    test(
      'mudar o valor no meio da colheita não mexe no que veio antes',
      () async {
        await c.medida(c.baixada, peso: 30, valor: 30);
        await c.lancar({c.ana: 10}, data: c.dia(6, 1));
        await c.lancar({c.ana: 10}, data: c.dia(6, 20));

        final mudou = await c.medida(c.baixada, valor: 40, desde: c.dia(6, 15));

        expect(mudou, 1);
        final dias = (await c.colheita.conta(c.ana.id!)).dias;
        expect(dias.map((d) => d.valor), [300, 400]);
        // O peso não foi preenchido na mudança: continua o de antes.
        expect(dias.last.linhas.single.producao.pesoAlqueireKg, 30);
      },
    );

    test('corrigir a mesma data troca a medida e refaz a conta', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      await c.lancar({c.ana: 10, c.bento: 5}, data: c.dia(6, 1));

      expect(await c.medida(c.baixada, valor: 32), 2);

      final medidas = [
        for (final m in await c.repos.colheita.listarMedidas())
          if (m.talhaoId == c.baixada.id) m,
      ];
      expect(medidas.single.pesoKg, 30);
      expect(medidas.single.valor, 32);
      expect((await c.colheita.conta(c.ana.id!)).dias.single.valor, 320);
    });

    test('preencher depois completa o que já foi lançado', () async {
      await c.lancar({c.ana: 10}, data: c.dia(6, 1));
      await c.lancar({c.ana: 340}, data: c.dia(6, 2), emQuilos: true);
      var total = await c.repos.colheita.total(noAno());
      expect(total.semValor, 2);
      expect(total.semPeso, 2);
      expect(total.alqueires, 10);

      expect(await c.medida(c.baixada, peso: 34, valor: 30), 2);

      total = await c.repos.colheita.total(noAno());
      expect(total.semValor, 0);
      expect(total.semPeso, 0);
      expect(total.alqueires, 20);
      expect(total.valor, 600);
      expect(total.quilos, 680);
    });

    test('o que já foi pago não muda com o valor novo', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      await c.lancar({c.ana: 10, c.bento: 10}, data: c.dia(6, 1));
      await c.acertar(c.ana, [c.dia(6, 1)]);

      expect(await c.medida(c.baixada, valor: 50), 1);

      final porPessoa = await c.repos.colheita.porPessoa(noAno());
      expect(porPessoa[c.ana.id]!.valor, 300);
      expect(porPessoa[c.ana.id]!.pago, 300);
      expect(porPessoa[c.bento.id]!.valor, 500);
      expect(porPessoa[c.bento.id]!.pago, 0);
    });

    test('tirar uma medida volta para a anterior', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      await c.medida(c.baixada, valor: 40, desde: c.dia(6, 15));
      await c.lancar({c.ana: 10}, data: c.dia(6, 20));
      final nova = (await c.repos.colheita.listarMedidas()).firstWhere(
        (m) => m.talhaoId == c.baixada.id && m.valor == 40,
      );

      expect(await c.repos.colheita.removerMedida(nova.id!), 1);

      expect((await c.colheita.conta(c.ana.id!)).dias.single.valor, 300);
    });

    test('não deixa tirar o peso de uma colheita em quilos', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      await c.lancar({c.ana: 300}, data: c.dia(6, 1), emQuilos: true);
      final medida = (await c.repos.colheita.listarMedidas()).firstWhere(
        (m) => m.talhaoId == c.baixada.id,
      );

      await expectLater(
        c.repos.colheita.removerMedida(medida.id!),
        recusa('corrija o número'),
      );

      expect((await c.colheita.conta(c.ana.id!)).dias.single.valor, 300);
    });

    test('número estranho pergunta antes de gravar', () async {
      await expectLater(c.medida(c.baixada, peso: 3), pergunta('3 kg'));
      await expectLater(c.medida(c.baixada, valor: 3000), pergunta('3.000,00'));
      await c.medida(c.baixada, peso: 3, confirmado: true);
      await expectLater(c.colheita.salvarMedidas([]), recusa('pelo menos um'));
    });

    test('nem com Conferi o peso deixa a conta passar do máximo', () async {
      await expectLater(
        c.medida(c.baixada, peso: 0.34, confirmado: true),
        recusa('pelo menos 1 quilo'),
      );
      // O pior caso que passa: tem que gravar e continuar abrindo.
      await c.lancar(
        {c.ana: 1000000},
        data: c.dia(6, 1),
        emQuilos: true,
        confirmado: true,
      );
      await c.medida(c.baixada, peso: 1, valor: 99999999, confirmado: true);
      final dia = (await c.colheita.conta(c.ana.id!)).dias.single;
      expect(dia.alqueires, 1000000);
      expect(dia.valor, 99999999000000);
    });

    test('data mais velha que a última avisa até quando vale', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      await c.medida(c.baixada, valor: 40, desde: c.dia(6, 15));

      await expectLater(
        c.medida(c.baixada, valor: 35, desde: c.dia(6, 1)),
        pergunta('continua com R\$ 40,00'),
      );
      // O peso não mudou em 15/06, então este vale daqui para a frente.
      await c.medida(c.baixada, peso: 32, desde: c.dia(6, 1));
      // O mesmo número não deixa dúvida.
      await c.medida(c.baixada, valor: 40, desde: c.dia(6, 1));
      await c.medida(
        c.baixada,
        valor: 35,
        desde: c.dia(5, 1),
        confirmado: true,
      );

      await c.lancar({c.ana: 1}, data: c.dia(5, 20));
      await c.lancar({c.ana: 1}, data: c.dia(6, 20));
      expect((await c.colheita.conta(c.ana.id!)).dias.map((d) => d.valor), [
        35,
        40,
      ]);
    });
  });

  group('lançar', () {
    test('quilos da balança viram alqueires com o peso do talhão', () async {
      await c.medida(c.baixada, peso: 34, valor: 30);
      final s = await c.lancar(
        {c.ana: 340, c.bento: 100},
        data: c.dia(6, 1),
        emQuilos: true,
      );
      final bento = s.pessoas.firstWhere((p) => p.pessoaId == c.bento.id);
      expect(bento.pesoKg, 100);
      expect(bento.quantidade, 2.94);
      expect(bento.valor, 88.2);
      expect(s.totalProducao, 12.94);
    });

    test('mesma pessoa, talhão e dia pergunta se é outra pesagem', () async {
      await c.lancar({c.ana: 10, c.bento: 4}, data: c.dia(6, 1));
      await expectLater(
        c.lancar({c.ana: 3, c.cida: 2}, data: c.dia(6, 1)),
        pergunta(c.ana.nome),
      );
      // Outro talhão ou outro dia não pergunta.
      await c.lancar({c.ana: 3}, data: c.dia(6, 1), talhao: c.morro);
      await c.lancar({c.ana: 3}, data: c.dia(6, 2));
      await c.lancar({c.ana: 3}, data: c.dia(6, 1), confirmado: true);
      expect(
        (await c.repos.colheita.porPessoa(noAno()))[c.ana.id]!.alqueires,
        19,
      );
    });

    test('dia que não chegou é recusado; dia velho demais pergunta', () async {
      await expectLater(
        c.lancar({c.ana: 1}, data: c.dia(7, 21)),
        recusa('ainda não chegou'),
      );
      await expectLater(
        c.lancar({c.ana: 1}, data: DateTime(c.ano - 1, 6, 1)),
        pergunta('confira o ano'),
      );
    });

    test('quantidade impossível pergunta, em alqueires e em quilos', () async {
      await c.medida(c.baixada, peso: 30);
      await expectLater(
        c.lancar({c.ana: 100}, data: c.dia(6, 1)),
        pergunta('100 alqueires'),
      );
      await expectLater(
        c.lancar({c.ana: 3000}, data: c.dia(6, 1), emQuilos: true),
        pergunta('3.000 kg'),
      );
      await expectLater(
        c.lancar({}, data: c.dia(6, 1)),
        recusa('pelo menos uma pessoa'),
      );
    });

    test('alqueires escritos como quilos perguntam', () async {
      final emAlqueires = {c.ana: 4.5, c.bento: 6.0, c.cida: 12.0};
      final perguntaDaMedida = pergunta('em quilos, mas parecem alqueires');
      Future<void> pesar(Map<PessoaEquipe, double> turma, DateTime dia) =>
          c.lancar(turma, data: dia, emQuilos: true);

      // Com ou sem o peso do alqueire do talhão.
      await expectLater(pesar(emAlqueires, c.dia(6, 1)), perguntaDaMedida);
      await c.medida(c.baixada, peso: 30);
      await expectLater(pesar(emAlqueires, c.dia(6, 1)), perguntaDaMedida);
      await expectLater(pesar({c.ana: 29}, c.dia(6, 1)), perguntaDaMedida);

      // Quem saiu cedo, com pouco café, não é engano.
      await pesar({c.ana: 9, c.bento: 95, c.cida: 110}, c.dia(6, 1));
    });

    test('muito acima do resto da turma pergunta: vírgula esquecida', () async {
      final dora = await c.repos.pessoas.salvar(
        PessoaEquipe(
          nome: 'Dora${sufixo?.call() ?? ''}',
          vinculo: VinculoPessoa.temporario,
        ),
      );
      await c.medida(c.baixada, peso: 30);
      final turma = {c.ana: 1185.0, c.bento: 110.0, c.cida: 95.5, dora: 130.0};

      await expectLater(
        c.lancar(turma, data: c.dia(6, 1), emQuilos: true),
        pergunta('com 1.185 kg, mais do que o triplo do resto da turma'),
      );
      await c.lancar(
        turma,
        data: c.dia(6, 1),
        emQuilos: true,
        confirmado: true,
      );

      // Quem colheu bem mais, ou saiu cedo, não é engano.
      await c.lancar({
        c.ana: 9,
        c.bento: 4,
        c.cida: 3,
        dora: 0.5,
      }, data: c.dia(6, 2));
      // Com três pessoas não dá para saber quem está errado.
      await c.lancar({c.ana: 9, c.bento: 1, c.cida: 1}, data: c.dia(6, 3));
    });

    test('corrigir muda a quantidade, o dia e quem colheu', () async {
      await c.medida(c.baixada, valor: 30);
      final s = await c.lancar({c.ana: 10, c.bento: 4}, data: c.dia(6, 1));

      await c.lancar(
        {c.ana: 11, c.cida: 2},
        data: c.dia(6, 2),
        corrigindo: s.id,
      );

      final porPessoa = await c.repos.colheita.porPessoa(noAno());
      expect(porPessoa.keys, unorderedEquals([c.ana.id, c.cida.id]));
      expect(porPessoa[c.ana.id]!.valor, 330);
      expect(await c.repos.colheita.contarLancamentos(noAno()), 1);
    });

    test('quem já recebeu não muda; os outros do mesmo dia mudam', () async {
      await c.medida(c.baixada, valor: 30);
      final s = await c.lancar({c.ana: 10, c.bento: 4}, data: c.dia(6, 1));
      await c.acertar(c.ana, [c.dia(6, 1)]);

      await c.lancar(
        {c.ana: 10, c.bento: 5},
        data: c.dia(6, 1),
        corrigindo: s.id,
      );
      final porPessoa = await c.repos.colheita.porPessoa(noAno());
      expect(porPessoa[c.ana.id]!.pago, 300);
      expect(porPessoa[c.bento.id]!.valor, 150);

      await expectLater(
        c.lancar({c.ana: 9}, data: c.dia(6, 1), corrigindo: s.id),
        recusa('já recebeu'),
      );
      await expectLater(
        c.lancar({c.bento: 5}, data: c.dia(6, 1), corrigindo: s.id),
        recusa('já recebeu'),
      );
      await expectLater(
        c.lancar({c.ana: 10, c.bento: 5}, data: c.dia(6, 2), corrigindo: s.id),
        recusa('desfaça o acerto'),
      );
    });

    test('quem recebeu com a correção aberta na tela é avisado', () async {
      await c.medida(c.baixada, valor: 30);
      final s = await c.lancar({c.ana: 10, c.bento: 4}, data: c.dia(6, 1));
      await c.acertar(c.ana, [c.dia(6, 1)]);
      Future<void> corrigir(Map<int, double> quanto, {Set<int>? jaPagas}) =>
          c.colheita.lancar(
            NovaColheita(
              servicoId: s.id,
              data: c.dia(6, 1),
              talhaoId: c.baixada.id!,
              operacaoId: c.manual.id!,
              emQuilos: false,
              porPessoa: quanto,
              jaPagas: jaPagas ?? const {},
            ),
          );

      // A tela aberta depois do acerto não manda o número de quem recebeu.
      await corrigir({c.bento.id!: 5}, jaPagas: {c.ana.id!});
      // A que já estava aberta antes manda, e não pode tirar nem mudar.
      await expectLater(corrigir({c.bento.id!: 6}), recusa('já recebeu'));

      final porPessoa = await c.repos.colheita.porPessoa(noAno());
      expect(porPessoa[c.ana.id]!.alqueires, 10);
      expect(porPessoa[c.bento.id]!.alqueires, 5);
    });

    test('a tela velha não desfaz a correção de outra pessoa', () async {
      final s = await c.lancar({c.ana: 10, c.bento: 4}, data: c.dia(6, 1));
      Future<void> corrigir(Map<PessoaEquipe, double> quanto) => c.lancar(
        quanto,
        data: c.dia(6, 1),
        corrigindo: s.id,
        visto: retratoDoLancamento(s),
      );
      await corrigir({c.ana: 12, c.bento: 4});
      await expectLater(
        corrigir({c.ana: 10, c.bento: 5}),
        recusa('mudou depois que você abriu a tela'),
      );

      final porPessoa = await c.repos.colheita.porPessoa(noAno());
      expect(porPessoa[c.ana.id]!.alqueires, 12);
      expect(porPessoa[c.bento.id]!.alqueires, 4);
    });

    test('preço novo e acerto não mudam o retrato do lançamento', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      final s = await c.lancar(
        {c.ana: 300, c.bento: 120},
        data: c.dia(6, 1),
        emQuilos: true,
      );
      await c.medida(c.baixada, peso: 40, valor: 35, confirmado: true);
      await c.acertar(c.ana, [c.dia(6, 1)]);

      final agora = await c.repos.servicos.buscarPorId(s.id!);
      expect(agora!.pessoas.first.quantidade, isNot(10));
      expect(retratoDoLancamento(agora), retratoDoLancamento(s));
    });

    test('dia pago em alqueires não vira quilos', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      final s = await c.lancar({c.ana: 10, c.bento: 4}, data: c.dia(6, 1));
      await c.acertar(c.ana, [c.dia(6, 1)]);

      await expectLater(
        c.lancar(
          {c.ana: 300, c.bento: 120},
          data: c.dia(6, 1),
          emQuilos: true,
          corrigindo: s.id,
        ),
        recusa('mesma medida (alqueires)'),
      );
    });

    test('guarda duas casas, como a tela mostra', () async {
      await c.medida(c.baixada, valor: 30);
      final s = await c.lancar({c.ana: 3.456}, data: c.dia(6, 1));
      expect(s.pessoas.single.quantidade, 3.46);
      expect(s.pessoas.single.valor, 103.8);
    });

    test('excluir só enquanto ninguém recebeu', () async {
      await c.medida(c.baixada, valor: 30);
      final s = await c.lancar({c.ana: 10}, data: c.dia(6, 1));
      final pago = await c.acertar(c.ana, [c.dia(6, 1)]);
      await expectLater(c.colheita.excluir(s.id!), recusa('já recebeu'));

      await c.colheita.desfazer([pago.id!], por: 'Secretária');
      await c.colheita.excluir(s.id!);

      expect((await c.repos.colheita.total(noAno())).vazio, isTrue);
      await expectLater(c.colheita.excluir(s.id!), recusa('não existe'));
    });
  });

  group('acerto', () {
    setUp(() async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      for (final d in [1, 2, 3, 4]) {
        await c.lancar({c.ana: d.toDouble(), c.bento: 1}, data: c.dia(6, d));
      }
    });

    test('paga só os dias escolhidos, mesmo fora de ordem', () async {
      final acerto = await c.acertar(c.ana, [c.dia(6, 4), c.dia(6, 1)]);

      expect(acerto.alqueires, 5);
      expect(acerto.valor, 150);
      final conta = await c.colheita.conta(c.ana.id!);
      expect(conta.dias.map((d) => d.data.day), [2, 3]);
      // O Bento, do mesmo lançamento, continua com tudo em aberto.
      expect((await c.colheita.conta(c.bento.id!)).dias, hasLength(4));

      final outro = await c.acertar(c.ana, [c.dia(6, 2)]);
      expect(outro.valor, 60);
      final recibo = await c.recibo(acerto);
      expect(recibo.pessoa.nome, c.ana.nome);
      expect(recibo.dias.map((d) => d.data.day), [1, 4]);
      expect(recibo.dias.map((d) => d.valor), [30, 120]);
    });

    test('quem é fixo na fazenda recebe igual aos temporários', () async {
      final elias = await c.repos.pessoas.salvar(
        PessoaEquipe(
          nome: 'Elias${sufixo?.call() ?? ''}',
          vinculo: VinculoPessoa.fixo,
        ),
      );
      await c.lancar({c.cida: 8, elias: 8}, data: c.dia(6, 10));

      for (final pessoa in [c.cida, elias]) {
        final acerto = await c.acertar(pessoa, [c.dia(6, 10)]);
        expect(acerto.valor, 240, reason: pessoa.nome);
        expect(c.gastos.valores[acerto.id], 240, reason: pessoa.nome);
      }
    });

    test('o mesmo dia não é pago duas vezes', () async {
      await c.acertar(c.ana, [c.dia(6, 1)]);
      await expectLater(
        c.acertar(c.ana, [c.dia(6, 1), c.dia(6, 2)]),
        recusa('mudou enquanto você conferia'),
      );
      expect(await c.repos.colheita.contarPagamentos(pessoaId: c.ana.id), 1);
    });

    test('valor diferente do que estava na tela não grava', () async {
      await expectLater(
        c.acertar(c.ana, [c.dia(6, 1)], totalVisto: 60),
        recusa('mudou enquanto você conferia'),
      );
      await c.acertar(c.ana, [c.dia(6, 1)], totalVisto: 30);
    });

    test('a soma é conferida de novo na hora de gravar', () async {
      final repo = c.repos.colheita;
      final errado = PagamentoColheita.acerto(
        pessoaId: c.ana.id!,
        data: c.dia(7, 20),
        alqueires: 1,
        valorColheita: 31,
        forma: FormaPagamentoColheita.dinheiro,
      );
      await expectLater(
        repo.gravarAcertos([
          (acerto: errado, dias: {c.dia(6, 1)}),
        ]),
        recusa('mudou enquanto você conferia'),
      );
      expect(await repo.contarPagamentos(pessoaId: c.ana.id), 0);
      expect((await c.colheita.conta(c.ana.id!)).dias, hasLength(4));
    });

    test('dia sem valor de alqueire não fecha', () async {
      await c.lancar({c.ana: 1}, data: c.dia(6, 5), talhao: c.morro);
      await expectLater(
        c.acertar(c.ana, [c.dia(6, 5)]),
        recusa('falta o peso ou o valor'),
      );
      await expectLater(c.acertar(c.ana, []), recusa('pelo menos um'));
    });

    test('colheita que chega depois do acerto aparece no mesmo dia', () async {
      await c.acertar(c.ana, [c.dia(6, 1)]);
      await c.lancar({c.ana: 2}, data: c.dia(6, 1), confirmado: true);
      final dias = (await c.colheita.conta(c.ana.id!)).dias;
      expect(dias.first.data.day, 1);
      expect(dias.first.valor, 60);
      await c.acertar(c.ana, [c.dia(6, 1)]);
    });

    test('Pix usa a chave do cadastro e guarda a chave nova', () async {
      const semChave = ComoPagou(forma: FormaPagamentoColheita.pix);
      await expectLater(
        c.acertar(c.ana, [c.dia(6, 1)], como: semChave),
        recusa('chave Pix'),
      );
      await expectLater(
        c.acertar(
          c.ana,
          [c.dia(6, 1)],
          como: const ComoPagou(
            forma: FormaPagamentoColheita.pix,
            chavePix: 'qualquer coisa',
          ),
        ),
        recusa('chave Pix'),
      );
      final com = await c.acertar(
        c.ana,
        [c.dia(6, 1)],
        como: const ComoPagou(
          forma: FormaPagamentoColheita.pix,
          chavePix: ' ana@exemplo.com ',
        ),
      );
      expect(com.chavePix, 'ana@exemplo.com');
      final ana = await c.repos.pessoas.buscarPorId(c.ana.id!);
      expect(ana!.chavePix, 'ana@exemplo.com');

      final outro = await c.acertar(c.ana, [c.dia(6, 2)], como: semChave);
      expect(outro.chavePix, 'ana@exemplo.com');
      // A chave é dado pessoal: não vai para o histórico nem para os gastos.
      expect([
        for (final e in c.repos.auditoria.listar(limite: 1000)) e.resumo,
        ...c.gastos.descricoes.values,
      ], everyElement(isNot(contains('ana@exemplo.com'))));
    });

    test('cheque pede número e banco', () async {
      await expectLater(
        c.acertar(c.ana, [
          c.dia(6, 1),
        ], como: const ComoPagou(forma: FormaPagamentoColheita.cheque)),
        recusa('cheque'),
      );
      final acerto = await c.acertar(
        c.ana,
        [c.dia(6, 1)],
        como: ComoPagou(
          forma: FormaPagamentoColheita.cheque,
          cheque: ChequeColheita(
            numero: '000123',
            banco: 'Banco do Brasil',
            bomPara: c.dia(8, 10),
          ),
        ),
      );
      final lido = (await c.repos.colheita.buscarPagamento(acerto.id!))!;
      expect(lido.cheque!.numero, '000123');
      expect(lido.cheque!.banco, 'Banco do Brasil');
      expect(lido.cheque!.bomPara, c.dia(8, 10));
      expect(lido.forma, FormaPagamentoColheita.cheque);
      expect(lido.criadoPor, 'Secretária');
      expect(lido.data, c.dia(7, 20));
    });

    test('"bom para" com o ano errado não passa nem com Conferi', () async {
      Future<void> acertar(DateTime bomPara) => c.acertar(
        c.ana,
        [c.dia(6, 1)],
        como: ComoPagou(
          forma: FormaPagamentoColheita.cheque,
          cheque: ChequeColheita(
            numero: '000123',
            banco: 'Banco do Brasil',
            bomPara: bomPara,
          ),
        ),
        confirmado: true,
      );
      await expectLater(
        acertar(DateTime(226, 8, 10)),
        recusa('bom para do cheque (confira o ano)'),
      );
      await expectLater(
        acertar(DateTime(c.ano + 2, 8, 10)),
        recusa('bom para do cheque (está longe demais no futuro)'),
      );
      expect(await c.repos.colheita.contarPagamentos(pessoaId: c.ana.id), 0);
    });

    test('sem forma de pagamento ou com data errada não fecha', () async {
      await expectLater(
        c.acertar(c.ana, [c.dia(6, 1)], como: const ComoPagou()),
        recusa('forma de pagamento'),
      );
      await expectLater(
        c.acertar(c.ana, [c.dia(6, 1)], data: c.dia(7, 21)),
        recusa('ainda não chegou'),
      );
      await expectLater(
        c.acertar(c.ana, [c.dia(6, 3)], data: c.dia(6, 2)),
        pergunta('antes do último dia'),
      );
    });

    test('desconta o adiantamento, inteiro ou em partes', () async {
      final adiantado = await c.adiantar(c.ana, 100);
      expect((await c.colheita.conta(c.ana.id!)).adiantamento, 100);
      await expectLater(
        c.acertar(c.ana, [c.dia(6, 1)], desconto: 31),
        recusa('não pode passar'),
      );
      // O adiantamento cobre o acerto inteiro: não sai dinheiro nem gasto.
      final coberto = await c.acertar(
        c.ana,
        [c.dia(6, 1)],
        desconto: 30,
        como: const ComoPagou(),
      );
      expect(coberto.valor, 0);
      expect(coberto.forma, isNull);
      final parte = await c.acertar(c.ana, [c.dia(6, 4)], desconto: 50);
      expect(parte.valor, 70);
      expect(parte.valorColheita, 120);
      expect((await c.colheita.conta(c.ana.id!)).adiantamento, 20);
      await expectLater(
        c.acertar(c.ana, [c.dia(6, 3)], desconto: 21),
        recusa('é maior que o adiantamento'),
      );
      expect(c.gastos.valores, {adiantado.id: 100, parte.id: 70});

      await expectLater(
        c.colheita.desfazer([adiantado.id!], por: 'Secretária'),
        recusa('já foi descontado'),
      );
    });

    test('entra nos gastos; se eles recusam, o acerto não fica', () async {
      final acerto = await c.acertar(c.ana, [c.dia(6, 1), c.dia(6, 2)]);
      expect(c.gastos.valores[acerto.id], 90);
      expect(c.gastos.descricoes[acerto.id], contains(c.ana.nome));
      expect(c.gastos.descricoes[acerto.id], contains('3 alqueires (2 dias'));

      c.gastos.erroAoLancar = ValorForaDoComumException(
        'cheque',
        'já existe cheque com esse número',
      );
      await expectLater(
        c.acertar(c.ana, [c.dia(6, 3)]),
        pergunta('já existe cheque'),
      );
      expect((await c.colheita.conta(c.ana.id!)).dias, hasLength(2));
      expect(await c.repos.colheita.contarPagamentos(pessoaId: c.ana.id), 1);
    });

    test('desfazer devolve os dias e refaz a conta', () async {
      final acerto = await c.acertar(c.ana, [c.dia(6, 1), c.dia(6, 2)]);
      await c.medida(c.baixada, valor: 40);

      c.gastos.conferidoNoExtrato = true;
      await expectLater(
        c.colheita.desfazer([acerto.id!], por: 'Dona'),
        recusa('conferido no extrato'),
      );
      expect((await c.colheita.conta(c.ana.id!)).dias, hasLength(2));

      c.gastos.conferidoNoExtrato = false;
      final [desfeito] = await c.colheita.desfazer([acerto.id!], por: 'Dona');
      expect(desfeito.desfeito, isTrue);
      expect(desfeito.desfeitoPor, 'Dona');
      expect(c.gastos.valores, isEmpty);
      final dias = (await c.colheita.conta(c.ana.id!)).dias;
      expect(dias.map((d) => d.valor), [40, 80, 120, 160]);
      // Continua na lista, para a dona ver o que aconteceu.
      final lista = await c.repos.colheita.pagamentos(
        pessoaId: c.ana.id,
        limite: 10,
      );
      expect(lista.single.desfeito, isTrue);
      expect((await c.recibo(acerto)).dias, isEmpty);
      await expectLater(
        c.colheita.desfazer([acerto.id!], por: 'Dona'),
        recusa('já foi desfeito'),
      );
    });

    test(
      'pagamento que ficou fora dos gastos aparece e entra depois',
      () async {
        final acerto = await c.acertar(c.ana, [c.dia(6, 1)]);
        c.gastos
          ..valores.clear()
          ..descricoes.clear();
        expect(await c.colheita.foraDosGastos([acerto]), {acerto.id});
        await c.colheita.relancarNosGastos(acerto.id!, por: 'Secretária');
        await c.colheita.relancarNosGastos(acerto.id!, por: 'Secretária');
        expect(c.gastos.valores, {acerto.id: 30});
        expect(await c.colheita.foraDosGastos([acerto]), isEmpty);
      },
    );
  });

  group('acerto da turma', () {
    const emDinheiro = ComoPagou(forma: FormaPagamentoColheita.dinheiro);
    const pix = ComoPagou(forma: FormaPagamentoColheita.pix);

    ComoPagou cheque(String numero) => ComoPagou(
      forma: FormaPagamentoColheita.cheque,
      cheque: ChequeColheita(numero: numero, banco: 'Banco Teste'),
    );

    Future<List<int>> emAberto(PessoaEquipe pessoa) async => [
      for (final d in (await c.colheita.conta(pessoa.id!)).dias) d.data.day,
    ];

    Future<void> ninguemRecebeu() async {
      for (final pessoa in [c.ana, c.bento, c.cida]) {
        expect(
          await c.repos.colheita.contarPagamentos(pessoaId: pessoa.id),
          0,
          reason: pessoa.nome,
        );
      }
      expect(await emAberto(c.ana), [1, 2, 3]);
      expect(await emAberto(c.bento), [1, 2, 3]);
      expect(await emAberto(c.cida), [1, 2]);
      expect(c.gastos.valores, isEmpty);
    }

    setUp(() async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      for (final d in [1, 2, 3]) {
        await c.lancar({
          c.ana: 10.0 * d,
          c.bento: 4,
          if (d < 3) c.cida: 2,
        }, data: c.dia(6, d));
      }
    });

    test('cada pessoa fica com o seu recibo, já sem o adiantamento', () async {
      final daAna = await c.adiantar(c.ana, 100);
      final daCida = await c.adiantar(c.cida, 500);

      final pagos = await c.acertarTurma(
        await c.turma({
          c.ana: emDinheiro,
          c.bento: emDinheiro,
          c.cida: emDinheiro,
        }),
      );

      expect(pagos.map((p) => p.id).toSet(), hasLength(3));
      PagamentoColheita de(PessoaEquipe pessoa) =>
          pagos.singleWhere((p) => p.pessoaId == pessoa.id);
      final recibo = await c.recibo(de(c.ana));
      expect(recibo.pessoa.nome, c.ana.nome);
      expect(recibo.dias.map((d) => d.valor), [300, 600, 900]);
      expect(recibo.pagamento.valorColheita, 1800);
      expect(recibo.pagamento.desconto, 100);
      expect(recibo.pagamento.valor, 1700);
      expect(de(c.bento).valor, 360);
      // O adiantamento cobriu tudo: não sai dinheiro nem gasto.
      expect(de(c.cida).desconto, 120);
      expect(de(c.cida).valor, 0);
      expect(de(c.cida).forma, isNull);
      expect((await c.colheita.conta(c.cida.id!)).adiantamento, 380);
      expect(c.gastos.valores, {
        daAna.id: 100,
        daCida.id: 500,
        de(c.ana).id: 1700,
        de(c.bento).id: 360,
      });
      for (final pessoa in [c.ana, c.bento, c.cida]) {
        expect(await emAberto(pessoa), isEmpty, reason: pessoa.nome);
      }
    });

    test('paga só o período escolhido e só quem foi marcado', () async {
      final (de, ate) = (c.dia(6, 2), c.dia(6, 3));
      final [bento] = await c.acertarTurma(
        await c.turma({c.bento: emDinheiro}, de: de, ate: ate),
        de: de,
        ate: ate,
      );

      expect(bento.valor, 240);
      expect(await emAberto(c.bento), [1]);
      expect(await emAberto(c.ana), [1, 2, 3]);
    });

    test('Pix usa a chave de cada cadastro e guarda a que faltava', () async {
      c.bento.chavePix = 'bento@exemplo.com';
      await c.repos.pessoas.salvar(c.bento);

      await expectLater(
        c.acertarTurma(await c.turma({c.ana: pix, c.bento: pix})),
        recusa('chave Pix de ${c.ana.nome}'),
      );
      await ninguemRecebeu();

      final pagos = await c.acertarTurma(
        await c.turma({
          c.ana: const ComoPagou(
            forma: FormaPagamentoColheita.pix,
            chavePix: 'ana@exemplo.com',
          ),
          c.bento: pix,
        }),
      );
      expect(
        {for (final p in pagos) p.pessoaId: p.chavePix},
        {c.ana.id: 'ana@exemplo.com', c.bento.id: 'bento@exemplo.com'},
      );
      final ana = await c.repos.pessoas.buscarPorId(c.ana.id!);
      expect(ana!.chavePix, 'ana@exemplo.com');
    });

    test('diz de quem é o que falta, e não fecha ninguém', () async {
      await expectLater(
        c.acertarTurma(
          await c.turma({
            c.ana: cheque('000101'),
            c.bento: const ComoPagou(forma: FormaPagamentoColheita.cheque),
          }),
        ),
        recusa('cheque de ${c.bento.nome}'),
      );
      await expectLater(c.acertarTurma([]), recusa('pelo menos uma pessoa'));
      await ninguemRecebeu();

      await c.lancar({c.cida: 1}, data: c.dia(6, 5), talhao: c.morro);
      await expectLater(
        c.acertarTurma(await c.turma({c.ana: emDinheiro, c.cida: emDinheiro})),
        recusa('de ${c.cida.nome} (falta o peso ou o valor'),
      );
      expect(await emAberto(c.ana), [1, 2, 3]);
    });

    test('conta que mudou no meio não fecha, e diz de quem', () async {
      final naTela = await c.turma({c.ana: emDinheiro, c.bento: emDinheiro});
      await c.lancar({c.bento: 2}, data: c.dia(6, 4));

      await expectLater(
        c.acertarTurma(naTela),
        recusa('a conta de ${c.bento.nome} mudou'),
      );
      // Uma lista de outros dias também não serve.
      await expectLater(
        c.acertarTurma(naTela, de: c.dia(5, 1), ate: c.dia(5, 31)),
        recusa('a conta de ${c.ana.nome} e ${c.bento.nome} mudou'),
      );
      expect(await emAberto(c.ana), [1, 2, 3]);
      expect(await emAberto(c.bento), [1, 2, 3, 4]);

      // A tela aberta duas vezes: a segunda não paga de novo.
      final certa = await c.turma({c.ana: emDinheiro, c.bento: emDinheiro});
      await c.acertarTurma(certa);
      await expectLater(
        c.acertarTurma(certa),
        recusa('a conta de ${c.ana.nome} e ${c.bento.nome} mudou'),
      );
      expect(await c.repos.colheita.contarPagamentos(pessoaId: c.ana.id), 1);
    });

    test('se um acerto não entra, nenhum fica', () async {
      final repo = c.repos.colheita;
      PagamentoColheita acerto(PessoaEquipe pessoa, double alqueires) =>
          PagamentoColheita.acerto(
            pessoaId: pessoa.id!,
            data: c.dia(7, 20),
            alqueires: alqueires,
            valorColheita: alqueires * 30,
            forma: FormaPagamentoColheita.dinheiro,
          );
      final dia1 = {c.dia(6, 1)};
      await expectLater(
        repo.gravarAcertos([
          (acerto: acerto(c.ana, 10), dias: dia1),
          (acerto: acerto(c.bento, 5), dias: dia1),
        ]),
        recusa('mudou enquanto você conferia'),
      );
      await ninguemRecebeu();

      c.gastos.erroAoLancar = PersistenciaException('gravar despesas');
      final turma = await c.turma({c.ana: emDinheiro, c.bento: emDinheiro});
      await expectLater(
        c.acertarTurma(turma),
        throwsA(isA<PersistenciaException>()),
      );
      await ninguemRecebeu();
    });

    test('o que parece engano vem em uma pergunta só, antes de gravar', () async {
      c.gastos.avisos = [
        for (final n in [1, 2, 3, 4]) 'O cheque $n já foi usado.',
      ];
      final turma = await c.turma({c.ana: emDinheiro, c.bento: emDinheiro});
      await expectLater(
        c.acertarTurma(turma, data: c.dia(6, 2)),
        pergunta(
          'O dia do pagamento (02/06/${c.ano}) é antes do último dia colhido '
          'neste acerto (03/06/${c.ano}). O cheque 1 já foi usado. O cheque 2 '
          'já foi usado. E mais 2 avisos como esses.',
        ),
      );
      await ninguemRecebeu();

      final pagos = await c.acertarTurma(
        turma,
        data: c.dia(6, 2),
        confirmado: true,
      );
      expect(pagos, hasLength(2));
    });

    test('desfazer a turma devolve os dias de todo mundo', () async {
      await c.adiantar(c.ana, 100);
      final pagos = await c.acertarTurma(
        await c.turma({
          c.ana: emDinheiro,
          c.bento: emDinheiro,
          c.cida: emDinheiro,
        }),
      );
      final ids = [for (final p in pagos) p.id!];
      await c.colheita.desfazer([ids.first], por: 'Secretária');

      final desfeitos = await c.colheita.desfazer(ids, por: 'Secretária');

      expect(desfeitos.map((p) => p.id), ids.skip(1));
      expect(desfeitos.every((p) => p.desfeito), isTrue);
      expect(await emAberto(c.ana), [1, 2, 3]);
      expect(await emAberto(c.bento), [1, 2, 3]);
      expect(await emAberto(c.cida), [1, 2]);
      expect((await c.colheita.conta(c.ana.id!)).adiantamento, 100);
      expect(c.gastos.valores.values, [100]);
      await expectLater(
        c.colheita.desfazer(ids, por: 'Secretária'),
        recusa('todos já foram desfeitos'),
      );
    });

    test('adiantamento já descontado não deixa desfazer nenhum', () async {
      final adiantado = await c.adiantar(c.bento, 50);
      final pagos = await c.acertarTurma(
        await c.turma({c.ana: emDinheiro, c.bento: emDinheiro}),
      );
      final [ana, _] = pagos;

      await expectLater(
        c.colheita.desfazer([ana.id!, adiantado.id!], por: 'Secretária'),
        recusa('já foi descontado'),
      );
      expect((await c.recibo(ana)).pagamento.desfeito, isFalse);
      expect(await emAberto(c.ana), isEmpty);
      expect(c.gastos.valores[ana.id], 1800);
    });
  });

  group('adiantamento', () {
    test('repetido ou alto demais pergunta', () async {
      await c.adiantar(c.ana, 200);
      await expectLater(c.adiantar(c.ana, 200), pergunta('já tem um'));
      await c.adiantar(c.ana, 200, confirmado: true);
      await c.adiantar(c.ana, 200, data: c.dia(7, 2));
      await expectLater(c.adiantar(c.ana, 20000), pergunta('20.000,00'));
      expect((await c.colheita.conta(c.ana.id!)).adiantamento, 600);
      await expectLater(c.adiantar(c.ana, 0), recusa('maior que zero'));
      await expectLater(c.adiantar(c.ana, 1e300), recusa('grande demais'));
    });

    test('desfeito não conta mais', () async {
      final a = await c.adiantar(c.ana, 200);
      await c.colheita.desfazer([a.id!], por: 'Secretária');
      expect((await c.colheita.conta(c.ana.id!)).adiantamento, 0);
      expect(c.gastos.valores, isEmpty);
    });
  });

  group('quem recebe só CLT', () {
    late PessoaEquipe elias;

    Future<void> receberSoClt(PessoaEquipe pessoa, {required bool soClt}) => c
        .repos
        .pessoas
        .salvar(PessoaEquipe(id: pessoa.id, nome: pessoa.nome, soClt: soClt));

    setUp(() async {
      elias = await c.repos.pessoas.salvar(
        PessoaEquipe(nome: 'Elias${sufixo?.call() ?? ''}', soClt: true),
      );
      await c.medida(c.baixada, peso: 30, valor: 30);
    });

    test('conta na produção e não tem o que acertar', () async {
      final servico = await c.lancar({c.ana: 5, elias: 8}, data: c.dia(6, 1));
      expect(
        {for (final p in servico.pessoas) p.pessoaId: (p.soClt, p.valor)},
        {c.ana.id: (false, 150.0), elias.id: (true, 0.0)},
      );

      final total = await c.repos.colheita.total(noAno());
      expect((total.alqueires, total.valor, total.semValor), (13, 150, 0));
      final aberto = FiltroColheita(
        de: c.dia(1, 1),
        ate: c.dia(12, 31),
        soEmAberto: true,
      );
      expect((await c.repos.colheita.porPessoa(aberto)).keys, [c.ana.id]);
      expect((await c.colheita.conta(elias.id!)).dias, isEmpty);
      await expectLater(
        c.acertar(elias, [c.dia(6, 1)]),
        throwsA(isA<DadoInvalidoException>()),
      );
      expect(c.gastos.valores, isEmpty);
    });

    test('o valor que chega depois não vira dinheiro para ele', () async {
      await c.lancar({c.ana: 5, elias: 8}, data: c.dia(6, 1), talhao: c.morro);
      await c.lancar(
        {c.ana: 60, elias: 90},
        data: c.dia(6, 2),
        talhao: c.morro,
        emQuilos: true,
      );
      await c.medida(c.morro, peso: 30, valor: 40);

      final porPessoa = await c.repos.colheita.porPessoa(noAno());
      expect(porPessoa[c.ana.id]!.valor, 280);
      final dele = porPessoa[elias.id]!;
      expect((dele.alqueires, dele.valor, dele.semValor), (11, 0, 0));
    });

    test('corrigir a colheita mantém como cada um recebia no dia', () async {
      final servico = await c.lancar({c.ana: 5, elias: 8}, data: c.dia(6, 1));
      // Hoje os dois recebem de outro jeito, e a Cida entra na correção.
      await receberSoClt(elias, soClt: false);
      await receberSoClt(c.ana, soClt: true);
      await receberSoClt(c.cida, soClt: true);
      final corrigido = await c.lancar(
        {c.ana: 6, elias: 9, c.cida: 1, c.bento: 2},
        data: c.dia(6, 1),
        corrigindo: servico.id,
      );
      expect(
        {for (final p in corrigido.pessoas) p.pessoaId: p.valor},
        {c.ana.id: 180, elias.id: 0, c.cida.id: 0, c.bento.id: 60},
      );
    });

    test('trocar o que já colheu, sem mexer no que já foi pago', () async {
      final repo = c.repos.colheita;
      await c.lancar({c.ana: 5}, data: c.dia(6, 1));
      await c.lancar({c.ana: 7, c.bento: 2}, data: c.dia(6, 2));
      await c.lancar({c.ana: 1}, data: c.dia(6, 3), talhao: c.morro);
      final pago = await c.acertar(c.ana, [c.dia(6, 1)]);

      expect(await repo.trocarSoClt(c.ana.id!, soClt: true), 2);
      expect(await repo.trocarSoClt(c.ana.id!, soClt: true), 0);
      var daAna = (await repo.porPessoa(noAno()))[c.ana.id]!;
      expect((daAna.valor, daAna.pago), (150, 150));
      expect((await c.colheita.conta(c.ana.id!)).dias, isEmpty);
      expect((await repo.porPessoa(noAno()))[c.bento.id]!.valor, 60);

      expect(await repo.trocarSoClt(c.ana.id!, soClt: false), 2);
      daAna = (await repo.porPessoa(noAno()))[c.ana.id]!;
      expect((daAna.valor, daAna.pago), (360, 150));
      // No Morro ainda não disseram o valor do alqueire.
      expect(daAna.semValor, 1);
      expect((await c.recibo(pago)).pagamento.valor, 150);
    });
  });

  group('totais', () {
    test('resumo do período, por talhão e por pessoa', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      await c.medida(c.morro, peso: 34, valor: 33.33);
      await c.lancar({c.ana: 1.5, c.bento: 2.25}, data: c.dia(6, 1));
      await c.lancar(
        {c.ana: 100, c.cida: 51},
        data: c.dia(6, 2),
        talhao: c.morro,
        emQuilos: true,
      );
      await c.lancar({c.ana: 9}, data: c.dia(7, 1));

      final junho = await c.colheita.resumo(de: c.dia(6, 1), ate: c.dia(6, 30));
      expect(junho.pessoas, 3);
      expect(junho.alqueires, 8.19);
      expect(junho.quilos, 263.5);
      // 45 + 67,50 + 97,99 (2,94 x 33,33) + 50,00 (1,5 x 33,33)
      expect(junho.valor, 260.49);
      expect(junho.porTalhao.map((t) => t.talhao.nome), [
        c.morro.nome,
        c.baixada.nome,
      ]);
      expect(junho.porTalhao.first.total.dias, 1);

      final porPessoa = await c.repos.colheita.porPessoa(noAno());
      expect(porPessoa[c.ana.id]!.dias, 3);
      expect(porPessoa[c.ana.id]!.alqueires, 13.44);
      expect(await c.repos.colheita.anos(), contains(c.ano));
    });

    test('o resumo tira do que falta pagar o que já foi adiantado', () async {
      await c.medida(c.baixada, valor: 30);
      await c.lancar({c.ana: 10, c.bento: 4, c.cida: 1}, data: c.dia(6, 1));
      await c.adiantar(c.ana, 100, data: c.dia(6, 2));
      // Adiantamento maior que a colheita não vira desconto dos outros.
      await c.adiantar(c.cida, 80, data: c.dia(6, 2));
      Future<ResumoColheita> junho() =>
          c.colheita.resumo(de: c.dia(6, 1), ate: c.dia(6, 30));

      final antes = await junho();
      expect(antes.total.aPagar, 450);
      expect(antes.adiantado, 130);
      expect(antes.faltaPagar, 320);

      await c.acertar(c.ana, [c.dia(6, 1)], desconto: 100);
      final depois = await junho();
      expect(depois.adiantado, 30);
      expect(depois.faltaPagar, 120);
    });

    test('em aberto é só o que ninguém pagou ainda', () async {
      await c.medida(c.baixada, valor: 30);
      await c.lancar({c.ana: 10, c.bento: 4}, data: c.dia(6, 1));
      await c.lancar({c.ana: 2}, data: c.dia(6, 2), talhao: c.morro);
      final pago = await c.acertar(c.ana, [c.dia(6, 1)]);
      final aberto = FiltroColheita(
        de: c.dia(1, 1),
        ate: c.dia(12, 31),
        soEmAberto: true,
      );

      final porPessoa = await c.repos.colheita.porPessoa(aberto);
      expect(porPessoa[c.ana.id]!.alqueires, 2);
      expect(porPessoa[c.bento.id]!.valor, 120);
      final porTalhao = await c.repos.colheita.porTalhao(aberto);
      expect(porTalhao[c.morro.id]!.semValor, 1);
      expect(porTalhao[c.baixada.id]!.alqueires, 4);

      final linhas = await c.repos.colheita.linhas(noAno());
      expect([
        for (final l in linhas) (l.data.day, l.producao.pagamentoId),
      ], unorderedEquals([(1, pago.id), (1, null), (2, null)]));
    });

    test(
      'lançamentos vêm do mais novo para o mais antigo, em páginas',
      () async {
        for (var d = 1; d <= 5; d++) {
          await c.lancar({c.ana: 1, c.bento: 2}, data: c.dia(6, d));
        }
        final repo = c.repos.colheita;
        expect(await repo.contarLancamentos(noAno()), 5);
        final primeira = await repo.lancamentos(noAno(), limite: 2);
        final segunda = await repo.lancamentos(noAno(), limite: 2, pular: 2);
        expect(primeira.map((l) => l.data.day), [5, 4]);
        expect(segunda.map((l) => l.data.day), [3, 2]);
        expect(primeira.first.total.alqueires, 3);
        expect(primeira.first.total.pessoas, 2);
        expect(primeira.first.operacaoId, c.manual.id);
        final doBento = FiltroColheita(
          de: c.dia(6, 1),
          ate: c.dia(6, 30),
          pessoaId: c.bento.id,
        );
        final dele = await repo.lancamentos(doBento, limite: 10);
        expect(dele.first.total.alqueires, 2);
      },
    );

    test('banco fora do ar avisa em vez de mostrar zero', () async {
      final repo = c.repos.colheita;
      if (repo is ColheitaRepositoryMemoria) {
        repo.bancoIndisponivel = true;
        await expectLater(
          repo.total(noAno()),
          throwsA(isA<PersistenciaException>()),
        );
      }
    });
  });
}
