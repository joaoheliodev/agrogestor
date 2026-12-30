import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show hojeEmBrasilia;
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show dataIso;
import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../ajuda/extrato_exemplo.dart';
import '../ajuda/recibo_exemplo.dart';
import '../extrato_pdf/ler_pdf.dart';
import 'painel_de_teste.dart';

final _tags = RegExp('<[^>]*>');
final _espacos = RegExp(r'\s+');

/// O que a pessoa lê numa página: sem as tags e com os espaços juntos.
String _texto(String html) => html
    .replaceAll(_tags, ' ')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&#47;', '/')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll(_espacos, ' ');

/// Como ficam os recibos depois de voltar uma cópia dos dados.
class _SemAsFotos extends RecibosRepositoryMemoria {
  @override
  Future<List<Recibo>> doGasto(int idGasto) async => [
    Recibo(
      id: 1,
      idGasto: idGasto,
      nome: 'nota do posto.png',
      formato: FormatoRecibo.png,
      tamanho: 1000,
      por: 'Ciclana',
      em: DateTime(2026, 12, 23),
      temFoto: false,
    ),
  ];
}

/// A tela Gastos de ponta a ponta: o formulário entra pelo servidor, como o
/// navegador manda, e a página que volta é conferida.
void main() {
  late Repositorios repos;
  late DespesasRepositoryMemoria despesas;
  late RecibosRepositoryMemoria recibos;
  late PainelDeTeste painel;

  final hoje = hojeEmBrasilia();
  final esteMes = Competencia.de(hoje);
  DateTime atras(int dias) => DateTime(hoje.year, hoje.month, hoje.day - dias);

  setUp(() async {
    repos = Repositorios.memoria();
    despesas = DespesasRepositoryMemoria();
    recibos = RecibosRepositoryMemoria();
    painel = await PainelDeTeste.ligar(
      repos,
      despesas: despesas,
      recibos: recibos,
    );
  });

  tearDown(() => painel.desligar());

  Future<String> ver(
    String parte, {
    Map<String, String> mais = const {},
  }) => painel.abrir(
    '${Uri(path: '/', queryParameters: {'aba': 'despesas', 'ver': parte, ...mais})}',
  );

  Future<Uri> mandar(
    String acao,
    Map<String, Object> formulario, {
    List<ArquivoEnviado>? arquivos,
  }) => painel.mandar('gastos/$acao', formulario, arquivos: arquivos);

  ArquivoEnviado foto(String nome, [int marca = 0, int? tamanho]) =>
      ArquivoEnviado('recibos', nome, fotoDeTeste(marca, tamanho));

  Map<String, String> gasto({
    String descricao = '200 litros de diesel',
    String conta = '+novo',
    String contaNova = 'Combustível',
    String valor = '1.250,00',
    int diasAtras = 0,
    String forma = 'Pix',
    Map<String, String> mais = const {},
  }) => {
    'descricao': descricao,
    'conta': conta,
    if (conta == '+novo') 'conta_nova': contaNova,
    'valor': valor,
    'data': dataIso(atras(diasAtras)),
    'forma': forma,
    ...mais,
  };

  /// Lança um gasto que tem de dar certo e devolve ele.
  Future<ContaDoMes> lancar(Map<String, Object> campos) async {
    final foi = await mandar('lancar', campos);
    expect(foi.queryParameters['erro'], isNull);
    return (await despesas.carregar()).contasDoMes.last;
  }

  Future<PessoaEquipe> pessoa(String nome) =>
      repos.pessoas.salvar(PessoaEquipe(nome: nome));

  /// O resumo do que a [tela] mostra, que o formulário de [acao] manda de
  /// volta.
  String visto(String tela, String acao) => RegExp(
    'action="/acao/gastos/$acao".*?name="visto" value="([^"]+)"',
    dotAll: true,
  ).firstMatch(tela)![1]!;

  test('funcionário que não é da lista não some do gasto calado', () async {
    final alguem = await pessoa('Fulano');
    for (final ninguem in ['abc', '1.5', '9' * 20]) {
      final foi = await mandar('lancar', {
        ...gasto(),
        'pessoas': ['${alguem.id}', ninguem],
      });
      expect(
        foi.queryParameters['erro'],
        'Escolha um funcionário da lista.',
        reason: ninguem,
      );
    }
    expect((await despesas.carregar()).contasDoMes, isEmpty);
  });

  test('número absurdo é recusado em todos os formulários', () async {
    final alguem = await pessoa('Fulano');
    final g = await lancar(gasto(mais: {'pessoas': '${alguem.id}'}));
    final pago = (await despesas.carregar()).pagamentos.single;
    final aberto = await lancar(gasto(descricao: 'Outro', forma: 'nao'));
    for (final absurdo in ['9' * 13, '9' * 307, '9' * 320, '-${'9' * 320}']) {
      for (final (acao, campos) in [
        ('lancar', gasto(valor: absurdo)),
        ('lancar', gasto(valor: absurdo, mais: {'pessoas': '${alguem.id}'})),
        (
          'mudar',
          gasto(
            conta: 'Combustível',
            valor: absurdo,
            mais: {'id_gasto': '${g.id}', 'pessoas': '${alguem.id}'},
          ),
        ),
        (
          'pagar',
          {
            'id_gasto': '${aberto.id}',
            'valor': absurdo,
            'data': dataIso(hoje),
            'forma': 'Pix',
          },
        ),
        (
          'mudar-pagamento',
          {
            'id_pagamento': '${pago.id}',
            'valor': absurdo,
            'data': dataIso(hoje),
            'forma': 'Pix',
          },
        ),
        ('saldo', {'saldo': absurdo}),
        ('fixo-definir', {'conta': 'Combustível', 'valor': absurdo}),
        (
          'fixo-definir',
          {'conta': 'Combustível', 'valor': '10,00', 'variacao': absurdo},
        ),
      ]) {
        final foi = await mandar(acao, {...campos, 'confirmado': 'on'});
        expect(
          foi.queryParameters['erro'],
          isNotNull,
          reason: '$acao com ${absurdo.length} algarismos',
        );
        expect(foi.queryParameters['erro']!.length, lessThan(200));
      }
    }
    expect((await despesas.carregar()).contasDoMes, hasLength(2));
  });

  group('lançar um gasto', () {
    test('pago no Pix: cria o tipo na hora e aparece no extrato', () async {
      final foi = await mandar(
        'lancar',
        gasto(mais: {'quem_recebeu': 'Posto do trevo', 'observacao': 'Trator'}),
      );

      expect(
        foi.queryParameters['ok'],
        'Gasto salvo: 200 litros de diesel, R\$ 1.250,00.',
      );
      final dados = await despesas.carregar();
      expect(dados.contas.single.nome, 'Combustível');
      expect(dados.contasDoMes.single.lancadoPor, 'painel do escritório');
      expect(dados.pagamentos.single.forma, FormaPagamento.pix);

      expect(_texto(await painel.abrir('$foi')), contains('Últimos lançados'));
      final extrato = _texto(await ver('extrato'));
      expect(extrato, contains('200 litros de diesel Combustível'));
      expect(extrato, contains('Pix em ${formatarData(hoje)}'));
      expect(extrato, contains('Para Posto do trevo'));
      expect(extrato, contains('Já pago R\$ 1.250,00'));
    });

    test('no segundo gasto o tipo já está na lista para escolher', () async {
      await lancar(gasto());
      final tela = await ver('lancar');
      expect(tela, contains('<option value="Combustível"'));
      await lancar(gasto(conta: 'Combustível', valor: '90,00', diasAtras: 1));
      expect((await despesas.carregar()).contas, hasLength(1));
    });

    test(
      'falta escolher como pagou: volta com o motivo e nada salvo',
      () async {
        final foi = await mandar('lancar', gasto()..remove('forma'));
        expect(foi.queryParameters['erro'], startsWith('Diga como pagou.'));
        expect(foi.queryParameters['ver'], 'lancar');
        expect((await despesas.carregar()).contasDoMes, isEmpty);
      },
    );

    test(
      'sem dizer o que foi, pede para escrever ou marcar que não sabe',
      () async {
        final foi = await mandar('lancar', gasto(descricao: ''));
        expect(foi.queryParameters['erro'], contains('Não sei o que foi'));
        expect((await despesas.carregar()).contasDoMes, isEmpty);
      },
    );

    test('data opcional que não existe avisa em vez de sumir', () async {
      for (final (campo, data, forma, aviso) in [
        ('vencimento', '20266-01-05', 'nao', 'o dia em que vence'),
        ('data_pagamento', '2026-02-31', 'Pix', 'o dia em que pagou'),
        ('bom_para', '05/01', 'Cheque', 'o "bom para" do cheque'),
      ]) {
        final foi = await mandar(
          'lancar',
          gasto(forma: forma, mais: {'numero_cheque': '12', campo: data}),
        );
        expect(
          foi.queryParameters['erro'],
          'Confira $aviso: essa data não existe.',
        );
      }
      expect((await despesas.carregar()).contasDoMes, isEmpty);
    });

    test('texto enorme colado por engano não volta inteiro', () async {
      final enorme = 'x' * 70000;
      for (final formulario in [
        gasto(conta: enorme),
        gasto(valor: enorme),
        gasto(mais: {'mes': enorme}),
      ]) {
        final foi = await mandar('lancar', formulario);
        expect(foi.queryParameters['erro'], isNotNull);
        expect('$foi'.length, lessThan(3000));
      }
    });

    test('igual a outro do mesmo dia só salva depois de "Conferi"', () async {
      await lancar(gasto());
      final repetido = gasto(conta: 'Combustível');

      final foi = await mandar('lancar', repetido);
      expect(
        foi.queryParameters['erro'],
        endsWith(
          'Se é outro, confirme. Se está certo, marque "Conferi" e salve de '
          'novo.',
        ),
      );
      expect((await despesas.carregar()).contasDoMes, hasLength(1));
      expect(await painel.abrir('$foi'), contains('Conferi, pode salvar'));

      await lancar({...repetido, 'confirmado': 'sim'});
      expect((await despesas.carregar()).contasDoMes, hasLength(2));
    });

    test('o que a pessoa escreve não vira código na página', () async {
      final g = await lancar(
        gasto(
          descricao: '<script>alert(1)</script> "x"',
          contaNova: '<b>T</b>',
        ),
      );
      for (final tela in [
        await ver('extrato'),
        await ver('lancar'),
        await ver('gasto', mais: {'id': '${g.id}'}),
        await ver('tipos'),
      ]) {
        expect(tela, isNot(contains('<script>alert')));
        expect(tela, isNot(contains('<b>T</b>')));
      }
    });

    test('ainda não pagou: fica em Para resolver até pagar', () async {
      final g = await lancar(
        gasto(
          descricao: 'Revisão da máquina',
          forma: 'nao',
          diasAtras: 5,
          mais: {'vencimento': dataIso(atras(2))},
        ),
      );
      final resolver = _texto(await ver('resolver'));
      expect(resolver, contains('Para pagar, 1 conta atrasada'));
      expect(
        resolver,
        contains(
          'Revisão da máquina , falta pagar R\$ 1.250,00 Venceu há 2 dias '
          '(${formatarData(atras(2))})',
        ),
      );

      final foi = await mandar('pagar', {
        'id_gasto': '${g.id}',
        'valor': '1.250,00',
        'data_pagamento': dataIso(hoje),
        'forma': 'Boleto',
      });
      expect(foi.queryParameters['ok'], 'Pagamento salvo.');
      expect(await ver('resolver'), contains('Nada para resolver'));
      expect(_texto(await painel.abrir('$foi')), contains('Boleto em'));
    });
  });

  group('não sei o que foi', () {
    test('fica avisado no extrato até alguém explicar', () async {
      final g = await lancar({
        'nao_sei': 'sim',
        'valor': '385,00',
        'data': dataIso(hoje),
        'forma': 'Pix',
      });
      expect(g.semExplicacao, isTrue);

      var extrato = _texto(await ver('extrato'));
      expect(extrato, contains('1 pagamento que ninguém explicou'));
      expect(extrato, contains('Não identificado Ninguém explicou'));
      final inicio = _texto(await painel.abrir('/'));
      expect(inicio, contains('1 coisa para resolver nos gastos'));
      expect(inicio, contains('1 pagamento sem explicação.'));

      final foi = await mandar('explicar', {
        'id_gasto': '${g.id}',
        'explicacao': 'Conserto da bomba',
        'volta': 'resolver',
      });
      expect(foi.queryParameters['ver'], 'resolver');
      extrato = _texto(await ver('extrato'));
      expect(
        extrato,
        contains('Não identificado Explicação: Conserto da bomba'),
      );
      expect(extrato, isNot(contains('ninguém explicou')));
      expect(
        _texto(await painel.abrir('/')),
        isNot(contains('para resolver nos')),
      );
    });

    test('quem escolhe esse nome como tipo também fica avisado', () async {
      final g = await lancar(
        gasto(descricao: 'Algum pix', contaNova: 'nao identificado'),
      );
      expect((g.conta, g.semExplicacao), ('Não identificado', true));
      // E ele não aparece como um tipo para escolher.
      expect(
        await ver('lancar'),
        isNot(contains('<option value="Não identificado"')),
      );
      expect(_texto(await ver('tipos')), isNot(contains('Não identificado')));
    });
  });

  group('cheque', () {
    test(
      'sem dia para cair: espera, compromete o saldo e depois cai',
      () async {
        await mandar('saldo', {'saldo': '5.000,00'});
        final foi = await mandar(
          'lancar',
          gasto(
            descricao: 'Pneu do trator',
            forma: 'Cheque',
            diasAtras: 35,
            mais: {
              'numero_cheque': '000777',
              'cheque_banco': 'Banco do Brasil',
              'quem_recebeu': 'Borracharia',
            },
          ),
        );
        expect(
          foi.queryParameters['ok'],
          contains('O cheque fica em Cheques até cair na conta.'),
        );

        var cheques = _texto(await ver('cheques'));
        expect(cheques, contains('No banco R\$ 5.000,00'));
        expect(cheques, contains('Cheques que ainda vão cair R\$ 1.250,00'));
        expect(cheques, contains('Sobra de verdade R\$ 3.750,00'));
        expect(cheques, contains('1 cheque que ainda não caiu'));
        expect(cheques, contains('000777 Banco do Brasil Pneu do trator'));
        expect(cheques, contains('há 35 dias'));

        final cheque = (await despesas.carregar()).pagamentos.single;
        final caiu = await mandar('baixa', {
          'id_pagamento': '${cheque.id}',
          'dia': dataIso(atras(1)),
          'volta': 'cheques',
        });
        expect(
          caiu.queryParameters['ok'],
          'Cheque 000777 caiu em ${formatarData(atras(1))}.',
        );
        cheques = _texto(await ver('cheques'));
        expect(cheques, contains('Nenhum cheque esperando'));
        expect(cheques, contains('Cheques que já caíram'));

        final desfez = await mandar('desfazer-baixa', {
          'id_pagamento': '${cheque.id}',
          'volta': 'cheques',
        });
        expect(desfez.queryParameters['ok'], 'Cheque 000777 voltou a esperar.');
        expect(
          (await despesas.carregar()).pagamentos.single.chequeAguardando,
          isTrue,
        );
      },
    );

    test('os campos do cheque não sobram em quem pagou no Pix', () async {
      // Sem JavaScript os campos escondidos chegam do mesmo jeito.
      await lancar(
        gasto(
          mais: {
            'numero_cheque': '000777',
            'cheque_banco': 'Banco do Brasil',
            'bom_para': dataIso(hoje),
          },
        ),
      );
      final p = (await despesas.carregar()).pagamentos.single;
      expect((p.numeroCheque, p.chequeBanco, p.bomPara), ('', '', null));
    });

    test('cheque sem número volta para escrever', () async {
      final foi = await mandar('lancar', gasto(forma: 'Cheque'));
      expect(foi.queryParameters['erro'], startsWith('Número do cheque'));
    });

    test('mais cheque do que dinheiro no banco: avisa em vermelho', () async {
      await mandar('saldo', {'saldo': '1.000,00'});
      await lancar(
        gasto(forma: 'Cheque', mais: {'numero_cheque': '1'}, diasAtras: 1),
      );
      expect(
        _texto(await ver('cheques')),
        contains('Se todos os cheques caírem, faltam R\$ 250,00 no banco'),
      );
    });
  });

  group('foto do recibo', () {
    test('vai junto com o gasto e abre no navegador', () async {
      final foi = await mandar(
        'lancar',
        gasto(),
        arquivos: [foto('nota do posto.png')],
      );
      expect(foi.queryParameters['ok'], startsWith('Gasto salvo'));
      final id = (await despesas.carregar()).contasDoMes.single.id!;
      final recibo = (await recibos.doGasto(id)).single;

      expect(_texto(await ver('extrato')), contains('Com recibo'));
      final tela = await ver('gasto', mais: {'id': '$id'});
      expect(tela, contains('/gastos/recibo?id=${recibo.id}'));

      final r = await painel.pedir('/gastos/recibo?id=${recibo.id}');
      expect(r.status, HttpStatus.ok);
      expect(r.bytes, fotoDeTeste());
      expect(r.cabecalhos.contentType?.mimeType, 'image/png');
      expect(r.cabecalhos.value('content-disposition'), startsWith('inline'));
      expect(r.cabecalhos.value('x-content-type-options'), 'nosniff');
      expect(r.cabecalhos.value('cache-control'), 'no-store');
    });

    test('dados que voltaram de uma cópia: diz que a foto não veio', () async {
      await painel.desligar();
      painel = await PainelDeTeste.ligar(
        repos,
        despesas: despesas,
        recibos: _SemAsFotos(),
      );
      await lancar(gasto());
      final id = (await despesas.carregar()).contasDoMes.single.id!;
      final tela = await ver('gasto', mais: {'id': '$id'});
      expect(_texto(tela), contains('A foto não veio na cópia dos dados.'));
      expect(tela, isNot(contains('/gastos/recibo?id=')));
    });

    test('não se perde quando o gasto volta para corrigir', () async {
      final foi = await mandar(
        'lancar',
        gasto(valor: 'abc'),
        arquivos: [foto('nota.png')],
      );
      expect(foi.queryParameters['erro'], isNotNull);
      final tela = await painel.abrir('$foi');
      expect(_texto(tela), contains('Já está aqui: nota.png'));

      await mandar('lancar', {
        ...gasto(),
        'fotos': foi.queryParameters['fotos']!,
      }, arquivos: const []);
      final id = (await despesas.carregar()).contasDoMes.single.id!;
      expect((await recibos.doGasto(id)).single.nome, 'nota.png');
    });

    test(
      'arquivo que não é foto nem PDF não entra, e o gasto espera',
      () async {
        final foi = await mandar(
          'lancar',
          gasto(),
          arquivos: [
            ArquivoEnviado(
              'recibos',
              'pagina.html',
              utf8.encode('<script>alert(1)</script>'),
            ),
          ],
        );
        expect(foi.queryParameters['erro'], contains('pagina.html'));
        expect((await despesas.carregar()).contasDoMes, isEmpty);
      },
    );

    test('dá para juntar depois e para apagar', () async {
      final g = await lancar(gasto());
      final foi = await mandar(
        'juntar-recibo?id_gasto=${g.id}',
        {'id_gasto': '${g.id}'},
        arquivos: [foto('um.png', 1), foto('dois.png', 2)],
      );
      expect(foi.queryParameters['ok'], 'Recibo guardado.');
      final dois = await recibos.doGasto(g.id!);
      expect(dois, hasLength(2));

      final apagou = await mandar('apagar-recibo', {
        'id_gasto': '${g.id}',
        'id_recibo': '${dois.first.id}',
      });
      expect(apagou.queryParameters['ok'], 'Recibo apagado.');
      expect(await recibos.doGasto(g.id!), hasLength(1));
      expect(
        (await painel.pedir('/gastos/recibo?id=${dois.first.id}')).status,
        HttpStatus.notFound,
      );
    });

    test('foto grande demais volta para a página do gasto', () async {
      final g = await lancar(gasto());
      final foi = await mandar(
        'juntar-recibo?id_gasto=${g.id}',
        {'id_gasto': '${g.id}'},
        arquivos: [foto('enorme.png', 0, 21 * 1024 * 1024)],
      );
      expect(foi.queryParameters['erro'], contains('grandes demais'));
      expect(foi.queryParameters['id'], '${g.id}');
      expect(await recibos.doGasto(g.id!), isEmpty);
    });
  });

  group('corrigir e apagar', () {
    test('corrige o gasto e o pagamento', () async {
      final g = await lancar(gasto());
      final foi = await mandar('mudar', {
        ...gasto(conta: 'Combustível', valor: '1.300,00', diasAtras: 1),
        'id_gasto': '${g.id}',
      });
      expect(foi.queryParameters['ok'], 'Correção salva.');

      final p = (await despesas.carregar()).pagamentos.single;
      final pago = await mandar('mudar-pagamento', {
        'id_gasto': '${g.id}',
        'id_pagamento': '${p.id}',
        'valor': '1.300,00',
        'data_pagamento': dataIso(atras(1)),
        'forma': 'Dinheiro',
      });
      expect(pago.queryParameters['ok'], 'Correção do pagamento salva.');
      final dados = await despesas.carregar();
      expect(dados.contasDoMes.single.valor, 1300);
      expect(dados.pagamentos.single.forma, FormaPagamento.dinheiro);
      expect(
        _texto(await painel.abrir('$pago')),
        isNot(contains('Falta pagar')),
      );
    });

    test('a tela velha não desfaz o que outra pessoa mudou', () async {
      final g = await lancar(gasto());
      final p = (await despesas.carregar()).pagamentos.single;
      // Os formulários da página, abertos antes de qualquer correção.
      final tela = await ver('gasto', mais: {'id': '${g.id}'});
      final velha = {
        for (final acao in [
          'mudar',
          'apagar',
          'mudar-pagamento',
          'apagar-pagamento',
        ])
          acao: {
            'id_gasto': '${g.id}',
            'id_pagamento': '${p.id}',
            'visto': visto(tela, acao),
            'valor': '1.250,00',
            'data_pagamento': dataIso(hoje),
          },
      };
      final certo = await mandar('mudar', {
        ...gasto(conta: 'Combustível', valor: '1.300,00'),
        ...velha['mudar']!,
        'valor': '1.300,00',
      });
      expect(certo.queryParameters['ok'], 'Correção salva.');

      for (final MapEntry(key: acao, value: campos) in velha.entries) {
        final foi = await mandar(acao, {
          ...gasto(conta: 'Combustível', descricao: 'Diesel'),
          ...campos,
        });
        expect(
          foi.queryParameters['erro'],
          matches(
            r'^(Gasto|Pagamento): alguém mudou depois que você abriu a tela, e nada '
            r'foi feito\. Confira como está agora e faça de novo\.$',
          ),
          reason: acao,
        );
        // Volta para o gasto, que mostra o que está guardado.
        expect(foi.queryParameters['id'], '${g.id}');
      }
      final dados = await despesas.carregar();
      expect(dados.contasDoMes.single.descricao, '200 litros de diesel');
      expect(dados.contasDoMes.single.valor, 1300);
      expect(dados.pagamentos.single.valor, 1300);
    });

    test('apagar leva os pagamentos e a foto, e fica no Histórico', () async {
      await mandar('lancar', gasto(forma: 'nao'), arquivos: [foto('nota.png')]);
      final id = (await despesas.carregar()).contasDoMes.single.id!;
      // Pago em duas vezes, com a mais nova lançada primeiro.
      for (final (valor, dias) in [('250,00', 0), ('1.000,00', 5)]) {
        await mandar('pagar', {
          'id_gasto': '$id',
          'valor': valor,
          'data_pagamento': dataIso(atras(dias)),
          'forma': 'Pix',
        });
      }

      final tela = await ver('gasto', mais: {'id': '$id'});
      final foi = await mandar('apagar', {
        'id_gasto': '$id',
        'visto': visto(tela, 'apagar'),
      });
      expect(foi.queryParameters['ok'], startsWith('Gasto apagado'));
      final dados = await despesas.carregar();
      expect(dados.contasDoMes, isEmpty);
      expect(dados.pagamentos, isEmpty);
      expect(await recibos.doGasto(id), isEmpty);
      expect(
        repos.auditoria.listar().map((e) => e.resumo),
        contains('Gasto apagado: 200 litros de diesel, R\$ 1.250,00'),
      );

      final velha = await ver('gasto', mais: {'id': '$id'});
      expect(velha, contains('Este gasto não existe mais'));
    });

    test('quem apagou continua no Histórico depois de muitos dias', () async {
      final apagado = await lancar(gasto(descricao: 'Ureia'));
      await mandar('apagar', {'id_gasto': '${apagado.id}'});
      for (var i = 0; i < 35; i++) {
        await mandar('saldo', {'saldo': '${100 + i},00'});
      }

      final ultimas = await painel.abrir('/?aba=historico');
      expect(
        _texto(ultimas),
        contains('Lançamento Saldo do banco: R\$ 134,00 painel do escritório'),
      );
      expect(ultimas, isNot(contains('Gasto apagado')));
      expect(ultimas, isNot(contains('Voltar para as últimas')));

      final link = RegExp('href="([^"]*)">Ver as mais antigas</a>');
      final antigas = await painel.abrir(
        link
            .firstMatch(ultimas)![1]!
            .replaceAll('&#47;', '/')
            .replaceAll('&amp;', '&'),
      );
      expect(
        _texto(antigas),
        contains('Exclusão Gasto apagado: Ureia, R\$ 1.250,00'),
      );
      expect(antigas, contains('Voltar para as últimas'));
      expect(antigas, isNot(contains('Ver as mais antigas')));
    });
  });

  group('gasto fixo', () {
    Future<void> definir({
      String valor = '800,00',
      String variacao = '',
    }) async {
      final mes = esteMes.anterior;
      final foi = await mandar('fixo-definir', {
        'conta': '+novo',
        'conta_nova': 'Energia',
        'valor': valor,
        'variacao': variacao,
        'a_partir_de': mes.iso,
      });
      expect(foi.queryParameters['erro'], isNull);
    }

    /// Muda o combinado, a partir de [visto], o que a tela mostrou.
    Future<Uri> definirDeNovo({required String visto, required String valor}) =>
        mandar('fixo-definir', {
          'conta': 'Energia',
          'visto': visto,
          'valor': valor,
          'a_partir_de': esteMes.anterior.iso,
        });

    Map<String, String> energia(String valor, Competencia mes) => {
      ...gasto(descricao: '', conta: 'Energia', valor: valor),
      'mes': mes.iso,
    };

    test('veio diferente: avisa na hora, em Para resolver e no Início', () async {
      await definir();
      final foi = await mandar('lancar', energia('950,00', esteMes.anterior));
      expect(
        foi.queryParameters['ok'],
        contains('Diga o que aconteceu em Para resolver.'),
      );
      expect(
        _texto(await ver('resolver')),
        contains(
          'Energia de ${esteMes.anterior.porExtenso} veio R\$ 950,00. O normal '
          'é R\$ 800,00: R\$ 150,00 a mais.',
        ),
      );
      expect(
        _texto(await painel.abrir('/')),
        contains('1 gasto fixo diferente'),
      );
    });

    test('foi só neste mês: o aviso sai e a explicação fica', () async {
      await definir();
      await mandar('lancar', energia('950,00', esteMes.anterior));
      final foi = await mandar('fixo-so-este-mes', {
        'conta': 'Energia',
        'mes': esteMes.anterior.iso,
        'explicacao': 'Veio com multa',
        'volta': 'resolver',
      });
      expect(foi.queryParameters['ok'], startsWith('Explicação de Energia'));
      expect(
        _texto(await ver('resolver')),
        isNot(contains('R\$ 150,00 a mais')),
      );
    });

    test('mudou de vez: o valor novo passa a ser o combinado', () async {
      await definir();
      await mandar('lancar', energia('950,00', esteMes.anterior));
      await mandar('fixo-mudou', {
        'conta': 'Energia',
        'mes': esteMes.anterior.iso,
        'volta': 'resolver',
      });
      expect(_texto(await ver('tipos')), contains('Somam R\$ 950,00 por mês.'));
    });

    test('a lista velha não decide sobre um valor que já mudou', () async {
      await definir();
      await mandar('lancar', energia('950,00', esteMes.anterior));
      final lista = await ver('resolver');
      final combinado = visto(
        await ver('tipos', mais: {'fixo': 'Energia'}),
        'fixo-definir',
      );
      await mandar('lancar', energia('30,00', esteMes.anterior));
      await definirDeNovo(visto: combinado, valor: '820,00');

      final foi = await mandar('fixo-mudou', {
        'conta': 'Energia',
        'mes': esteMes.anterior.iso,
        'visto': visto(lista, 'fixo-mudou'),
        'volta': 'resolver',
      });
      expect(
        foi.queryParameters['erro'],
        startsWith('Gasto fixo: alguém mudou'),
      );
      expect(foi.queryParameters['ver'], 'resolver');
      final deNovo = await definirDeNovo(visto: combinado, valor: '790,00');
      expect(
        deNovo.queryParameters['erro'],
        startsWith('Gasto fixo: alguém mudou'),
      );
      expect(deNovo.queryParameters['fixo'], 'Energia');
      expect(_texto(await ver('tipos')), contains('Somam R\$ 820,00 por mês.'));
    });

    test('ninguém lançou no mês passado: avisa e deixa lançar dali', () async {
      await definir();
      final resolver = await ver('resolver');
      expect(
        _texto(resolver),
        contains('Energia de ${esteMes.anterior.porExtenso} não foi lançado'),
      );
      expect(
        _texto(await painel.abrir('/')),
        contains('1 gasto fixo sem lançar'),
      );
      final lancarDali = await ver(
        'lancar',
        mais: {'conta': 'Energia', 'mes': esteMes.anterior.iso},
      );
      expect(lancarDali, contains('value="${esteMes.anterior.iso}"'));

      final foi = await mandar('fixo-encerrar', {
        'conta': 'Energia',
        'mes': esteMes.anterior.iso,
        'volta': 'resolver',
      });
      expect(foi.queryParameters['ver'], 'resolver');
      expect(await ver('resolver'), contains('Nada para resolver'));
    });

    test('o que varia pouco não avisa', () async {
      await definir(variacao: '100,00');
      final foi = await mandar('lancar', energia('880,00', esteMes.anterior));
      expect(foi.queryParameters['ok'], isNot(contains('Para resolver')));
      expect(await ver('resolver'), contains('Nada para resolver'));
    });
  });

  group('funcionários', () {
    test('soma, média e extrato de um funcionário só', () async {
      final fulano = await pessoa('Fulano de Teste');
      final beltrano = await pessoa('Beltrano de Teste');
      await lancar({
        ...gasto(
          descricao: 'Botas',
          contaNova: 'EPI e uniforme',
          valor: '300,00',
        ),
        'pessoas': ['${fulano.id}', '${beltrano.id}'],
      });
      await lancar({
        ...gasto(descricao: 'Farmácia', contaNova: 'Remédio', valor: '50,00'),
        'pessoas': ['${fulano.id}'],
      });

      final todos = _texto(await ver('funcionarios'));
      expect(todos, contains('Total R\$ 350,00 2 funcionários'));
      expect(todos, contains('Média de cada um, por mês R\$ 175,00'));

      final dele = _texto(
        await ver('funcionarios', mais: {'pessoa_id': '${fulano.id}'}),
      );
      expect(dele, contains('Total R\$ 200,00'));
      expect(dele, contains('Média por mês R\$ 200,00 em 1 mês'));

      final extrato = _texto(
        await ver('extrato', mais: {'pessoa_id': '${beltrano.id}'}),
      );
      expect(extrato, contains('Parte dele no total R\$ 150,00'));
      expect(extrato, contains('R\$ 150,00 de R\$ 300,00'));
      expect(extrato, isNot(contains('Farmácia')));
    });
  });

  group('extrato do banco', () {
    ArquivoEnviado ofx(List<LinhaDeTeste> linhas) => ArquivoEnviado(
      'extrato',
      'extrato.ofx',
      Uint8List.fromList(extratoDeTeste(linhas)),
    );
    String dia(int dias) => dataIso(atras(dias)).replaceAll('-', '');

    /// Escolhe o arquivo, confere a prévia e guarda.
    Future<Uri> trazer(List<LinhaDeTeste> linhas) async {
      final previa = await mandar(
        'extrato-previa',
        const {},
        arquivos: [ofx(linhas)],
      );
      expect(previa.queryParameters['erro'], isNull);
      return mandar('extrato-guardar', {
        'previa': previa.queryParameters['previa']!,
      });
    }

    test('nada é guardado antes de conferir a prévia', () async {
      final foi = await mandar(
        'extrato-previa',
        const {},
        arquivos: [
          ofx([(dia(3), '-540.00', 'PIX ENVIADO MERCADO', documento: '')]),
        ],
      );
      expect((await despesas.carregar()).saidasDoBanco, isEmpty);
      final previa = _texto(await painel.abrir('$foi'));
      expect(previa, contains('Nada foi guardado ainda.'));
      expect(previa, contains('1 saída nova'));
      expect(previa, contains('PIX ENVIADO MERCADO'));
    });

    test('dá baixa no cheque e separa o que ninguém lançou', () async {
      await lancar(
        gasto(forma: 'Cheque', diasAtras: 8, mais: {'numero_cheque': '000777'}),
      );
      final foi = await trazer([
        (dia(4), '-1250.00', 'CHEQUE COMPENSADO', documento: '777'),
        (dia(3), '-540.00', 'PIX ENVIADO MERCADO', documento: ''),
        (dia(2), '-300.00', 'TRANSF PARA POUPANCA', documento: ''),
      ]);
      expect(
        foi.queryParameters['ok'],
        'Extrato guardado: 3 saídas novas. 1 cheque caiu. Agora diga o que '
        'foram as 2 que ninguém lançou.',
      );
      var dados = await despesas.carregar();
      expect(dados.pagamentos.single.dataDesconto, atras(4));

      final banco = _texto(await ver('banco'));
      expect(banco, contains('Saiu do banco e ninguém lançou 2 saídas'));
      final extrato = _texto(await ver('extrato'));
      expect(extrato, contains('Não está no total, porque ninguém disse'));
      expect(extrato, contains('PIX ENVIADO MERCADO R\$ 540,00'));

      // Uma vira gasto, com o valor e o dia do banco.
      final mercado = dados.saidasDoBanco.firstWhere((s) => s.valor == 540);
      final tela = await ver('lancar', mais: {'saida': '${mercado.id}'});
      expect(tela, contains('value="540,00"'));
      expect(tela, contains('value="${dataIso(atras(3))}"'));
      final lancou = await mandar('lancar', {
        ...gasto(
          descricao: 'Compra do mês',
          contaNova: 'Alimentação',
          valor: '540,00',
          diasAtras: 3,
        ),
        'id_saida': '${mercado.id}',
        'volta': 'banco',
      });
      expect(
        lancou.queryParameters['ok'],
        contains('Bateu com o extrato do banco.'),
      );

      // A outra não é gasto da fazenda, e fica escrito por quê.
      final poupanca = dados.saidasDoBanco.firstWhere((s) => s.valor == 300);
      await mandar('saida-explicar', {
        'id_saida': '${poupanca.id}',
        'explicacao': 'Aplicação ou poupança',
      });
      expect(
        _texto(await ver('banco')),
        contains('Tudo o que saiu do banco está lançado'),
      );
      dados = await despesas.carregar();
      expect(dados.contasDoMes, hasLength(2));
      expect(
        _texto(await ver('extrato')),
        contains('Saiu do banco e não é gasto (1)'),
      );
    });

    test('a saída que outra pessoa já resolveu não muda de novo', () async {
      final conta = await lancar(gasto(valor: '540,00', forma: 'nao'));
      final outro = await lancar(
        gasto(conta: 'Combustível', valor: '90,00', forma: 'Dinheiro'),
      );
      await trazer([(dia(3), '-540.00', 'PIX ENVIADO MERCADO', documento: '')]);
      var dados = await despesas.carregar();
      final saida = {'id_saida': '${dados.saidasDoBanco.single.id}'};
      await mandar('saida-explicar', {
        ...saida,
        'explicacao': 'Aplicação ou poupança',
      });

      // Os botões da tela que outra pessoa abriu antes.
      final pago = dados.pagamentos.single;
      expect(pago.chave, outro.chave);
      for (final (acao, campos) in [
        ('saida-explicar', {'explicacao': 'Outra coisa'}),
        ('saida-pagar', {'id_gasto': '${conta.id}'}),
        ('saida-ligar', {'pagamentos': '${pago.id}'}),
        ('lancar', gasto(descricao: 'Compra', valor: '540,00')),
      ]) {
        final foi = await mandar(acao, {...campos, ...saida});
        expect(
          foi.queryParameters['erro'],
          'Extrato do banco: essa saída já está resolvida.',
          reason: acao,
        );
        expect(
          _texto(await painel.abrir('$foi')),
          contains('essa saída já está resolvida'),
          reason: acao,
        );
      }
      dados = await despesas.carregar();
      expect(dados.contasDoMes, hasLength(2));
      expect(dados.pagamentos.single.conferidoNoBanco, isFalse);
      expect(dados.saidasDoBanco.single.explicacao, 'Aplicação ou poupança');
    });

    test('desfazer o extrato devolve o cheque para a espera', () async {
      await lancar(
        gasto(forma: 'Cheque', diasAtras: 8, mais: {'numero_cheque': '000777'}),
      );
      await trazer([
        (dia(4), '-1250.00', 'CHEQUE COMPENSADO', documento: '777'),
      ]);
      final tela = await ver('banco');
      final em = RegExp('name="em" value="([^"]+)"').firstMatch(tela)![1]!;
      final foi = await mandar('extrato-desfazer', {'em': em});
      expect(foi.queryParameters['ok'], startsWith('Extrato desfeito.'));
      final dados = await despesas.carregar();
      expect(dados.saidasDoBanco, isEmpty);
      expect(dados.pagamentos.single.chequeAguardando, isTrue);
    });

    test('arquivo que não é extrato e prévia que passou do tempo', () async {
      final foi = await mandar(
        'extrato-previa',
        const {},
        arquivos: [ArquivoEnviado('extrato', 'foto.png', fotoDeTeste())],
      );
      expect(foi.queryParameters['ver'], 'banco');
      expect(foi.queryParameters['erro'], isNotNull);
      final velha = await mandar('extrato-guardar', {'previa': 'nao-existe'});
      expect(velha.queryParameters['erro'], contains('Escolha de novo'));
    });
  });

  group('extrato e planilha', () {
    test('filtra por tipo, forma, situação e palavra', () async {
      await lancar(gasto());
      await lancar(
        gasto(
          descricao: 'Adubo de cobertura',
          contaNova: 'Adubo',
          valor: '4.000,00',
          forma: 'Cheque',
          mais: {'numero_cheque': '9'},
        ),
      );
      Future<String> com(Map<String, String> filtro) async =>
          _texto(await ver('extrato', mais: filtro));

      expect(await com({}), contains('Total de gastos R\$ 5.250,00 2 gastos'));
      expect(await com({'conta': 'Adubo'}), contains('R\$ 4.000,00 1 gasto'));
      expect(await com({'forma': 'Pix'}), contains('R\$ 1.250,00 1 gasto'));
      expect(await com({'texto': 'cobertura'}), contains('1 gasto'));
      expect(await com({'texto': 'inexistente'}), contains('Nenhum gasto em'));
      final ano = await com({
        'de': '${hoje.year}-01',
        'ate': '${hoje.year}-12',
      });
      expect(ano, contains('Extrato de janeiro a dezembro de ${hoje.year}'));
      expect(
        _texto(await ver('extrato', mais: {'ano': '${hoje.year}'})),
        contains('Em ${hoje.year} saíram R\$ 1.250,00'),
      );
    });

    test('a planilha do extrato sai com o mesmo filtro da tela', () async {
      await lancar(gasto(descricao: '=1+1'));
      await lancar(
        gasto(contaNova: 'Adubo', descricao: 'Ureia', valor: '10,00'),
      );
      final r = await painel.pedir(
        '/exportar/gastos.csv?conta=Combust%C3%ADvel',
      );
      expect(r.status, HttpStatus.ok);
      expect(r.cabecalhos.value('content-disposition'), contains('gastos-'));
      final csv = r.corpo;
      expect(csv, contains('1250,00'));
      expect(csv, isNot(contains('Ureia')));
      // Nada que o Excel possa rodar como fórmula.
      expect(csv, isNot(contains(';=1+1')));
      expect(
        (await painel.pedir('/exportar/nada.csv')).status,
        HttpStatus.notFound,
      );
    });

    test('os botões abrem os dois PDFs com o filtro da tela', () async {
      final fulano = await pessoa('Fulano de Teste');
      await lancar(gasto(mais: {'pessoas': '${fulano.id}'}));
      await lancar(
        gasto(contaNova: 'Adubo', descricao: 'Ureia', valor: '10,00'),
      );

      String? endereco(String html, String botao) =>
          RegExp('href="([^"]*)" target="_blank" rel="noopener">$botao</a>')
              .firstMatch(html)?[1]
              ?.replaceAll('&#47;', '/')
              .replaceAll('&amp;', '&');

      Future<String> abrir(String? link, String nome) async {
        final r = await painel.pedir(link!);
        expect(r.status, HttpStatus.ok);
        expect(r.cabecalhos.contentType?.mimeType, 'application/pdf');
        expect(
          r.cabecalhos.value('content-disposition'),
          'inline; filename="$nome-${esteMes.iso}.pdf"',
        );
        expect(r.cabecalhos.value('cache-control'), 'no-store');
        return textoDasPaginas(r.bytes).join(' ');
      }

      const daFazenda = 'PDF para a dona da fazenda';
      final tela = await ver('extrato');
      final daDona = await abrir(
        endereco(tela, daFazenda),
        'extrato-da-fazenda',
      );
      expect(daDona, contains('a fazenda gastou R\$ 1.260,00'));
      expect(daDona, contains('De Fulano de Teste'));

      final soAdubo = await ver('extrato', mais: {'conta': 'Adubo'});
      final daLista = await abrir(
        endereco(soAdubo, 'PDF desta lista'),
        'gastos',
      );
      expect(daLista, contains('Extrato de ${esteMes.porExtenso}, só Adubo'));
      expect(daLista, contains('Ureia'));
      expect(daLista, isNot(contains('diesel')));
      expect(
        endereco(soAdubo, daFazenda),
        isNull,
        reason: 'o da dona é sempre o da fazenda inteira',
      );
    });

    test(
      'a planilha antiga: prévia, confirmação e o do sistema fica',
      () async {
        await lancar(gasto());
        ArquivoEnviado csv(String nome, String conteudo) =>
            ArquivoEnviado('arquivos', nome, utf8.encode(conteudo));

        final ruim = await mandar(
          'planilha-previa',
          const {},
          arquivos: [csv('ruim.txt', 'ola')],
        );
        expect(ruim.queryParameters['erro'], isNotNull);

        final semCadastro = await mandar(
          'planilha-previa',
          const {},
          arquivos: [
            csv(
              'meses.csv',
              'Qual conta?,Mês da conta,Valor da conta (R\$)\n'
                  'Água,2026-11,90\n',
            ),
          ],
        );
        expect(
          semCadastro.queryParameters['erro'],
          'A planilha ainda não pode entrar. Falta: conta "Água" no cadastro. '
          'Traga junto a aba que falta, ou acerte na planilha.',
        );

        final previa = await mandar(
          'planilha-previa',
          const {},
          arquivos: [
            csv(
              'cadastro.csv',
              'Nome da conta,Tipo,Ainda em uso?,Observação\nÁgua,Fixa,TRUE,Poço\n',
            ),
          ],
        );
        final tela = _texto(await painel.abrir('$previa'));
        expect(tela, contains('Confira o que vai mudar'));
        expect(tela, contains('O que foi lançado aqui no sistema (1 gasto)'));
        expect((await despesas.carregar()).contas, hasLength(1));

        final foi = await mandar('planilha-confirmar', {
          'previa': previa.queryParameters['previa']!,
        });
        expect(foi.queryParameters['ok'], startsWith('Planilha trazida.'));
        final dados = await despesas.carregar();
        expect(
          dados.contas.map((c) => c.nome),
          containsAll(['Água', 'Combustível']),
        );
        expect(dados.contasDoMes, hasLength(1));
        for (final aba in [
          'cadastro_de_contas',
          'contas_do_mes',
          'pagamentos',
        ]) {
          expect(
            (await painel.pedir('/exportar/despesas/$aba.csv')).status,
            HttpStatus.ok,
          );
        }
      },
    );
  });

  test('pedido de outro site e ação que não existe', () async {
    final cliente = HttpClient();
    addTearDown(() => cliente.close(force: true));
    final req = await cliente.postUrl(
      Uri.parse(painel.servidor.url!).resolve('/acao/gastos/tipo-novo'),
    );
    req.headers
      ..set('origin', 'https://outro-site.example')
      ..contentType = ContentType('application', 'x-www-form-urlencoded');
    req.write('nome=Invasor');
    final res = await req.close();
    await res.drain<void>();
    expect(res.statusCode, HttpStatus.forbidden);
    expect((await despesas.carregar()).contas, isEmpty);

    final foi = await mandar('inventada', {'x': '1'});
    expect(foi.queryParameters['ver'], 'lancar');
  });
}
