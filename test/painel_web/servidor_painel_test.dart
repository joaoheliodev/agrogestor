import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

Future<({int status, String corpo, String? location})> _requisitar(
  HttpClient cliente,
  String metodo,
  Uri uri, {
  String? corpoForm,
}) async {
  final req = await cliente.openUrl(metodo, uri);
  req.followRedirects = false;
  if (corpoForm != null) {
    req.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
      charset: 'utf-8',
    );
    req.write(corpoForm);
  }
  final res = await req.close();
  final texto = await utf8.decoder.bind(res).join();
  return (
    status: res.statusCode,
    corpo: texto,
    location: res.headers.value(HttpHeaders.locationHeader),
  );
}

void main() {
  late ServidorPainel servidor;
  late HttpClient cliente;
  late Repositorios repos;

  setUp(() async {
    const aviso = 'Banco AWS desligado; modo local ativo.';
    repos = Repositorios.memoria(avisoOffline: aviso);
    final statusBanco = ResultadoInicializacaoBanco(
      repositorios: repos,
      modo: ModoConexaoBanco.mysqlOfflineFallback,
      mensagemStatus: aviso,
      instrucaoReconexao: 'Configure o arquivo .env quando a AWS voltar.',
    );
    servidor = ServidorPainel(statusBanco);
    await servidor.iniciar(porta: 0);
    cliente = HttpClient();
  });

  tearDown(() async {
    cliente.close(force: true);
    await servidor.fechar();
  });

  test('exibe aviso AWS offline, carrega exemplos, registra aplicacao/estoque e renderiza abas', () async {
    final base = Uri.parse(servidor.url!);

    // Pagina inicial com banner offline e UI Shell Carbon sem CDN
    final home = await _requisitar(cliente, 'GET', base);
    expect(home.status, HttpStatus.ok);
    expect(home.corpo, contains('AVISO SOBRE O BANCO NA AWS'));
    expect(home.corpo, contains('cds--g10'));
    expect(home.corpo, contains('cds--header'));
    expect(home.corpo, contains('Nova Aplicação'));
    expect(home.corpo, contains('Estoque'));
    expect(home.corpo, contains('Compras e Notas'));
    expect(home.corpo, isNot(contains('fonts.googleapis.com')));
    expect(home.corpo, isNot(contains('1.www.s81c.com')));
    expect(home.corpo, isNot(contains('https://')));

    // Carrega dados de exemplo (POST /acao/exemplo)
    final loadEx = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/exemplo'),
      corpoForm: '',
    );
    expect(loadEx.status, HttpStatus.seeOther);
    expect(loadEx.location, contains('aba=aplicar'));

    // Área contém talhões: o formulário agrupa os talhões por área.
    final telaAplicar = await _requisitar(
      cliente,
      'GET',
      base.resolve('/?aba=aplicar'),
    );
    expect(telaAplicar.corpo, contains('data-filtra-talhoes'));
    expect(telaAplicar.corpo, contains('class="cc-area-group" data-area-group='));

    // Registra aplicacao em 2 talhoes (POST /acao/aplicar)
    final aplicar = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/aplicar'),
      corpoForm:
          'operacao_id=1&aplicador_id=1&talhao_ids=1&talhao_ids=2'
          '&data=2026-11-07&taxa=10&insumo_id=1&unidade=mL%2Fha'
          '&dose_prevista=300&dose_realizada=345&horas_chuva=2.5',
    );
    expect(aplicar.status, HttpStatus.seeOther);
    expect(aplicar.location, contains('aba=historico'));

    final apps = await repos.aplicacoes.listarTodos();
    expect(apps, hasLength(1));
    expect(apps.single.areaTotalHa, closeTo(6.6, 1e-9));

    // Entrada no galpao (POST /acao/entrada-estoque)
    final entrada = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/entrada-estoque'),
      corpoForm: 'insumo_id=1&quantidade=5&unidade=L&observacao=Galpao+1',
    );
    expect(entrada.status, HttpStatus.seeOther);
    expect(entrada.location, contains('aba=estoque'));

    // Registra segunda aplicacao pendente e informa dose depois (POST /acao/informar-dose)
    final pendente = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/aplicar'),
      corpoForm:
          'operacao_id=1&aplicador_id=1&talhao_ids=1'
          '&data=2026-11-08&taxa=10&insumo_id=1&unidade=mL%2Fha'
          '&dose_prevista=300',
    );
    expect(pendente.status, HttpStatus.seeOther);

    final informarDose = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/informar-dose'),
      corpoForm: 'aplicacao_id=2&insumo_id=1&dose_realizada=0%2C3',
    );
    expect(informarDose.status, HttpStatus.seeOther);
    final app2 = await repos.aplicacoes.buscarPorId(2);
    expect(app2!.insumos.single.doseRealizada, closeTo(0.3, 1e-9));

    // Confere renderizacao das 5 abas
    for (final aba in [
      'estoque',
      'consumo',
      'desperdicio',
      'historico',
      'cadastros',
    ]) {
      final resp = await _requisitar(
        cliente,
        'GET',
        base.replace(queryParameters: {'aba': aba}),
      );
      expect(resp.status, HttpStatus.ok, reason: 'Aba $aba falhou');
    }

    final estoqueHtml = await _requisitar(
      cliente,
      'GET',
      base.replace(queryParameters: {'aba': 'estoque'}),
    );
    expect(estoqueHtml.corpo, contains('Orkestra SC'));
    expect(estoqueHtml.corpo, contains('Disponível'));

    final consumoHtml = await _requisitar(
      cliente,
      'GET',
      base.replace(queryParameters: {'aba': 'consumo'}),
    );
    expect(consumoHtml.corpo, contains('Chico1'));
    expect(consumoHtml.corpo, contains('2026&#47;2027'));

    final despHtml = await _requisitar(
      cliente,
      'GET',
      base.replace(queryParameters: {'aba': 'desperdicio'}),
    );
    expect(despHtml.corpo, contains('Orkestra SC'));
    expect(despHtml.corpo, contains('drone'));
  });

  test('serve ativos locais do Carbon e fontes IBM Plex 100% offline e unifica /compras/', () async {
    final base = Uri.parse(servidor.url!);

    final compras = await _requisitar(
      cliente,
      'GET',
      base.resolve('/compras/'),
    );
    expect(compras.status, HttpStatus.ok);
    expect(compras.corpo, contains('Compras da fazenda'));
    expect(compras.corpo, contains('NF por tipo'));
    expect(compras.corpo, contains('href="#nf-tipo"'));
    expect(compras.corpo, contains('Mês passado'));
    expect(compras.corpo, contains('value="mes-1">Janeiro'));
    expect(compras.corpo, contains('value="mes-12">Dezembro'));
    expect(compras.corpo, contains('cds--g10'));
    expect(compras.corpo, contains('cds--header'));
    expect(compras.corpo, contains('Nova Aplicação'));
    expect(compras.corpo, isNot(contains('fonts.googleapis.com')));
    expect(compras.corpo, isNot(contains('1.www.s81c.com')));

    final ativos = [
      (caminho: '/assets/carbon.min.css', tipo: 'text/css'),
      (caminho: '/assets/caderno-carbon.css', tipo: 'text/css'),
      (caminho: '/assets/ui-shell.js', tipo: 'application/javascript'),
      (caminho: '/assets/favicon.svg', tipo: 'image/svg+xml'),
      (
        caminho: '/assets/fonts/ibm-plex-sans-latin-400-normal.woff2',
        tipo: 'font/woff2',
      ),
      (
        caminho: '/assets/fonts/ibm-plex-mono-latin-400-normal.woff2',
        tipo: 'font/woff2',
      ),
      (caminho: '/compras/assets/caderno-carbon.css', tipo: 'text/css'),
    ];

    for (final ativo in ativos) {
      final req = await cliente.getUrl(base.resolve(ativo.caminho));
      final res = await req.close();
      final bytes = await res.fold<List<int>>([], (acc, c) => acc..addAll(c));
      expect(res.statusCode, HttpStatus.ok, reason: 'Falhou ${ativo.caminho}');
      expect(
        res.headers.contentType?.mimeType,
        ativo.tipo,
        reason: 'Content-Type inesperado para ${ativo.caminho}',
      );
      expect(bytes, isNotEmpty, reason: 'Ativo vazio: ${ativo.caminho}');
      if (ativo.caminho == '/assets/carbon.min.css') {
        final css = utf8.decode(bytes);
        expect(css, contains('.cds--g10'));
        expect(css, isNot(contains('http://')));
        expect(css, isNot(contains('https://')));
      }
    }
  });
}
