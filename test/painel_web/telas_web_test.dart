import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/aplicacao_service.dart';
import 'package:caderno_fazenda/services/dose_informada.dart';
import 'package:caderno_fazenda/services/parametros_repository.dart';
import 'package:test/test.dart';

Future<({int status, String corpo, String? location})> _req(
  HttpClient cliente,
  String metodo,
  Uri uri, {
  String? corpoForm,
  List<int>? corpoBytes,
  ContentType? contentType,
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
  } else if (corpoBytes != null) {
    if (contentType != null) {
      req.headers.contentType = contentType;
    }
    req.add(corpoBytes);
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
  late ParametrosRepositoryMemoria paramsRepo;
  late Uri base;

  setUp(() async {
    repos = Repositorios.memoria();
    paramsRepo = ParametrosRepositoryMemoria();
    final statusBanco = ResultadoInicializacaoBanco(
      repositorios: repos,
      modo: ModoConexaoBanco.memoriaLocal,
      mensagemStatus: 'Teste local em memória',
    );
    servidor = ServidorPainel(statusBanco, parametrosRepo: paramsRepo);
    await servidor.iniciar(porta: 0);
    base = Uri.parse(servidor.url!);
    cliente = HttpClient();
  });

  tearDown(() async {
    cliente.close(force: true);
    await servidor.fechar();
  });

  group('Aba Correções (corrigir e excluir)', () {
    test('corrige área com prévia antes/depois, bloqueia exclusão em uso e exclui livre', () async {
      final ex = await garantirDadosExemplo(repos);

      // Aba lista as áreas de exemplo.
      final lista = await _req(
        cliente,
        'GET',
        base.replace(queryParameters: {'aba': 'correcoes', 'tipo': 'area'}),
      );
      expect(lista.status, 200);
      expect(lista.corpo, contains('<h1>Correções</h1>'));
      expect(lista.corpo, contains(ex.sede.nome));

      // Prévia de correção da área.
      final prev = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/previa'),
        corpoForm:
            'tipo=area&id=${ex.sede.id}&nome=${Uri.encodeQueryComponent('Sítio Novo')}',
      );
      expect(prev.status, 303);
      expect(prev.location, contains('previa='));
      // Ainda não mudou!
      expect((await repos.areas.buscarPorId(ex.sede.id!))!.nome, 'Sede');

      final uriPrev = base.resolve(prev.location!);
      final htmlPrev = await _req(cliente, 'GET', uriPrev);
      expect(htmlPrev.corpo, contains('O que vai mudar'));
      expect(htmlPrev.corpo, contains('Sítio Novo'));

      final conf = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/confirmar'),
        corpoForm:
            'token=${Uri.encodeQueryComponent(uriPrev.queryParameters['previa']!)}',
      );
      expect(conf.status, 303);
      expect(conf.location, contains('ok='));
      expect((await repos.areas.buscarPorId(ex.sede.id!))!.nome, 'Sítio Novo');

      // Talhão > 500 ha exige "Conferi, pode salvar".
      final prevHa = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/previa'),
        corpoForm:
            'tipo=talhao&id=${ex.chico1.id}&nome=${Uri.encodeQueryComponent('Chico1')}&hectares=900',
      );
      final uriPrevHa = base.resolve(prevHa.location!);
      final htmlPrevHa = await _req(cliente, 'GET', uriPrevHa);
      expect(htmlPrevHa.corpo, contains('Conferi, pode salvar'));
      final semConf = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/confirmar'),
        corpoForm:
            'token=${Uri.encodeQueryComponent(uriPrevHa.queryParameters['previa']!)}',
      );
      expect(semConf.status, 303);
      expect(semConf.location, contains('erro='));
      expect((await repos.talhoes.buscarPorId(ex.chico1.id!))!.hectares, 2.8);

      // Área em uso (tem talhões): tela não oferece botão Excluir.
      final excBloq = await _req(
        cliente,
        'GET',
        base.replace(
          queryParameters: {
            'aba': 'correcoes',
            'acao': 'excluir',
            'tipo': 'area',
            'id': '${ex.sede.id}',
          },
        ),
      );
      expect(excBloq.corpo, contains('Não dá para excluir agora'));
      expect(
        excBloq.corpo,
        isNot(contains('action="/acao/correcoes/excluir"')),
      );

      // Talhão sem aplicação: mostra confirmação com "Não, voltar" e "Excluir".
      final excLivre = await _req(
        cliente,
        'GET',
        base.replace(
          queryParameters: {
            'aba': 'correcoes',
            'acao': 'excluir',
            'tipo': 'talhao',
            'id': '${ex.chico2.id}',
          },
        ),
      );
      expect(excLivre.corpo, contains('Excluir de vez?'));
      expect(excLivre.corpo, contains('Não, voltar'));
      expect(excLivre.corpo, contains('action="/acao/correcoes/excluir"'));

      final exclui = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/excluir'),
        corpoForm: 'tipo=talhao&id=${ex.chico2.id}',
      );
      expect(exclui.status, 303);
      expect(exclui.location, contains('ok='));
      expect(await repos.talhoes.buscarPorId(ex.chico2.id!), isNull);

      // Auditoria registrou alteração e exclusão.
      final ev = repos.auditoria.listar();
      expect(
        ev.any((e) => e.acao == 'ALTERACAO' && e.tabela == 'area'),
        isTrue,
      );
      expect(
        ev.any((e) => e.acao == 'EXCLUSAO' && e.tabela == 'talhao'),
        isTrue,
      );

      // CSRF continua bloqueado.
      final csrf = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/excluir'),
        corpoForm: 'tipo=talhao&id=${ex.chico1.id}',
        cabecalhos: {'origin': 'https://outro-site.example'},
      );
      expect(csrf.status, 403);
    });

    test('a correção de um não desfaz a que outro salvou no meio', () async {
      final ex = await garantirDadosExemplo(repos);
      Future<String> previa(String campos) async {
        final r = await _req(
          cliente,
          'POST',
          base.resolve('/acao/correcoes/previa'),
          corpoForm: 'tipo=talhao&id=${ex.chico1.id}&$campos',
        );
        return base.resolve(r.location!).queryParameters['previa']!;
      }

      Future<Map<String, String>> confirmar(String token) async {
        final r = await _req(
          cliente,
          'POST',
          base.resolve('/acao/correcoes/confirmar'),
          corpoForm: 'token=${Uri.encodeQueryComponent(token)}',
        );
        return base.resolve(r.location!).queryParameters;
      }

      final hectares = await previa('nome=Chico1&hectares=3,33');
      final nome = await previa('nome=Chico+Grande&hectares=2,8');
      expect(
        (await confirmar(hectares))['ok'],
        contains('hectares, de 2,8 para 3,33'),
      );
      expect(
        (await confirmar(nome))['erro'],
        contains('Alguém mudou este registro'),
      );
      final talhao = (await repos.talhoes.buscarPorId(ex.chico1.id!))!;
      expect(talhao.nome, 'Chico1');
      expect(talhao.hectares, 3.33);
    });

    test('corrige produto, equipamento, operação e aplicação (chuva, dose e exclusão)', () async {
      final ex = await garantirDadosExemplo(repos);

      // Corrigir produto (insumo).
      final pIns = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/previa'),
        corpoForm:
            'tipo=insumo&id=${ex.orkestra.id}&nome=Orkestra+SC'
            '&tipo_insumo=Fungicida&marca=Marca+Teste',
      );
      expect(pIns.status, 303);
      expect(pIns.location, contains('previa='));
      final uIns = base.resolve(pIns.location!);
      final cIns = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/confirmar'),
        corpoForm:
            'token=${Uri.encodeQueryComponent(uIns.queryParameters['previa']!)}',
      );
      expect(cIns.status, 303);
      expect(cIns.location, contains('ok='));
      final insAtual = await repos.insumos.buscarPorId(ex.orkestra.id!);
      expect(insAtual!.nome, 'Orkestra SC');
      expect(insAtual.marca, 'Marca Teste');
      final pOp = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/previa'),
        corpoForm:
            'tipo=operacao&id=${ex.operacao.id}'
            '&descricao=${Uri.encodeQueryComponent('Pulverização foliar')}',
      );
      final uOp = base.resolve(pOp.location!);
      await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/confirmar'),
        corpoForm:
            'token=${Uri.encodeQueryComponent(uOp.queryParameters['previa']!)}',
      );
      expect(
        (await repos.operacoes.buscarPorId(ex.operacao.id!))!.descricao,
        'Pulverização foliar',
      );

      // Corrigir equipamento (aplicador).
      final pAp = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/previa'),
        corpoForm:
            'tipo=aplicador&id=${ex.drone.id}'
            '&modelo=${Uri.encodeQueryComponent('DJI T50')}&litros=40&kg=50',
      );
      final uAp = base.resolve(pAp.location!);
      await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/confirmar'),
        corpoForm:
            'token=${Uri.encodeQueryComponent(uAp.queryParameters['previa']!)}',
      );
      final apAtual = await repos.aplicadores.buscarPorId(ex.drone.id!);
      expect(apAtual!.modelo, 'DJI T50');
      expect(apAtual.capacidadeMaximaL, 40);

      // Registrar aplicação para testar correção de chuva/dose e exclusão.
      final appService = AplicacaoService(
        repos.operacoes,
        repos.aplicadores,
        repos.talhoes,
        repos.insumos,
        repos.aplicacoes,
        servidor.parametros,
      );
      final resApp = await appService.registrar(
        data: DateTime(2026, 12, 10),
        operacaoId: ex.operacao.id!,
        aplicadorId: ex.drone.id!,
        talhaoIds: [ex.chico1.id!],
        taxaLitrosPorHa: 10,
        doses: [
          DoseInformada(
            insumoId: ex.orkestra.id!,
            dosePrevista: 0.5,
            unidade: 'L/ha',
          ),
        ],
      );
      final app = resApp.aplicacao;

      // Chuva em 1h (abaixo do limite de 3h) força motivo chuva; dose 10 L/ha
      // (>10x prevista de 0,5) exige confirmação extra.
      final pApp = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/previa'),
        corpoForm:
            'tipo=aplicacao&id=${app.id}&data=2026-12-11'
            '&observacao=${Uri.encodeQueryComponent('Chuva rápida')}'
            '&horas_chuva=1&dose_${ex.orkestra.id}=10'
            '&unidade_${ex.orkestra.id}=${Uri.encodeQueryComponent('L/ha')}',
      );
      expect(pApp.status, 303);
      final uApp = base.resolve(pApp.location!);
      final hApp = await _req(cliente, 'GET', uApp);
      expect(hApp.corpo, contains('Conferi, pode salvar'));
      expect(hApp.corpo, contains('motivo fica gravado como chuva'));

      final cApp = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/confirmar'),
        corpoForm:
            'token=${Uri.encodeQueryComponent(uApp.queryParameters['previa']!)}'
            '&confirmado=sim',
      );
      expect(cApp.status, 303);
      expect(cApp.location, contains('ok='));
      final appCorr = await repos.aplicacoes.buscarPorId(app.id!);
      expect(appCorr!.motivoReaplicacao, MotivoReaplicacao.chuva);
      expect(appCorr.insumos.single.doseRealizada, 10);

      // A dose do celular sai de uma divisão e tem mais de três casas. Abrir a
      // correção e salvar sem mexer nela não pode mudar a dose.
      appCorr.insumos.single.registrarDoseRealizada(0.075188);
      await repos.aplicacoes.salvar(appCorr);
      final ficha = await _req(
        cliente,
        'GET',
        base.replace(
          queryParameters: {
            'aba': 'correcoes',
            'tipo': 'aplicacao',
            'id': '${app.id}',
          },
        ),
      );
      final campoDose = 'dose_${ex.orkestra.id}';
      final escrita = RegExp('<input[^>]*name="$campoDose"[^>]*value="([^"]*)"')
          .firstMatch(ficha.corpo)![1]!;
      expect(escrita, '0,075188');

      // Menos de 1 mL por hectare: avisa e pede a confirmação.
      final pequena = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/previa'),
        corpoForm:
            'tipo=aplicacao&id=${app.id}&data=2026-12-11&horas_chuva=1'
            '&$campoDose=0%2C4&unidade_${ex.orkestra.id}=mL%2Fha',
      );
      final previa = await _req(
        cliente,
        'GET',
        base.resolve(pequena.location!),
      );
      expect(previa.corpo, contains('0,4 mL por hectare é muito pouco'));
      expect(previa.corpo, contains('0,0004 L&#47;ha (0,4 mL&#47;ha)'));
      expect(previa.corpo, contains('Conferi, pode salvar'));

      // Excluir aplicação apaga somente a aplicação; cadastros permanecem.
      final excApp = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/excluir'),
        corpoForm: 'tipo=aplicacao&id=${app.id}',
      );
      expect(excApp.status, 303);
      expect(await repos.aplicacoes.buscarPorId(app.id!), isNull);
      expect(await repos.talhoes.buscarPorId(ex.chico1.id!), isNotNull);
    });
  });

  group('Aba Parâmetros da fazenda', () {
    test(
      'mostra valores, valida, salva sem reiniciar e bloqueia CSRF',
      () async {
        final tela = await _req(
          cliente,
          'GET',
          base.replace(queryParameters: {'aba': 'parametros'}),
        );
        expect(tela.status, 200);
        expect(tela.corpo, contains('<h1>Parâmetros</h1>'));
        for (final MapEntry(key: campo, value: valor) in {
          'par_tolerancia': '10',
          'par_chuva': '3',
          'par_fator': '0,95',
        }.entries) {
          expect(
            tela.corpo,
            matches(RegExp('<input[^>]*id="$campo"[^>]*value="$valor"')),
          );
        }

        // Valor inválido (tolerância negativa) recusa.
        final inv = await _req(
          cliente,
          'POST',
          base.resolve('/acao/parametros/salvar'),
          corpoForm: 'tolerancia=-5&limite_chuva=3&fator_compra=0,95',
        );
        expect(inv.status, 303);
        expect(inv.location, contains('erro='));
        expect(servidor.parametros.toleranciaSobredosePercentual, 10);

        // Salva novos valores com vírgula brasileira e vale imediatamente.
        final ok = await _req(
          cliente,
          'POST',
          base.resolve('/acao/parametros/salvar'),
          corpoForm:
              'tolerancia=15&limite_chuva=4,5&fator_compra=0,92'
              '&nome_fazenda=Fazenda+Teste',
        );
        expect(ok.status, 303);
        expect(ok.location, contains('ok='));
        expect(servidor.parametros.toleranciaSobredosePercentual, 15);
        expect(servidor.parametros.limiteChuvaHoras, 4.5);
        expect(servidor.parametros.fatorCompra, 0.92);
        expect(servidor.parametros.nomeFazenda, 'Fazenda Teste');
        expect((await paramsRepo.carregar()).limiteChuvaHoras, 4.5);
        final salva = await _req(cliente, 'GET', base.resolve(ok.location!));
        expect(
          salva.corpo,
          matches(RegExp('<input[^>]*id="par_nome"[^>]*value="Fazenda Teste"')),
        );

        // Auditoria gravada.
        final mudanca = repos.auditoria.listar().singleWhere(
          (e) => e.tabela == 'parametros_fazenda',
        );
        expect(mudanca.acao, 'ALTERACAO');
        expect(mudanca.resumo, contains('fazenda: sem nome -> Fazenda Teste'));

        // CSRF bloqueado.
        final csrf = await _req(
          cliente,
          'POST',
          base.resolve('/acao/parametros/salvar'),
          corpoForm: 'tolerancia=99&limite_chuva=1&fator_compra=1',
          cabecalhos: {'origin': 'https://outro-site.example'},
        );
        expect(csrf.status, 403);
        expect(servidor.parametros.toleranciaSobredosePercentual, 15);
      },
    );
  });
}
