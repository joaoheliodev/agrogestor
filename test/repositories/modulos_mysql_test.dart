@Tags(['mysql'])
library;

import 'dart:io';

import 'package:caderno_fazenda/despesas/despesas_repository_mysql.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/folha/folha_repository_mysql.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/notas/compras_repository_mysql.dart';
import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conferencia_esquema.dart';
import 'package:caderno_fazenda/repositories/mysql/insumo_repository_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/parametros_repository_mysql.dart';
import 'package:test/test.dart';

/// Confere que o código Dart e os scripts `banco/*.sql` combinam: grava e lê
/// de volta em cada tabela nova (notas, entradas no galpão, despesas, folha)
/// num MySQL de verdade.
///
/// Sem `DB_HOST`, tudo é pulado. Os testes de notas e de entrada no galpão
/// apagam só o que criaram. Os de despesas e folha TROCAM a tabela inteira
/// (é assim que o programa grava), por isso só rodam com
/// `CADERNO_TESTE_PODE_APAGAR=sim`, que **nunca** deve ser usado no banco de
/// verdade da fazenda: só num MySQL de teste.
void main() {
  final ambiente = Platform.environment;
  final temBanco = (ambiente['DB_HOST'] ?? '').isNotEmpty;
  final podeApagar = ambiente['CADERNO_TESTE_PODE_APAGAR'] == 'sim';
  final temFolha = (ambiente['DB_FOLHA_USER'] ?? '').isNotEmpty;
  const semBanco = 'defina DB_HOST (e as outras DB_*) para rodar';
  const semApagar =
      'só num banco de teste, com CADERNO_TESTE_PODE_APAGAR=sim (apaga a '
      'tabela inteira)';

  group('tabelas no MySQL', skip: temBanco ? null : semBanco, () {
    late ConexaoMysql banco;

    setUpAll(() async {
      banco = await ConexaoMysql.abrir(ConfiguracaoBanco.doAmbiente());
    });

    tearDownAll(() async {
      await banco.fechar();
    });

    test('o banco tem tudo o que o programa usa', () async {
      final conferencia = await conferirEsquema(banco);
      expect(
        conferencia.scriptsQueFaltam,
        isEmpty,
        reason: 'faltam: ${conferencia.faltando.map((p) => p.nome)}',
      );
    });

    test('insumo: mesmo nome e tipo não entra duas vezes', () async {
      final insumos = InsumoRepositoryMysql(banco);
      final nome = 'Teste-${DateTime.now().microsecondsSinceEpoch}';
      final primeiro = await insumos.salvar(
        Insumo(nome: nome, tipo: 'Fungicida'),
      );
      Insumo? outroTipo;
      try {
        await expectLater(
          insumos.salvar(Insumo(nome: nome.toUpperCase(), tipo: 'fungicida')),
          throwsA(isA<DadoInvalidoException>()),
        );
        outroTipo = await insumos.salvar(Insumo(nome: nome, tipo: 'Adjuvante'));
        primeiro.marca = 'Marca de teste';
        await insumos.salvar(primeiro);
        final achados = (await insumos.listarTodos()).where(
          (i) => i.nome == nome,
        );
        expect(achados, hasLength(2));
      } finally {
        await insumos.remover(primeiro.id!);
        if (outroTipo != null) {
          await insumos.remover(outroTipo.id!);
        }
      }
    });

    test('nota_fiscal_item: grava, corrige, lê e apaga', () async {
      final repo = ComprasRepositoryMysql(banco);
      final marca = 'TESTE-${DateTime.now().microsecondsSinceEpoch}';
      final gravados = await repo.adicionar([
        ItemNota(
          produto: 'Adubo de teste',
          data: DateTime(2026, 12, 31),
          quantidade: 2.5,
          unidade: 'Kg',
          loja: 'Loja teste',
          numeroNf: marca,
          valorUnidade: 10.1,
          valorTotal: 25.25,
        ),
      ]);
      final id = gravados.single.id!;
      try {
        final corrigido = gravados.single.copiar()..definirId(id);
        await repo.atualizar(
          ItemNota(
            id: id,
            produto: 'Adubo de teste corrigido',
            data: corrigido.data,
            quantidade: 3,
            unidade: 'Kg',
            loja: 'Loja teste',
            numeroNf: marca,
            valorUnidade: 10.1,
            valorTotal: 30.3,
          ),
        );
        final lido = (await repo.listarTodos()).singleWhere((i) => i.id == id);
        expect(lido.produto, 'Adubo de teste corrigido');
        expect(lido.data, DateTime(2026, 12, 31));
        expect(lido.quantidade, 3);
        expect(lido.valorTotal, 30.3);
      } finally {
        expect(await repo.remover(id), isTrue);
      }
    });

    test(
      'entrada no galpão fica guardada no banco e entra no estoque',
      () async {
        final repos = Repositorios.mysql(banco);
        final insumo = (await repos.insumos.listarTodos()).first;
        final consulta = ConsultaFazendaService(
          repos,
          () => ParametrosOperacionais(toleranciaSobredosePercentual: 10),
        );

        double entradasDoInsumo(ResumoEstoque r) => r.itens
            .where((i) => i.insumo.id == insumo.id)
            .fold(0.0, (s, i) => s + i.entradasFisicas);

        final antes = entradasDoInsumo(await consulta.consultarEstoque());
        final entrada = await consulta.registrarEntradaGalpao(
          insumoId: insumo.id!,
          quantidade: 1500,
          unidade: 'mL',
          observacao: 'teste automático',
        );
        try {
          expect(repos.entradasEstoque.listar(), isEmpty);
          // Um programa novo (outra conexão) também enxerga a entrada.
          final outra = await ConexaoMysql.abrir(
            ConfiguracaoBanco.doAmbiente(),
          );
          try {
            final depois = entradasDoInsumo(
              await ConsultaFazendaService(
                Repositorios.mysql(outra),
                () => ParametrosOperacionais(toleranciaSobredosePercentual: 10),
              ).consultarEstoque(),
            );
            expect(depois - antes, closeTo(1.5, 1e-9));
          } finally {
            await outra.fechar();
          }
        } finally {
          await banco.usar('apagar entrada de teste', (c) async {
            await c.execute(
              'DELETE compra FROM compra JOIN item_compra i '
              'ON i.id_compra = compra.id_compra '
              'WHERE i.id_item_compra = :id',
              {'id': entrada.id},
            );
          });
        }
      },
    );

    test(
      'despesas: grava e lê de volta igual',
      skip: podeApagar ? null : semApagar,
      () async {
        final repo = DespesasRepositoryMysql(banco);
        const out = Competencia(2026, 10);
        final dados = DadosDespesas(
          contas: [
            const ContaDespesa(nome: 'Energia', tipo: TipoConta.fixa),
            const ContaDespesa(nome: 'Óleo diesel', emUso: false),
          ],
          contasDoMes: [
            ContaDoMes(
              conta: 'Energia',
              mes: out,
              valor: 812.37,
              vencimento: DateTime(2026, 10, 15),
            ),
            const ContaDoMes(conta: 'Óleo diesel', mes: out, valor: 1500),
          ],
          pagamentos: [
            Pagamento(
              conta: 'Energia',
              mesDaConta: out,
              forma: FormaPagamento.cheque,
              valor: 812.37,
              data: DateTime(2026, 10, 10),
              numeroCheque: '000123',
              quemRecebeu: 'Fulano',
            ),
            Pagamento(
              conta: 'Óleo diesel',
              mesDaConta: out,
              forma: FormaPagamento.pix,
              valor: 1500,
              data: DateTime(2026, 10, 20),
            ),
          ],
        );
        await repo.gravar(dados);
        final lido = await repo.carregar();
        expect(lido.contas.map((c) => c.nome), ['Energia', 'Óleo diesel']);
        expect(lido.contas.last.emUso, isFalse);
        expect(lido.contasDoMes.first.valor, 812.37);
        expect(lido.contasDoMes.first.vencimento, DateTime(2026, 10, 15));
        final cheque = lido.pagamentos.firstWhere((p) => p.eCheque);
        expect(cheque.numeroCheque, '000123');
        expect(cheque.dataDesconto, isNull);
        await repo.gravar(DadosDespesas());
      },
    );

    test('parametros_fazenda: grava e atualiza linha única', () async {
      final repo = ParametrosRepositoryMysql(banco);
      final p1 = ParametrosOperacionais(
        toleranciaSobredosePercentual: 12.5,
        limiteChuvaHoras: 4,
        fatorCompra: 0.91,
      );
      await repo.gravar(p1);
      final l1 = await repo.carregar();
      expect(l1.toleranciaSobredosePercentual, 12.5);
      expect(l1.limiteChuvaHoras, 4);
      expect(l1.fatorCompra, 0.91);

      final p2 = ParametrosOperacionais(
        toleranciaSobredosePercentual: 10,
        limiteChuvaHoras: 3,
        fatorCompra: 0.95,
      );
      await repo.gravar(p2);
      final l2 = await repo.carregar();
      expect(l2.toleranciaSobredosePercentual, 10);
      expect(l2.limiteChuvaHoras, 3);
      expect(l2.fatorCompra, 0.95);
      await banco.usar('contar linhas de parametros_fazenda', (c) async {
        final r = await c.execute('SELECT COUNT(*) FROM parametros_fazenda');
        expect(int.parse(r.rows.first.colAt(0) ?? '0'), 1);
      });
    });
  });

  test(
    'folha: grava e lê de volta igual (banco e usuário da folha)',
    skip: !temBanco
        ? semBanco
        : !temFolha
        ? 'defina DB_FOLHA_USER e DB_FOLHA_PASSWORD'
        : podeApagar
        ? null
        : semApagar,
    () async {
      final inicio = await abrirRepositorioDaFolha(tentarMysql: true);
      expect(
        inicio.repositorio,
        isA<FolhaRepositoryMysql>(),
        reason: inicio.aviso,
      );
      try {
        const jan = Competencia(2026, 1);
        await inicio.repositorio.gravar(
          DadosFolha(
            lancamentos: const [
              LancamentoFolha(
                mes: jan,
                funcionario: 'Fulano de Tal',
                salarioBase: 1621.0,
                proventos: 1800.55,
                liquido: 1650.1,
                diasFalta: 1,
              ),
            ],
            guias: const [GuiasDoMes(mes: jan, guiaInss: 300.12)],
            ocorrencias: const [
              OcorrenciaFolha(
                mes: jan,
                funcionario: 'Beltrano',
                texto: 'Férias',
              ),
            ],
          ),
        );
        final lido = await inicio.repositorio.carregar();
        expect(lido.lancamentos.single.funcionario, 'Fulano de Tal');
        expect(lido.lancamentos.single.proventos, 1800.55);
        expect(lido.lancamentos.single.mes, jan);
        expect(lido.guias.single.guiaInss, 300.12);
        expect(lido.ocorrencias.single.texto, 'Férias');
        await inicio.repositorio.gravar(DadosFolha());
      } finally {
        await inicio.conexao?.fechar();
      }
    },
  );
}
