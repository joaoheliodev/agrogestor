import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/segredo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/exceptions/agrogestor_exception.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:crypto/crypto.dart';

/// Falha ao entrar: PIN errado, usuário bloqueado ou desativado.
///
/// A mensagem já vem pronta para mostrar na tela do celular.
class AcessoNegadoException extends AgroGestorException {
  const AcessoNegadoException(super.mensagem);
}

/// Login do registro pelo celular: confere PIN ou senha, bloqueia quem erra
/// demais e emite a chave da sessão (guardada num cookie).
///
/// A chave da sessão é assinada com [chaveAssinatura] (HMAC-SHA256), então o
/// servidor não precisa guardar sessões: elas continuam valendo depois de um
/// reinício, enquanto a chave for a mesma. Desativar o usuário ou trocar o
/// PIN derruba a sessão na hora: cada pedido confere se ele ainda está ativo
/// e se a versão da sessão ainda é a atual.
class Autenticacao {
  final CampoRepository _repo;
  final List<int> _chave;
  final DateTime Function() _agora;

  /// Voltas do PBKDF2 nos hashes novos (os testes usam menos, para correr).
  final int voltas;

  /// Quantos erros seguidos bloqueiam o usuário.
  static const errosParaBloquear = 5;

  /// Duração do primeiro bloqueio; cada bloqueio seguido dura o dobro.
  static const tempoDeBloqueio = Duration(minutes: 15);

  /// Bloqueios seguidos a partir dos quais o administrador é avisado.
  static const bloqueiosParaAvisar = 3;

  /// Bloqueios seguidos que travam o usuário até o administrador trocar o
  /// PIN (são no máximo 25 chutes, de um milhão de PINs possíveis).
  static const bloqueiosParaTravar = 5;

  /// Quanto tempo o celular fica conectado sem pedir o PIN de novo.
  static const duracaoDaSessao = Duration(days: 30);

  /// Quanto tempo o administrador fica conectado sem pedir a senha de novo.
  /// Menos que o trabalhador: online, o administrador mexe em tudo (painel,
  /// aprovações, cadastros) e o aparelho pode ficar esquecido aberto.
  static const duracaoSessaoAdministrador = Duration(hours: 12);

  /// Duração da sessão de [usuario], conforme o papel.
  static Duration duracaoPara(UsuarioCampo usuario) =>
      usuario.administrador ? duracaoSessaoAdministrador : duracaoDaSessao;

  /// Segundos que faltam para a [sessao] vencer em [agora] (o `Max-Age` do
  /// cookie), ou `null` se o texto não tiver a forma de uma sessão. Não
  /// confere a assinatura: serve só para o cookie vencer junto com ela.
  static int? segundosParaVencer(String sessao, DateTime agora) {
    final partes = sessao.split('.');
    if (partes.length != 5) {
      return null;
    }
    final expira = int.tryParse(partes[2]);
    if (expira == null) {
      return null;
    }
    final faltam = expira - agora.millisecondsSinceEpoch ~/ 1000;
    return faltam < 0 ? 0 : faltam;
  }

  /// Erros vindos do mesmo endereço (IP) dentro de [tempoDeBloqueio] que
  /// fazem o servidor parar de aceitar tentativas dele.
  static const errosPorEndereco = 20;

  final _errosPorOrigem = <String, List<_Tentativa>>{};
  static final _aleatorio = Random.secure();

  Autenticacao(
    this._repo, {
    required String chaveAssinatura,
    DateTime Function()? agora,
    this.voltas = voltasPadrao,
  }) : _chave = utf8.encode(chaveAssinatura),
       _agora = agora ?? DateTime.now {
    if (chaveAssinatura.length < 16) {
      throw DadoInvalidoException(
        'CAMPO_CHAVE_SESSAO',
        'use pelo menos 16 letras',
      );
    }
  }

  /// Cria um usuário novo, guardando só o hash do segredo.
  ///
  /// Trabalhador usa PIN de 6 números; administrador usa senha com pelo
  /// menos 8 letras. Lança [DadoInvalidoException] se o segredo não servir ou
  /// se o nome já existir.
  Future<UsuarioCampo> criarUsuario({
    required String nome,
    required PapelUsuario papel,
    required String segredo,
    String? por,
    int? porId,
    String origem = '',
  }) async {
    validarSegredo(papel, segredo);
    final hash = await gerarHashSegredoSemTravar(segredo, voltas: voltas);
    // Um cadastro por vez: dois administradores criando o mesmo nome ao
    // mesmo tempo não passam os dois pela conferência.
    final criado = await _umPorVez(_chaveCadastro, () async {
      final existentes = await _repo.listarUsuarios();
      final normalizado = nome.trim().toLowerCase();
      if (existentes.any((u) => u.nome.toLowerCase() == normalizado)) {
        throw DadoInvalidoException('nome do usuário', 'já existe');
      }
      return _repo.salvarUsuario(
        UsuarioCampo(nome: nome, papel: papel, segredoHash: hash),
      );
    });
    RegistroSeguranca.registrar(
      'conta_criada',
      quando: _agora(),
      usuarioId: criado.id,
      usuario: criado.nome,
      papel: criado.papel.codigo,
      porId: porId,
      por: por,
      ip: origem,
    );
    return criado;
  }

