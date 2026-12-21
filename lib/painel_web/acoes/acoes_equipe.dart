import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/painel_web/paginas_entrada.dart';
import 'package:caderno_fazenda/repositories/memoria/estoque_auditoria_memoria.dart';

/// Quem é o dono, pelo nome do administrador em `SYSTEMAGRO_DONO`.
///
/// Só o dono cria administradores, troca a senha deles e vê a folha. Sem
/// `SYSTEMAGRO_DONO`, ninguém é dono (essas partes ficam desligadas).
bool ehDonoDaFazenda(UsuarioCampo? usuario, String? dono) {
  final nome = dono?.trim().toLowerCase() ?? '';
  return usuario != null &&
      usuario.administrador &&
      usuario.ativo &&
      nome.isNotEmpty &&
      usuario.nome.trim().toLowerCase() == nome;
}

/// Resultado de uma ação da aba **Equipe**: a mensagem e, quando a pessoa
/// trocou a própria senha, a sessão nova (a antiga deixa de valer).
class ResultadoEquipe {
  final String mensagem;
  final String? sessaoNova;

  const ResultadoEquipe(this.mensagem, {this.sessaoNova});
}

/// Ações HTTP da aba **Equipe**: desativar e reativar trabalhador, trocar a
/// própria senha e, só para o dono, cuidar dos administradores.
///
/// Toda ação que mexe em administrador pede a senha do dono de novo (quem
/// achar o painel aberto não cria um administrador para si). O PIN e a
/// senha nunca vão para a auditoria nem para o log.
class AcoesEquipe {
  final Autenticacao _auth;
  final CampoRepository _repo;
  final AuditoriaMemoria _auditoria;

  /// Nome do dono (`SYSTEMAGRO_DONO`), ou null.
  final String? dono;

  AcoesEquipe(this._auth, this._repo, this._auditoria, {this.dono});

  /// Desativa ou reativa um trabalhador. Qualquer administrador pode.
  Future<String> alternarTrabalhador(
    Map<String, List<String>> form, {
    UsuarioCampo? admin,
    String origem = '',
  }) async {
    final alvo = await _usuario(form, 'usuario_id');
    if (alvo.administrador) {
      throw const FormatException('Escolha um trabalhador.');
    }
    final ativar = !alvo.ativo;
    await _auth.alterarAtivo(
      alvo,
      ativar,
      por: admin?.nome ?? 'painel do escritório',
      porId: admin?.id,
      origem: origem,
    );
    _registrar(alvo, ativar ? 'Reativado' : 'Desativado', admin);
    return ativar
        ? '"${alvo.nome}" pode entrar no celular de novo.'
        : '"${alvo.nome}" foi desativado e saiu de todos os aparelhos.';
  }

  /// O administrador logado troca a própria senha (pede a atual).
  Future<ResultadoEquipe> trocarMinhaSenha(
    Map<String, List<String>> form, {
    required UsuarioCampo admin,
    String origem = '',
    String? aparelho,
  }) async {
    final atual = _senha(form, 'senha_atual', 'senha atual');
    final nova = _senhaNovaConferida(form);
    await _confirmar(admin, atual, 'trocar_minha_senha', origem, aparelho);
    await _auth.trocarSegredo(
      admin,
      nova,
      por: admin.nome,
      porId: admin.id,
      origem: origem,
    );
    _registrar(admin, 'Trocou a própria senha', admin);
    // Trocar a senha derruba todas as sessões, inclusive esta: entra de
    // novo com a senha nova para a pessoa não ser jogada para fora.
    final sessao = await _auth.entrar(admin.id!, nova, origem: origem);
    return ResultadoEquipe(
      'Senha trocada. Os outros aparelhos em que você estava logado saíram.',
      sessaoNova: sessao,
    );
  }

  /// O dono cria um administrador novo.
  Future<String> novoAdministrador(
    Map<String, List<String>> form, {
    required UsuarioCampo? logado,
    String origem = '',
    String? aparelho,
  }) async {
    final donoLogado = _exigirDono(logado);
    final nome = form['nome']?.firstOrNull?.trim() ?? '';
    if (nome.isEmpty) {
      throw const FormatException('Preencha o nome do administrador.');
    }
    final senha = _senhaNovaConferida(form);
    await _confirmar(
      donoLogado,
      _senha(form, 'senha_dono', 'sua senha'),
      'novo_administrador',
      origem,
      aparelho,
    );
    final criado = await _auth.criarUsuario(
      nome: nome,
      papel: PapelUsuario.administrador,
      segredo: senha,
      por: donoLogado.nome,
      porId: donoLogado.id,
      origem: origem,
    );
    _registrar(criado, 'Administrador criado', donoLogado, acao: 'CADASTRO');
    return 'Administrador "${criado.nome}" criado. Passe a senha para ele '
        'pessoalmente; ele pode trocar depois em Equipe.';
  }

