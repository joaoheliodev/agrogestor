@Tags(['mysql'])
library;

import 'dart:io';

import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/folha_repository_mysql.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/aplicacao_insumo.dart';
import 'package:caderno_fazenda/models/aplicador.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/drone.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/aplicacao_service.dart';
import 'package:caderno_fazenda/services/dose_informada.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:test/test.dart';

/// Textos maliciosos ou grandes demais contra o MySQL de verdade.
///
/// Sem `DB_HOST`, pula. Cria os cadastros e as aplicações com marca própria e
/// apaga no fim. O teste da folha troca a tabela inteira: só com
/// `CADERNO_TESTE_PODE_APAGAR=sim` (nunca no banco da fazenda).
void main() {
  final amb = Platform.environment;
  final temBanco = (amb['DB_HOST'] ?? '').isNotEmpty;
  final podeApagar = amb['CADERNO_TESTE_PODE_APAGAR'] == 'sim';

  group(
    'MySQL com textos de usuário',
    skip: temBanco ? null : 'sem DB_HOST',
    () {
      late ConexaoMysql banco;
      late Repositorios repos;
      late Talhao talhao;
      late Aplicador drone;
      late Insumo insumo;
      final areasCriadas = <int>[];

      setUpAll(() async {
        banco = await ConexaoMysql.abrir(ConfiguracaoBanco.doAmbiente());
        repos = Repositorios.mysql(banco);
        final marca = 'Teste ${DateTime.now().microsecondsSinceEpoch}';
        final area = await repos.areas.salvar(Area(nome: marca));
        areasCriadas.add(area.id!);
        talhao = await repos.talhoes.salvar(
          Talhao(area: area, nome: marca, hectares: 2.8),
        );
        drone = await repos.aplicadores.salvar(
          Drone(modelo: marca, capacidadeMaximaL: 70, capacidadeMaximaKg: 70),
        );
        insumo = await repos.insumos.salvar(
          Insumo(nome: marca, tipo: 'Fungicida'),
        );
      });
      tearDownAll(() async {
        await repos.talhoes.remover(talhao.id!);
        await repos.aplicadores.remover(drone.id!);
        await repos.insumos.remover(insumo.id!);
        for (final id in areasCriadas) {
          await repos.areas.remover(id);
        }
        await banco.fechar();
      });

      const maliciosos = [
        "Robert'); DROP TABLE area;--",
        r"barra \' aspas",
        r'termina com barra \',
        '"aspas duplas"',
        '%_curinga%',
        'emoji 🌱☕🚜',
        'ção ñ ü ß',
        'NUL\u0000no meio',
        ':nome :id',
      ];
      for (final nome in maliciosos) {
        test('área "$nome" grava e volta igual', () async {
          final marca = '${DateTime.now().microsecondsSinceEpoch % 100000}';
          final salva = await repos.areas.salvar(Area(nome: '$nome $marca'));
          areasCriadas.add(salva.id!);
          final lida = await repos.areas.buscarPorId(salva.id!);
          expect(lida!.nome, '${nome.replaceAll('\u0000', '')} $marca');
          // A tabela continua lá.
          expect(await repos.areas.listarTodos(), isNotEmpty);
        });
      }

      test('nome com dois espaços acha o cadastro que já existe', () async {
        final marca = 'Dois ${DateTime.now().microsecondsSinceEpoch}';
        final digitado = '  ${marca.replaceFirst(' ', '   ')} ';
        final area = await repos.areas.salvar(Area(nome: marca));
        areasCriadas.add(area.id!);
        final outroTalhao = await repos.talhoes.salvar(
          Talhao(area: talhao.area, nome: marca, hectares: 1),
        );
        final servico = await repos.operacoes.salvar(
          Operacao(descricao: marca),
        );
        final pessoa = await repos.pessoas.salvar(PessoaEquipe(nome: marca));

        expect((await repos.areas.buscarPorNome(digitado))?.id, area.id);
        expect(
          (await repos.talhoes.buscarPorAreaENome(
            talhao.area.id!,
            digitado,
          ))?.id,
          outroTalhao.id,
        );
        expect(
          (await repos.operacoes.buscarPorDescricao(digitado))?.id,
          servico.id,
        );
        expect((await repos.pessoas.buscarPorNome(digitado))?.id, pessoa.id);

        await repos.talhoes.remover(outroTalhao.id!);
        await repos.operacoes.remover(servico.id!);
        await banco.usar(
          'limpar pessoa do teste',
          (c) => c.execute(
            'DELETE FROM pessoa_equipe WHERE id_pessoa_equipe = :id',
            {'id': pessoa.id},
          ),
        );
      });

      test('nome maior que a coluna é recusado com frase, não "Erro de persistência"', () async {
        Object? erro;
        try {
          final a = await repos.areas.salvar(Area(nome: 'A' * 101));
          areasCriadas.add(a.id!);
        } on SystemAgroException catch (e) {
          erro = e;
        }
        expect(erro, isA<SystemAgroException>());
        expect(erro, isNot(isA<PersistenciaException>()));
      });

      test(
        'o servidor está em modo estrito (não corta texto calado)',
        () async {
          final modo = await banco.usar('sql_mode', (c) async {
            final r = await c.execute('SELECT @@SESSION.sql_mode');
            return r.rows.first.colAt(0) ?? '';
          });
          expect(modo, contains('STRICT_TRANS_TABLES'));
        },
      );

      Future<Object?> registrar({String? obs, double? chuva}) async {
        final op = (await repos.operacoes.listarTodos()).first;
        try {
          final r =
              await AplicacaoService(
                repos.operacoes,
                repos.aplicadores,
                repos.talhoes,
                repos.insumos,
                repos.aplicacoes,
                ParametrosOperacionais(toleranciaSobredosePercentual: 10),
              ).registrar(
                data: DateTime(2026, 12, 1),
                operacaoId: op.id!,
                aplicadorId: drone.id!,
                talhaoIds: [talhao.id!],
                doses: [
                  DoseInformada(
                    insumoId: insumo.id!,
                    dosePrevista: 1,
                    unidade: 'L/ha',
                  ),
                ],
                taxaLitrosPorHa: 20,
                horasAteChuva: chuva,
                observacao: obs,
              );
          await repos.aplicacoes.remover(r.aplicacao.id!);
          return r;
        } on SystemAgroException catch (e) {
          return e;
        }
      }

      test('dose de 0,4 mL/ha volta inteira do banco', () async {
        final op = (await repos.operacoes.listarTodos()).first;
        final r =
            await AplicacaoService(
              repos.operacoes,
              repos.aplicadores,
              repos.talhoes,
              repos.insumos,
              repos.aplicacoes,
              ParametrosOperacionais(toleranciaSobredosePercentual: 10),
            ).registrar(
              data: DateTime(2026, 12, 2),
              operacaoId: op.id!,
              aplicadorId: drone.id!,
              talhaoIds: [talhao.id!],
              doses: [
                DoseInformada(
                  insumoId: insumo.id!,
                  dosePrevista: 0.4,
                  doseRealizada: 0.425,
                  unidade: 'mL/ha',
                ),
              ],
              taxaLitrosPorHa: 20,
              confirmado: true,
            );
        final id = r.aplicacao.id!;
        try {
          final lida = (await repos.aplicacoes.buscarPorId(id))!.insumos.single;
          expect(lida.dosePrevista, 0.0004);
          expect(lida.doseRealizada, 0.000425);
          expect(
            (await repos.aplicacoes.listarTodos()).map((a) => a.id),
            contains(id),
          );
        } finally {
          await repos.aplicacoes.remover(id);
        }
      });

      test('dose que já está como zero no banco não fecha as telas', () async {
        final op = (await repos.operacoes.listarTodos()).first;
        final aplicacao = Aplicacao(
          data: DateTime(2026, 12, 3),
          operacao: op,
          aplicador: drone,
          talhoes: [talhao],
          insumos: [
            AplicacaoInsumo(
              insumo: insumo,
              unidade: UnidadeDose.litrosPorHectare,
              dosePrevista: 0.3,
              doseRealizada: 0,
            ),
          ],
        );
        await repos.aplicacoes.salvar(aplicacao);
        final id = aplicacao.id!;
        try {
          await banco.usar(
            'dose zero',
            (c) => c.execute(
              'UPDATE aplicacao_insumo SET dose_prevista = 0 '
              'WHERE id_aplicacao = :id',
              {'id': id},
            ),
          );
          final lida = (await repos.aplicacoes.buscarPorId(id))!;
          expect(lida.insumos.single.dosePrevista, 0.001);
          expect(
            (await repos.aplicacoes.listarTodos()).map((a) => a.id),
            contains(id),
          );
        } finally {
          await repos.aplicacoes.remover(id);
        }
      });

      test('observação de 255 letras cabe', () async {
        expect(
          await registrar(obs: 'x' * 255),
          isNot(isA<SystemAgroException>()),
        );
      });
      test('observação de 300 letras é recusada com frase (P6)', () async {
        final r = await registrar(obs: 'x' * 300);
        expect(r, isA<DadoInvalidoException>());
        expect(r.toString(), contains('255'));
      });
      test('chuva de 10.000 h é recusada com frase (P9)', () async {
        final r = await registrar(chuva: 10000);
        expect(r, isA<DadoInvalidoException>());
        expect(r.toString(), contains('9999'));
      });
    },
  );

  test(
    'folha com o mesmo funcionário duas vezes no mês é barrada antes do '
    'MySQL, com o nome de quem repetiu (P16)',
    skip: !temBanco || (amb['DB_FOLHA_USER'] ?? '').isEmpty || !podeApagar
        ? 'precisa de DB_HOST, DB_FOLHA_* e CADERNO_TESTE_PODE_APAGAR=sim'
        : null,
    () async {
      final inicio = await abrirRepositorioDaFolha(tentarMysql: true);
      try {
        const jan = Competencia(2026, 1);
        Object? erro;
        try {
          await inicio.repositorio.gravar(
            DadosFolha(
              lancamentos: const [
                LancamentoFolha(mes: jan, funcionario: 'Fulano', liquido: 1),
                LancamentoFolha(mes: jan, funcionario: 'Fulano', liquido: 2),
              ],
            ),
          );
        } on SystemAgroException catch (e) {
          erro = e;
        }
        expect(erro, isA<DadoInvalidoException>());
        expect(erro.toString(), contains('Fulano duas vezes'));
      } finally {
        await inicio.repositorio.gravar(DadosFolha());
        await inicio.conexao?.fechar();
      }
    },
  );
}