  /// Troca o PIN ou a senha, tira o bloqueio e derruba todas as sessões
  /// abertas (celular roubado ou perdido).
  Future<void> trocarSegredo(
    UsuarioCampo usuario,
    String novo, {
    String? por,
    int? porId,
    String origem = '',
  }) async {
    validarSegredo(usuario.papel, novo);
    final hash = await gerarHashSegredoSemTravar(novo, voltas: voltas);
    await _alterar(usuario, (u) {
      u
        ..segredoHash = hash
        ..tentativasErradas = 0
        ..bloqueadoAte = null
        ..bloqueios = 0
        ..versaoSessao += 1;
    });
    RegistroSeguranca.registrar(
      'pin_trocado',
      quando: _agora(),
      usuarioId: usuario.id,
      usuario: usuario.nome,
      papel: usuario.papel.codigo,
      porId: porId,
      por: por,
      ip: origem,
    );
  }

  /// Derruba todas as sessões do usuário sem trocar o PIN.
  Future<void> encerrarSessoes(UsuarioCampo usuario) async {
    await _alterar(usuario, (u) => u.versaoSessao += 1);
  }

  /// Desativa (saiu da fazenda, celular perdido) ou reativa o acesso.
  ///
  /// Desativar derruba as sessões abertas; reativar não as traz de volta.
  Future<void> alterarAtivo(
    UsuarioCampo usuario,
    bool ativo, {
    String? por,
    int? porId,
    String origem = '',
  }) async {
    await _alterar(usuario, (u) {
      if (u.ativo == ativo) {
        return;
      }
      u.ativo = ativo;
      if (!ativo) {
        u.versaoSessao += 1;
      }
    });
    RegistroSeguranca.registrar(
      ativo ? 'conta_reativada' : 'conta_desativada',
      quando: _agora(),
      usuarioId: usuario.id,
      usuario: usuario.nome,
      papel: usuario.papel.codigo,
      porId: porId,
      por: por,
      ip: origem,
    );
  }

  /// Muda o usuário na vez dele: relê do banco, aplica [mudanca], grava e
  /// copia o resultado para [usuario]. Assim uma tentativa de PIN errado que
  /// chegou junto não regrava o PIN velho por cima do novo.
  Future<void> _alterar(
    UsuarioCampo usuario,
    void Function(UsuarioCampo u) mudanca,
  ) {
    return _umPorVez(usuario.id ?? _chaveCadastro, () async {
      final atual =
          (usuario.id == null
              ? null
              : await _repo.buscarUsuario(usuario.id!)) ??
          usuario;
      mudanca(atual);
      await _repo.salvarUsuario(atual);
      if (!identical(atual, usuario)) {
        usuario
          ..ativo = atual.ativo
          ..segredoHash = atual.segredoHash
          ..tentativasErradas = atual.tentativasErradas
          ..bloqueadoAte = atual.bloqueadoAte
          ..bloqueios = atual.bloqueios
          ..versaoSessao = atual.versaoSessao;
      }
    });
  }

  /// Fila por usuário (e uma para cadastros): o que mexe no mesmo usuário
  /// roda um de cada vez. Sem isso, dez PINs errados mandados juntos eram
  /// todos conferidos antes de o primeiro gravar o erro (no MySQL cada
  /// pedido lê a sua cópia), e o bloqueio de 5 erros não valia.
  final _filas = <int, Future<void>>{};
  static const _chaveCadastro = -1;

  Future<T> _umPorVez<T>(int chave, Future<T> Function() acao) async {
    final anterior = _filas[chave] ?? Future<void>.value();
    final minhaVez = Completer<void>();
    final fila = minhaVez.future;
    _filas[chave] = fila;
    try {
      await anterior;
      return await acao();
    } finally {
      minhaVez.complete();
      if (identical(_filas[chave], fila)) {
        _filas.remove(chave);
      }
    }
  }

  /// Usuários que precisam de atenção do administrador: travados ou com
  /// [bloqueiosParaAvisar] bloqueios seguidos (alguém pode estar chutando o
  /// PIN).
  Future<List<UsuarioCampo>> usuariosComAlerta() async {
    return [
      for (final u in await _repo.listarUsuarios())
        if (u.ativo && u.bloqueios >= bloqueiosParaAvisar) u,
    ];
  }

