@Tags(['mysql'])
library;

import 'dart:io';

import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import 'cenario_preco.dart';
import 'regras_do_preco.dart';

/// As mesmas regras da memória num MySQL de verdade, e o que só acontece nele.
void main() {
  final amb = Platform.environment;
  final pode =
      (amb['DB_HOST'] ?? '').isNotEmpty &&
      amb['CADERNO_TESTE_PODE_APAGAR'] == 'sim';
  String sufixo() => ' ${DateTime.now().microsecondsSinceEpoch}';

  group(
    'preço dos produtos no MySQL',
    skip: pode ? null : 'precisa de DB_HOST e CADERNO_TESTE_PODE_APAGAR=sim',
    () {
      late ConexaoMysql banco;

      setUpAll(() async {
        banco = await ConexaoMysql.abrir(ConfiguracaoBanco.doAmbiente());
      });
      tearDownAll(() => banco.fechar());

      regrasDoPreco(novos: () => Repositorios.mysql(banco), sufixo: sufixo);

      test('o Histórico diz quem mudou e para quanto', () async {
        final repos = Repositorios.mysql(banco);
        final fazenda = await CenarioPreco.criar(repos, sufixo: sufixo());
        final id = fazenda.adubo.id!;
        final nome = fazenda.adubo.nome;
        final produto = (insumoId: id, unidade: quilos);
        for (final preco in [2.5, null]) {
          await repos.precos.salvar(
            {produto: preco},
            nomes: {id: nome},
            por: 'Secretária Teste',
          );
        }
        final eventos = [
          for (final e
              in await repos.leitorConsultaMysql!.lerHistoricoAlteracoes())
            if (e.tabela == 'preco_insumo' && e.chaveRegistro == '$id')
              (e.acao, e.origem, e.resumo),
        ];
        expect(eventos, [
          (
            'EXCLUSÃO',
            'Secretária Teste',
            'Preço do produto nº $id: $nome, por quilo',
          ),
          (
            'ALTERAÇÃO',
            'Secretária Teste',
            'Preço do produto nº $id: $nome, por quilo, R\$ 2,50',
          ),
        ]);
      });

      test('o preço não impede de excluir o produto, e sai com ele', () async {
        final repos = Repositorios.mysql(banco);
        final fazenda = await CenarioPreco.criar(repos, sufixo: sufixo());
        final id = fazenda.novo.id!;
        await repos.precos.salvar(
          {(insumoId: id, unidade: litros): 10},
          nomes: {id: fazenda.novo.nome},
          por: 'Secretária Teste',
        );
        await repos.insumos.remover(id);
        expect(
          (await repos.precos.listar()).keys.where((p) => p.insumoId == id),
          isEmpty,
        );
      });
    },
  );
}
