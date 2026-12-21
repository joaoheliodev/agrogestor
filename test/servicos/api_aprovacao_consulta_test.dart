import 'dart:convert';

import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/drone.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/servicos/consulta_servicos.dart';
import 'package:test/test.dart';

void main() {
  late Repositorios repos;
  late CampoRepositoryMemoria campo;
  late Autenticacao auth;
  late AprovacaoService aprovacao;
  late ServidorCampo servidor;
  late UsuarioCampo trab;
  late UsuarioCampo admin;
  late String sessaoTrab;
  late String sessaoAdmin;
  late Area sede;
  late Talhao t1;
  late Talhao t2;
  late Operacao pulv;
  late Operacao desbrota;
  late PessoaEquipe fulano;
  late Drone drone;
  late Insumo insumo;

  setUp(() async {
    repos = Repositorios.memoria();
    campo = CampoRepositoryMemoria();
    auth = Autenticacao(
      campo,
      chaveAssinatura: 'chave-de-teste-servicos-123456',
      voltas: 10,
    );
    trab = await auth.criarUsuario(
      nome: 'Fulano',
      papel: PapelUsuario.trabalhador,
      segredo: '123456',
    );
    admin = await auth.criarUsuario(
      nome: 'Admin Teste',
      papel: PapelUsuario.administrador,
      segredo: 'admin1234',
    );
    fulano = await repos.pessoas.salvar(
      PessoaEquipe(
        nome: 'Fulano',
        vinculo: VinculoPessoa.fixo,
        usuarioCampoId: trab.id,
      ),
    );
    sede = await repos.areas.salvar(Area(nome: 'Sítio Teste'));
    t1 = await repos.talhoes.salvar(
      Talhao(nome: 'T1', hectares: 2.8, area: sede, plantas: 1000),
    );
    t2 = await repos.talhoes.salvar(
      Talhao(nome: 'T2', hectares: 3.0, area: sede),
    );
    pulv = await repos.operacoes.salvar(Operacao(descricao: 'Pulverização'));
    desbrota = await repos.operacoes.salvar(
      Operacao(
        descricao: 'Desbrota',
        categoria: 'Tratos culturais',
        usaInsumo: false,
        equipamento: UsoEquipamento.nao,
        unidadeProducao: 'plantas',
      ),
    );
    drone = await repos.aplicadores.salvar(
      Drone(modelo: 'DJI', capacidadeMaximaL: 40),
    ) as Drone;
    insumo = await repos.insumos.salvar(
      Insumo(nome: 'Produto X', tipo: 'Fungicida'),
    );
    aprovacao = AprovacaoService(
      campo,
      repos,
      parametros: () =>
          ParametrosOperacionais(toleranciaSobredosePercentual: 10),
    );
    servidor = ServidorCampo(repos, campo, auth, aprovacao);
    sessaoTrab = await auth.entrar(trab.id!, '123456');
    sessaoAdmin = await auth.entrar(admin.id!, 'admin1234');
  });

  test('GET /api/cadastro entrega perfil de operações, pessoas com euMesmo, plantas e listas', () async {
    final resp = await servidor.responder(
      PedidoCampo('GET', '/api/cadastro', sessao: sessaoTrab),
    );
    expect(resp.status, 200);
    final j = resp.json as Map<String, Object?>;
    expect(j['unidadesProducao'], unidadesDeProducao);
    expect(j['categoriasServico'], categoriasDeServico);
    expect(j['trabalhadores'], isNotEmpty);

    final pessoas = (j['pessoas'] as List).cast<Map<String, Object?>>();
    expect(pessoas.single['nome'], 'Fulano');
    expect(pessoas.single['vinculo'], 'fixo');
    expect(pessoas.single['euMesmo'], isTrue);

    final talhoes = (j['talhoes'] as List).cast<Map<String, Object?>>();
    expect(talhoes.first['plantas'], 1000);

    final ops = (j['operacoes'] as List).cast<Map<String, Object?>>();
    final opDesbrota = ops.firstWhere((o) => o['nome'] == 'Desbrota');
    expect(opDesbrota['categoria'], 'Tratos culturais');
    expect(opDesbrota['usaInsumo'], isFalse);
    expect(opDesbrota['equipamento'], 'nao');
    expect(opDesbrota['unidadeProducao'], 'plantas');
  });

  test('fluxo completo: desbrota com Outra pessoa, correção, cadastro e aprovação sem calda', () async {
    final post = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/lancamentos',
        sessao: sessaoTrab,
        corpo: jsonEncode({
          'codigo': 'serv-fluxo-0001',
          'data': '2026-12-18',
          'operacaoId': desbrota.id,
          'areaId': sede.id,
          'talhaoIds': [t1.id],
          'pessoas': [
            {'pessoaId': fulano.id, 'quantidade': 350},
            {'nomeOutro': 'Beltrano', 'quantidade': 250},
          ],
          'itens': [],
          'aplicadorIds': [],
        }),
      ),
    );
    expect(post.status, 200);
    final id = (post.json as Map)['id'] as int;

    // GET /meus mostra pessoas, unidadeProducao e totalProducao.
    final meus = await servidor.responder(
      PedidoCampo('GET', '/api/lancamentos/meus', sessao: sessaoTrab),
    );
    final itemMeu = (meus.json as List).single as Map<String, Object?>;
    expect(itemMeu['unidadeProducao'], 'plantas');
    expect(itemMeu['totalProducao'], 600);
    expect((itemMeu['pessoas'] as List).first['nome'], 'Fulano');

    // Aprovar sem resolver "Outra pessoa" falha.
    final falha = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/lancamentos/$id/aprovar',
        sessao: sessaoAdmin,
        corpo: jsonEncode({}),
      ),
    );
    expect(falha.status, 400);

    // Admin cadastra Beltrano na equipe.
    final cadPessoa = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/cadastros/pessoa',
        sessao: sessaoAdmin,
        corpo: jsonEncode({'nome': 'Beltrano', 'vinculo': 'diarista'}),
      ),
    );
    expect(cadPessoa.status, 200);
    final beltranoId = (cadPessoa.json as Map)['id'] as int;

    // Admin aprova sem taxa (serviço não usa produto) corrigindo a quantidade.
    final ok = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/lancamentos/$id/aprovar',
        sessao: sessaoAdmin,
        corpo: jsonEncode({
          'correcao': {
            'pessoas': [
              {'pessoaId': fulano.id, 'quantidade': 300},
              {'pessoaId': beltranoId, 'quantidade': null},
            ],
          },
        }),
      ),
    );
    expect(ok.status, 200);
    final respOk = ok.json as Map<String, Object?>;
    expect(respOk['situacao'], 'aprovado');
    expect(respOk['servicoId'], isNotNull);
    expect(respOk['aplicacaoId'], isNull);

    // Fila do admin com situacao=aprovado traz perfil e servicoId.
    final filaAprov = await servidor.responder(
      PedidoCampo(
        'GET',
        '/api/admin/lancamentos',
        parametros: const {'situacao': 'aprovado'},
        sessao: sessaoAdmin,
      ),
    );
    final det = (filaAprov.json as List).single as Map<String, Object?>;
    expect(det['servicoId'], respOk['servicoId']);
    expect((det['perfil'] as Map)['usaInsumo'], isFalse);

    // ConsultaServicos consolida produção, andamento e semana.
    final consulta = ConsultaServicos.dosRepositorios(repos);
    final porPessoa = await consulta.producaoPorPessoa(const FiltroServicos());
    final f = porPessoa.firstWhere((p) => p.pessoa.id == fulano.id);
    final b = porPessoa.firstWhere((p) => p.pessoa.id == beltranoId);
    expect(f.total, 300);
    expect(f.dias, 1);
    expect(f.semQuantidade, 0);
    expect(b.total, 0);
    expect(b.semQuantidade, 1);

    final andamento = await consulta.andamentoPorTalhao(
      operacaoId: desbrota.id!,
    );
    final at1 = andamento.firstWhere((a) => a.talhao.id == t1.id);
    expect(at1.feito, 300);
    expect(at1.percentual, closeTo(30.0, 1e-9));

    final porSemana = await consulta.porSemana(const FiltroServicos());
    expect(porSemana.single.semana, DateTime(2026, 12, 14)); // segunda-feira
    expect(porSemana.single.total, 300);
  });

  test(
    'aplicação de insumo exige taxa e cria servico ligado à aplicacao',
    () async {
      final post = await servidor.responder(
        PedidoCampo(
          'POST',
          '/api/lancamentos',
          sessao: sessaoTrab,
          corpo: jsonEncode({
            'codigo': 'serv-pulv-0001',
            'data': '2026-12-18',
            'operacaoId': pulv.id,
            'areaId': sede.id,
            'talhaoIds': [t2.id],
            'pessoas': [
              {'pessoaId': fulano.id},
            ],
            'aplicadorIds': [drone.id],
            'itens': [
              {'insumoId': insumo.id, 'quantidade': 2.0, 'unidade': 'L'},
            ],
          }),
        ),
      );
      expect(post.status, 200);
      final id = (post.json as Map)['id'] as int;

      final semTaxa = await servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/lancamentos/$id/aprovar',
          sessao: sessaoAdmin,
          corpo: jsonEncode({}),
        ),
      );
      expect(semTaxa.status, 400);

      final ok = await servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/lancamentos/$id/aprovar',
          sessao: sessaoAdmin,
          corpo: jsonEncode({'taxa': 100}),
        ),
      );
      expect(ok.status, 200);
      final j = ok.json as Map<String, Object?>;
      expect(j['servicoId'], isNotNull);
      expect(j['aplicacaoId'], isNotNull);
    },
  );

  test(
    'cadastros/operacao aceita perfil e cadastros/talhao aceita plantas',
    () async {
      final opResp = await servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/cadastros/operacao',
          sessao: sessaoAdmin,
          corpo: jsonEncode({
            'nome': 'Arruação nova',
            'categoria': 'Colheita',
            'usaInsumo': false,
            'equipamento': 'opcional',
            'unidadeProducao': 'linhas',
          }),
        ),
      );
      expect(opResp.status, 200);
      expect((opResp.json as Map)['equipamento'], 'opcional');

      final tResp = await servidor.responder(
        PedidoCampo(
          'POST',
          '/api/admin/cadastros/talhao',
          sessao: sessaoAdmin,
          corpo: jsonEncode({
            'areaId': sede.id,
            'nome': 'T3',
            'hectares': 1.5,
            'plantas': 4500,
          }),
        ),
      );
      expect(tResp.status, 200);
      expect((tResp.json as Map)['plantas'], 4500);
    },
  );

  test('POST /api/lancamentos com pessoas vazia falha com mensagem clara e correção vazia falha no formato novo', () async {
    final vazio = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/lancamentos',
        sessao: sessaoTrab,
        corpo: jsonEncode({
          'codigo': 'serv-sem-pessoa-1',
          'data': '2026-12-18',
          'operacaoId': desbrota.id,
          'areaId': sede.id,
          'talhaoIds': [t1.id],
          'pessoas': [],
          'itens': [],
          'aplicadorIds': [],
        }),
      ),
    );
    expect(vazio.status, 400);
    expect((vazio.json as Map)['erro'], contains('pessoa'));

    final ok = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/lancamentos',
        sessao: sessaoTrab,
        corpo: jsonEncode({
          'codigo': 'serv-corr-vazia-1',
          'data': '2026-12-18',
          'operacaoId': desbrota.id,
          'areaId': sede.id,
          'talhaoIds': [t1.id],
          'pessoas': [
            {'pessoaId': fulano.id, 'quantidade': 100},
          ],
          'itens': [],
          'aplicadorIds': [],
        }),
      ),
    );
    expect(ok.status, 200);
    final id = (ok.json as Map)['id'] as int;

    final corrVazia = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/lancamentos/$id/aprovar',
        sessao: sessaoAdmin,
        corpo: jsonEncode({
          'correcao': {'pessoas': []},
        }),
      ),
    );
    expect(corrVazia.status, 400);
    expect((corrVazia.json as Map)['erro'], contains('pessoa'));
  });

  test('andamentoPorTalhao retorna percentual nulo para medidas e ignora unidade divergente', () async {
    final colheita = await repos.operacoes.salvar(
      Operacao(
        descricao: 'Colheita manual',
        categoria: 'Colheita',
        usaInsumo: false,
        equipamento: UsoEquipamento.nao,
        unidadeProducao: 'medidas',
      ),
    );
    final lCol = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/lancamentos',
        sessao: sessaoTrab,
        corpo: jsonEncode({
          'codigo': 'serv-colheita-001',
          'data': '2026-12-18',
          'operacaoId': colheita.id,
          'areaId': sede.id,
          'talhaoIds': [t1.id],
          'pessoas': [
            {'pessoaId': fulano.id, 'quantidade': 120},
          ],
          'itens': [],
          'aplicadorIds': [],
        }),
      ),
    );
    final idCol = (lCol.json as Map)['id'] as int;
    final apCol = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/lancamentos/$idCol/aprovar',
        sessao: sessaoAdmin,
        corpo: jsonEncode({}),
      ),
    );
    expect(apCol.status, 200);

    final consulta = ConsultaServicos.dosRepositorios(repos);
    final andamento = await consulta.andamentoPorTalhao(
      operacaoId: colheita.id!,
    );
    final at1 = andamento.firstWhere((a) => a.talhao.id == t1.id);
    expect(at1.feito, 120);
    expect(at1.percentual, isNull);
  });

  test('aprovar rejeita talhaoId inexistente em operação sem insumo e não herda unidadeProducaoOutro', () async {
    final outro = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/lancamentos',
        sessao: sessaoTrab,
        corpo: jsonEncode({
          'codigo': 'serv-outro-unid-01',
          'data': '2026-12-18',
          'operacaoOutro': 'Serviço especial',
          'unidadeProducaoOutro': 'plantas',
          'areaId': sede.id,
          'talhaoIds': [t1.id],
          'pessoas': [
            {'pessoaId': fulano.id},
          ],
          'itens': [],
          'aplicadorIds': [],
        }),
      ),
    );
    expect(outro.status, 200, reason: '${outro.json}');
    final id = (outro.json as Map)['id'] as int;

    // Talhão inexistente em operação sem insumo deve falhar ANTES de aprovar.
    final talhaoRuim = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/lancamentos/$id/aprovar',
        sessao: sessaoAdmin,
        corpo: jsonEncode({
          'correcao': {
            'operacaoId': desbrota.id,
            'talhaoIds': [9999],
          },
        }),
      ),
    );
    expect(talhaoRuim.status, 400);
    expect((await campo.buscarLancamento(id))!.pendente, isTrue);

    // Aprovando com operação sem produção (unidadeProducao == null),
    // unidadeProducaoOutro residual NÃO deve vazar para o serviço.
    final semProd = await repos.operacoes.salvar(
      Operacao(
        descricao: 'Limpeza de estrada',
        categoria: 'Manutenção',
        usaInsumo: false,
        equipamento: UsoEquipamento.nao,
      ),
    );
    final ok = await servidor.responder(
      PedidoCampo(
        'POST',
        '/api/admin/lancamentos/$id/aprovar',
        sessao: sessaoAdmin,
        corpo: jsonEncode({
          'correcao': {'operacaoId': semProd.id},
        }),
      ),
    );
    expect(ok.status, 200, reason: '${ok.json}');
    final srv = await repos.servicos.buscarPorLancamentoCampo(id);
    expect(srv!.unidadeProducao, isNull);
  });
}
