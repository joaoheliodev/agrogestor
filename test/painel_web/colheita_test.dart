import 'dart:convert';

import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show hojeEmBrasilia;
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show dataIso;
import 'package:caderno_fazenda/painel_web/pecas_painel.dart' show esc;
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart'
    show linkDaColheita;
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../colheita/cenario_colheita.dart';
import 'painel_de_teste.dart';

/// A tela Colheita de ponta a ponta: o formulário entra pelo servidor, como o
/// navegador manda, e a página que volta é conferida.
void main() {
  late Repositorios repos;
  late DespesasRepositoryMemoria despesas;
  late PainelDeTeste painel;
  late CenarioColheita c;

  final hoje = hojeEmBrasilia();
  DateTime atras(int dias) => DateTime(hoje.year, hoje.month, hoje.day - dias);

  setUp(() async {
    repos = Repositorios.memoria();
    despesas = DespesasRepositoryMemoria();
    painel = await PainelDeTeste.ligar(repos, despesas: despesas);
    c = await CenarioColheita.criar(repos);
  });

  tearDown(() => painel.desligar());

  Future<Uri> lancar(
    Map<int, String> quanto, {
    int diasAtras = 1,
    bool emQuilos = false,
    Map<String, String> mais = const {},
  }) => painel.mandar('colheita/lancar', {
    'data': dataIso(atras(diasAtras)),
    'talhao_id': '${c.baixada.id}',
    'operacao_id': '${c.manual.id}',
    'em': emQuilos ? 'quilos' : 'alqueires',
    for (final q in quanto.entries) 'q_${q.key}': q.value,
    ...mais,
  });

  Future<void> medidas({String peso = '', String valor = ''}) async {
    final foi = await painel.mandar('colheita/medidas', {
      'desde': dataIso(atras(60)),
      'peso_${c.baixada.id}': peso,
      'valor_${c.baixada.id}': valor,
    });
    expect(foi.queryParameters['erro'], isNull);
  }

  Future<Uri> acertar(
    int pessoaId,
    List<int> diasAtras, {
    Map<String, String> mais = const {},
  }) => painel.mandar('colheita/acerto', {
    'pessoa_id': '$pessoaId',
    'dias': [for (final d in diasAtras) dataIso(atras(d))],
    'data': dataIso(hoje),
    'forma': 'Dinheiro',
    ...mais,
  });

  group('lançar', () {
    test(
      'quilos da balança: salva, fica no mesmo dia e mostra a conta',
      () async {
        await medidas(peso: '34', valor: '30');

        final foi = await lancar({
          c.ana.id!: '340',
          c.bento.id!: '170,5',
          c.cida.id!: '',
        }, emQuilos: true);

        expect(
          foi.queryParameters['ok'],
          'Colheita do talhão Baixada salva: 2 pessoas, 15,01 alqueires, '
          'R\$ 450,30.',
        );
        final tela = await painel.abrir('$foi');
        expect(tela, contains('Já lançado em ${formatarData(atras(1))}'));
        expect(tela, contains('value="quilos" checked'));
        expect(tela, contains('15,01'));
      },
    );

    test(
      'número fora do comum volta com a caixa Conferi e só salva com ela',
      () async {
        final foi = await lancar({c.ana.id!: '116'});
        expect(foi.queryParameters['erro'], contains('116 alqueires'));
        expect(await painel.abrir('$foi'), contains('Conferi, pode salvar'));
        expect(await repos.colheita.contarLancamentos(_tudo), 0);

        await lancar({c.ana.id!: '116'}, mais: {'confirmado': 'sim'});
        expect(await repos.colheita.contarLancamentos(_tudo), 1);
      },
    );

    test('o erro diz de quem é o número e o que fazer', () async {
      final letra = await lancar({c.ana.id!: 'dez'});
      expect(
        letra.queryParameters['erro'],
        'Número inválido para Ana: "dez". Escreva como 3,5.',
      );
      final vazio = await lancar({c.ana.id!: '0', c.bento.id!: ''});
      expect(
        vazio.queryParameters['erro'],
        'Colheita: preencha quanto pelo menos uma pessoa colheu.',
      );
      final negativo = await lancar({c.ana.id!: '-3'});
      expect(negativo.queryParameters['erro'], isNotNull);
      expect(await repos.colheita.contarLancamentos(_tudo), 0);
    });

    test('sem peso nem valor do alqueire também salva, e avisa', () async {
      final foi = await lancar({c.ana.id!: '340'}, emQuilos: true);
      expect(
        foi.queryParameters['ok'],
        contains('340 kg. Falta o peso do alqueire deste talhão.'),
      );
      final acerto = await painel.abrir('/?aba=colheita&ver=acerto');
      expect(acerto, contains('Falta o peso ou o valor do alqueire em Baixad'));
    });

    test('corrigir e excluir', () async {
      await lancar({c.ana.id!: '3', c.bento.id!: '4'});
      final lancado = (await repos.colheita.lancamentos(
        _tudo,
        limite: 1,
      )).single;

      final tela = await painel.abrir('/?aba=colheita&id=${lancado.servicoId}');
      expect(tela, contains('Salvar correção'));
      expect(tela, contains('name="q_${c.ana.id}"'));

      final campos = {
        'servico_id': '${lancado.servicoId}',
        'visto': RegExp('name="visto" value="([^"]+)"').firstMatch(tela)![1]!,
      };
      final foi = await lancar({c.ana.id!: '3,5'}, mais: campos);
      expect(foi.queryParameters['ok'], contains('corrigida'));

      // A mesma tela, aberta antes da correção, em outro computador.
      final velha = await lancar({c.bento.id!: '9'}, mais: campos);
      expect(
        velha.queryParameters['erro'],
        'Colheita: este lançamento mudou depois que você abriu a tela e nada '
        'foi salvo; confira os números e corrija de novo.',
      );
      expect(velha.queryParameters['id'], '${lancado.servicoId}');
      final total = await repos.colheita.total(_tudo);
      expect((total.pessoas, total.alqueires), (1, 3.5));

      final saiu = await painel.mandar('colheita/excluir', {
        'servico_id': '${lancado.servicoId}',
      });
      expect(saiu.queryParameters['ok'], contains('excluído'));
      expect((await repos.colheita.total(_tudo)).vazio, isTrue);
    });

    test('quem já recebeu aparece sem campo para mudar', () async {
      await medidas(valor: '30');
      await lancar({c.ana.id!: '3', c.bento.id!: '4'});
      await acertar(c.ana.id!, [1]);
      final id = (await repos.colheita.lancamentos(
        _tudo,
        limite: 1,
      )).single.servicoId;

      final tela = await painel.abrir('/?aba=colheita&id=$id');
      expect(tela, contains('Já recebeu por este dia'));
      expect(tela, isNot(contains('name="q_${c.ana.id}"')));
      expect(tela, isNot(contains('Excluir este lançamento')));

      await lancar(
        {c.bento.id!: '5'},
        mais: {'servico_id': '$id', 'pago_${c.ana.id}': '1'},
      );
      expect((await repos.colheita.total(_tudo)).alqueires, 8);
    });
  });

  group('peso e valor', () {
    test('grava só o que a pessoa mudou', () async {
      await medidas(peso: '30', valor: '30');
      final foi = await painel.mandar('colheita/medidas', {
        'desde': dataIso(atras(2)),
        'peso_${c.baixada.id}': '30',
        'era_peso_${c.baixada.id}': '30',
        'valor_${c.baixada.id}': '32,50',
        'era_valor_${c.baixada.id}': '30',
      });
      expect(foi.queryParameters['ok'], contains('1 talhão'));

      final anotadas = await repos.colheita.listarMedidas();
      expect(
        [for (final m in anotadas) (m.valeDesde, m.pesoKg, m.valor)],
        [(atras(2), null, 32.5), (atras(60), 30, 30)],
      );
    });

    test('mudar só o dia vale para os números que estão na tela', () async {
      await lancar({c.ana.id!: '3'}, diasAtras: 5);
      await painel.mandar('colheita/medidas', {
        'desde': dataIso(hoje),
        'valor_${c.baixada.id}': '30',
        'era_valor_${c.baixada.id}': '',
      });
      final foi = await painel.mandar('colheita/medidas', {
        'desde': dataIso(atras(10)),
        'valor_${c.baixada.id}': '30',
        'era_valor_${c.baixada.id}': '30',
      });
      expect(
        foi.queryParameters['ok'],
        contains('A conta de 1 anotação que ainda não foi paga mudou.'),
      );
      expect((await repos.colheita.total(_tudo)).valor, 90);
    });

    test('quem vem do acerto preenche a partir do dia que falta', () async {
      // O preço de antes acaba no meio do que falta pagar, e muda depois.
      Future<void> valor(int talhao, String quanto, int diasAtras) async {
        final foi = await painel.mandar('colheita/medidas', {
          'desde': dataIso(atras(diasAtras)),
          'valor_$talhao': quanto,
        });
        expect(foi.queryParameters['erro'], isNull);
      }

      await valor(c.morro.id!, '20', 60);
      await valor(c.morro.id!, '25', 1);
      await valor(c.baixada.id!, '30', 1);
      await lancar({c.ana.id!: '2'}, diasAtras: 5);
      await lancar({c.ana.id!: '2'}, diasAtras: 4);

      final acerto = await painel.abrir(
        '/?aba=colheita&ver=acerto&pessoa_id=${c.ana.id}',
      );
      final link = RegExp('href="([^"]*desde[^"]*)"').firstMatch(acerto)![1]!;
      final tela = await painel.abrir(
        link.replaceAll('&#47;', '/').replaceAll('&amp;', '&'),
      );
      expect(tela, contains('name="desde" value="${dataIso(atras(5))}"'));
      // A tabela mostra o que valia naquele dia, e não o preço de hoje.
      expect(tela, contains('name="era_valor_${c.morro.id}" value="20"'));
      expect(tela, contains('name="era_valor_${c.baixada.id}" value=""'));

      final errado = await painel.mandar('colheita/medidas', {
        'era_desde': dataIso(atras(5)),
        'desde': dataIso(atras(5)),
        'valor_${c.baixada.id}': 'trinta',
      });
      expect(errado.queryParameters['erro'], isNotNull);
      expect(errado.queryParameters['desde'], dataIso(atras(5)));

      final certo = await painel.mandar('colheita/medidas', {
        'era_desde': dataIso(atras(5)),
        'desde': dataIso(atras(5)),
        'era_valor_${c.morro.id}': '20',
        'valor_${c.morro.id}': '20',
        'valor_${c.baixada.id}': '30',
      });
      expect(certo.queryParameters['erro'], isNull);
      expect(certo.queryParameters['desde'], isNull);
      expect(
        await painel.abrir('/?aba=colheita&ver=acerto&pessoa_id=${c.ana.id}'),
        isNot(contains('Tem dia sem o peso')),
      );
      expect((await repos.colheita.total(_tudo)).valor, 120);
    });

    test('tirar uma anotação errada', () async {
      await medidas(valor: '35');
      final id = (await repos.colheita.listarMedidas()).single.id;
      expect(
        await painel.abrir('/?aba=colheita&ver=medidas'),
        contains('name="medida_id" value="$id"'),
      );
      await painel.mandar('colheita/tirar-medida', {'medida_id': '$id'});
      expect(await repos.colheita.listarMedidas(), isEmpty);
    });
  });

  group('acerto', () {
    setUp(() async {
      await medidas(peso: '34', valor: '30');
      for (final d in [4, 3, 2]) {
        await lancar({c.ana.id!: '$d', c.bento.id!: '1'}, diasAtras: d);
      }
    });

    test('paga os dias marcados e mostra o recibo para assinar', () async {
      final foi = await acertar(
        c.ana.id!,
        [4, 2],
        mais: {
          'total_visto': '18000',
          'forma': 'Cheque',
          'cheque_numero': '000123',
          'cheque_banco': 'Banco Teste',
          'cheque_bom_para': dataIso(atras(-10)),
        },
      );
      expect(foi.path, '/colheita/recibo');

      final recibo = await painel.abrir('$foi');
      expect(recibo, contains('Acerto de Ana salvo'));
      expect(recibo, contains('R\$ 180,00'));
      expect(recibo, contains('cento e oitenta reais'));
      expect(recibo, contains(formatarData(atras(4))));
      expect(recibo, isNot(contains(formatarData(atras(3)))));
      expect(
        recibo,
        contains(
          esc(
            'Cheque nº 000123, Banco Teste, bom para '
            '${formatarData(atras(-10))}',
          ),
        ),
      );

      // O dia que não foi marcado continua para receber, e o que foi pago não.
      final tela = await painel.abrir(
        '/?aba=colheita&ver=acerto&pessoa_id=${c.ana.id}',
      );
      expect(tela, contains('value="${dataIso(atras(3))}" checked'));
      expect(tela, isNot(contains('value="${dataIso(atras(4))}" checked')));
      expect(tela, contains('value="Banco Teste"'));
    });

    test('quem é fixo na fazenda também se lança e recebe', () async {
      final elias = await repos.pessoas.salvar(
        PessoaEquipe(nome: 'Elias', vinculo: VinculoPessoa.fixo),
      );
      expect(
        await painel.abrir('/?aba=colheita'),
        contains('name="q_${elias.id}"'),
      );

      await lancar({elias.id!: '8'});
      expect(
        await painel.abrir('/?aba=colheita&ver=acerto'),
        contains('pessoa_id=${elias.id}"'),
      );
      final recibo = await painel.abrir('${await acertar(elias.id!, [1])}');
      expect(recibo, contains('Acerto de Elias salvo'));
      expect(recibo, contains('R\$ 240,00'));
    });

    test('quem recebe só CLT se lança, e não entra no acerto', () async {
      final elias = await repos.pessoas.salvar(
        PessoaEquipe(nome: 'Elias Teste', soClt: true),
      );
      final foi = await lancar({
        c.bento.id!: '2',
        elias.id!: '8',
      }, diasAtras: 5);
      expect(foi.queryParameters['ok'], contains('10 alqueires, R\$ 60,00.'));

      final tela = await painel.abrir('$foi');
      expect(tela, contains('Elias Teste</strong><small>Só CLT</small>'));
      expect(tela, contains('data-so-clt'));
      expect(
        await painel.abrir('/?aba=colheita&ver=acerto'),
        isNot(contains('Elias Teste')),
      );
      final dele = await painel.abrir(
        '/?aba=colheita&ver=acerto&pessoa_id=${elias.id}',
      );
      expect(dele, isNot(contains('name="dias"')));

      final colhido = await painel.abrir(
        '/?aba=colheita&ver=colhido&de=${dataIso(atras(9))}'
        '&ate=${dataIso(hoje)}',
      );
      expect(colhido, contains('Elias Teste'));
      expect(colhido, contains('Só CLT'));
      expect(colhido, isNot(contains('Falta o valor')));

      final csv = await painel.pedir(
        '/exportar/colheita.csv?de=${dataIso(atras(9))}&ate=${dataIso(hoje)}',
      );
      expect(csv.corpo, contains('Elias Teste;8;;34;0;0;;'));
    });

    test('o segundo toque no botão não paga de novo', () async {
      await acertar(c.ana.id!, [4, 2]);
      final foi = await acertar(c.ana.id!, [4, 2]);
      expect(foi.queryParameters['erro'], isNotNull);
      expect(foi.queryParameters['pessoa_id'], '${c.ana.id}');
      expect(await repos.colheita.contarPagamentos(), 1);
    });

    test('não paga um valor diferente do que estava na tela', () async {
      final foi = await acertar(c.ana.id!, [4], mais: {'total_visto': '9000'});
      expect(foi.queryParameters['erro'], isNotNull);
      expect(await repos.colheita.contarPagamentos(), 0);
    });

    test('a mesma folha de cheque para duas pessoas pede Conferi', () async {
      Future<Uri> comCheque(
        int pessoaId, [
        Map<String, String> mais = const {},
      ]) => acertar(
        pessoaId,
        [4],
        mais: {
          'forma': 'Cheque',
          'cheque_numero': '000123',
          'cheque_banco': 'Banco Teste',
          ...mais,
        },
      );
      await comCheque(c.ana.id!);

      final repetiu = await comCheque(c.bento.id!);
      expect(
        repetiu.queryParameters['erro'],
        allOf(
          contains('Já existe cheque com o nº 000123'),
          endsWith('Se está certo, marque "Conferi" e salve de novo.'),
          isNot(contains('..')),
        ),
      );
      expect(await repos.colheita.contarPagamentos(), 1);

      final foi = await comCheque(c.bento.id!, {'confirmado': 'sim'});
      expect(foi.path, '/colheita/recibo');
    });

    test('data do cheque que não existe avisa, em vez de sumir', () async {
      final foi = await acertar(
        c.ana.id!,
        [4],
        mais: {
          'forma': 'Cheque',
          'cheque_numero': '000123',
          'cheque_banco': 'Banco Teste',
          'cheque_bom_para': '31/02/2027',
        },
      );
      expect(foi.queryParameters['erro'], contains('"bom para" do cheque'));
      expect(await repos.colheita.contarPagamentos(), 0);
    });

    test('a chave Pix fica no cadastro, e não no histórico', () async {
      final sem = await acertar(c.ana.id!, [4], mais: {'forma': 'Pix'});
      expect(sem.queryParameters['erro'], contains('Pix'));

      await acertar(
        c.ana.id!,
        [4],
        mais: {'forma': 'Pix', 'chave_pix': 'ana@example.com'},
      );
      expect(
        (await repos.pessoas.buscarPorId(c.ana.id!))!.chavePix,
        'ana@example.com',
      );
      // Na próxima vez a chave já vem preenchida.
      expect(
        await painel.abrir('/?aba=colheita&ver=acerto&pessoa_id=${c.ana.id}'),
        contains('value="ana@example.com"'),
      );
      final historico = [
        for (final h in repos.auditoria.listar()) h.resumo,
        await painel.abrir('/?aba=historico'),
      ].join();
      expect(historico, isNot(contains('ana@example.com')));
    });

    test('uma tela velha não volta a chave Pix antiga', () async {
      final ana = (await repos.pessoas.buscarPorId(c.ana.id!))!
        ..chavePix = 'nova@example.com';
      await repos.pessoas.salvar(ana);

      await acertar(
        c.ana.id!,
        [4],
        mais: {
          'forma': 'Pix',
          'era_chave_pix': 'antiga@example.com',
          'chave_pix': 'antiga@example.com',
        },
      );
      expect(
        (await repos.colheita.pagamentos(limite: 1)).single.chavePix,
        'nova@example.com',
      );
      expect(
        (await repos.pessoas.buscarPorId(c.ana.id!))!.chavePix,
        'nova@example.com',
      );
    });

    test('o adiantamento é descontado no acerto', () async {
      final adiantou = await painel.mandar('colheita/adiantar', {
        'pessoa_id': '${c.ana.id}',
        'data': dataIso(atras(3)),
        'valor': '100,00',
        'forma': 'Dinheiro',
      });
      expect(
        await painel.abrir('$adiantou'),
        contains('Recibo de adiantamento'),
      );

      final lista = await painel.abrir('/?aba=colheita&ver=acerto');
      expect(lista, contains('R\$ 100,00'));
      // 9 alqueires a R$ 30,00, menos o que já recebeu.
      expect(lista, contains('R\$ 170,00'));

      final foi = await acertar(
        c.ana.id!,
        [4, 3, 2],
        mais: {'desconto': '100,00'},
      );
      final recibo = await painel.abrir('$foi');
      expect(recibo, contains('Adiantamento descontado'));
      expect(recibo, contains('cento e setenta reais'));
      expect((await despesas.carregar()).contasDoMes.map((g) => g.valor), [
        100,
        170,
      ]);
    });

    test(
      'quem recebeu adiantado tem o mesmo valor em todas as telas',
      () async {
        await painel.mandar('colheita/adiantar', {
          'pessoa_id': '${c.ana.id}',
          'data': dataIso(atras(3)),
          'valor': '100,00',
          'forma': 'Dinheiro',
        });
        final acerto = linkDaColheita(
          'acerto',
          mais: {'pessoa_id': '${c.ana.id}'},
        );

        // Pagar o que está escrito aqui tem que dar certo sem abrir o acerto.
        final equipe = await painel.abrir('/?aba=equipe&ver=temporarios');
        expect(equipe, contains('<a href="$acerto">R\$ 170,00</a>'));
        expect(equipe, isNot(contains('R\$ 270,00')));

        // No Colhido o valor é do período, com o adiantamento escrito embaixo.
        final colhido = await painel.abrir(
          '/?aba=colheita&ver=colhido&de=${dataIso(atras(9))}',
        );
        expect(
          colhido,
          contains(
            '<a href="$acerto">R\$ 270,00</a>'
            '<small>R\$ 100,00 já adiantado</small>',
          ),
        );

        // Depois do acerto não sobra nada para pagar em lugar nenhum.
        await acertar(c.ana.id!, [4, 3, 2], mais: {'desconto': '100,00'});
        expect(
          await painel.abrir('/?aba=equipe&ver=temporarios'),
          isNot(contains(acerto)),
        );
        expect(
          await painel.abrir('/?aba=colheita&ver=colhido'),
          isNot(contains('já adiantado')),
        );
      },
    );

    test(
      'adiantamento alto demais pede para conferir no lugar certo',
      () async {
        final foi = await painel.mandar('colheita/adiantar', {
          'pessoa_id': '${c.ana.id}',
          'data': dataIso(hoje),
          'valor': '100000',
          'forma': 'Dinheiro',
        });
        final tela = await painel.abrir('$foi');
        expect('Conferi'.allMatches(tela), isNotEmpty);
        expect(tela, contains('id="sec-adiantamento" open'));
        expect(tela, isNot(contains('Conferi, pode fechar')));
      },
    );

    test('desfazer devolve os dias e o recibo fica como desfeito', () async {
      final foi = await acertar(c.ana.id!, [4, 2]);
      final id = foi.queryParameters['id']!;
      final depois = await painel.mandar('colheita/desfazer', {
        'pagamento_id': id,
      });
      expect(depois.queryParameters['ok'], contains('voltaram para o acerto'));

      expect(await painel.abrir('$depois'), contains('Desfeito'));
      expect(
        await painel.abrir('/colheita/recibo?id=$id'),
        contains('este recibo não vale'),
      );
      expect((await repos.colheita.total(_tudo)).pago, 0);
      expect((await despesas.carregar()).contasDoMes, isEmpty);
    });

    test('a planilha traz uma linha por pessoa e por dia', () async {
      final foi = await acertar(c.ana.id!, [4]);
      final r = await painel.pedir(
        '/exportar/colheita.csv?de=${dataIso(atras(9))}&ate=${dataIso(hoje)}',
      );
      final linhas = const LineSplitter().convert(r.corpo);
      expect(linhas, hasLength(7));
      expect(linhas.first, startsWith('Dia;Talhão;Pessoa;Alqueires;'));
      expect(
        linhas,
        contains(
          '${formatarData(atras(4))};Sede / Baixada;Ana;4;;34;30;120;'
          '${formatarData(hoje)};${foi.queryParameters['id']}',
        ),
      );
    });
  });

  group('acertar a turma toda', () {
    late List<PessoaEquipe> todos;

    setUp(() async {
      todos = [c.ana, c.bento, c.cida];
      await medidas(peso: '34', valor: '30');
      for (final d in [4, 3, 2]) {
        await lancar({c.ana.id!: '$d', c.bento.id!: '1'}, diasAtras: d);
      }
      await lancar({c.cida.id!: '2,5'}, diasAtras: 2);
    });

    String endereco(int de, int ate) =>
        '$_turma&de=${dataIso(atras(de))}&ate=${dataIso(atras(ate))}';

    /// O que o navegador manda quando [quem] está marcado na tela dos dias
    /// [de] a [ate] atrás.
    Future<Map<String, Object>> marcar(
      List<PessoaEquipe> quem, {
      int de = 9,
      int ate = 0,
    }) async {
      final tela = await painel.abrir(endereco(de, ate));
      return {
        'de': dataIso(atras(de)),
        'ate': dataIso(atras(ate)),
        'data': dataIso(hoje),
        'forma': 'Dinheiro',
        'pessoa_id': [for (final p in quem) '${p.id}'],
        for (final p in quem)
          'visto_${p.id}': RegExp('name="visto_${p.id}" value="([^"]+)"')
              .firstMatch(tela)![1]!,
      };
    }

    Future<Uri> fechar(
      List<PessoaEquipe> quem, [
      Map<String, String> mais = const {},
    ]) async =>
        painel.mandar('colheita/turma', {...await marcar(quem), ...mais});

    test('o botão aparece enquanto há mais de uma pessoa para pagar', () async {
      final botao =
          '<a class="cc-btn cc-btn--secundario cc-no-print" href="${linkDaColheita('turma')}">';
      Future<String> lista() => painel.abrir('/?aba=colheita&ver=acerto');
      expect(await lista(), contains(botao));

      await fechar([c.bento, c.cida]);
      expect(await lista(), isNot(contains(botao)));
    });

    test(
      'mostra quem colheu nos dias escolhidos, e o que falta pagar',
      () async {
        await painel.mandar('colheita/adiantar', {
          'pessoa_id': '${c.ana.id}',
          'data': dataIso(atras(3)),
          'valor': '100,00',
          'forma': 'Dinheiro',
        });

        // Sem escolher, vão todos os dias que ninguém pagou.
        final tudo = await painel.abrir(_turma);
        expect(tudo, contains('name="de" value="${dataIso(atras(4))}"'));
        expect(tudo, contains('name="ate" value="${dataIso(atras(2))}"'));
        for (final p in todos) {
          expect(tudo, contains('name="pessoa_id" value="${p.id}" checked'));
        }
        expect(tudo, contains('3 dias, 9 alq.'));
        expect(tudo, contains('R\$ 170,00<small>já recebeu R\$&nbsp;100,00'));

        final antes = await painel.abrir(endereco(4, 3));
        expect(antes, contains('2 dias, 7 alq.'));
        expect(antes, isNot(contains('Cida')));
        expect(
          await painel.abrir(endereco(30, 20)),
          contains('Ninguém tem colheita para receber nesses dias'),
        );
      },
    );

    test('fecha de uma vez e abre o recibo de cada pessoa', () async {
      await painel.mandar('parametros/salvar', {
        'nome_fazenda': 'Fazenda Teste',
        'tolerancia': '10',
        'limite_chuva': '3',
        'fator_compra': '0,95',
      });

      final foi = await fechar(todos);

      expect(foi.path, '/colheita/recibo');
      expect(foi.queryParameters['id']!.split(','), hasLength(3));
      final recibos = await painel.abrir('$foi');
      expect(recibos, contains('Acerto de 3 pessoas salvo'));
      expect(recibos, contains('Quanto pagar a cada pessoa'));
      expect(recibos, contains('R\$ 435,00'));
      expect('<article'.allMatches(recibos), hasLength(3));
      expect(
        'Recebi de <strong>Fazenda Teste</strong>'.allMatches(recibos),
        hasLength(3),
      );
      for (final (quanto, nome) in [
        ('duzentos e setenta reais', 'Ana'),
        ('noventa reais', 'Bento'),
        ('setenta e cinco reais', 'Cida'),
      ]) {
        expect(recibos, contains('($quanto)'));
        expect(recibos, contains('<p>$nome</p>'));
      }
      expect(
        (await despesas.carregar()).contasDoMes.map((g) => g.valor),
        unorderedEquals([270, 90, 75]),
      );
      expect(
        await painel.abrir('/?aba=colheita&ver=acerto'),
        contains('Ninguém tem colheita para receber'),
      );
    });

    test('sem o nome da fazenda, sai a linha para escrever', () async {
      final recibos = await painel.abrir('${await fechar(todos)}');
      expect(
        'nome da fazenda, para escrever à mão'.allMatches(recibos),
        hasLength(3),
      );
      expect(recibos, contains('href="/?aba=parametros"'));
    });

    test(
      'o Pix pede a chave de quem não tem, e volta nos mesmos dias',
      () async {
        final sem = await fechar(todos, {
          'forma': 'Pix',
          'chave_${c.ana.id}': 'ana@example.com',
          'chave_${c.bento.id}': 'bento@example.com',
        });
        expect(sem.queryParameters['erro'], startsWith('Chave Pix de Cida: '));
        expect('$sem', isNot(contains('example.com')));
        expect(sem.queryParameters['ver'], 'turma');
        expect(sem.queryParameters['de'], dataIso(atras(9)));
        expect(sem.queryParameters['ate'], dataIso(hoje));
        expect(await repos.colheita.contarPagamentos(), 0);
        expect((await repos.pessoas.buscarPorId(c.ana.id!))!.chavePix, isNull);

        final foi = await fechar(todos, {
          'forma': 'Pix',
          for (final p in todos) 'chave_${p.id}': 'p${p.id}@example.com',
        });
        expect(await repos.colheita.contarPagamentos(), 3);
        expect(
          await painel.abrir('$foi'),
          contains('p${c.cida.id}@example.com'),
        );
        // Na próxima vez a chave já aparece na lista, sem campo.
        await lancar({c.ana.id!: '1'});
        final depois = await painel.abrir(_turma);
        expect(depois, contains('Chave Pix: p${c.ana.id}@example.com'));
        expect(depois, isNot(contains('name="chave_${c.ana.id}"')));
        expect(
          [for (final h in repos.auditoria.listar()) h.resumo].join(),
          isNot(contains('example.com')),
        );
      },
    );

    test(
      'cada pessoa tem o seu cheque, e folha repetida pede Conferi',
      () async {
        Map<String, String> cheques(String daAna, String doBento) => {
          'forma': 'Cheque',
          'cheque_banco': 'Banco Teste',
          'cheque_${c.ana.id}': daAna,
          'cheque_${c.bento.id}': doBento,
        };
        final dois = [c.ana, c.bento];
        final repetiu = await fechar(dois, cheques('000101', '000101'));
        expect(
          repetiu.queryParameters['erro'],
          allOf(
            contains('Já existe cheque com o nº 000101'),
            endsWith('Se está certo, marque "Conferi" e salve de novo.'),
          ),
        );
        expect(
          await painel.abrir('$repetiu'),
          contains('Conferi, pode fechar'),
        );
        expect(await repos.colheita.contarPagamentos(), 0);

        final falta = await fechar(dois, cheques('000101', ''));
        expect(falta.queryParameters['erro'], startsWith('Cheque de Bento: '));

        final foi = await fechar(dois, cheques('000101', '000102'));
        final recibos = await painel.abrir('$foi');
        expect(recibos, contains('Pagamento: Cheque nº 000101, Banco Teste.'));
        expect(recibos, contains('Pagamento: Cheque nº 000102, Banco Teste.'));
      },
    );

    test('a tela que ficou velha não fecha ninguém', () async {
      final naTela = await marcar(todos);
      await lancar({c.bento.id!: '8'});

      final foi = await painel.mandar('colheita/turma', naTela);
      expect(
        foi.queryParameters['erro'],
        'Acerto: a conta de Bento mudou enquanto você conferia e nada foi '
        'salvo; confira e feche de novo.',
      );
      expect(await repos.colheita.contarPagamentos(), 0);

      // O segundo toque no botão também não paga de novo.
      final certa = await marcar(todos);
      await painel.mandar('colheita/turma', certa);
      final deNovo = await painel.mandar('colheita/turma', certa);
      expect(
        deNovo.queryParameters['erro'],
        contains('a conta de Ana, Bento e Cida mudou'),
      );
      expect(await repos.colheita.contarPagamentos(), 3);
    });

    test('sem ninguém marcado, ou sem forma de pagamento, não fecha', () async {
      final ninguem = await fechar([]);
      expect(ninguem.queryParameters['erro'], contains('pelo menos uma'));
      final semForma = await fechar(todos, {'forma': ''});
      expect(semForma.queryParameters['erro'], contains('de Ana'));
      expect(await repos.colheita.contarPagamentos(), 0);
    });

    test('quem tem dia sem valor aparece, mas não dá para marcar', () async {
      final foi = await painel.mandar('colheita/lancar', {
        'data': dataIso(atras(1)),
        'talhao_id': '${c.morro.id}',
        'operacao_id': '${c.manual.id}',
        'em': 'alqueires',
        'q_${c.cida.id}': '3',
      });
      expect(foi.queryParameters['erro'], isNull);

      final tela = await painel.abrir(_turma);
      expect(tela, contains('aria-label="Cida, falta o valor"'));
      expect(tela, isNot(contains('name="pessoa_id" value="${c.cida.id}"')));
      expect(tela, contains('Falta o peso ou o valor do alqueire em Morro'));

      await fechar([c.ana, c.bento]);
      expect(await repos.colheita.contarPagamentos(), 2);
    });

    test('nome com sinal de HTML não vira página', () async {
      final esperto = await repos.pessoas.salvar(
        c.cida..nome = '<b>Cida</b> "x"',
      );
      await painel.mandar('parametros/salvar', {
        'nome_fazenda': '<i>Fazenda</i>',
        'tolerancia': '10',
        'limite_chuva': '3',
        'fator_compra': '0,95',
      });
      for (final tela in [
        await painel.abrir(_turma),
        await painel.abrir('${await fechar([c.ana, esperto])}'),
      ]) {
        expect(tela, isNot(contains('<b>Cida')));
        expect(tela, contains('&lt;b&gt;Cida'));
        expect(tela, isNot(contains('<i>Fazenda')));
      }
    });

    test('desfazer todos devolve os dias e tira dos gastos', () async {
      final foi = await fechar(todos);
      final ids = foi.queryParameters['id']!.split(',');
      expect(
        await painel.abrir('/?aba=colheita&ver=recibos'),
        contains('Imprimir os 3 recibos desta página'),
      );

      final depois = await painel.mandar('colheita/desfazer', {
        'pagamento_id': ids,
      });
      expect(
        depois.queryParameters['ok'],
        '3 recibos desfeitos. Os dias voltaram para o acerto.',
      );
      final lista = await painel.abrir('$depois');
      expect(lista, isNot(contains('recibos desta página')));
      expect('Desfeito'.allMatches(lista).length, greaterThanOrEqualTo(3));
      expect((await despesas.carregar()).contasDoMes, isEmpty);
      expect(
        'este recibo não vale'.allMatches(await painel.abrir('$foi')),
        hasLength(3),
      );
    });
  });

  test('tudo abre vazio, e diz por onde começar', () async {
    for (final parte in [
      'lancar',
      'acerto',
      'turma',
      'colhido',
      'recibos',
      'medidas',
    ]) {
      final tela = await painel.abrir('/?aba=colheita&ver=$parte');
      expect(tela, contains('aria-current="page"'), reason: parte);
    }
    expect(
      await painel.abrir('/?aba=colheita&ver=acerto'),
      contains('Ninguém tem colheita para receber'),
    );
  });

  test('número enorme é recusado com uma frase, em qualquer campo', () async {
    await medidas(peso: '34', valor: '30');
    await lancar({c.ana.id!: '3'});
    final enorme = '1${'0' * 307}';
    final daAna = {
      'pessoa_id': '${c.ana.id}',
      'data': dataIso(hoje),
      'forma': 'Dinheiro',
    };
    final lancou = await lancar({c.bento.id!: enorme});
    expect(
      lancou.queryParameters['erro'],
      'Colheita: o número de Bento é grande demais; confira a vírgula.',
    );
    for (final (acao, campos) in [
      ('medidas', {'desde': dataIso(hoje), 'peso_${c.baixada.id}': enorme}),
      ('medidas', {'desde': dataIso(hoje), 'valor_${c.baixada.id}': enorme}),
      ('adiantar', {...daAna, 'valor': enorme}),
      ('acerto', {...daAna, 'dias': dataIso(atras(1)), 'desconto': enorme}),
    ]) {
      final foi = await painel.mandar('colheita/$acao', campos);
      expect(
        foi.queryParameters['erro'],
        contains('grande demais'),
        reason: acao,
      );
    }
    expect(await repos.colheita.contarLancamentos(_tudo), 1);
    expect(await repos.colheita.contarPagamentos(), 0);
  });

  test('texto enorme colado num campo não volta inteiro no endereço', () async {
    final colado = 'lista da turma ' * 5000;
    for (final foi in [
      await lancar({c.ana.id!: colado}),
      await painel.mandar('colheita/medidas', {
        'desde': dataIso(hoje),
        'valor_${c.baixada.id}': colado,
      }),
    ]) {
      expect(
        foi.queryParameters['erro'],
        allOf(
          contains('"lista da turma lista da turma lista da t..."'),
          endsWith('Escreva como 3,5.'),
        ),
      );
    }
    for (final (acao, campo) in [
      ('lancar', 'data'),
      ('acerto', 'pessoa_id'),
      ('turma', 'de'),
      ('medidas', 'era_desde'),
      ('balanca-guardar', 'previa'),
      ('balanca-corrigir', 'arquivo'),
      ('balanca-desfazer', 'arquivo'),
    ]) {
      final foi = await painel.mandar('colheita/$acao', {campo: colado});
      expect('$foi'.length, lessThan(3000), reason: acao);
      expect((await painel.pedir('$foi')).status, 200, reason: acao);
    }
  });

  test('nome com sinal de HTML não vira página', () async {
    await medidas(valor: '30');
    final esperto = await repos.pessoas.salvar(
      c.cida..nome = '<b>Cida</b> "x"',
    );
    await lancar({esperto.id!: '3'});
    for (final tela in [
      '/?aba=colheita',
      '/?aba=colheita&ver=acerto',
      '/?aba=colheita&ver=acerto&pessoa_id=${esperto.id}',
      '/?aba=colheita&ver=colhido&de=${dataIso(atras(9))}',
      '${await acertar(esperto.id!, [1])}',
      '/?aba=colheita&ver=recibos',
    ]) {
      final corpo = await painel.abrir(tela);
      expect(corpo, isNot(contains('<b>Cida')), reason: tela);
      expect(corpo, contains('&lt;b&gt;Cida'), reason: tela);
    }
  });

  test('recibo que não existe', () async {
    for (final id in ['', '?id=99', '?id=99,abc,-1', '?id=,']) {
      expect((await painel.pedir('/colheita/recibo$id')).status, 404);
    }
  });
}

const _tudo = FiltroColheita();
const _turma = '/?aba=colheita&ver=turma';
