import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/balanca/balanca_service.dart';
import 'package:caderno_fazenda/balanca/previa_balanca.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../colheita/regras_da_colheita.dart' show pergunta, recusa;
import 'cenario_balanca.dart';

/// As regras da balança, iguais na memória e no MySQL: cada um chama isto com
/// o seu [novos]. Cada teste usa um cenário (e um [ano]) só dele.
void regrasDaBalanca({
  required Repositorios Function() novos,
  Future<int> Function()? ano,
  String Function()? sufixo,
}) {
  late CenarioBalanca c;
  late Talhao jabuticaba, seteCima, seteBaixo, morro, laranjeira;

  setUp(() async {
    c = await CenarioBalanca.criar(
      novos(),
      ano: await ano?.call() ?? 2026,
      sufixo: sufixo?.call() ?? '',
    );
    [jabuticaba, seteCima, seteBaixo, morro, laranjeira] = c.talhoes.values
        .toList();
  });

  /// (dia do mês, talhão, quilos, alqueires) de cada linha da pessoa.
  Future<List<(int, int, double?, double?)>> colheu(String nome) async => [
    for (final l in await c.linhasDe(nome))
      (l.data.day, l.talhaoId, l.producao.pesoKg, l.producao.quantidade),
  ]..sort((a, b) => '$a'.compareTo('$b'));

  Future<(double, double)> total() async {
    final t = await c.repos.colheita.total(c.noAno);
    return (t.quilos, t.alqueires);
  }

  Future<int> servicos() => c.repos.colheita.contarLancamentos(c.noAno);

  group('prévia', () {
    test('mostra o que falta dizer e não grava nada', () async {
      final previa = await c.balanca.previa(c.exemplo);

      expect(previa.novas, hasLength(16));
      expect(previa.pessoas, hasLength(7));
      expect(previa.pessoas.where((p) => p.resolvida), isEmpty);
      expect(previa.talhoes, hasLength(5));
      expect(previa.talhoes.where((t) => t.resolvido), isEmpty);
      expect(previa.escolhidas, isEmpty);
      expect(await servicos(), 0);
    });

    test('sugere quem tem o nome parecido', () async {
      final previa = await c.balanca.previa(c.exemplo);
      final fulano = previa.pessoas.firstWhere((p) => p.nome.codigo == '1');
      final morro12 = previa.talhoes.firstWhere(
        (t) => t.nome.usuario.startsWith('Usuario 12'),
      );
      expect(fulano.parecidas.first.id, c.pessoas['Fulano']!.id);
      expect(morro12.parecidos.first.id, morro.id);
    });

    test('dia que não chegou e ano errado vão para as recusadas', () async {
      Pesagem noDia(int linha, DateTime quando) {
        final p = c.exemplo.pesagens.first;
        return Pesagem(
          linha: linha,
          quando: quando,
          numero: linha,
          codigoPessoa: p.codigoPessoa,
          nomePessoa: p.nomePessoa,
          usuario: p.usuario,
          nomeTalhao: p.nomeTalhao,
          brutoKg: p.brutoKg,
          liquidoKg: p.liquidoKg,
          taraKg: p.taraKg,
          pesoAlqueireKg: p.pesoAlqueireKg,
        );
      }

      final previa = await c.balanca.previa(
        ArquivoBalanca(
          pesagens: [
            noDia(1, DateTime(c.ano, 8, 21, 7)),
            noDia(2, DateTime(c.ano, 8, 20, 7)),
            noDia(4, DateTime(1999, 8, 20, 7)),
          ],
          recusadas: const [(linha: 3, motivo: 'Tara: não é um número')],
        ),
      );

      expect([for (final p in previa.novas) p.linha], [2]);
      expect([for (final r in previa.recusadas) r.linha], [1, 3, 4]);
      expect(previa.recusadas.first.motivo, contains('ainda não chegou'));
      expect(previa.recusadas.last.motivo, contains('confira o ano'));
    });

    test('mostra a pesagem que voltou com outros dados', () async {
      await c.guardar();
      final [primeira, ...outras] = c.exemplo.pesagens;
      final previa = await c.balanca.previa(
        ArquivoBalanca(
          pesagens: [c.mudar(primeira, liquido: 100), ...outras],
          recusadas: const [],
        ),
      );
      expect(previa.novas, isEmpty);
      expect(previa.jaGuardadas, 15);
      expect(previa.diferentes.single.noArquivo.liquidoKg, 100);
      expect(previa.diferentes.single.guardada.liquidoKg, 110);
    });
  });

  group('guardar', () {
    test('cada pesagem com o peso do alqueire da hora dela', () async {
      final guardado = await c.guardar();

      expect(guardado.importacao.soma, (
        pesagens: 16,
        pessoas: 7,
        quilos: 3968.0,
        alqueires: 131.7,
      ));
      expect(guardado.deFora, 0);
      expect(guardado.cadastradas, isEmpty);
      expect(await total(), (3968.0, 131.7));
      // Um serviço para cada dia e talhão.
      expect(await servicos(), 6);
      // 245,5 kg a 32 kg mais 260 kg a 26 kg. Com um peso só daria 15,80.
      expect(await colheu('Beltrano'), [
        (10, jabuticaba.id, 505.5, 17.67),
        (11, laranjeira.id, 610.5, 18.5),
      ]);
      expect(await colheu('Maria Exemplo'), [
        (10, seteCima.id, 187.5, 6.47),
        (11, morro.id, 276.5, 9.53),
      ]);
      expect(await colheu('Sicrano'), [(10, seteBaixo.id, 187.5, 6.05)]);
    });

    test('as pesagens ficam ligadas ao serviço em que entraram', () async {
      final importacao = (await c.guardar()).importacao;
      final aberto = await c.abrir(importacao.id!);

      expect(aberto.pesagens, hasLength(16));
      expect(aberto.pagas, isEmpty);
      for (final p in aberto.pesagens) {
        final servico = await c.repos.servicos.buscarPorId(p.servicoId!);
        expect(servico!.importacaoBalancaId, importacao.id);
        expect(servico.daBalanca, isTrue);
        expect(servico.data, p.pesagem.dia);
        expect(servico.talhaoIds, [p.talhaoId]);
        expect(servico.pessoas.map((x) => x.pessoaId), contains(p.pessoaId));
      }
      expect(importacao.primeiroDia, c.dia(8, 10));
      expect(importacao.ultimoDia, c.dia(8, 11));
      final salva = (await c.repos.balanca.buscar(importacao.id!))!;
      expect(salva.soma, importacao.soma);
      expect(salva.por, 'Secretária');
      expect(salva.quando.isAtSameMomentAs(importacao.quando), isTrue);
    });

    test('do arquivo exportado de novo só entra o que falta', () async {
      await c.guardar();
      final previa = await c.balanca.previa(c.exemplo2);
      expect(previa.novas, hasLength(4));
      expect(previa.jaGuardadas, 4);
      expect(previa.diferentes, isEmpty);
      // Quem já foi dito não é perguntado de novo.
      expect(previa.pessoas.every((p) => p.conhecida), isTrue);
      expect(previa.talhoes.every((t) => t.conhecido), isTrue);
      expect(previa.escolhidas, hasLength(4));

      final segundo = await c.guardar(
        c.exemplo2,
        EscolhasDaBalanca(operacaoId: c.manual.id, visto: previa.visto),
      );

      expect(segundo.importacao.soma, (
        pesagens: 4,
        pessoas: 4,
        quilos: 1169.0,
        alqueires: 36.86,
      ));
      expect(await total(), (5137.0, 168.56));
      expect(await c.balanca.previa(c.exemplo2).then((p) => p.novas), isEmpty);
      await expectLater(
        c.guardar(c.exemplo2),
        recusa('todas as pesagens dele já estão guardadas'),
      );
    });

    test('diz de uma vez tudo o que falta, e não grava', () async {
      await c.anotar('Fulano', 10, data: c.dia(8, 10), talhao: jabuticaba);
      final arquivo = ArquivoBalanca(
        pesagens: c.exemplo.pesagens,
        recusadas: const [(linha: 17, motivo: 'Tara: não é um número')],
      );
      final previa = await c.balanca.previa(arquivo);
      final tudo = await c.respostas(arquivo);
      final semDoisNomes = {...tudo.pessoas}
        ..removeWhere((p, _) => p.codigo == '2' || p.codigo == '3');

      await expectLater(
        c.guardar(
          arquivo,
          EscolhasDaBalanca(
            operacaoId: c.manual.id,
            pessoas: semDoisNomes,
            talhoes: tudo.talhoes,
            visto: previa.visto,
          ),
        ),
        recusa(
          'dizer quem são 2 pessoas; responder sobre 1 colheita que já '
          'estava anotada; marcar que é para guardar sem as linhas que não '
          'deram para ler',
        ),
      );
      expect(await servicos(), 1);
      expect(
        await c.repos.balanca.pessoasLigadas(),
        isNot(contains(tudo.pessoas.keys.first)),
      );
    });

    test('pede o serviço, e só serve um contado em alqueires', () async {
      final r = await c.respostas(c.exemplo);
      final semServico = EscolhasDaBalanca(
        pessoas: r.pessoas,
        talhoes: r.talhoes,
        visto: r.visto,
      );
      await expectLater(
        c.guardar(c.exemplo, semServico),
        recusa('escolha qual foi'),
      );
      expect(await servicos(), 0);
    });

    test('cadastra na equipe quem é novo, no dia em que chegou', () async {
      final nome = c.nomeNovo('Fulano de Tal');
      final escolhas = await c.respostas(
        c.exemplo,
        pessoas: {'Fulano': QuemE.nova(nome)},
      );
      final guardado = await c.guardar(c.exemplo, escolhas);

      final nova = guardado.cadastradas.single;
      expect(nova.nome, nome);
      expect(nova.vinculo, VinculoPessoa.temporario);
      expect(nova.dataEntrada, c.dia(8, 10));
      expect(await colheu('Fulano'), isEmpty);
      final porPessoa = await c.repos.colheita.porPessoa(c.noAno);
      expect(porPessoa[nova.id]!.alqueires, 21.82);
      // No próximo arquivo, já vem com ela.
      final previa = await c.balanca.previa(c.exemplo2);
      final fulano = previa.pessoas.firstWhere((p) => p.nome.codigo == '1');
      expect(fulano.quem!.pessoaId, nova.id);
    });

    test('não cadastra duas pessoas com o mesmo nome', () async {
      final repetido = await c.respostas(
        c.exemplo,
        pessoas: {
          'Fulano': QuemE.nova(c.nomeNovo('Zé Novo')),
          'Sicrano': QuemE.nova(c.nomeNovo('ze  novo')),
          'Ciclana': QuemE.nova('BELTRANO${c.sufixo}'),
        },
      );
      final previa = await c.balanca.previa(c.exemplo, repetido);
      expect(
        [
          for (final p in previa.pessoas)
            if (p.problema != null) p.nome.codigo,
        ],
        ['3', '1', '6'],
      );
      await expectLater(
        c.guardar(c.exemplo, repetido),
        recusa('dizer quem são 3 pessoas'),
      );
    });

    test('quem fica de fora volta a ser perguntado', () async {
      final escolhas = await c.respostas(
        c.exemplo,
        pessoas: {'Fulano': const QuemE.deFora()},
        talhoes: {'Usuario 20': null},
      );
      final guardado = await c.guardar(c.exemplo, escolhas);

      // Quatro pesagens de Fulano e a do talhão que ficou de fora.
      expect(guardado.deFora, 5);
      expect(guardado.importacao.soma.pesagens, 11);
      final previa = await c.balanca.previa(c.exemplo);
      expect(previa.novas, hasLength(5));
      expect(
        previa.pessoas.where((p) => p.quem == null).single.nome.codigo,
        '1',
      );
      expect(previa.talhoes.where((t) => !t.resolvido), hasLength(1));
    });

    test('com todo mundo de fora não guarda nada', () async {
      final escolhas = await c.respostas(
        c.exemplo,
        pessoas: {
          for (final nome in c.pessoas.keys) nome: const QuemE.deFora(),
        },
      );
      await expectLater(
        c.guardar(c.exemplo, escolhas),
        recusa('não sobrou nenhuma'),
      );
      expect(await servicos(), 0);
    });

    test('a colheita que já estava anotada não soma duas vezes', () async {
      await c.anotar('Fulano', 10, data: c.dia(8, 10), talhao: jabuticaba);
      final qual = (
        pessoaId: c.pessoas['Fulano']!.id!,
        talhaoId: jabuticaba.id!,
        dia: c.dia(8, 10),
      );
      final previa = await c.balanca.previa(
        c.exemplo,
        await c.respostas(c.exemplo),
      );
      final repetida = previa.repetidas.single;
      expect(repetida.qual, qual);
      expect(repetida.naBalanca.alqueires, 10.32);
      expect(repetida.anotadas.single.quantidade, 10);

      final guardado = await c.guardar(
        c.exemplo,
        await c.respostas(c.exemplo, eAMesma: {qual: true}),
      );

      expect(guardado.importacao.soma.pesagens, 13);
      expect(guardado.jaAnotadas, 3);
      expect(await colheu('Fulano'), [
        (10, jabuticaba.id, null, 10.0),
        (11, morro.id, 333.5, 11.5),
      ]);
      final fora = (await c.abrir(guardado.importacao.id!)).pesagens
          .where((p) => !p.naConta)
          .toList();
      expect(fora, hasLength(3));
      expect(fora.first.servicoId, isNull);
      expect(fora.first.motivo, 'Já estava anotada');
      // Está guardada: o mesmo arquivo não pergunta de novo.
      expect((await c.balanca.previa(c.exemplo)).novas, isEmpty);
    });

    test('ou soma, se a pessoa disser que é outra', () async {
      await c.anotar('Fulano', 10, data: c.dia(8, 10), talhao: jabuticaba);
      final qual = (
        pessoaId: c.pessoas['Fulano']!.id!,
        talhaoId: jabuticaba.id!,
        dia: c.dia(8, 10),
      );
      await c.guardar(
        c.exemplo,
        await c.respostas(c.exemplo, eAMesma: {qual: false}),
      );
      expect(await colheu('Fulano'), [
        (10, jabuticaba.id, 330.0, 10.32),
        (10, jabuticaba.id, null, 10.0),
        (11, morro.id, 333.5, 11.5),
      ]);
    });

    test('número fora do comum pede para conferir', () async {
      final arquivo = c.arquivo([
        (dia: 11, numero: 1, quilos: 1000, peso: 8),
        (dia: 12, numero: 2, quilos: 100, peso: 30),
      ]);
      final sem = await c.respostas(arquivo);
      expect((await c.balanca.previa(arquivo, sem)).avisos, [
        contains('Alqueire de 8 kg'),
        allOf(contains('125 alqueires'), contains('11/08')),
      ]);
      await expectLater(c.guardar(arquivo, sem), pergunta('fora do comum'));
      expect(await servicos(), 0);

      await c.guardar(arquivo, await c.respostas(arquivo, conferi: true));
      expect(await servicos(), 2);
    });

    test('não guarda por cima de quem guardou no meio', () async {
      final atrasadas = await c.respostas(c.exemplo2);
      await c.guardar();
      await expectLater(
        c.guardar(c.exemplo2, atrasadas),
        recusa('enquanto você conferia'),
      );
      expect(await total(), (3968.0, 131.7));
    });

    test('avisa quando o último arquivo foi de outra colheita', () async {
      final passado = c.arquivo([
        (dia: 11, numero: 1, quilos: 100, peso: 30),
      ], ano: c.ano - 1);
      await c.guardar(passado, await c.respostas(passado, conferi: true));
      expect((await c.balanca.previa(c.exemplo)).outraColheita, isTrue);
      await c.guardar();
      expect((await c.balanca.previa(c.exemplo2)).outraColheita, isFalse);
    });
  });

  group('peso e valor', () {
    test('o valor é o do talhão no dia, e o peso é o da balança', () async {
      await c.medida(jabuticaba, peso: 40, valor: 30);
      await c.guardar();

      final linha = (await c.linhasDe('Beltrano'))
          .firstWhere((l) => l.data.day == 10);
      expect(linha.producao.quantidade, 17.67);
      expect(linha.producao.valorAlqueire, 30);
      expect(linha.producao.valor, 530.1);
      expect(linha.producao.pesoAlqueireKg, closeTo(505.5 / 17.67, 0.01));
    });

    test('mudar o peso não muda os alqueires, e o valor muda', () async {
      await c.guardar();
      await c.medida(jabuticaba, peso: 40, valor: 30);
      await c.medida(jabuticaba, peso: 20, desde: c.dia(8, 1));
      expect(await total(), (3968.0, 131.7));

      await c.medida(jabuticaba, valor: 35);
      final linha = (await c.linhasDe('Beltrano'))
          .firstWhere((l) => l.data.day == 10);
      expect(linha.producao.quantidade, 17.67);
      expect(linha.producao.valor, 618.45);

      // Tirar todas as medidas deixa sem valor, mas os alqueires ficam.
      for (final m in await c.repos.colheita.listarMedidas()) {
        if (m.talhaoId == jabuticaba.id) {
          await c.repos.colheita.removerMedida(m.id!);
        }
      }
      expect(await total(), (3968.0, 131.7));
      final sem = (await c.linhasDe('Beltrano'))
          .firstWhere((l) => l.data.day == 10);
      expect(sem.producao.valorAlqueire, isNull);
      expect(sem.producao.pesoAlqueireKg, isNotNull);
    });

    test('quem já recebeu fica como estava', () async {
      await c.medida(jabuticaba, valor: 30);
      await c.guardar();
      final acerto = await c.acertar('Beltrano', [c.dia(8, 10)]);
      expect(acerto.valor, 530.1);
      expect(acerto.alqueires, 17.67);

      await c.medida(jabuticaba, valor: 50);

      final linha = (await c.linhasDe('Beltrano'))
          .firstWhere((l) => l.data.day == 10);
      expect(linha.producao.valor, 530.1);
    });
  });

  group('corrigir', () {
    late int id;

    setUp(() async => id = (await c.guardar()).importacao.id!);

    test('troca a pessoa de uma pesagem', () async {
      // A de 260 kg era de José.
      expect(await c.corrigir(id, [106], pessoa: c.pessoas['José Teste']), 1);

      expect(await colheu('Beltrano'), [
        (10, jabuticaba.id, 245.5, 7.67),
        (11, laranjeira.id, 610.5, 18.5),
      ]);
      expect(await colheu('José Teste'), [(10, jabuticaba.id, 658.0, 22.64)]);
      expect(await total(), (3968.0, 131.7));
      expect(await servicos(), 6);
      final p = await c.pesagem(id, 106);
      expect(p.motivo, 'Trocaram o cartão');
      expect(p.mudadaPor, 'Secretária');
      expect(p.pesagem.nomePessoa, 'Beltrano${c.sufixo}');
      expect((await c.pesagem(id, 105)).motivo, isNull);
    });

    test('troca o talhão, e o serviço que ficou vazio some', () async {
      expect(await c.corrigir(id, [109], talhao: seteCima), 1);

      expect(await colheu('Sicrano'), [(10, seteCima.id, 187.5, 6.05)]);
      expect(await colheu('Maria Exemplo'), [
        (10, seteCima.id, 187.5, 6.47),
        (11, morro.id, 276.5, 9.53),
      ]);
      expect(await servicos(), 5);

      expect(await c.corrigir(id, [108, 109], talhao: seteBaixo), 2);
      expect(await servicos(), 5);
      expect(
        (await c.repos.colheita.porTalhao(c.noAno)).keys,
        isNot(contains(seteCima.id)),
      );
    });

    test('troca o peso do alqueire e refaz a conta', () async {
      await c.medida(jabuticaba, valor: 30);
      // A de 245,5 kg já era de 32: só a de 260 kg muda.
      expect(
        await c.corrigir(id, [102, 106], peso: 32, motivo: 'Peso do dia'),
        1,
      );

      expect(await colheu('Beltrano'), [
        (10, jabuticaba.id, 505.5, 15.8),
        (11, laranjeira.id, 610.5, 18.5),
      ]);
      expect((await c.linhasDe('Beltrano')).first.producao.valor, 474);
      expect((await c.linhasDe('Beltrano')).first.producao.pesoAlqueireKg, 32);
      expect(await total(), (3968.0, 129.83));
      expect((await c.repos.balanca.buscar(id))!.soma.alqueires, 129.83);
      final p = await c.pesagem(id, 106);
      expect((p.pesoAlqueireKg, p.alqueires), (32, 8.13));
      expect(p.motivo, 'Peso do dia');
      expect((await c.pesagem(id, 102)).motivo, isNull);

      // O que a balança escreveu fica, e o mesmo arquivo não tem nada de novo.
      expect(p.pesagem.pesoAlqueireKg, 26);
      final previa = await c.balanca.previa(c.exemplo);
      expect(previa.novas, isEmpty);
      expect(previa.diferentes, isEmpty);

      expect(await c.corrigir(id, [106], peso: 26), 1);
      expect(await total(), (3968.0, 131.7));
    });

    test('o peso corrigido vai junto para a outra pessoa', () async {
      await c.corrigir(id, [106], peso: 32);
      await c.corrigir(id, [106], pessoa: c.pessoas['Conceição']);
      expect(await colheu('Conceição'), [
        (10, jabuticaba.id, 260.0, 8.13),
        (11, morro.id, 539.0, 18.97),
      ]);
      // Também sai da conta e volta com ele.
      await c.corrigir(id, [106], naConta: false);
      await c.corrigir(id, [106], naConta: true);
      expect((await c.pesagem(id, 106)).alqueires, 8.13);
      expect(await total(), (3968.0, 129.83));
    });

    test('peso do alqueire: duas casas, e o absurdo não entra', () async {
      await c.corrigir(id, [106], peso: 31.255);
      final p = await c.pesagem(id, 106);
      expect((p.pesoAlqueireKg, p.alqueires), (31.26, 8.32));

      for (final (peso, trecho) in [
        (0.99, 'pelo menos 1 quilo'),
        (0.0, 'pelo menos 1 quilo'),
        (-32.0, 'pelo menos 1 quilo'),
        (10000.0, 'grande demais'),
        (1e300, 'grande demais'),
      ]) {
        await expectLater(
          c.corrigir(id, [106], peso: peso, confirmado: true),
          recusa(trecho),
        );
      }
      await expectLater(
        c.corrigir(id, [106], peso: 3.2),
        pergunta('3,2 kg é fora do comum'),
      );
      expect((await c.pesagem(id, 106)).pesoAlqueireKg, 31.26);
      await c.corrigir(id, [106], peso: 3.2, confirmado: true);
      expect((await c.pesagem(id, 106)).alqueires, 81.25);
    });

    test('tira da conta e põe de volta', () async {
      expect(
        await c.corrigir(id, [116], naConta: false, motivo: 'Pesou de novo'),
        1,
      );
      expect(await total(), (3357.5, 113.2));
      expect(await servicos(), 5);
      expect((await c.repos.balanca.buscar(id))!.soma, (
        pesagens: 15,
        pessoas: 7,
        quilos: 3357.5,
        alqueires: 113.2,
      ));
      final fora = await c.pesagem(id, 116);
      expect(fora.naConta, isFalse);
      expect(fora.servicoId, isNull);
      expect(fora.talhaoId, laranjeira.id);
      expect(fora.motivo, 'Pesou de novo');

      expect(await c.corrigir(id, [116], naConta: true), 1);
      expect(await total(), (3968.0, 131.7));
      expect((await c.pesagem(id, 116)).naConta, isTrue);
    });

    test('o arquivo inteiro fora da conta não some da lista', () async {
      await c.corrigir(id, [
        for (final p in c.exemplo.pesagens) p.numero,
      ], naConta: false);
      expect(await servicos(), 0);
      expect(await total(), (0.0, 0.0));
      final aberto = await c.abrir(id);
      expect(aberto.pesagens, hasLength(16));
      expect(aberto.importacao.desfeita, isFalse);
      // E dá para voltar tudo.
      await c.corrigir(id, [
        for (final p in c.exemplo.pesagens) p.numero,
      ], naConta: true);
      expect(await total(), (3968.0, 131.7));
      expect(await servicos(), 6);
    });

    test('o valor acompanha o talhão certo', () async {
      await c.medida(seteCima, valor: 30);
      await c.medida(seteBaixo, valor: 40);
      expect((await c.linhasDe('Sicrano')).single.producao.valor, 242);
      await c.corrigir(id, [109], talhao: seteCima);
      expect((await c.linhasDe('Sicrano')).single.producao.valor, 181.5);
    });

    test('pede o motivo, uma pesagem e o que mudar', () async {
      await expectLater(
        c.corrigir(id, [109], talhao: seteCima, motivo: '  '),
        recusa('escreva por que'),
      );
      await expectLater(
        c.corrigir(id, [], talhao: seteCima),
        recusa('marque pelo menos uma'),
      );
      await expectLater(c.corrigir(id, [109]), recusa('escolha a pessoa'));
      await expectLater(
        c.corrigir(id, [109], talhao: seteBaixo),
        recusa('já estão assim'),
      );
      await expectLater(
        c.corrigir(id, [109], talhao: seteCima, motivo: 'a' * 256),
        recusa('255'),
      );
    });

    test('recusa pessoa, talhão e arquivo que não existem', () async {
      final p = await c.pesagem(id, 109);
      CorrecaoDaBalanca com({int? pessoa, int? talhao, int? arquivo}) =>
          CorrecaoDaBalanca(
            importacaoId: arquivo ?? id,
            marcadas: {p.id!: retratoDaPesagem(p)},
            pessoaId: pessoa,
            talhaoId: talhao,
            motivo: 'x',
          );
      const ninguem = 2000000000;
      for (final (ruim, trecho) in [
        (com(pessoa: ninguem), 'escolha alguém da lista'),
        (com(talhao: ninguem), 'escolha um da lista'),
        (com(arquivo: ninguem, talhao: seteCima.id), 'não existe mais'),
      ]) {
        await expectLater(c.balanca.corrigir(ruim, por: 'x'), recusa(trecho));
      }
      expect(await total(), (3968.0, 131.7));
    });

    test('não corrige por cima de outra correção', () async {
      final p = await c.pesagem(id, 109);
      await c.corrigir(id, [109], talhao: seteCima);
      await expectLater(
        c.balanca.corrigir(
          CorrecaoDaBalanca(
            importacaoId: id,
            marcadas: {p.id!: retratoDaPesagem(p)},
            talhaoId: morro.id,
            motivo: 'x',
          ),
          por: 'Outra',
        ),
        recusa('mudou depois que você abriu a tela'),
      );
      expect((await c.pesagem(id, 109)).talhaoId, seteCima.id);

      final outra = await c.pesagem(id, 106);
      await c.corrigir(id, [106], peso: 32);
      await expectLater(
        c.balanca.corrigir(
          CorrecaoDaBalanca(
            importacaoId: id,
            marcadas: {outra.id!: retratoDaPesagem(outra)},
            pesoAlqueireKg: 30,
            motivo: 'x',
          ),
          por: 'Outra',
        ),
        recusa('mudou depois que você abriu a tela'),
      );
      expect((await c.pesagem(id, 106)).pesoAlqueireKg, 32);
    });

    test('quem já recebeu não perde nem ganha pesagem', () async {
      await c.medida(jabuticaba, valor: 30);
      await c.acertar('Beltrano', [c.dia(8, 10)]);
      expect(
        [
          for (final p in (await c.abrir(id)).pesagens)
            if ((await c.abrir(id)).pagas.contains(p.id)) p.pesagem.numero,
        ],
        [102, 106],
      );

      final jose = c.pessoas['José Teste'];
      for (final errada in [
        () => c.corrigir(id, [106], pessoa: jose),
        () => c.corrigir(id, [106], talhao: morro),
        () => c.corrigir(id, [106], peso: 32),
        () => c.corrigir(id, [102], naConta: false),
        () => c.corrigir(id, [105], pessoa: c.pessoas['Beltrano']),
      ]) {
        await expectLater(errada(), recusa('já recebeu'));
      }
      expect(await total(), (3968.0, 131.7));

      // No mesmo dia e talhão, os outros continuam podendo.
      await c.corrigir(id, [105], pessoa: c.pessoas['Fulano']);
      expect((await c.linhasDe('Beltrano')).first.producao.pago, isTrue);
      expect(await total(), (3968.0, 131.7));
    });

    test('pergunta se a pessoa certa já tinha colheita anotada', () async {
      await c.anotar('Conceição', 12, data: c.dia(8, 10), talhao: jabuticaba);
      final conceicao = c.pessoas['Conceição'];
      await expectLater(
        c.corrigir(id, [104], pessoa: conceicao),
        pergunta('já tem colheita anotada'),
      );
      await c.corrigir(id, [104], pessoa: conceicao, confirmado: true);
      expect((await colheu('Conceição')).take(2), [
        (10, jabuticaba.id, 110.0, 3.44),
        (10, jabuticaba.id, null, 12.0),
      ]);

      // Mudar só o peso não pergunta de novo, e pôr de volta pergunta.
      await c.corrigir(id, [104], peso: 30);
      await c.corrigir(id, [104], naConta: false);
      await expectLater(
        c.corrigir(id, [104], naConta: true),
        pergunta('já tem colheita anotada'),
      );
      // As duas dúvidas vêm juntas: quem confere responde pelas duas.
      await expectLater(
        c.corrigir(id, [104], naConta: true, peso: 3),
        pergunta('3 kg é fora do comum; essa pessoa já tem colheita anotada'),
      );
    });

    test('"nos próximos" troca quem é o nome da balança', () async {
      Future<int?> quemE(String codigo) async {
        final previa = await c.balanca.previa(c.exemplo2);
        return previa.pessoas
            .firstWhere((p) => p.nome.codigo == codigo)
            .quem
            ?.pessoaId;
      }

      final jose = c.pessoas['José Teste']!;
      await c.corrigir(id, [104], pessoa: jose);
      expect(await quemE('1'), c.pessoas['Fulano']!.id);

      await c.corrigir(id, [101, 104], pessoa: jose, nosProximos: true);
      expect(await quemE('1'), jose.id);
      expect(await quemE('5'), c.pessoas['Maria Exemplo']!.id);
    });
  });

  group('desfazer', () {
    test('tira tudo da colheita, e o arquivo pode voltar', () async {
      final guardado = await c.guardar();
      final id = guardado.importacao.id!;

      final desfeita = await c.desfazer(id);

      expect(desfeita.desfeita, isTrue);
      expect(await servicos(), 0);
      expect(await total(), (0.0, 0.0));
      final salva = (await c.repos.balanca.buscar(id))!;
      expect(salva.desfeitaPor, 'Secretária');
      expect(salva.desfeitaEm, isNotNull);
      expect(salva.soma.pesagens, 16);
      expect((await c.abrir(id)).pesagens, isEmpty);
      await expectLater(c.desfazer(id), recusa('já foi desfeito'));
      await expectLater(
        c.corrigir(id, [101], naConta: false),
        recusa('já foi desfeito'),
      );

      // Quem é quem continua sabido.
      final previa = await c.balanca.previa(c.exemplo);
      expect(previa.novas, hasLength(16));
      expect(previa.pessoas.every((p) => p.resolvida), isTrue);
      final outra = await c.guardar();
      expect(outra.importacao.id, isNot(id));
      expect(await total(), (3968.0, 131.7));
    });

    test('só mexe no que é do arquivo', () async {
      await c.anotar('Fulano', 10, data: c.dia(8, 9), talhao: morro);
      await c.guardar();
      final segundo = await c.guardar(c.exemplo2);
      await c.desfazer(segundo.importacao.id!);
      expect(await total(), (3968.0, 141.7));
    });

    test('não desfaz depois que alguém recebeu', () async {
      await c.medida(jabuticaba, valor: 30);
      final id = (await c.guardar()).importacao.id!;
      final acerto = await c.acertar('Beltrano', [c.dia(8, 10)]);
      await expectLater(c.desfazer(id), recusa('já recebeu'));
      expect(await servicos(), 6);

      await c.colheita.desfazer([acerto.id!], por: 'Secretária');
      await c.desfazer(id);
      expect(await servicos(), 0);
    });

    test('não desfaz o que mudou depois que a tela abriu', () async {
      final id = (await c.guardar()).importacao.id!;
      final visto = (await c.abrir(id)).visto;
      await c.corrigir(id, [116], naConta: false);
      await expectLater(
        c.balanca.desfazer(id, visto: visto, por: 'x'),
        recusa('mudou depois que você abriu a tela'),
      );
      await expectLater(
        c.balanca.desfazer(id, visto: null, por: 'x'),
        recusa('mudou depois que você abriu a tela'),
      );
      expect(await servicos(), 5);
    });
  });

  group('na colheita', () {
    test('Lançar não corrige nem apaga o que veio da balança', () async {
      final id = (await c.guardar()).importacao.id!;
      final servicoId = (await c.pesagem(id, 109)).servicoId!;
      final lancamento = (await c.repos.colheita.lancamentos(
        c.noAno,
        limite: 50,
      )).firstWhere((l) => l.servicoId == servicoId);
      expect(lancamento.importacaoBalancaId, id);

      await expectLater(c.colheita.excluir(servicoId), recusa('Balança'));
      await expectLater(
        c.colheita.lancar(
          NovaColheita(
            servicoId: servicoId,
            data: c.dia(8, 10),
            talhaoId: seteBaixo.id!,
            operacaoId: c.manual.id!,
            emQuilos: false,
            porPessoa: {c.pessoas['Sicrano']!.id!: 3},
          ),
        ),
        recusa('Balança'),
      );
      expect(await total(), (3968.0, 131.7));
    });

    test('os alqueires batem em todas as contas', () async {
      await c.medida(morro, valor: 20);
      final id = (await c.guardar()).importacao.id!;
      await c.guardar(c.exemplo2);
      await c.corrigir(id, [115], pessoa: c.pessoas['Fulano']);
      final porPessoa = await c.repos.colheita.porPessoa(c.noAno);
      final porTalhao = await c.repos.colheita.porTalhao(c.noAno);
      final (quilos, alqueires) = await total();
      expect(somar(porPessoa.values.map((t) => t.alqueires)), alqueires);
      expect(somar(porTalhao.values.map((t) => t.alqueires)), alqueires);
      expect(somar(porPessoa.values.map((t) => t.quilos)), quilos);
      expect((quilos, alqueires), (5137.0, 168.56));
      expect((await c.colheita.conta(c.pessoas['Fulano']!.id!)).dias.length, 2);
    });
  });
}
