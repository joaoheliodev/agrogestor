@Tags(['mysql'])
library;

import 'dart:io';
import 'dart:math';

import 'package:caderno_fazenda/equipe/atestado.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import 'regras_do_perfil.dart';

/// As mesmas regras da memória num MySQL de verdade. O banco guarda o que os
/// outros testes gravaram, então cada um usa um ano só dele.
void main() {
  final amb = Platform.environment;
  final pode =
      (amb['DB_HOST'] ?? '').isNotEmpty &&
      amb['CADERNO_TESTE_PODE_APAGAR'] == 'sim';
  final sorteio = Random();
  String sufixo() => ' ${DateTime.now().microsecondsSinceEpoch}';

  group(
    'perfil no MySQL',
    skip: pode ? null : 'precisa de DB_HOST e CADERNO_TESTE_PODE_APAGAR=sim',
    () {
      late ConexaoMysql banco;

      setUpAll(() async {
        banco = await ConexaoMysql.abrir(ConfiguracaoBanco.doAmbiente());
      });
      tearDownAll(() => banco.fechar());

      regrasDoPerfil(
        novos: () => Repositorios.mysql(banco),
        ano: () async => 2100 + sorteio.nextInt(7000),
        sufixo: sufixo,
      );

      test('o histórico não guarda os dias nem a observação', () async {
        final repos = Repositorios.mysql(banco);
        final ana = await repos.pessoas.salvar(
          PessoaEquipe(
            nome: 'Ana${sufixo()}',
            vinculo: VinculoPessoa.diarista,
            valorDiaria: 123.45,
            observacao: 'Observação inventada',
          ),
        );
        final a = Atestado(
          pessoaId: ana.id!,
          de: DateTime(2026, 6, 1),
          ate: DateTime(2026, 6, 3),
          observacao: 'Consulta inventada',
          por: 'Secretária',
          em: DateTime(2026, 6, 4),
        );
        await repos.atestados.guardar(a);
        await repos.atestados.remover(a, por: 'Secretária');
        final linhas = await banco.usar('ler o histórico', (c) async {
          final r = await c.execute(
            'SELECT * FROM historico_alteracoes '
            "WHERE tabela_afetada = 'atestado' AND chave_registro = '${a.id}'",
          );
          return [for (final l in r.rows) l.assoc()];
        });
        expect(linhas, hasLength(1));
        expect(linhas.single['acao'], 'DELETE');
        expect('$linhas', isNot(contains('inventada')));
        expect('${linhas.single['dados_anteriores']}', isNot(contains('2026')));
      });
    },
  );
}
