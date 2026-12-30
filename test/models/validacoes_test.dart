import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:test/test.dart';

import '../ajuda/erros.dart';

void main() {
  var recusa = throwsA(isA<DadoInvalidoException>());

  group('textoObrigatorio', () {
    test('tira os espacos das pontas', () {
      expect(textoObrigatorio('  Sede  ', 'nome'), 'Sede');
    });

    test('deixa um espaco so entre as palavras', () {
      expect(textoObrigatorio('São \t  José', 'nome'), 'São José');
    });

    test('tira as letras que nao aparecem', () {
      for (var valor in [
        '\u202eSão José',
        'São \u200b José\u00ad',
        '\ufeffSão\u0000 Jo\u200dsé',
      ]) {
        expect(textoObrigatorio(valor, 'nome'), 'São José');
      }
      expect(textoObrigatorio('São\nJosé', 'nome'), 'São José');
    });

    test('recusa nulo, vazio, so espacos e so letra que nao aparece', () {
      for (var valor in [null, '', '   ', '\u200b \u202e']) {
        expect(() => textoObrigatorio(valor, 'nome'), recusa);
      }
    });

    test('a mensagem cita o campo', () {
      var mensagem = mensagemDoErro(() => textoObrigatorio('', 'nome'));

      expect(mensagem, 'Dado inválido: nome (não pode ser vazio)');
    });
  });

  group('textoOpcional', () {
    test('tira os espacos das pontas', () {
      expect(textoOpcional('  Jacto '), 'Jacto');
    });

    test('devolve nulo para nulo, vazio e so espacos', () {
      expect(textoOpcional(null), isNull);
      expect(textoOpcional(''), isNull);
      expect(textoOpcional('   '), isNull);
    });
  });

  group('cabeNaColuna', () {
    double? conferir(double? valor) =>
        cabeNaColuna(valor, 'hectares', casas: 2, maximo: 999.99);

    test('devolve o que cabe, e deixa passar nulo e zero', () {
      expect(conferir(2.8), 2.8);
      expect(conferir(0.005), 0.005);
      expect(conferir(999.99), 999.99);
      expect(conferir(0), 0);
      expect(conferir(null), isNull);
    });

    test('recusa o que o banco arredondaria para zero', () {
      expect(
        mensagemDoErro(() => conferir(0.001)),
        'Dado inválido: hectares (número pequeno demais: o menor é 0,01)',
      );
    });

    test('recusa o que passa do maximo', () {
      expect(
        mensagemDoErro(() => conferir(1000)),
        'Dado inválido: hectares (número grande demais)',
      );
    });
  });

  group('positivoOuNulo', () {
    test('aceita nulo', () {
      expect(positivoOuNulo(null, 'capacidade'), isNull);
    });

    test('aceita numero positivo', () {
      expect(positivoOuNulo(70, 'capacidade'), 70);
      expect(positivoOuNulo(0.5, 'capacidade'), 0.5);
    });

    test('recusa zero, negativo, infinito e NaN', () {
      for (var valor in [0.0, -1.0, double.infinity, double.nan]) {
        expect(() => positivoOuNulo(valor, 'capacidade'), recusa);
      }
    });

    test('a mensagem cita o campo', () {
      var mensagem = mensagemDoErro(() => positivoOuNulo(0, 'capacidade'));

      expect(mensagem, 'Dado inválido: capacidade (deve ser maior que zero)');
    });
  });
}
