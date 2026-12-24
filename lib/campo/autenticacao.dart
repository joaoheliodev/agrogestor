import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/segredo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:crypto/crypto.dart';

/// Falha ao entrar: PIN errado, usuário bloqueado ou desativado.
///
/// A mensagem já vem pronta para mostrar na tela do celular.
class AcessoNegadoException extends SystemAgroException {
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
///
/// **Aparelho conhecido** (cookie de aparelho, como recomenda a OWASP): o
/// celular ou computador em que a pessoa já entrou guarda um sinal assinado
/// ([aparelhoDepoisDeEntrar]). Com ele, o login não olha o bloqueio da conta,
/// só os erros daquele aparelho. Assim quem chuta PIN pela internet bloqueia
/// (ou trava) a conta só para aparelhos desconhecidos, e o dono da conta
/// continua entrando no aparelho de sempre. O limite por endereço
/// ([errosPorEndereco]) vale para todos.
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

  /// Bloqueios seguidos que travam o trabalhador até o administrador trocar
  /// o PIN (são no máximo 25 chutes, de um milhão de PINs possíveis). Trava
  /// só para aparelhos desconhecidos: no celular em que ele já entrou, ele
  /// continua entrando. Administrador nunca trava (ver
  /// [bloqueioMaximoAdministrador]).
  static const bloqueiosParaTravar = 5;

  /// Bloqueio mais longo de um administrador. Ele não trava de vez: se
  /// travasse, qualquer pessoa na internet deixaria o dono fora do painel
  /// em todo aparelho novo, e só daria para destravar pelo servidor.
  static const bloqueioMaximoAdministrador = Duration(hours: 1);

  /// Por quanto tempo um aparelho em que a pessoa entrou continua conhecido
  /// (o cookie de aparelho vence junto).
  static const duracaoDoAparelho = Duration(days: 365);

  /// Quantas pessoas um aparelho lembra (o celular da turma, o computador do
  /// escritório).
  static const pessoasPorAparelho = 8;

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
  /// fazem o servidor parar de aceitar tentativas dele. No IPv6, a rede
  /// inteira da pessoa conta como um endereço (ver [enderecoParaContar]).
  static const errosPorEndereco = 20;

  /// O endereço usado na conta de [errosPorEndereco].
  ///
  /// No IPv4 é o próprio IP. No IPv6 da internet, cada casa ou celular recebe
  /// uma rede (/64) com IPs de sobra para trocar a cada chute, então vale a
  /// rede: os quatro primeiros grupos. O log de segurança continua com o IP
  /// completo.
  static String enderecoParaContar(String origem) {
    final ip = InternetAddress.tryParse(origem);
    if (ip == null || ip.type != InternetAddressType.IPv6) {
      return origem;
    }
    final bytes = ip.rawAddress;
    // Só os IPs da internet (2000::/3). Na rede local, todos os aparelhos
    // têm a mesma rede (fe80::, fd00::) e cada um conta sozinho.
    if (bytes[0] & 0xe0 != 0x20) {
      return origem;
    }
    final grupos = [
      for (var i = 0; i < 8; i += 2)
        (bytes[i] << 8 | bytes[i + 1]).toRadixString(16),
    ];
    return '${grupos.join(':')}::/64';
  }

  final _errosPorOrigem = <String, List<_Tentativa>>{};

