import 'dart:io';

import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/gravador_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/planilha_despesas_csv.dart';
import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/notas/compras_repository.dart';
import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/notas/planilha_csv.dart';
import 'package:test/test.dart';

void main() {
  late Directory temp;
  late PastasGuardadas pastas;
  late DespesasRepositoryMemoria despesasRepo;
  late GravadorDespesas gravador;
  late ComprasRepositoryMemoria comprasRepo;
  late GuardadoNoComputador guardado;
  var notasSalvasAviso = 0;

  DateTime relogioFixo() => DateTime(2026, 12, 30, 14, 35);

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('guardado_test_');
    pastas = PastasGuardadas(
      arquivoNotas: '${temp.path}/notas_fiscais.csv',
      pastaDespesas: '${temp.path}/despesas',
      arquivoFolha: '${temp.path}/folha/folha_de_pagamento.csv',
      pastaEnviados: '${temp.path}/enviados',
    );
    despesasRepo = DespesasRepositoryMemoria();
    gravador = GravadorDespesas(despesasRepo, agora: relogioFixo);
    comprasRepo = ComprasRepositoryMemoria();
    notasSalvasAviso = 0;
    guardado = GuardadoNoComputador(
      pastas: pastas,
      gravadorDespesas: gravador,
      compras: comprasRepo,
      aoGravarNotas: () => notasSalvasAviso++,
      agora: relogioFixo,
    );
  });

  tearDown(() async {
    // Garante que arquivos com permissão removida no teste possam ser apagados.
    final folha = File(pastas.arquivoFolha);
    if (folha.existsSync()) {
      Process.runSync('chmod', ['u+rw', folha.path]);
    }
    if (temp.existsSync()) {
      await temp.delete(recursive: true);
    }
  });

  Future<void> gravarGastosLocais(DadosDespesas dados) async {
    await DespesasRepositoryArquivo(
      pastas.pastaDespesas,
      agora: relogioFixo,
    ).gravar(dados);
  }

  Future<void> gravarNotasLocais(List<ItemNota> itens) async {
    await File(pastas.arquivoNotas).writeAsString(escreverPlanilha(itens));
  }

  ContaDoMes gastoExemplo({
    int? id = 10,
    String conta = 'Combustível',
    Competencia? mes,
    int numero = 1,
    double valor = 250.0,
    String descricao = 'Diesel S10',
    String observacao = '',
    DateTime? data,
    List<PessoaDoGasto> pessoas = const [],
    OrigemGasto? origem,
  }) => ContaDoMes(
    id: id,
    conta: conta,
    mes: mes ?? Competencia(2026, 12),
    numero: numero,
    valor: valor,
    descricao: descricao,
    observacao: observacao,
    data: data ?? DateTime(2026, 12, 10),
    pessoas: pessoas,
    origem: origem,
  );

  Pagamento pagamentoExemplo({
    int? id = 20,
    String conta = 'Combustível',
    Competencia? mes,
    int numero = 1,
    FormaPagamento forma = FormaPagamento.pix,
    double valor = 250.0,
    DateTime? data,
    String numeroCheque = '',
    String quemRecebeu = 'Posto Inventado',
    String? saidaDoBanco,
  }) => Pagamento(
    id: id,
    conta: conta,
    mesDaConta: mes ?? Competencia(2026, 12),
    numeroDaConta: numero,
    forma: forma,
    valor: valor,
    data: data ?? DateTime(2026, 12, 10),
    numeroCheque: numeroCheque,
    quemRecebeu: quemRecebeu,
    saidaDoBanco: saidaDoBanco,
  );

  ItemNota notaExemplo({
    String produto = 'Adubo Teste 10-10',
    String loja = 'Loja Inventada',
    String nf = '1001',
    double total = 500.0,
    DateTime? data,
  }) => ItemNota(
    produto: produto,
    data: data ?? DateTime(2026, 12, 8),
    quantidade: 10,
    unidade: 'Kg',
    especie: 'Insumos',
    descricao: 'Adubo',
    loja: loja,
    numeroNf: nf,
    valorUnidade: total / 10,
    valorTotal: total,
  );

  test('nada guardado: resumo vazio e envio sem efeitos', () async {
    final resumo = await guardado.conferir();
    expect(resumo.temAlgo, isFalse);
    expect(resumo.temArquivos, isFalse);
    expect(resumo.totalNovos, 0);

    final r = await guardado.mandar(por: 'teste');
    expect(r.gastosEnviados, 0);
    expect(r.notasEnviadas, 0);
    expect(r.pastaDestino, isNull);
    expect(notasSalvasAviso, 0);
  });

  test('só novos: envia gastos, reaproveita/cria contas, recalcula ids e move arquivos', () async {
    // No sistema já existe a conta "combustivel" (minúsculo) com um gasto de numero 1.
    await despesasRepo.gravar(
      DadosDespesas(
        contas: [
          const ContaDespesa(
            id: 1,
            nome: 'Combustível',
            tipo: TipoConta.variavel,
          ),
        ],
        contasDoMes: [
          gastoExemplo(
            id: 1,
            conta: 'Combustível',
            numero: 1,
            descricao: 'Gasolina comum',
            valor: 100.0,
          ),
        ],
      ),
    );

    await gravarGastosLocais(
      DadosDespesas(
        contas: [
          const ContaDespesa(
            id: 50,
            nome: 'combustivel',
            tipo: TipoConta.variavel,
          ),
          const ContaDespesa(id: 51, nome: 'Peças', tipo: TipoConta.variavel),
        ],
        contasDoMes: [
          gastoExemplo(
            id: 77,
            conta: 'combustivel',
            numero: 1,
            valor: 250.0,
            descricao: 'Diesel S10',
          ),
          gastoExemplo(
            id: 78,
            conta: 'Peças',
            numero: 1,
            valor: 80.0,
            descricao: 'Filtro de ar',
          ),
        ],
        pagamentos: [
          pagamentoExemplo(
            id: 88,
            conta: 'combustivel',
            numero: 1,
            valor: 250.0,
          ),
        ],
      ),
    );
    await gravarNotasLocais([
      notaExemplo(nf: '2001', total: 420.0),
      notaExemplo(nf: '2002', total: 180.0, produto: 'Parafuso Teste'),
    ]);

    final resumo = await guardado.conferir();
    expect(resumo.temAlgo, isTrue);
    expect(resumo.gastosNovos, 2);
    expect(resumo.gastos.jaNoSistema, 0);
    expect(resumo.notasNovas, 2);
    expect(resumo.notas.jaNoSistema, 0);

    final envio = await guardado.mandar(por: 'escritório');
    expect(envio.gastosEnviados, 2);
    expect(envio.notasEnviadas, 2);
    expect(notasSalvasAviso, 1);
    expect(envio.avisoMovimento, isNull);
    expect(envio.pastaDestino, '${pastas.pastaEnviados}/2026-12-30-1435');

    // Confere que os arquivos saíram da origem e foram preservados em enviados/.
    expect(File(pastas.arquivoNotas).existsSync(), isFalse);
    expect(File('${pastas.pastaDespesas}/gastos.json').existsSync(), isFalse);
    expect(
      File('${envio.pastaDestino}/notas_fiscais.csv').existsSync(),
      isTrue,
    );
    expect(
      File('${envio.pastaDestino}/despesas/gastos.json').existsSync(),
      isTrue,
    );

    final noSistema = await despesasRepo.carregar();
    expect(noSistema.contas.length, 2);
    expect(noSistema.contasDoMes.length, 3);
    final diesel = noSistema.contasDoMes.firstWhere(
      (g) => g.descricao == 'Diesel S10',
    );
    expect(diesel.conta, 'Combustível');
    expect(diesel.numero, 2);
    expect(diesel.lancadoPor, 'escritório');
    expect(diesel.lancadoEm, relogioFixo());
    final pagsDiesel = noSistema.pagamentosDe(diesel);
    expect(pagsDiesel.length, 1);
    expect(pagsDiesel.single.quemRecebeu, 'Posto Inventado');

    final notasSistema = await comprasRepo.listarTodos();
    expect(notasSistema.length, 2);
  });

  test('só repetidos: não duplica nada e move os arquivos enviados', () async {
    final g = gastoExemplo(id: 1, valor: 150.0);
    final p = pagamentoExemplo(id: 1, valor: 150.0);
    await despesasRepo.gravar(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [g],
        pagamentos: [p],
      ),
    );
    await comprasRepo.adicionar([notaExemplo(nf: '3001', total: 300.0)]);

    await gravarGastosLocais(
      DadosDespesas(
        contas: [const ContaDespesa(id: 99, nome: 'Combustível')],
        contasDoMes: [gastoExemplo(id: 88, numero: 5, valor: 150.0)],
        pagamentos: [pagamentoExemplo(id: 77, numero: 5, valor: 150.0)],
      ),
    );
    await gravarNotasLocais([notaExemplo(nf: '3001', total: 300.0)]);

    final resumo = await guardado.conferir();
    expect(resumo.gastosNovos, 0);
    expect(resumo.gastos.jaNoSistema, 1);
    expect(resumo.notasNovas, 0);
    expect(resumo.notas.jaNoSistema, 1);
    expect(resumo.temAlgo, isFalse);

    final envio = await guardado.mandar(por: 'escritório');
    expect(envio.gastosEnviados, 0);
    expect(envio.notasEnviadas, 0);
    expect(envio.gastosJaNoSistema, 1);
    expect(envio.notasJaNoSistema, 1);
    expect(envio.pastaDestino, isNotNull);
    expect((await despesasRepo.carregar()).contasDoMes.length, 1);
    expect((await comprasRepo.listarTodos()).length, 1);
  });

  test('meio a meio: envia apenas os novos', () async {
    await despesasRepo.gravar(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [gastoExemplo(id: 1, descricao: 'Diesel A', valor: 100.0)],
      ),
    );
    await comprasRepo.adicionar([notaExemplo(nf: '4001', total: 100.0)]);

    await gravarGastosLocais(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [
          gastoExemplo(id: 1, numero: 1, descricao: 'Diesel A', valor: 100.0),
          gastoExemplo(id: 2, numero: 2, descricao: 'Diesel B', valor: 200.0),
        ],
      ),
    );
    await gravarNotasLocais([
      notaExemplo(nf: '4001', total: 100.0),
      notaExemplo(nf: '4002', total: 200.0),
    ]);

    final resumo = await guardado.conferir();
    expect(resumo.gastosNovos, 1);
    expect(resumo.gastos.jaNoSistema, 1);
    expect(resumo.notasNovas, 1);
    expect(resumo.notas.jaNoSistema, 1);

    final envio = await guardado.mandar(por: 'escritório');
    expect(envio.gastosEnviados, 1);
    expect(envio.notasEnviadas, 1);
    expect((await despesasRepo.carregar()).contasDoMes.length, 2);
    expect((await comprasRepo.listarTodos()).length, 2);
  });

  test('dois iguais de verdade: ambos novos quando S=0; segundo vira dúvida quando S>0', () async {
    // Caso 1: S == 0 -> ambos novos.
    await gravarGastosLocais(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [
          gastoExemplo(id: 1, numero: 1, descricao: 'Galão', valor: 50.0),
          gastoExemplo(id: 2, numero: 2, descricao: 'Galão', valor: 50.0),
        ],
      ),
    );
    final resZero = await guardado.conferir();
    expect(resZero.gastosNovos, 2);
    expect(resZero.gastos.duvidas, isEmpty);

    // Envia ambos -> agora S == 2.
    await guardado.mandar(por: 'escritório');
    expect((await despesasRepo.carregar()).contasDoMes.length, 2);

    // Caso 2: S == 1 e L == 2 -> 1 já está no sistema, 1 em dúvida.
    await despesasRepo.gravar(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [
          gastoExemplo(id: 1, numero: 1, descricao: 'Galão', valor: 50.0),
        ],
      ),
    );
    await gravarGastosLocais(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [
          gastoExemplo(id: 1, numero: 1, descricao: 'Galão', valor: 50.0),
          gastoExemplo(id: 2, numero: 2, descricao: 'Galão', valor: 50.0),
        ],
      ),
    );

    final resUm = await guardado.conferir();
    expect(resUm.gastosNovos, 0);
    expect(resUm.gastos.jaNoSistema, 1);
    expect(resUm.gastos.duvidas.length, 1);

    // Sem marcar a dúvida, não envia e não perde o arquivo.
    final semMarcar = await guardado.mandar(por: 'escritório');
    expect(semMarcar.gastosEnviados, 0);
    expect(semMarcar.duvidasNaoMarcadas, 1);
    expect(File('${pastas.pastaDespesas}/gastos.json').existsSync(), isTrue);
    expect((await despesasRepo.carregar()).contasDoMes.length, 1);

    // Marcando a dúvida explicitamente, envia o segundo.
    final marcado = await guardado.mandar(
      por: 'escritório',
      duvidasEscolhidas: {resUm.gastos.duvidas.single.chave},
    );
    expect(marcado.gastosEnviados, 1);
    expect(marcado.duvidasNaoMarcadas, 0);
    expect((await despesasRepo.carregar()).contasDoMes.length, 2);
  });

  test(
    'pagamento diferente vai para Confira à mão e nada é sobrescrito',
    () async {
      await despesasRepo.gravar(
        DadosDespesas(
          contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
          contasDoMes: [gastoExemplo(id: 1, numero: 1, valor: 300.0)],
          pagamentos: [
            pagamentoExemplo(
              id: 1,
              numero: 1,
              forma: FormaPagamento.pix,
              valor: 300.0,
            ),
          ],
        ),
      );
      await gravarGastosLocais(
        DadosDespesas(
          contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
          contasDoMes: [gastoExemplo(id: 10, numero: 1, valor: 300.0)],
          pagamentos: [
            pagamentoExemplo(
              id: 20,
              numero: 1,
              forma: FormaPagamento.dinheiro,
              valor: 300.0,
            ),
          ],
        ),
      );

      final resumo = await guardado.conferir();
      expect(resumo.gastosNovos, 0);
      expect(resumo.gastos.duvidas, isEmpty);
      expect(resumo.gastos.conflitos.length, 1);
      expect(
        resumo.gastos.conflitos.single.noSistema!.pagamentos.single.forma,
        FormaPagamento.pix,
      );

      final envio = await guardado.mandar(por: 'escritório');
      expect(envio.gastosEnviados, 0);
      expect(envio.conflitosRestantes, 1);
      expect(File('${pastas.pastaDespesas}/gastos.json').existsSync(), isTrue);

      final sistema = await despesasRepo.carregar();
      expect(sistema.pagamentos.single.forma, FormaPagamento.pix);
    },
  );

  test('arquivo estragado avisa qual é e não impede a outra fonte', () async {
    await Directory(pastas.pastaDespesas).create(recursive: true);
    await File('${pastas.pastaDespesas}/gastos.json')
        .writeAsString('{quebrado');
    await gravarNotasLocais([notaExemplo(nf: '5001', total: 99.0)]);

    final resumo = await guardado.conferir();
    expect(resumo.erros.length, 1);
    expect(resumo.erros.single.arquivo, 'gastos.json');
    expect(resumo.notasNovas, 1);

    final envio = await guardado.mandar(por: 'escritório');
    expect(envio.erros.length, 1);
    expect(envio.notasEnviadas, 1);
    expect(File(pastas.arquivoNotas).existsSync(), isFalse);
    expect(File('${pastas.pastaDespesas}/gastos.json').existsSync(), isTrue);
  });

  test('valor que o banco não guarda conta como arquivo estragado', () async {
    for (final valor in [-1.0, 1e308]) {
      await gravarGastosLocais(
        DadosDespesas(contasDoMes: [gastoExemplo(valor: valor)]),
      );
      final resumo = await guardado.conferir();
      expect(resumo.erros.single.arquivo, 'gastos.json', reason: '$valor');
      expect(resumo.gastosNovos, 0);
    }
  });

  test('mandar duas vezes seguidas (mesmo copiando os arquivos de volta) não repete', () async {
    final dados = DadosDespesas(
      contas: [const ContaDespesa(id: 1, nome: 'Energia')],
      contasDoMes: [
        gastoExemplo(
          id: 1,
          conta: 'Energia',
          descricao: 'Conta do mês',
          valor: 410.0,
        ),
      ],
      pagamentos: [pagamentoExemplo(id: 1, conta: 'Energia', valor: 410.0)],
    );
    await gravarGastosLocais(dados);
    await gravarNotasLocais([notaExemplo(nf: '6001', total: 120.0)]);

    final primeiro = await guardado.mandar(por: 'escritório');
    expect(primeiro.gastosEnviados, 1);
    expect(primeiro.notasEnviadas, 1);

    // Segunda chamada imediata (pasta vazia).
    final segundo = await guardado.mandar(por: 'escritório');
    expect(segundo.gastosEnviados, 0);
    expect(segundo.notasEnviadas, 0);

    // Copia os mesmos arquivos de volta e manda de novo.
    await gravarGastosLocais(dados);
    await gravarNotasLocais([notaExemplo(nf: '6001', total: 120.0)]);
    final terceiro = await guardado.mandar(por: 'escritório');
    expect(terceiro.gastosEnviados, 0);
    expect(terceiro.notasEnviadas, 0);
    expect(terceiro.gastosJaNoSistema, 1);
    expect(terceiro.notasJaNoSistema, 1);

    expect((await despesasRepo.carregar()).contasDoMes.length, 1);
    expect((await comprasRepo.listarTodos()).length, 1);
  });

  test('alguém lança no meio entre conferir e mandar: não duplica', () async {
    await gravarGastosLocais(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [gastoExemplo(id: 1, valor: 175.0)],
        pagamentos: [pagamentoExemplo(id: 1, valor: 175.0)],
      ),
    );
    await gravarNotasLocais([notaExemplo(nf: '7001', total: 210.0)]);

    final previa = await guardado.conferir();
    expect(previa.gastosNovos, 1);
    expect(previa.notasNovas, 1);

    // Outra pessoa lança os mesmos itens online antes do clique em "Mandar".
    await despesasRepo.gravar(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [gastoExemplo(id: 1, valor: 175.0)],
        pagamentos: [pagamentoExemplo(id: 1, valor: 175.0)],
      ),
    );
    await comprasRepo.adicionar([notaExemplo(nf: '7001', total: 210.0)]);

    final envio = await guardado.mandar(por: 'escritório');
    expect(envio.gastosEnviados, 0);
    expect(envio.notasEnviadas, 0);
    expect((await despesasRepo.carregar()).contasDoMes.length, 1);
    expect((await comprasRepo.listarTodos()).length, 1);
  });

  test('a folha nunca é aberta, lida nem movida', () async {
    final folha = File(pastas.arquivoFolha);
    await folha.parent.create(recursive: true);
    await folha.writeAsString('SEGREDO_SALARIO_INVENTADO;99999');
    Process.runSync('chmod', ['000', folha.path]);

    await gravarNotasLocais([notaExemplo(nf: '8001', total: 55.0)]);

    final resumo = await guardado.conferir();
    expect(resumo.temArquivoFolha, isTrue);
    expect(resumo.erros, isEmpty);
    expect(resumo.notasNovas, 1);

    final envio = await guardado.mandar(por: 'escritório');
    expect(envio.notasEnviadas, 1);
    expect(folha.existsSync(), isTrue);
  });

  test(
    'falha ao mover para enviados avisa sem desfazer o que foi gravado',
    () async {
      // Cria um arquivo comum onde deveria ser o diretório de enviados.
      await File(pastas.pastaEnviados).writeAsString('bloqueio');
      await gravarNotasLocais([notaExemplo(nf: '9001', total: 75.0)]);

      final envio = await guardado.mandar(por: 'escritório');
      expect(envio.notasEnviadas, 1);
      expect(envio.pastaDestino, isNull);
      expect(envio.avisoMovimento, isNotNull);
      expect(File(pastas.arquivoNotas).existsSync(), isTrue);
      expect((await comprasRepo.listarTodos()).length, 1);
    },
  );

  test('gasto que fala de pessoas da equipe só vai à mão', () async {
    await gravarGastosLocais(
      DadosDespesas(
        contas: [const ContaDespesa(id: 2, nome: 'Saúde')],
        contasDoMes: [
          gastoExemplo(
            id: 2,
            conta: 'Saúde',
            descricao: 'Consulta',
            valor: 200.0,
            pessoas: const [PessoaDoGasto(1, 200.0)],
          ),
        ],
      ),
    );

    final resumo = await guardado.conferir();
    expect(resumo.gastosNovos, 0);
    expect(resumo.gastos.conflitos.single.noSistema, isNull);

    await guardado.mandar(por: 'escritório');
    expect((await despesasRepo.carregar()).contasDoMes, isEmpty);
  });

  test('gasto igual que ganhou as pessoas no sistema já está lá', () async {
    DadosDespesas com(List<PessoaDoGasto> pessoas) => DadosDespesas(
      contas: [const ContaDespesa(id: 1, nome: 'Saúde')],
      contasDoMes: [gastoExemplo(id: 1, conta: 'Saúde', pessoas: pessoas)],
    );
    await despesasRepo.gravar(com(const [PessoaDoGasto(1, 250.0)]));
    await gravarGastosLocais(com(const []));

    final resumo = await guardado.conferir();
    expect(resumo.gastos.jaNoSistema, 1);
    expect(resumo.temAlgo, isFalse);
  });

  test('tipo fixo aqui e variável lá: vale o do sistema', () async {
    await despesasRepo.gravar(
      DadosDespesas(contas: [const ContaDespesa(id: 1, nome: 'Frete')]),
    );
    await gravarGastosLocais(
      DadosDespesas(
        contas: [
          const ContaDespesa(id: 1, nome: 'Frete', tipo: TipoConta.fixa),
        ],
        contasDoMes: [gastoExemplo(id: 1, conta: 'Frete')],
      ),
    );
    expect((await guardado.mandar(por: 'escritório')).gastosEnviados, 1);
    final conta = (await despesasRepo.carregar()).contas.single;
    expect(conta.tipo, TipoConta.variavel);
  });

  test('conta fixa que já tem gasto no mês vira dúvida, mesmo com outro '
      'valor', () async {
    DadosDespesas com(TipoConta tipo, double valor) => DadosDespesas(
      contas: [ContaDespesa(id: 1, nome: 'Energia', tipo: tipo)],
      contasDoMes: [
        gastoExemplo(id: 1, conta: 'Energia', descricao: '', valor: valor),
      ],
    );
    await gravarGastosLocais(com(TipoConta.fixa, 410));

    await despesasRepo.gravar(com(TipoConta.fixa, 412.5));
    final fixa = await guardado.conferir();
    expect(fixa.gastos.duvidas.single.noSistema!.gasto.valor, 412.5);

    await despesasRepo.gravar(com(TipoConta.variavel, 412.5));
    expect((await guardado.conferir()).gastosNovos, 1);
  });

  test('lê pasta antiga só com os 3 CSVs de despesas', () async {
    await Directory(pastas.pastaDespesas).create(recursive: true);
    await File('${pastas.pastaDespesas}/cadastro_de_contas.csv').writeAsString(
      escreverCadastro(
        DadosDespesas(
          contas: [const ContaDespesa(nome: 'Luz', tipo: TipoConta.fixa)],
        ),
      ),
    );
    await File('${pastas.pastaDespesas}/contas_do_mes.csv').writeAsString(
      escreverContasDoMes(
        DadosDespesas(
          contas: [const ContaDespesa(nome: 'Luz', tipo: TipoConta.fixa)],
          contasDoMes: [
            ContaDoMes(
              conta: 'Luz',
              mes: Competencia(2026, 12),
              valor: 320.0,
              observacao: 'Medidor A',
            ),
          ],
        ),
        relogioFixo(),
      ),
    );
    await File('${pastas.pastaDespesas}/pagamentos.csv')
        .writeAsString(escreverPagamentos(DadosDespesas(), relogioFixo()));

    final resumo = await guardado.conferir();
    expect(resumo.erros, isEmpty);
    expect(resumo.gastosNovos, 1);

    final envio = await guardado.mandar(por: 'escritório');
    expect(envio.gastosEnviados, 1);
    expect(
      File('${envio.pastaDestino}/despesas/cadastro_de_contas.csv')
          .existsSync(),
      isTrue,
    );
    expect(
      File('${envio.pastaDestino}/despesas/contas_do_mes.csv').existsSync(),
      isTrue,
    );
    expect(
      File('${envio.pastaDestino}/despesas/pagamentos.csv').existsSync(),
      isTrue,
    );
  });

  test(
    'mesmo gasto em outro dia vira dúvida e, marcado, os dois ficam',
    () async {
      await despesasRepo.gravar(
        DadosDespesas(
          contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
          contasDoMes: [
            gastoExemplo(
              id: 1,
              numero: 1,
              valor: 200.0,
              descricao: 'Diesel',
              data: DateTime(2026, 12, 5),
            ),
          ],
        ),
      );
      await gravarGastosLocais(
        DadosDespesas(
          contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
          contasDoMes: [
            gastoExemplo(
              id: 10,
              numero: 1,
              valor: 200.0,
              descricao: 'Diesel',
              data: DateTime(2026, 12, 15),
            ),
          ],
        ),
      );

      final resumo = await guardado.conferir();
      expect(resumo.gastosNovos, 0);
      expect(resumo.gastos.jaNoSistema, 0);
      expect(resumo.gastos.duvidas, hasLength(1));
      expect(resumo.gastos.conflitos, isEmpty);

      final semMarcar = await guardado.mandar(por: 'escritório');
      expect(semMarcar.gastosEnviados, 0);
      expect(semMarcar.gastosMovidos, isFalse);
      expect((await despesasRepo.carregar()).contasDoMes.length, 1);

      final envio = await guardado.mandar(
        por: 'escritório',
        duvidasEscolhidas: {resumo.gastos.duvidas.single.chave},
      );
      expect(envio.gastosEnviados, 1);
      expect(envio.gastosMovidos, isTrue);
      expect((await despesasRepo.carregar()).contasDoMes.length, 2);
    },
  );

  test(
    'gasto digitado de novo no site com outra observação vira dúvida',
    () async {
      DadosDespesas com(List<ContaDoMes> gastos) => DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: gastos,
      );
      ContaDoMes gasto(int id, String observacao) => ContaDoMes(
        id: id,
        conta: 'Combustível',
        mes: Competencia(2026, 12),
        numero: id,
        valor: 200,
        descricao: 'Diesel',
        data: DateTime(2026, 12, 5),
        observacao: observacao,
      );
      await despesasRepo.gravar(com([gasto(1, 'digitado no site')]));
      await gravarGastosLocais(
        com([gastoExemplo(id: 1, valor: 200, descricao: 'Diesel do trator')]),
      );
      expect((await guardado.conferir()).gastos.duvidas, hasLength(1));

      await gravarGastosLocais(com([gasto(1, '')]));
      final um = await guardado.conferir();
      expect(um.gastosNovos, 0);
      expect(um.gastos.duvidas, hasLength(1));

      // O do sistema já é par de um idêntico daqui: o outro é mesmo novo.
      await gravarGastosLocais(
        com([gasto(1, 'digitado no site'), gasto(2, 'outro posto')]),
      );
      final dois = await guardado.conferir();
      expect(dois.gastos.jaNoSistema, 1);
      expect(dois.gastosNovos, 1);
      expect(dois.gastos.duvidas, isEmpty);
    },
  );

  test('origem com id local não-planilha é limpa ao enviar', () async {
    await gravarGastosLocais(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Colheita')],
        contasDoMes: [
          gastoExemplo(
            id: 1,
            conta: 'Colheita',
            descricao: 'Acerto local',
            valor: 150.0,
            origem: const OrigemGasto('colheita', 5),
          ),
        ],
      ),
    );

    final envio = await guardado.mandar(por: 'escritório');
    expect(envio.gastosEnviados, 1);
    final salvo = (await despesasRepo.carregar()).contasDoMes.single;
    expect(salvo.origem, isNull);
  });

  test(
    'notas_fiscais.csv com linha malformada mostra aviso e não move o arquivo',
    () async {
      final csv = [
        cabecalhoDaPlanilha.join(','),
        'Produto Bom,10/12/2026,2,Unidade,Geral,Desc,Loja Teste,123,50,100,Nota fiscal,',
        ',10/12/2026,1,Unidade,Geral,Desc,Loja Teste,124,25,25,Nota fiscal,',
      ].join('\n');
      await File(pastas.arquivoNotas).writeAsString(csv);

      final resumo = await guardado.conferir();
      expect(resumo.temAlgo, isTrue);
      expect(resumo.notasNovas, 1);
      expect(resumo.notas.avisos.length, 1);

      final envio = await guardado.mandar(por: 'escritório');
      expect(envio.notasEnviadas, 1);
      expect(envio.avisosNotas, 1);
      expect(envio.notasMovidas, isFalse);
      expect(envio.pastaDestino, isNull);
      expect(File(pastas.arquivoNotas).existsSync(), isTrue);
      expect((await comprasRepo.listarTodos()).length, 1);
    },
  );

  test('notas_fiscais.csv vazio não quebra e não move arquivo', () async {
    await File(pastas.arquivoNotas).writeAsString('');
    final resumo = await guardado.conferir();
    expect(resumo.temAlgo, isFalse);
    expect(resumo.erros, isEmpty);
    expect(resumo.notas.avisos, isEmpty);

    final envio = await guardado.mandar(por: 'escritório');
    expect(envio.notasEnviadas, 0);
    expect(envio.notasMovidas, isFalse);
    expect(File(pastas.arquivoNotas).existsSync(), isTrue);
  });

  test(
    '1 novo + 1 conflito mantém pasta de despesas e não marca gastosMovidos',
    () async {
      await despesasRepo.gravar(
        DadosDespesas(
          contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
          contasDoMes: [
            gastoExemplo(id: 1, numero: 1, descricao: 'Diesel A', valor: 300.0),
          ],
          pagamentos: [
            pagamentoExemplo(
              id: 1,
              numero: 1,
              forma: FormaPagamento.pix,
              valor: 300.0,
            ),
          ],
        ),
      );
      await gravarGastosLocais(
        DadosDespesas(
          contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
          contasDoMes: [
            gastoExemplo(
              id: 10,
              numero: 1,
              descricao: 'Diesel A',
              valor: 300.0,
            ),
            gastoExemplo(
              id: 11,
              numero: 2,
              descricao: 'Diesel B',
              valor: 120.0,
            ),
          ],
          pagamentos: [
            pagamentoExemplo(
              id: 20,
              numero: 1,
              forma: FormaPagamento.dinheiro,
              valor: 300.0,
            ),
          ],
        ),
      );
      await gravarNotasLocais([notaExemplo(nf: '9100', total: 80.0)]);

      final envio = await guardado.mandar(por: 'escritório');
      expect(envio.gastosEnviados, 1);
      expect(envio.notasEnviadas, 1);
      expect(envio.conflitosRestantes, 1);
      expect(envio.gastosMovidos, isFalse);
      expect(envio.notasMovidas, isTrue);
      expect(File('${pastas.pastaDespesas}/gastos.json').existsSync(), isTrue);
      expect(File(pastas.arquivoNotas).existsSync(), isFalse);
      expect(
        File('${envio.pastaDestino}/notas_fiscais.csv').existsSync(),
        isTrue,
      );
      expect(
        File('${envio.pastaDestino}/despesas/gastos.json').existsSync(),
        isFalse,
      );
    },
  );

  test('1 novo + 1 dúvida não marcada mantém pasta de despesas', () async {
    await despesasRepo.gravar(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [
          gastoExemplo(id: 1, numero: 1, descricao: 'Galão', valor: 50.0),
        ],
      ),
    );
    await gravarGastosLocais(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [
          gastoExemplo(id: 10, numero: 1, descricao: 'Galão', valor: 50.0),
          gastoExemplo(id: 11, numero: 2, descricao: 'Galão', valor: 50.0),
          gastoExemplo(id: 12, numero: 3, descricao: 'Filtro', valor: 90.0),
        ],
      ),
    );

    final envio = await guardado.mandar(por: 'escritório');
    expect(envio.gastosEnviados, 1);
    expect(envio.duvidasNaoMarcadas, 1);
    expect(envio.gastosMovidos, isFalse);
    expect(File('${pastas.pastaDespesas}/gastos.json').existsSync(), isTrue);
  });

  test('chave de conflito enviada como dúvida não é gravada', () async {
    await despesasRepo.gravar(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [
          gastoExemplo(id: 1, numero: 1, descricao: 'Diesel A', valor: 300.0),
        ],
        pagamentos: [
          pagamentoExemplo(
            id: 1,
            numero: 1,
            forma: FormaPagamento.pix,
            valor: 300.0,
          ),
        ],
      ),
    );
    await gravarGastosLocais(
      DadosDespesas(
        contas: [
          const ContaDespesa(id: 1, nome: 'Combustível'),
          const ContaDespesa(id: 3, nome: 'Saúde'),
        ],
        contasDoMes: [
          gastoExemplo(id: 10, numero: 1, descricao: 'Diesel A', valor: 300.0),
          gastoExemplo(
            id: 12,
            conta: 'Saúde',
            descricao: 'Consulta',
            valor: 200.0,
            pessoas: const [PessoaDoGasto(99, 200.0)],
          ),
        ],
        pagamentos: [
          pagamentoExemplo(
            id: 20,
            numero: 1,
            forma: FormaPagamento.dinheiro,
            valor: 300.0,
          ),
        ],
      ),
    );

    final resumo = await guardado.conferir();
    expect(resumo.gastos.conflitos.length, 2);
    final chavesForjadas = {for (final c in resumo.gastos.conflitos) c.chave};

    final envio = await guardado.mandar(
      por: 'escritório',
      duvidasEscolhidas: chavesForjadas,
    );
    expect(envio.gastosEnviados, 0);
    expect(envio.conflitosRestantes, 2);
    expect((await despesasRepo.carregar()).contasDoMes.length, 1);
  });

  group('guardar os arquivos depois de conferir', () {
    test('o que sobrou vai para enviados, e o aviso some', () async {
      DadosDespesas com(DateTime dia) => DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [gastoExemplo(id: 1, data: dia)],
      );
      await despesasRepo.gravar(com(DateTime(2026, 12, 5)));
      await gravarGastosLocais(com(DateTime(2026, 12, 15)));
      expect((await guardado.conferir()).temAlgo, isTrue);

      final r = await guardado.guardarArquivos();
      expect(r.aviso, isNull);
      expect(File('${r.pasta}/despesas/gastos.json').existsSync(), isTrue);
      expect((await guardado.conferir()).temArquivos, isFalse);
      expect((await despesasRepo.carregar()).contasDoMes, hasLength(1));
    });

    test('arquivo que não abre também sai do caminho', () async {
      await Directory(pastas.pastaDespesas).create(recursive: true);
      await File('${pastas.pastaDespesas}/gastos.json').writeAsString('{ruim');
      await File(pastas.arquivoNotas).writeAsString('nada a ver');
      expect((await guardado.conferir()).erros, hasLength(2));

      final r = await guardado.guardarArquivos();
      expect(
        File('${r.pasta}/despesas/gastos.json').readAsStringSync(),
        '{ruim',
      );
      expect(File('${r.pasta}/notas_fiscais.csv').existsSync(), isTrue);
      expect((await guardado.conferir()).temAlgo, isFalse);
    });

    test('com algo novo, manda primeiro', () async {
      await gravarNotasLocais([notaExemplo()]);
      final r = await guardado.guardarArquivos();
      expect(r.pasta, isNull);
      expect(r.aviso, contains('Mande antes'));
      expect(File(pastas.arquivoNotas).existsSync(), isTrue);
    });
  });
}
