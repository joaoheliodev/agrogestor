/// O que as telas da balança têm igual: escolher uma pessoa ou um talhão.
library;

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// "10/08/2026 07:42".
String dataEHora(DateTime quando) {
  String dois(int n) => '$n'.padLeft(2, '0');
  return '${formatarData(quando)} ${dois(quando.hour)}:${dois(quando.minute)}';
}

/// As primeiras opções de uma lista, com a [escolhida] marcada.
String opcoesFixas(Map<String, String> textos, String escolhida) => [
  for (final MapEntry(key: valor, value: texto) in textos.entries)
    '<option value="$valor"${valor == escolhida ? ' selected' : ''}>${esc(texto)}</option>',
].join();

/// As pessoas da equipe para escolher em cada linha de uma lista.
///
/// Uma equipe grande em uma lista comprida dá muito texto: a parte que se
/// repete é escrita uma vez só.
class OpcoesDePessoa {
  final String _equipe;

  OpcoesDePessoa(Iterable<PessoaEquipe> pessoas)
    : _equipe = [
        _grupo('Equipe', pessoas.where((p) => p.ativo)),
        _grupo('Já saíram', pessoas.where((p) => !p.ativo)),
      ].join();

  /// As [parecidas] vêm primeiro.
  String html({
    Iterable<PessoaEquipe> parecidas = const [],
    required int? escolhida,
  }) => _marcar(
    '${_grupo('Nome parecido', parecidas, emOrdem: false)}$_equipe',
    escolhida,
  );

  static String _grupo(
    String rotulo,
    Iterable<PessoaEquipe> pessoas, {
    bool emOrdem = true,
  }) {
    final lista = pessoas.toList();
    if (emOrdem) {
      lista.sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));
    }
    return _comRotulo(rotulo, [
      for (final p in lista) '<option value="${p.id}">${esc(p.nome)}</option>',
    ]);
  }
}

/// Os talhões, com os [parecidos] primeiro.
String opcoesDeTalhao(
  Iterable<Talhao> talhoes, {
  List<Talhao> parecidos = const [],
  required int? escolhido,
}) {
  String opcao(Talhao t) =>
      '<option value="${t.id}">${esc(t.nome)} (${esc(t.area.nome)})</option>';
  return _marcar(
    '${_comRotulo('Nome parecido', parecidos.map(opcao))}'
    '${_comRotulo('Talhões', talhoes.map(opcao))}',
    escolhido,
  );
}

String _comRotulo(String rotulo, Iterable<String> opcoes) => opcoes.isEmpty
    ? ''
    : '<optgroup label="$rotulo">${opcoes.join()}</optgroup>';

String _marcar(String opcoes, int? id) => id == null
    ? opcoes
    : opcoes.replaceFirst('value="$id"', 'value="$id" selected');
