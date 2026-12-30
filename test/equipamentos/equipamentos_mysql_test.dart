@Tags(['mysql'])
library;

import 'dart:io';

import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import 'regras_dos_equipamentos.dart';

/// As mesmas regras da memória num MySQL de verdade.
void main() {
  final amb = Platform.environment;
  final pode =
      (amb['DB_HOST'] ?? '').isNotEmpty &&
      amb['CADERNO_TESTE_PODE_APAGAR'] == 'sim';
  String sufixo() => ' ${DateTime.now().microsecondsSinceEpoch}';

  group(
    'vários equipamentos no MySQL',
    skip: pode ? null : 'precisa de DB_HOST e CADERNO_TESTE_PODE_APAGAR=sim',
    () {
      late ConexaoMysql banco;

      setUpAll(() async {
        banco = await ConexaoMysql.abrir(ConfiguracaoBanco.doAmbiente());
      });
      tearDownAll(() => banco.fechar());

      regrasDosEquipamentos(
        novos: () => Repositorios.mysql(banco),
        sufixo: sufixo,
      );

      // A versão do site de antes desta tabela não sabe dela.
      test('a versão antiga consegue excluir a aplicação dividida', () async {
        final c = await CenarioEquipamentos.criar(
          Repositorios.mysql(banco),
          sufixo: sufixo(),
        );
        final r = await c.tratorEDrone();
        await banco.usar('excluir como antes', (conexao) async {
          for (final tabela in [
            'aplicacao_insumo',
            'aplicacao_talhao',
            'aplicacao',
          ]) {
            await conexao.execute(
              'DELETE FROM $tabela WHERE id_aplicacao = :id',
              {'id': r.aplicacao.id},
            );
          }
        });
        expect(await c.ler(r), isNull);
      });
    },
  );
}
