import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/memoria/repositorios_memoria.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import 'painel_de_teste.dart';

/// O banco caiu com o site aberto: a tela diz isso, e o que fazer.
void main() {
  late Repositorios repos;
  late PainelDeTeste painel;

  setUp(() async {
    repos = Repositorios.memoria();
    painel = await PainelDeTeste.ligar(repos);
  });

  tearDown(() => painel.desligar());

  test('tela que não abre: 503, com frase simples', () async {
    (repos.insumos as InsumoRepositoryMemoria).bancoIndisponivel = true;
    final r = await painel.pedir('/?aba=estoque');
    expect(r.status, 503);
    expect(r.corpo, contains('O sistema está sem conexão com o banco'));
    expect(r.corpo, isNot(contains('persistência')));
    expect(r.corpo, isNot(contains('Socket')));
  });

  test('formulário que não gravou volta com o que fazer', () async {
    (repos.areas as AreaRepositoryMemoria).bancoIndisponivel = true;
    final ida = await painel.mandar('cadastro-area', {'nome': 'Sede'});
    expect(ida.queryParameters['erro'], semConexaoComOBanco);
  });
}