  /// `true` se o usuário está travado até o administrador trocar o PIN.
  static bool travado(UsuarioCampo u) => u.bloqueios >= bloqueiosParaTravar;

  /// Lança [DadoInvalidoException] se [segredo] não serve para o [papel].
  static void validarSegredo(PapelUsuario papel, String segredo) {
    if (papel == PapelUsuario.trabalhador) {
      if (!RegExp(r'^[0-9]{6}$').hasMatch(segredo)) {
        throw DadoInvalidoException('PIN', 'use 6 números');
      }
    } else if (segredo.length < 8) {
      throw DadoInvalidoException('senha', 'use pelo menos 8 letras');
    }
  }

  /// Confere o [segredo] do usuário [usuarioId] e devolve a chave da sessão.
  ///
  /// [origem] é o endereço de quem tenta (IP), para limitar as tentativas
  /// por aparelho. Lança [AcessoNegadoException] com mensagem para a tela.
  Future<String> entrar(
    int usuarioId,
    String segredo, {
    String origem = '',
  }) async {
    final agora = _agora();
    final usuario = await _conferirSegredo(usuarioId, segredo, origem, agora);
    RegistroSeguranca.registrar(
      'login_ok',
      quando: agora,
      usuarioId: usuario.id ?? usuarioId,
      usuario: usuario.nome,
      papel: usuario.papel.codigo,
      ip: origem,
    );
    final expira =
        agora.add(duracaoPara(usuario)).millisecondsSinceEpoch ~/ 1000;
    // Um pedaço ao acaso: dois aparelhos que entram no mesmo segundo
    // recebem sessões diferentes (a folha aberta é presa a uma só).
    final acaso = base64UrlEncode(
      List<int>.generate(9, (_) => _aleatorio.nextInt(256)),
    );
    final corpo = '${usuario.id}.${usuario.versaoSessao}.$expira.$acaso';
    return '$corpo.${_assinar(corpo)}';
  }

  /// Pede a senha de novo antes de algo sensível (abrir a folha, criar
  /// administrador). Conta erro e bloqueia como no login: não serve para
  /// chutar a senha de quem esqueceu o painel aberto.
  ///
  /// [motivo] vai para o log de segurança (ex.: `abrir_folha`). Lança
  /// [AcessoNegadoException] se a senha não conferir.
  Future<UsuarioCampo> confirmarSenha(
    int usuarioId,
    String segredo, {
    required String motivo,
    String origem = '',
  }) async {
    final agora = _agora();
    final usuario = await _conferirSegredo(usuarioId, segredo, origem, agora);
    RegistroSeguranca.registrar(
      'senha_confirmada',
      quando: agora,
      motivo: motivo,
      usuarioId: usuario.id ?? usuarioId,
      usuario: usuario.nome,
      papel: usuario.papel.codigo,
      ip: origem,
    );
    return usuario;
  }

