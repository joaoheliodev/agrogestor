@Tags(['mysql'])
library;

import 'dart:io';

import 'package:caderno_fazenda/despesas/banco_service.dart';
import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/conferencias.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_repository_mysql.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/fixos_service.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/despesas/recibos_repository_mysql.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/folha_repository_mysql.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/notas/compras_repository_mysql.dart';
import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/leitor_consulta_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conferencia_esquema.dart';
import 'package:caderno_fazenda/repositories/mysql/insumo_repository_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/consulta_fazenda_service.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/parametros_repository_mysql.dart';
import 'package:test/test.dart';

import '../ajuda/extrato_exemplo.dart';
import '../ajuda/gastos_exemplo.dart';
import '../ajuda/recibo_exemplo.dart';

/// Confere que o código Dart e os scripts `banco/*.sql` combinam: grava e lê
/// de volta em cada tabela nova (notas, entradas no galpão, despesas, folha)
/// num MySQL de verdade.
///
/// Sem `DB_HOST`, tudo é pulado. Os testes de notas e de entrada no galpão
/// apagam só o que criaram. Os de despesas e folha deixam as tabelas só com o
/// que o teste gravou, por isso só rodam com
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
      'nota_fiscal_item: muitas linhas de uma vez, cada uma com seu id',
      () async {
        final repo = ComprasRepositoryMysql(banco);
        final marca = 'LOTE-${DateTime.now().microsecondsSinceEpoch}';
        final gravados = await repo.adicionar([
          ItemNota(
            produto: r"D'água \ 'aspas' :nome; -- 🚜",
            quantidade: 1,
            numeroNf: marca,
          ),
          for (var i = 0; i < 700; i++)
            ItemNota(produto: 'Produto $i', quantidade: 1, numeroNf: marca),
        ]);
        try {
          final lidos = {
            for (final i in await repo.listarTodos())
              if (i.numeroNf == marca) i.id: i.produto,
          };
          expect(lidos, {for (final i in gravados) i.id: i.produto});
          expect(lidos, hasLength(701));
        } finally {
          await banco.usar('apagar as notas do teste', (c) async {
            await c.execute(
              'DELETE FROM nota_fiscal_item WHERE numero_nf = :nf',
              {'nf': marca},
            );
          });
        }
      },
    );

    test(
      'entrada no galpão fica guardada no banco e entra no estoque',
      () async {
        final repos = Repositorios.mysql(banco);
        final insumo = await repos.insumos.salvar(
          Insumo(
            nome: 'Teste-${DateTime.now().microsecondsSinceEpoch}',
            tipo: 'Fertilizante',
          ),
        );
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
          await repos.insumos.remover(insumo.id!);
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
        expect((await repo.carregar()).vazio, isTrue);
      },
    );

    test(
      'despesas: mudar uma linha não regrava as outras',
      skip: podeApagar ? null : semApagar,
      () async {
        final repo = DespesasRepositoryMysql(banco);
        Future<Map<String, String>> ids(String tabela, String id) =>
            banco.usar('ler ids', (c) async {
              final r = await c.execute('SELECT * FROM $tabela');
              return {
                for (final l in r.rows.map((l) => l.assoc()))
                  l[id]!: (l..remove(id)).values.join('|'),
              };
            });
        Future<List<Map<String, String>>> fotografar() async => [
          await ids('conta_despesa', 'id_conta_despesa'),
          await ids('conta_mes', 'id_conta_mes'),
          await ids('pagamento_despesa', 'id_pagamento_despesa'),
        ];
        const nov = Competencia(2026, 11);
        Pagamento pagamento(String conta, String cheque) => Pagamento(
          conta: conta,
          mesDaConta: nov,
          forma: FormaPagamento.cheque,
          valor: 100,
          data: DateTime(2026, 11, 5),
          numeroCheque: cheque,
        );
        await repo.gravar(
          DadosDespesas(
            contas: [
              for (var i = 0; i < 40; i++) ContaDespesa(nome: 'Conta $i'),
            ],
            contasDoMes: [
              for (var i = 0; i < 40; i++)
                ContaDoMes(conta: 'Conta $i', mes: nov, valor: 100),
            ],
            pagamentos: [
              for (var i = 0; i < 40; i++) pagamento('Conta $i', '$i'),
              // Repetido de propósito: os dois têm de continuar lá.
              pagamento('Conta 0', '0'),
            ],
          ),
        );
        final antes = await fotografar();
        expect(antes.map((t) => t.length), [40, 40, 41]);

        // Baixa num cheque, valor de uma conta e nada mais.
        final dados = (await repo.carregar()).copiar();
        final cheque = dados.pagamentos.indexWhere(
          (p) => p.numeroCheque == '7',
        );
        dados.pagamentos[cheque] = dados.pagamentos[cheque].descontadoEm(
          DateTime(2026, 11, 20),
        );
        final conta = dados.contasDoMes.indexWhere((c) => c.conta == 'Conta 9');
        dados.contasDoMes[conta] = dados.contasDoMes[conta].copiar(valor: 150);
        await repo.gravar(dados);
        final depois = await fotografar();
        for (final (i, tabela) in depois.indexed) {
          expect(tabela.keys, antes[i].keys, reason: 'os ids ficam');
        }
        int trocadas(int tabela) => depois[tabela].entries
            .where((e) => antes[tabela][e.key] != e.value)
            .length;
        expect([trocadas(0), trocadas(1), trocadas(2)], [0, 1, 1]);

        // Tira a conta 3 inteira, põe outra e escreve uma terceira de outro
        // jeito.
        dados
          ..contas.removeWhere((c) => c.nome == 'Conta 3')
          ..contasDoMes.removeWhere((c) => c.conta == 'Conta 3')
          ..pagamentos.removeWhere((p) => p.conta == 'Conta 3')
          ..contas.add(const ContaDespesa(nome: 'Água'))
          ..contasDoMes.add(const ContaDoMes(conta: 'Água', mes: nov, valor: 9))
          ..pagamentos.add(pagamento('Água', '99'));
        final quatro = dados.contas.indexWhere((c) => c.nome == 'Conta 4');
        dados.contas[quatro] = dados.contas[quatro].copiar(nome: 'CONTA 4');
        await repo.gravar(dados);
        final lido = await repo.carregar();
        expect(lido.contas, hasLength(40));
        expect(lido.conta('Conta 3'), isNull);
        expect(lido.conta('conta 4')!.nome, 'CONTA 4');
        expect(lido.contaDoMes('agua', nov)!.valor, 9);
        expect(
          lido.pagamentosDe(lido.contaDoMes('Água', nov)!).single.numeroCheque,
          '99',
        );
        expect(lido.pagamentos, hasLength(41));
        expect(
          lido.pagamentos.where((p) => p.numeroCheque == '0'),
          hasLength(2),
        );
        await repo.gravar(DadosDespesas());
      },
    );

    test(
      'despesas: um gasto de cada tipo volta igual, com histórico de quem fez',
      skip: podeApagar ? null : semApagar,
      () async {
        final repo = DespesasRepositoryMysql(banco);
        final marca = 'Teste ${DateTime.now().microsecondsSinceEpoch}';
        Future<List<Map<String, Object?>>> historico() =>
            banco.usar('ler histórico', (c) async {
              final r = await c.execute(
                'SELECT tabela_afetada, chave_registro, acao, '
                'dados_anteriores, dados_novos FROM historico_alteracoes '
                'WHERE usuario = :por ORDER BY id_historico',
                {'por': marca},
              );
              return [for (final l in r.rows) l.assoc()];
            });
        final pessoas = await banco.usar('criar pessoas', (c) async {
          final ids = <int>[];
          for (final nome in ['Fulano', 'Beltrano']) {
            final r = await c.execute(
              'INSERT INTO pessoa_equipe (nome) VALUES (:nome)',
              {'nome': '$nome de $marca'},
            );
            ids.add(r.lastInsertID.toInt());
          }
          return ids;
        });
        try {
          await repo.gravar(DadosDespesas());
          final dados = gastosDeTodoTipo(pessoas: pessoas);
          final gravado = await repo.gravar(dados, por: marca);
          final lido = await repo.carregar();
          expect(dadosEmJson(lido), dadosEmJson(gravado));
          // Fora os ids, é igual ao que foi pedido.
          expect(lido.contasDoMes[1].pessoas, dados.contasDoMes[1].pessoas);
          expect(lido.contasDoMes[1].origem, const OrigemGasto('colheita', 41));
          expect(lido.pagamentos.first.saidaDoBanco, 'a' * 40);
          expect(lido.pagamentos.first.bomPara, DateTime(2026, 12, 15));
          expect(lido.saldos.single.valor, -15.3);
          expect(lido.valoresFixos.single.variacao, 50.5);
          expect(lido.saidasDoBanco.single.historico, contains(r"D'água \"));
          // 3 gastos, 2 pagamentos e 1 valor fixo.
          expect(await historico(), hasLength(6));

          // Gravar o que já está lá não muda nada nem enche o histórico.
          await repo.gravar(lido, antes: lido, por: marca);
          expect(await historico(), hasLength(6));

          // Muda a pessoa de um gasto e apaga outro com o pagamento dele.
          final antes = await repo.carregar();
          final depois = antes.copiar();
          depois.contasDoMes[1] = depois.contasDoMes[1].copiar(
            pessoas: [PessoaDoGasto(pessoas.last, 100.01)],
          );
          final some = depois.contasDoMes.removeAt(0);
          antes.pagamentosDe(some).forEach(depois.pagamentos.remove);
          await repo.gravar(depois, antes: antes, por: marca);
          final fim = await repo.carregar();
          expect(dadosEmJson(fim), dadosEmJson(depois));
          final novas = (await historico()).skip(6);
          expect(
            [for (final h in novas) '${h['acao']} ${h['tabela_afetada']}'],
            unorderedEquals([
              'UPDATE conta_mes',
              'DELETE conta_mes',
              'DELETE pagamento_despesa',
            ]),
          );
          final mudou = novas.firstWhere((h) => h['acao'] == 'UPDATE');
          expect((mudou['dados_anteriores']! as Map)['pessoas'], hasLength(2));
          expect((mudou['dados_novos']! as Map)['pessoas'], hasLength(1));
          expect(mudou['chave_registro'], '${antes.contasDoMes[1].id}');
        } finally {
          await repo.gravar(DadosDespesas());
          await banco.usar('apagar pessoas', (c) async {
            await c.execute('DELETE FROM pessoa_equipe WHERE nome LIKE :nome', {
              'nome': '%$marca',
            });
          });
        }
      },
    );

    test(
      'extrato do banco: guarda, liga, explica, com histórico, e desfaz',
      skip: podeApagar ? null : semApagar,
      () async {
        final repo = DespesasRepositoryMysql(banco);
        final marca = 'Teste ${DateTime.now().microsecondsSinceEpoch}';
        await repo.gravar(DadosDespesas());
        addTearDown(() => repo.gravar(DadosDespesas()));
        final despesas = DespesasService(
          repo,
          agora: () => DateTime(2026, 12, 23, 10, 15, 30, 999),
        );
        final extrato = BancoService(despesas.gravador);
        await despesas.lancarGasto(
          NovoGasto(
            conta: 'Adubo',
            contaNova: true,
            descricao: 'adubo',
            valor: 500,
            data: DateTime(2026, 12, 1),
            forma: FormaPagamento.cheque,
            numeroCheque: '850125',
          ),
          por: marca,
        );
        final lido = extrato.ler(
          extratoDeTeste([
            ('20261204', '-500.00', 'Cheque Compensado', documento: '850125'),
            ('20261205', '-90.00', "Pix D'água \\ 1", documento: ''),
          ]),
        );
        await extrato.guardar(lido, por: marca);
        expect((await extrato.guardar(lido, por: marca)).novas, isEmpty);

        var dados = await despesas.carregar();
        expect(dados.saidasDoBanco, hasLength(2));
        expect(dados.pagamentos.single.dataDesconto, DateTime(2026, 12, 4));
        final pendente = saidasPendentes(dados).single.saida;
        await extrato.explicar(pendente.id!, 'poupança', por: marca);
        final historico = await banco.usar('ler histórico', (c) async {
          final r = await c.execute(
            'SELECT acao, tabela_afetada FROM historico_alteracoes '
            'WHERE usuario = :por ORDER BY id_historico',
            {'por': marca},
          );
          return [for (final l in r.rows) l.assoc().values.join(' ')];
        });
        expect(historico, [
          'INSERT conta_mes',
          'INSERT pagamento_despesa',
          'UPDATE pagamento_despesa',
          'UPDATE banco_lancamento',
        ]);
        final leitor = LeitorConsultaMysql(banco);
        final naTela = [
          for (final e in await leitor.lerHistoricoAlteracoes(limite: 200))
            if (e.origem == marca) e,
        ];
        expect(
          [
            for (final e in naTela.reversed)
              '${e.acao}: ${e.resumo.replaceAll(RegExp(r'nº \d+'), 'nº N')}',
          ],
          [
            'CADASTRO: Gasto nº N: adubo, R\$ 500,00',
            'CADASTRO: Pagamento nº N: Adubo, R\$ 500,00',
            'ALTERAÇÃO: Pagamento nº N: Adubo, R\$ 500,00',
            "ALTERAÇÃO: Saída do banco nº N: Pix D'água \\ 1, R\$ 90,00",
          ],
        );
        final antes = await leitor.lerHistoricoAlteracoes(
          limite: 1,
          antesDe: naTela.first.id,
        );
        expect(antes.single.id, naTela[1].id);

        await extrato.desfazer(extratosTrazidos(dados).single.em, por: marca);
        dados = await despesas.carregar();
        expect(dados.saidasDoBanco, isEmpty);
        expect(dados.saldos, isEmpty);
        expect(dados.pagamentos.single.chequeAguardando, isTrue);
      },
    );

    test(
      'despesas: o que o banco não aceita volta explicado, sem gravar nada',
      skip: podeApagar ? null : semApagar,
      () async {
        final repo = DespesasRepositoryMysql(banco);
        await repo.gravar(DadosDespesas());
        addTearDown(() => repo.gravar(DadosDespesas()));
        final despesas = DespesasService(
          repo,
          agora: () => DateTime(2026, 12, 23, 10, 15),
        );
        final extrato = BancoService(despesas.gravador);
        Future<void> lancar(String conta, {List<int> pessoas = const []}) =>
            despesas.lancarGasto(
              NovoGasto(
                conta: conta,
                contaNova: true,
                descricao: 'adubo',
                valor: 500,
                data: DateTime(2026, 12, 1),
                pessoas: pessoas,
              ),
              por: 'Fulana',
            );
        Matcher recusa(String frase) => throwsA(
          isA<DadoInvalidoException>().having(
            (e) => e.frase,
            'frase',
            contains(frase),
          ),
        );

        await lancar('Adubo 1ª parcela');
        // Para o MySQL, "1ª" e "1a" são iguais.
        await expectLater(
          lancar('Adubo 1a parcela'),
          recusa('Tipo de gasto: já existe um com esse nome'),
        );
        // O segundo nem cabe na coluna.
        for (final ninguem in [2147483647, 9223372036854775807]) {
          await expectLater(
            lancar('Uniforme', pessoas: [ninguem]),
            recusa('Funcionário: um dos marcados não está mais na equipe'),
          );
        }
        for (final (conta, valor) in [
          ('Cooperativa São José', 900.0),
          ('COOPERATIVA SAO JOSE', 950.0),
        ]) {
          await extrato.anotarSaldoDeHoje(
            contaBanco: conta,
            valor: valor,
            por: 'Fulana',
          );
        }
        await lancar('Diesel');

        final dados = await despesas.carregar();
        expect(dados.contas.map((c) => c.nome), ['Adubo 1ª parcela', 'Diesel']);
        expect(dados.contasDoMes, hasLength(2));
        expect(dados.saldos.single.valor, 950);
        expect(
          dadosEmJson(await DespesasRepositoryMysql(banco).carregar()),
          dadosEmJson(dados),
        );
      },
    );

    test(
      'despesas: a leitura guardada na memória é sempre igual ao banco',
      skip: podeApagar ? null : semApagar,
      () async {
        final outroPrograma = await ConexaoMysql.abrir(
          ConfiguracaoBanco.doAmbiente(),
        );
        addTearDown(outroPrograma.fechar);
        final marca = 'Teste ${DateTime.now().microsecondsSinceEpoch}';
        Future<int> pessoa(String nome) =>
            banco.usar('criar pessoa', (c) async {
              final r = await c.execute(
                'INSERT INTO pessoa_equipe (nome) VALUES (:nome)',
                {'nome': '$nome $marca'},
              );
              return r.lastInsertID.toInt();
            });
        final repo = DespesasRepositoryMysql(banco);
        await repo.gravar(DadosDespesas());
        addTearDown(() async {
          await repo.gravar(DadosDespesas());
          await banco.usar(
            'apagar pessoas',
            (c) => c.execute(
              'DELETE FROM pessoa_equipe WHERE nome LIKE :nome',
              {'nome': '%$marca'},
            ),
          );
        });

        /// Compara com o que outro repositório, sem nada guardado, lê agora.
        Future<DadosDespesas> conferir(String depoisDe) async {
          List<Object?> tudo(DadosDespesas d) => [
            dadosEmJson(d),
            for (final g in d.contasDoMes)
              retratoDoGasto(g, pagamentos: d.pagamentosDe(g)),
            for (final c in d.contas) retratoDoCombinado(d, c.nome),
            for (final g in d.contasDoMes) (g.valor, g.lancadoEm, g.pessoas),
            for (final p in d.pagamentos) (p.valor, p.data, p.dataDesconto),
            for (final s in d.saidasDoBanco) (s.valor, s.importadoEm),
          ].map((v) => '$v').toList();
          final lido = await repo.carregar();
          final doZero = await DespesasRepositoryMysql(outroPrograma)
              .carregar();
          expect(tudo(lido), tudo(doZero), reason: 'depois de $depoisDe');
          expect(
            identical(await repo.carregar(), lido),
            isTrue,
            reason: 'nada mudou depois de $depoisDe: não lê de novo',
          );
          return lido;
        }

        final despesas = DespesasService(
          repo,
          agora: () => DateTime(2026, 12, 23, 10, 15, 30, 999),
        );
        final fixos = FixosService(despesas.gravador);
        final extrato = BancoService(despesas.gravador);
        final (ana, bia) = (await pessoa('Ana'), await pessoa('Bia'));

        final bota = await despesas.lancarGasto(
          NovoGasto(
            conta: 'Uniforme',
            contaNova: true,
            descricao: 'Bota',
            valor: 100.01,
            data: DateTime(2026, 12, 2),
            pessoas: [bia, ana],
            forma: FormaPagamento.cheque,
            numeroCheque: '850125',
          ),
          por: 'Fulana',
        );
        await conferir('lançar com cheque e duas pessoas');
        final semNome = await despesas.lancarGasto(
          NovoGasto(
            conta: 'Não identificado',
            contaNova: true,
            valor: 77.7,
            data: DateTime(2026, 11, 2),
            naoIdentificado: true,
            forma: FormaPagamento.pix,
          ),
          por: 'Fulana',
        );
        await conferir('lançar sem saber o que foi, num mês anterior');
        await despesas.explicarGasto(
          semNome.gasto.id!,
          'Lâmpadas',
          por: 'Fulana',
        );
        await conferir('explicar');
        await fixos.definir(
          conta: 'Energia',
          contaNova: true,
          valor: 800.5,
          aPartirDe: const Competencia(2026, 10),
          diaVencimento: 10,
          por: 'Fulana',
        );
        await fixos.foiSoNesteMes(
          conta: 'Energia',
          mes: const Competencia(2026, 11),
          explicacao: 'Não veio',
          por: 'Fulana',
        );
        await conferir('gasto fixo');
        await extrato.guardar(
          extrato.ler(
            extratoDeTeste([
              ('20261204', '-100.01', 'Cheque', documento: '850125'),
              ('20261205', '-90.00', 'Pix', documento: ''),
            ]),
          ),
          por: 'Fulana',
        );
        var dados = await conferir('trazer o extrato do banco');
        expect(dados.pagamentos.first.dataDesconto, DateTime(2026, 12, 4));
        await extrato.explicar(
          dados.saidasDoBanco.last.id!,
          'Aplicação',
          por: 'Fulana',
        );
        await conferir('explicar a saída');
        await extrato.desligar(bota.pagamento!.id!, por: 'Fulana');
        await despesas.mudarGasto(
          bota.gasto.id!,
          NovoGasto(
            conta: 'Uniforme',
            descricao: 'Bota nova',
            valor: 120,
            data: DateTime(2026, 10, 2),
            pessoas: [ana],
          ),
          por: 'Fulana',
        );
        await conferir('corrigir o valor, o mês e a pessoa');
        await despesas.apagarGasto(semNome.gasto.id!, por: 'Fulana');
        await conferir('apagar');

        // O que deu errado no meio não fica na memória.
        final antes = await repo.carregar();
        await expectLater(
          repo.gravar(
            antes.copiar()
              ..contas.add(const ContaDespesa(nome: 'Só metade'))
              ..contasDoMes.add(
                const ContaDoMes(
                  conta: 'Só metade',
                  mes: Competencia(2026, 12),
                  valor: -1,
                ),
              ),
            antes: antes,
          ),
          throwsA(isA<PersistenciaException>()),
        );
        dados = await conferir('uma gravação que o banco recusou');
        expect(dados.conta('Só metade'), isNull);

        // Outro programa mexe no banco: a próxima leitura já vê.
        Future<void> porFora(String sql) =>
            outroPrograma.usar('mexer por fora', (c) => c.execute(sql));
        await porFora("UPDATE conta_mes SET descricao = 'Mudou por fora'");
        dados = await conferir('outro programa corrigir');
        expect(dados.contasDoMes.single.descricao, 'Mudou por fora');

        // E mexe entre a leitura e a gravação: nada dele se perde nem some.
        await porFora(
          'INSERT INTO saldo_banco (conta_banco, data_saldo, valor) '
          "VALUES ('Por fora', '2026-12-01', 5)",
        );
        await repo.gravar(
          dados.copiar()..contas.add(const ContaDespesa(nome: 'Água')),
          antes: dados,
        );
        dados = await conferir('gravar em cima de uma leitura velha');
        expect(dados.conta('Água'), isNotNull);
        expect(dados.saldos.map((s) => s.contaBanco), contains('Por fora'));
      },
    );

    test(
      'recibo: guarda a foto, lê inteira, apaga, e some com o gasto',
      skip: podeApagar ? null : semApagar,
      () async {
        final repo = DespesasRepositoryMysql(banco);
        final recibos = RecibosRepositoryMysql(banco);
        await repo.gravar(DadosDespesas());
        addTearDown(() => repo.gravar(DadosDespesas()));
        final gravado = await repo.gravar(gastosDeTodoTipo(pessoas: const []));
        final gasto = gravado.contasDoMes.first.id!;
        final foto = fotoDeTeste(7, 300 * 1024 + 11);
        await recibos.guardar(
          gasto,
          [NovoRecibo("d'água.png", foto), NovoRecibo('b.png', fotoDeTeste())],
          por: 'Ciclana',
          em: DateTime(2026, 12, 23, 9, 30),
        );
        expect(await recibos.gastosComRecibo(), {gasto});
        final [grande, pequena] = await recibos.doGasto(gasto);
        expect(grande.nome, "d'água.png");
        expect(grande.em, DateTime(2026, 12, 23, 9, 30));
        expect(await recibos.conteudo(grande), foto);
        expect(await recibos.conteudo(pequena), fotoDeTeste());
        await recibos.apagar(pequena, por: 'Ciclana');
        expect(await recibos.conteudo(pequena), isNull);

        // Como fica depois de voltar uma cópia dos dados.
        expect(grande.temFoto, isTrue);
        await banco.usar(
          'tirar a foto',
          (c) => c.execute('DELETE FROM gasto_anexo_conteudo'),
        );
        expect((await recibos.doGasto(gasto)).single.temFoto, isFalse);
        expect(await recibos.gastosComRecibo(), isEmpty);

        final dados = (await repo.carregar()).copiar();
        dados
            .pagamentosDe(dados.gastoComId(gasto)!)
            .forEach(dados.pagamentos.remove);
        dados.contasDoMes.removeWhere((g) => g.id == gasto);
        await repo.gravar(dados);
        expect(await recibos.comId(grande.id), isNull);
      },
    );

    test('parametros_fazenda: grava e atualiza linha única', () async {
      final repo = ParametrosRepositoryMysql(banco);
      final p1 = ParametrosOperacionais(
        toleranciaSobredosePercentual: 12.5,
        limiteChuvaHoras: 4,
        fatorCompra: 0.91,
        nomeFazenda: 'Fazenda São João "do Café"',
      );
      await repo.gravar(p1);
      final l1 = await repo.carregar();
      expect(l1.toleranciaSobredosePercentual, 12.5);
      expect(l1.limiteChuvaHoras, 4);
      expect(l1.fatorCompra, 0.91);
      expect(l1.nomeFazenda, 'Fazenda São João "do Café"');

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
      expect(l2.nomeFazenda, isNull);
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

        // O mês seguinte entra sem mexer no anterior.
        final idAntes = await _idsDaFolha(inicio.conexao!);
        const fev = Competencia(2026, 2);
        await inicio.repositorio.gravar(
          lido.juntar(
            DadosFolha(
              lancamentos: const [
                LancamentoFolha(
                  mes: fev,
                  funcionario: 'Fulano de Tal',
                  codigo: '12',
                  liquido: 1700,
                ),
                LancamentoFolha(mes: fev, funcionario: 'Sicrana', liquido: 900),
              ],
              guias: const [GuiasDoMes(mes: fev, guiaInss: 310)],
            ),
          ),
        );
        final dois = await inicio.repositorio.carregar();
        expect(dois.lancamentos.map((l) => l.liquido), [1650.1, 1700, 900]);
        expect(dois.guias.map((g) => g.guiaInss), [300.12, 310]);
        expect(dois.ocorrencias.single.texto, 'Férias');
        expect(await _idsDaFolha(inicio.conexao!), containsAll(idAntes));

        // De um mês para o outro o nome veio escrito de outro jeito, mas para o
        // banco é o mesmo.
        await inicio.repositorio.gravar(
          dois.juntar(
            DadosFolha(
              lancamentos: const [
                LancamentoFolha(
                  mes: Competencia(2026, 3),
                  funcionario: 'Mª Só',
                ),
                LancamentoFolha(
                  mes: Competencia(2026, 4),
                  funcionario: 'Ma So',
                ),
              ],
            ),
          ),
        );
        expect(
          (await inicio.repositorio.carregar()).funcionarios,
          hasLength(3),
        );

        // Sai uma pessoa inteira.
        await inicio.repositorio.gravar(
          DadosFolha(
            lancamentos: [
              for (final l in dois.lancamentos)
                if (l.funcionario != 'Fulano de Tal') l,
            ],
            guias: dois.guias,
          ),
        );
        final um = await inicio.repositorio.carregar();
        expect(um.funcionarios, ['Sicrana']);
        expect(um.ocorrencias, isEmpty);
        await inicio.repositorio.gravar(DadosFolha());
      } finally {
        await inicio.conexao?.fechar();
      }
    },
  );
}

Future<List<String>> _idsDaFolha(ConexaoMysql banco) =>
    banco.usar('ler ids da folha', (c) async {
      final r = await c.execute(
        'SELECT id_folha_lancamento FROM folha_lancamento',
      );
      return [for (final l in r.rows) l.colAt(0)!];
    });
