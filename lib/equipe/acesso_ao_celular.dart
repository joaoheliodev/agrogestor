import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Quem da equipe entra no celular e quem pode passar a entrar.
class AcessoAoCelular {
  final List<UsuarioCampo> _usuarios;
  final Map<int, UsuarioCampo> _porId;
  final Map<int, PessoaEquipe> _donos;

  AcessoAoCelular(this._usuarios, Iterable<PessoaEquipe> equipe)
    : _porId = {for (final u in _usuarios) u.id!: u},
      _donos = {for (final p in equipe) ?p.usuarioCampoId: p};

  /// O login da [pessoa], ativo ou não.
  UsuarioCampo? loginDe(PessoaEquipe pessoa) => _porId[pessoa.usuarioCampoId];

  /// Se a [pessoa] entra no celular com um PIN. Administrador não conta: ele
  /// entra com a senha dele.
  bool usa(PessoaEquipe pessoa) {
    final login = loginDe(pessoa);
    return login != null && login.ativo && !login.administrador;
  }

  /// O login que a [pessoa] vai usar se ganhar um PIN: o que ela já teve ou um
  /// solto com o nome dela. `null` quando é preciso criar.
  UsuarioCampo? loginPara(PessoaEquipe pessoa) =>
      loginDe(pessoa) ??
      _usuarios.where((u) => mesmoNome(u.nome, pessoa.nome)).firstOrNull;

  /// Por que não dá para dar um PIN à [pessoa], ou `null` quando dá.
  String? impedimento(PessoaEquipe pessoa) {
    final nome = pessoa.nome;
    if (usa(pessoa)) {
      return '$nome já usa o celular. O PIN se troca em Usam o celular.';
    }
    if (!pessoa.ativo) {
      return '$nome está fora da equipe. Reative o cadastro antes de dar o '
          'acesso.';
    }
    final login = loginPara(pessoa);
    if (login == null) {
      return null;
    }
    if (login.administrador) {
      return login.id == pessoa.usuarioCampoId
          ? '$nome é administrador e já entra com a senha dele.'
          : 'Já existe um administrador chamado ${login.nome}. Para dar um PIN, '
                'escreva o nome desta pessoa de outro jeito.';
    }
    final dono = _donos[login.id];
    return dono == null || dono.id == pessoa.id
        ? null
        : 'No celular, ${login.nome} já é o acesso de ${dono.nome}. Escreva o '
              'nome desta pessoa de outro jeito.';
  }
}
