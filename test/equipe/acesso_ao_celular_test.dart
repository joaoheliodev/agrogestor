import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/equipe/acesso_ao_celular.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:test/test.dart';

void main() {
  UsuarioCampo login(
    int id,
    String nome, {
    bool ativo = true,
    PapelUsuario papel = PapelUsuario.trabalhador,
  }) => UsuarioCampo(
    id: id,
    nome: nome,
    papel: papel,
    segredoHash: 'inventado',
    ativo: ativo,
  );

  PessoaEquipe pessoa(int id, String nome, {int? usuario, bool ativo = true}) =>
      PessoaEquipe(id: id, nome: nome, usuarioCampoId: usuario, ativo: ativo);

  test('usa o celular só quem tem um login de trabalhador ativo', () {
    final equipe = [
      pessoa(1, 'Ana Teste', usuario: 1),
      pessoa(2, 'Bento Teste', usuario: 2),
      pessoa(3, 'Cida Teste', usuario: 3),
      pessoa(4, 'Davi Teste'),
      pessoa(5, 'Elza Teste', usuario: 99),
    ];
    final acesso = AcessoAoCelular([
      login(1, 'Ana Teste'),
      login(2, 'Bento Teste', ativo: false),
      login(3, 'Cida Teste', papel: PapelUsuario.administrador),
    ], equipe);
    expect(
      [for (final p in equipe) acesso.usa(p)],
      [true, false, false, false, false],
    );
  });

  test('ganha de volta o login que já teve, ou um solto com o nome dela', () {
    final ana = pessoa(1, 'Ana Teste', usuario: 1);
    final bento = pessoa(2, 'bento  teste');
    final cida = pessoa(3, 'Cida Teste');
    final acesso = AcessoAoCelular(
      [login(1, 'Aninha', ativo: false), login(2, 'Bento Teste', ativo: false)],
      [ana, bento, cida],
    );
    expect(acesso.loginPara(ana)?.id, 1);
    expect(acesso.loginPara(bento)?.id, 2);
    expect(acesso.loginPara(cida), isNull);
    for (final p in [ana, bento, cida]) {
      expect(acesso.impedimento(p), isNull, reason: p.nome);
    }
  });

  test('diz por que não dá para dar o PIN', () {
    final ana = pessoa(1, 'Ana Teste', usuario: 1);
    final bento = pessoa(2, 'Bento Teste', ativo: false);
    final cida = pessoa(3, 'Cida Teste', usuario: 3);
    final davi = pessoa(4, 'Davi Teste');
    final elza = pessoa(5, 'Elza Teste');
    final maria = pessoa(6, 'Maria Teste', usuario: 5);
    final acesso = AcessoAoCelular(
      [
        login(1, 'Ana Teste'),
        login(3, 'Cida Teste', papel: PapelUsuario.administrador),
        login(4, 'Davi Teste', papel: PapelUsuario.administrador),
        login(5, 'Elza Teste'),
      ],
      [ana, bento, cida, davi, elza, maria],
    );
    for (final (quem, motivo) in [
      (ana, 'já usa o celular'),
      (bento, 'está fora da equipe'),
      (cida, 'já entra com a senha dele'),
      (davi, 'Já existe um administrador chamado Davi Teste'),
      (elza, 'No celular, Elza Teste já é o acesso de Maria Teste'),
    ]) {
      expect(acesso.impedimento(quem), contains(motivo), reason: quem.nome);
    }
  });
}