  /// Confere o segredo com os limites de erro do usuário e do aparelho.
  Future<UsuarioCampo> _conferirSegredo(
    int usuarioId,
    String segredo,
    String origem,
    DateTime agora,
  ) async {
    _limparErrosAntigos(origem, agora);
    if ((_errosPorOrigem[origem]?.length ?? 0) >= errosPorEndereco) {
      RegistroSeguranca.registrar(
        'login_falhou',
        quando: agora,
        motivo: 'limite_endereco',
        usuarioId: usuarioId,
        ip: origem,
      );
      throw const AcessoNegadoException(
        'Muitas tentativas erradas deste aparelho. Espere 15 minutos.',
      );
    }

    // Conta a tentativa como errada já na chegada (e tira se der certo):
    // pedidos que chegam juntos também esbarram no limite do aparelho.
    final marca = _anotarErro(origem, agora);
    final UsuarioCampo usuario;
    try {
      usuario = await _umPorVez(usuarioId, () async {
        final usuario = await _repo.buscarUsuario(usuarioId);
        if (usuario == null || !usuario.ativo) {
          RegistroSeguranca.registrar(
            'login_falhou',
            quando: agora,
            motivo: 'usuario_inexistente',
            usuarioId: usuarioId,
            usuario: usuario?.nome,
            papel: usuario?.papel.codigo,
            ip: origem,
          );
          throw const AcessoNegadoException('Usuário ou PIN errado.');
        }
        if (travado(usuario)) {
          // Já travado não conta como erro do aparelho (não conferiu PIN).
          _tirarErro(origem, marca);
          RegistroSeguranca.registrar(
            'login_falhou',
            quando: agora,
            motivo: 'travado',
            usuarioId: usuario.id ?? usuarioId,
            usuario: usuario.nome,
            papel: usuario.papel.codigo,
            ip: origem,
          );
          throw const AcessoNegadoException(
            'Acesso travado por muitos PINs errados. Peça ao administrador '
            'um PIN novo.',
          );
        }
        final bloqueio = usuario.bloqueadoAte;
        if (bloqueio != null && bloqueio.isAfter(agora)) {
          _tirarErro(origem, marca);
          RegistroSeguranca.registrar(
            'login_falhou',
            quando: agora,
            motivo: 'bloqueado',
            usuarioId: usuario.id ?? usuarioId,
            usuario: usuario.nome,
            papel: usuario.papel.codigo,
            ip: origem,
          );
          throw AcessoNegadoException(
            'Acesso bloqueado por errar o PIN $errosParaBloquear vezes. '
            'Tente de novo depois das ${_hora(bloqueio)}.',
          );
        }

        if (!await conferirSegredoSemTravar(segredo, usuario.segredoHash)) {
          usuario.tentativasErradas++;
          final bloqueou = usuario.tentativasErradas >= errosParaBloquear;
          if (bloqueou) {
            // Cada bloqueio seguido dura o dobro: 15 min, 30 min, 1 h, 2 h...
            final duracao = tempoDeBloqueio * (1 << usuario.bloqueios);
            usuario
              ..tentativasErradas = 0
              ..bloqueios += 1
              ..bloqueadoAte = agora.add(duracao);
          }
          await _repo.salvarUsuario(usuario);
          RegistroSeguranca.registrar(
            'login_falhou',
            quando: agora,
            motivo: 'pin_errado',
            usuarioId: usuario.id ?? usuarioId,
            usuario: usuario.nome,
            papel: usuario.papel.codigo,
            ip: origem,
          );
          if (bloqueou) {
            RegistroSeguranca.registrar(
              'usuario_bloqueado',
              quando: agora,
              usuarioId: usuario.id ?? usuarioId,
              usuario: usuario.nome,
              papel: usuario.papel.codigo,
              ip: origem,
            );
          }
          throw const AcessoNegadoException('Usuário ou PIN errado.');
        }

        if (usuario.tentativasErradas != 0 ||
            usuario.bloqueadoAte != null ||
            usuario.bloqueios != 0) {
          usuario
            ..tentativasErradas = 0
            ..bloqueadoAte = null
            ..bloqueios = 0;
          await _repo.salvarUsuario(usuario);
        }
        return usuario;
      });
      _tirarErro(origem, marca);
    } on AcessoNegadoException {
      rethrow;
    } catch (_) {
      // Banco fora do ar não é PIN errado.
      _tirarErro(origem, marca);
      rethrow;
    }
    return usuario;
  }

  /// Devolve o usuário da [sessao], ou null se ela for inválida, tiver
  /// vencido ou o usuário tiver sido desativado.
  Future<UsuarioCampo?> usuarioDaSessao(String? sessao) async {
    if (sessao == null) {
      return null;
    }
    final partes = sessao.split('.');
    if (partes.length != 5) {
      return null;
    }
    final corpo = '${partes[0]}.${partes[1]}.${partes[2]}.${partes[3]}';
    if (!iguaisEmTempoConstante(
      utf8.encode(_assinar(corpo)),
      utf8.encode(partes[4]),
    )) {
      return null;
    }
    final id = int.tryParse(partes[0]);
    final versao = int.tryParse(partes[1]);
    final expira = int.tryParse(partes[2]);
    if (id == null || versao == null || expira == null) {
      return null;
    }
    if (_agora().millisecondsSinceEpoch ~/ 1000 > expira) {
      return null;
    }
    final usuario = await _repo.buscarUsuario(id);
    if (usuario == null || !usuario.ativo || usuario.versaoSessao != versao) {
      return null;
    }
    return usuario;
  }

  String _assinar(String corpo) {
    final mac = Hmac(sha256, _chave).convert(utf8.encode(corpo));
    return base64UrlEncode(mac.bytes).replaceAll('=', '');
  }

  _Tentativa _anotarErro(String origem, DateTime agora) {
    final marca = _Tentativa(agora);
    (_errosPorOrigem[origem] ??= []).add(marca);
    return marca;
  }

  void _tirarErro(String origem, _Tentativa marca) {
    final lista = _errosPorOrigem[origem];
    lista?.removeWhere((t) => identical(t, marca));
    if (lista != null && lista.isEmpty) {
      _errosPorOrigem.remove(origem);
    }
  }

  void _limparErrosAntigos(String origem, DateTime agora) {
    final lista = _errosPorOrigem[origem];
    if (lista == null) {
      return;
    }
    lista.removeWhere((t) => agora.difference(t.quando) > tempoDeBloqueio);
    if (lista.isEmpty) {
      _errosPorOrigem.remove(origem);
    }
  }

  static String _hora(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}';
}

/// Uma tentativa de entrar, contada no limite do aparelho.
class _Tentativa {
  final DateTime quando;
  _Tentativa(this.quando);
}
