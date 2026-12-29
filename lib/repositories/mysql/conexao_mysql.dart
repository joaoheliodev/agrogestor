import 'dart:async';
import 'dart:io';

import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// A vez de um pedido na fila, com a conexão que ele usa do começo ao fim.
typedef _Vez = ({ConexaoMysql banco, MySQLConnection conexao});

/// Conexão com o MySQL (AWS RDS) compartilhada pelos repositórios MySQL.
///
/// Abre a conexão com TLS por padrão, conferindo o certificado do servidor
/// contra o `global-bundle.pem` (a lista pública de certificados da AWS). Os
/// dados de acesso vêm de [ConfiguracaoBanco], que lê variáveis de ambiente ou
/// um arquivo `.env` fora do Git: nenhuma senha fica escrita no código.
///
/// Todo erro do driver vira [PersistenciaException]. O erro técnico original
/// fica em `causa`, para depuração, não aparece na mensagem e é guardado em
/// `logs/erros.log` ([RegistroErros]).
///
/// Feita para ficar aberta por dias (o painel web e o servidor do celular):
///
/// - **Um pedido por vez.** Os servidores web atendem vários pedidos ao mesmo
///   tempo, mas a conexão é uma só. [usar] põe os pedidos numa fila, para os
///   comandos de um não entrarem no meio da transação de outro.
/// - **Reconecta sozinha.** O MySQL derruba conexões paradas (no RDS, depois
///   de 8 horas, `wait_timeout`) e a rede da fazenda cai. Antes de cada uso,
///   se a conexão caiu ou ficou parada mais de [tempoParadaMaximo], ela é
///   testada e, se preciso, aberta de novo. Um comando que falhou no meio
///   **não** é repetido (poderia gravar duas vezes): o erro aparece e o
///   próximo pedido já encontra a conexão nova.
class ConexaoMysql {
  MySQLConnection _conexao;

  /// Abre uma conexão nova com os mesmos dados (null = não reconecta).
  final Future<MySQLConnection> Function()? _reabrir;

  /// Quanto tempo parada a conexão pode ficar antes de ser testada de novo.
  final Duration tempoParadaMaximo;

  /// Tempo máximo de espera de uma consulta no MySQL antes de descartar a
  /// conexão e forçar reconexão na próxima chamada.
  final Duration tempoLimiteConsulta;

  DateTime _ultimoUso = DateTime.now();

  /// Depois de [fechar], não reconecta mais.
  bool _fechada = false;

  /// Marcado como `true` quando uma consulta estoura o tempo limite, para que
  /// a próxima chamada reabra a conexão mesmo que o driver ainda ache que ela
  /// está conectada.
  bool _precisaReabrir = false;

  /// Fim do pedido que está usando a conexão agora (a fila de [usar]).
  Future<void> _fila = Future<void>.value();

  /// Guarda, na zona do Dart, a vez do pedido que está usando a conexão. Quem
  /// já está dentro de um [usar] (um repositório chamando outro) não entra na
  /// fila de novo, senão esperaria por ele mesmo para sempre.
  static final Object _chaveDaVez = Object();

  /// Guarda, na zona do Dart, a conexão que está numa [transacao].
  static final Object _chaveDaTransacao = Object();

  ConexaoMysql._(
    this._conexao,
    this._reabrir, {
    this.tempoParadaMaximo = const Duration(minutes: 5),
    this.tempoLimiteConsulta = const Duration(seconds: 15),
  });

  /// Cria uma [ConexaoMysql] com conexão injetada, só para testes unitários.
  ConexaoMysql.paraTeste(
    this._conexao, {
    Future<MySQLConnection> Function()? reabrir,
    this.tempoParadaMaximo = const Duration(minutes: 5),
    this.tempoLimiteConsulta = const Duration(seconds: 15),
    // ignore: prefer_initializing_formals
  }) : _reabrir = reabrir;

  /// Caminho padrão do certificado, relativo à pasta de onde o programa roda
  /// (a raiz do projeto, com `dart run`).
  static const certificadoPadrao = 'global-bundle.pem';

