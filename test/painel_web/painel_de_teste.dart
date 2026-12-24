import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

/// O painel no ar, em memória, e o que o navegador faz nele: abrir uma tela e
/// mandar um formulário.
class PainelDeTeste {
  final ServidorPainel servidor;
  final _cliente = HttpClient();

  PainelDeTeste._(this.servidor);

  static Future<PainelDeTeste> ligar(
    Repositorios repos, {
    DespesasRepository? despesas,
    CampoRepository? campo,
  }) async {
    final servidor = ServidorPainel(
      ResultadoInicializacaoBanco(
        repositorios: repos,
        modo: ModoConexaoBanco.memoriaLocal,
        mensagemStatus: 'teste',
      ),
      despesas: despesas,
      campo: campo,
    );
    await servidor.iniciar(porta: 0);
    return PainelDeTeste._(servidor);
  }

  Future<void> desligar() async {
    _cliente.close(force: true);
    await servidor.fechar();
  }

  Future<({int status, String corpo, String? location})> pedir(
    String caminho, {
    Map<String, Object>? formulario,
  }) async {
    final req = await _cliente.openUrl(
      formulario == null ? 'GET' : 'POST',
      Uri.parse(servidor.url!).resolve(caminho),
    );
    req.followRedirects = false;
    if (formulario != null) {
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      );
      req.write(_comoONavegador(formulario));
    }
    final res = await req.close();
    return (
      status: res.statusCode,
      corpo: await utf8.decodeStream(res),
      location: res.headers.value(HttpHeaders.locationHeader),
    );
  }

  /// Campo vazio também vai (`data=`), ao contrário do que [Uri] faz.
  static String _comoONavegador(Map<String, Object> formulario) => [
    for (final MapEntry(:key, :value) in formulario.entries)
      for (final v in value is Iterable ? value : [value])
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
  Future<Uri> mandar(String acao, Map<String, Object> formulario) async {
    final r = await pedir('/acao/$acao', formulario: formulario);
    expect(r.status, HttpStatus.seeOther, reason: r.corpo);
    return Uri.parse(r.location!);
  }
}
