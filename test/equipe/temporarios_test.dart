import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/temporarios.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:test/test.dart';

void main() {
  Matcher recusa(String trecho) => throwsA(
    isA<DadoInvalidoException>().having(
      (e) => e.mensagem,
      'mensagem',
      contains(trecho),
    ),
  );

  group('lista de nomes', () {
    test('um por linha, com ou sem numeração', () {
      expect(
        Temporarios.lerNomes(
          '1. Ana  Souza\r\n2) Bento\n03 - Cida Lima\n4 Davi\n\n'
          '- Elza\n• Fábio\n  Zé 2  \n5.\n',
        ),
        [
          'Ana Souza',
          'Bento',
          'Cida Lima',
          'Davi',
          'Elza',
          'Fábio',
          'Zé 2', //
        ],
      );
    });

    test('nome repetido pede para diferenciar', () {
      expect(
        () => Temporarios.lerNomes('José\nAna\njose'),
        recusa('aparece duas vezes'),
      );
    });

    test('lista vazia ou com outra coluna colada é recusada', () {
      expect(() => Temporarios.lerNomes(' \n \n'), recusa('pelo menos um'));
      for (final errado in [
        'Ana\t35 99999-0000',
        'Ana 111.444.777-35',
        'ana@example.com',
        'Ana; Bento',
        '***',
      ]) {
        expect(
          () => Temporarios.lerNomes(errado),
          recusa('só o nome em cada linha'),
          reason: errado,
        );
      }
    });
  });

  test('o aviso diz a linha e o nome, sem o telefone nem o documento', () {
    for (final (lista, onde) in [
      ('Ana\n\nBento 111.444.777-35', '(linha 3, "Bento"))'),
      ('Ana\r\n35 99999-0000 Bento Lima', '(linha 2, "Bento Lima"))'),
      ('ana@example.com', '(linha 1, "ana"))'),
      ('Ana\n111.444.777-35', '(linha 2))'),
    ]) {
      expect(() => Temporarios.lerNomes(lista), recusa(onde), reason: lista);
    }
  });

  test('de um texto enorme, o aviso mostra só o começo', () {
    expect(
      () => Temporarios.lerNomes('${'Ana e Bento ' * 5000}35 99999-0000'),
      recusa('(linha 1, "Ana e Bento Ana e Bento Ana e Bento Ana ..."))'),
    );
  });

  group('chegada e saída', () {
    late PessoaEquipeRepositoryMemoria pessoas;
    late Temporarios temporarios;
    final maio = DateTime(2026, 5, 4);
    final agosto = DateTime(2026, 8, 20);

    setUp(() {
      pessoas = PessoaEquipeRepositoryMemoria();
      temporarios = Temporarios(pessoas);
    });

    test(
      'quem é novo entra, quem estava fora volta e quem já está fica',
      () async {
        final fixo = await pessoas.salvar(PessoaEquipe(nome: 'Fulano'));
        final deAntes = await pessoas.salvar(
          PessoaEquipe(
            nome: 'Célia Souza',
            vinculo: VinculoPessoa.diarista,
            ativo: false,
          ),
        );

        final r = await temporarios.chegaram([
          'Ana',
          'celia souza',
          'FULANO',
        ], maio);

        expect(r.novos.single.nome, 'Ana');
        expect(r.novos.single.vinculo, VinculoPessoa.temporario);
        expect(r.novos.single.dataEntrada, maio);
        expect(r.voltaram.single.id, deAntes.id);
        expect(r.voltaram.single.vinculo, VinculoPessoa.temporario);
        expect(r.voltaram.single.ativo, isTrue);
        expect(r.jaEstavam.single.id, fixo.id);
        expect(fixo.vinculo, VinculoPessoa.fixo);
        expect(await pessoas.listar(), hasLength(3));
      },
    );

    test('saem todos os marcados, ou ninguém', () async {
      final r = await temporarios.chegaram(['Ana', 'Bento'], maio);
      final tarde = await temporarios.chegaram(['Cida'], agosto);
      final [ana, bento] = r.novos;
      final cida = tarde.novos.single;

      await expectLater(
        temporarios.sairam({ana.id!, cida.id!}, DateTime(2026, 8, 1)),
        recusa('Cida chegou depois desse dia'),
      );
      expect(ana.ativo, isTrue);
      await expectLater(
        temporarios.sairam({}, agosto),
        recusa('marque quem foi embora'),
      );

      await temporarios.sairam({ana.id!, bento.id!}, agosto);
      expect([ana.ativo, bento.ativo, cida.ativo], [false, false, true]);
      expect(ana.dataSaida, agosto);
      await expectLater(
        temporarios.sairam({ana.id!}, agosto),
        recusa('já tinha saído'),
      );
    });

    test('voltar guarda o dia novo de chegada', () async {
      final ana = (await temporarios.chegaram(['Ana'], maio)).novos.single;
      await expectLater(
        temporarios.voltou(ana.id!, agosto),
        recusa('já está na equipe'),
      );
      await temporarios.sairam({ana.id!}, DateTime(2026, 6, 30));
      await expectLater(
        temporarios.voltou(ana.id!, DateTime(2026, 6, 1)),
        recusa('saiu em 30/06/2026'),
      );
      await temporarios.voltou(ana.id!, agosto);
      expect((ana.ativo, ana.dataEntrada, ana.dataSaida), (true, agosto, null));
    });
  });
}
