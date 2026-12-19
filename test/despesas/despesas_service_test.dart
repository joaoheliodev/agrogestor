import 'dart:convert';

import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_upload_csv.dart';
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

    test('lançar conta do mês repetida pede confirmação para somar', () async {
      await servico.cadastrarConta(nome: 'Energia', tipo: TipoConta.fixa);
      const dez = Competencia(2026, 12);
      await servico.lancarContaDoMes(
        conta: 'Energia',
        mes: dez,
        valor: 500,
        vencimento: DateTime(2026, 12, 15),
      );
      await expectLater(
        servico.lancarContaDoMes(conta: 'Energia', mes: dez, valor: 200),
        throwsA(isA<ValorForaDoComumException>()),
      );
      final r = await servico.lancarContaDoMes(
        conta: 'Energia',
        mes: dez,
        valor: 200,
        confirmado: true,
      );
      expect(r.somou, isTrue);
      expect(r.conta.valor, 700);
    });

    test(
      'pagamento/cheque avisa repetido, falta de conta e pago a mais',
      () async {
        await servico.cadastrarConta(nome: 'Diesel', tipo: TipoConta.variavel);
        const dez = Competencia(2026, 12);

        // Cheque sem número é recusado direto.
        await expectLater(
          servico.lancarPagamento(
            conta: 'Diesel',
            mesDaConta: dez,
            forma: FormaPagamento.cheque,
            valor: 400,
            data: DateTime(2026, 12, 10),
          ),
          throwsA(isA<DadoInvalidoException>()),
        );

        // Sem conta do mês: pede confirmação para criar junto.
        await expectLater(
          servico.lancarPagamento(
            conta: 'Diesel',
            mesDaConta: dez,
            forma: FormaPagamento.cheque,
            valor: 400,
            data: DateTime(2026, 12, 10),
            numeroCheque: '001',
            quemRecebeu: 'Fulano',
          ),
          throwsA(isA<ValorForaDoComumException>()),
        );
        final p1 = await servico.lancarPagamento(
          conta: 'Diesel',
          mesDaConta: dez,
          forma: FormaPagamento.cheque,
          valor: 400,
          data: DateTime(2026, 12, 10),
          numeroCheque: '001',
          quemRecebeu: 'Fulano',
          confirmado: true,
        );
        expect(p1.ajustes, isNotEmpty);

        // Cheque repetido (1 == 001) + pago a mais: pede confirmação.
        await expectLater(
          servico.lancarPagamento(
            conta: 'Diesel',
            mesDaConta: dez,
            forma: FormaPagamento.cheque,
            valor: 100,
            data: DateTime(2026, 12, 11),
            numeroCheque: '1',
          ),
          throwsA(isA<ValorForaDoComumException>()),
        );

        // Dar baixa com extrato divergente ou data antes da entrega pede confirmação.
        final ass = assinaturaDoCheque(p1.pagamento);
        await expectLater(
          servico.darBaixaCheque(
            assinaturaCheque: ass,
            diaDesconto: DateTime(2026, 12, 12),
            valorExtrato: 399,
          ),
          throwsA(isA<ValorForaDoComumException>()),
        );
        await expectLater(
          servico.darBaixaCheque(
            assinaturaCheque: ass,
            diaDesconto: DateTime(2026, 12, 1),
          ),
          throwsA(isA<ValorForaDoComumException>()),
        );
        final baixado = await servico.darBaixaCheque(
          assinaturaCheque: ass,
          diaDesconto: DateTime(2026, 12, 15),
          valorExtrato: 400,
        );
        expect(baixado.dataDesconto, DateTime(2026, 12, 15));
      },
    );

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

  group('parsearMultipartCsv', () {
    List<int> montarMultipart(
      String boundary,
      String nome,
      List<int> conteudo,
    ) {
      final header = utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="arquivos"; filename="$nome"\r\n'
        'Content-Type: text/csv\r\n\r\n',
      );
      final footer = utf8.encode('\r\n--$boundary--\r\n');
      return [...header, ...conteudo, ...footer];
    }

    test('lê arquivo CSV válido', () {
      const b = 'abc123';
      final bytes = montarMultipart(
        b,
        'cadastro.csv',
        utf8.encode('Nome da conta,Tipo\nEnergia,Fixa\n'),
      );
      final arqs = parsearMultipartCsv(bytes, b);
      expect(arqs, hasLength(1));
      expect(arqs.single.nome, 'cadastro.csv');
      expect(arqs.single.conteudo, contains('Energia,Fixa'));
    });

    test('recusa extensão não CSV e conteúdo binário', () {
      const b = 'abc123';
      expect(
        () => parsearMultipartCsv(
          montarMultipart(b, 'planilha.xlsx', utf8.encode('x')),
          b,
        ),
        throwsFormatException,
      );
      expect(
        () => parsearMultipartCsv(
          montarMultipart(b, 'bin.csv', const [65, 0, 66]),
          b,
        ),
        throwsFormatException,
      );
    });
  });
}
