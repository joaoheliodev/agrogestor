import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/notas/compras_repository.dart';
import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/notas/planilha_csv.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

void main() {
  late Directory temp;
  late PastasGuardadas pastas;
  late HttpClient cliente;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('guardado_painel_');
    pastas = PastasGuardadas(
      arquivoNotas: '${temp.path}/notas_fiscais.csv',
      pastaDespesas: '${temp.path}/despesas',
      arquivoFolha: '${temp.path}/folha/folha_de_pagamento.csv',
      pastaEnviados: '${temp.path}/enviados',
    );
    cliente = HttpClient();
  });

  tearDown(() async {
    cliente.close(force: true);
    if (temp.existsSync()) {
      await temp.delete(recursive: true);
    }
  });

  Future<({int status, String corpo, String? location})> pedir(
    ServidorPainel servidor,
    String caminho, {
    String? form,
    String? sessao,
    Map<String, String> cabecalhos = const {},
  }) async {
    final req = await cliente.openUrl(
      form == null ? 'GET' : 'POST',
      Uri.parse(servidor.url!).resolve(caminho),
    );
    req.followRedirects = false;
    cabecalhos.forEach(req.headers.set);
    if (sessao != null) {
      req.headers.set(HttpHeaders.cookieHeader, '$cookieSessao=$sessao');
    }
    if (form != null) {
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      );
      req.write(form);
    }
    final res = await req.close();
    final bytes = <int>[for (final b in await res.toList()) ...b];
    return (
      status: res.statusCode,
      corpo: utf8.decode(bytes, allowMalformed: true),
      location: res.headers.value(HttpHeaders.locationHeader),
    );
  }

  Future<void> criarArquivosLocais({bool incluirFolha = false}) async {
    await DespesasRepositoryArquivo(pastas.pastaDespesas).gravar(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [
          ContaDoMes(
            id: 1,
            conta: 'Combustível',
            mes: Competencia(2026, 12),
            numero: 1,
            valor: 432.10,
            descricao: 'Diesel posto inventado',
            data: DateTime(2026, 12, 10),
          ),
        ],
        pagamentos: [
          Pagamento(
            id: 1,
            conta: 'Combustível',
            mesDaConta: Competencia(2026, 12),
            numeroDaConta: 1,
            forma: FormaPagamento.pix,
            valor: 432.10,
            data: DateTime(2026, 12, 10),
            quemRecebeu: 'Pessoa Inventada Alpha',
          ),
        ],
      ),
    );
    await File(pastas.arquivoNotas).writeAsString(
      escreverPlanilha([
        ItemNota(
          produto: 'Filtro Teste',
          data: DateTime(2026, 12, 11),
          quantidade: 2,
          unidade: 'Unidade',
          especie: 'Peças',
          descricao: 'Filtro',
          loja: 'Loja Inventada',
          numeroNf: '555',
          valorUnidade: 50.0,
          valorTotal: 100.0,
        ),
      ]),
    );
    if (incluirFolha) {
      final folha = File(pastas.arquivoFolha);
      await folha.parent.create(recursive: true);
      await folha.writeAsString('CONTEUDO_SECRETO_DA_FOLHA;12345');
    }
  }

  test('escritório com banco: aviso amarelo no Início, tela completa, envio seguro e limpa cache de compras', () async {
    final despesas = DespesasRepositoryMemoria(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [
          ContaDoMes(
            id: 1,
            conta: 'Combustível',
            mes: Competencia(2026, 12),
            numero: 1,
            valor: 432.10,
            descricao: 'Diesel posto inventado',
            data: DateTime(2026, 12, 10),
          ),
        ],
        pagamentos: [
          Pagamento(
            id: 1,
            conta: 'Combustível',
            mesDaConta: Competencia(2026, 12),
            numeroDaConta: 1,
            forma: FormaPagamento.dinheiro,
            valor: 432.10,
            data: DateTime(2026, 12, 10),
            quemRecebeu: 'Pessoa Inventada Alpha',
          ),
        ],
      ),
    );
    final compras = ComprasRepositoryMemoria();
    final servidor = ServidorPainel(
      ResultadoInicializacaoBanco(
        repositorios: Repositorios.memoria(),
        modo: ModoConexaoBanco.mysqlConectado,
        mensagemStatus: 'teste',
      ),
      despesas: despesas,
      compras: compras,
      pastasGuardadas: pastas,
    );
    await servidor.iniciar(porta: 0);
    addTearDown(servidor.fechar);

    // Aquece o cache de 30s de /compras com lista vazia.
    final resumoAntes = await pedir(servidor, '/compras/api/resumo');
    expect(resumoAntes.status, HttpStatus.ok);
    expect(jsonDecode(resumoAntes.corpo)['totalDeCompras'], 0);

    await criarArquivosLocais(incluirFolha: true);

    // Início mostra aviso amarelo com link.
    final inicio = await pedir(servidor, '/?aba=inicio');
    expect(inicio.status, HttpStatus.ok);
    expect(inicio.corpo, contains('Ficou coisa guardada só neste computador'));
    expect(inicio.corpo, contains('1 gasto, 1 nota de compra, folha de pag'));
    expect(inicio.corpo, contains('aba=guardado'));
    expect(inicio.corpo, isNot(contains('CONTEUDO_SECRETO_DA_FOLHA')));

    // A tela mostra a folha, o conflito lado a lado e o botão.
    final tela = await pedir(servidor, '/?aba=guardado');
    expect(tela.status, HttpStatus.ok);
    expect(tela.corpo, contains('Notas de compra novas (1)'));
    expect(tela.corpo, contains('Confira à mão'));
    expect(tela.corpo, contains('Neste computador: Pix'));
    expect(tela.corpo, contains('No sistema: Dinheiro'));
    expect(tela.corpo, contains('Há uma folha de pagamento'));
    expect(tela.corpo, contains('Mandar para o sistema</button>'));
    expect(tela.corpo, isNot(contains('Guardar os arquivos')));
    expect(tela.corpo, isNot(contains('CONTEUDO_SECRETO_DA_FOLHA')));
    expect(tela.corpo, isNot(contains('onclick=')));
    expect(tela.corpo, isNot(contains('<script>')));

    // Envia: nota entra e vai para enviados; gasto em conflito continua aqui.
    final envio = await pedir(servidor, '/acao/guardado/mandar', form: '');
    expect(envio.status, HttpStatus.seeOther);
    final destino = Uri.parse(envio.location!);
    expect(destino.queryParameters['aba'], 'guardado');
    final ok = destino.queryParameters['ok'] ?? '';
    expect(ok, contains('1 nota de compra foi para o sistema.'));
    expect(ok, contains('1 gasto continua neste computador'));
    expect(ok, contains('O arquivo das notas ficou guardado em'));
    expect(File('${pastas.pastaDespesas}/gastos.json').existsSync(), isTrue);
    expect(File(pastas.arquivoNotas).existsSync(), isFalse);
    expect(ok, isNot(contains('Pessoa Inventada Alpha')));
    expect(ok, isNot(contains('432')));
    expect(ok, isNot(contains('100')));
    expect(ok, isNot(contains('Combustível')));

    // Cache de /compras foi invalidado imediatamente!
    final resumoDepois = await pedir(servidor, '/compras/api/resumo');
    expect(resumoDepois.status, HttpStatus.ok);
    expect(jsonDecode(resumoDepois.corpo)['totalDeCompras'], 1);

    // Conferido o que sobrou, os arquivos saem do caminho.
    final sobrou = await pedir(servidor, '/?aba=guardado');
    expect(sobrou.corpo, contains('Guardar os arquivos</button>'));
    final guardar = await pedir(
      servidor,
      '/acao/guardado/guardar-arquivos',
      form: '',
    );
    expect(
      Uri.parse(guardar.location!).queryParameters['ok'],
      contains('Os arquivos ficaram guardados em'),
    );
    expect(File('${pastas.pastaDespesas}/gastos.json').existsSync(), isFalse);
    expect((await despesas.carregar()).contasDoMes, hasLength(1));
  });

  test('dúvida aparece desmarcada e só vai quando marcada', () async {
    final despesas = DespesasRepositoryMemoria(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [
          ContaDoMes(
            id: 1,
            conta: 'Combustível',
            mes: Competencia(2026, 12),
            numero: 1,
            valor: 432.10,
            descricao: 'Diesel posto inventado',
            data: DateTime(2026, 12, 10),
          ),
        ],
        pagamentos: [
          Pagamento(
            id: 1,
            conta: 'Combustível',
            mesDaConta: Competencia(2026, 12),
            numeroDaConta: 1,
            forma: FormaPagamento.pix,
            valor: 432.10,
            data: DateTime(2026, 12, 10),
            quemRecebeu: 'Pessoa Inventada Alpha',
          ),
        ],
      ),
    );
    await DespesasRepositoryArquivo(pastas.pastaDespesas).gravar(
      DadosDespesas(
        contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
        contasDoMes: [
          ContaDoMes(
            id: 1,
            conta: 'Combustível',
            mes: Competencia(2026, 12),
            numero: 1,
            valor: 432.10,
            descricao: 'Diesel posto inventado',
            data: DateTime(2026, 12, 10),
          ),
          ContaDoMes(
            id: 2,
            conta: 'Combustível',
            mes: Competencia(2026, 12),
            numero: 2,
            valor: 432.10,
            descricao: 'Diesel posto inventado',
            data: DateTime(2026, 12, 10),
          ),
        ],
        pagamentos: [
          Pagamento(
            id: 1,
            conta: 'Combustível',
            mesDaConta: Competencia(2026, 12),
            numeroDaConta: 1,
            forma: FormaPagamento.pix,
            valor: 432.10,
            data: DateTime(2026, 12, 10),
            quemRecebeu: 'Pessoa Inventada Alpha',
          ),
          Pagamento(
            id: 2,
            conta: 'Combustível',
            mesDaConta: Competencia(2026, 12),
            numeroDaConta: 2,
            forma: FormaPagamento.pix,
            valor: 432.10,
            data: DateTime(2026, 12, 10),
            quemRecebeu: 'Pessoa Inventada Alpha',
          ),
        ],
      ),
    );

    final servidor = ServidorPainel(
      ResultadoInicializacaoBanco(
        repositorios: Repositorios.memoria(),
        modo: ModoConexaoBanco.mysqlConectado,
        mensagemStatus: 'teste',
      ),
      despesas: despesas,
      pastasGuardadas: pastas,
    );
    await servidor.iniciar(porta: 0);
    addTearDown(servidor.fechar);

    final tela = await pedir(servidor, '/?aba=guardado');
    expect(tela.corpo, contains('É o mesmo gasto ou são dois?'));
    final checkbox = RegExp(
      r'<input type="checkbox" name="duvida" value="([^"]+)">',
    ).firstMatch(tela.corpo);
    expect(checkbox, isNotNull);
    expect(tela.corpo, isNot(contains('checked')));

    final chave = checkbox!.group(1)!;
    final envio = await pedir(
      servidor,
      '/acao/guardado/mandar',
      form: 'duvida=${Uri.encodeQueryComponent(chave)}',
    );
    expect(envio.status, HttpStatus.seeOther);
    expect((await despesas.carregar()).contasDoMes.length, 2);
  });

  test(
    'online: não lê arquivos, não mostra aviso e devolve 404 nas rotas',
    () async {
      await criarArquivosLocais(incluirFolha: true);
      final campo = CampoRepositoryMemoria();
      final servidor = ServidorPainel(
        ResultadoInicializacaoBanco(
          repositorios: Repositorios.memoria(),
          modo: ModoConexaoBanco.mysqlConectado,
          mensagemStatus: 'teste',
        ),
        campo: campo,
        dominios: {'fazenda.example.com'},
        pastasGuardadas: pastas,
      );
      final admin = await servidor.autenticacaoCampo.criarUsuario(
        nome: 'Admin Inventado',
        papel: PapelUsuario.administrador,
        segredo: 'senha-forte-123',
      );
      final sessao = await servidor.autenticacaoCampo.entrar(
        admin.id!,
        'senha-forte-123',
        origem: '127.0.0.1',
      );
      await servidor.iniciar(porta: 0);
      addTearDown(servidor.fechar);

      const cab = {'host': 'fazenda.example.com'};
      final inicio = await pedir(
        servidor,
        '/?aba=inicio',
        sessao: sessao,
        cabecalhos: cab,
      );
      expect(inicio.status, HttpStatus.ok);
      expect(
        inicio.corpo,
        isNot(contains('Ficou coisa guardada só neste computador')),
      );
      expect(inicio.corpo, isNot(contains('aba=guardado')));

      final aba = await pedir(
        servidor,
        '/?aba=guardado',
        sessao: sessao,
        cabecalhos: cab,
      );
      expect(aba.status, HttpStatus.notFound);

      final post = await pedir(
        servidor,
        '/acao/guardado/mandar',
        form: '',
        sessao: sessao,
        cabecalhos: cab,
      );
      expect(post.status, HttpStatus.notFound);
    },
  );

  test(
    'sem MySQL (memoriaLocal): não lê arquivos, não mostra aviso e devolve 404',
    () async {
      await criarArquivosLocais(incluirFolha: true);
      final servidor = ServidorPainel(
        ResultadoInicializacaoBanco(
          repositorios: Repositorios.memoria(),
          modo: ModoConexaoBanco.memoriaLocal,
          mensagemStatus: 'teste',
        ),
        pastasGuardadas: pastas,
      );
      await servidor.iniciar(porta: 0);
      addTearDown(servidor.fechar);

      final inicio = await pedir(servidor, '/?aba=inicio');
      expect(inicio.status, HttpStatus.ok);
      expect(
        inicio.corpo,
        isNot(contains('Ficou coisa guardada só neste computador')),
      );
      expect(inicio.corpo, isNot(contains('aba=guardado')));

      final aba = await pedir(servidor, '/?aba=guardado');
      expect(aba.status, HttpStatus.notFound);

      final post = await pedir(servidor, '/acao/guardado/mandar', form: '');
      expect(post.status, HttpStatus.notFound);
    },
  );

  test('notas_fiscais.csv com aviso exibe na tela, não vaza no ?erro= e mantém o arquivo', () async {
    final csv = [
      cabecalhoDaPlanilha.join(','),
      'Item Valido,10/12/2026,1,Unidade,Geral,Desc,Loja Inventada,777,45,45,Nota fiscal,',
      'Produto Malformado,99/99/2026,1,Unidade,Geral,Desc,Loja Inventada,778,20,20,Nota fiscal,',
      ',10/12/2026,1,Unidade,Geral,Desc,Loja Inventada,779,15,15,Nota fiscal,',
    ].join('\n');
    await File(pastas.arquivoNotas).writeAsString(csv);
    final compras = ComprasRepositoryMemoria();
    final servidor = ServidorPainel(
      ResultadoInicializacaoBanco(
        repositorios: Repositorios.memoria(),
        modo: ModoConexaoBanco.mysqlConectado,
        mensagemStatus: 'teste',
      ),
      compras: compras,
      pastasGuardadas: pastas,
    );
    await servidor.iniciar(porta: 0);
    addTearDown(servidor.fechar);

    final tela = await pedir(servidor, '/?aba=guardado');
    expect(tela.status, HttpStatus.ok);
    expect(tela.corpo, contains('Linhas das notas com problema (2)'));
    expect(tela.corpo, contains('99&#47;99&#47;2026'));

    final envio = await pedir(servidor, '/acao/guardado/mandar', form: '');
    expect(envio.status, HttpStatus.seeOther);
    final destino = Uri.parse(envio.location!);
    final ok = destino.queryParameters['ok'] ?? '';
    expect(ok, contains('tem linhas com problema'));
    expect(ok, isNot(contains('Produto Malformado')));
    expect(ok, isNot(contains('99/99/2026')));
    expect(File(pastas.arquivoNotas).existsSync(), isTrue);
    // A linha sem Produto foi pulada; as outras duas entraram.
    expect((await compras.listarTodos()).length, 2);
  });

  test(
    'POST forjado com chave de conflito em duvida não grava o gasto',
    () async {
      final despesas = DespesasRepositoryMemoria(
        DadosDespesas(
          contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
          contasDoMes: [
            ContaDoMes(
              id: 1,
              conta: 'Combustível',
              mes: Competencia(2026, 12),
              numero: 1,
              valor: 432.10,
              descricao: 'Diesel posto inventado',
              data: DateTime(2026, 12, 10),
            ),
          ],
          pagamentos: [
            Pagamento(
              id: 1,
              conta: 'Combustível',
              mesDaConta: Competencia(2026, 12),
              numeroDaConta: 1,
              forma: FormaPagamento.dinheiro,
              valor: 432.10,
              data: DateTime(2026, 12, 10),
            ),
          ],
        ),
      );
      await DespesasRepositoryArquivo(pastas.pastaDespesas).gravar(
        DadosDespesas(
          contas: [const ContaDespesa(id: 1, nome: 'Combustível')],
          contasDoMes: [
            ContaDoMes(
              id: 10,
              conta: 'Combustível',
              mes: Competencia(2026, 12),
              numero: 1,
              valor: 432.10,
              descricao: 'Diesel posto inventado',
              data: DateTime(2026, 12, 10),
            ),
          ],
          pagamentos: [
            Pagamento(
              id: 20,
              conta: 'Combustível',
              mesDaConta: Competencia(2026, 12),
              numeroDaConta: 1,
              forma: FormaPagamento.pix,
              valor: 432.10,
              data: DateTime(2026, 12, 10),
            ),
          ],
        ),
      );

      final local = await DespesasRepositoryArquivo(pastas.pastaDespesas)
          .carregar();
      final comp = compararGastos(
        locais: local,
        sistema: await despesas.carregar(),
      );
      final chaveForjada = comp.conflitos.single.chave;

      final servidor = ServidorPainel(
        ResultadoInicializacaoBanco(
          repositorios: Repositorios.memoria(),
          modo: ModoConexaoBanco.mysqlConectado,
          mensagemStatus: 'teste',
        ),
        despesas: despesas,
        pastasGuardadas: pastas,
      );
      await servidor.iniciar(porta: 0);
      addTearDown(servidor.fechar);

      final envio = await pedir(
        servidor,
        '/acao/guardado/mandar',
        form: 'duvida=${Uri.encodeQueryComponent(chaveForjada)}',
      );
      expect(envio.status, HttpStatus.seeOther);
      expect((await despesas.carregar()).contasDoMes.length, 1);
      expect(
        (await despesas.carregar()).pagamentos.single.forma,
        FormaPagamento.dinheiro,
      );
      expect(File('${pastas.pastaDespesas}/gastos.json').existsSync(), isTrue);
    },
  );
}
