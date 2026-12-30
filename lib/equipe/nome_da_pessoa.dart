/// As regras do nome no cadastro da equipe: quem está sem sobrenome e quem
/// pode ser confundido com outra pessoa.
library;

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/models/validacoes.dart' show umEspacoSo;
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Nome com menos letras que isto é só o primeiro nome ou um apelido, e o
/// sistema pede para marcar "Sem sobrenome".
const int letrasDoNomeCurto = 5;

const _ligacoes = {'DE', 'DA', 'DO', 'DAS', 'DOS', 'E'};

final _acentoSolto = RegExp('[\u0300-\u036f]');

/// Se [nome] tem menos de [letrasDoNomeCurto] letras, contando os espaços do
/// meio e sem contar o acento escrito à parte.
bool nomeCurto(String nome) =>
    umEspacoSo(nome).replaceAll(_acentoSolto, '').runes.length <
    letrasDoNomeCurto;

/// Recusa um nome curto de quem não está marcado como [semSobrenome].
void conferirNomeCurto(String nome, {required bool semSobrenome}) {
  if (nomeCurto(nome) && !semSobrenome) {
    throw FormatException(
      '${entreAspas(nome)} tem menos de $letrasDoNomeCurto letras. Escreva o '
      'sobrenome ou marque "Sem sobrenome".',
    );
  }
}

List<String> _palavras(String nome) => [
  for (final p in normalizar(nome).split(' '))
    if (p.isNotEmpty && !_ligacoes.contains(p)) p,
];

/// Se [nome] é curto ou tem uma palavra só. Serve para quem entra em lote ou
/// por um botão, sem tela para perguntar.
bool pareceSemSobrenome(String nome) =>
    nomeCurto(nome) || _palavras(nome).length < 2;

/// Para cada nome de [nomes], os outros da lista que podem ser da mesma
/// pessoa: "José Silva" e "José da Silva", ou "José" e "José Silva".
Map<String, List<String>> nomesParecidos(Iterable<String> nomes) {
  final porPrimeira = <String, List<({String nome, String resto})>>{};
  for (final nome in nomes) {
    if (_palavras(nome) case [final primeira, ...final resto]) {
      (porPrimeira[primeira] ??= []).add((nome: nome, resto: resto.join(' ')));
    }
  }
  return {
    for (final grupo in porPrimeira.values)
      for (final um in grupo)
        um.nome: [
          for (final outro in grupo)
            if (!identical(um, outro) &&
                (um.resto.isEmpty ||
                    outro.resto.isEmpty ||
                    um.resto == outro.resto))
              outro.nome,
        ],
  };
}
