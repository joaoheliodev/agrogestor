import 'package:caderno_fazenda/despesas/conferencias.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:test/test.dart';

/// Repositório em memória com atraso artificial para testar concorrência.
class _RepoLento extends DespesasRepositoryMemoria {
  @override
  Future<DadosDespesas> carregar() async {
    final lido = await super.carregar();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    return lido;
  }
}

void main() {
  final hoje = DateTime(2026, 12, 19);

  group('lerDataDespesa', () {
    test('aceita dd/mm/aaaa e aaaa-mm-dd', () {
      expect(
        lerDataDespesa('05/10/2026', hoje, campo: 'data'),
        DateTime(2026, 10, 5),
      );
      expect(
        lerDataDespesa('2026-10-05', hoje, campo: 'data'),
        DateTime(2026, 10, 5),
      );
    });

    test('data sem ano pede confirmação', () {
      expect(
        () => lerDataDespesa('05/10', hoje, campo: 'data'),
        throwsA(isA<ValorForaDoComumException>()),
      );
      expect(
        lerDataDespesa('05/10', hoje, campo: 'data', confirmarSemAno: true),
        DateTime(2026, 10, 5),
      );
    });

    test('recusa data inválida ou vazia', () {
      expect(
        () => lerDataDespesa('', hoje, campo: 'data'),
        throwsA(isA<DadoInvalidoException>()),
      );
      expect(
        () => lerDataDespesa('31/02/2026', hoje, campo: 'data'),
        throwsA(isA<DadoInvalidoException>()),
      );
    });
  });

  group('DespesasService', () {
    late DespesasRepositoryMemoria repo;
    late DespesasService servico;

    setUp(() {
      repo = DespesasRepositoryMemoria();
      servico = DespesasService(repo, agora: () => hoje);
    });

    test('cadastra conta, impede duplicada e alterna emUso', () async {
      await servico.cadastrarConta(nome: 'Energia', tipo: TipoConta.fixa);
      await expectLater(
        servico.cadastrarConta(nome: 'energia', tipo: TipoConta.variavel),
        throwsA(isA<DadoInvalidoException>()),
      );
      final off = await servico.alternarEmUsoConta(
        nome: 'Energia',
        emUso: false,
      );
      expect(off.emUso, isFalse);
      final on = await servico.alternarEmUsoConta(nome: 'Energia', emUso: true);
      expect(on.emUso, isTrue);
    });

    test('gravações simultâneas não perdem dados (fila _umPorVez)', () async {
      final lento = _RepoLento();
      final s = DespesasService(lento, agora: () => hoje);
      await Future.wait([
        s.cadastrarConta(nome: 'Energia', tipo: TipoConta.fixa),
        s.cadastrarConta(nome: 'Combustível', tipo: TipoConta.variavel),
        s.cadastrarConta(nome: 'Manutenção', tipo: TipoConta.variavel),
      ]);
      final dados = await lento.carregar();
      expect(dados.contas.map((c) => c.nome).toSet(), {
        'Energia',
        'Combustível',
        'Manutenção',
      });
    });

    NovoGasto diesel({
      String conta = 'Diesel',
      String descricao = '200 litros de diesel',
      double valor = 400,
      DateTime? data,
      Competencia? mes,
      List<int> pessoas = const [],
      FormaPagamento? forma,
      String numeroCheque = '',
      OrigemGasto? origem,
      bool naoIdentificado = false,
      DateTime? bomPara,
      DateTime? vencimento,
      DateTime? dataPagamento,
    }) => NovoGasto(
      conta: conta,
      descricao: descricao,
      valor: valor,
      data: data ?? DateTime(2026, 12, 10),
      mes: mes,
      pessoas: pessoas,
      forma: forma,
      numeroCheque: numeroCheque,
      quemRecebeu: forma == null ? '' : 'Posto exemplo',
      origem: origem,
      naoIdentificado: naoIdentificado,
      bomPara: bomPara,
      vencimento: vencimento,
      dataPagamento: dataPagamento,
    );

    Matcher recusa([String? texto]) => throwsA(
      isA<DadoInvalidoException>()
          .having((e) => e, 'pergunta', isNot(isA<ValorForaDoComumException>()))
          .having((e) => e.mensagem, 'mensagem', contains(texto ?? '')),
    );
    Matcher pergunta([String? texto]) => throwsA(
      isA<ValorForaDoComumException>().having(
        (e) => e.motivo,
        'motivo',
        contains(texto ?? ''),
      ),
    );

    group('lançar gasto', () {
      setUp(() async {
        await servico.cadastrarConta(nome: 'Diesel', tipo: TipoConta.variavel);
        await servico.cadastrarConta(nome: 'Aluguel', tipo: TipoConta.fixa);
      });

      test('dois gastos do mesmo tipo no mesmo mês ficam separados', () async {
        final a = await servico.lancarGasto(diesel(), por: 'Ana');
        final b = await servico.lancarGasto(
          diesel(
            descricao: 'diesel do trator',
            valor: 150,
            forma: FormaPagamento.dinheiro,
          ),
          por: 'Ana',
        );
        expect(a.pagamento, isNull);
        expect(b.pagamento!.valor, 150);
        expect(b.pagamento!.data, DateTime(2026, 12, 10));
        expect(b.gasto.lancadoPor, 'Ana');
        final dados = await servico.carregar();
        expect(dados.contasDoMes, hasLength(2));
        final [s1, s2] = despesasDoMes(
          dados,
          const Competencia(2026, 12),
          hoje,
        );
        expect(s1.falta, 400);
        expect(s2.estado, EstadoConta.paga);
      });

      test('o gasto precisa dizer o que foi', () async {
        await expectLater(
          servico.lancarGasto(diesel(descricao: '  '), por: 'Ana'),
          recusa('escreva o que foi'),
        );
        // O nome de um tipo fixo já diz o que é.
        await servico.lancarGasto(
          diesel(conta: 'aluguel', descricao: ''),
          por: 'Ana',
        );
        // E quem não sabe pode dizer que não sabe.
        final r = await servico.lancarGasto(
          diesel(descricao: '', naoIdentificado: true),
          por: 'Ana',
        );
        expect(r.gasto.semExplicacao, isTrue);
        final explicado = await servico.explicarGasto(
          r.gasto.id!,
          'era o frete',
          por: 'Bia',
        );
        expect(explicado.semExplicacao, isFalse);
        expect(explicado.explicadoPor, 'Bia');
        // Quem ainda via o aviso não apaga o que a Bia escreveu.
        await expectLater(
          servico.explicarGasto(r.gasto.id!, 'era adubo', por: 'Ana'),
          recusa('já explicou este gasto: "era o frete"'),
        );
        await expectLater(
          servico.explicarGasto(1, 'outra coisa', por: 'Bia'),
          recusa('já está identificado'),
        );
      });

      test('recusa valor zero, tipo que não existe e texto comprido', () async {
        for (final g in [
          diesel(valor: 0),
          diesel(valor: 0.004),
          diesel(valor: double.nan),
          diesel(valor: 1e13),
          diesel(conta: 'Foguete'),
          diesel(descricao: 'x' * 161),
          diesel(forma: FormaPagamento.cheque),
        ]) {
          await expectLater(servico.lancarGasto(g, por: 'Ana'), recusa());
        }
        expect((await servico.carregar()).contasDoMes, isEmpty);
      });

      test('cria o tipo na hora quando a pessoa escolhe "tipo novo"', () async {
        final r = await servico.lancarGasto(
          NovoGasto(
            conta: 'Veterinário',
            contaNova: true,
            descricao: 'consulta',
            valor: 90,
            data: hoje,
          ),
          por: 'Ana',
        );
        expect(r.gasto.conta, 'Veterinário');
        expect(
          (await servico.carregar()).conta('veterinario')!.tipo,
          TipoConta.variavel,
        );
      });

      test('o mesmo gasto de novo, e fixo de novo no mês, perguntam', () async {
        await servico.lancarGasto(diesel(), por: 'Ana');
        await expectLater(
          servico.lancarGasto(diesel(), por: 'Ana'),
          pergunta('parece já lançado'),
        );
        await servico.lancarGasto(diesel(), por: 'Ana', confirmado: true);

        await servico.lancarGasto(diesel(conta: 'Aluguel'), por: 'Ana');
        await expectLater(
          servico.lancarGasto(diesel(conta: 'Aluguel', valor: 5), por: 'Ana'),
          pergunta('Aluguel de dezembro de 2026 já foi lançado'),
        );
        expect((await servico.carregar()).contasDoMes, hasLength(3));
      });

      test('zero a mais e ano errado perguntam', () async {
        for (final v in [100.0, 110.0, 120.0]) {
          await servico.lancarGasto(diesel(valor: v), por: 'Ana');
        }
        await expectLater(
          servico.lancarGasto(diesel(valor: 1500), por: 'Ana'),
          pergunta('Confira a vírgula'),
        );
        await expectLater(
          servico.lancarGasto(
            diesel(valor: 130, data: DateTime(2062, 12, 10)),
            por: 'Ana',
          ),
          pergunta('Confira o ano'),
        );
      });

      test('ano errado nas outras datas também pergunta', () async {
        final longe = DateTime(2062, 1, 5);
        for (final (gasto, oQue) in [
          (diesel(vencimento: longe), '05/01/2062, no vencimento'),
          (
            diesel(forma: FormaPagamento.pix, dataPagamento: longe),
            '05/01/2062, no dia do pagamento',
          ),
          (
            diesel(
              forma: FormaPagamento.cheque,
              numeroCheque: '1',
              bomPara: longe,
            ),
            '05/01/2062, no "bom para" do cheque',
          ),
          (
            diesel(mes: const Competencia(2062, 12)),
            'do dia 10/12/2026 está como de dezembro de 2062',
          ),
        ]) {
          await expectLater(
            servico.lancarGasto(gasto, por: 'Ana'),
            pergunta(oQue),
          );
        }
        // Pagar na outra safra e a conta de meses atrás são normais.
        await servico.lancarGasto(
          diesel(
            vencimento: DateTime(2027, 9, 30),
            mes: const Competencia(2026, 2),
          ),
          por: 'Ana',
        );
      });

      test('ano que não existe é recusado, mesmo com "Conferi"', () async {
        for (final dia in [DateTime(1), DateTime(9999, 12, 31)]) {
          for (final (gasto, campo) in [
            (diesel(data: dia), 'dia do gasto'),
            (diesel(vencimento: dia), 'vencimento'),
            (
              diesel(forma: FormaPagamento.pix, dataPagamento: dia),
              'dia do pagamento',
            ),
            (
              diesel(
                forma: FormaPagamento.cheque,
                numeroCheque: '1',
                bomPara: dia,
              ),
              'bom para',
            ),
          ]) {
            await expectLater(
              servico.lancarGasto(gasto, por: 'Ana', confirmado: true),
              recusa(campo),
            );
          }
        }
        expect((await servico.carregar()).contasDoMes, isEmpty);
      });

      test('gasto de funcionários divide sem perder centavo', () async {
        final r = await servico.lancarGasto(
          diesel(valor: 100, pessoas: [3, 5, 8, 5]),
          por: 'Ana',
        );
        expect(r.gasto.pessoas, const [
          PessoaDoGasto(3, 33.34),
          PessoaDoGasto(5, 33.33),
          PessoaDoGasto(8, 33.33),
        ]);
      });

      test('cheque: banco, bom para, número repetido e data trocada', () async {
        final r = await servico.lancarGasto(
          diesel(
            forma: FormaPagamento.cheque,
            numeroCheque: '001',
            bomPara: DateTime(2027, 1, 10),
          ),
          por: 'Ana',
        );
        expect(r.pagamento!.chequeAguardando, isTrue);
        expect(r.pagamento!.bomPara, DateTime(2027, 1, 10));
        await expectLater(
          servico.lancarGasto(
            diesel(
              descricao: 'outro',
              forma: FormaPagamento.cheque,
              numeroCheque: '1',
              bomPara: DateTime(2026, 12, 1),
            ),
            por: 'Ana',
          ),
          pergunta('Já existe cheque com o nº 1'),
        );
      });
    });

    group('corrigir e apagar', () {
      setUp(() async {
        await servico.cadastrarConta(nome: 'Diesel', tipo: TipoConta.variavel);
        await servico.cadastrarConta(nome: 'Peças', tipo: TipoConta.variavel);
      });

      test('muda tipo, mês e valor, e o pagamento vai junto', () async {
        final r = await servico.lancarGasto(
          diesel(valor: 150, forma: FormaPagamento.pix, pessoas: [1, 2]),
          por: 'Ana',
        );
        final mudado = await servico.mudarGasto(
          r.gasto.id!,
          diesel(
            conta: 'Peças',
            descricao: 'filtro',
            valor: 1500,
            mes: const Competencia(2026, 11),
            pessoas: [1],
          ),
          por: 'Bia',
        );
        expect(mudado.id, r.gasto.id);
        expect(mudado.lancadoPor, 'Ana');
        expect(mudado.pessoas, const [PessoaDoGasto(1, 1500)]);
        final dados = await servico.carregar();
        expect(dados.contasDoMes, hasLength(1));
        final p = dados.pagamentosDe(mudado).single;
        expect((p.id, p.valor, p.conta), (r.pagamento!.id, 1500, 'Peças'));
      });

      test('não deixa o gasto valer menos do que já foi pago', () async {
        final r = await servico.lancarGasto(diesel(valor: 100), por: 'Ana');
        await servico.pagarGasto(
          r.gasto.id!,
          const NovoPagamento(forma: FormaPagamento.pix, valor: 60),
          por: 'Ana',
        );
        await expectLater(
          servico.mudarGasto(r.gasto.id!, diesel(valor: 50), por: 'Ana'),
          recusa('já foram pagos'),
        );
        await servico.mudarGasto(r.gasto.id!, diesel(valor: 80), por: 'Ana');
      });

      test('a tela velha não desfaz o que outra pessoa mudou', () async {
        final r = await servico.lancarGasto(diesel(valor: 100), por: 'Ana');
        final id = r.gasto.id!;
        final visto = retratoDoGasto(r.gasto);
        // Um pagamento no meio não atrapalha corrigir, mas apagar o levaria.
        await servico.pagarGasto(
          id,
          const NovoPagamento(forma: FormaPagamento.pix, valor: 60),
          por: 'Bia',
        );
        await expectLater(
          servico.apagarGasto(id, por: 'Ana', visto: visto),
          recusa('mudou depois que você abriu a tela'),
        );
        final mudado = await servico.mudarGasto(
          id,
          diesel(valor: 80),
          por: 'Bia',
          visto: visto,
        );
        await expectLater(
          servico.mudarGasto(id, diesel(valor: 100), por: 'Ana', visto: visto),
          recusa('mudou depois que você abriu a tela'),
        );

        final dados = await servico.carregar();
        expect(dados.contasDoMes.single.valor, 80);
        await servico.apagarGasto(
          id,
          por: 'Ana',
          visto: retratoDoGasto(mudado, pagamentos: dados.pagamentos),
        );
        expect((await servico.carregar()).pagamentos, isEmpty);
      });

      test('apagar leva os pagamentos; id que não existe avisa', () async {
        final r = await servico.lancarGasto(
          diesel(forma: FormaPagamento.pix),
          por: 'Ana',
        );
        await servico.apagarGasto(r.gasto.id!, por: 'Ana');
        final dados = await servico.carregar();
        expect([...dados.contasDoMes, ...dados.pagamentos], isEmpty);
        await expectLater(
          servico.apagarGasto(r.gasto.id!, por: 'Ana'),
          recusa('talvez outra pessoa'),
        );
      });
    });

    group('pagar', () {
      late int gasto;
      const pix = NovoPagamento(forma: FormaPagamento.pix);

      setUp(() async {
        await servico.cadastrarConta(nome: 'Diesel', tipo: TipoConta.variavel);
        gasto = (await servico.lancarGasto(diesel(), por: 'Ana')).gasto.id!;
      });

      test('sem valor paga o que falta, e pago não se paga de novo', () async {
        await servico.pagarGasto(
          gasto,
          const NovoPagamento(forma: FormaPagamento.pix, valor: 150),
          por: 'Ana',
        );
        final r = await servico.pagarGasto(gasto, pix, por: 'Ana');
        expect(r.pagamento!.valor, 250);
        await expectLater(
          servico.pagarGasto(gasto, pix, por: 'Ana'),
          recusa('já está pago'),
        );
      });

      test('pagar a mais pergunta e, confirmado, aumenta o gasto', () async {
        const comJuros = NovoPagamento(
          forma: FormaPagamento.boleto,
          valor: 412.5,
        );
        await expectLater(
          servico.pagarGasto(gasto, comJuros, por: 'Ana'),
          pergunta('juros ou multa'),
        );
        final r = await servico.pagarGasto(
          gasto,
          comJuros,
          por: 'Ana',
          confirmado: true,
        );
        expect(r.gasto.valor, 412.5);
      });

      test('corrigir e tirar um pagamento', () async {
        final p = (await servico.pagarGasto(gasto, pix, por: 'Ana')).pagamento!;
        final cheque = await servico.mudarPagamento(
          p.id!,
          NovoPagamento(
            forma: FormaPagamento.cheque,
            numeroCheque: '77',
            data: DateTime(2026, 12, 11),
          ),
          por: 'Ana',
        );
        expect((cheque.id, cheque.valor), (p.id, 400));
        await expectLater(
          servico.mudarPagamento(
            p.id!,
            const NovoPagamento(forma: FormaPagamento.pix, valor: 500),
            por: 'Ana',
          ),
          recusa('passa do valor do gasto'),
        );
        // Quem abriu a tela quando ainda era Pix confere de novo.
        for (final naTelaVelha in [
          () => servico.mudarPagamento(
            p.id!,
            pix,
            por: 'Bia',
            visto: retratoDoPagamento(p),
          ),
          () => servico.apagarPagamento(
            p.id!,
            por: 'Bia',
            visto: retratoDoPagamento(p),
          ),
        ]) {
          await expectLater(naTelaVelha(), recusa('mudou depois que você'));
        }
        await servico.apagarPagamento(
          p.id!,
          por: 'Ana',
          visto: retratoDoPagamento(cheque),
        );
        final dados = await servico.carregar();
        expect(situacaoDeTodos(dados, hoje).single.falta, 400);
      });

      test('baixa do cheque: valor diferente e data antes perguntam', () async {
        final p = (await servico.pagarGasto(
          gasto,
          const NovoPagamento(forma: FormaPagamento.cheque, numeroCheque: '1'),
          por: 'Ana',
        )).pagamento!;
        await expectLater(
          servico.darBaixaCheque(
            idPagamento: p.id!,
            diaDesconto: DateTime(2026, 12, 12),
            valorExtrato: 399,
          ),
          pergunta('não bate com o cheque'),
        );
        await expectLater(
          servico.darBaixaCheque(
            idPagamento: p.id!,
            diaDesconto: DateTime(2026, 12, 1),
          ),
          pergunta('antes da entrega'),
        );
        await expectLater(
          servico.darBaixaCheque(
            idPagamento: p.id!,
            diaDesconto: DateTime(2026, 12, 25),
          ),
          pergunta('ainda não chegou'),
        );
        await expectLater(
          servico.darBaixaCheque(
            idPagamento: p.id!,
            diaDesconto: DateTime(9999, 12, 31),
            confirmado: true,
          ),
          recusa('confira o ano (9999)'),
        );
        final baixado = await servico.darBaixaCheque(
          idPagamento: p.id!,
          diaDesconto: DateTime(2026, 12, 15),
          valorExtrato: 400,
        );
        expect(baixado.dataDesconto, DateTime(2026, 12, 15));
        final solto = await servico.desfazerBaixa(p.id!);
        expect(solto.chequeAguardando, isTrue);
      });

      test('uma folha que pagou dois gastos cai de uma vez', () async {
        const folha = NovoPagamento(
          forma: FormaPagamento.cheque,
          valor: 100,
          numeroCheque: '0077',
        );
        final primeiro = await servico.pagarGasto(gasto, folha, por: 'Ana');
        await expectLater(
          servico.pagarGasto(gasto, folha, por: 'Ana'),
          pergunta('mesma folha'),
        );
        await servico.pagarGasto(gasto, folha, por: 'Ana', confirmado: true);

        final aguardando = chequesAguardando(await servico.carregar(), hoje);
        expect(aguardando.single.partes, hasLength(2));
        expect(aguardando.single.valor, 200);

        final id = primeiro.pagamento!.id!;
        await servico.darBaixaCheque(
          idPagamento: id,
          diaDesconto: DateTime(2026, 12, 15),
          valorExtrato: 200,
        );
        Future<Set<bool>> esperando() async => {
          for (final p in (await servico.carregar()).pagamentos)
            p.chequeAguardando,
        };
        expect(await esperando(), {false});
        await servico.desfazerBaixa(id);
        expect(await esperando(), {true});
      });
    });

    group('gasto que vem da colheita', () {
      const acerto = OrigemGasto('colheita', 41);
      NovoGasto colheita({
        FormaPagamento? forma,
        String cheque = '',
        OrigemGasto origem = acerto,
        double valor = 400,
      }) => diesel(
        conta: 'Colheita',
        descricao: 'Acerto ${origem.id} de Fulano, 1 a 5 de maio',
        valor: valor,
        pessoas: [origem.id ?? 7],
        origem: origem,
        forma: forma,
        numeroCheque: cheque,
      );

      /// Um cheque para cada pessoa da turma.
      List<NovoGasto> turma(List<String> cheques) => [
        for (final (i, numero) in cheques.indexed)
          colheita(
            origem: OrigemGasto('colheita', 50 + i),
            forma: FormaPagamento.cheque,
            cheque: numero,
          ),
      ];

      test('cria o tipo sozinho, não repete e mostra a situação', () async {
        await servico.lancarGasto(
          colheita(forma: FormaPagamento.pix),
          por: 'Ana',
        );
        await expectLater(
          servico.lancarGasto(colheita(), por: 'Ana', confirmado: true),
          recusa('já foi lançado'),
        );
        final porAcerto = await servico.gastosDaOrigem('colheita');
        expect(porAcerto.keys, [41]);
        expect(porAcerto[41]!.estado, EstadoConta.paga);
        expect(await servico.gastosDaOrigem('outra'), isEmpty);
      });

      test('na tela de gastos ele é travado', () async {
        final r = await servico.lancarGasto(colheita(), por: 'Ana');
        await expectLater(
          servico.apagarGasto(r.gasto.id!, por: 'Ana'),
          recusa('veio da colheita'),
        );
        await expectLater(
          servico.mudarGasto(r.gasto.id!, colheita(), por: 'Ana'),
          recusa('veio da colheita'),
        );
      });

      test('cancelar tira o gasto, menos com cheque já descontado', () async {
        final r = await servico.lancarGasto(
          colheita(forma: FormaPagamento.cheque, cheque: '9'),
          por: 'Ana',
        );
        await servico.darBaixaCheque(
          idPagamento: r.pagamento!.id!,
          diaDesconto: DateTime(2026, 12, 15),
        );
        await expectLater(
          servico.cancelarGastosDaOrigem([acerto], por: 'Ana'),
          recusa('já foi descontado'),
        );
        await servico.desfazerBaixa(r.pagamento!.id!);
        await servico.cancelarGastosDaOrigem([acerto], por: 'Ana');
        // De novo não reclama: já não existe.
        await servico.cancelarGastosDaOrigem([acerto], por: 'Ana');
        expect((await servico.carregar()).contasDoMes, isEmpty);
      });

      test(
        'valor bem maior que os outros não pergunta: é conta feita',
        () async {
          for (final (i, valor) in [10.0, 20.0, 30.0, 4000.0].indexed) {
            await servico.lancarGasto(
              colheita(origem: OrigemGasto('colheita', i), valor: valor),
              por: 'Ana',
            );
          }
          expect((await servico.carregar()).contasDoMes, hasLength(4));
        },
      );

      test('vários entram de uma vez, ou nenhum entra', () async {
        await servico.lancarGasto(colheita(), por: 'Ana');
        await expectLater(
          servico.lancarGastos([
            ...turma(['1', '2']),
            colheita(),
          ], por: 'Ana'),
          recusa('já foi lançado'),
        );
        expect((await servico.carregar()).contasDoMes, hasLength(1));

        final entraram = await servico.lancarGastos(
          turma(['1', '2']),
          por: 'Ana',
        );
        expect(entraram.map((r) => r.gasto.numero), [2, 3]);
        expect(entraram.map((r) => r.pagamento!.numeroCheque), ['1', '2']);
        expect((await servico.gastosDaOrigem('colheita')).keys, [41, 50, 51]);
      });

      test(
        'confere antes, sem gravar: até a folha repetida na turma',
        () async {
          expect(await servico.conferirGastos(turma(['1', '2'])), isEmpty);
          expect(await servico.conferirGastos(turma(['1', '2', '1'])), [
            contains('Já existe cheque com o nº 1'),
          ]);
          expect((await servico.carregar()).contasDoMes, isEmpty);
          expect((await servico.carregar()).pagamentos, isEmpty);

          await expectLater(
            servico.lancarGastos(turma(['1', '1']), por: 'Ana'),
            pergunta('Já existe cheque com o nº 1'),
          );
          await servico.lancarGastos(
            turma(['1', '1']),
            por: 'Ana',
            confirmado: true,
          );
          expect((await servico.carregar()).pagamentos, hasLength(2));
        },
      );

      test('cancela todos, ou nenhum se um já saiu do banco', () async {
        final entraram = await servico.lancarGastos(
          turma(['1', '2', '3']),
          por: 'Ana',
        );
        final origens = [for (final r in entraram) r.gasto.origem!];
        final doMeio = entraram[1].pagamento!.id!;
        await servico.darBaixaCheque(
          idPagamento: doMeio,
          diaDesconto: DateTime(2026, 12, 15),
        );
        await expectLater(
          servico.cancelarGastosDaOrigem(origens, por: 'Ana'),
          recusa('cheque 2'),
        );
        expect((await servico.carregar()).contasDoMes, hasLength(3));

        await servico.desfazerBaixa(doMeio);
        await servico.cancelarGastosDaOrigem(origens, por: 'Ana');
        expect((await servico.carregar()).contasDoMes, isEmpty);
        expect((await servico.carregar()).pagamentos, isEmpty);
      });
    });

    test('dois lançamentos ao mesmo tempo ganham números diferentes', () async {
      final lento = _RepoLento();
      final s = DespesasService(lento, agora: () => hoje);
      await s.cadastrarConta(nome: 'Diesel', tipo: TipoConta.variavel);
      await Future.wait([
        for (var i = 1; i <= 5; i++)
          s.lancarGasto(diesel(descricao: 'compra $i'), por: 'Ana'),
      ]);
      final dados = await lento.carregar();
      expect(dados.contasDoMes.map((g) => g.numero).toSet(), {1, 2, 3, 4, 5});
    });

    test('trazer a planilha não apaga o que foi lançado aqui', () async {
      const dez = Competencia(2026, 12);
      const mesesCsv =
          'Qual conta?,Mês da conta,Valor da conta (R\$)\n'
          'Diesel,2026-12,300\nÁgua,2026-12,80\n';
      const pagamentosCsv =
          'Qual conta está pagando?,Como pagou?,Valor pago (R\$),'
          'Data do pagamento (ou da entrega do cheque)\n'
          'Diesel | 2026-12,Pix,300,02/12/2026\n';
      const cadastroCsv = 'Nome da conta,Tipo\nDiesel,Variável\nÁgua,Fixa\n';
      await servico.cadastrarConta(nome: 'Diesel', tipo: TipoConta.variavel);
      await servico.cadastrarConta(nome: 'Uniforme', tipo: TipoConta.variavel);
      final aqui = await servico.lancarGasto(
        diesel(forma: FormaPagamento.pix),
        por: 'Ana',
      );
      Future<PreviaImportacaoDespesas> preparar(String meses, String pag) =>
          servico.prepararImportacaoCsv([
            (nome: 'c.csv', conteudo: cadastroCsv),
            (nome: 'm.csv', conteudo: meses),
            (nome: 'p.csv', conteudo: pag),
          ]);
      final previa = await preparar(mesesCsv, pagamentosCsv);
      expect(previa.gastosDoSistema, 1);
      await servico.confirmarImportacaoCsv(previa);
      var dados = await servico.carregar();
      expect(dados.gastosDe('Diesel', dez).map((g) => g.valor), [400, 300]);
      final daPlanilha = dados.gastosDe('Diesel', dez).last;
      expect(dados.pagamentosDe(daPlanilha).single.valor, 300);
      expect(dados.pagamentosDe(aqui.gasto).single.valor, 400);
      // "Uniforme" não está na planilha nem tem gasto: sai.
      expect(dados.conta('Uniforme'), isNull);

      // O que a pessoa completou aqui fica, e o mesmo arquivo de novo não muda
      // nada.
      await servico.mudarGasto(
        daPlanilha.id!,
        diesel(descricao: 'galão', valor: 300, data: DateTime(2026, 12, 2)),
        por: 'Ana',
      );
      final deNovo = await preparar(mesesCsv, pagamentosCsv);
      expect([
        for (final r in deNovo.resumos) (r.novos, r.alterados, r.saem.length),
      ], everyElement((0, 0, 0)));
      await servico.confirmarImportacaoCsv(deNovo);
      dados = await servico.carregar();
      expect(dados.gastoComId(daPlanilha.id!)!.descricao, 'galão');

      // Linha que sumiu da planilha sai, com aviso antes.
      final semDiesel = await preparar(
        'Qual conta?,Mês da conta,Valor da conta (R\$)\nÁgua,2026-12,80\n',
        'Qual conta está pagando?,Como pagou?\n',
      );
      expect(semDiesel.resumos[0].saem, ['Diesel | 2026-12, R\$ 300,00']);
      expect(semDiesel.resumos[1].saem, hasLength(1));
      await servico.confirmarImportacaoCsv(semDiesel);
      dados = await servico.carregar();
      expect(dados.gastosDe('Diesel', dez).single.id, aqui.gasto.id);
      expect(dados.pagamentos, hasLength(1));
    });

    test(
      'prévia e confirmação de importação CSV contam novos/alterados',
      () async {
        await servico.cadastrarConta(nome: 'Energia', tipo: TipoConta.fixa);
        const csvCadastro =
            'Nome da conta,Tipo,Ainda em uso?,Observação\n'
            'Energia,Variável,TRUE,Mudou tipo\n'
            'Água,Fixa,TRUE,\n';
        final previa = await servico.prepararImportacaoCsv([
          (nome: 'cadastro.csv', conteudo: csvCadastro),
        ]);
        expect(previa.resumos.single.novos, 1);
        expect(previa.resumos.single.alterados, 1);
        expect(previa.abasMantidas, contains('Contas do mês'));

        final res = await servico.confirmarImportacaoCsv(previa);
        expect(res.contas, 2);
        final lido = await servico.carregar();
        expect(lido.conta('Energia')?.tipo, TipoConta.variavel);
      },
    );
  });
}