  /// O dono troca a senha de outro administrador (esqueceu ou travou).
  Future<String> trocarSenhaAdministrador(
    Map<String, List<String>> form, {
    required UsuarioCampo? logado,
    String origem = '',
    String? aparelho,
  }) async {
    final donoLogado = _exigirDono(logado);
    final alvo = await _outroAdministrador(form, donoLogado);
    final nova = _senhaNovaConferida(form);
    await _confirmar(
      donoLogado,
      _senha(form, 'senha_dono', 'sua senha'),
      'trocar_senha_administrador',
      origem,
      aparelho,
    );
    await _auth.trocarSegredo(
      alvo,
      nova,
      por: donoLogado.nome,
      porId: donoLogado.id,
      origem: origem,
    );
    _registrar(alvo, 'Senha trocada pelo dono', donoLogado);
    return 'Senha de "${alvo.nome}" trocada. Ele saiu de todos os aparelhos.';
  }

  /// O dono desativa ou reativa outro administrador.
  Future<String> alternarAdministrador(
    Map<String, List<String>> form, {
    required UsuarioCampo? logado,
    String origem = '',
    String? aparelho,
  }) async {
    final donoLogado = _exigirDono(logado);
    final alvo = await _outroAdministrador(form, donoLogado);
    await _confirmar(
      donoLogado,
      _senha(form, 'senha_dono', 'sua senha'),
      alvo.ativo ? 'desativar_administrador' : 'reativar_administrador',
      origem,
      aparelho,
    );
    final ativar = !alvo.ativo;
    await _auth.alterarAtivo(
      alvo,
      ativar,
      por: donoLogado.nome,
      porId: donoLogado.id,
      origem: origem,
    );
    _registrar(alvo, ativar ? 'Reativado' : 'Desativado', donoLogado);
    return ativar
        ? '"${alvo.nome}" pode entrar no painel de novo.'
        : '"${alvo.nome}" foi desativado e saiu de todos os aparelhos.';
  }

  UsuarioCampo _exigirDono(UsuarioCampo? logado) {
    if ((dono ?? '').trim().isEmpty) {
      throw const FormatException(
        'O servidor ainda não sabe quem é o dono: coloque SYSTEMAGRO_DONO '
        'no .env do servidor.',
      );
    }
    if (!ehDonoDaFazenda(logado, dono)) {
      throw const FormatException('Só o dono cuida dos administradores.');
    }
    return logado!;
  }

  Future<UsuarioCampo> _outroAdministrador(
    Map<String, List<String>> form,
    UsuarioCampo donoLogado,
  ) async {
    final alvo = await _usuario(form, 'usuario_id');
    if (!alvo.administrador) {
      throw const FormatException('Escolha um administrador.');
    }
    if (alvo.id == donoLogado.id) {
      throw const FormatException(
        'Para a sua própria senha, use "Minha senha".',
      );
    }
    return alvo;
  }

  Future<UsuarioCampo> _usuario(
    Map<String, List<String>> form,
    String campo,
  ) async {
    final id = int.tryParse(form[campo]?.firstOrNull?.trim() ?? '');
    final usuario = id == null ? null : await _repo.buscarUsuario(id);
    if (usuario == null) {
      throw const FormatException('Escolha uma pessoa da lista.');
    }
    return usuario;
  }

  Future<void> _confirmar(
    UsuarioCampo quem,
    String senha,
    String motivo,
    String origem, [
    String? aparelho,
  ]) async {
    try {
      await _auth.confirmarSenha(
        quem.id!,
        senha,
        motivo: motivo,
        origem: origem,
        aparelho: aparelho,
      );
    } on AcessoNegadoException catch (erro) {
      final texto = mensagemDeLoginDoPainel(erro.mensagem);
      throw FormatException(
        texto == 'Nome ou senha errados.'
            ? 'A sua senha não confere. Nada foi mudado.'
            : texto,
      );
    }
  }

  static String _senha(
    Map<String, List<String>> form,
    String campo,
    String rotulo,
  ) {
    // Senha não leva trim: espaço pode fazer parte dela.
    final valor = form[campo]?.firstOrNull ?? '';
    if (valor.isEmpty) {
      throw FormatException('Preencha "$rotulo".');
    }
    return valor;
  }

  static String _senhaNovaConferida(Map<String, List<String>> form) {
    final nova = _senha(form, 'senha_nova', 'senha nova');
    final repetida = form['senha_repetida']?.firstOrNull ?? '';
    if (nova != repetida) {
      throw const FormatException(
        'A senha nova e a repetição não são iguais. Nada foi mudado.',
      );
    }
    Autenticacao.validarSegredo(PapelUsuario.administrador, nova);
    return nova;
  }

  void _registrar(
    UsuarioCampo alvo,
    String resumo,
    UsuarioCampo? por, {
    String acao = 'ALTERACAO',
  }) {
    _auditoria.registrar(
      tabela: 'usuario_campo',
      chaveRegistro: '${alvo.id}',
      acao: acao,
      resumo: '$resumo: ${alvo.nome}',
      origem: por?.nome ?? 'painel do escritório',
    );
  }
}