  /// Abre a conexão com o banco descrito em [config].
  ///
  /// Quando `config.usarTls` é verdadeiro, exige o arquivo de [certificado]
  /// (ou `config.certificadoTls`). Lança [PersistenciaException] se o arquivo
  /// não existir, se o servidor não responder dentro do tempo limite (AWS RDS
  /// desconectado ou IP não liberado) ou se o usuário/senha forem recusados.
  static Future<ConexaoMysql> abrir(
    ConfiguracaoBanco config, {
    String? certificado,
    Duration? timeout,
    Duration tempoParadaMaximo = const Duration(minutes: 5),
    Duration tempoLimiteConsulta = const Duration(seconds: 15),
  }) async {
    Future<MySQLConnection> conectar() =>
        _conectar(config, certificado: certificado, timeout: timeout);
    final conexao = await conectar();
    return ConexaoMysql._(
      conexao,
      conectar,
      tempoParadaMaximo: tempoParadaMaximo,
      tempoLimiteConsulta: tempoLimiteConsulta,
    );
  }

  static Future<MySQLConnection> _conectar(
    ConfiguracaoBanco config, {
    String? certificado,
    Duration? timeout,
  }) async {
    final prazo = timeout ?? config.timeoutConexao;
    final caminhoCertificado = certificado ?? config.certificadoTls;
    MySQLConnection? conexaoPendente;

    try {
      SecurityContext? contexto;
      if (config.usarTls) {
        final arquivoCert = File(caminhoCertificado);
        if (!arquivoCert.existsSync()) {
          throw PersistenciaException(
            'conectar ao banco',
            causa:
                'Certificado TLS "$caminhoCertificado" não encontrado na raiz '
                'do projeto.',
          );
        }
        contexto = SecurityContext()
          ..setTrustedCertificates(caminhoCertificado);
      }

      final conexao = await MySQLConnection.createConnection(
        host: config.host,
        port: config.porta,
        userName: config.usuario,
        password: config.senha,
        databaseName: config.nomeBanco,
        secure: config.usarTls,
        securityContext: contexto,
      ).timeout(prazo);

      conexaoPendente = conexao;
      await conexao.connect().timeout(prazo);
      return conexao;
    } on PersistenciaException catch (erro) {
      RegistroErros.registrar('conectar ao banco', erro.causa ?? erro);
      await _fecharSilencioso(conexaoPendente);
      rethrow;
    } catch (erro) {
      RegistroErros.registrar('conectar ao banco', erro);
      await _fecharSilencioso(conexaoPendente);
      throw PersistenciaException('conectar ao banco', causa: erro);
    }
  }

