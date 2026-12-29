import 'package:caderno_fazenda/painel_web/acoes/em_espera.dart';
import 'package:test/test.dart';

void main() {
  var agora = DateTime(2026, 12, 24, 8);
  late EmEspera<String> espera;

  setUp(() => espera = EmEspera(maximo: 2, agora: () => agora));

  test('ver deixa guardado, tirar leva embora', () {
    final senha = espera.guardar('foto');
    expect(espera.ver(senha), 'foto');
    expect(espera.tirar(senha), 'foto');
    expect(espera.tirar(senha), isNull);
    expect(espera.ver(null), isNull);
    expect(espera.ver('outra'), isNull);
  });

  test('cheio, sai o mais antigo', () {
    final [a, b, c] = [for (final x in 'abc'.split('')) espera.guardar(x)];
    expect([a, b, c].map(espera.ver), [null, 'b', 'c']);
  });

  test('depois de uma hora some', () {
    final senha = espera.guardar('extrato');
    agora = agora.add(const Duration(hours: 1));
    expect(espera.ver(senha), 'extrato');
    agora = agora.add(const Duration(seconds: 1));
    expect(espera.ver(senha), isNull);
  });
}
