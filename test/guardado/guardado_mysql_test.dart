@Tags(['mysql'])
library;

import 'dart:io';

import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_repository_mysql.dart';
import 'package:caderno_fazenda/despesas/gravador_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/notas/compras_repository_mysql.dart';
import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/notas/planilha_csv.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:test/test.dart';

void main() {
  final ambiente = Platform.environment;
  final temBanco = (ambiente['DB_HOST'] ?? '').isNotEmpty;
  final podeApagar = ambiente['CADERNO_TESTE_PODE_APAGAR'] == 'sim';

  group(
    'guardado no MySQL',
    skip: temBanco && podeApagar
        ? null
        : 'defina DB_* e CADERNO_TESTE_PODE_APAGAR=sim num MySQL de teste',
    () {
      ConexaoMysql? banco;
      late Directory temp;
      late PastasGuardadas pastas;
      late DespesasRepositoryMysql despesasRepo;
      late ComprasRepositoryMysql comprasRepo;
      late PessoaEquipeRepositoryMysql pessoasRepo;
      late GuardadoNoComputador guardado;

      setUpAll(() async {
        final conexao = await ConexaoMysql.abrir(
          ConfiguracaoBanco.doAmbiente(),
        );
        banco = conexao;
        despesasRepo = DespesasRepositoryMysql(conexao);
        comprasRepo = ComprasRepositoryMysql(conexao);
        pessoasRepo = PessoaEquipeRepositoryMysql(conexao);
      });

      tearDownAll(() async {
        await banco?.fechar();
      });

      setUp(() async {
        temp = await Directory.systemTemp.createTemp('guardado_mysql_');
        pastas = PastasGuardadas(
          arquivoNotas: '${temp.path}/notas_fiscais.csv',
          pastaDespesas: '${temp.path}/despesas',
          arquivoFolha: '${temp.path}/folha/folha_de_pagamento.csv',
          pastaEnviados: '${temp.path}/enviados',
        );
        await banco!.usar('limpar teste', (conn) async {
          await conn.execute('DELETE FROM pagamento_despesa');
          await conn.execute('DELETE FROM conta_mes_pessoa');
          await conn.execute('DELETE FROM conta_mes');
          await conn.execute('DELETE FROM conta_fixa_valor');
          await conn.execute('DELETE FROM conta_fixa_explicacao');
          await conn.execute('DELETE FROM conta_despesa');
          await conn.execute('DELETE FROM banco_lancamento');
          await conn.execute('DELETE FROM saldo_banco');
          await conn.execute('DELETE FROM nota_fiscal_item');
          await conn.execute('DELETE FROM pessoa_equipe');
        });
        guardado = GuardadoNoComputador(
          pastas: pastas,
          gravadorDespesas: GravadorDespesas(despesasRepo),
          compras: comprasRepo,
          pessoasValidas: () async => {
            for (final p in await pessoasRepo.listar())
              if (p.id != null) p.id!,
          },
          agora: () => DateTime(2026, 12, 30, 15, 0),
        );
      });

      tearDown(() async {
        if (temp.existsSync()) {
          await temp.delete(recursive: true);
        }
      });

      test(
        'envia gastos e notas ao MySQL e não duplica no segundo envio',
        () async {
          final pessoa = await pessoasRepo.salvar(
            PessoaEquipe(nome: 'Pessoa Teste Inventada'),
          );
          await despesasRepo.gravar(
            DadosDespesas(
              contas: [
                const ContaDespesa(
                  nome: 'Combustível',
                  tipo: TipoConta.variavel,
                ),
              ],
              contasDoMes: [
                ContaDoMes(
                  conta: 'Combustível',
                  mes: Competencia(2026, 12),
                  numero: 1,
                  valor: 100.0,
                  descricao: 'Gasolina online',
                  data: DateTime(2026, 12, 5),
                ),
              ],
            ),
          );

          final dadosLocais = DadosDespesas(
            contas: [
              const ContaDespesa(
                id: 50,
                nome: 'combustivel',
                tipo: TipoConta.variavel,
              ),
              const ContaDespesa(
                id: 51,
                nome: 'Peças',
                tipo: TipoConta.variavel,
              ),
            ],
            contasDoMes: [
              ContaDoMes(
                id: 80,
                conta: 'combustivel',
                mes: Competencia(2026, 12),
                numero: 1,
                valor: 250.0,
                descricao: 'Diesel local',
                data: DateTime(2026, 12, 10),
                pessoas: [PessoaDoGasto(pessoa.id!, 250.0)],
              ),
              ContaDoMes(
                id: 81,
                conta: 'Peças',
                mes: Competencia(2026, 12),
                numero: 1,
                valor: 90.0,
                descricao: 'Correia',
                data: DateTime(2026, 12, 12),
              ),
            ],
            pagamentos: [
              Pagamento(
                id: 90,
                conta: 'combustivel',
                mesDaConta: Competencia(2026, 12),
                numeroDaConta: 1,
                forma: FormaPagamento.pix,
                valor: 250.0,
                data: DateTime(2026, 12, 10),
                quemRecebeu: 'Posto Inventado',
              ),
            ],
          );

          final notasLocais = [
            ItemNota(
              produto: 'Óleo Inventado',
              data: DateTime(2026, 12, 10),
              quantidade: 5,
              unidade: 'Litros',
              especie: 'Insumos',
              descricao: 'Lubrificante',
              loja: 'Loja Inventada',
              numeroNf: '9001',
              valorUnidade: 40.0,
              valorTotal: 200.0,
            ),
          ];

          await DespesasRepositoryArquivo(pastas.pastaDespesas)
              .gravar(dadosLocais);
          await File(pastas.arquivoNotas)
              .writeAsString(escreverPlanilha(notasLocais));

          final primeiro = await guardado.mandar(por: 'teste-mysql');
          expect(primeiro.gastosEnviados, 2);
          expect(primeiro.notasEnviadas, 1);
          expect(primeiro.avisoMovimento, isNull);

          final depois = await despesasRepo.carregar();
          expect(depois.contas.length, 2);
          expect(depois.contasDoMes.length, 3);
          expect(depois.pagamentos.length, 1);
          final diesel = depois.contasDoMes.firstWhere(
            (g) => g.descricao == 'Diesel local',
          );
          expect(diesel.conta, 'Combustível');
          expect(diesel.numero, 2);
          expect(diesel.pessoas, [PessoaDoGasto(pessoa.id!, 250.0)]);
          expect((await comprasRepo.listarTodos()).length, 1);

          // Copia de volta e manda novamente: não duplica nada.
          await DespesasRepositoryArquivo(pastas.pastaDespesas)
              .gravar(dadosLocais);
          await File(pastas.arquivoNotas)
              .writeAsString(escreverPlanilha(notasLocais));
          final segundo = await guardado.mandar(por: 'teste-mysql');
          expect(segundo.gastosEnviados, 0);
          expect(segundo.notasEnviadas, 0);
          expect(segundo.gastosJaNoSistema, 2);
          expect(segundo.notasJaNoSistema, 1);
          expect((await despesasRepo.carregar()).contasDoMes.length, 3);
          expect((await comprasRepo.listarTodos()).length, 1);
        },
      );
    },
  );
}
