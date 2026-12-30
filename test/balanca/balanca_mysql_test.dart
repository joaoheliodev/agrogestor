@Tags(['mysql'])
library;

import 'dart:io';
import 'dart:math';

import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/balanca/previa_balanca.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';
import 'package:test/test.dart';

import '../colheita/regras_da_colheita.dart' show recusa;
import 'cenario_balanca.dart';
import 'regras_da_balanca.dart';

/// As mesmas regras da memória num MySQL de verdade, e o que só acontece nele:
/// a conexão que cai no meio, duas gravações ao mesmo tempo e o arquivo
/// grande. O banco guarda o que os outros testes gravaram, então cada um usa
/// um ano só dele.
void main() {
  final amb = Platform.environment;
  final pode =
      (amb['DB_HOST'] ?? '').isNotEmpty &&
      amb['CADERNO_TESTE_PODE_APAGAR'] == 'sim';
  final sorteio = Random();
  String sufixo() => ' ${DateTime.now().microsecondsSinceEpoch}';

  group(
    'balança no MySQL',
    skip: pode ? null : 'precisa de DB_HOST e CADERNO_TESTE_PODE_APAGAR=sim',
    () {
      late ConexaoMysql banco;

      setUpAll(() async {
        banco = await ConexaoMysql.abrir(ConfiguracaoBanco.doAmbiente());
      });
      tearDownAll(() => banco.fechar());

      Future<int> anoSemColheita() async {
        while (true) {
          final ano = 2100 + sorteio.nextInt(7000);
          final doAno = FiltroColheita(
            de: DateTime(ano),
            ate: DateTime(ano, 12, 31),
          );
          final colheita = Repositorios.mysql(banco).colheita;
          if (await colheita.contarLancamentos(doAno) == 0) {
            return ano;
          }
        }
      }

      Future<CenarioBalanca> cenario([Repositorios? repos]) async =>
          CenarioBalanca.criar(
            repos ?? Repositorios.mysql(banco),
            ano: await anoSemColheita(),
            sufixo: sufixo(),
          );

      regrasDaBalanca(
        novos: () => Repositorios.mysql(banco),
        ano: anoSemColheita,
        sufixo: sufixo,
      );

      /// Tudo o que guardar um arquivo grava.
      Future<List<int>> quantasLinhas() => banco.usar('contar', (c) async {
        final linhas = <int>[];
        for (final tabela in [
          'importacao_balanca',
          'pesagem_balanca',
          'balanca_pessoa',
          'balanca_talhao',
          'pessoa_equipe',
          'servico',
          'servico_talhao',
          'servico_pessoa',
        ]) {
          final r = await c.execute('SELECT COUNT(*) FROM $tabela');
          linhas.add(inteiro(r.rows.first.colAt(0)));
        }
        return linhas;
      });

      for (final (como, surpresa) in <(String, Future<void> Function())>[
        ('dá erro', () async => throw StateError('surpresa')),
        (
          'a conexão cai',
          () async {
            final id = await banco.usar('ver a conexão', (c) async {
              final r = await c.execute('SELECT CONNECTION_ID()');
              return inteiro(r.rows.first.colAt(0));
            });
            final outra = await ConexaoMysql.abrir(
              ConfiguracaoBanco.doAmbiente(),
            );
            await outra.usar('derrubar', (c) => c.execute('KILL $id'));
            await outra.fechar();
          },
        ),
      ]) {
        test('se $como no último dia, nada do arquivo fica', () async {
          final c = await cenario();
          final comSurpresa = CenarioBalanca.com(
            c,
            _comSurpresa(banco, naVez: 6, surpresa: surpresa),
          );
          final escolhas = await c.respostas(
            c.exemplo,
            pessoas: {'Fulano': QuemE.nova(c.nomeNovo('Novo'))},
          );
          final antes = await quantasLinhas();

          await expectLater(
            comSurpresa.guardar(c.exemplo, escolhas),
            throwsA(isA<PersistenciaException>()),
          );

          expect(await quantasLinhas(), antes);
          expect(await c.repos.colheita.contarLancamentos(c.noAno), 0);
          // E dá para tentar de novo, do mesmo jeito.
          final guardado = await c.guardar(c.exemplo, escolhas);
          expect(guardado.importacao.soma.alqueires, 131.7);
        });
      }

      test('duas pessoas guardando o mesmo arquivo: só uma consegue', () async {
        final c = await cenario();
        final outroBanco = await ConexaoMysql.abrir(
          ConfiguracaoBanco.doAmbiente(),
        );
        addTearDown(outroBanco.fechar);
        final outra = CenarioBalanca.com(c, Repositorios.mysql(outroBanco));
        final escolhas = await c.respostas(c.exemplo);

        Future<Object> tentar(CenarioBalanca quem) async {
          try {
            return await quem.guardar(c.exemplo, escolhas);
          } on DadoInvalidoException catch (e) {
            return e;
          }
        }

        final fim = await Future.wait([tentar(c), tentar(outra)]);

        expect(fim.whereType<DadoInvalidoException>(), hasLength(1));
        final total = await c.repos.colheita.total(c.noAno);
        expect((total.quilos, total.alqueires), (3968.0, 131.7));
      });

      test('nome com aspa, dois-pontos, barra e emoji volta igual', () async {
        final c = await cenario();
        final nomes = [
          "Zé d'Água",
          'Tião "Preto" :id',
          r'Barra \ invertida',
          'João 🙂',
          'joão 🙂',
          "x'); DROP TABLE servico; --",
        ];
        final modelo = c.exemplo.pesagens.first;
        final arquivo = ArquivoBalanca(
          pesagens: [
            for (final (i, nome) in nomes.indexed)
              c.mudar(
                modelo,
                linha: i + 1,
                numero: 500 + i,
                codigo: ':$i',
                nome: nome,
                usuario: 'Usuario 3${c.sufixo}',
                talhao: "MORRO '12' :t",
              ),
          ],
          recusadas: const [],
        );
        final pessoas = c.pessoas.values.toList();
        EscolhasDaBalanca escolhas([String? visto]) => EscolhasDaBalanca(
          operacaoId: c.manual.id,
          pessoas: {
            for (final (i, p) in arquivo.pesagens.indexed)
              p.pessoa: QuemE.daEquipe(pessoas[i].id!),
          },
          talhoes: {arquivo.pesagens.first.talhao: c.talhoes['Usuario 3']!.id},
          visto: visto,
        );
        final visto = (await c.balanca.previa(arquivo, escolhas())).visto;
        final guardado = await c.guardar(arquivo, escolhas(visto));

        final aberto = await c.abrir(guardado.importacao.id!);
        expect([for (final p in aberto.pesagens) p.pesagem.nomePessoa], nomes);
        final ligadas = await c.repos.balanca.pessoasLigadas();
        for (final (i, p) in arquivo.pesagens.indexed) {
          expect(ligadas[p.pessoa], pessoas[i].id);
        }
        await c.corrigir(
          aberto.importacao.id!,
          [500],
          naConta: false,
          motivo: r"d'Água :motivo \ 🙂",
        );
        expect(
          (await c.pesagem(aberto.importacao.id!, 500)).motivo,
          r"d'Água :motivo \ 🙂",
        );
      });

      test('talhão que saiu do cadastro pede outro para voltar', () async {
        final c = await cenario();
        final id = (await c.guardar()).importacao.id!;
        final baixo = c.talhoes['Usuario 5']!;
        await c.corrigir(id, [109], naConta: false);
        expect(await c.repos.talhoes.remover(baixo.id!), isTrue);

        expect((await c.pesagem(id, 109)).talhaoId, isNull);
        await expectLater(
          c.corrigir(id, [109], naConta: true),
          recusa('escolha um da lista'),
        );
        await c.corrigir(
          id,
          [109],
          naConta: true,
          talhao: c.talhoes['Usuario 4'],
        );
        final total = await c.repos.colheita.total(c.noAno);
        expect(total.alqueires, 131.7);
        // E o nome da balança volta a ser perguntado.
        final ligados = await c.repos.balanca.talhoesLigados();
        expect(ligados.values, isNot(contains(baixo.id)));
      });

      test('arquivo de muitas pesagens entra inteiro', () async {
        final c = await cenario();
        // Passa de dois lotes de gravação.
        final arquivo = c.arquivo([
          for (var i = 0; i < 1100; i++)
            (
              dia: 1 + i % 19,
              numero: 1000 + i,
              quilos: 1.5,
              peso: 30 + (i % 3),
            ),
        ]);
        final guardado = await c.guardar(arquivo);
        expect(guardado.importacao.soma.pesagens, 1100);
        expect(guardado.importacao.soma.quilos, 1650);
        expect((await c.balanca.previa(arquivo)).jaGuardadas, 1100);
        final id = guardado.importacao.id!;
        await c.corrigir(id, [
          for (var i = 0; i < 1100; i++) 1000 + i,
        ], pessoa: c.pessoas['Sicrano']);
        final total = await c.repos.colheita.porPessoa(c.noAno);
        expect(total.keys, [c.pessoas['Sicrano']!.id]);
        await c.desfazer(id);
        expect(await c.repos.colheita.contarLancamentos(c.noAno), 0);
      });

      test('contas iguais às da memória, com números sorteados', () async {
        final naMemoria = await CenarioBalanca.criar(
          Repositorios.memoria(),
          ano: await anoSemColheita(),
        );
        final noMysql = await CenarioBalanca.criar(
          Repositorios.mysql(banco),
          ano: naMemoria.ano,
          sufixo: sufixo(),
        );
        final pesagens = [
          for (var i = 0; i < 200; i++)
            (
              modelo: sorteio.nextInt(16),
              dia: 1 + sorteio.nextInt(6),
              quilos: (1 + sorteio.nextInt(60000)) / 100,
              peso: (100 + sorteio.nextInt(6000)) / 100,
            ),
        ];
        final sorteadas = [
          for (var i = 0; i < 12; i++)
            (
              numeros: [for (var j = 0; j < 15; j++) sorteio.nextInt(200)],
              pessoa: sorteio.nextInt(7),
              talhao: sorteio.nextInt(5),
              oQue: sorteio.nextInt(5),
              peso: (100 + sorteio.nextInt(6000)) / 100,
            ),
        ];

        Future<Object> contas(CenarioBalanca c) async {
          await c.medida(c.talhoes['Usuario 3']!, peso: 30, valor: 31.37);
          await c.medida(c.talhoes['Usuario 12']!, valor: 27.03);
          final arquivo = ArquivoBalanca(
            pesagens: [
              for (final (i, p) in pesagens.indexed)
                c.mudar(
                  c.exemplo.pesagens[p.modelo],
                  linha: i + 1,
                  numero: i,
                  quando: DateTime(c.ano, 8, p.dia, 6, i),
                  liquido: p.quilos,
                  peso: p.peso,
                ),
            ],
            recusadas: const [],
          );
          final id = (await c.guardar(
            arquivo,
            await c.respostas(arquivo, conferi: true),
          )).importacao.id!;
          for (final s in sorteadas) {
            try {
              await c.corrigir(
                id,
                s.numeros,
                pessoa: s.oQue == 0
                    ? c.pessoas.values.elementAt(s.pessoa)
                    : null,
                talhao: s.oQue == 1
                    ? c.talhoes.values.elementAt(s.talhao)
                    : null,
                peso: s.oQue == 4 ? s.peso : null,
                naConta: switch (s.oQue) {
                  2 => true,
                  3 => false,
                  _ => null,
                },
                confirmado: true,
              );
            } on DadoInvalidoException {
              // Pôr na conta o que já está nela, por exemplo.
            }
          }
          final linhas = await c.repos.colheita.linhas(c.noAno);
          final quem = {
            for (final MapEntry(key: nome, value: p) in c.pessoas.entries)
              p.id!: nome,
          };
          final onde = {
            for (final MapEntry(key: nome, value: t) in c.talhoes.entries)
              t.id!: nome,
          };
          final soma = (await c.repos.balanca.buscar(id))!.soma;
          final total = await c.repos.colheita.total(c.noAno);
          expect(
            (total.quilos, total.alqueires),
            (soma.quilos, soma.alqueires),
          );
          return [
            [soma, total.valor],
            [
              for (final l in linhas)
                '${l.data.day} ${quem[l.producao.pessoaId]} '
                    '${onde[l.talhaoId]} ${l.producao.pesoKg} '
                    '${l.producao.quantidade} ${l.producao.pesoAlqueireKg} '
                    '${l.producao.valor}',
            ]..sort(),
          ];
        }

        expect(await contas(noMysql), await contas(naMemoria));
      });
    },
  );
}

