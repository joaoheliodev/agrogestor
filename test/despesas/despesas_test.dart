import 'dart:io';

import 'package:caderno_fazenda/despesas/conferencias.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_repository_mysql.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/planilha_despesas_csv.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:test/test.dart';

import '../ajuda/gastos_exemplo.dart';

// Os CSVs de exemplo têm o cabeçalho real da planilha, mas nomes e valores
// inventados.
const _pasta = 'test/despesas/arquivos';
final _hoje = DateTime(2026, 12, 11);

LeituraDespesas _ler(String arquivo) =>
    lerAbaDespesas(File('$_pasta/$arquivo').readAsStringSync());

DadosDespesas _exemplo() {
  return DadosDespesas(
    contas: _ler('cadastro_de_contas.csv').contas.toList(),
    contasDoMes: _ler('contas_do_mes.csv').contasDoMes.toList(),
    pagamentos: _ler('pagamentos.csv').pagamentos.toList(),
  );
}

void main() {
  group('Competencia', () {
    test('lê os jeitos que o mês aparece', () {
      const out = Competencia(2026, 10);
      for (final texto in [
        'out./2026',
        'out/2026',
        'OUT 2026',
        'outubro de 2026',
        '2026-10',
        '10/2026',
        '01/10/2026',
      ]) {
        expect(Competencia.ler(texto), out, reason: texto);
      }
      expect(Competencia.ler('mês errado'), isNull);
      expect(Competencia.ler('13/2026'), isNull);
      expect(Competencia.ler(''), isNull);
    });

    test('escreve, compara e anda', () {
      const dez = Competencia(2026, 12);
      expect(dez.iso, '2026-12');
      expect(dez.curto, 'dez./2026');
      expect(dez.porExtenso, 'dezembro de 2026');
      expect(dez.seguinte, const Competencia(2027, 1));
      expect(const Competencia(2026, 1).anterior, const Competencia(2025, 12));
      expect(dez.compareTo(const Competencia(2027, 1)), lessThan(0));
    });

    test('chave "Conta | AAAA-MM"', () {
      expect(
        chaveDaConta('Drone', const Competencia(2026, 10)),
        'Drone | 2026-10',
      );
      final (conta, mes) = lerChaveDaConta(' Drone |2026-10 ')!;
      expect(conta, 'Drone');
      expect(mes, const Competencia(2026, 10));
      expect(lerChaveDaConta('Drone 2026-10'), isNull);
      expect(lerChaveDaConta('| 2026-10'), isNull);
    });

    test('formas de pagamento e tipo', () {
      expect(FormaPagamento.ler('cheque'), FormaPagamento.cheque);
      expect(FormaPagamento.ler('Débito'), FormaPagamento.debitoAutomatico);
      expect(FormaPagamento.ler('TED'), FormaPagamento.transferencia);
      expect(FormaPagamento.ler('PIX'), FormaPagamento.pix);
      expect(FormaPagamento.ler('dinheiro'), FormaPagamento.dinheiro);
      expect(FormaPagamento.ler('Cartão de débito'), FormaPagamento.cartao);
      expect(FormaPagamento.ler('fiado'), isNull);
      expect(TipoConta.ler('variavel'), TipoConta.variavel);
      expect(TipoConta.ler('Fixa'), TipoConta.fixa);
      expect(TipoConta.ler('outra'), isNull);
    });
  });

  group('CSV da planilha', () {
    test('descobre a aba e lê o cadastro', () {
      final l = _ler('cadastro_de_contas.csv');
      expect(l.aba, AbaDespesas.cadastro);
      expect(l.contas.map((c) => c.nome), [
        'Aluguel',
        'Combustível',
        'Compras',
        'Drone',
      ]);
      expect(l.contas.first.tipo, TipoConta.fixa);
      expect(l.contas.last.emUso, isFalse);
      expect(l.linhasVazias, 1);
      expect(l.avisos, isEmpty);
    });

    test('lê contas do mês, ignora as automáticas e avisa o que pulou', () {
      final l = _ler('contas_do_mes.csv');
      expect(l.aba, AbaDespesas.contasDoMes);
      expect(l.contasDoMes, hasLength(4));
      final drone = l.contasDoMes.first;
      expect(drone.conta, 'Drone');
      expect(drone.mes, const Competencia(2026, 10));
      expect(drone.valor, 1000);
      expect(drone.vencimento, DateTime(2026, 10, 5));
      expect(drone.observacao, 'Drone exemplo');
      // A linha só com "✓ OK" (fórmula) conta como vazia.
      expect(l.linhasVazias, 1);
      expect(l.avisos, hasLength(1));
      expect(l.avisos.single, contains('mês errado'));
    });

    test('lê pagamentos', () {
      final l = _ler('pagamentos.csv');
      expect(l.aba, AbaDespesas.pagamentos);
      expect(l.pagamentos, hasLength(5));
      final p = l.pagamentos[1];
      expect(p.forma, FormaPagamento.cheque);
      expect(p.numeroCheque, '100002');
      expect(p.dataDesconto, DateTime(2026, 12, 2));
      expect(p.chave, 'Compras | 2026-11');
      expect(l.pagamentos[3].forma, FormaPagamento.pix);
      expect(l.pagamentos[3].observacao, 'troco');
    });

    test('o que não cabe no banco vira aviso', () {
      final contas = lerAbaDespesas(
        'Nome da conta,Tipo,Ainda em uso?,Observação\n'
        '${'N' * 300},Fixa,sim,${'o' * 300}\n',
      );
      expect(contas.contas.single.nome, 'N' * 80);
      expect(contas.contas.single.observacao, 'o' * 255);
      expect(contas.avisos, hasLength(2));
      expect(contas.avisos.first, contains('ficou o começo'));

      final meses = lerAbaDespesas(
        'Qual conta?,Mês da conta,Valor da conta (R\$)\n'
        '${'N' * 300},2026-11,10\n'
        'Luz,2026-11,${'9' * 13}\n'
        'Luz,2026-11,${'9' * 320}\n',
      );
      expect(meses.contasDoMes.single.conta, 'N' * 80);
      expect(meses.avisos, hasLength(3));

      final pagamentos = lerAbaDespesas(
        'Qual conta está pagando?,Como pagou?,Valor pago (R\$),'
        'Nº do cheque,Quem recebeu o cheque\n'
        '${'N' * 300} | 2026-11,Cheque,10,${'1' * 30},${'F' * 200}\n'
        'Luz | 2026-11,Pix,${'9' * 13},,\n',
      );
      final p = pagamentos.pagamentos.single;
      expect(p.conta, 'N' * 80);
      expect(p.numeroCheque, '1' * 20);
      expect(p.quemRecebeu, 'F' * 120);
      expect(pagamentos.avisos, hasLength(4));
    });

    test('recusa CSV que não é de nenhuma aba', () {
      expect(
        () => lerAbaDespesas('Produto,Valor total\nx,1\n'),
        throwsFormatException,
      );
    });

    test('aceita ponto e vírgula e VERDADEIRO/FALSO (Excel em português)', () {
      final l = lerAbaDespesas(
        'Nome da conta;Tipo;Ainda em uso?;Observação\nLuz;Fixa;FALSO;\n',
      );
      expect(l.contas.single.emUso, isFalse);
    });

    test('o que o programa escreve ele lê de volta igual', () {
      final dados = _exemplo();
      final contas = lerAbaDespesas(escreverContasDoMes(dados, _hoje));
      final pagamentos = lerAbaDespesas(escreverPagamentos(dados, _hoje));
      final cadastro = lerAbaDespesas(escreverCadastro(dados));
      expect(cadastro.contas.length, dados.contas.length);
      expect(contas.contasDoMes.length, dados.contasDoMes.length);
      expect(pagamentos.pagamentos.length, dados.pagamentos.length);
      expect(
        pagamentos.pagamentos.map((p) => p.dataDesconto),
        dados.pagamentos.map((p) => p.dataDesconto),
      );
      expect(contas.avisos, isEmpty);
      expect(pagamentos.avisos, isEmpty);
    });

    test('as colunas automáticas saem calculadas', () {
      final csv = escreverPagamentos(_exemplo(), _hoje);
      expect(csv, contains('Cheque aguardando desconto'));
      expect(csv, contains('nº repetido'));
      expect(csv, contains('conta não está em Contas do mês'));
      final contas = escreverContasDoMes(_exemplo(), _hoje);
      expect(contas, contains('Vencida'));
      expect(contas, contains('Paga a mais'));
    });
  });

  group('consultas', () {
    test('situação de cada conta', () {
      final dados = _exemplo();
      final dez = despesasDoMes(dados, const Competencia(2026, 12), _hoje);
      expect(dez.map((s) => s.conta.conta), ['Aluguel', 'Combustível']);
      expect(dez.first.estado, EstadoConta.vencida);
      expect(dez.first.falta, 400);
      expect(dez.last.estado, EstadoConta.aberta);
      final nov = despesasDoMes(dados, const Competencia(2026, 11), _hoje);
      expect(nov.single.pago, 650);
      expect(nov.single.estado, EstadoConta.pagaAMais);
      expect(nov.single.falta, 0);
      expect(nov.single.aviso, contains('R\$ 50,00'));
      final out = despesasDoMes(dados, const Competencia(2026, 10), _hoje);
      expect(out.single.estado, EstadoConta.paga);
    });

    test('cheques aguardando, do mais antigo para o mais novo', () {
      final cheques = chequesAguardando(_exemplo(), _hoje);
      expect(cheques.map((c) => c.dias), [67, 21, 10]);
      expect(cheques.first.muitoTempo, isTrue);
      expect(cheques[1].atencao, isFalse);
    });

    test('contas atrasadas e vencendo', () {
      final lista = vencimentos(_exemplo(), _hoje);
      expect(lista.map((v) => v.situacao.conta.conta), [
        'Aluguel',
        'Combustível',
      ]);
      expect(lista.first.diasParaVencer, -1);
      expect(lista.first.atrasada, isTrue);
      expect(lista.last.diasParaVencer, 4);
      expect(vencimentos(_exemplo(), _hoje, dias: 2), hasLength(1));
    });

    test('comparativo é por caixa: cheque só no mês do desconto', () {
      final c = comparativoDoAno(_exemplo(), 2026);
      expect(c.total.meses[10], 50); // pix em novembro
      expect(c.total.meses[11], 200); // cheque descontado em dezembro
      expect(c.total.total, 250);
      expect(c.chequesSemDesconto, 1480);
      final compras = c.porConta.firstWhere((l) => l.nome == 'Compras');
      expect(compras.total, 250);
      final variavel = c.porTipo.firstWhere((l) => l.nome == 'Variável');
      expect(variavel.total, 250);
      expect(comparativoDoAno(_exemplo(), 2025).total.total, 0);
    });

    test('conferência acha os erros que o chat perguntava', () {
      final tipos = {
        for (final p in conferirDespesas(_exemplo(), _hoje)) p.tipo,
      };
      expect(
        tipos,
        containsAll([
          TipoProblemaDespesa.chequeRepetido,
          TipoProblemaDespesa.semContaDoMes,
          TipoProblemaDespesa.pagoAMais,
          TipoProblemaDespesa.chequeParado,
        ]),
      );
      expect(tipos, isNot(contains(TipoProblemaDespesa.contaForaDoCadastro)));
    });

    test('dar baixa tira o cheque da lista de aguardando', () {
      final dados = _exemplo();
      final i = dados.pagamentos.indexWhere((p) => p.numeroCheque == '100001');
      dados.pagamentos[i] = dados.pagamentos[i].descontadoEm(
        DateTime(2026, 12, 1),
      );
      expect(chequesAguardando(dados, _hoje), hasLength(2));
      expect(comparativoDoAno(dados, 2026).total.meses[11], 1200);
      expect(situacaoDoPagamento(dados.pagamentos[i]), 'Cheque descontado');
      expect(diasComCheque(dados.pagamentos[i], _hoje), 57);
    });

    test('o que impede gravar no banco', () {
      final faltam = ligacoesQueFaltam(_exemplo());
      expect(faltam, contains('"Salários | 2026-12" em Contas do mês'));
      expect(ligacoesQueFaltam(DadosDespesas()), isEmpty);
    });
  });

  group('repositórios', () {
    test('arquivo grava e lê de volta', () async {
      final pasta = await Directory.systemTemp.createTemp('despesas_');
      addTearDown(() => pasta.delete(recursive: true));
      final repo = DespesasRepositoryArquivo(pasta.path, agora: () => _hoje);
      expect((await repo.carregar()).vazio, isTrue);
      await repo.gravar(_exemplo());
      final lido = await DespesasRepositoryArquivo(pasta.path).carregar();
      expect(lido.contas, hasLength(4));
      expect(lido.contasDoMes, hasLength(4));
      expect(lido.pagamentos, hasLength(5));
      expect(File('${pasta.path}/pagamentos.csv').existsSync(), isTrue);
    });

    test(
      'arquivo guarda tudo o que o gasto tem, e não só a planilha',
      () async {
        final pasta = await Directory.systemTemp.createTemp('gastos_');
        addTearDown(() => pasta.delete(recursive: true));
        final repo = DespesasRepositoryArquivo(pasta.path, agora: () => _hoje);
        final dados = gastosDeTodoTipo();
        final gravado = await repo.gravar(dados);
        expect(gravado.contasDoMes.map((g) => g.id), [1, 2, 3]);
        final lido = await DespesasRepositoryArquivo(pasta.path).carregar();
        expect(dadosEmJson(lido), dadosEmJson(gravado));
        expect(lido.contasDoMes[1].pessoas, dados.contasDoMes[1].pessoas);
        expect(
          lido.pagamentos.first.saidaDoBanco,
          dados.saidasDoBanco.first.chave,
        );
      },
    );

    test('pasta de uma versão antiga (só os CSVs) ainda abre', () async {
      final pasta = await Directory.systemTemp.createTemp('antiga_');
      addTearDown(() => pasta.delete(recursive: true));
      final dados = _exemplo();
      File('${pasta.path}/contas_do_mes.csv')
          .writeAsStringSync(escreverContasDoMes(dados, _hoje));
      File('${pasta.path}/cadastro_de_contas.csv')
          .writeAsStringSync(escreverCadastro(dados));
      final repo = DespesasRepositoryArquivo(pasta.path, agora: () => _hoje);
      final lido = await repo.carregar();
      expect(lido.contasDoMes, hasLength(4));
      expect(lido.contasDoMes.every((g) => g.origem!.daPlanilha), isTrue);
      await repo.gravar(lido);
      expect(File('${pasta.path}/gastos.json').existsSync(), isTrue);
    });

    test('gastos.json cortado no meio avisa em vez de começar vazio', () async {
      final pasta = await Directory.systemTemp.createTemp('cortado_');
      addTearDown(() => pasta.delete(recursive: true));
      File('${pasta.path}/gastos.json').writeAsStringSync('{"contas": [{"no');
      await expectLater(
        DespesasRepositoryArquivo(pasta.path).carregar(),
        throwsA(isA<PersistenciaException>()),
      );
    });

    test('id de um gasto apagado não volta a ser usado', () async {
      final repo = DespesasRepositoryMemoria(_exemplo());
      final dados = (await repo.carregar()).copiar();
      final ultimo = dados.contasDoMes.removeLast().id!;
      await repo.gravar(dados);
      final outra = (await repo.carregar()).copiar()
        ..contasDoMes.add(
          const ContaDoMes(
            conta: 'Drone',
            mes: Competencia(2027, 1),
            valor: 10,
          ),
        );
      expect((await repo.gravar(outra)).contasDoMes.last.id, ultimo + 1);
    });

    test('o que foi lido ninguém muda; a cópia muda sem gravar', () async {
      final repo = DespesasRepositoryMemoria(_exemplo());
      final dados = await repo.carregar();
      expect(dados.pagamentos.clear, throwsUnsupportedError);
      dados.copiar().pagamentos.clear();
      expect((await repo.carregar()).pagamentos, hasLength(5));
    });

    test('sem conexão, guarda em arquivo', () {
      expect(
        escolherRepositorioDeDespesas(null),
        isA<DespesasRepositoryArquivo>(),
      );
    });
  });
}
