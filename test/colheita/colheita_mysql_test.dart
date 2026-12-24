@Tags(['mysql'])
library;

import 'dart:io';
import 'dart:math';

import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import 'cenario_colheita.dart';
import 'regras_da_colheita.dart';

/// As mesmas regras da memória num MySQL de verdade, e as contas dos dois
/// comparadas com números sorteados. O banco guarda o que os outros testes
/// gravaram, então cada um usa um ano só dele.
void main() {
  final amb = Platform.environment;
  final pode =
      (amb['DB_HOST'] ?? '').isNotEmpty &&
      amb['CADERNO_TESTE_PODE_APAGAR'] == 'sim';
  final sorteio = Random();
  String sufixo() => ' ${DateTime.now().microsecondsSinceEpoch}';

  group(
    'colheita no MySQL',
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

      regrasDaColheita(
        novos: () => Repositorios.mysql(banco),
        ano: anoSemColheita,
        sufixo: sufixo,
      );

      test(
        'serviço de colheita que contava em medidas abre em alqueires',
        () async {
          // Como ficou no banco de antes: o colheita.sql não troca a medida,
          // para a versão antiga do site continuar abrindo.
          final repos = Repositorios.mysql(banco);
          Future<Operacao> antiga(String categoria) => repos.operacoes.salvar(
            Operacao(
              descricao: '$categoria antiga${sufixo()}',
              categoria: categoria,
              usaInsumo: false,
              equipamento: UsoEquipamento.nao,
              unidadeProducao: 'medidas',
            ),
          );
          final colheita = await antiga('Colheita');
          final outra = await antiga('Outros');
          expect(
            (await repos.operacoes.buscarPorId(colheita.id!))!.unidadeProducao,
            unidadeColheita,
          );
          expect(
            (await repos.operacoes.buscarPorId(outra.id!))!.unidadeProducao,
            'medidas',
          );
        },
      );

      test('soma igual à da memória, com números quebrados', () async {
        final a = await anoSemColheita();
        final lados = [
          await CenarioColheita.criar(Repositorios.memoria(), ano: a),
          await CenarioColheita.criar(
            Repositorios.mysql(banco),
            ano: a,
            sufixo: sufixo(),
          ),
        ];
        for (var rodada = 0; rodada < 40; rodada++) {
          final dia = 1 + sorteio.nextInt(28);
          final noMorro = sorteio.nextBool();
          final emQuilos = sorteio.nextBool();
          final peso = (1500 + sorteio.nextInt(4500)) / 100;
          final valor = (500 + sorteio.nextInt(19500)) / 100;
          final quanto = [
            for (var i = 0; i < 3; i++) (1 + sorteio.nextInt(80000)) / 100,
          ];
          for (final c in lados) {
            final talhao = noMorro ? c.morro : c.baixada;
            if (rodada % 4 == 0) {
              await c.repos.colheita.salvarMedidas([
                MedidaAlqueire(
                  talhaoId: talhao.id!,
                  valeDesde: c.dia(6, dia),
                  pesoKg: rodada % 8 == 0 ? peso : null,
                  valor: valor,
                ),
              ]);
            }
            await c.lancar(
              {c.ana: quanto[0], c.bento: quanto[1], c.cida: quanto[2]},
              data: c.dia(6, dia),
              talhao: talhao,
              emQuilos: emQuilos,
              confirmado: true,
            );
          }
        }
        List<Object?> retrato(TotalColheita t) => [
          t.pessoas,
          t.dias,
          t.alqueires,
          t.quilos,
          t.valor,
          t.semPeso,
          t.semValor,
        ];
        final contas = [
          for (final c in lados)
            {
              'total': retrato(
                await c.repos.colheita.total(
                  FiltroColheita(de: c.dia(1, 1), ate: c.dia(12, 31)),
                ),
              ),
              for (final p in [c.ana, c.bento, c.cida])
                p.nome.split(' ').first: [
                  for (final d in (await c.colheita.conta(p.id!)).dias)
                    [d.data, d.alqueires, d.valor],
                ],
            },
        ];
        expect(contas[1], contas[0]);
      });
    },
  );
}
