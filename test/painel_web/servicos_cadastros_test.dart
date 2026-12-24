import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';
import 'package:test/test.dart';

Future<
  ({
    int status,
    String corpo,
    List<int> bytes,
    String? location,
    ContentType? contentType,
  })
>
_req(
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
  final bytes = await res.fold<List<int>>([], (acc, c) => acc..addAll(c));
  final texto = utf8.decode(bytes);
  return (
    status: res.statusCode,
    corpo: texto,
    bytes: bytes,
    location: res.headers.value(HttpHeaders.locationHeader),
    contentType: res.headers.contentType,
  );
}

void main() {
  late ServidorPainel servidor;
  late HttpClient cliente;
  late Repositorios repos;
  late Uri base;

  setUp(() async {
    repos = Repositorios.memoria();
    servidor = ServidorPainel(
      ResultadoInicializacaoBanco(
        repositorios: repos,
        modo: ModoConexaoBanco.memoriaLocal,
        mensagemStatus: 'Teste local em memória',
      ),
    );
    await servidor.iniciar(porta: 0);
    base = Uri.parse(servidor.url!);
    cliente = HttpClient();
  });

  tearDown(() async {
    cliente.close(force: true);
    await servidor.fechar();
  });

  group('Utilitários de serviços e CSV', () {
    test('formata números no padrão brasileiro', () {
      expect(formatarNumeroBr(1200), '1.200');
      expect(formatarNumeroBr(8400, maximoCasas: 0), '8.400');
      expect(formatarNumeroBr(2.5), '2,5');
      expect(formatarNumeroBr(1200.5), '1.200,5');
      expect(formatarNumeroBr(0), '0');
    });

    test('protege células contra CSV injection', () {
      expect(protegerCelulaCsv('=SUM(A1:A2)'), "'=SUM(A1:A2)");
      expect(protegerCelulaCsv('+1+1'), "'+1+1");
      expect(protegerCelulaCsv('-10'), "'-10");
      expect(protegerCelulaCsv('@cmd'), "'@cmd");
      expect(protegerCelulaCsv('texto normal'), 'texto normal');
      expect(protegerCelulaCsv('a;b'), '"a;b"');
    });
  });

  group('B3 — Aba Serviços e Hoje na Fazenda', () {
    test('renderiza filtros, por pessoa, andamento %, por semana, lista e CSV com ;', () async {
      final ex = await garantirDadosExemplo(repos);
      final desbrota = (await repos.operacoes.buscarPorDescricao('Desbrota'))!;
      final colheita = (await repos.operacoes.buscarPorDescricao(
        'Colheita manual',
      ))!;
      final fulano = (await repos.pessoas.buscarPorNome('Fulano'))!;
      final beltrano = (await repos.pessoas.buscarPorNome('Beltrano'))!;

      final hoje = DateTime.now();
      final segunda = inicioDaSemana(hoje);

      // 3.400 plantas de 8.400 em Chico1 = 40%
      await repos.servicos.salvar(
        Servico(
          operacao: desbrota,
          data: segunda,
          talhaoIds: [ex.chico1.id!],
          pessoas: [
            ProducaoPessoa(pessoaId: fulano.id!, quantidade: 2000),
            ProducaoPessoa(pessoaId: beltrano.id!, quantidade: 1400),
          ],
          unidadeProducao: 'plantas',
          observacao: '=HYPERLINK("http://evil")',
        ),
      );
      // Serviço sem quantidade informada -> total "—"
      await repos.servicos.salvar(
        Servico(
          operacao: colheita,
          data: segunda.add(const Duration(days: 1)),
          talhaoIds: [ex.chico2.id!],
          pessoas: [ProducaoPessoa(pessoaId: fulano.id!)],
          unidadeProducao: 'medidas',
          aplicacaoId: 42,
        ),
      );
      // Serviço fora desta semana (não deve aparecer no filtro padrão)
      await repos.servicos.salvar(
        Servico(
          operacao: desbrota,
          data: segunda.subtract(const Duration(days: 20)),
          talhaoIds: [ex.chico1.id!],
          pessoas: [ProducaoPessoa(pessoaId: fulano.id!, quantidade: 500)],
          unidadeProducao: 'plantas',
        ),
      );

      // Aba Serviços no período padrão (esta semana)
      final resp = await _req(
        cliente,
        'GET',
        base.replace(queryParameters: {'aba': 'servicos'}),
      );
      expect(resp.status, 200);
      expect(resp.corpo, contains('href="/?aba=servicos"'));
      expect(resp.corpo, contains('Esta semana'));
      expect(resp.corpo, contains('Este mês'));
      expect(resp.corpo, contains('Esta safra'));
      expect(resp.corpo, contains('Baixar planilha'));
      expect(resp.corpo, contains('data-imprimir-pagina'));
      expect(resp.corpo, contains('3.400 de 8.400 plantas, 40%'));
      expect(resp.corpo, contains('2.000 plantas'));
      expect(resp.corpo, contains('1.400 plantas'));
      expect(resp.corpo, contains('Aplicação #42'));
      expect(resp.corpo, contains('Sem quantidade'));
      // Zero dinheiro de pessoa
      expect(resp.corpo.toLowerCase(), isNot(contains('salário')));
      expect(resp.corpo.toLowerCase(), isNot(contains('valor por planta')));

      // Filtro por categoria/serviço
      final filtrado = await _req(
        cliente,
        'GET',
        base.replace(
          queryParameters: {'aba': 'servicos', 'operacao_id': '${desbrota.id}'},
        ),
      );
      expect(filtrado.status, 200);
      expect(filtrado.corpo, contains('Desbrota'));
      expect(filtrado.corpo, isNot(contains('Aplicação #42')));

      // CSV respeita o filtro e protege contra CSV injection
      final csv = await _req(
        cliente,
        'GET',
        base.replace(
          path: '/exportar/servicos.csv',
          queryParameters: {
            'de': dataIso(segunda),
            'ate': dataIso(segunda.add(const Duration(days: 6))),
            'operacao_id': '${desbrota.id}',
          },
        ),
      );
      expect(csv.status, 200);
      expect(csv.contentType?.mimeType, 'text/csv');
      expect(csv.bytes.take(3).toList(), [0xEF, 0xBB, 0xBF]);
      expect(
        csv.corpo,
        contains(
          'Dia;Serviço;Categoria;Talhões;Pessoas;Total;Medida;Aplicação;Observação',
        ),
      );
      expect(csv.corpo, contains('3.400'));
      expect(csv.corpo, contains("'=HYPERLINK"));
      expect(csv.corpo, isNot(contains('Colheita manual')));

      // Hoje na fazenda: primeiro os serviços da semana, por último as
      // aplicações, e o menu leva a Serviços.
      final inicio = await _req(
        cliente,
        'GET',
        base.replace(queryParameters: {'aba': 'inicio'}),
      );
      expect(inicio.status, 200);
      final iServ = inicio.corpo.indexOf('Serviços desta semana');
      final iUlt = inicio.corpo.indexOf('Últimas aplicações');
      expect(iServ, greaterThan(-1));
      expect(iUlt, greaterThan(iServ));
      expect(inicio.corpo, contains('3.400 de 8.400 plantas, 40%'));
      expect(inicio.corpo, contains('href="/?aba=servicos"'));
    });
  });

  group('B4 — Cadastros de serviço, equipe e plantas do talhão', () {
    test(
      'nome com dois espaços é o mesmo cadastro, e a tela diz qual',
      () async {
        Future<String?> recado(String caminho, String form) async {
          final r = await _req(
            cliente,
            'POST',
            base.resolve(caminho),
            corpoForm: form,
          );
          expect(r.status, 303);
          return Uri.parse(r.location!).queryParameters['erro'];
        }

        const area = '/acao/cadastro-area';
        expect(await recado(area, 'nome=Sede+Nova'), isNull);
        expect(
          await recado(area, 'nome=Sede++Nova'),
          contains('Já existe a área "Sede Nova"'),
        );

        final id = (await repos.areas.buscarPorNome('Sede Nova'))!.id;
        const talhao = '/acao/cadastro-talhao';
        final resto = '&area_id=$id&hectares=2';
        expect(await recado(talhao, 'nome=Chico+Um$resto'), isNull);
        expect(
          await recado(talhao, 'nome=Chico++Um$resto'),
          contains('já existe nesta área'),
        );

        const servico = '/acao/cadastro-operacao';
        const perfil = '&tem_perfil=1&categoria=Outros&equipamento=nao';
        expect(await recado(servico, 'descricao=Limpar+cerca$perfil'), isNull);
        expect(
          await recado(servico, 'descricao=Limpar++cerca$perfil'),
          contains('Já existe o serviço "Limpar cerca"'),
        );

        const pessoa = '/acao/equipe/nova-pessoa';
        expect(await recado(pessoa, 'nome=Ana+Teste&vinculo=fixo'), isNull);
        expect(
          await recado(pessoa, 'nome=Ana++Teste&vinculo=fixo'),
          contains('Já existe "Ana Teste" na equipe'),
        );
      },
    );

    test('cadastra, valida equipamento obrigatório e desativa serviço', () async {
      // Cadastro inválido: usa produto sem equipamento obrigatório -> erro
      final invalido = await _req(
        cliente,
        'POST',
        base.resolve('/acao/cadastro-operacao'),
        corpoForm:
            'tem_perfil=1&descricao=Pulv+Invalida&categoria=Aplica%C3%A7%C3%A3o'
            '&usa_insumo=sim&equipamento=nao',
      );
      expect(invalido.status, 303);
      expect(invalido.location, contains('erro='));
      expect(await repos.operacoes.buscarPorDescricao('Pulv Invalida'), isNull);

      // Cadastro válido: serviço sem produto, sem equipamento, medida plantas
      final ok = await _req(
        cliente,
        'POST',
        base.resolve('/acao/cadastro-operacao'),
        corpoForm:
            'tem_perfil=1&descricao=Desbrota+Teste'
            '&categoria=Tratos+culturais&equipamento=nao'
            '&unidade_producao=plantas',
      );
      expect(ok.status, 303);
      expect(ok.location, contains('ok='));
      final op = await repos.operacoes.buscarPorDescricao('Desbrota Teste');
      expect(op, isNotNull);
      expect(op!.usaInsumo, isFalse);
      expect(op.equipamento, UsoEquipamento.nao);
      expect(op.unidadeProducao, 'plantas');
      expect(op.ativo, isTrue);

      // Desativar e reativar
      final des = await _req(
        cliente,
        'POST',
        base.resolve('/acao/alternar-operacao'),
        corpoForm: 'operacao_id=${op.id}',
      );
      expect(des.status, 303);
      expect((await repos.operacoes.buscarPorId(op.id!))!.ativo, isFalse);

      final reat = await _req(
        cliente,
        'POST',
        base.resolve('/acao/alternar-operacao'),
        corpoForm: 'operacao_id=${op.id}',
      );
      expect(reat.status, 303);
      expect((await repos.operacoes.buscarPorId(op.id!))!.ativo, isTrue);

      // Compatibilidade: só descricao cria aplicação
      final legado = await _req(
        cliente,
        'POST',
        base.resolve('/acao/cadastro-operacao'),
        corpoForm: 'descricao=Aplicacao+Legado',
      );
      expect(legado.status, 303);
      final opLegado = await repos.operacoes.buscarPorDescricao(
        'Aplicacao Legado',
      );
      expect(opLegado!.usaInsumo, isTrue);
      expect(opLegado.equipamento, UsoEquipamento.obrigatorio);

      // Auditoria registrada
      expect(
        repos.auditoria.listar().any(
          (e) => e.tabela == 'operacao' && e.acao == 'CADASTRO',
        ),
        isTrue,
      );
      expect(
        repos.auditoria.listar().any(
          (e) => e.tabela == 'operacao' && e.acao == 'ALTERACAO',
        ),
        isTrue,
      );
    });

    test('cadastra e desativa pessoa da equipe sem celular', () async {
      final telaVazia = await _req(
        cliente,
        'GET',
        base.replace(queryParameters: {'aba': 'equipe', 'ver': 'pessoas'}),
      );
      expect(telaVazia.status, 200);
      expect(telaVazia.corpo, contains('Ninguém na equipe ainda.'));
      expect(telaVazia.corpo, contains('action="/acao/equipe/nova-pessoa"'));

      final add = await _req(
        cliente,
        'POST',
        base.resolve('/acao/equipe/nova-pessoa'),
        corpoForm: 'nome=Beltrano+Teste&vinculo=diarista',
      );
      expect(add.status, 303);
      expect(add.location, contains('ok='));
      final pessoa = await repos.pessoas.buscarPorNome('Beltrano Teste');
      expect(pessoa, isNotNull);
      expect(pessoa!.vinculo, VinculoPessoa.diarista);
      expect(pessoa.usuarioCampoId, isNull);
      expect(pessoa.ativo, isTrue);

      // Aparece com o vínculo e sem "Usa o celular"
      final telaCom = await _req(
        cliente,
        'GET',
        base.replace(queryParameters: {'aba': 'equipe', 'ver': 'pessoas'}),
      );
      expect(telaCom.corpo, contains('Beltrano Teste'));
      expect(telaCom.corpo, contains('Diarista'));
      expect(telaCom.corpo, isNot(contains('<small>Usa o celular')));
      expect(telaCom.corpo.toLowerCase(), isNot(contains('salário')));

      // Alternar ativo
      final off = await _req(
        cliente,
        'POST',
        base.resolve('/acao/equipe/alternar-pessoa'),
        corpoForm: 'pessoa_id=${pessoa.id}',
      );
      expect(off.status, 303);
      expect((await repos.pessoas.buscarPorId(pessoa.id!))!.ativo, isFalse);

      expect(
        repos.auditoria.listar().any(
          (e) => e.tabela == 'pessoa_equipe' && e.acao == 'CADASTRO',
        ),
        isTrue,
      );
      expect(
        repos.auditoria.listar().any(
          (e) => e.tabela == 'pessoa_equipe' && e.acao == 'ALTERACAO',
        ),
        isTrue,
      );
    });

    test('cadastra e corrige plantas (pés) do talhão', () async {
      final ex = await garantirDadosExemplo(repos);
      final cad = await _req(
        cliente,
        'POST',
        base.resolve('/acao/cadastro-talhao'),
        corpoForm:
            'area_id=${ex.sede.id}&nome=Chico3&hectares=2%2C5&plantas=7.500',
      );
      expect(cad.status, 303);
      expect(cad.location, contains('ok='));
      final t = await repos.talhoes.buscarPorAreaENome(ex.sede.id!, 'Chico3');
      expect(t, isNotNull);
      expect(t!.plantas, 7500);

      // Correção com prévia e confirmação
      final prev = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/previa'),
        corpoForm:
            'tipo=talhao&id=${t.id}&nome=Chico3&hectares=2%2C5&plantas=8.000',
      );
      expect(prev.status, 303);
      final uriPrev = base.resolve(prev.location!);
      final htmlPrev = await _req(cliente, 'GET', uriPrev);
      expect(htmlPrev.corpo, contains('Plantas (pés)'));
      expect(htmlPrev.corpo, contains('7.500'));
      expect(htmlPrev.corpo, contains('8.000'));

      final conf = await _req(
        cliente,
        'POST',
        base.resolve('/acao/correcoes/confirmar'),
        corpoForm:
            'token=${Uri.encodeQueryComponent(uriPrev.queryParameters['previa']!)}',
      );
      expect(conf.status, 303);
      expect((await repos.talhoes.buscarPorId(t.id!))!.plantas, 8000);
    });
  });

  group('Aprovação de serviço sem produto e CSRF', () {
    test('aprova serviço sem produto sem calda e diz onde ele ficou', () async {
      final ex = await garantirDadosExemplo(repos);
      final desbrota = (await repos.operacoes.buscarPorDescricao('Desbrota'))!;
      final fulano = (await repos.pessoas.buscarPorNome('Fulano'))!;
      final trab = await servidor.autenticacaoCampo.criarUsuario(
        nome: 'Trabalhador Teste',
        papel: PapelUsuario.trabalhador,
        segredo: '123456',
      );
      final lanc = await servidor.campo.inserirLancamento(
        LancamentoCampo(
          codigo: 'lanc-sem-prod-1',
          usuarioId: trab.id!,
          data: DateTime.now(),
          areaId: ex.sede.id,
          talhaoIds: [ex.chico1.id!],
          operacaoId: desbrota.id,
          pessoas: [PessoaLancamento(pessoaId: fulano.id, quantidade: 350)],
          itens: const [],
          enviadoEm: DateTime.now(),
        ),
      );

      final tela = await _req(
        cliente,
        'GET',
        base.replace(queryParameters: {'aba': 'aprovacoes'}),
      );
      expect(tela.status, 200);
      expect(tela.corpo, contains('Sem produto'));
      expect(tela.corpo, contains('Aprovar serviço'));
      expect(tela.corpo, contains('Fulano'));
      expect(tela.corpo, contains('350'));
      expect(tela.corpo, isNot(contains('name="taxa"')));

      final aprovar = await _req(
        cliente,
        'POST',
        base.resolve('/acao/aprovar-campo'),
        corpoForm:
            'lancamento_id=${lanc.id}&operacao_id=${desbrota.id}'
            '&talhao_ids=${ex.chico1.id}&item_count=0'
            '&pessoa_count=1&pessoa_id_0=${fulano.id}&pessoa_qtd_0=360',
      );
      expect(aprovar.status, 303);
      final ok = Uri.parse(aprovar.location!).queryParameters['ok'] ?? '';
      expect(ok, contains('já conta em Serviços'));

      final srv = await repos.servicos.buscarPorLancamentoCampo(lanc.id!);
      expect(srv, isNotNull);
      expect(srv!.aplicacaoId, isNull);
      expect(srv.totalProducao, 360);
    });

    test('POST de outro site é recusado com 403 nas novas rotas', () async {
      final rotas = [
        ('/acao/cadastro-operacao', 'descricao=X'),
        ('/acao/alternar-operacao', 'operacao_id=1'),
        ('/acao/equipe/nova-pessoa', 'nome=Invasor&vinculo=diarista'),
        ('/acao/equipe/alternar-pessoa', 'pessoa_id=1'),
      ];
      for (final (rota, form) in rotas) {
        final r = await _req(
          cliente,
          'POST',
          base.resolve(rota),
          corpoForm: form,
          cabecalhos: {'origin': 'https://outro-site.example'},
        );
        expect(r.status, 403, reason: 'Rota $rota não recusou CSRF');
      }
    });
  });
}
