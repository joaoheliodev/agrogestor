import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Quantas sugestões cabem numa lista sem confundir.
const _maximo = 5;

const _ligacoes = {'DE', 'DA', 'DO', 'DAS', 'DOS', 'E'};

/// Dos [itens], os que podem ser o [nome] que a balança escreveu, do mais
/// parecido para o menos. [nomes] diz como cada um pode estar escrito.
///
/// A balança usa nomes curtos e corta os compridos: "MARIA AP" pode ser a
/// Maria Aparecida, e "BOA VISTA JABUT" a Boa Vista Jabuticaba.
List<T> parecidosCom<T>(
  String nome,
  Iterable<T> itens,
  List<String> Function(T item) nomes,
) {
  final palavras = normalizar(nome).split(' ').toSet().difference(_ligacoes);
  final comNota = [
    for (final item in itens)
      (
        item: item,
        nota: [for (final n in nomes(item)) _nota(palavras, n)]
            .fold(0, (a, b) => a > b ? a : b),
        nome: normalizar(nomes(item).first),
      ),
  ]..removeWhere((i) => i.nota == 0);
  comNota.sort(
    (a, b) =>
        a.nota == b.nota ? a.nome.compareTo(b.nome) : b.nota.compareTo(a.nota),
  );
  return [for (final i in comNota.take(_maximo)) i.item];
}

/// Dois pontos por palavra igual e um por palavra que só começa igual.
int _nota(Set<String> palavras, String inteiro) {
  final dele = normalizar(inteiro).split(' ');
  var nota = 0;
  for (final p in palavras) {
    if (dele.contains(p)) {
      nota += 2;
    } else if (dele.any((d) => d.startsWith(p))) {
      nota += 1;
    }
  }
  return nota;
}

/// Se o nome [inteiro], cortado, fica igual ao [cortado].
bool cortadoFicaIgual(String inteiro, String cortado) =>
    normalizar(inteiro).startsWith(normalizar(cortado));
