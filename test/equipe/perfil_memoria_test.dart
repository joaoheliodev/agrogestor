import 'package:caderno_fazenda/equipe/atestado.dart';
import 'package:caderno_fazenda/equipe/dias_da_pessoa.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/presenca.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import 'regras_do_perfil.dart';

void main() {
  regrasDoPerfil(novos: Repositorios.memoria);

  Matcher recusa(String trecho) => throwsA(
    isA<DadoInvalidoException>().having(
      (e) => e.mensagem,
      'mensagem',
      contains(trecho),
    ),
  );

  group('regras da pessoa', () {
    test('preço da diária é só do diarista, e só CLT é só do fixo', () {
      final ana = PessoaEquipe(
        nome: 'Ana Teste',
        vinculo: VinculoPessoa.diarista,
        valorDiaria: 120,
        soClt: true,
      );
      expect((ana.valorDiaria, ana.soClt), (120, false));
      ana.vinculo = VinculoPessoa.fixo;
      expect(ana.valorDiaria, isNull);
      ana.soClt = true;
      expect(ana.soClt, isTrue);
      ana.vinculo = VinculoPessoa.temporario;
      expect(ana.soClt, isFalse);
    });

    test('preço impossível e observação longa demais são recusados', () {
      for (final valor in [0.0, -120.0, 0.001, double.nan, 100000000.0]) {
        expect(
          () => PessoaEquipe(
            nome: 'Ana Teste',
            vinculo: VinculoPessoa.diarista,
            valorDiaria: valor,
          ),
          recusa('preço da diária'),
          reason: '$valor',
        );
      }
      expect(
        () => PessoaEquipe(nome: 'Ana Teste', observacao: 'a' * 501),
        recusa('use até 500 letras'),
      );
      final duasLinhas = PessoaEquipe(
        nome: 'Ana Teste',
        observacao: ' uma\r\nduas ',
      );
      expect(duasLinhas.observacao, 'uma\nduas');
    });

    test('sem ninguém dizer, vale o que o nome parece', () {
      expect(PessoaEquipe(nome: 'Zeca').semSobrenome, isTrue);
      expect(PessoaEquipe(nome: 'Zeca Lima').semSobrenome, isFalse);
      expect(
        PessoaEquipe(nome: 'Zeca Lima', semSobrenome: true).semSobrenome,
        isTrue,
      );
    });
  });

  group('regras do atestado', () {
    Atestado de(DateTime de, DateTime ate, {String? observacao}) => Atestado(
      pessoaId: 1,
      de: de,
      ate: ate,
      observacao: observacao,
      por: 'Secretária',
      em: DateTime(2026, 6, 1),
    );

    test('conta os dias pelo calendário', () {
      expect(de(DateTime(2026, 6, 1), DateTime(2026, 6, 1)).dias, 1);
      expect(de(DateTime(2026, 2, 27), DateTime(2026, 3, 2)).dias, 4);
      // O horário de verão, quando havia, não some com um dia.
      expect(de(DateTime(2018, 10, 1), DateTime(2018, 11, 30)).dias, 61);
      final a = de(DateTime(2026, 6, 1), DateTime(2026, 6, 3));
      expect(
        [
          for (final d in [31, 32, 34, 35]) a.cobre(DateTime(2026, 5, d)),
        ],
        [false, true, true, false],
      );
    });

    test('último dia antes do primeiro, ano errado e texto longo', () {
      expect(
        () => de(DateTime(2026, 6, 2), DateTime(2026, 6, 1)),
        recusa('o último dia não pode ser antes do primeiro'),
      );
      expect(
        () => de(DateTime(2026, 6, 1), DateTime(2027, 12, 1)),
        recusa('confira os dias'),
      );
      expect(
        () => de(
          DateTime(2026, 6, 1),
          DateTime(2026, 6, 1),
          observacao: 'a' * 256,
        ),
        recusa('use até 255 letras'),
      );
    });
  });

  test('a marca do dia só aceita foi ou faltou', () {
    expect(Presenca.deCodigo('foi'), Presenca.foi);
    for (final errada in ['', 'Foi', 'atestado', '1']) {
      expect(() => Presenca.deCodigo(errada), recusa('"Foi" ou "Faltou"'));
    }
  });

  test('sem nada anotado, tudo é zero', () {
    const vazio = DiasDaPessoa();
    expect(
      (vazio.foi, vazio.faltou, vazio.comAtestado, vazio.paraReceberPorDia),
      (0, 0, 0, 0),
    );
    expect(vazio.em(DateTime(2026, 6, 1)), isNull);
    expect(DiaDaPessoa(dia: DateTime(2026, 6, 1)).situacao, isNull);
  });
}