  /// Verifica rapidamente se a conexão com o servidor ainda responde.
  Future<bool> testar({Duration timeout = const Duration(seconds: 4)}) async {
    try {
      await _conexao.execute('SELECT 1').timeout(timeout);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Roda [acao] com a conexão aberta e traduz os erros do driver.
  ///
  /// [operacao] diz o que estava sendo feito (ex.: `salvar área`) e vai para a
  /// mensagem da [PersistenciaException]. Exceções do próprio projeto
  /// ([SystemAgroException], como `RegistroNaoEncontradoException`) passam
  /// sem alteração.
  ///
  /// Um [usar] por vez: se outro pedido está usando a conexão, este espera a
  /// vez. Um [usar] dentro de outro (um repositório chamando outro) roda na
  /// hora, na vez do de fora e na mesma conexão: se ela cair no meio, o pedido
  /// inteiro falha, em vez de continuar em outra e gravar só um pedaço.
  Future<T> usar<T>(
    String operacao,
    Future<T> Function(MySQLConnection conexao) acao,
  ) async {
    if (Zone.current[_chaveDaVez] case final _Vez vez
        when identical(vez.banco, this)) {
      return _executar(vez.conexao, operacao, acao, aplicarTimeout: false);
    }
    final anterior = _fila;
    final minhaVez = Completer<void>();
    _fila = minhaVez.future;
    await anterior;
    try {
      await _garantirConectado();
      final conexao = _conexao;
      return await runZoned(
        () => _executar(conexao, operacao, acao, aplicarTimeout: true),
        zoneValues: {_chaveDaVez: (banco: this, conexao: conexao)},
      );
    } finally {
      minhaVez.complete();
    }
  }

  /// Como [usar], mas grava tudo ou nada: se [acao] falhar, nada fica.
  ///
  /// Uma [transacao] dentro de outra (um repositório chamando outro) entra na
  /// de fora. No MySQL, começar uma dentro da outra fecharia a primeira.
  Future<T> transacao<T>(
    String operacao,
    Future<T> Function(MySQLConnection t) acao,
  ) => usar(
    operacao,
    (conexao) => identical(Zone.current[_chaveDaTransacao], conexao)
        ? acao(conexao)
        : conexao.transactional(
            (t) => runZoned(
              () => acao(t),
              zoneValues: {_chaveDaTransacao: conexao},
            ),
          ),
  );

  Future<T> _executar<T>(
    MySQLConnection conexaoAtual,
    String operacao,
    Future<T> Function(MySQLConnection conexao) acao, {
    required bool aplicarTimeout,
  }) async {
    Future<T>? futuro;
    try {
      final emExecucao = acao(conexaoAtual);
      futuro = emExecucao;
      if (!aplicarTimeout) {
        return await emExecucao;
      }
      return await emExecucao.timeout(tempoLimiteConsulta);
    } on SystemAgroException {
      rethrow;
    } on TimeoutException catch (erro, pilha) {
      // Impede erro assíncrono não tratado se a consulta órfã falhar ao
      // fechar o socket.
      futuro?.ignore();
      _precisaReabrir = true;
      await _fecharSilencioso(conexaoAtual);
      RegistroErros.registrar(operacao, erro, pilha);
      throw PersistenciaException(operacao, causa: erro);
    } catch (erro, pilha) {
      if (falhaDeConexaoComBanco(erro)) {
        _precisaReabrir = true;
      }
      RegistroErros.registrar(operacao, erro, pilha);
      throw PersistenciaException(operacao, causa: erro);
    } finally {
      _ultimoUso = DateTime.now();
    }
  }

  /// Abre a conexão de novo se ela caiu, estourou o tempo limite, ou se ficou
  /// parada tempo demais e não responde mais.
  Future<void> _garantirConectado() async {
    final reabrir = _reabrir;
    if (reabrir == null || _fechada) {
      return;
    }
    var precisaReabrir = _precisaReabrir || !_conexao.connected;
    if (!precisaReabrir &&
        DateTime.now().difference(_ultimoUso) > tempoParadaMaximo) {
      precisaReabrir = !await testar();
    }
    if (!precisaReabrir) {
      return;
    }
    final antiga = _conexao;
    _precisaReabrir = false;
    await _fecharSilencioso(antiga);
    try {
      _conexao = await reabrir();
      _ultimoUso = DateTime.now();
    } on PersistenciaException catch (erro) {
      _precisaReabrir = true;
      throw PersistenciaException('reconectar ao banco', causa: erro.causa);
    }
  }

  /// Fecha a conexão. Chame ao terminar o programa.
  Future<void> fechar() async {
    _fechada = true;
    try {
      await _conexao.close();
    } catch (erro) {
      throw PersistenciaException('fechar a conexão', causa: erro);
    }
  }

  static Future<void> _fecharSilencioso(MySQLConnection? conexao) async {
    if (conexao == null || !conexao.connected) {
      return;
    }
    try {
      // Numa conexão que o servidor já derrubou, o close() pode esperar
      // para sempre pela rede: desiste depois de 2 segundos.
      await conexao.close().timeout(const Duration(seconds: 2));
    } catch (_) {
      // Ignora falha ao fechar conexão parcialmente aberta.
    }
  }
}
