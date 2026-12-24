import 'dart:convert';

import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:test/test.dart';

import 'cenario_colheita.dart';

typedef _Json = Map<String, Object?>;

/// A colheita anotada no celular, de ponta a ponta pela API: o funcionário
/// anota, o administrador confere e aprova, e ela aparece na conta de cada um.
void main() {
  late Repositorios repos;
  late CampoRepositoryMemoria campo;
  late ServidorCampo servidor;
  late CenarioColheita c;
  late String funcionario;
  late String administrador;
  var enviados = 0;

  setUp(() async {
    repos = Repositorios.memoria();
    c = await CenarioColheita.criar(repos);
    campo = CampoRepositoryMemoria();
    // O mesmo dia do cenário: 20 de julho, ao meio-dia em Brasília.
    DateTime agora() => DateTime.utc(c.ano, 7, 20, 15);
    final auth = Autenticacao(
      campo,
      chaveAssinatura: 'chave-de-teste-colheita-123456',
      voltas: 10,
    );
    final quemAnota = await auth.criarUsuario(
      nome: 'Fulano',
      papel: PapelUsuario.trabalhador,
      segredo: '123456',
    );
    final quemAprova = await auth.criarUsuario(
      nome: 'Secretária',
      papel: PapelUsuario.administrador,
      segredo: 'senha-forte',
    );
    servidor = ServidorCampo(
      repos,
      campo,
      auth,
      AprovacaoService(
        campo,
        repos,
        parametros: () =>
            ParametrosOperacionais(toleranciaSobredosePercentual: 10),
        agora: agora,
      ),
    );
    funcionario = await auth.entrar(quemAnota.id!, '123456');
    administrador = await auth.entrar(quemAprova.id!, 'senha-forte');
  });

  Future<RespostaCampo> pedir(
    String caminho, {
    required String sessao,
    Object? corpo,
  }) => servidor.responder(
    PedidoCampo(
      corpo == null ? 'GET' : 'POST',
      caminho,
      sessao: sessao,
      corpo: corpo == null ? '' : jsonEncode(corpo),
    ),
  );

  _Json linha(Object quem, {num? quilos, num? alqueires}) => {
    if (quem is PessoaEquipe) 'pessoaId': quem.id else 'nomeOutro': quem,
    'pesoKg': quilos,
    'quantidade': alqueires,
  };

  Future<RespostaCampo> anotar(
    List<_Json> pessoas, {
    String dia = '2026-07-18',
    List<int>? talhoes,
    int? operacaoId,
  }) => pedir(
    '/api/lancamentos',
    sessao: funcionario,
    corpo: {
      'codigo': 'colheita-${++enviados}',
      'data': dia,
      'operacaoId': operacaoId ?? c.manual.id,
      'talhaoIds': talhoes ?? [c.baixada.id!],
      'pessoas': pessoas,
      'itens': <Object>[],
      'aplicadorIds': <Object>[],
    },
  );

  Future<int> anotado(List<_Json> pessoas) async {
    final r = await anotar(pessoas);
    expect(r.status, 200, reason: '${r.json}');
    return (r.json! as _Json)['id']! as int;
  }

  Future<RespostaCampo> aprovar(
    int id, {
    List<_Json>? pessoas,
    _Json correcao = const {},
    bool confirmado = false,
  }) => pedir(
    '/api/admin/lancamentos/$id/aprovar',
    sessao: administrador,
    corpo: {
      'correcao': {...correcao, 'pessoas': ?pessoas},
      'confirmado': confirmado,
    },
  );

  Matcher respondeu(int status, [String? erro]) => isA<RespostaCampo>()
      .having((r) => r.status, 'status', status)
      .having(
        (r) => erro == null ? null : (r.json! as _Json)['erro'],
        'erro',
        erro == null ? isNull : contains(erro),
      );

  Future<PessoaEquipe?> naEquipe(String nome) =>
      repos.pessoas.buscarPorNome(nome);

  Future<bool> pendente(int id) async =>
      (await campo.buscarLancamento(id))!.situacao ==
      SituacaoLancamento.pendente;

  Future<List<double?>> alqueiresDe(PessoaEquipe pessoa) async => [
    for (final d in (await c.colheita.conta(pessoa.id!)).dias)
      for (final l in d.linhas) l.producao.quantidade,
  ];

  group('o celular do funcionário', () {
    test('sabe o peso do alqueire de cada talhão, e nunca o valor', () async {
      await c.medida(c.baixada, peso: 30, valor: 28.75);
      await c.medida(c.morro, valor: 31.25);
      c.ana.chavePix = 'ana@exemplo.com';
      await repos.pessoas.salvar(c.ana);

      final r = await pedir('/api/cadastro', sessao: funcionario);

      final talhoes = ((r.json! as _Json)['talhoes']! as List).cast<_Json>();
      expect(
        {for (final t in talhoes) t['nome']: t['kgPorAlqueire']},
        {'Baixada': 30.0, 'Morro': null},
      );
      final tudo = jsonEncode(r.json);
      expect(tudo, isNot(contains('28.75')));
      expect(tudo, isNot(contains('31.25')));
      expect(tudo.toLowerCase(), isNot(contains('pix')));
      expect(tudo, isNot(contains('ana@exemplo.com')));
    });

    test('anota em quilos ou em alqueires, e uma turma grande cabe', () async {
      await anotado([linha(c.ana, quilos: 118.5), linha('Zeca', quilos: 95)]);
      await anotado([linha(c.ana, alqueires: 3.5)]);

      final meus = await pedir('/api/lancamentos/meus', sessao: funcionario);
      expect(
        {
          for (final l in (meus.json! as List).cast<_Json>())
            (l['totalKg'], l['totalProducao'], l['unidadeProducao']),
        },
        {(213.5, null, unidadeColheita), (null, 3.5, unidadeColheita)},
      );

      final turma = [
        for (var i = 0; i < maximoPessoasLancamento; i++)
          linha('Pessoa $i', quilos: 100),
      ];
      expect(await anotar(turma), respondeu(200));
      expect(
        await anotar([...turma, linha('Mais uma', quilos: 100)]),
        respondeu(400, 'lista de pessoas inválida'),
      );
    });

    test('número absurdo é recusado com uma frase, e não com erro', () async {
      final recusou = respondeu(400, 'número grande demais (máximo 1.000.000)');
      for (final absurdo in [1000001, 1e300, 1e308]) {
        expect(await anotar([linha(c.ana, quilos: absurdo)]), recusou);
        expect(await anotar([linha(c.ana, alqueires: absurdo)]), recusou);
      }
      expect(
        await anotar([linha(c.ana, quilos: -1e308)]),
        respondeu(400, 'deve ser maior que zero'),
      );
      expect(
        await anotar([linha(c.ana, quilos: 0.001)]),
        respondeu(400, 'número pequeno demais: o menor é 0,01'),
      );

      final id = await anotado([linha(c.ana, quilos: 118.5)]);
      expect(
        await aprovar(id, pessoas: [linha(c.ana, quilos: 1e308)]),
        recusou,
      );
      expect(await pendente(id), isTrue);
    });

    test('não mistura medidas, talhões nem serviços', () async {
      final desbrota = await repos.operacoes.salvar(
        Operacao(
          descricao: 'Desbrota',
          categoria: 'Tratos culturais',
          usaInsumo: false,
          equipamento: UsoEquipamento.nao,
          unidadeProducao: 'plantas',
        ),
      );
      expect(
        await anotar([linha(c.ana, quilos: 100), linha(c.bento, alqueires: 3)]),
        respondeu(400, 'todo mundo em alqueires ou todo mundo em quilos'),
      );
      expect(
        await anotar(
          [linha(c.ana, quilos: 100)],
          talhoes: [c.baixada.id!, c.morro.id!],
        ),
        respondeu(400, 'talhão'),
      );
      expect(
        await anotar([linha(c.ana, quilos: 100)], operacaoId: desbrota.id),
        respondeu(400, 'não é anotado em quilos da balança'),
      );
    });
  });

  group('aprovar', () {
    test(
      'os quilos viram alqueires com o peso do talhão naquele dia',
      () async {
        await c.medida(c.baixada, peso: 30, valor: 30);
        await c.medida(c.baixada, peso: 32, valor: 33, desde: c.dia(7, 19));
        final id = await anotado([
          linha(c.ana, quilos: 120),
          linha(c.bento, quilos: 90),
          linha(c.cida),
        ]);

        final fila = await pedir(
          '/api/admin/lancamentos',
          sessao: administrador,
        );
        final cartao = (fila.json! as List).cast<_Json>().single;
        expect((cartao['sugestao']! as _Json)['alqueire'], {
          'pesoKg': 30.0,
          'valor': 30.0,
        });

        expect(await aprovar(id), respondeu(200));

        final dia = (await c.colheita.conta(c.ana.id!)).dias.single;
        expect(dia.data, c.dia(7, 18));
        expect(dia.valor, 120);
        expect(dia.linhas.single.producao.pesoKg, 120);
        expect(await alqueiresDe(c.ana), [4]);
        expect(await alqueiresDe(c.bento), [3]);
        // Quem veio em branco trabalhou, mas não tem o que receber.
        expect(await alqueiresDe(c.cida), isEmpty);
      },
    );

    test('o administrador corrige o dia, o talhão e as quantidades', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      await c.medida(c.morro, peso: 40, valor: 35);
      final id = await anotado([
        linha(c.ana, quilos: 120),
        linha(c.bento, quilos: 1000),
      ]);

      // Trocar o talhão ou o dia mostra o alqueire de lá.
      final outro = await pedir(
        '/api/admin/lancamentos/$id/conferir',
        sessao: administrador,
        corpo: {
          'correcao': {
            'talhaoIds': [c.morro.id],
            'data': '2026-07-17',
          },
        },
      );
      expect((outro.json! as _Json)['alqueire'], {
        'pesoKg': 40.0,
        'valor': 35.0,
      });

      expect(
        await aprovar(
          id,
          correcao: {
            'talhaoIds': [c.morro.id],
            'data': '2026-07-17',
          },
          pessoas: [linha(c.ana, quilos: 120), linha(c.bento, quilos: 100)],
        ),
        respondeu(200),
      );

      final servico = (await repos.servicos.listar()).single;
      expect(servico.data, c.dia(7, 17));
      expect(servico.talhaoIds, [c.morro.id]);
      expect(await alqueiresDe(c.ana), [3]);
      expect(await alqueiresDe(c.bento), [2.5]);
      expect((await c.colheita.conta(c.bento.id!)).dias.single.valor, 87.5);
    });

    test('sem peso nem valor aprova, e a conta se completa depois', () async {
      final id = await anotado([linha(c.ana, quilos: 120)]);
      expect(await aprovar(id), respondeu(200));
      expect(await alqueiresDe(c.ana), [null]);

      await c.medida(c.baixada, peso: 30, valor: 30);

      expect(await alqueiresDe(c.ana), [4]);
      expect((await c.colheita.conta(c.ana.id!)).dias.single.valor, 120);
    });

    test('engano de vírgula, dia repetido e gente repetida', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      final dora = await repos.pessoas.salvar(
        PessoaEquipe(nome: 'Dora', vinculo: VinculoPessoa.temporario),
      );
      final id = await anotado([
        linha(c.ana, quilos: 1185),
        linha(c.bento, quilos: 110),
        linha(c.cida, quilos: 120),
        linha(dora, quilos: 130),
      ]);

      final r = await aprovar(id);
      expect(
        r,
        respondeu(
          409,
          'Colheita: Ana com 1.185 kg, mais do que o triplo do resto da turma '
          '(perto de 125 kg cada um)',
        ),
      );
      expect((r.json! as _Json)['confirmar'], isTrue);
      expect(await pendente(id), isTrue);
      expect(await aprovar(id, confirmado: true), respondeu(200));

      final denovo = await anotado([linha(c.bento, quilos: 50)]);
      expect(
        await aprovar(denovo),
        respondeu(409, 'Bento já tem colheita no talhão Baixada em 18/07/2026'),
      );
      expect(
        await aprovar(
          denovo,
          pessoas: [linha(c.bento, quilos: 50), linha('bento', quilos: 20)],
        ),
        respondeu(400, 'Bento aparece duas vezes'),
      );
      expect(await pendente(denovo), isTrue);
    });

    test('dia que ainda não chegou e administrador que não é', () async {
      final id = await anotado([linha(c.ana, quilos: 120)]);
      expect(
        await aprovar(id, correcao: {'data': '2026-07-21'}),
        respondeu(400, 'Dia: ainda não chegou'),
      );
      final r = await pedir(
        '/api/admin/lancamentos/$id/aprovar',
        sessao: funcionario,
        corpo: {'correcao': <String, Object?>{}},
      );
      expect(r.status, 403);
      expect(await pendente(id), isTrue);
    });
  });

  group('quem não está na equipe', () {
    test('pessoa nova entra como temporário, no dia em que colheu', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      final id = await anotado([
        linha(c.ana, quilos: 120),
        linha('Zeca do Morro', quilos: 90),
      ]);

      expect(
        await aprovar(id),
        respondeu(400, 'veio "Zeca do Morro", fora da equipe'),
      );
      expect(
        await aprovar(
          id,
          pessoas: [
            linha(c.ana, quilos: 120),
            linha('Zeca do Morro', quilos: 90),
          ],
        ),
        respondeu(200),
      );

      final zeca = (await naEquipe('Zeca do Morro'))!;
      expect(zeca.vinculo, VinculoPessoa.temporario);
      expect(zeca.dataEntrada, c.dia(7, 18));
      expect(zeca.ativo, isTrue);
      expect(await alqueiresDe(zeca), [3]);
      expect(
        [for (final a in repos.auditoria.listar()) a.resumo],
        contains(
          'Chegou: Zeca do Morro (temporário), da colheita do celular, '
          'lançamento #$id, por Secretária',
        ),
      );
    });

    test('ninguém é cadastrado se o lançamento não passa', () async {
      await c.medida(c.baixada, peso: 30, valor: 30);
      final id = await anotado([linha('Zeca', quilos: 5000)]);
      final pessoas = [linha('Zeca', quilos: 5000)];

      expect(await aprovar(id, pessoas: pessoas), respondeu(409, 'Zeca'));
      expect(await naEquipe('Zeca'), isNull);

      expect(
        await aprovar(id, pessoas: pessoas, confirmado: true),
        respondeu(200),
      );
      expect(await naEquipe('Zeca'), isNotNull);
    });

    test('o mesmo nome é a mesma pessoa, com ou sem acento', () async {
      final id = await anotado([linha('CIDA', quilos: 90)]);
      final antes = (await repos.pessoas.listar()).length;

      expect(
        await aprovar(id, pessoas: [linha('CIDA', quilos: 90)]),
        respondeu(200),
      );

      expect((await repos.pessoas.listar()).length, antes);
      expect(
        (await repos.servicos.listar()).single.pessoas.single.pessoaId,
        c.cida.id,
      );
    });

    test(
      'quem já tinha ido embora volta; quem saiu depois só recebe',
      () async {
        c.bento.sair(c.dia(7, 1));
        await repos.pessoas.salvar(c.bento);
        c.cida.sair(c.dia(7, 19));
        await repos.pessoas.salvar(c.cida);
        final pessoas = [linha('Bento', quilos: 90), linha('Cida', quilos: 80)];
        final id = await anotado(pessoas);

        expect(await aprovar(id, pessoas: pessoas), respondeu(200));

        final bento = (await naEquipe('Bento'))!;
        expect(bento.ativo, isTrue);
        expect(bento.dataEntrada, c.dia(7, 18));
        expect(bento.dataSaida, isNull);
        final cida = (await naEquipe('Cida'))!;
        expect(cida.ativo, isFalse);
        expect(cida.dataSaida, c.dia(7, 19));
      },
    );

    test('em outro serviço continua pedindo o cadastro antes', () async {
      final desbrota = await repos.operacoes.salvar(
        Operacao(
          descricao: 'Desbrota',
          categoria: 'Tratos culturais',
          usaInsumo: false,
          equipamento: UsoEquipamento.nao,
          unidadeProducao: 'plantas',
        ),
      );
      final r = await anotar([
        linha('Zeca', alqueires: 300),
      ], operacaoId: desbrota.id);
      final id = (r.json! as _Json)['id']! as int;

      expect(
        await aprovar(id, pessoas: [linha('Zeca', alqueires: 300)]),
        respondeu(400, 'cadastre "Zeca" na equipe antes de aprovar'),
      );
      expect(await naEquipe('Zeca'), isNull);
    });
  });
}
