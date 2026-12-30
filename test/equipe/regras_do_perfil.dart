import 'dart:typed_data';

import 'package:caderno_fazenda/despesas/recibos.dart' show FormatoRecibo;
import 'package:caderno_fazenda/equipe/atestado.dart';
import 'package:caderno_fazenda/equipe/dias_da_pessoa.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/presenca.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';
import 'package:test/test.dart';

import '../ajuda/recibo_exemplo.dart';
import '../colheita/cenario_colheita.dart';

/// O cadastro completo, os dias de cada um e os atestados, iguais na memória e
/// no MySQL: cada um chama isto com o seu [novos]. Cada teste usa um cenário
/// (e um [ano]) só dele.
void regrasDoPerfil({
  required Repositorios Function() novos,
  Future<int> Function()? ano,
  String Function()? sufixo,
}) {
  late CenarioColheita c;
  late Repositorios repos;
  final quando = DateTime(2026, 7, 20, 15, 30);

  setUp(() async {
    c = await CenarioColheita.criar(
      novos(),
      ano: await ano?.call() ?? 2026,
      sufixo: sufixo?.call() ?? '',
    );
    repos = c.repos;
  });

  Future<PessoaEquipe> deNovo(PessoaEquipe p) async =>
      (await repos.pessoas.buscarPorId(p.id!))!;

  Future<void> marcar(Map<DiaDeAlguem, Presenca?> marcas, [String? por]) =>
      repos.presencas.marcar(marcas, por: por ?? 'Secretária', em: quando);

  DiaDeAlguem onde(PessoaEquipe p, int mes, int dia) =>
      (pessoaId: p.id!, dia: c.dia(mes, dia));

  Future<Atestado> atestado(
    PessoaEquipe p,
    DateTime de,
    DateTime ate, {
    String? observacao,
    FormatoRecibo? papel,
    Uint8List? conteudo,
  }) async {
    final novo = Atestado(
      pessoaId: p.id!,
      de: de,
      ate: ate,
      observacao: observacao,
      papel: papel,
      por: 'Secretária',
      em: quando,
    );
    await repos.atestados.guardar(novo, conteudo: conteudo);
    return novo;
  }

  Future<Servico> desbrota(List<PessoaEquipe> quem, DateTime data) async {
    final operacao = await repos.operacoes.salvar(
      Operacao(
        descricao: 'Desbrota ${quem.map((p) => p.id).join('-')} $data',
        categoria: 'Tratos culturais',
        usaInsumo: false,
        equipamento: UsoEquipamento.nao,
      ),
    );
    return repos.servicos.salvar(
      Servico(
        operacao: operacao,
        data: data,
        talhaoIds: [c.baixada.id!],
        pessoas: [for (final p in quem) ProducaoPessoa(pessoaId: p.id!)],
      ),
    );
  }

  group('cadastro', () {
    test('guarda tudo o que a tela pergunta, e apaga o que ela tira', () async {
      final nome = 'Davi${sufixo?.call() ?? ''}';
      final davi = await repos.pessoas.salvar(
        PessoaEquipe(
          nome: nome,
          vinculo: VinculoPessoa.diarista,
          semSobrenome: true,
          doCampo: false,
          observacao: 'Primo do Bento.\nSó de manhã; "canhoto" & forte 💪',
          valorDiaria: 120.5,
        ),
      );
      var lido = await deNovo(davi);
      expect(lido.semSobrenome, isTrue);
      expect(lido.doCampo, isFalse);
      expect(
        lido.observacao,
        'Primo do Bento.\nSó de manhã; "canhoto" & forte 💪',
      );
      expect(lido.valorDiaria, 120.5);
      expect(lido.soClt, isFalse);

      await repos.pessoas.salvar(
        PessoaEquipe(
          id: davi.id,
          nome: '$nome Lima',
          semSobrenome: false,
          soClt: true,
        ),
      );
      lido = await deNovo(davi);
      expect(lido.nome, '$nome Lima');
      expect(lido.semSobrenome, isFalse);
      expect(lido.doCampo, isTrue);
      expect(lido.observacao, isNull);
      expect(lido.valorDiaria, isNull);
      expect(lido.soClt, isTrue);
    });

    test('quem já estava no banco continua valendo', () async {
      final ana = await deNovo(c.ana);
      expect(ana.doCampo, isTrue);
      expect(ana.soClt, isFalse);
      expect(ana.observacao, isNull);
      expect(ana.valorDiaria, isNull);
    });
  });

  group('quem foi e quem faltou', () {
    test('marca, troca e tira, cada um no seu dia', () async {
      await marcar({
        onde(c.ana, 6, 1): Presenca.foi,
        onde(c.ana, 6, 2): Presenca.faltou,
        onde(c.bento, 6, 1): Presenca.faltou,
      });
      await marcar({
        onde(c.ana, 6, 1): Presenca.faltou,
        onde(c.ana, 6, 2): null,
        onde(c.ana, 6, 3): null,
      }, 'Outra pessoa');

      final marcas = await repos.presencas.listar(
        de: c.dia(6, 1),
        ate: c.dia(6, 30),
      );
      expect(
        {
          for (final m in marcas)
            (m.pessoaId, m.dia): (m.presenca, m.por, m.em),
        },
        {
          (c.ana.id, c.dia(6, 1)): (Presenca.faltou, 'Outra pessoa', quando),
          (c.bento.id, c.dia(6, 1)): (Presenca.faltou, 'Secretária', quando),
        },
      );
      final daAna = await repos.presencas.listar(
        de: c.dia(6, 1),
        ate: c.dia(6, 1),
        pessoaId: c.ana.id,
      );
      expect(daAna.single.pessoaId, c.ana.id);
      expect(
        await repos.presencas.listar(de: c.dia(6, 2), ate: c.dia(6, 30)),
        isEmpty,
      );
      await marcar(const {});
    });

    test('a turma inteira num dia só', () async {
      final fim = sufixo?.call() ?? '';
      final turma = [
        for (var i = 0; i < 60; i++)
          await repos.pessoas.salvar(PessoaEquipe(nome: 'Turma $i$fim')),
      ];
      await marcar({for (final p in turma) onde(p, 6, 5): Presenca.foi});
      await marcar({
        for (final p in turma.take(10)) onde(p, 6, 5): Presenca.faltou,
      });
      final dias = await lerDias(repos, de: c.dia(6, 5), ate: c.dia(6, 5));
      expect(turma.where((p) => dias[p.id]!.foi == 1), hasLength(50));
      expect(turma.where((p) => dias[p.id]!.faltou == 1), hasLength(10));
    });
  });

  group('atestado', () {
    test('com o papel ou sem ele, e só os que tocam no período', () async {
      final foto = fotoDeTeste(7);
      final comPapel = await atestado(
        c.ana,
        c.dia(5, 30),
        c.dia(6, 2),
        observacao: '  Entregou no dia 3 ',
        papel: FormatoRecibo.png,
        conteudo: foto,
      );
      final sem = await atestado(c.ana, c.dia(6, 10), c.dia(6, 10));
      final doBento = await atestado(c.bento, c.dia(6, 30), c.dia(7, 5));

      Future<List<int?>> ids({
        int? pessoa,
        DateTime? de,
        DateTime? ate,
      }) async => [
        for (final a in await repos.atestados.listar(
          pessoaId: pessoa,
          de: de,
          ate: ate,
        ))
          a.id,
      ];
      expect(await ids(de: c.dia(6, 1), ate: c.dia(6, 30)), [
        doBento.id,
        sem.id,
        comPapel.id,
      ]);
      expect(await ids(de: c.dia(6, 3), ate: c.dia(6, 9)), isEmpty);
      expect(await ids(de: c.dia(7, 5), ate: c.dia(7, 5)), [doBento.id]);
      expect(await ids(pessoa: c.ana.id), [sem.id, comPapel.id]);

      final lido = (await repos.atestados.buscarPorId(comPapel.id!))!;
      expect(lido.dias, 4);
      expect(lido.observacao, 'Entregou no dia 3');
      expect(lido.papel, FormatoRecibo.png);
      expect(lido.temPapel, isTrue);
      expect(lido.por, 'Secretária');
      expect(await repos.atestados.papel(lido), foto);
      expect(await repos.atestados.papel(sem), isNull);
      expect((await repos.atestados.buscarPorId(sem.id!))!.papel, isNull);
    });

    test('tirar apaga os dias e o papel', () async {
      final a = await atestado(
        c.ana,
        c.dia(6, 1),
        c.dia(6, 3),
        observacao: 'Consulta inventada',
        papel: FormatoRecibo.png,
        conteudo: fotoDeTeste(),
      );
      await repos.atestados.remover(a, por: 'Secretária');
      expect(await repos.atestados.buscarPorId(a.id!), isNull);
      expect(await repos.atestados.papel(a), isNull);
      expect(await repos.atestados.listar(pessoaId: c.ana.id), isEmpty);
      // Tirar de novo, com o duplo clique, não dá erro.
      await repos.atestados.remover(a, por: 'Secretária');
    });
  });

  group('os dias de cada um', () {
    test('serviço vale mais que marca, e atestado mais que falta', () async {
      await desbrota([c.ana, c.bento], c.dia(6, 1));
      await marcar({
        // Está no serviço do dia 1: a falta marcada por engano não vale.
        onde(c.ana, 6, 1): Presenca.faltou,
        onde(c.ana, 6, 2): Presenca.foi,
        onde(c.ana, 6, 3): Presenca.faltou,
        onde(c.ana, 6, 4): Presenca.faltou,
        onde(c.ana, 6, 5): Presenca.foi,
      });
      await atestado(c.ana, c.dia(6, 4), c.dia(6, 6));

      final dias = await lerDias(
        repos,
        de: c.dia(6, 1),
        ate: c.dia(6, 30),
        pessoaId: c.ana.id,
      );
      expect(dias.keys, [c.ana.id]);
      final daAna = dias[c.ana.id]!;
      expect(
        [for (final d in daAna.dias) (d.dia.day, d.situacao)],
        [
          (1, SituacaoDoDia.foi),
          (2, SituacaoDoDia.foi),
          (3, SituacaoDoDia.faltou),
          (4, SituacaoDoDia.atestado),
          (5, SituacaoDoDia.foi),
          (6, SituacaoDoDia.atestado),
        ],
      );
      expect((daAna.foi, daAna.faltou, daAna.comAtestado), (3, 1, 2));
      expect(daAna.paraReceberPorDia, 3);
      expect(daAna.em(c.dia(6, 1))!.servico, isTrue);
      expect(daAna.em(c.dia(6, 20)), isNull);

      final comeco = daAna.entre(c.dia(6, 1), c.dia(6, 3));
      expect((comeco.foi, comeco.faltou), (2, 1));
    });

    test('o atestado que passa do mês conta só os dias do mês', () async {
      await atestado(c.ana, c.dia(5, 29), c.dia(6, 2));
      await atestado(c.ana, c.dia(6, 2), c.dia(6, 3));
      final junho = await lerDias(repos, de: c.dia(6, 1), ate: c.dia(6, 30));
      expect(junho[c.ana.id]!.comAtestado, 3);
      final maio = await lerDias(repos, de: c.dia(5, 1), ate: c.dia(5, 31));
      expect(maio[c.ana.id]!.comAtestado, 3);
    });

    test('dia pago por alqueire não entra na diária', () async {
      await repos.pessoas.salvar(
        PessoaEquipe(id: c.bento.id, nome: c.bento.nome, soClt: true),
      );
      await c.medida(c.baixada, peso: 30, valor: 30);
      await c.lancar({c.ana: 5, c.bento: 4}, data: c.dia(6, 1));
      await desbrota([c.ana, c.bento], c.dia(6, 1));
      await desbrota([c.ana], c.dia(6, 2));

      final dias = await lerDias(repos, de: c.dia(6, 1), ate: c.dia(6, 30));
      final daAna = dias[c.ana.id]!;
      expect((daAna.foi, daAna.porAlqueire), (2, 1));
      expect(daAna.paraReceberPorDia, 1);
      // Quem recebe só CLT colheu sem ganhar pelo alqueire.
      final doBento = dias[c.bento.id]!;
      expect((doBento.foi, doBento.porAlqueire), (1, 0));
    });

    test('colheita anotada sem a quantidade é um dia de trabalho', () async {
      await repos.servicos.salvar(
        Servico(
          operacao: c.manual,
          data: c.dia(6, 1),
          talhaoIds: [c.baixada.id!],
          pessoas: [ProducaoPessoa(pessoaId: c.ana.id!)],
          unidadeProducao: unidadeColheita,
        ),
      );
      final dias = await lerDias(repos, de: c.dia(6, 1), ate: c.dia(6, 1));
      expect(dias[c.ana.id]!.paraReceberPorDia, 1);
    });
  });
}
