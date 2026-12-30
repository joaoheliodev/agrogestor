import 'package:caderno_fazenda/equipe/nome_da_pessoa.dart';
import 'package:test/test.dart';

void main() {
  test('nome curto é o que tem menos de 5 letras', () {
    for (final (nome, curto) in [
      ('Zé', true),
      ('Zeca', true),
      ('José', true),
      ('  Ana  ', true),
      ('A  B', true),
      ('Maria', false),
      ('Josué', false),
      ('Ana B', false),
      ('Ana Souza', false),
      // O acento escrito à parte não aparece como letra, nem conta como uma.
      ('Jose\u0301', true),
      ('', true),
    ]) {
      expect(nomeCurto(nome), curto, reason: '"$nome"');
    }
  });

  test('nome curto só passa com "Sem sobrenome" marcado', () {
    expect(
      () => conferirNomeCurto('Zeca', semSobrenome: false),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'mensagem',
          '"Zeca" tem menos de 5 letras. Escreva o sobrenome ou marque "Sem '
              'sobrenome".',
        ),
      ),
    );
    conferirNomeCurto('Zeca', semSobrenome: true);
    conferirNomeCurto('Maria', semSobrenome: false);
  });

  test('parece sem sobrenome quem tem uma palavra só', () {
    for (final (nome, sem) in [
      ('Marinalva', true),
      ('Zé', true),
      ('Lu B', true),
      ('Da Silva', true),
      ('José de', true),
      ('José Silva', false),
      ('José da Silva', false),
      ('D. Maria', false),
    ]) {
      expect(pareceSemSobrenome(nome), sem, reason: '"$nome"');
    }
  });

  group('nomes parecidos', () {
    test('o mesmo nome escrito de outro jeito, ou só o primeiro nome', () {
      final parecidos = nomesParecidos([
        'José',
        'José Silva',
        'Jose da Silva',
        'José Pereira',
        'Ana Lima',
      ]);
      expect(parecidos['José'], [
        'José Silva',
        'Jose da Silva',
        'José Pereira',
      ]);
      expect(parecidos['José Silva'], ['José', 'Jose da Silva']);
      expect(parecidos['José Pereira'], ['José']);
      expect(parecidos['Ana Lima'], isEmpty);
    });

    test('lista vazia, nome só com sinais e nome repetido não quebram', () {
      expect(nomesParecidos(const []), isEmpty);
      expect(nomesParecidos(['***', 'de', '...']), isEmpty);
      expect(nomesParecidos(['Ana Lima', 'Ana Lima'])['Ana Lima'], [
        'Ana Lima',
      ]);
    });

    test('responde depressa com a fazenda inteira na lista', () {
      final relogio = Stopwatch()..start();
      final parecidos = nomesParecidos([
        for (var i = 0; i < 3000; i++) 'Pessoa$i Teste',
      ]);
      expect(parecidos, hasLength(3000));
      expect(relogio.elapsedMilliseconds, lessThan(2000));
    });
  });
}
