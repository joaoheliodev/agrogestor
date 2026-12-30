@Tags(['mysql'])
library;

import 'dart:io';

import 'package:caderno_fazenda/exceptions/exclusao_negada_exception.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_correcoes.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_repository.dart';
import 'package:test/test.dart';

import 'cenario_galpao.dart';
import 'regras_da_contagem.dart';

/// As mesmas regras da memória num MySQL de verdade, e o que só acontece nele.
void main() {
  final amb = Platform.environment;
  final pode =
      (amb['DB_HOST'] ?? '').isNotEmpty &&
      amb['CADERNO_TESTE_PODE_APAGAR'] == 'sim';
  String sufixo() => ' ${DateTime.now().microsecondsSinceEpoch}';

  group(
    'contagem do galpão no MySQL',
    skip: pode ? null : 'precisa de DB_HOST e CADERNO_TESTE_PODE_APAGAR=sim',
    () {
      late ConexaoMysql banco;

      setUpAll(() async {
        banco = await ConexaoMysql.abrir(ConfiguracaoBanco.doAmbiente());
      });
      tearDownAll(() => banco.fechar());

      Future<CenarioGalpao> cenario() =>
          CenarioGalpao.criar(Repositorios.mysql(banco), sufixo: sufixo());

      regrasDaContagem(novos: () => Repositorios.mysql(banco), sufixo: sufixo);

      test('o Histórico diz quem contou e quem desfez', () async {
        final galpao = await cenario();
        final nome = galpao.fungicida.nome;
        final id = (await galpao.contou(37.5)).contagem.id!;
        await galpao.contagem.desfazer(
          id,
          insumoId: galpao.fungicida.id!,
          por: 'Outra Pessoa',
        );
        final eventos = [
          for (final e
              in await galpao.repos.leitorConsultaMysql!
                  .lerHistoricoAlteracoes())
            if (e.tabela == 'contagem_galpao' && e.chaveRegistro == '$id')
              (e.acao, e.origem, e.resumo.contains('$nome, 37,5 L em')),
        ];
        expect(eventos, [
          ('EXCLUSÃO', 'Outra Pessoa', true),
          ('CADASTRO', 'Secretária Teste', true),
        ]);
      });

      test('duas pessoas contando ao mesmo tempo: guarda as duas', () async {
        final galpao = await cenario();
        await Future.wait([galpao.contou(10), galpao.contou(12)]);
        final contagens = await galpao.contagens();
        expect(contagens, hasLength(2));
        expect(
          await galpao.saldo(),
          contagens.first.contagem.quantidade,
          reason: 'vale a última',
        );
      });

      test('produto que o estoque conta não é excluído', () async {
        final galpao = await cenario();
        await galpao.entrou(5, no: 1);
        final correcoes = AcoesCorrecoes(
          galpao.repos,
          parametros: parametrosPadraoFazenda,
        );
        await expectLater(
          correcoes.excluir({
            'tipo': ['insumo'],
            'id': ['${galpao.fungicida.id}'],
          }),
          throwsA(isA<ExclusaoNegadaException>()),
        );
        await correcoes.excluir({
          'tipo': ['insumo'],
          'id': ['${galpao.adubo.id}'],
        });
      });
    },
  );
}
