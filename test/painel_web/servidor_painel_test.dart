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
  Map<String, String> cabecalhos = const {},
}) async {
  final req = await cliente.openUrl(metodo, uri);
  req.followRedirects = false;
  cabecalhos.forEach(req.headers.set);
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

  test('sem banco avisa, carrega exemplos, registra aplicacao/estoque e renderiza abas', () async {
    final base = Uri.parse(servidor.url!);

    // Página inicial avisa que nada fica gravado, com o menu e sem CDN
    final home = await _requisitar(cliente, 'GET', base);
    expect(home.status, HttpStatus.ok);
    expect(home.corpo, contains('Sem ligação com o banco de dados'));
    expect(home.corpo, contains('id="menu-painel"'));
    expect(home.corpo, contains('Nova aplicação'));
    expect(home.corpo, contains('Estoque'));
    expect(home.corpo, contains('Compras e notas'));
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
    expect(loadEx.location, contains('aba=inicio'));

    // Área contém talhões: o formulário agrupa os talhões por área.
    final telaAplicar = await _requisitar(
      cliente,
      'GET',
      base.resolve('/?aba=aplicar'),
    );
    expect(telaAplicar.corpo, contains('data-filtra-talhoes'));
    expect(
      telaAplicar.corpo,
      contains('class="cc-area-group" data-area-group='),
    );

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
      'preco',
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
    expect(estoqueHtml.corpo, contains('<th class="cc-num">Saldo</th>'));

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

    final histHtml = await _requisitar(
      cliente,
      'GET',
      base.replace(queryParameters: {'aba': 'historico'}),
    );
    expect(histHtml.corpo, contains('Choveu em menos de 3 h'));
    expect(histHtml.corpo, contains('Últimas alterações registradas'));
    expect(histHtml.corpo, contains('Novo registro'));
  });

  test(
    'serve os próprios arquivos do visual, sem CDN, e unifica /compras/',
    () async {
      final base = Uri.parse(servidor.url!);

      final compras = await _requisitar(
        cliente,
        'GET',
        base.resolve('/compras/'),
      );
      expect(compras.status, HttpStatus.ok);
      expect(compras.corpo, contains('Compras e notas'));
      expect(compras.corpo, contains('Mês passado'));
      expect(compras.corpo, contains('Escolher as datas'));
      expect(compras.corpo, contains('id="menu-painel"'));
      expect(compras.corpo, contains('Nova aplicação'));
      expect(compras.corpo, isNot(contains('fonts.googleapis.com')));
      expect(compras.corpo, isNot(contains('1.www.s81c.com')));

      final ativos = [
        (caminho: '/assets/painel.css', tipo: 'text/css'),
        (caminho: '/assets/entrada.css', tipo: 'text/css'),
        (caminho: '/assets/compras.js', tipo: 'application/javascript'),
        (caminho: '/assets/ui-shell.js', tipo: 'application/javascript'),
        (caminho: '/assets/favicon.svg', tipo: 'image/svg+xml'),
        (caminho: '/assets/cafezal.svg', tipo: 'image/svg+xml'),
        (caminho: '/assets/logo.svg', tipo: 'image/svg+xml'),
        (
          caminho:
              '/assets/fonts/atkinson-hyperlegible-next-latin-400-normal.woff2',
          tipo: 'font/woff2',
        ),
      ];

      for (final ativo in ativos) {
        final req = await cliente.getUrl(base.resolve(ativo.caminho));
        final res = await req.close();
        final bytes = await res.fold<List<int>>([], (acc, c) => acc..addAll(c));
        expect(
          res.statusCode,
          HttpStatus.ok,
          reason: 'Falhou ${ativo.caminho}',
        );
        expect(
          res.headers.contentType?.mimeType,
          ativo.tipo,
          reason: 'Content-Type inesperado para ${ativo.caminho}',
        );
        expect(bytes, isNotEmpty, reason: 'Ativo vazio: ${ativo.caminho}');
        if (ativo.tipo == 'text/css') {
          // Nada de fora: nem letra, nem imagem, nem outra folha de estilo.
          final css = utf8.decode(bytes);
          expect(css, isNot(contains('url(http')));
          expect(css, isNot(contains('url("http')));
          expect(css, isNot(contains('@import')));
        }
      }
    },
  );

  test('integra cadastros, /campo/ do trabalhador, múltiplos equipamentos e aprovações no mesmo painel', () async {
    final base = Uri.parse(servidor.url!);

    // Carrega exemplos e cadastra segundo equipamento + trabalhador pelo painel
    await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/exemplo'),
      corpoForm: '',
    );
    final cadEquip = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/cadastro-aplicador'),
      corpoForm: 'tipo=bomba+costal&modelo=Jacto+PJH&litros=20',
    );
    expect(cadEquip.status, HttpStatus.seeOther);

    final cadTrab = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/cadastro-trabalhador'),
      corpoForm: 'nome=Joao+da+Roca&pin=258013',
    );
    expect(cadTrab.status, HttpStatus.seeOther);
    expect(cadTrab.location, contains('aba=equipe'));

    // Tela /campo/ servida no mesmo servidor enxerga o trabalhador cadastrado
    final campoHtml = await _requisitar(
      cliente,
      'GET',
      base.resolve('/campo/'),
    );
    expect(campoHtml.status, HttpStatus.ok);
    expect(campoHtml.corpo, contains('id="form-aplicacao"'));

    final pessoas = await _requisitar(
      cliente,
      'GET',
      base.resolve('/campo/api/pessoas'),
    );
    expect(pessoas.status, HttpStatus.ok);
    expect(pessoas.corpo, contains('Joao da Roca'));

    final listaPessoas = jsonDecode(pessoas.corpo) as List<dynamic>;
    final joao = listaPessoas.cast<Map<String, dynamic>>().firstWhere(
      (p) => p['nome'] == 'Joao da Roca',
    );

    // O trabalhador novo já entra na equipe: um colega vê o nome dele em
    // "Quem trabalhou" antes mesmo de ele abrir o celular.
    final colega = listaPessoas.cast<Map<String, dynamic>>().firstWhere(
      (p) => p['nome'] == 'Trabalhador de teste',
    );
    final loginColega = await cliente.postUrl(
      base.resolve('/campo/api/entrar'),
    );
    loginColega.headers.contentType = ContentType.json;
    loginColega.write(
      jsonEncode({'usuarioId': colega['id'], 'segredo': '123456'}),
    );
    final respColega = await loginColega.close();
    await respColega.drain<void>();
    expect(respColega.statusCode, HttpStatus.ok);
    final sessaoColega = respColega.cookies.firstWhere(
      (c) => c.name == 'campo_sessao',
    );
    final cadastroReq = await cliente.getUrl(
      base.resolve('/campo/api/cadastro'),
    );
    cadastroReq.cookies.add(sessaoColega);
    final cadastroRes = await cadastroReq.close();
    final cadastroColega = await utf8.decodeStream(cadastroRes);
    expect(cadastroRes.statusCode, HttpStatus.ok);
    final equipe =
        (jsonDecode(cadastroColega) as Map<String, dynamic>)['pessoas']
            as List<dynamic>;
    expect(
      equipe.cast<Map<String, dynamic>>().map((p) => p['nome']),
      contains('Joao da Roca'),
    );

    // Login como trabalhador e envio de 2 lançamentos com 2 equipamentos
    final loginReq = await cliente.postUrl(base.resolve('/campo/api/entrar'));
    loginReq.headers.contentType = ContentType.json;
    loginReq.write(jsonEncode({'usuarioId': joao['id'], 'segredo': '258013'}));
    final loginRes = await loginReq.close();
    await loginRes.drain<void>();
    expect(loginRes.statusCode, HttpStatus.ok);
    final cookieSessao = loginRes.cookies.first;

    for (final codigo in [
      'unif-campo-0001',
      'unif-campo-0002',
      'unif-campo-0003',
    ]) {
      final envReq = await cliente.postUrl(
        base.resolve('/campo/api/lancamentos'),
      );
      envReq.headers.contentType = ContentType.json;
      envReq.cookies.add(cookieSessao);
      envReq.write(
        jsonEncode({
          'codigo': codigo,
          'data': '2026-12-11',
          'operacaoId': 1,
          'aplicadorIds': [1, 2],
          'talhaoIds': [1],
          'itens': [
            {'insumoId': 1, 'quantidade': 1.5, 'unidade': 'L'},
          ],
          'tanques': null,
          'horasAteChuva': null,
          'observacao': 'Com dois equipamentos',
        }),
      );
      final envRes = await envReq.close();
      await envRes.drain<void>();
      expect(envRes.statusCode, HttpStatus.ok);
    }

    // Aba Aprovações no painel principal mostra o lançamento e os 2 equipamentos
    final aprovHtml = await _requisitar(
      cliente,
      'GET',
      base.replace(queryParameters: {'aba': 'aprovacoes'}),
    );
    expect(aprovHtml.status, HttpStatus.ok);
    expect(aprovHtml.corpo, contains('Joao da Roca'));
    expect(
      aprovHtml.corpo,
      contains('enviado por <strong>Joao da Roca</strong>'),
    );
    expect(aprovHtml.corpo, contains('Drone DJI'));
    expect(aprovHtml.corpo, contains('Bomba costal Jacto PJH'));

    // De qualquer tela, o menu mostra quantas anotações esperam.
    final outraTela = await _requisitar(
      cliente,
      'GET',
      base.resolve('/?aba=aplicar'),
    );
    expect(outraTela.corpo, contains('title="3 para conferir">3</span>'));

    // Calda fora do comum (14.000 L em 2,8 ha) sem marcar "Conferi": não grava e
    // explica o que fazer.
    const formAprovar =
        'lancamento_id=1&item_count=1&talhao_ids=1&aplicador_ids=1&aplicador_ids=2'
        '&item_insumo_0=1&item_qtd_0=1.5&item_un_0=L&item_prevista_0=0.5';
    final foraDoComum = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/aprovar-campo'),
      corpoForm: '$formAprovar&calda_total=14.000',
    );
    expect(foraDoComum.status, HttpStatus.seeOther);
    expect(
      Uri.decodeQueryComponent(foraDoComum.location!),
      contains('marque "Conferi"'),
    );
    expect(await repos.aplicacoes.listarTodos(), isEmpty);
    // A caixa "Conferi" só aparece depois do aviso, no lançamento dele.
    final semAviso = await _requisitar(
      cliente,
      'GET',
      base.replace(queryParameters: {'aba': 'aprovacoes'}),
    );
    expect(semAviso.corpo, isNot(contains('name="confirmado"')));
    final telaComAviso = await _requisitar(
      cliente,
      'GET',
      base.resolve(foraDoComum.location!),
    );
    expect(
      'name="confirmado" value="sim"'.allMatches(telaComAviso.corpo),
      hasLength(1),
    );

    // Aprova #1 pelo painel e recusa #2
    final aprovar = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/aprovar-campo'),
      corpoForm: '$formAprovar&calda_total=280',
    );
    expect(aprovar.status, HttpStatus.seeOther);
    expect(aprovar.location, contains('aba=aprovacoes'));
    expect(aprovar.location, isNot(contains('erro')));

    final recusar = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/recusar-campo'),
      corpoForm: 'lancamento_id=2&motivo=Duplicado',
    );
    expect(recusar.status, HttpStatus.seeOther);

    final apps = await repos.aplicacoes.listarTodos();
    expect(apps, hasLength(1));
    expect(apps.single.observacao, contains('Equipamentos:'));
    expect(apps.single.observacao, contains('bomba costal Jacto PJH'));

    // #3 com calda fora do comum, mas o administrador marcou "Conferi": grava.
    final confirmado = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/aprovar-campo'),
      corpoForm:
          '${formAprovar.replaceFirst('lancamento_id=1', 'lancamento_id=3')}'
          '&calda_total=14.000&confirmado=sim',
    );
    expect(confirmado.status, HttpStatus.seeOther);
    expect(confirmado.location, isNot(contains('erro')));
    expect(await repos.aplicacoes.listarTodos(), hasLength(2));

    // Aplicação direta pelo painel com múltiplos aplicador_ids também funciona
    final direto = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/aplicar'),
      corpoForm:
          'operacao_id=1&aplicador_ids=1&aplicador_ids=2&talhao_ids=1'
          '&data=2026-12-12&taxa=10&insumo_id=1&unidade=L%2Fha'
          '&dose_prevista=0.5&dose_realizada=0.5',
    );
    expect(direto.status, HttpStatus.seeOther);
    expect(direto.location, contains('aba=historico'));
    expect(await repos.aplicacoes.listarTodos(), hasLength(3));
  });

  test(
    'exibe e aprova lancamento do celular com itens Outro sem mostrar #null',
    () async {
      final base = Uri.parse(servidor.url!);
      await _requisitar(
        cliente,
        'POST',
        base.resolve('/acao/exemplo'),
        corpoForm: '',
      );

      final pessoas = await _requisitar(
        cliente,
        'GET',
        base.resolve('/campo/api/pessoas'),
      );
      final trabalhador = (jsonDecode(pessoas.corpo) as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .firstWhere((p) => p['papel'] == 'trabalhador');

      final loginReq = await cliente.postUrl(base.resolve('/campo/api/entrar'));
      loginReq.headers.contentType = ContentType.json;
      loginReq.write(
        jsonEncode({'usuarioId': trabalhador['id'], 'segredo': '123456'}),
      );
      final loginRes = await loginReq.close();
      await loginRes.drain<void>();
      expect(loginRes.statusCode, HttpStatus.ok);
      final cookie = loginRes.cookies.first;

      final envReq = await cliente.postUrl(
        base.resolve('/campo/api/lancamentos'),
      );
      envReq.headers.contentType = ContentType.json;
      envReq.cookies.add(cookie);
      envReq.write(
        jsonEncode({
          'codigo': 'outro-desktop-0001',
          'data': '2026-12-13',
          'areaOutro': 'Retiro Novo',
          'talhaoOutro': 'Baixada',
          'operacaoOutro': 'Capina manual',
          'aplicadorOutro': 'Bomba do vizinho',
          'trabalhadorOutro': 'Zé da diária',
          'talhaoIds': <int>[],
          'aplicadorIds': <int>[],
          'itens': [
            {'produtoOutro': 'Roundup', 'quantidade': 2.0, 'unidade': 'L'},
          ],
        }),
      );
      final envRes = await envReq.close();
      await envRes.drain<void>();
      expect(envRes.statusCode, HttpStatus.ok);

      final aprovHtml = await _requisitar(
        cliente,
        'GET',
        base.replace(queryParameters: {'aba': 'aprovacoes'}),
      );
      expect(aprovHtml.status, HttpStatus.ok);
      expect(aprovHtml.corpo, isNot(contains('#null')));
      expect(aprovHtml.corpo, contains('Retiro Novo'));
      expect(aprovHtml.corpo, contains('Baixada'));
      expect(aprovHtml.corpo, contains('Capina manual'));
      expect(aprovHtml.corpo, contains('Bomba do vizinho'));
      expect(aprovHtml.corpo, contains('Zé da diária'));
      expect(aprovHtml.corpo, contains('name="operacao_id"'));

      final aprovar = await _requisitar(
        cliente,
        'POST',
        base.resolve('/acao/aprovar-campo'),
        corpoForm:
            'lancamento_id=1&operacao_id=1&talhao_ids=1&aplicador_ids=1'
            '&item_count=1&item_insumo_0=1&item_qtd_0=2&item_un_0=L&calda_total=280',
      );
      expect(aprovar.status, HttpStatus.seeOther);
      expect(aprovar.location, isNot(contains('erro')));
      expect(await repos.aplicacoes.listarTodos(), hasLength(1));
    },
  );

  test('valores fora do comum em aplicar e talhao exigem Conferi e gravam com confirmado=sim', () async {
    final base = Uri.parse(servidor.url!);
    await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/exemplo'),
      corpoForm: '',
    );

    final talhaoSemConf = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/cadastro-talhao'),
      corpoForm: 'area_id=1&nome=Gigante&hectares=1000',
    );
    expect(talhaoSemConf.status, HttpStatus.seeOther);
    expect(
      Uri.decodeQueryComponent(talhaoSemConf.location!),
      contains('marque "Conferi"'),
    );

    final talhaoComConf = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/cadastro-talhao'),
      corpoForm: 'area_id=1&nome=Gigante&hectares=1000&confirmado=sim',
    );
    expect(talhaoComConf.status, HttpStatus.seeOther);
    expect(talhaoComConf.location, isNot(contains('erro')));

    const formBase =
        'operacao_id=1&aplicador_ids=1&talhao_ids=1&data=2026-12-14'
        '&taxa=5000&insumo_id=1&unidade=L%2Fha&dose_prevista=0.5&dose_realizada=0.5';
    final appSemConf = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/aplicar'),
      corpoForm: formBase,
    );
    expect(appSemConf.status, HttpStatus.seeOther);
    expect(
      Uri.decodeQueryComponent(appSemConf.location!),
      contains('marque "Conferi"'),
    );
    expect(await repos.aplicacoes.listarTodos(), isEmpty);

    final appComConf = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/aplicar'),
      corpoForm: '$formBase&confirmado=sim',
    );
    expect(appComConf.status, HttpStatus.seeOther);
    expect(appComConf.location, isNot(contains('erro')));
    expect(await repos.aplicacoes.listarTodos(), hasLength(1));
  });

  test('Nova aplicação: a pessoa escolhe a medida da dose', () async {
    final base = Uri.parse(servidor.url!);
    await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/exemplo'),
      corpoForm: '',
    );
    final tela = await _requisitar(
      cliente,
      'GET',
      base.replace(queryParameters: {'aba': 'aplicar'}),
    );
    final medida = RegExp(
      '<select id="unidade".*?</select>',
      dotAll: true,
    ).firstMatch(tela.corpo)![0]!;
    expect(medida, contains('required'));
    expect(medida, isNot(contains('selected')));
    // A primeira opção é a que o navegador deixa marcada.
    expect(RegExp('<option value="([^"]*)"').firstMatch(medida)![1], isEmpty);
    expect(medida, contains('>Escolha a medida<'));

    Future<String> aplicar(String resto) async {
      final r = await _requisitar(
        cliente,
        'POST',
        base.resolve('/acao/aplicar'),
        corpoForm:
            'operacao_id=1&aplicador_ids=1&talhao_ids=1&data=2026-12-14'
            '&taxa=10&insumo_id=1&$resto',
      );
      expect(r.status, HttpStatus.seeOther);
      return Uri.decodeQueryComponent(r.location!);
    }

    for (final sem in ['dose_prevista=0.4', 'unidade=&dose_prevista=0.4']) {
      expect(await aplicar(sem), contains('Escolha a medida da dose'));
    }
    expect(await repos.aplicacoes.listarTodos(), isEmpty);

    // 0,4 mL é quase sempre 0,4 L: pergunta antes de gravar.
    const pequena = 'unidade=mL%2Fha&dose_prevista=0%2C4';
    final aviso = await aplicar(pequena);
    expect(aviso, contains('0,4 mL por hectare é muito pouco'));
    expect(aviso, contains('marque "Conferi"'));
    expect(await repos.aplicacoes.listarTodos(), isEmpty);

    expect(await aplicar('$pequena&confirmado=sim'), isNot(contains('erro=')));
    final salva = (await repos.aplicacoes.listarTodos()).single;
    expect(salva.insumos.single.dosePrevista, closeTo(0.0004, 1e-12));
    final historico = await _requisitar(
      cliente,
      'GET',
      base.replace(queryParameters: {'aba': 'historico'}),
    );
    expect(historico.corpo, contains('0,0004 L&#47;ha'));
  });

  test(
    'data que não existe e texto gigante voltam com uma frase curta',
    () async {
      final base = Uri.parse(servidor.url!);
      await _requisitar(
        cliente,
        'POST',
        base.resolve('/acao/exemplo'),
        corpoForm: '',
      );
      Future<String> aplicar(String data, {String motivo = ''}) async {
        final r = await _requisitar(
          cliente,
          'POST',
          base.resolve('/acao/aplicar'),
          corpoForm:
              'operacao_id=1&aplicador_ids=1&talhao_ids=1&data=$data&taxa=200'
              '&insumo_id=1&unidade=L%2Fha&dose_prevista=1&motivo=$motivo',
        );
        return Uri.decodeQueryComponent(r.location!);
      }

      expect(await aplicar('2026-02-30'), contains('2026-02-30 não existe'));
      expect(await aplicar('abc'), contains('use o formato AAAA-MM-DD'));
      final gigante = await aplicar('2026-12-14', motivo: 'x' * 70000);
      expect(gigante, contains('erro='));
      expect(gigante.length, lessThan(1000));
      expect(await repos.aplicacoes.listarTodos(), isEmpty);
    },
  );

  test('aba cadastros lista produtos, equipamentos, operacoes e troca PIN do trabalhador', () async {
    final base = Uri.parse(servidor.url!);
    await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/exemplo'),
      corpoForm: '',
    );

    Future<String> parte(String aba, String ver) async {
      final r = await _requisitar(
        cliente,
        'GET',
        base.replace(queryParameters: {'aba': aba, 'ver': ver}),
      );
      expect(r.status, HttpStatus.ok);
      return r.corpo;
    }

    final produtos = await parte('cadastros', 'produtos');
    expect(produtos, contains('Orkestra SC'));
    expect(produtos, contains('tipos_insumo_painel'));
    expect(await parte('cadastros', 'equipamentos'), contains('Drone DJI'));
    expect(await parte('cadastros', 'servicos'), contains('Pulverização'));
    expect(
      await parte('equipe', 'celular'),
      contains('/acao/trocar-pin-trabalhador'),
    );

    final pessoas = await _requisitar(
      cliente,
      'GET',
      base.resolve('/campo/api/pessoas'),
    );
    final trab = (jsonDecode(pessoas.corpo) as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .firstWhere((p) => p['papel'] == 'trabalhador');

    final troca = await _requisitar(
      cliente,
      'POST',
      base.resolve('/acao/trocar-pin-trabalhador'),
      corpoForm: 'usuario_id=${trab['id']}&pin=987654',
    );
    expect(troca.status, HttpStatus.seeOther);
    expect(troca.location, contains('aba=equipe'));
    expect(troca.location, isNot(contains('erro')));

    final loginVelho = await cliente.postUrl(base.resolve('/campo/api/entrar'));
    loginVelho.headers.contentType = ContentType.json;
    loginVelho.write(
      jsonEncode({'usuarioId': trab['id'], 'segredo': '123456'}),
    );
    final resVelho = await loginVelho.close();
    await resVelho.drain<void>();
    expect(resVelho.statusCode, HttpStatus.unauthorized);

    final loginNovo = await cliente.postUrl(base.resolve('/campo/api/entrar'));
    loginNovo.headers.contentType = ContentType.json;
    loginNovo.write(jsonEncode({'usuarioId': trab['id'], 'segredo': '987654'}));
    final resNovo = await loginNovo.close();
    await resNovo.drain<void>();
    expect(resNovo.statusCode, HttpStatus.ok);
  });

  test(
    'página de outro site não troca PIN nem lê o painel por outro nome',
    () async {
      final base = Uri.parse(servidor.url!);
      await _requisitar(
        cliente,
        'POST',
        base.resolve('/acao/exemplo'),
        corpoForm: '',
      );
      final pessoas = await _requisitar(
        cliente,
        'GET',
        base.resolve('/campo/api/pessoas'),
      );
      final trab = (jsonDecode(pessoas.corpo) as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .firstWhere((p) => p['papel'] == 'trabalhador');

      // Formulário escondido noutro site: o navegador manda o Origin dele.
      final deFora = await _requisitar(
        cliente,
        'POST',
        base.resolve('/acao/trocar-pin-trabalhador'),
        corpoForm: 'usuario_id=${trab['id']}&pin=111111',
        cabecalhos: {'origin': 'https://site-ruim.example'},
      );
      expect(deFora.status, HttpStatus.forbidden);

      Future<int> entrar(String pin) async {
        final req = await cliente.postUrl(base.resolve('/campo/api/entrar'));
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode({'usuarioId': trab['id'], 'segredo': pin}));
        final res = await req.close();
        await res.drain<void>();
        return res.statusCode;
      }

      expect(await entrar('111111'), HttpStatus.unauthorized);
      expect(await entrar('123456'), HttpStatus.ok);

      // Compras e o celular montado no painel também ficam protegidos.
      final apagar = await _requisitar(
        cliente,
        'POST',
        base.resolve('/compras/api/duplicadas/apagar'),
        corpoForm: '{}',
        cabecalhos: {'origin': 'null'},
      );
      expect(apagar.status, HttpStatus.forbidden);

      // O próprio painel (mesmo endereço no Origin) continua funcionando.
      final doPainel = await _requisitar(
        cliente,
        'POST',
        base.resolve('/acao/trocar-pin-trabalhador'),
        corpoForm: 'usuario_id=${trab['id']}&pin=246810',
        cabecalhos: {'origin': 'http://${base.authority}'},
      );
      expect(doPainel.status, HttpStatus.seeOther);
      expect(doPainel.location, isNot(contains('erro')));
      expect(await entrar('246810'), HttpStatus.ok);

      // Domínio de fora apontado para 127.0.0.1 ("DNS rebinding").
      final porOutroNome = await _requisitar(
        cliente,
        'GET',
        base.resolve('/?aba=cadastros'),
        cabecalhos: {'host': 'site-ruim.example:${base.port}'},
      );
      expect(porOutroNome.status, HttpStatus.forbidden);
      expect(porOutroNome.corpo, isNot(contains('Trabalhador de teste')));
    },
  );

  test('raiz abre Hoje na fazenda na ordem do que pede atenção, com as letras locais', () async {
    final base = Uri.parse(servidor.url!);
    final inicio = await _requisitar(cliente, 'GET', base);
    expect(inicio.status, HttpStatus.ok);
    expect(
      inicio.corpo,
      contains('<title>Hoje na fazenda | SystemAgro</title>'),
    );
    final partes = [
      'Anotações do celular',
      'Serviços desta semana',
      'Para repor no galpão',
      'Últimas aplicações',
    ].map((t) => inicio.corpo.indexOf(t)).toList();
    expect(partes.first, greaterThan(0));
    expect(partes, [...partes]..sort(), reason: 'ordem das partes');
    expect(inicio.corpo, contains('href="/?aba=aplicar"'));
    expect(inicio.corpo, contains('href="/?aba=servicos"'));
    expect(inicio.corpo, contains('href="/?aba=despesas"'));

    for (final fonte in [
      '/assets/fonts/atkinson-hyperlegible-next-latin-400-normal.woff2',
      '/assets/fonts/atkinson-hyperlegible-next-latin-700-normal.woff2',
      '/assets/fonts/atkinson-hyperlegible-next-latin-ext-400-normal.woff2',
      '/assets/fonts/atkinson-hyperlegible-next-latin-ext-700-normal.woff2',
    ]) {
      final req = await cliente.getUrl(base.resolve(fonte));
      final res = await req.close();
      await res.drain<void>();
      expect(res.statusCode, HttpStatus.ok, reason: fonte);
      expect(res.headers.contentType?.mimeType, 'font/woff2', reason: fonte);
    }
  });

  test('cabeçalhos de segurança em HTML e JSON da ajuda', () async {
    final base = Uri.parse(servidor.url!);
    final reqHtml = await cliente.getUrl(base);
    final resHtml = await reqHtml.close();
    await resHtml.drain<void>();
    expect(resHtml.statusCode, HttpStatus.ok);
    expect(
      resHtml.headers.value('content-security-policy'),
      contains("form-action 'self'"),
    );

    final reqJson = await cliente.postUrl(base.resolve('/api/ajuda'));
    reqJson.headers.contentType = ContentType.json;
    reqJson.write(jsonEncode({'pergunta': 'Como funciona?'}));
    final resJson = await reqJson.close();
    await resJson.drain<void>();
    expect(resJson.statusCode, HttpStatus.ok);
    expect(resJson.headers.value('x-content-type-options'), 'nosniff');
    expect(resJson.headers.value('x-frame-options'), 'DENY');
  });
}
