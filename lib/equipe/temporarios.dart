import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/validacoes.dart' show umEspacoSo;
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// O que aconteceu com cada nome da lista de quem chegou.
class ChegadaDeTemporarios {
  final List<PessoaEquipe> novos;

  /// Já tinham cadastro, de outra colheita, e estavam fora.
  final List<PessoaEquipe> voltaram;

  /// Já estavam na equipe. Ficaram como estavam.
  final List<PessoaEquipe> jaEstavam;

  const ChegadaDeTemporarios({
    required this.novos,
    required this.voltaram,
    required this.jaEstavam,
  });
}

/// Chegada e saída de quem vem só para uma época, como a colheita.
class Temporarios {
  /// Mais que isto de uma vez é lista errada colada no campo.
  static const _maximoDeNomes = 300;

  final PessoaEquipeRepository _pessoas;

  const Temporarios(this._pessoas);

  /// Os nomes de uma lista, um por linha. Tira a numeração e os marcadores
  /// ("1.", "2)", "-") de uma lista copiada de outro lugar.
  static List<String> lerNomes(String texto) {
    final linhas = [
      for (final (i, linha) in texto.split(_fimDaLinha).indexed)
        (numero: i + 1, nome: umEspacoSo(linha.replaceFirst(_marcador, ''))),
    ]..removeWhere((linha) => linha.nome.isEmpty);
    if (linhas.isEmpty) {
      throw DadoInvalidoException('nomes', 'escreva pelo menos um');
    }
    if (linhas.length > _maximoDeNomes) {
      throw DadoInvalidoException(
        'nomes',
        'cadastre até $_maximoDeNomes de cada vez',
      );
    }
    final vistos = <String>{};
    for (final (:numero, :nome) in linhas) {
      if (!pareceNome(nome)) {
        throw DadoInvalidoException(
          'nomes',
          'escreva só o nome em cada linha, sem telefone nem documento '
              '(${_qualLinha(numero, nome)})',
        );
      }
      if (!vistos.add(normalizar(nome))) {
        throw DadoInvalidoException(
          'nomes',
          '${entreAspas(nome)} aparece duas vezes; se são duas pessoas, '
              'escreva o sobrenome ou o apelido de cada uma',
        );
      }
    }
    return [for (final linha in linhas) linha.nome];
  }

  /// Se [texto] é só um nome, sem telefone nem documento junto.
  static bool pareceNome(String texto) =>
      _letra.hasMatch(texto) && !_naoENome.hasMatch(texto);

  /// Onde está o engano, só com o nome que houver na linha. O recado vai no
  /// endereço da página, que o servidor anota: telefone, documento e e-mail
  /// não podem ir junto.
  static String _qualLinha(int numero, String linha) {
    final nome = _soONome.firstMatch(linha)?[0]?.trim();
    return nome == null
        ? 'linha $numero'
        : 'linha $numero, ${entreAspas(nome)}';
  }

  static final _fimDaLinha = RegExp(r'\r\n?|\n');
  static final _soONome = RegExp(r"\p{L}{2}[\p{L}\s']*", unicode: true);
  static final _marcador = RegExp(r'^\s*(?:\d{1,3}\b\s*[.):ºª–-]*|[-•*–])\s*');
  static final _letra = RegExp(r'\p{L}', unicode: true);

  /// Sinal de outra coluna colada junto. "Zé 2" pode: é o segundo Zé.
  static final _naoENome = RegExp(r'[;@]|(?:\d\D*){4}');

  /// Cadastra quem chegou no [dia]. Quem já tinha cadastro e estava fora
  /// volta para a equipe.
  Future<ChegadaDeTemporarios> chegaram(
    List<String> nomes,
    DateTime dia,
  ) async {
    final naEquipe = {
      for (final p in await _pessoas.listar()) normalizar(p.nome): p,
    };
    final novos = <PessoaEquipe>[];
    final voltaram = <PessoaEquipe>[];
    final jaEstavam = <PessoaEquipe>[];
    for (final nome in nomes) {
      final conhecida = naEquipe[normalizar(nome)];
      if (conhecida == null) {
        novos.add(
          PessoaEquipe(
            nome: nome,
            vinculo: VinculoPessoa.temporario,
            dataEntrada: dia,
          ),
        );
      } else {
        (conhecida.ativo ? jaEstavam : voltaram).add(conhecida);
      }
    }
    for (final p in novos) {
      await _pessoas.salvar(p);
    }
    for (final p in voltaram) {
      await _voltar(p, dia);
    }
    return ChegadaDeTemporarios(
      novos: novos,
      voltaram: voltaram,
      jaEstavam: jaEstavam,
    );
  }

  Future<void> _voltar(PessoaEquipe pessoa, DateTime dia) async {
    pessoa
      ..vinculo = VinculoPessoa.temporario
      ..chegar(dia);
    await _pessoas.salvar(pessoa);
  }

  /// Tira da equipe quem foi embora no [dia]: ou saem todos, ou ninguém.
  Future<List<PessoaEquipe>> sairam(Set<int> ids, DateTime dia) async {
    if (ids.isEmpty) {
      throw DadoInvalidoException('saída', 'marque quem foi embora');
    }
    final saem = [
      for (final p in await _pessoas.listar())
        if (ids.contains(p.id) && p.ativo) p,
    ];
    if (saem.length != ids.length) {
      throw DadoInvalidoException(
        'saída',
        'alguém marcado já tinha saído; confira a lista e marque de novo',
      );
    }
    for (final p in saem) {
      p.conferirSaida(dia);
    }
    for (final p in saem) {
      p.sair(dia);
      await _pessoas.salvar(p);
    }
    return saem;
  }

  /// Quem tinha saído voltou no [dia].
  Future<PessoaEquipe> voltou(int id, DateTime dia) async {
    final pessoa = await _pessoas.buscarPorId(id);
    if (pessoa == null) {
      throw DadoInvalidoException('pessoa', 'escolha alguém da lista');
    }
    if (pessoa.ativo) {
      throw DadoInvalidoException('pessoa', '${pessoa.nome} já está na equipe');
    }
    final saida = pessoa.dataSaida;
    if (saida != null && dia.isBefore(saida)) {
      throw DadoInvalidoException(
        'chegada',
        '${pessoa.nome} saiu em ${formatarData(saida)}; confira a data',
      );
    }
    await _voltar(pessoa, dia);
    return pessoa;
  }
}
