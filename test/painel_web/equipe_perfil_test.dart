import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show hojeEmBrasilia;
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/dias_da_pessoa.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/presenca.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../ajuda/recibo_exemplo.dart';
import '../colheita/cenario_colheita.dart';
import 'painel_de_teste.dart';

/// O perfil de cada pessoa (dias, faltas, atestados e salário) e a chamada do
/// dia em **Dias e faltas**. Pessoas e valores inventados.
void main() {
  final agora = hojeEmBrasilia();
  final hoje = DateTime(agora.year, agora.month, agora.day);
  DateTime antes(int dias) => DateTime(hoje.year, hoje.month, hoje.day - dias);
  final mesDeHoje = Competencia.de(hoje);

  late Repositorios repos;
  late PainelDeTeste painel;
  late PessoaEquipe ana;

  Future<String> perfil(PessoaEquipe p, {Competencia? mes, String mais = ''}) =>
      painel.abrir(
        '/?aba=equipe&ver=perfil&pessoa_id=${p.id}'
        '${mes == null ? '' : '&mes=${mes.iso}'}$mais',
      );

  Future<Map<String, String>> mandar(
    String acao,
    Map<String, Object> campos, {
    List<ArquivoEnviado>? arquivos,
  }) async => (await painel.mandar(
    'equipe/$acao',
    campos,
    arquivos: arquivos,
  )).queryParameters;

  Future<DiasDaPessoa> diasDe(PessoaEquipe p) async =>
      (await lerDias(
        repos,
        de: DateTime(hoje.year - 1),
        ate: DateTime(hoje.year + 1),
        pessoaId: p.id,
      ))[p.id] ??
      const DiasDaPessoa();

  /// O que está escrito no resumo do mês, na linha [rotulo].
  String noResumo(String tela, String rotulo) =>
      RegExp('<dt>$rotulo</dt><dd>(.*?)</dd>')
          .firstMatch(tela)![1]!
          .replaceAll(RegExp('<[^>]+>'), ' ');

  group('no computador, sem login', () {
    setUp(() async {
      repos = Repositorios.memoria();
      painel = await PainelDeTeste.ligar(repos);
      ana = await repos.pessoas.salvar(PessoaEquipe(nome: 'Ana Teste'));
    });

    tearDown(() => painel.desligar());

    test('o nome na lista abre o perfil; quem não existe volta', () async {
      final lista = await painel.abrir('/?aba=equipe&ver=pessoas');
      expect(
        lista,
        contains('ver=perfil&amp;pessoa_id=${ana.id}"><strong>Ana Teste'),
      );
      final tela = await perfil(ana);
      expect(tela, contains('<h2>Ana Teste</h2>'));
      expect(noResumo(tela, 'Foi'), '0 dias');
      expect(tela, contains('Nenhum atestado guardado.'));
      for (final id in ['999', 'abc', '']) {
        expect(
          await painel.abrir('/?aba=equipe&ver=perfil&pessoa_id=$id'),
          contains('id="sec-pessoas-equipe"'),
          reason: id,
        );
      }
    });

    test('o mês do endereço que não serve cai no de hoje', () async {
      for (final mes in ['2026-13', 'x', '9999-01', '-1', '0000-00']) {
        final tela = await painel.abrir(
          '/?aba=equipe&ver=perfil&pessoa_id=${ana.id}&mes=$mes',
        );
        expect(
          tela,
          contains('name="mes" value="${mesDeHoje.iso}"'),
          reason: mes,
        );
        expect(tela, isNot(contains('Mês seguinte')), reason: mes);
      }
      final passado = await perfil(ana, mes: mesDeHoje.anterior);
      expect(passado, contains('Mês seguinte'));
    });

    test('marcar no calendário que foi, que faltou e tirar a marca', () async {
      Future<Map<String, String>> marcar(String fazer, List<DateTime> dias) =>
          mandar('marcar-dias', {
            'pessoa_id': '${ana.id}',
            'mes': mesDeHoje.iso,
            'dias': [for (final d in dias) dataIso(d)],
            'fazer': fazer,
          });
      final foi = await marcar('foi', [antes(1), antes(2)]);
      expect(foi['ok'], '2 dias salvos.');
      expect(
        (foi['ver'], foi['pessoa_id'], foi['mes']),
        ('perfil', '${ana.id}', mesDeHoje.iso),
      );
      expect((await marcar('faltou', [antes(3), hoje]))['ok'], isNotNull);
      var dias = await diasDe(ana);
      expect((dias.foi, dias.faltou), (2, 2));

      expect((await marcar('tirar', [antes(1)]))['ok'], '1 dia salvo.');
      dias = await diasDe(ana);
      expect((dias.foi, dias.faltou), (1, 2));
      final tela = await perfil(ana, mes: Competencia.de(antes(2)));
      expect(tela, contains('cc-dia--foi'));
    });

    test(
      'dia que não chegou, ano errado e nada escolhido não passam',
      () async {
        for (final (campos, erro) in <(Map<String, Object>, String)>[
          ({'fazer': 'foi'}, 'Toque nos dias do calendário primeiro.'),
          (
            {'fazer': 'foi', 'dias': 'ontem'},
            'Toque nos dias do calendário primeiro.',
          ),
          ({'fazer': 'foi', 'dias': dataIso(antes(-1))}, 'ainda não chegou'),
          ({'fazer': 'faltou', 'dias': '0226-06-01'}, 'Confira o ano'),
          ({'fazer': 'atestado', 'dias': dataIso(hoje)}, '"Foi" ou "Faltou"'),
          ({'dias': dataIso(hoje)}, '"Foi" ou "Faltou"'),
        ]) {
          final foi = await mandar('marcar-dias', {
            'pessoa_id': '${ana.id}',
            ...campos,
          });
          expect(foi['erro'], contains(erro), reason: '$campos');
          expect(foi['ver'], 'perfil');
        }
        expect((await diasDe(ana)).dias, isEmpty);
        expect(
          (await mandar('marcar-dias', {
            'pessoa_id': '999',
            'dias': dataIso(hoje),
            'fazer': 'foi',
          }))['erro'],
          'Escolha uma pessoa da lista.',
        );
      },
    );

    test('dia de serviço conta sozinho e não se marca no calendário', () async {
      final c = await CenarioColheita.criar(repos, ano: hoje.year);
      final davi = await repos.pessoas.salvar(
        PessoaEquipe(
          nome: 'Davi Teste',
          vinculo: VinculoPessoa.diarista,
          valorDiaria: 120.5,
        ),
      );
      await c.medida(c.baixada, peso: 30, valor: 30);
      // Janeiro já passou em qualquer dia do ano em que este teste rode.
      await repos.presencas.marcar(
        {
          (pessoaId: davi.id!, dia: DateTime(hoje.year - 1, 12, 1)):
              Presenca.foi,
          (pessoaId: davi.id!, dia: DateTime(hoje.year - 1, 12, 2)):
              Presenca.foi,
          (pessoaId: davi.id!, dia: DateTime(hoje.year - 1, 12, 3)):
              Presenca.faltou,
        },
        por: 'Teste',
        em: hoje,
      );
      final velho = await CenarioColheita.criar(
        repos,
        ano: hoje.year - 1,
        sufixo: ' velho',
      );
      await velho.medida(velho.baixada, peso: 30, valor: 30);
      await velho.lancar({davi: 5}, data: DateTime(hoje.year - 1, 7, 4));

      final julho = await perfil(davi, mes: Competencia(hoje.year - 1, 7));
      expect(noResumo(julho, 'Foi'), '1 dia');
      expect(noResumo(julho, 'Diárias'), contains(r'R$ 0,00'));
      expect(
        julho,
        contains('1 dia de colheita fora dessa conta: já é pago por alqueire.'),
      );
      expect(julho, isNot(contains('value="${hoje.year - 1}-07-04"')));
      expect(julho, contains('value="${hoje.year - 1}-07-05"'));

      final dezembro = await perfil(davi, mes: Competencia(hoje.year - 1, 12));
      expect(noResumo(dezembro, 'Foi'), '2 dias');
      expect(noResumo(dezembro, 'Faltou'), '1 dia');
      expect(noResumo(dezembro, 'Diárias'), r'R$ 241,00 2 dias de R$ 120,50 ');
      expect(
        dezembro,
        contains(
          'Em ${hoje.year - 1}: foi 3 dias, faltou 1 dia e teve 0 dias com '
          'atestado.',
        ),
      );
    });

    group('atestado', () {
      final foto = fotoDeTeste(3);

      Future<Map<String, String>> guardar(
        Map<String, Object> campos, [
        List<ArquivoEnviado> arquivos = const [],
      ]) => mandar('atestado', {
        'pessoa_id': '${ana.id}',
        'mes': mesDeHoje.iso,
        'de': dataIso(antes(3)),
        'ate': dataIso(antes(2)),
        'observacao': '',
        ...campos,
      }, arquivos: arquivos);

      test('com a foto: aparece no perfil e a foto abre', () async {
        final foi = await guardar(
          {'observacao': 'Entregou depois'},
          [ArquivoEnviado('papel', 'Atestado da Ana.PNG', foto)],
        );
        // O recado vai no endereço: não diz os dias nem o que foi escrito.
        expect(foi['ok'], 'Atestado guardado.');
        expect('$foi', isNot(contains('Entregou')));
        expect('$foi', isNot(contains('da Ana')));
        expect((await diasDe(ana)).comAtestado, 2);

        final tela = await perfil(ana, mes: Competencia.de(antes(3)));
        expect(tela, contains('Entregou depois'));
        expect(
          tela,
          contains('${formatarData(antes(3))} a ${formatarData(antes(2))}'),
        );
        final a = (await repos.atestados.listar()).single;
        final papel = await painel.pedir('/equipe/atestado?id=${a.id}');
        expect(papel.status, HttpStatus.ok);
        expect(papel.bytes, foto);
        expect(papel.cabecalhos.contentType?.mimeType, 'image/png');
        final cabecalhos = '${papel.cabecalhos}'.toLowerCase();
        expect(cabecalhos, contains('no-store'));
        expect(cabecalhos, contains('nosniff'));
        expect(cabecalhos, isNot(contains('da ana')));
      });

      test('sem a foto, e em branco no último dia é um dia só', () async {
        expect((await guardar({'ate': ''}))['ok'], isNotNull);
        final a = (await repos.atestados.listar()).single;
        expect((a.dias, a.papel), (1, null));
        for (final id in ['${a.id}', '999', 'x', '']) {
          final r = await painel.pedir('/equipe/atestado?id=$id');
          expect(r.status, HttpStatus.notFound, reason: id);
        }
      });

      test('o que está errado não guarda nada e diz o motivo', () async {
        for (final (campos, arquivos, erro)
            in <(Map<String, Object>, List<ArquivoEnviado>, String)>[
              ({'de': ''}, [], 'o primeiro dia do atestado'),
              ({'de': '30/02/2026'}, [], 'o primeiro dia do atestado'),
              (
                {'ate': dataIso(antes(9))},
                [],
                'o último dia não pode ser antes do primeiro',
              ),
              ({'de': '0226-06-01', 'ate': ''}, [], 'Confira o ano'),
              ({'ate': dataIso(antes(-900))}, [], 'confira os dias'),
              ({'observacao': 'a' * 256}, [], 'use até 255 letras'),
              (
                const {},
                [
                  ArquivoEnviado(
                    'papel',
                    'Fulano dengue.png',
                    Uint8List.fromList(utf8.encode('isto não é foto')),
                  ),
                ],
                'Papel do atestado: ',
              ),
              (
                const {},
                [
                  ArquivoEnviado(
                    'papel',
                    'grande.png',
                    fotoDeTeste(1, 10 * 1024 * 1024 + 1),
                  ),
                ],
                'Papel do atestado: ',
              ),
            ]) {
          final foi = await guardar(campos, arquivos);
          expect(foi['erro'], contains(erro), reason: '$campos');
          expect('$foi', isNot(contains('dengue')));
          // A foto se perde no caminho: a tela diz para escolher outra vez.
          expect(
            foi['erro']!.endsWith('Escolha a foto de novo.'),
            arquivos.isNotEmpty,
            reason: '$campos',
          );
          expect((foi['ver'], foi['pessoa_id']), ('perfil', '${ana.id}'));
        }
        expect(await repos.atestados.listar(), isEmpty);
      });

      test('arquivo enorme volta para o perfil com o aviso', () async {
        final foi = await painel.pedir(
          '/acao/equipe/atestado?pessoa_id=${ana.id}&mes=${mesDeHoje.iso}',
          formulario: {'pessoa_id': '${ana.id}', 'de': dataIso(hoje)},
          arquivos: [
            ArquivoEnviado('papel', 'x.png', fotoDeTeste(1, 13 * 1024 * 1024)),
          ],
        );
        final q = Uri.parse(foi.location!).queryParameters;
        expect(q['erro'], contains('grande demais'));
        expect((q['ver'], q['pessoa_id']), ('perfil', '${ana.id}'));
        expect(await repos.atestados.listar(), isEmpty);
      });

      test('os mesmos dias duas vezes avisam (clique duplo)', () async {
        await guardar(const {});
        expect(
          (await guardar(const {}))['erro'],
          contains('Já há um atestado com esses mesmos dias'),
        );
        expect(await repos.atestados.listar(), hasLength(1));
      });

      test('tirar pede só o atestado, e uma vez basta', () async {
        await guardar(const {}, [ArquivoEnviado('papel', 'a.png', foto)]);
        final a = (await repos.atestados.listar()).single;
        final campos = {
          'pessoa_id': '${ana.id}',
          'mes': mesDeHoje.iso,
          'atestado_id': '${a.id}',
        };
        expect((await mandar('tirar-atestado', campos))['ok'], isNotNull);
        expect((await diasDe(ana)).dias, isEmpty);
        expect(
          (await painel.pedir('/equipe/atestado?id=${a.id}')).status,
          HttpStatus.notFound,
        );
        expect(
          (await mandar('tirar-atestado', campos))['erro'],
          'Este atestado já foi tirado.',
        );
      });
    });

    group('dias e faltas', () {
      late PessoaEquipe bento;

      setUp(() async {
        bento = await repos.pessoas.salvar(PessoaEquipe(nome: 'Bento Teste'));
      });

      Future<String> chamada([DateTime? dia]) => painel.abrir(
        '/?aba=equipe&ver=dias${dia == null ? '' : '&dia=${dataIso(dia)}'}',
      );

      String oQueTinha(String tela) =>
          RegExp('name="antes" value="([^"]*)"').firstMatch(tela)![1]!;

      test('salvar o dia, e só muda quem foi trocado na tela', () async {
        expect(oQueTinha(await chamada()), '');
        final foi = await mandar('dias', {
          'dia': dataIso(antes(1)),
          'antes': '',
          'p_${ana.id}': 'foi',
          'p_${bento.id}': 'faltou',
        });
        expect(foi['ok'], 'Dia ${formatarData(antes(1))} salvo.');
        expect((foi['ver'], foi['dia']), ('dias', dataIso(antes(1))));
        final tela = await chamada(antes(1));
        expect(tela, contains('1 foi, 1 faltou.'));
        final tinha = oQueTinha(tela);
        expect(tinha, '${ana.id}:foi,${bento.id}:faltou');

        // Enquanto a tela estava aberta, outra pessoa trocou a da Ana.
        await repos.presencas.marcar(
          {(pessoaId: ana.id!, dia: antes(1)): Presenca.faltou},
          por: 'Outra pessoa',
          em: hoje,
        );
        await mandar('dias', {
          'dia': dataIso(antes(1)),
          'antes': tinha,
          'p_${ana.id}': 'foi',
          'p_${bento.id}': '',
        });
        expect((await diasDe(ana)).faltou, 1);
        expect((await diasDe(bento)).dias, isEmpty);

        final nada = await mandar('dias', {
          'dia': dataIso(antes(1)),
          'antes': '${ana.id}:faltou',
          'p_${ana.id}': 'faltou',
          'p_${bento.id}': '',
        });
        expect(nada['ok'], 'Nada mudou em ${formatarData(antes(1))}.');
      });

      test('dia futuro, marca estranha e pessoa que não existe', () async {
        expect(
          (await mandar('dias', {
            'dia': dataIso(antes(-1)),
            'p_${ana.id}': 'foi',
          }))['erro'],
          contains('ainda não chegou'),
        );
        expect(
          (await mandar('dias', {
            'dia': dataIso(hoje),
            'p_${ana.id}': 'viajou',
          }))['erro'],
          contains('"Foi" ou "Faltou"'),
        );
        expect(
          (await mandar('dias', {
            'dia': dataIso(hoje),
            'antes': ':::,,x:foi,7',
            'p_999': 'foi',
            'p_': 'foi',
            'p_x': 'foi',
          }))['ok'],
          startsWith('Nada mudou'),
        );
        expect(
          (await mandar('dias', {'p_${ana.id}': 'foi'}))['erro'],
          isNotNull,
        );
        expect((await diasDe(ana)).dias, isEmpty);

        // A tela de amanhã mostra hoje.
        expect(
          await chamada(antes(-1)),
          contains('name="dia" value="${dataIso(hoje)}"'),
        );
        expect(
          await painel.abrir('/?aba=equipe&ver=dias&dia=lixo'),
          contains('name="dia" value="${dataIso(hoje)}"'),
        );
      });

      test('cada dia mostra quem estava na equipe nele', () async {
        await repos.pessoas.salvar(
          PessoaEquipe(
            nome: 'Cida Temporária',
            vinculo: VinculoPessoa.temporario,
            dataEntrada: antes(10),
            dataSaida: antes(5),
            ativo: false,
          ),
        );
        expect(await chamada(antes(12)), isNot(contains('Cida Temporária')));
        expect(await chamada(antes(7)), contains('Cida Temporária'));
        expect(await chamada(antes(5)), contains('Cida Temporária'));
        expect(await chamada(antes(4)), isNot(contains('Cida Temporária')));
      });
    });

    test('o salário não existe no computador sem login', () async {
      final tela = await perfil(ana, mais: '&parte=salario');
      expect(tela, isNot(contains('Salário')));
      final foi = await mandar('salario', {
        'pessoa_id': '${ana.id}',
        'bruto': '1900',
        'desde': mesDeHoje.iso,
      });
      expect(foi['erro'], 'Só o dono mexe na folha.');
    });
  });

  group('na internet', () {
    late Directory pasta;
    late String logAntes;
    late FolhaRepositoryMemoria folha;

    setUp(() async {
      pasta = Directory.systemTemp.createTempSync('equipe_perfil_');
      logAntes = RegistroSeguranca.caminho;
      RegistroSeguranca.caminho = '${pasta.path}/seguranca.log';
      repos = Repositorios.memoria();
      folha = FolhaRepositoryMemoria();
      painel = await PainelDeTeste.ligarNaInternet(
        repos,
        dono: 'Dona Teste',
        folha: folha,
      );
      ana = await repos.pessoas.salvar(PessoaEquipe(nome: 'Ana Teste'));
    });

    tearDown(() async {
      await painel.desligar();
      RegistroSeguranca.caminho = logAntes;
      pasta.deleteSync(recursive: true);
    });

    Future<Uri> abrirSalario([String senha = 'senha-forte-1']) => painel.mandar(
      'folha/abrir',
      {'pessoa_id': '${ana.id}', 'mes': mesDeHoje.iso, 'senha': senha},
    );

    Future<Uri> salvar(Map<String, Object> campos, {PessoaEquipe? de}) =>
        painel.mandar('equipe/salario', {
          'pessoa_id': '${(de ?? ana).id}',
          'mes': mesDeHoje.iso,
          'bruto': '',
          'liquido': '',
          'por_dia': '',
          'desde': mesDeHoje.iso,
          ...campos,
        });

    Future<String> salario([PessoaEquipe? p]) =>
        perfil(p ?? ana, mais: '&parte=salario');

    test('sem entrar, nada da equipe abre', () async {
      for (final caminho in [
        '/?aba=equipe&ver=perfil&pessoa_id=${ana.id}',
        '/equipe/atestado?id=1',
      ]) {
        final r = await painel.pedir(caminho);
        expect(r.status, isNot(HttpStatus.ok), reason: caminho);
        expect(r.corpo, isNot(contains('Ana Teste')));
      }
    });

    test('só o dono vê, com a senha de novo', () async {
      await painel.entrar('Dona Teste');
      expect(await perfil(ana), contains('Salário bruto e líquido'));
      final fechada = await salario();
      expect(fechada, contains('Digite sua senha de novo'));
      expect(fechada, isNot(contains('id="form-salario"')));

      final errada = await abrirSalario('senha-errada-9');
      expect(errada.queryParameters['erro'], contains('Senha errada'));
      expect(errada.queryParameters['parte'], 'salario');
      expect(await salario(), contains('Digite sua senha de novo'));
      expect(
        (await salvar({'bruto': '1900'})).queryParameters['erro'],
        contains('Digite a senha de novo'),
      );
      expect(await folha.salarios.daPessoa(ana.id!), isEmpty);

      final certa = await abrirSalario();
      expect(certa.queryParameters['pessoa_id'], '${ana.id}');
      expect(await painel.abrir('$certa'), contains('id="form-salario"'));
    });

    test(
      'outro administrador não vê nem grava, mesmo com a folha aberta',
      () async {
        await painel.entrar('Dona Teste');
        await abrirSalario();
        await salvar({'bruto': '1937,41'});
        await painel.entrar('Gerente Teste');
        for (final tela in [await perfil(ana), await salario()]) {
          expect(tela, isNot(contains('Salário')));
          expect(tela, isNot(contains('1.937')));
        }
        expect(
          (await abrirSalario()).queryParameters['erro'],
          'Só o dono abre a folha.',
        );
        for (final acao in ['salario', 'tirar-salario']) {
          final foi = await painel.mandar('equipe/$acao', {
            'pessoa_id': '${ana.id}',
            'bruto': '1',
            'desde': mesDeHoje.iso,
          });
          expect(
            foi.queryParameters['erro'],
            'Só o dono mexe na folha.',
            reason: acao,
          );
        }
        expect((await folha.salarios.daPessoa(ana.id!)).single.bruto, 1937.41);
      },
    );

    test('bruto e líquido, com o ganho pelos dias que foi', () async {
      await painel.entrar('Dona Teste');
      await abrirSalario();
      final foi = await salvar({
        'bruto': r'R$ 1.900,55',
        'liquido': '1700,10',
        'por_dia': '10,5',
      });
      expect(foi.queryParameters['ok'], 'Salário salvo.');
      expect('$foi', isNot(contains('900')));
      expect(noResumo(await salario(), 'Salário bruto'), contains('1.900,55'));

      await repos.presencas.marcar(
        {(pessoaId: ana.id!, dia: hoje): Presenca.foi},
        por: 'Teste',
        em: hoje,
      );
      final tela = await salario();
      expect(
        noResumo(tela, 'Salário bruto'),
        startsWith(r'R$ 1.911,05 R$ 1.900,55 do salário e R$ 10,50 por dia'),
      );
      expect(noResumo(tela, 'Salário líquido'), startsWith(r'R$ 1.710,60'));
      expect(noResumo(tela, 'Ganho por dia'), contains(r'1 dia de R$ 10,50'));
      // Os outros lugares da tela Equipe não mostram.
      for (final outra in ['pessoas', 'perfil', 'dias', 'celular']) {
        expect(
          await painel.abrir('/?aba=equipe&ver=$outra&pessoa_id=${ana.id}'),
          isNot(contains('1.900')),
          reason: outra,
        );
      }
    });

    test('nada é obrigatório: dá para anotar só um dos valores', () async {
      await painel.entrar('Dona Teste');
      await abrirSalario();
      expect(
        (await salvar({'liquido': '1700'})).queryParameters['ok'],
        isNotNull,
      );
      final tela = await salario();
      expect(noResumo(tela, 'Salário bruto'), contains('Falta'));
      expect(noResumo(tela, 'Salário líquido'), contains('1.700,00'));
      expect(
        (await salvar(const {})).queryParameters['erro'],
        'Preencha pelo menos um dos valores.',
      );
    });

    test('quem recebe só CLT não tem ganho por dia', () async {
      final elias = await repos.pessoas.salvar(
        PessoaEquipe(nome: 'Elias Teste', soClt: true),
      );
      await repos.presencas.marcar(
        {(pessoaId: elias.id!, dia: hoje): Presenca.foi},
        por: 'Teste',
        em: hoje,
      );
      await painel.entrar('Dona Teste');
      await abrirSalario();
      expect(await salario(elias), isNot(contains('name="por_dia"')));
      await salvar({'bruto': '1900', 'por_dia': '50'}, de: elias);
      final tela = await salario(elias);
      expect(noResumo(tela, 'Salário bruto'), startsWith(r'R$ 1.900,00'));
      expect(tela, contains('Recebe só CLT: sem ganho por dia'));
      expect(
        (await folha.salarios.daPessoa(elias.id!)).single.ganhoPorDia,
        isNull,
      );
    });

    test('valor errado não grava e não aparece no endereço', () async {
      await painel.entrar('Dona Teste');
      await abrirSalario();
      for (final (campos, erro) in <(Map<String, Object>, String)>[
        ({'bruto': 'mil e novecentos'}, 'Salário bruto: escreva só o número'),
        ({'bruto': '-1937'}, 'Salário bruto: deve ser maior que zero'),
        ({'liquido': '0'}, 'Salário líquido: deve ser maior que zero'),
        ({'por_dia': '1937193719371937'}, 'Ganho por dia: número grande'),
        (
          {'bruto': '1700', 'liquido': '1937'},
          'Salário líquido: não pode ser maior que o bruto.',
        ),
        ({'bruto': '1937', 'desde': ''}, 'a partir de que mês'),
        ({'bruto': '1937', 'desde': '1990-01'}, 'Confira o ano'),
      ]) {
        final foi = await salvar(campos);
        expect(foi.queryParameters['erro'], contains(erro), reason: '$campos');
        expect('$foi', isNot(contains('1937')), reason: '$campos');
        expect(foi.queryParameters['parte'], 'salario');
      }
      expect(await folha.salarios.daPessoa(ana.id!), isEmpty);

      final bento = await repos.pessoas.salvar(
        PessoaEquipe(nome: 'Bento Teste', vinculo: VinculoPessoa.diarista),
      );
      expect(
        (await salvar({'bruto': '1937'}, de: bento)).queryParameters['erro'],
        'O salário por mês é só de quem é fixo.',
      );
      expect(await perfil(bento), isNot(contains('Salário')));
    });

    test('trocar, tirar e fechar', () async {
      await painel.entrar('Dona Teste');
      await abrirSalario();
      final passado = mesDeHoje.anterior;
      await salvar({'bruto': '1800', 'desde': passado.iso});
      await salvar({'bruto': '1900'});
      expect(await salario(), contains('Salários anotados'));
      expect(
        noResumo(
          await perfil(ana, mes: passado, mais: '&parte=salario'),
          'Salário bruto',
        ),
        contains('1.800,00'),
      );
      final tirou = await painel.mandar('equipe/tirar-salario', {
        'pessoa_id': '${ana.id}',
        'mes': mesDeHoje.iso,
        'desde': mesDeHoje.iso,
      });
      expect(tirou.queryParameters['ok'], 'Salário tirado.');
      expect(noResumo(await salario(), 'Salário bruto'), contains('1.800,00'));

      final fechou = await painel.mandar('folha/fechar', {
        'pessoa_id': '${ana.id}',
        'mes': mesDeHoje.iso,
      });
      expect(fechou.queryParameters['ver'], 'perfil');
      expect(fechou.queryParameters['parte'], isNull);
      expect(await salario(), contains('Digite sua senha de novo'));
    });

    test('número de pessoa reaproveitado avisa de quem era', () async {
      await painel.entrar('Dona Teste');
      await abrirSalario();
      await salvar({'bruto': '1900'});
      await repos.pessoas.salvar(
        PessoaEquipe(id: ana.id, nome: 'Outra Pessoa'),
      );
      expect(
        await salario(),
        contains('Este salário foi anotado para Ana Teste'),
      );
    });

    test('nem o log de segurança nem o histórico têm valores', () async {
      await painel.entrar('Dona Teste');
      await abrirSalario();
      await salvar({'bruto': '1937,41', 'liquido': '1731,99'});
      final log = File(RegistroSeguranca.caminho).readAsStringSync();
      expect(log, contains('salario_salvo'));
      expect(log, contains('pessoa:${ana.id}'));
      for (final texto in [
        log,
        [for (final e in repos.auditoria.listar()) e.resumo].join('\n'),
      ]) {
        expect(texto, isNot(contains('1937')));
        expect(texto, isNot(contains('1731')));
      }
    });
  });

  test('sem o banco da folha, o perfil diz que o salário não abre', () async {
    repos = Repositorios.memoria();
    painel = await PainelDeTeste.ligarNaInternet(repos, dono: 'Dona Teste');
    addTearDown(painel.desligar);
    ana = await repos.pessoas.salvar(PessoaEquipe(nome: 'Ana Teste'));
    await painel.entrar('Dona Teste');
    expect(
      await perfil(ana, mais: '&parte=salario'),
      contains('O salário não abre neste servidor'),
    );
    expect(await perfil(ana), contains('Dias, faltas e atestados'));
  });
}
