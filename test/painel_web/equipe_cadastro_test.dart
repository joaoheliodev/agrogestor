import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show hojeEmBrasilia;
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_pessoas.dart'
    show maximoDePins;
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../colheita/cenario_colheita.dart';
import 'painel_de_teste.dart';

/// O cadastro completo em **Equipe toda**, o PIN de vários de uma vez e o
/// "Novo trabalhador" de Usam o celular.
void main() {
  late Repositorios repos;
  late PainelDeTeste painel;

  setUp(() async {
    repos = Repositorios.memoria();
    painel = await PainelDeTeste.ligar(repos);
  });

  tearDown(() => painel.desligar());

  Future<String> abrir(String ver, [String mais = '']) =>
      painel.abrir('/?aba=equipe&ver=$ver$mais');

  Future<Map<String, String>> mandar(
    String acao,
    Map<String, Object> campos,
  ) async => (await painel.mandar('equipe/$acao', campos)).queryParameters;

  Future<PessoaEquipe> pessoa(String nome) async =>
      (await repos.pessoas.buscarPorNome(nome))!;

  Future<PessoaEquipe> gravada(PessoaEquipe pessoa) =>
      repos.pessoas.salvar(pessoa);

  Future<List<UsuarioCampo>> logins() => painel.servidor.campo.listarUsuarios();

  Future<bool> entraCom(String nome, String pin) async {
    final login = (await logins()).where((u) => u.nome == nome).firstOrNull;
    if (login == null) {
      return false;
    }
    try {
      await painel.servidor.autenticacaoCampo.entrar(login.id!, pin);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// O que a tela de mudar o cadastro mostra, para mandar de volta.
  Future<String> visto(PessoaEquipe p) async =>
      RegExp('name="visto" value="([^"]+)"')
          .firstMatch(await abrir('pessoas', '&pessoa_id=${p.id}'))![1]!;

  group('acrescentar pessoa', () {
    test('só o nome é obrigatório', () async {
      final foi = await mandar('nova-pessoa', {
        'nome': 'Maria Teste',
        'vinculo': 'fixo',
        'data_entrada': '',
        'valor_diaria': '',
        'pin': '',
        'chave_pix': '',
        'observacao': '',
      });
      expect(foi['ok'], '"Maria Teste" entrou na equipe.');
      final maria = await pessoa('Maria Teste');
      expect(
        (maria.semSobrenome, maria.doCampo, maria.soClt, maria.valorDiaria),
        (false, true, false, null),
      );
      expect((maria.observacao, maria.usuarioCampoId), (null, null));

      expect((await mandar('nova-pessoa', {'nome': '  '}))['erro'], isNotNull);
      expect(await repos.pessoas.listar(), hasLength(1));
    });

    test('diarista com tudo preenchido, já usando o celular', () async {
      final foi = await mandar('nova-pessoa', {
        'nome': ' Zeca ',
        'sem_sobrenome': 'sim',
        'vinculo': 'diarista',
        'valor_diaria': r'R$ 120,50',
        'celular': 'sim',
        'pin': '123456',
        'fora_do_campo': 'sim',
        'observacao': 'Irmão do Bento.\r\nSó de manhã',
      });
      expect(
        foi['ok'],
        '"Zeca" entrou na equipe e já pode entrar no celular com o PIN.',
      );
      final zeca = await pessoa('Zeca');
      expect(zeca.semSobrenome, isTrue);
      expect(zeca.valorDiaria, 120.5);
      expect(zeca.doCampo, isFalse);
      expect(zeca.observacao, 'Irmão do Bento.\nSó de manhã');
      expect(await entraCom('Zeca', '123456'), isTrue);

      final lista = await abrir('pessoas');
      for (final marca in [
        'Sem sobrenome</span>',
        'Fora do campo</span>',
        'Diarista, usa o celular',
      ]) {
        expect(lista, contains(marca));
      }
      final perfil = await abrir('perfil', '&pessoa_id=${zeca.id}');
      expect(perfil, contains(r'diária de R$ 120,50'));
      expect(perfil, contains('Irmão do Bento.\nSó de manhã'));
    });

    test('nome com menos de 5 letras manda marcar "Sem sobrenome"', () async {
      final foi = await mandar('nova-pessoa', {
        'nome': 'Zeca',
        'vinculo': 'fixo',
      });
      expect(
        foi['erro'],
        '"Zeca" tem menos de 5 letras. Escreva o sobrenome ou marque "Sem '
        'sobrenome".',
      );
      expect(await repos.pessoas.listar(), isEmpty);
      // Nome comprido de uma palavra só passa sem marcar.
      expect(
        (await mandar('nova-pessoa', {'nome': 'Marinalva'}))['ok'],
        isNotNull,
      );
    });

    test('nome igual ao de quem saiu manda reativar', () async {
      await gravada(PessoaEquipe(nome: 'Ana Teste', ativo: false));
      final foi = await mandar('nova-pessoa', {'nome': 'ANA TESTE'});
      expect(foi['erro'], contains('já tem cadastro e está fora da equipe'));
      expect(foi['erro'], contains('toque em Reativar'));
    });

    test('nome parecido entra, e a tela manda conferir', () async {
      await gravada(PessoaEquipe(nome: 'José da Silva'));
      final foi = await mandar('nova-pessoa', {'nome': 'Jose Silva'});
      expect(
        foi['ok'],
        '"Jose Silva" entrou na equipe. Confira se Jose Silva não é a mesma '
        'pessoa que José da Silva.',
      );
      final lista = await abrir('pessoas');
      expect(lista, contains('Nome parecido: José da Silva'));
      expect(lista, contains('Nome parecido: Jose Silva'));
    });

    test('preço da diária estranho pergunta, sem repetir o valor', () async {
      final campos = {
        'nome': 'Davi Teste',
        'vinculo': 'diarista',
        'valor_diaria': '12000',
      };
      final foi = await painel.mandar('equipe/nova-pessoa', campos);
      expect(foi.queryParameters['conferir'], '1');
      expect(
        foi.queryParameters['erro'],
        'Preço da diária: está fora do que se costuma pagar. Se está certo, '
        'marque "Conferi" e salve de novo.',
      );
      expect('$foi', isNot(contains('12000')));
      expect(await repos.pessoas.listar(), isEmpty);
      expect(
        await painel.abrir('$foi'),
        contains('Conferi: o preço da diária'),
      );

      final certo = await mandar('nova-pessoa', {
        ...campos,
        'confirmado': 'sim',
      });
      expect(certo['ok'], isNotNull);
      expect((await pessoa('Davi Teste')).valorDiaria, 12000);
    });

    test('preço da diária que não é número não passa', () async {
      for (final errado in ['cem', '-120', '0', '1,2,3', '99999999999']) {
        final foi = await painel.mandar('equipe/nova-pessoa', {
          'nome': 'Davi Teste',
          'vinculo': 'diarista',
          'valor_diaria': errado,
          'confirmado': 'sim',
        });
        expect(
          foi.queryParameters['erro'],
          startsWith('Preço da diária: '),
          reason: errado,
        );
        if (errado.length > 2) {
          expect('$foi', isNot(contains(errado)), reason: errado);
        }
      }
      // De quem não é diarista, o campo escondido nem é lido.
      final fixo = await mandar('nova-pessoa', {
        'nome': 'Elza Teste',
        'vinculo': 'fixo',
        'valor_diaria': 'cem',
      });
      expect(fixo['ok'], isNotNull);
      expect(await repos.pessoas.listar(), hasLength(1));
    });

    test('PIN errado não cadastra a pessoa nem o acesso', () async {
      for (final pin in ['', '12345', '1234567', 'abcdef', '12 456']) {
        final foi = await painel.mandar('equipe/nova-pessoa', {
          'nome': 'Davi Teste',
          'vinculo': 'fixo',
          'celular': 'sim',
          'pin': pin,
        });
        expect(
          foi.queryParameters['erro'],
          'PIN de Davi Teste: use 6 números.',
          reason: '"$pin"',
        );
        if (pin.isNotEmpty) {
          expect('$foi', isNot(contains(Uri.encodeQueryComponent(pin))));
        }
      }
      expect(await repos.pessoas.listar(), isEmpty);
      expect(await logins(), isEmpty);
    });

    test(
      'nome com sinais aparece como foi escrito, sem virar código',
      () async {
        const nome = '<b>Zé</b> "O" & Cia';
        final foi = await mandar('nova-pessoa', {
          'nome': nome,
          'observacao': '</textarea><script>alert(1)</script>',
        });
        expect(foi['ok'], isNotNull);
        final p = await pessoa(nome);
        for (final tela in [
          await abrir('pessoas'),
          await abrir('pessoas', '&pessoa_id=${p.id}'),
          await abrir('pessoas', '&dar=${p.id}'),
          await abrir('perfil', '&pessoa_id=${p.id}'),
          await abrir('dias'),
        ]) {
          expect(tela, isNot(contains('<b>Zé')));
          expect(tela, isNot(contains('<script>alert(1)')));
          expect(tela, contains('&lt;b&gt;Zé&lt;&#47;b&gt;'));
        }
      },
    );
  });

  group('mudar o cadastro', () {
    test(
      'mostra as mesmas opções de acrescentar, já como a pessoa está',
      () async {
        final ana = await gravada(
          PessoaEquipe(
            nome: 'Ana Teste',
            semSobrenome: true,
            doCampo: false,
            soClt: true,
            observacao: 'Vem de moto',
          ),
        );
        final tela = await abrir('pessoas', '&pessoa_id=${ana.id}');
        for (final marcada in ['sem_sobrenome', 'fora_do_campo', 'so_clt']) {
          expect(
            tela,
            contains('name="$marcada" value="sim" checked'),
            reason: marcada,
          );
        }
        expect(tela, contains('name="celular" value="sim">'));
        expect(tela, contains('name="valor_diaria"'));
        expect(tela, contains('Vem de moto</textarea>'));

        final nova = await abrir('pessoas');
        for (final campo in [
          'sem_sobrenome',
          'celular',
          'valor_diaria',
          'so_clt',
          'fora_do_campo',
          'chave_pix',
          'observacao',
        ]) {
          expect(nova, contains('name="$campo"'), reason: campo);
        }
      },
    );

    test('troca tudo, e o histórico não guarda valor nem observação', () async {
      final ana = await gravada(PessoaEquipe(nome: 'Ana Teste'));
      final foi = await mandar('mudar-pessoa', {
        'pessoa_id': '${ana.id}',
        'visto': await visto(ana),
        'nome': 'Nina',
        'sem_sobrenome': 'sim',
        'vinculo': 'diarista',
        'valor_diaria': '137,41',
        'fora_do_campo': 'sim',
        'observacao': 'Segredo inventado',
      });
      expect(foi['ok'], 'Cadastro de Nina salvo.');
      expect(foi['ver'], 'pessoas');
      final nina = (await repos.pessoas.buscarPorId(ana.id!))!;
      expect(
        (nina.nome, nina.semSobrenome, nina.valorDiaria, nina.doCampo),
        ('Nina', true, 137.41, false),
      );
      final historico = [for (final e in repos.auditoria.listar()) e.resumo]
          .join('\n');
      expect(historico, contains('preço da diária trocado'));
      expect(historico, contains('observação trocada'));
      expect(historico, isNot(contains('137')));
      expect(historico, isNot(contains('Segredo')));
    });

    test(
      'quem deixa de ser diarista ou fixo perde o que era só dele',
      () async {
        final ana = await gravada(
          PessoaEquipe(
            nome: 'Ana Teste',
            vinculo: VinculoPessoa.diarista,
            valorDiaria: 120,
          ),
        );
        await mandar('mudar-pessoa', {
          'pessoa_id': '${ana.id}',
          'nome': 'Ana Teste',
          'vinculo': 'fixo',
          'valor_diaria': '120,00',
          'so_clt': 'sim',
        });
        var lida = await pessoa('Ana Teste');
        expect((lida.valorDiaria, lida.soClt), (null, true));
        await mandar('mudar-pessoa', {
          'pessoa_id': '${ana.id}',
          'nome': 'Ana Teste',
          'vinculo': 'empreita',
          'so_clt': 'sim',
        });
        lida = await pessoa('Ana Teste');
        expect((lida.valorDiaria, lida.soClt), (null, false));
      },
    );

    test(
      'marcar "Usa o celular" dá o PIN, e desmarcar tira o acesso',
      () async {
        final ana = await gravada(PessoaEquipe(nome: 'Ana Teste'));
        final campos = {
          'pessoa_id': '${ana.id}',
          'nome': 'Ana Teste',
          'vinculo': 'fixo',
        };
        final deu = await mandar('mudar-pessoa', {
          ...campos,
          'visto': await visto(ana),
          'celular': 'sim',
          'pin': '246810',
        });
        expect(
          deu['ok'],
          'Cadastro de Ana Teste salvo. Já pode entrar no celular com o PIN.',
        );
        expect(await entraCom('Ana Teste', '246810'), isTrue);

        // Com a caixa marcada e sem PIN, nada muda no acesso.
        final igual = await mandar('mudar-pessoa', {
          ...campos,
          'visto': await visto(ana),
          'celular': 'sim',
        });
        expect(igual['ok'], 'Cadastro de Ana Teste salvo.');
        expect(await entraCom('Ana Teste', '246810'), isTrue);

        final tirou = await mandar('mudar-pessoa', {
          ...campos,
          'visto': await visto(ana),
        });
        expect(
          tirou['ok'],
          'Cadastro de Ana Teste salvo. Não entra mais no celular.',
        );
        expect(await entraCom('Ana Teste', '246810'), isFalse);

        // De volta, com outro PIN, é o mesmo acesso.
        await mandar('mudar-pessoa', {
          ...campos,
          'visto': await visto(ana),
          'celular': 'sim',
          'pin': '111222',
        });
        expect(await entraCom('Ana Teste', '111222'), isTrue);
        expect(await logins(), hasLength(1));
      },
    );

    test('quem entrou no celular no meio não perde o acesso', () async {
      final ana = await gravada(PessoaEquipe(nome: 'Ana Teste'));
      final antes = await visto(ana);
      await mandar('dar-acesso', {'pin_${ana.id}': '123456'});
      final foi = await mandar('mudar-pessoa', {
        'pessoa_id': '${ana.id}',
        'visto': antes,
        'nome': 'Ana Teste',
        'vinculo': 'fixo',
      });
      expect(foi['erro'], contains('mudou depois que você abriu a tela'));
      expect(await entraCom('Ana Teste', '123456'), isTrue);
    });

    test('quem já estava com nome curto só salva marcando a caixa', () async {
      final ze = await gravada(PessoaEquipe(nome: 'Zeca', semSobrenome: false));
      expect(await abrir('pessoas'), contains('Falta o sobrenome'));
      final campos = {'pessoa_id': '${ze.id}', 'nome': 'Zeca'};
      expect(
        (await mandar('mudar-pessoa', campos))['erro'],
        contains('marque "Sem sobrenome"'),
      );
      expect(
        (await mandar('mudar-pessoa', {
          ...campos,
          'sem_sobrenome': 'sim',
        }))['ok'],
        'Cadastro de Zeca salvo.',
      );
      expect(await abrir('pessoas'), isNot(contains('Falta o sobrenome')));
    });
  });

  group('recebe só CLT com colheita para receber', () {
    late CenarioColheita c;

    setUp(() async {
      final hoje = hojeEmBrasilia();
      c = await CenarioColheita.criar(repos, ano: hoje.year);
      await repos.pessoas.salvar(PessoaEquipe(id: c.ana.id, nome: 'Ana Teste'));
      await c.medida(c.baixada, peso: 30, valor: 30);
      await c.lancar({c.ana: 5, c.bento: 2}, data: c.dia(1, 2));
    });

    Future<TotalColheita?> aReceber() async => (await repos.colheita.porPessoa(
      const FiltroColheita(soEmAberto: true),
    ))[c.ana.id];

    Map<String, Object> mudanca({required bool soClt, String? antiga}) => {
      'pessoa_id': '${c.ana.id}',
      'nome': 'Ana Teste',
      'vinculo': 'fixo',
      if (soClt) 'so_clt': 'sim',
      'colheita_antiga': ?antiga,
    };

    test(
      'a tela pergunta, e o que já colheu fica como a pessoa disser',
      () async {
        final tela = await abrir('pessoas', '&pessoa_id=${c.ana.id}');
        expect(tela, contains('Já colheu 1 dia (5 alqueires)'));
        expect(tela, contains('Também ficam só no salário'));

        await mandar('mudar-pessoa', mudanca(soClt: true, antiga: 'fica'));
        expect((await aReceber())!.valor, 150);
        expect((await pessoa('Ana Teste')).soClt, isTrue);

        // Sem trocar a caixa, a resposta velha do formulário não vale.
        await mandar('mudar-pessoa', mudanca(soClt: true, antiga: 'muda'));
        expect((await aReceber())!.valor, 150);

        await mandar('mudar-pessoa', mudanca(soClt: false));
        await mandar('mudar-pessoa', mudanca(soClt: true, antiga: 'muda'));
        expect(await aReceber(), isNull);
        final volta = await abrir('pessoas', '&pessoa_id=${c.ana.id}');
        expect(volta, contains('recebendo só CLT. E esses dias?'));
        await mandar('mudar-pessoa', mudanca(soClt: false, antiga: 'muda'));
        expect((await aReceber())!.valor, 150);
      },
    );
  });

  group('várias pessoas de uma vez', () {
    late PessoaEquipe ana;
    late PessoaEquipe bento;
    late PessoaEquipe cida;

    setUp(() async {
      ana = await gravada(PessoaEquipe(nome: 'Ana Teste'));
      bento = await gravada(PessoaEquipe(nome: 'Bento Teste'));
      cida = await gravada(PessoaEquipe(nome: 'Cida Teste'));
    });

    test('marcar, escolher um PIN para cada e dar o acesso', () async {
      final foi = await painel.mandar('equipe/marcadas', {
        'pessoa_ids': ['${ana.id}', '${cida.id}'],
        'fazer': 'celular',
      });
      expect(foi.queryParameters['dar'], '${ana.id},${cida.id}');
      final tela = await painel.abrir('$foi');
      expect(tela, contains('PIN de Ana Teste'));
      expect(tela, contains('PIN de Cida Teste'));
      expect(tela, isNot(contains('PIN de Bento Teste')));

      final deu = await mandar('dar-acesso', {
        'pin_${ana.id}': '111111',
        'pin_${cida.id}': '222222',
      });
      expect(
        deu['ok'],
        'Ana Teste e Cida Teste já podem entrar no celular. Passe para cada '
        'pessoa só o PIN dela.',
      );
      expect(await entraCom('Ana Teste', '111111'), isTrue);
      expect(await entraCom('Cida Teste', '222222'), isTrue);
      expect(await entraCom('Cida Teste', '111111'), isFalse);
      expect((await pessoa('Bento Teste')).usuarioCampoId, isNull);
      expect(await abrir('celular'), contains('Cida Teste'));
    });

    test('com um PIN errado ninguém ganha, e a tela volta com todos', () async {
      final foi = await painel.mandar('equipe/dar-acesso', {
        'pin_${ana.id}': '111111',
        'pin_${bento.id}': '22',
      });
      expect(foi.queryParameters['erro'], 'PIN de Bento Teste: use 6 números.');
      expect(foi.queryParameters['dar'], '${ana.id},${bento.id}');
      expect('$foi', isNot(contains('111111')));
      expect(await logins(), isEmpty);
      final tela = await painel.abrir('$foi');
      expect(tela, contains('PIN de Ana Teste'));
      expect(tela, contains('PIN de Bento Teste'));
    });

    test('quem já usa fica de fora do formulário, com o motivo', () async {
      await mandar('dar-acesso', {'pin_${ana.id}': '111111'});
      final tela = await abrir('pessoas', '&dar=${ana.id},${bento.id}');
      expect(tela, contains('Ana Teste já usa o celular'));
      expect(tela, isNot(contains('PIN de Ana Teste')));
      expect(tela, contains('PIN de Bento Teste'));
      // Mandar assim mesmo, com a tela velha, não troca o PIN dela.
      final foi = await mandar('dar-acesso', {
        'pin_${ana.id}': '999999',
        'pin_${bento.id}': '222222',
      });
      expect(foi['erro'], contains('já usa o celular'));
      expect(await entraCom('Ana Teste', '111111'), isTrue);
      expect(await entraCom('Bento Teste', '222222'), isFalse);
    });

    test('sair e voltar para a lista do celular', () async {
      final fora = await mandar('marcadas', {
        'pessoa_ids': ['${ana.id}', '${bento.id}'],
        'fazer': 'fora',
      });
      expect(
        fora['ok'],
        'Ana Teste e Bento Teste não aparecem mais na lista do celular.',
      );
      expect(
        [for (final p in await repos.pessoas.listar()) p.doCampo],
        [false, false, true],
      );
      final volta = await mandar('marcadas', {
        'pessoa_ids': '${bento.id}',
        'fazer': 'campo',
      });
      expect(volta['ok'], 'Bento Teste aparece na lista do celular.');
      expect((await pessoa('Bento Teste')).doCampo, isTrue);
    });

    test('ninguém marcado, gente que saiu e escolha estranha', () async {
      expect(
        (await mandar('marcadas', {'fazer': 'celular'}))['erro'],
        'Marque pelo menos uma pessoa da lista.',
      );
      final davi = await gravada(
        PessoaEquipe(nome: 'Davi Teste', ativo: false),
      );
      for (final ids in ['${davi.id}', '999', 'abc', '-1']) {
        expect(
          (await mandar('marcadas', {
            'pessoa_ids': ids,
            'fazer': 'fora',
          }))['erro'],
          'Marque pelo menos uma pessoa da lista.',
          reason: ids,
        );
      }
      expect(
        (await mandar('marcadas', {'pessoa_ids': '${ana.id}'}))['erro'],
        contains('Escolha o que fazer'),
      );
      expect((await mandar('dar-acesso', const {}))['erro'], isNotNull);
      expect(
        (await mandar('dar-acesso', {'pin_999': '123456'}))['erro'],
        isNotNull,
      );
    });

    test('gente demais de uma vez avisa o limite', () async {
      final ids = [
        for (var i = 0; i <= maximoDePins; i++)
          '${(await gravada(PessoaEquipe(nome: 'Turma $i'))).id}',
      ];
      final foi = await mandar('marcadas', {
        'pessoa_ids': ids,
        'fazer': 'celular',
      });
      expect(foi['erro'], contains('até $maximoDePins pessoas'));
      final fora = await mandar('marcadas', {
        'pessoa_ids': ids,
        'fazer': 'fora',
      });
      expect(fora['ok'], contains('não aparecem mais'));
    });
  });

  group('novo trabalhador, em Usam o celular', () {
    Future<Map<String, String>> novo(Map<String, Object> campos) async =>
        (await painel.mandar('cadastro-trabalhador', campos)).queryParameters;

    test('cria o acesso e a pessoa da equipe, com as mesmas regras', () async {
      expect(
        (await novo({'nome': 'Zeca', 'pin': '123456'}))['erro'],
        contains('marque "Sem sobrenome"'),
      );
      expect(await logins(), isEmpty);
      final foi = await novo({
        'nome': 'Zeca',
        'pin': '123456',
        'sem_sobrenome': 'sim',
      });
      expect(foi['ok'], '"Zeca" já pode entrar no celular com o PIN.');
      expect(foi['ver'], 'celular');
      expect((await pessoa('Zeca')).semSobrenome, isTrue);
      expect(await entraCom('Zeca', '123456'), isTrue);
    });

    test('quem já está na equipe ganha o PIN sem repetir o cadastro', () async {
      final ana = await gravada(
        PessoaEquipe(nome: 'Ana Teste', observacao: 'Fica', ativo: false),
      );
      final foi = await novo({'nome': 'ana  teste', 'pin': '123456'});
      expect(
        foi['ok'],
        '"Ana Teste" já estava na equipe e agora entra no celular com o PIN.',
      );
      final lida = (await repos.pessoas.listar()).single;
      expect((lida.id, lida.ativo, lida.observacao), (ana.id, true, 'Fica'));
      expect(await entraCom('Ana Teste', '123456'), isTrue);

      final outra = await novo({'nome': 'Ana Teste', 'pin': '654321'});
      expect(outra['erro'], contains('Já existe "Ana Teste" no celular'));
      expect(outra['erro'], contains('Trocar PIN'));
      expect(await entraCom('Ana Teste', '123456'), isTrue);
    });
  });

  test('o botão de Aprovações continua só com o nome', () async {
    final foi = await mandar('nova-pessoa', {
      'nome': 'Zé',
      'vinculo': 'diarista',
      'voltar': 'aprovacoes',
    });
    expect((foi['aba'], foi['ok']), ('aprovacoes', '"Zé" entrou na equipe.'));
    expect((await pessoa('Zé')).semSobrenome, isTrue);
    final igual = await mandar('nova-pessoa', {
      'nome': 'zé',
      'vinculo': 'diarista',
      'voltar': 'aprovacoes',
    });
    expect(igual['aba'], 'aprovacoes');
    expect(igual['erro'], contains('Já existe "Zé" na equipe'));
  });
}