/// Os repositórios do MySQL com uma [surpresa] antes de gravar o serviço da
/// vez [naVez].
Repositorios _comSurpresa(
  ConexaoMysql banco, {
  required int naVez,
  required Future<void> Function() surpresa,
}) {
  final r = Repositorios.mysql(banco);
  return Repositorios(
    origem: r.origem,
    persistente: true,
    areas: r.areas,
    talhoes: r.talhoes,
    insumos: r.insumos,
    operacoes: r.operacoes,
    aplicadores: r.aplicadores,
    aplicacoes: r.aplicacoes,
    pessoas: r.pessoas,
    servicos: _ServicosComSurpresa(
      banco,
      operacoes: r.operacoes,
      naVez: naVez,
      surpresa: surpresa,
    ),
    colheita: r.colheita,
    balanca: r.balanca,
    banco: banco,
  );
}

class _ServicosComSurpresa extends ServicoRepositoryMysql {
  final int naVez;
  final Future<void> Function() surpresa;
  int _vez = 0;

  _ServicosComSurpresa(
    super.banco, {
    required super.operacoes,
    required this.naVez,
    required this.surpresa,
  });

  @override
  Future<Servico> salvar(Servico servico) async {
    _vez++;
    if (_vez == naVez) {
      await surpresa();
    }
    return super.salvar(servico);
  }
}
