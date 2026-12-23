import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';
import 'package:test/test.dart';

typedef _Linha = ({String nome, int valor});

void main() {
  Diferenca<_Linha> comparar(Map<int, _Linha> noBanco, List<_Linha> nova) =>
      Diferenca(
        noBanco: [for (final e in noBanco.entries) (id: e.key, linha: e.value)],
        nova: nova,
        chave: (l) => l.nome,
        conteudo: (l) => l,
      );

  const energia = (nome: 'energia', valor: 10);
  const diesel = (nome: 'diesel', valor: 20);

  test('lista igual não gera comando nenhum', () {
    final d = comparar({1: energia, 2: diesel}, [diesel, energia]);
    expect(d.apagar, isEmpty);
    expect(d.alterar, isEmpty);
    expect(d.inserir, isEmpty);
  });

  test('uma linha nova: só ela é inserida', () {
    final d = comparar({1: energia}, [energia, diesel]);
    expect(d.inserir, [diesel]);
    expect(d.alterar, isEmpty);
    expect(d.apagar, isEmpty);
  });

  test('valor trocado altera a mesma linha, com o mesmo id', () {
    const maisCara = (nome: 'energia', valor: 12);
    final d = comparar({7: energia, 8: diesel}, [maisCara, diesel]);
    expect(d.alterar, [(id: 7, linha: maisCara)]);
    expect(d.inserir, isEmpty);
    expect(d.apagar, isEmpty);
  });

  test('o que saiu da lista é apagado', () {
    final d = comparar({1: energia, 2: diesel}, [diesel]);
    expect(d.apagar, [1]);
    expect(comparar({1: energia, 2: diesel}, []).apagar, [1, 2]);
  });

  test('linhas repetidas contam uma a uma', () {
    final sobrando = comparar({1: energia, 2: energia}, [energia]);
    expect(sobrando.apagar, hasLength(1));
    expect(sobrando.inserir, isEmpty);

    final faltando = comparar({1: energia}, [energia, energia]);
    expect(faltando.inserir, [energia]);
    expect(faltando.apagar, isEmpty);
  });

  test('o conteúdo não confunde valores vizinhos', () {
    expect(
      conteudoDaLinha({'a': 'um dois', 'b': 'três'}),
      isNot(conteudoDaLinha({'a': 'um', 'b': 'dois três'})),
    );
    expect(
      conteudoDaLinha({'a': null, 'b': 'x'}),
      isNot(conteudoDaLinha({'a': 'x', 'b': null})),
    );
  });
}