  /// Erros de PIN de cada aparelho conhecido (pela marca do cookie). Fica
  /// só na memória: um reinício zera, o que só devolve 5 tentativas a quem
  /// tem o próprio aparelho na mão.
  final _aparelhos = <String, _ErrosDoAparelho>{};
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
      // Como o banco compara: sem ligar para acento nem maiúscula.
      final repetido = existentes
          .where((u) => mesmoNome(u.nome, nome))
          .firstOrNull;
      if (repetido != null) {
        throw DadoInvalidoException(
          'nome do usuário',
          'já existe "${repetido.nome}"',
        );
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
  ///
  /// Também invalida o cookie de aparelho conhecido, porque cada sinal do
  /// cookie é preso à `versaoSessao` atual.
  Future<void> encerrarSessoes(
    UsuarioCampo usuario, {
    String? por,
    int? porId,
    String origem = '',
    String? motivo,
  }) async {
    await _alterar(usuario, (u) => u.versaoSessao += 1);
    RegistroSeguranca.registrar(
      'sessoes_encerradas',
      quando: _agora(),
      motivo: motivo,
      usuarioId: usuario.id,
      usuario: usuario.nome,
      papel: usuario.papel.codigo,
      porId: porId,
      por: por,
      ip: origem,
    );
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

  /// `true` se o trabalhador está travado (para aparelhos desconhecidos) até
  /// o administrador trocar o PIN. Administrador nunca trava.
  static bool travado(UsuarioCampo u) =>
      !u.administrador && u.bloqueios >= bloqueiosParaTravar;

  /// Quanto dura o próximo bloqueio de [u]: 15 min, 30 min, 1 h, 2 h...
  /// (o administrador para em [bloqueioMaximoAdministrador]).
  static Duration duracaoDoProximoBloqueio(UsuarioCampo u) {
    final duracao = tempoDeBloqueio * (1 << min(u.bloqueios, 16));
    return u.administrador && duracao > bloqueioMaximoAdministrador
        ? bloqueioMaximoAdministrador
        : duracao;
  }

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
  /// por endereço. [aparelho] é o cookie de aparelho (ou null): se ele
  /// mostrar que a pessoa já entrou neste aparelho, o bloqueio da conta não
  /// vale aqui (ver [Autenticacao]). Depois de entrar, grave o cookie de
  /// [aparelhoDepoisDeEntrar]. Lança [AcessoNegadoException] com mensagem
  /// para a tela.
  Future<String> entrar(
    int usuarioId,
    String segredo, {
    String origem = '',
    String? aparelho,
  }) async {
    final agora = _agora();
    final resultado = await _conferirSegredo(
      usuarioId,
      segredo,
      origem,
      agora,
      aparelho,
    );
    final usuario = resultado.usuario;
    RegistroSeguranca.registrar(
      'login_ok',
      quando: agora,
      usuarioId: usuario.id ?? usuarioId,
      usuario: usuario.nome,
      papel: usuario.papel.codigo,
      ip: origem,
      aparelhoConhecido: resultado.aparelhoConhecido,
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
  /// [motivo] vai para o log de segurança (ex.: `abrir_folha`). [aparelho] é
  /// o cookie de aparelho, como em [entrar]. Lança [AcessoNegadoException]
  /// se a senha não conferir.
  Future<UsuarioCampo> confirmarSenha(
    int usuarioId,
    String segredo, {
    required String motivo,
    String origem = '',
    String? aparelho,
  }) async {
    final agora = _agora();
    final resultado = await _conferirSegredo(
      usuarioId,
      segredo,
      origem,
      agora,
      aparelho,
    );
    final usuario = resultado.usuario;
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

  /// Confere o segredo com os limites de erro do endereço e, conforme o
  /// [aparelho], os do aparelho conhecido ou os da conta.
  Future<({UsuarioCampo usuario, bool aparelhoConhecido})> _conferirSegredo(
    int usuarioId,
    String segredo,
    String origem,
    DateTime agora,
    String? aparelho,
  ) async {
    _limparErrosAntigos(origem, agora);
    final erros = _errosPorOrigem[enderecoParaContar(origem)]?.length ?? 0;
    if (erros >= errosPorEndereco) {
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
    final ({UsuarioCampo usuario, bool aparelhoConhecido}) resultado;
    try {
      resultado = await _umPorVez(usuarioId, () async {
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
        final conhecido = _aparelhoConhecido(aparelho, usuario, agora);
        if (conhecido != null) {
          final logado = await _conferirNoAparelhoConhecido(
            usuario,
            segredo,
            conhecido,
            origem,
            marca,
            agora,
          );
          return (usuario: logado, aparelhoConhecido: true);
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
            final duracao = duracaoDoProximoBloqueio(usuario);
            usuario
              ..tentativasErradas = 0
              ..bloqueios += 1
              ..bloqueadoAte = agora.add(duracao);
          }
          await _repo.salvarUsuario(usuario);
          RegistroSeguranca.registrar(
            'login_falhou',
            quando: agora,
            motivo: _motivoDoSegredoErrado(usuario, segredo),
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
        return (usuario: usuario, aparelhoConhecido: false);
      });
      _tirarErro(origem, marca);
    } on AcessoNegadoException {
      rethrow;
    } catch (_) {
      // Banco fora do ar não é PIN errado.
      _tirarErro(origem, marca);
      rethrow;
    }
    return resultado;
  }

  /// Para trabalhador, PIN com qualquer caractere além de dígitos é registrado
  /// como `formato_invalido` (sem nunca gravar o texto digitado). Senha de
  /// administrador pode conter letras e símbolos.
  static String _motivoDoSegredoErrado(UsuarioCampo usuario, String segredo) {
    if (usuario.papel == PapelUsuario.trabalhador &&
        RegExp(r'[^0-9]').hasMatch(segredo)) {
      return 'formato_invalido';
    }
    return 'pin_errado';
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

  /// Valor novo do cookie de aparelho depois de [sessao] (um [entrar] que
  /// deu certo): passa a lembrar este aparelho para o dono da sessão, sem
  /// esquecer as outras pessoas que já entraram nele (até
  /// [pessoasPorAparelho]; a mais antiga sai primeiro).
  ///
  /// O sinal de cada pessoa é assinado e preso à versão da sessão: trocar o
  /// PIN, desativar ou derrubar as sessões faz o aparelho ser desconhecido
  /// de novo. Devolve `null` se [sessao] não for uma sessão válida (aí o
  /// cookie fica como está).
  String? aparelhoDepoisDeEntrar(String sessao, String? aparelhoAtual) {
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
    if (id == null || versao == null) {
      return null;
    }
    final agora = _agora();
    final outros = [
      for (final texto in _tokensDoCookie(aparelhoAtual))
        if (_lerTokenDeAparelho(texto, agora) case final t?
            when t.usuarioId != id)
          t.texto,
    ];
    return [
      _novoTokenDeAparelho(id, versao, agora),
      ...outros.take(pessoasPorAparelho - 1),
    ].join('~');
  }

  /// A marca do aparelho se [aparelho] mostra que [usuario] já entrou nele
  /// (sinal com assinatura certa, da versão atual da sessão e dentro de
  /// [duracaoDoAparelho]); senão null.
  String? _aparelhoConhecido(
    String? aparelho,
    UsuarioCampo usuario,
    DateTime agora,
  ) {
    for (final texto in _tokensDoCookie(aparelho)) {
      final token = _lerTokenDeAparelho(texto, agora);
      if (token != null &&
          token.usuarioId == usuario.id &&
          token.versao == usuario.versaoSessao) {
        return token.marca;
      }
    }
    return null;
  }

  /// Confere o segredo num aparelho conhecido: o bloqueio da conta não vale
  /// aqui, só os erros deste aparelho (5 erros bloqueiam o aparelho 15 min,
  /// depois 30 min, 1 h...). Acertar zera os erros do aparelho; o bloqueio
  /// da conta continua valendo para os aparelhos desconhecidos e só sai com
  /// um acesso certo num deles ou com PIN novo.
  Future<UsuarioCampo> _conferirNoAparelhoConhecido(
    UsuarioCampo usuario,
    String segredo,
    String marcaDoAparelho,
    String origem,
    _Tentativa marca,
    DateTime agora,
  ) async {
    _limparAparelhosAntigos(agora);
    final bloqueio = _aparelhos[marcaDoAparelho]?.bloqueadoAte;
    if (bloqueio != null && bloqueio.isAfter(agora)) {
      // Não conferiu o PIN: não conta como erro do endereço.
      _tirarErro(origem, marca);
      RegistroSeguranca.registrar(
        'login_falhou',
        quando: agora,
        motivo: 'bloqueado',
        usuarioId: usuario.id,
        usuario: usuario.nome,
        papel: usuario.papel.codigo,
        ip: origem,
      );
      throw AcessoNegadoException(
        'Acesso bloqueado neste aparelho por errar o PIN '
        '$errosParaBloquear vezes. Tente de novo depois das ${_hora(bloqueio)}.',
      );
    }
    if (!await conferirSegredoSemTravar(segredo, usuario.segredoHash)) {
      final erros = _aparelhos[marcaDoAparelho] ??= _ErrosDoAparelho();
      erros
        ..ultimoErro = agora
        ..erros += 1;
      if (erros.erros >= errosParaBloquear) {
        var duracao = tempoDeBloqueio * (1 << min(erros.bloqueios, 6));
        if (usuario.administrador && duracao > bloqueioMaximoAdministrador) {
          duracao = bloqueioMaximoAdministrador;
        }
        erros
          ..bloqueadoAte = agora.add(duracao)
          ..bloqueios += 1
          ..erros = 0;
      }
      RegistroSeguranca.registrar(
        'login_falhou',
        quando: agora,
        motivo: _motivoDoSegredoErrado(usuario, segredo),
        usuarioId: usuario.id,
        usuario: usuario.nome,
        papel: usuario.papel.codigo,
        ip: origem,
      );
      throw const AcessoNegadoException('Usuário ou PIN errado.');
    }
    _aparelhos.remove(marcaDoAparelho);
    return usuario;
  }

  /// Esquece os erros de aparelhos parados há mais de um dia e sem
  /// bloqueio valendo.
  void _limparAparelhosAntigos(DateTime agora) {
    _aparelhos.removeWhere((_, e) {
      final bloqueio = e.bloqueadoAte;
      return (bloqueio == null || !bloqueio.isAfter(agora)) &&
          agora.difference(e.ultimoErro) > const Duration(days: 1);
    });
  }

  /// Sinal de aparelho, em 6 partes separadas por ponto: `a1`, o usuário, a
  /// versão da sessão, quando foi emitido, uma marca ao acaso e a
  /// assinatura. A assinatura usa a mesma chave da sessão, com outro começo
  /// (`aparelho|`), para um não servir pelo outro.
  String _novoTokenDeAparelho(int usuarioId, int versao, DateTime agora) {
    final marca = base64UrlEncode(
      List<int>.generate(12, (_) => _aleatorio.nextInt(256)),
    );
    final emitido = agora.millisecondsSinceEpoch ~/ 1000;
    final corpo = 'a1.$usuarioId.$versao.$emitido.$marca';
    return '$corpo.${_assinar('aparelho|$corpo')}';
  }

  _TokenAparelho? _lerTokenDeAparelho(String texto, DateTime agora) {
    final partes = texto.split('.');
    if (partes.length != 6 || partes[0] != 'a1') {
      return null;
    }
    final corpo = partes.take(5).join('.');
    if (!iguaisEmTempoConstante(
      utf8.encode(_assinar('aparelho|$corpo')),
      utf8.encode(partes[5]),
    )) {
      return null;
    }
    final id = int.tryParse(partes[1]);
    final versao = int.tryParse(partes[2]);
    final emitido = int.tryParse(partes[3]);
    if (id == null || versao == null || emitido == null) {
      return null;
    }
    final idade = agora.millisecondsSinceEpoch ~/ 1000 - emitido;
    if (idade < -300 || idade > duracaoDoAparelho.inSeconds) {
      return null;
    }
    return _TokenAparelho(id, versao, partes[4], texto);
  }

  /// Os sinais guardados no cookie de aparelho (separados por `~`). Cookie
  /// grande demais ou com sinais demais é lido só até um limite.
  static Iterable<String> _tokensDoCookie(String? aparelho) sync* {
    if (aparelho == null || aparelho.isEmpty || aparelho.length > 4096) {
      return;
    }
    var lidos = 0;
    for (final texto in aparelho.split('~')) {
      if (texto.isEmpty) {
        continue;
      }
      if (++lidos > pessoasPorAparelho * 2) {
        return;
      }
      yield texto;
    }
  }

  String _assinar(String corpo) {
    final mac = Hmac(sha256, _chave).convert(utf8.encode(corpo));
    return base64UrlEncode(mac.bytes).replaceAll('=', '');
  }

  _Tentativa _anotarErro(String origem, DateTime agora) {
    final marca = _Tentativa(agora);
    (_errosPorOrigem[enderecoParaContar(origem)] ??= []).add(marca);
    return marca;
  }

  void _tirarErro(String origem, _Tentativa marca) {
    final endereco = enderecoParaContar(origem);
    final lista = _errosPorOrigem[endereco];
    lista?.removeWhere((t) => identical(t, marca));
    if (lista != null && lista.isEmpty) {
      _errosPorOrigem.remove(endereco);
    }
  }

  static const _limiteIpsEmMemoria = 1000;

  void _limparErrosAntigos(String origem, DateTime agora) {
    final endereco = enderecoParaContar(origem);
    final lista = _errosPorOrigem[endereco];
    if (lista != null) {
      lista.removeWhere((t) => agora.difference(t.quando) > tempoDeBloqueio);
      if (lista.isEmpty) {
        _errosPorOrigem.remove(endereco);
      }
    }
    if (_errosPorOrigem.length > _limiteIpsEmMemoria) {
      _errosPorOrigem.removeWhere((_, tentativas) {
        tentativas.removeWhere(
          (t) => agora.difference(t.quando) > tempoDeBloqueio,
        );
        return tentativas.isEmpty;
      });
    }
  }

  static String _hora(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}';
}

/// Uma tentativa de entrar, contada no limite do endereço.
class _Tentativa {
  final DateTime quando;
  _Tentativa(this.quando);
}

/// Erros de PIN num aparelho conhecido.
class _ErrosDoAparelho {
  int erros = 0;
  int bloqueios = 0;
  DateTime? bloqueadoAte;
  DateTime ultimoErro = DateTime.fromMillisecondsSinceEpoch(0);
}

/// Um sinal do cookie de aparelho já conferido.
class _TokenAparelho {
  final int usuarioId;
  final int versao;

  /// Parte ao acaso do sinal: identifica o aparelho nos erros.
  final String marca;

  /// O sinal inteiro, como veio no cookie.
  final String texto;

  _TokenAparelho(this.usuarioId, this.versao, this.marca, this.texto);
}
