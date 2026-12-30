import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show hojeEmBrasilia;
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show dataIso;
import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart' show esc;
import 'package:caderno_fazenda/painel_web/telas/colheita/arquivo_da_balanca.dart'
    show pesagensPorPagina;
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart'
    show linkDaColheita, linkDoPesoEValor;
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../balanca/cenario_balanca.dart';
import 'painel_de_teste.dart';

const _tudo = FiltroColheita();

/// As pessoas e os talhões do arquivo de exemplo, na ordem em que aparecem
/// nele: é o número de cada um nos campos da tela.
const _pessoas = [
  'Fulano', 'Beltrano', 'Ciclana', 'José Teste', //
  'Maria Exemplo', 'Sicrano', 'Conceição',
];
const _talhoes = [
  'Usuario 3', 'Usuario 4', 'Usuario 5', 'Usuario 12', 'Usuario 20', //
];

/// A parte Balança da tela Colheita de ponta a ponta: o arquivo e as respostas
/// entram pelo servidor, como o navegador manda.
void main() {
  late Repositorios repos;
  late PainelDeTeste painel;
  late CenarioBalanca c;

  final hoje = hojeEmBrasilia();
  DateTime atras(int dias) => DateTime(hoje.year, hoje.month, hoje.day - dias);

  setUp(() async {
    repos = Repositorios.memoria();
    painel = await PainelDeTeste.ligar(
      repos,
      despesas: DespesasRepositoryMemoria(),
    );
    c = await CenarioBalanca.criar(repos);
  });

  tearDown(() => painel.desligar());

  /// Um arquivo de exemplo, como se fosse desta semana.
  String exemplo([String nome = 'exemplo_balanca.csv']) => latin1
      .decode(File('test/balanca/$nome').readAsBytesSync())
      .replaceAll('10/08/2026', formatarData(atras(3)))
      .replaceAll('11/08/2026', formatarData(atras(2)))
      .replaceAll('12/08/2026', formatarData(atras(1)));

  /// Manda um arquivo. Devolve o endereço da tela de conferir.
  Future<Uri> trazer(Object conteudo, {String nome = 'balanca.csv'}) =>
      painel.mandar(
        'colheita/balanca-previa',
        const {},
        arquivos: [
          ArquivoEnviado('arquivo', nome, switch (conteudo) {
            final String texto => latin1.encode(texto),
            _ => conteudo as Uint8List,
          }),
        ],
      );

  String visto(String tela, [String campo = 'visto']) =>
      RegExp('name="$campo" value="([^"]+)"').firstMatch(tela)![1]!;

  /// O que está escolhido na lista [campo] da tela.
  String? escolhido(String tela, String campo) {
    final lista = RegExp(
      'name="$campo".*?</select>',
      dotAll: true,
    ).firstMatch(tela)![0]!;
    return RegExp('value="([^"]*)" selected').firstMatch(lista)?[1];
  }

  /// Todas as respostas para o arquivo de exemplo, menos as de [mais], que
  /// entram no lugar.
  Future<Map<String, Object>> respostas(
    Uri tela, {
    Map<String, Object> mais = const {},
  }) async => {
    'previa': tela.queryParameters['previa']!,
    'visto': visto(await painel.abrir('$tela')),
    'operacao_id': '${c.manual.id}',
    for (final (n, nome) in _pessoas.indexed)
      'pessoa_$n': '${c.pessoas[nome]!.id}',
    for (final (n, usuario) in _talhoes.indexed)
      'talhao_$n': '${c.talhoes[usuario]!.id}',
    ...mais,
  };

  /// Traz e guarda um arquivo com tudo respondido.
  Future<Uri> guardar({
    String? arquivo,
    Map<String, Object> mais = const {},
  }) async {
    final tela = await trazer(arquivo ?? exemplo());
    return painel.mandar(
      'colheita/balanca-guardar',
      await respostas(tela, mais: mais),
    );
  }

  Future<int> lancamentos() => repos.colheita.contarLancamentos(_tudo);

  /// O valor da caixa de cada pesagem na tela, na ordem em que aparecem.
  List<String> caixas(String tela) => [
    for (final m in RegExp('name="pesagem" value="([^"]+)"').allMatches(tela))
      m[1]!,
  ];

  group('trazer e guardar', () {
    test('mostra o que tem no arquivo e só grava depois do Guardar', () async {
      final conferir = await trazer(exemplo());
      expect(conferir.queryParameters['ver'], 'balanca');

      final tela = await painel.abrir('$conferir');
      expect(tela, contains('Nada foi guardado ainda.'));
      expect(tela, contains('<dt>Pesagens</dt><dd>16</dd>'));
      expect(tela, contains('<dt>Alqueires</dt><dd>131,7</dd>'));
      expect(tela, contains('>26 a 32&nbsp;kg</td>'));
      expect(tela, contains('BOA VISTA JABUT'));
      expect(await lancamentos(), 0);
      expect(await repos.balanca.contarImportacoes(), 0);

      final foi = await painel.mandar(
        'colheita/balanca-guardar',
        await respostas(conferir),
      );

      expect(
        foi.queryParameters['ok'],
        'Balança de ${formatarData(atras(3))} a ${formatarData(atras(2))} '
        'guardada: 16 pesagens, 3.968 kg, 131,7 alqueires.',
      );
      expect(await lancamentos(), 6);
      final guardado = await painel.abrir('$foi');
      expect(guardado, contains('7 pessoas'));
      expect(caixas(guardado), hasLength(16));
      expect(
        await painel.abrir('/?aba=colheita&ver=balanca'),
        allOf(
          contains('Arquivos guardados'),
          contains('arquivo=${foi.queryParameters['arquivo']}'),
        ),
      );
    });

    test('o que já foi respondido volta quando falta alguma coisa', () async {
      final conferir = await trazer(exemplo());
      final foi = await painel.mandar(
        'colheita/balanca-guardar',
        await respostas(
          conferir,
          mais: {
            'pessoa_0': '',
            'pessoa_1': 'nova',
            'nome_1': 'Beltrano',
            'pessoa_2': 'fora',
            'talhao_3': '',
            'talhao_4': 'fora',
          },
        ),
      );

      expect(
        foi.queryParameters['erro'],
        'Falta: dizer quem são 2 pessoas; dizer qual é 1 talhão.',
      );
      expect(await lancamentos(), 0);
      final tela = await painel.abrir('$foi');
      expect(escolhido(tela, 'pessoa_0'), '');
      expect(escolhido(tela, 'pessoa_1'), 'nova');
      expect(tela, contains('name="nome_1" value="Beltrano"'));
      expect(tela, contains('Já tem alguém com esse nome na equipe.'));
      expect(escolhido(tela, 'pessoa_2'), 'fora');
      expect(escolhido(tela, 'pessoa_3'), '${c.pessoas['José Teste']!.id}');
      expect(escolhido(tela, 'talhao_3'), '');
      expect(escolhido(tela, 'talhao_4'), 'fora');
      expect(escolhido(tela, 'talhao_0'), '${c.talhoes['Usuario 3']!.id}');
    });

    test('quem não está na equipe entra com o nome escolhido', () async {
      final antes = (await repos.pessoas.listar()).length;
      final foi = await guardar(
        mais: {
          'pessoa_0': 'nova',
          'nome_0': 'Fulano de Tal',
          'pessoa_1': '',
          'nome_1': 'Beltrano da Balança',
          'cadastrar_todas': 'sim',
          'pessoa_2': 'fora',
        },
      );

      expect(foi.queryParameters['erro'], isNull);
      expect(
        foi.queryParameters['ok'],
        allOf(
          contains('2 pessoas entraram na equipe.'),
          contains('2 pesagens ficaram de fora: mande o mesmo arquivo'),
        ),
      );
      final equipe = await repos.pessoas.listar();
      expect(equipe, hasLength(antes + 2));
      final nova = equipe.firstWhere((p) => p.nome == 'Fulano de Tal');
      expect(nova.vinculo, VinculoPessoa.temporario);
      expect(nova.dataEntrada, atras(3));
      expect(equipe.map((p) => p.nome), contains('Beltrano da Balança'));
      expect(
        repos.auditoria.listar().map((e) => e.resumo),
        contains('Pessoa Fulano de Tal, da balança'),
      );
    });

    test('o mesmo arquivo de novo traz só o que falta', () async {
      await guardar(mais: {'pessoa_2': 'fora'});

      final denovo = await painel.abrir('${await trazer(exemplo())}');
      expect(denovo, contains('Outras 14 pesagens do arquivo já estavam'));
      expect(denovo, contains('<dt>Pesagens</dt><dd>2</dd>'));
      // Só pergunta de quem ainda não sabe.
      expect(denovo, contains('name="pessoa_2"'));
      expect(denovo, isNot(contains('name="pessoa_0"')));

      await guardar();
      final nada = await painel.abrir('${await trazer(exemplo())}');
      expect(nada, contains('Nada de novo neste arquivo'));
      expect(nada, isNot(contains('Guardar na colheita')));
      expect(await repos.balanca.contarImportacoes(), 2);
    });

    test('no arquivo do dia seguinte, quem é conhecido já vem certo', () async {
      await guardar();
      final conferir = await trazer(exemplo('exemplo_balanca_2.csv'));
      final tela = await painel.abrir('$conferir');

      expect(tela, contains('4 pessoas que o sistema já conhece'));
      expect(tela, contains('2 talhões que o sistema já conhece'));
      expect(tela, isNot(contains('Quem é cada um')));
      final foi = await painel.mandar('colheita/balanca-guardar', {
        'previa': conferir.queryParameters['previa']!,
        'visto': visto(tela),
        'operacao_id': '${c.manual.id}',
      });
      expect(foi.queryParameters['ok'], contains('guardada: 4 pesagens'));
    });

    test('guardar duas vezes a mesma tela grava uma vez só', () async {
      final conferir = await trazer(exemplo());
      final form = await respostas(conferir);
      final [uma, outra] = await Future.wait([
        painel.mandar('colheita/balanca-guardar', form),
        painel.mandar('colheita/balanca-guardar', form),
      ]);

      expect(uma.queryParameters['ok'], contains('16 pesagens'));
      expect(outra.queryParameters['ok'], isNull);
      expect(
        await painel.abrir('$outra'),
        contains('Escolha o arquivo de nov'),
      );
      expect(await lancamentos(), 6);
    });

    test('linha que não deu para ler: diz qual, e só guarda com o sim', () async {
      final arquivo =
          '${exemplo()}'
          '${formatarData(atras(2))};25:31:59;2;Beltrano;613;610,5;2.5;kg;117;'
          'Usuario 20;SEDE LARANJEIRA;33\r\n';
      final sem = await guardar(arquivo: arquivo);
      expect(
        sem.queryParameters['erro'],
        'Falta: marcar que é para guardar sem as linhas que não deram para '
        'ler.',
      );
      final tela = await painel.abrir('$sem');
      expect(tela, contains('1 linha não deu para ler'));
      expect(tela, contains('Linha 17. Hora: essa hora não existe.'));

      final foi = await guardar(
        arquivo: arquivo,
        mais: {'sem_recusadas': 'sim'},
      );
      expect(foi.queryParameters['ok'], contains('16 pesagens'));
    });

    test('número fora do comum: mostra e pede para conferir', () async {
      final arquivo = exemplo().replaceAll(';33\r\n', ';9\r\n');
      final conferir = await trazer(arquivo);
      final sem = await painel.mandar(
        'colheita/balanca-guardar',
        await respostas(conferir),
      );
      expect(sem.queryParameters['erro'], contains('marque "Conferi"'));
      expect(await lancamentos(), 0);

      final tela = await painel.abrir('$sem');
      expect(tela, contains('Alqueire de 9 kg é fora do comum.'));
      expect(tela, contains('Beltrano com 67,83 alqueires'));
      final foi = await painel.mandar(
        'colheita/balanca-guardar',
        await respostas(conferir, mais: {'conferi': visto(tela, 'conferi')}),
      );
      expect(foi.queryParameters['ok'], contains('16 pesagens'));
    });

    test('sem o serviço não guarda, e quem tem um só nem escolhe', () async {
      final conferir = await trazer(exemplo());
      final foi = await painel.mandar(
        'colheita/balanca-guardar',
        await respostas(conferir, mais: {'operacao_id': ''}),
      );
      expect(foi.queryParameters['erro'], 'Serviço: escolha qual foi.');
      expect(
        await painel.abrir('$conferir'),
        contains(
          '<input type="hidden" name="operacao_id" value="${c.manual.id}">',
        ),
      );
    });

    test('nenhum nome vai no endereço, que fica anotado no servidor', () async {
      final idas = [
        await guardar(mais: {'pessoa_0': 'nova', 'nome_0': 'Beltrano'}),
        await guardar(mais: {'pessoa_0': '', 'talhao_0': ''}),
        await guardar(mais: {'pessoa_0': 'nova', 'nome_0': 'Fulano de Tal'}),
      ];
      final id = idas.last.queryParameters['arquivo']!;
      final tela = await painel.abrir('${idas.last}');
      idas
        ..add(
          await painel.mandar('colheita/balanca-corrigir', {
            'arquivo': id,
            'pesagem': caixas(tela).first,
            'pessoa_certa': '${c.pessoas['Sicrano']!.id}',
            'motivo': 'O Fulano usou o cartão do Sicrano',
          }),
        )
        ..add(
          await painel.mandar('colheita/balanca-desfazer', {
            'arquivo': id,
            'visto': 'outro',
          }),
        );
      for (final ida in idas) {
        final recado =
            '${ida.queryParameters['ok']} ${ida.queryParameters['erro']}';
        for (final nome in _pessoas) {
          expect(recado, isNot(contains(nome)), reason: recado);
        }
      }
    });
  });

  group('o que já estava anotado', () {
    Future<void> anotar(String nome, Talhao talhao, int dias) async {
      final foi = await painel.mandar('colheita/lancar', {
        'data': dataIso(atras(dias)),
        'talhao_id': '${talhao.id}',
        'operacao_id': '${c.manual.id}',
        'em': 'alqueires',
        'q_${c.pessoas[nome]!.id}': '10',
      });
      expect(foi.queryParameters['erro'], isNull);
    }

    String campo(String nome, Talhao talhao, int dias) =>
        'mesma_${c.pessoas[nome]!.id}_${talhao.id}_${dataIso(atras(dias))}';

    test('uma resposta vale para todas, e a de um vence', () async {
      final jabuticaba = c.talhoes['Usuario 3']!;
      final morro = c.talhoes['Usuario 12']!;
      await anotar('Fulano', jabuticaba, 3);
      await anotar('Conceição', morro, 2);
      await anotar('Sicrano', morro, 2);

      final conferir = await trazer(exemplo());
      final sem = await painel.mandar(
        'colheita/balanca-guardar',
        await respostas(conferir),
      );
      expect(
        sem.queryParameters['erro'],
        'Falta: responder sobre 2 colheitas que já estavam anotadas.',
      );
      final tela = await painel.abrir('$sem');
      expect(tela, contains('Em 2 casos, a pessoa já tem colheita anotada'));
      expect(tela, contains(campo('Fulano', jabuticaba, 3)));
      expect(tela, contains('Anotado: 10 alqueires. Na balança: 10,32 alq'));

      final foi = await painel.mandar(
        'colheita/balanca-guardar',
        await respostas(
          conferir,
          mais: {'mesma_todas': 'sim', campo('Conceição', morro, 2): 'nao'},
        ),
      );
      expect(
        foi.queryParameters['ok'],
        contains('3 pesagens não somaram, porque a colheita já estava anotada'),
      );
      final porPessoa = await repos.colheita.porPessoa(
        FiltroColheita(de: atras(3), ate: atras(1)),
      );
      expect(porPessoa[c.pessoas['Fulano']!.id]!.alqueires, 21.5);
      expect(porPessoa[c.pessoas['Conceição']!.id]!.alqueires, 28.97);
      expect(await painel.abrir('$foi'), contains('Fora da colheita'));
    });

    test(
      'a resposta para todas não vale para quem ainda não apareceu',
      () async {
        final jabuticaba = c.talhoes['Usuario 3']!;
        await anotar('Fulano', jabuticaba, 3);
        final conferir = await trazer(exemplo());
        // A tela ainda não sabe quem é o Fulano, então não perguntou.
        final foi = await painel.mandar(
          'colheita/balanca-guardar',
          await respostas(conferir, mais: {'mesma_todas': 'nao'}),
        );
        expect(
          foi.queryParameters['erro'],
          contains('responder sobre 1 colheita que já estava anotada'),
        );
        expect(await lancamentos(), 1);
      },
    );
  });

  group('arquivo que não serve', () {
    test('explica o que mandar e fica na mesma tela', () async {
      final casos = <(Object, String, String)>[
        ('', 'balanca.csv', 'Não achei nenhuma pesagem'),
        (exemplo(), 'balanca.txt', 'não é CSV'),
        (
          Uint8List.fromList([80, 75, 3, 4, 0, 0, 1, 2]),
          'balanca.csv',
          'parece binário',
        ),
        ('nome;valor\r\nAna;10\r\n', 'gastos.csv', 'Não achei nenhuma pesagem'),
        (
          exemplo().replaceAll(';', ','),
          'balanca.csv',
          'Não achei nenhuma pesagem',
        ),
        ('x' * (2 * 1024 * 1024 + 1), 'balanca.csv', 'o máximo são 2 MB'),
      ];
      for (final (conteudo, nome, recado) in casos) {
        final foi = await trazer(conteudo, nome: nome);
        expect(foi.queryParameters['erro'], contains(recado), reason: nome);
        expect(foi.queryParameters['previa'], isNull);
        expect(
          await painel.abrir('$foi'),
          contains('Trazer o arquivo da balança'),
        );
      }
    });

    test('sem escolher nenhum', () async {
      // O navegador manda o campo, com o nome do arquivo vazio.
      final foi = await trazer('', nome: '');
      expect(foi.queryParameters['erro'], contains('Escolha pelo menos um'));
    });

    test('o que tem no arquivo nunca vira HTML', () async {
      final arquivo = exemplo()
          .replaceAll('Beltrano', '<img src=x onerror=alert(1)>')
          .replaceAll('MORRO 12', '"><script>x()</script>');
      final conferir = await trazer(arquivo);
      final tela = await painel.abrir('$conferir');
      expect(tela, contains('&lt;img src=x onerror=alert(1)&gt;'));
      expect(tela, isNot(contains('<img src=x')));
      expect(tela, isNot(contains('<script>x()')));

      final foi = await painel.mandar(
        'colheita/balanca-guardar',
        await respostas(conferir),
      );
      final guardado = await painel.abrir('$foi');
      expect(guardado, contains('&lt;img src=x onerror=alert(1)&gt;'));
      expect(guardado, isNot(contains('<img src=x')));
    });

    test('a tela aberta por muito tempo pede o arquivo de novo', () async {
      expect(
        await painel.abrir('/?aba=colheita&ver=balanca&previa=nao-existe'),
        contains('Escolha o arquivo de novo'),
      );
      final foi = await painel.mandar('colheita/balanca-guardar', {
        'previa': 'nao-existe',
        'visto': 'x',
      });
      expect(foi.queryParameters['erro'], isNull);
      expect(await painel.abrir('$foi'), contains('Escolha o arquivo de novo'));
    });
  });

  group('arquivo guardado', () {
    test('corrige as pesagens marcadas e continua no mesmo filtro', () async {
      final id = (await guardar()).queryParameters['arquivo']!;
      final morro = c.talhoes['Usuario 12']!;
      final tela = await painel.abrir(
        '/?aba=colheita&ver=balanca&arquivo=$id'
        '&dia=${dataIso(atras(2))}&talhao_id=${morro.id}',
      );
      expect(caixas(tela), hasLength(4));

      final foi = await painel.mandar('colheita/balanca-corrigir', {
        'arquivo': id,
        'dia': dataIso(atras(2)),
        'pesagem': caixas(tela).take(2),
        'pessoa_certa': '${c.pessoas['Sicrano']!.id}',
        'talhao_certo': '',
        'conta': '',
        'motivo': 'Trocaram o cartão',
      });

      expect(foi.queryParameters['ok'], '2 pesagens corrigidas.');
      expect(foi.queryParameters['arquivo'], id);
      expect(foi.queryParameters['dia'], dataIso(atras(2)));
      final porPessoa = await repos.colheita.porPessoa(_tudo);
      expect(porPessoa[c.pessoas['Sicrano']!.id]!.alqueires, 30.96);
      expect(
        await painel.abrir('$foi'),
        contains('Trocaram o cartão. Por painel do escritório.'),
      );
    });

    test('troca o peso do alqueire e mostra o que era', () async {
      final id = (await guardar()).queryParameters['arquivo']!;
      final jabuticaba = c.talhoes['Usuario 3']!;
      String pagina([String mais = '']) =>
          '/?aba=colheita&ver=balanca&arquivo=$id$mais';
      expect(await painel.abrir(pagina()), contains('>26 a 32&nbsp;kg</td>'));

      Future<Uri> mudar(String peso, {bool conferi = false}) async =>
          painel.mandar('colheita/balanca-corrigir', {
            'arquivo': id,
            'pesagem': caixas(
              await painel.abrir(pagina('&talhao_id=${jabuticaba.id}')),
            ),
            'peso_certo': peso,
            'motivo': 'O dia foi de um peso só',
            if (conferi) 'confirmado': 'sim',
          });

      // 32 já era o peso de seis das oito.
      expect(
        (await mudar('32')).queryParameters['ok'],
        '2 pesagens corrigidas.',
      );
      final tela = await painel.abrir(pagina());
      expect(tela, contains('>32&nbsp;kg</td>'));
      expect(tela, contains('na&nbsp;balança, 26&nbsp;kg'));
      expect(
        (await repos.colheita.porTalhao(_tudo))[jabuticaba.id]!.alqueires,
        44.75,
      );

      expect(
        (await mudar('trinta')).queryParameters['erro'],
        'Número inválido no peso do alqueire: "trinta". Escreva como 31,5.',
      );
      final duvida = await mudar('3,2');
      expect(
        duvida.queryParameters['erro'],
        startsWith('Peso do alqueire: 3,2 kg é fora do comum. Se está certo,'),
      );
      expect(await painel.abrir('$duvida'), contains('Conferi, está certo'));
      await mudar('3,2', conferi: true);
      expect(
        (await repos.colheita.porTalhao(_tudo))[jabuticaba.id]!.alqueires,
        greaterThan(400),
      );
    });

    test('tira da colheita e põe de volta', () async {
      final id = (await guardar()).queryParameters['arquivo']!;
      Future<Uri> mudar(String conta) async =>
          painel.mandar('colheita/balanca-corrigir', {
            'arquivo': id,
            'pesagem': caixas(
              await painel.abrir('/?aba=colheita&ver=balanca&arquivo=$id'),
            ).first,
            'conta': conta,
            'motivo': 'Teste da balança',
          });
      final antes = await painel.abrir(
        '/?aba=colheita&ver=balanca&arquivo=$id',
      );
      expect(antes, isNot(contains('Pôr de volta na colheita')));

      await mudar('tirar');
      expect((await repos.colheita.total(_tudo)).quilos, 3858);
      final fora = await painel.abrir('/?aba=colheita&ver=balanca&arquivo=$id');
      expect(fora, contains('Fora da colheita'));
      expect(fora, contains('Pôr de volta na colheita'));

      await mudar('voltar');
      expect((await repos.colheita.total(_tudo)).quilos, 3968);
    });

    test('correção sem dizer o que ou por quê explica o que falta', () async {
      final id = (await guardar()).queryParameters['arquivo']!;
      final tela = await painel.abrir('/?aba=colheita&ver=balanca&arquivo=$id');
      Future<String?> erro(Map<String, Object> form) async =>
          (await painel.mandar('colheita/balanca-corrigir', {
            'arquivo': id,
            ...form,
          })).queryParameters['erro'];

      expect(
        await erro({'motivo': 'x', 'pessoa_certa': '1'}),
        'Pesagens: marque pelo menos uma.',
      );
      expect(
        await erro({'pesagem': caixas(tela).first, 'pessoa_certa': '1'}),
        'Motivo: escreva por que está corrigindo.',
      );
      expect(
        await erro({'pesagem': caixas(tela).first, 'motivo': 'x'}),
        'Correção: escolha a pessoa ou o talhão certo, escreva o peso do '
        'alqueire ou diga se a pesagem conta.',
      );
      expect(
        await erro({
          'pesagem': caixas(tela).first,
          'motivo': 'x',
          'conta': 'voltar',
        }),
        'Correção: as pesagens marcadas já estão assim.',
      );
      expect(
        await erro({
          'pesagem': caixas(tela).first,
          'motivo': 'x',
          'pessoa_certa': '99999',
        }),
        'Pessoa: escolha alguém da lista.',
      );
      expect(
        await erro({'pesagem': 'abc', 'motivo': 'x', 'pessoa_certa': '1'}),
        'Pesagens: marque pelo menos uma.',
      );
    });

    test('desfaz, e o arquivo continua na lista como desfeito', () async {
      final id = (await guardar()).queryParameters['arquivo']!;
      final tela = await painel.abrir('/?aba=colheita&ver=balanca&arquivo=$id');
      final foi = await painel.mandar('colheita/balanca-desfazer', {
        'arquivo': id,
        'visto': visto(tela),
      });

      expect(
        foi.queryParameters['ok'],
        'Balança de ${formatarData(atras(3))} a ${formatarData(atras(2))} '
        'desfeita. Saiu da colheita: 16 pesagens, 3.968 kg, 131,7 alqueires.',
      );
      expect(await lancamentos(), 0);
      expect(await painel.abrir('$foi'), contains('Desfeito'));
      final desfeito = await painel.abrir(
        '/?aba=colheita&ver=balanca&arquivo=$id',
      );
      expect(desfeito, contains('por painel do escritório'));
      expect(desfeito, isNot(contains('Salvar correção')));
      expect(desfeito, isNot(contains('Desfazer arquivo')));
    });

    test('quem já recebeu não muda, e a tela diz o que fazer', () async {
      final id = (await guardar()).queryParameters['arquivo']!;
      for (final t in c.talhoes.values) {
        await c.medida(t, valor: 30, desde: atras(30));
      }
      final beltrano = c.pessoas['Beltrano']!.id!;
      final acerto = await painel.mandar('colheita/acerto', {
        'pessoa_id': '$beltrano',
        'dias': [dataIso(atras(3)), dataIso(atras(2))],
        'data': dataIso(hoje),
        'forma': 'Dinheiro',
      });
      expect(acerto.path, '/colheita/recibo', reason: '$acerto');

      final tela = await painel.abrir('/?aba=colheita&ver=balanca&arquivo=$id');
      expect('Já recebeu'.allMatches(tela), hasLength(3));
      expect(caixas(tela), hasLength(13));
      expect(tela, contains('Alguém já recebeu por este arquivo.'));
      expect(tela, isNot(contains('Desfazer arquivo')));

      final recibo = await painel.abrir('$acerto');
      expect(
        recibo,
        contains('505,5 kg na balança, média de 28,61&nbsp;kg o alqueire'),
      );
    });

    test('muitas pesagens: em páginas, e cada filtro acha as suas', () async {
      final linhas = [
        for (var n = 0; n < 250; n++)
          '${formatarData(atras(2))};08:${'${n ~/ 60}'.padLeft(2, '0')}:'
              '${'${n % 60}'.padLeft(2, '0')};${n.isEven ? 1 : 2};'
              '${n.isEven ? 'Fulano' : 'Beltrano'};10;7,5;2.5;kg;${n + 1};'
              'Usuario 12;MORRO 12;30\r\n',
      ];
      final foi = await painel.mandar(
        'colheita/balanca-guardar',
        switch (await trazer(linhas.join())) {
          final tela => {
            'previa': tela.queryParameters['previa']!,
            'visto': visto(await painel.abrir('$tela')),
            'operacao_id': '${c.manual.id}',
            'pessoa_0': '${c.pessoas['Fulano']!.id}',
            'pessoa_1': '${c.pessoas['Beltrano']!.id}',
            'talhao_0': '${c.talhoes['Usuario 12']!.id}',
          },
        },
      );
      final id = foi.queryParameters['arquivo'];
      expect(id, isNotNull, reason: '$foi');

      Future<int> naTela(String mais) async => caixas(
        await painel.abrir('/?aba=colheita&ver=balanca&arquivo=$id$mais'),
      ).length;
      expect(await naTela(''), pesagensPorPagina);
      expect(await naTela('&pagina=3'), 50);
      expect(await naTela('&pagina=99'), 50);
      expect(
        await naTela('&pessoa_id=${c.pessoas['Fulano']!.id}&pagina=2'),
        25,
      );
      final outra = await painel.abrir(
        '/?aba=colheita&ver=balanca&arquivo=$id'
        '&pessoa_id=${c.pessoas['Sicrano']!.id}',
      );
      expect(outra, contains('Nenhuma pesagem assim neste arquivo'));
    });
  });

  group('nas outras partes da colheita', () {
    test('o que veio da balança se corrige na balança', () async {
      final id = (await guardar()).queryParameters['arquivo']!;
      final daBalanca = (await repos.colheita.lancamentos(
        _tudo,
        limite: 1,
      )).single;
      final link = linkDaColheita(
        'balanca',
        mais: {
          'arquivo': id,
          'dia': dataIso(daBalanca.data),
          'talhao_id': '${daBalanca.talhaoId}',
        },
      );
      for (final parte in [
        'ver=colhido',
        'ver=lancar&dia=${dataIso(daBalanca.data)}',
      ]) {
        final tela = await painel.abrir('/?aba=colheita&$parte');
        expect(tela, contains(link), reason: parte);
        expect(tela, contains('Da balança'), reason: parte);
      }

      // Um endereço guardado do lançamento abre o arquivo dele.
      final aberto = await painel.abrir(
        '/?aba=colheita&ver=lancar&id=${daBalanca.servicoId}',
      );
      expect(aberto, contains('Salvar correção'));
      expect(aberto, isNot(contains('id="form-colheita"')));

      final excluir = await painel.mandar('colheita/excluir', {
        'servico_id': '${daBalanca.servicoId}',
      });
      expect(excluir.queryParameters['erro'], contains('veio da balança'));
      expect(await lancamentos(), 6);
    });

    test('Lançar abre na medida do último anotado à mão', () async {
      await painel.mandar('colheita/lancar', {
        'data': dataIso(atras(5)),
        'talhao_id': '${c.talhoes['Usuario 12']!.id}',
        'operacao_id': '${c.manual.id}',
        'em': 'alqueires',
        'q_${c.pessoas['Fulano']!.id}': '3',
      });
      await guardar();
      expect(
        await painel.abrir('/?aba=colheita&ver=lancar'),
        contains('value="alqueires" checked'),
      );
    });

    test(
      'falta o valor do alqueire: guarda, avisa e a conta sai depois',
      () async {
        final foi = await guardar();
        expect(
          await painel.abrir('$foi'),
          allOf(
            contains('Falta o valor do alqueire'),
            contains(esc('7 (sete) Baixo')),
          ),
        );
        // O aviso já abre no dia em que o arquivo começa.
        final link = linkDoPesoEValor(atras(3));
        expect(await painel.abrir('$foi'), contains(link));
        await c.medida(c.talhoes['Usuario 12']!, valor: 28, desde: atras(60));
        expect(
          await painel.abrir(
            '/?aba=colheita&ver=medidas&desde=${dataIso(atras(3))}',
          ),
          contains('name="desde" value="${dataIso(atras(3))}"'),
        );

        for (final t in c.talhoes.values) {
          await c.medida(t, valor: 30, peso: 20, desde: atras(30));
        }
        final total = await repos.colheita.total(_tudo);
        // O peso novo não muda os alqueires, que vieram da balança.
        expect(total.alqueires, 131.7);
        expect(total.valor, 3951);
        expect(
          await painel.abrir('$foi'),
          isNot(contains('Falta o valor do alqueire')),
        );
      },
    );
  });
}
