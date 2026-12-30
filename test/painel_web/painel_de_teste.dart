import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart' show cookieSessao;
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../ajuda/envio_exemplo.dart';

typedef RespostaDoPainel = ({
  int status,
  Uint8List bytes,
  String corpo,
  String? location,
  HttpHeaders cabecalhos,
});

/// O painel no ar, em memória, e o que o navegador faz nele: abrir uma tela e
/// mandar um formulário.
class PainelDeTeste {
  final ServidorPainel servidor;
  final _cliente = HttpClient();

  /// A sessão de quem entrou por último (ver [entrar]).
  String? _sessao;

  PainelDeTeste._(this.servidor);

  static Future<PainelDeTeste> ligar(
    Repositorios repos, {
    DespesasRepository? despesas,
    RecibosRepository? recibos,
    CampoRepository? campo,
  }) async {
    final servidor = ServidorPainel(
      ResultadoInicializacaoBanco(
        repositorios: repos,
        modo: ModoConexaoBanco.memoriaLocal,
        mensagemStatus: 'teste',
      ),
      despesas: despesas,
      recibos: recibos,
      campo: campo,
    );
    await servidor.iniciar(porta: 0);
    return PainelDeTeste._(servidor);
  }

  /// O painel da internet, que pede login. A folha é do [dono].
  static Future<PainelDeTeste> ligarNaInternet(
    Repositorios repos, {
    required String dono,
    FolhaRepository? folha,
  }) async {
    final servidor = ServidorPainel(
      ResultadoInicializacaoBanco(
        repositorios: repos,
        modo: ModoConexaoBanco.memoriaLocal,
        mensagemStatus: 'teste',
      ),
      chaveSessaoCampo: 'chave-de-teste-com-16-letras',
      dominios: const {'fazenda.example.com'},
      dono: dono,
      folha: folha,
      motivoFolhaDesligada: folha == null ? 'Falta DB_FOLHA_USER' : null,
    );
    await servidor.iniciar(porta: 0);
    return PainelDeTeste._(servidor);
  }

  Future<void> desligar() async {
    _cliente.close(force: true);
    await servidor.fechar();
  }

  /// Cria um administrador e entra como ele: os próximos pedidos são dele.
  Future<UsuarioCampo> entrar(
    String nome, {
    String senha = 'senha-forte-1',
  }) async {
    final campo = servidor.campo;
    final quem =
        (await campo.listarUsuarios())
            .where((u) => u.nome == nome)
            .firstOrNull ??
        await servidor.autenticacaoCampo.criarUsuario(
          nome: nome,
          papel: PapelUsuario.administrador,
          segredo: senha,
        );
    final r = await pedir(
      '/entrar',
      formulario: {'usuario_id': '${quem.id}', 'senha': senha},
    );
    expect(r.status, HttpStatus.seeOther, reason: r.corpo);
    final cookies = r.cabecalhos[HttpHeaders.setCookieHeader] ?? const [];
    _sessao = cookies
        .map((c) => c.split(';').first)
        .firstWhere((c) => c.startsWith('$cookieSessao='));
    return quem;
  }

  /// Um GET, ou o POST de um [formulario]. Com [arquivos], vai do jeito que o
  /// navegador manda foto.
  Future<RespostaDoPainel> pedir(
    String caminho, {
    Map<String, Object>? formulario,
    List<ArquivoEnviado>? arquivos,
  }) async {
    final req = await _cliente.openUrl(
      formulario == null ? 'GET' : 'POST',
      Uri.parse(servidor.url!).resolve(caminho),
    );
    req.followRedirects = false;
    if (_sessao case final sessao?) {
      req.headers.set(HttpHeaders.cookieHeader, sessao);
    }
    if (formulario != null && arquivos != null) {
      final envio = montarEnvio({
        for (final MapEntry(:key, :value) in formulario.entries)
          key: [for (final v in _valores(value)) '$v'],
      }, arquivos);
      req.headers.contentType = ContentType(
        'multipart',
        'form-data',
        parameters: {'boundary': divisaDeTeste},
      );
      req.contentLength = envio.length;
      req.add(envio);
    } else if (formulario != null) {
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      );
      req.write(_comoONavegador(formulario));
    }
    final res = await req.close();
    final conteudo = BytesBuilder();
    await res.forEach(conteudo.add);
    final bytes = conteudo.takeBytes();
    return (
      status: res.statusCode,
      bytes: bytes,
      corpo: utf8.decode(bytes, allowMalformed: true),
      location: res.headers.value(HttpHeaders.locationHeader),
      cabecalhos: res.headers,
    );
  }

  static Iterable<Object?> _valores(Object valor) =>
      valor is Iterable ? valor : [valor];

  /// Campo vazio também vai (`data=`), ao contrário do que [Uri] faz.
  static String _comoONavegador(Map<String, Object> formulario) => [
    for (final MapEntry(:key, :value) in formulario.entries)
      for (final v in _valores(value))
        '${Uri.encodeQueryComponent(key)}=${Uri.encodeQueryComponent('$v')}',
  ].join('&');

  /// O HTML da tela que fica em [caminho].
  Future<String> abrir(String caminho) async {
    final r = await pedir(caminho);
    expect(r.status, HttpStatus.ok, reason: caminho);
    return r.corpo;
  }

  /// Manda o formulário e devolve o endereço para onde a tela foi, com o
  /// `ok` ou o `erro` que a pessoa lê.
  Future<Uri> mandar(
    String acao,
    Map<String, Object> formulario, {
    List<ArquivoEnviado>? arquivos,
  }) async {
    final r = await pedir(
      '/acao/$acao',
      formulario: formulario,
      arquivos: arquivos,
    );
    expect(r.status, HttpStatus.seeOther, reason: r.corpo);
    return Uri.parse(r.location!);
  }
}
