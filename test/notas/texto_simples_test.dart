import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:test/test.dart';

void main() {
  test('nome que o banco acha igual também é igual aqui', () {
    for (final (nome, outro) in [
      ('São José', ' SAO  JOSE '),
      ('Strauß', 'STRAUSS'),
      ('Mª Inês', 'Ma Ines'),
      ('2º Turno', '2o turno'),
      ('Andr\u00e9', 'Andre\u0301'),
      ('Lætitia', 'Laetitia'),
      ('Seraﬁm', 'Serafim'), // copiado de um PDF
      ('Ana\u200b Lúcia', 'Ana Lúcia'),
    ]) {
      expect(mesmoNome(nome, outro), isTrue, reason: '$nome e $outro');
    }
  });

  test('a pontuação e o resto do nome contam', () {
    for (final (nome, outro) in [
      ('Zé-Luís', 'Zé Luís'),
      ('Ana', 'Ana B.'),
      ('2º Turno', '3º Turno'),
    ]) {
      expect(mesmoNome(nome, outro), isFalse, reason: '$nome e $outro');
    }
  });
}
