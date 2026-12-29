import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/folha/planilha_folha_csv.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_folha.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_upload_csv.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

// Nomes e valores inventados: a folha de verdade nunca entra no repositório.
const _func1 = 'Funcionária Exemplo Um';
const _func2 = 'Funcionário Exemplo Dois';
const _liquido1 = 2345.67;

DadosFolha _folhaDeTeste() {
  const out = Competencia(2026, 10);
  const nov = Competencia(2026, 11);
  LancamentoFolha l(Competencia mes, String nome, double bruto, double liq) =>
      LancamentoFolha(
        mes: mes,
        funcionario: nome,
        salarioBase: bruto,
        proventos: bruto,
        totalDescontos: centavos(bruto - liq),
        liquido: liq,
        fgts: centavos(bruto * 0.08),
      );
  return DadosFolha(
    lancamentos: [
      l(out, _func1, 2800, _liquido1),
      l(out, _func2, 2100, 1876.54),
      l(nov, _func1, 2800, _liquido1),
      l(nov, _func2, 2100, 1876.54),
    ],
    guias: [
      const GuiasDoMes(mes: out, guiaInss: 1200, fgtsMes: 392),
      const GuiasDoMes(mes: nov, guiaInss: 1200, fgtsMes: 392),
    ],
    ocorrencias: [
      const OcorrenciaFolha(mes: nov, funcionario: _func2, texto: 'Férias'),
    ],
  );
}

typedef _Resposta = ({
  int status,
  String corpo,
  String? location,
  List<String> cookies,
});

Future<_Resposta> _pedir(
  HttpClient cliente,
  String metodo,
  Uri uri, {
  String? form,
  String? sessao,
  ({String boundary, List<int> corpo})? multipart,
}) async {
  final req = await cliente.openUrl(metodo, uri);
  req.followRedirects = false;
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
  if (multipart != null) {
    req.headers.contentType = ContentType(
      'multipart',
      'form-data',
      parameters: {'boundary': multipart.boundary},
    );
    req.add(multipart.corpo);
  }
  final res = await req.close();
  final bytes = <int>[for (final pedaco in await res.toList()) ...pedaco];
  return (
    status: res.statusCode,
    corpo: utf8.decode(bytes, allowMalformed: true),
    location: res.headers.value(HttpHeaders.locationHeader),
    cookies: res.headers[HttpHeaders.setCookieHeader] ?? const <String>[],
  );
}

String? _sessaoDe(_Resposta r) {
  for (final c in r.cookies) {
    if (c.startsWith('$cookieSessao=')) {
      final valor = c.substring(cookieSessao.length + 1).split(';').first;
      return valor.isEmpty ? null : valor;
    }
  }
  return null;
}

/// Mensagem de erro ou de sucesso do redirecionamento.
String? _mensagem(_Resposta r, String chave) {
  if (r.location == null) {
    return null;
  }
  return Uri.parse(r.location!).queryParameters[chave];
}

({String boundary, List<int> corpo}) _envioCsv(String nome, String conteudo) {
  const boundary = '----systemagroTeste123';
  final corpo = utf8.encode(
    '--$boundary\r\n'
    'Content-Disposition: form-data; name="arquivo"; filename="$nome"\r\n'
    'Content-Type: text/csv\r\n\r\n'
    '$conteudo\r\n'
    '--$boundary--\r\n',
  );
  return (boundary: boundary, corpo: corpo);
}

String _f(Map<String, String> campos) => campos.entries
    .map(
      (e) =>
          '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
    )
    .join('&');

void main() {
  late Directory pasta;
  late String caminhoSeguranca;
  late String caminhoErros;

  setUpAll(() {
    pasta = Directory.systemTemp.createTempSync('equipe_folha_');
    caminhoSeguranca = RegistroSeguranca.caminho;
    caminhoErros = RegistroErros.caminho;
    RegistroSeguranca.caminho = '${pasta.path}/seguranca.log';
    RegistroErros.caminho = '${pasta.path}/erros.log';
  });

  tearDownAll(() {
    RegistroSeguranca.caminho = caminhoSeguranca;
    RegistroErros.caminho = caminhoErros;
    pasta.deleteSync(recursive: true);
  });

  late ServidorPainel servidor;
  late HttpClient cliente;
  late Uri base;
  late UsuarioCampo dono;
  late UsuarioCampo outroAdmin;
  late UsuarioCampo trabalhador;
  late FolhaRepositoryMemoria folha;

  Future<void> subir({
    bool online = true,
    String? nomeDono = 'Administradora Teste',
    bool comFolha = true,
  }) async {
    final repos = Repositorios.memoria(avisoOffline: 'teste');
    folha = FolhaRepositoryMemoria(_folhaDeTeste());
    servidor = ServidorPainel(
      ResultadoInicializacaoBanco(
        repositorios: repos,
        modo: ModoConexaoBanco.mysqlOfflineFallback,
        mensagemStatus: 'teste',
        instrucaoReconexao: '',
      ),
      chaveSessaoCampo: 'chave-de-teste-com-16-letras',
      dominios: online ? {'fazenda.example.com'} : const {},
      dono: nomeDono,
      folha: comFolha ? folha : null,
      motivoFolhaDesligada: comFolha ? null : 'Falta DB_FOLHA_USER no servidor',
    );
    dono = await servidor.autenticacaoCampo.criarUsuario(
      nome: 'Administradora Teste',
      papel: PapelUsuario.administrador,
      segredo: 'senha-forte-1',
    );
    outroAdmin = await servidor.autenticacaoCampo.criarUsuario(
      nome: 'Ajudante Teste',
      papel: PapelUsuario.administrador,
      segredo: 'senha-do-ajudante',
    );
    trabalhador = await servidor.autenticacaoCampo.criarUsuario(
      nome: 'Fulano Teste',
      papel: PapelUsuario.trabalhador,
      segredo: '123456',
    );
    await servidor.iniciar(porta: 0);
    base = Uri.parse(servidor.url!);
    cliente = HttpClient();
  }

  tearDown(() async {
    cliente.close(force: true);
    await servidor.fechar();
  });

  Future<String> entrar(UsuarioCampo quem, String senha) async {
    final r = await _pedir(
      cliente,
      'POST',
      base.resolve('/entrar'),
      form: _f({'usuario_id': '${quem.id}', 'senha': senha}),
    );
    expect(r.status, HttpStatus.seeOther, reason: r.corpo);
    return _sessaoDe(r)!;
  }

  Future<String> tela(String aba, String sessao, [String extra = '']) async {
    final r = await _pedir(
      cliente,
      'GET',
      base.resolve('/?aba=$aba$extra'),
      sessao: sessao,
    );
    expect(r.status, HttpStatus.ok, reason: r.location);
    return r.corpo;
  }

  group('equipe online', () {
    setUp(subir);

    test(
      'lista trabalhadores e administradores; o dono vê os formulários',
      () async {
        final sessao = await entrar(dono, 'senha-forte-1');
        final celular = await tela('equipe', sessao);
        expect(celular, contains('Fulano Teste'));
        expect(celular, contains('action="/acao/cadastro-trabalhador"'));
        expect(celular, contains('href="/?aba=equipe"'));
        final administradores = await tela(
          'equipe',
          sessao,
          '&ver=administradores',
        );
        expect(administradores, contains('Ajudante Teste'));
        expect(administradores, contains('Dono, Você'));
        expect(
          administradores,
          contains('action="/acao/equipe/novo-administrador"'),
        );
        expect(
          await tela('equipe', sessao, '&ver=senha'),
          contains('action="/acao/equipe/minha-senha"'),
        );
      },
    );

    test(
      'desativar trabalhador tira o acesso e as sessões; reativar volta',
      () async {
        final sessaoTrab = await servidor.autenticacaoCampo.entrar(
          trabalhador.id!,
          '123456',
        );
        final admin = await entrar(outroAdmin, 'senha-do-ajudante');
        var r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/equipe/alternar-trabalhador'),
          form: 'usuario_id=${trabalhador.id}',
          sessao: admin,
        );
        expect(_mensagem(r, 'ok'), contains('desativado'));
        expect(
          await servidor.autenticacaoCampo.usuarioDaSessao(sessaoTrab),
          isNull,
        );
        await expectLater(
          servidor.autenticacaoCampo.entrar(trabalhador.id!, '123456'),
          throwsA(isA<AcessoNegadoException>()),
        );
        expect(await tela('equipe', admin), contains('1 desativado'));

        r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/equipe/alternar-trabalhador'),
          form: 'usuario_id=${trabalhador.id}',
          sessao: admin,
        );
        expect(_mensagem(r, 'ok'), contains('de novo'));
        // A sessão antiga continua sem valer; o PIN volta a funcionar.
        expect(
          await servidor.autenticacaoCampo.usuarioDaSessao(sessaoTrab),
          isNull,
        );
        await servidor.autenticacaoCampo.entrar(trabalhador.id!, '123456');
      },
    );

    test(
      'desativar não serve para administrador pela linha de trabalhador',
      () async {
        final admin = await entrar(outroAdmin, 'senha-do-ajudante');
        final r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/equipe/alternar-trabalhador'),
          form: 'usuario_id=${dono.id}',
          sessao: admin,
        );
        expect(_mensagem(r, 'erro'), contains('trabalhador'));
        expect((await servidor.campo.buscarUsuario(dono.id!))!.ativo, isTrue);
      },
    );

    test('quem não é o dono não cria administrador', () async {
      final admin = await entrar(outroAdmin, 'senha-do-ajudante');
      final corpo = await tela('equipe', admin, '&ver=administradores');
      expect(corpo, contains('Só o dono'));
      expect(
        corpo,
        isNot(contains('action="/acao/equipe/novo-administrador"')),
      );
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/novo-administrador'),
        form: _f({
          'nome': 'Intruso',
          'senha_nova': 'senha-intrusa-1',
          'senha_repetida': 'senha-intrusa-1',
          'senha_dono': 'senha-do-ajudante',
        }),
        sessao: admin,
      );
      expect(_mensagem(r, 'erro'), contains('Só o dono'));
      final nomes = [
        for (final u in await servidor.campo.listarUsuarios()) u.nome,
      ];
      expect(nomes, isNot(contains('Intruso')));
    });

    test('o dono cria administrador só com a própria senha certa', () async {
      final sessao = await entrar(dono, 'senha-forte-1');
      final campos = {
        'nome': 'Gerente Teste',
        'senha_nova': 'senha-do-gerente',
        'senha_repetida': 'senha-do-gerente',
        'senha_dono': 'senha-errada-0',
      };
      var r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/novo-administrador'),
        form: _f(campos),
        sessao: sessao,
      );
      expect(_mensagem(r, 'erro'), contains('não confere'));
      expect(
        (await servidor.campo.buscarUsuario(dono.id!))!.tentativasErradas,
        1,
        reason: 'senha errada na confirmação conta como erro',
      );

      r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/novo-administrador'),
        form: _f({...campos, 'senha_repetida': 'outra-coisa-1'}),
        sessao: sessao,
      );
      expect(_mensagem(r, 'erro'), contains('não são iguais'));

      r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/novo-administrador'),
        form: _f({...campos, 'senha_dono': 'senha-forte-1'}),
        sessao: sessao,
      );
      expect(_mensagem(r, 'ok'), contains('Gerente Teste'));
      final criado = (await servidor.campo.listarUsuarios()).firstWhere(
        (u) => u.nome == 'Gerente Teste',
      );
      expect(criado.administrador, isTrue);
      await entrar(criado, 'senha-do-gerente');
    });

    test(
      'o dono troca a senha de outro administrador e derruba as sessões dele',
      () async {
        final sessaoOutro = await entrar(outroAdmin, 'senha-do-ajudante');
        final sessao = await entrar(dono, 'senha-forte-1');
        final r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/equipe/senha-administrador'),
          form: _f({
            'usuario_id': '${outroAdmin.id}',
            'senha_nova': 'senha-nova-do-ajudante',
            'senha_repetida': 'senha-nova-do-ajudante',
            'senha_dono': 'senha-forte-1',
          }),
          sessao: sessao,
        );
        expect(_mensagem(r, 'ok'), contains('trocada'));
        expect(
          await servidor.autenticacaoCampo.usuarioDaSessao(sessaoOutro),
          isNull,
        );
        await entrar(outroAdmin, 'senha-nova-do-ajudante');
      },
    );

    test('o dono desativa outro administrador, mas não a si mesmo', () async {
      final sessao = await entrar(dono, 'senha-forte-1');
      var r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/alternar-administrador'),
        form: _f({'usuario_id': '${dono.id}', 'senha_dono': 'senha-forte-1'}),
        sessao: sessao,
      );
      expect(_mensagem(r, 'erro'), contains('Minha senha'));
      expect((await servidor.campo.buscarUsuario(dono.id!))!.ativo, isTrue);

      r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/alternar-administrador'),
        form: _f({
          'usuario_id': '${outroAdmin.id}',
          'senha_dono': 'senha-forte-1',
        }),
        sessao: sessao,
      );
      expect(_mensagem(r, 'ok'), contains('desativado'));
      expect(
        (await servidor.campo.buscarUsuario(outroAdmin.id!))!.ativo,
        isFalse,
      );
      // Desativado some da lista do login.
      final login = await _pedir(cliente, 'GET', base.resolve('/entrar'));
      expect(login.corpo, isNot(contains('Ajudante Teste')));
    });

    test('minha senha: confere a atual e entrega uma sessão nova', () async {
      final sessao = await entrar(outroAdmin, 'senha-do-ajudante');
      final outroAparelho = await entrar(outroAdmin, 'senha-do-ajudante');
      var r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/minha-senha'),
        form: _f({
          'senha_atual': 'nao-e-esta-1',
          'senha_nova': 'senha-trocada-1',
          'senha_repetida': 'senha-trocada-1',
        }),
        sessao: sessao,
      );
      expect(_mensagem(r, 'erro'), contains('não confere'));
      expect(_sessaoDe(r), isNull);

      r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/minha-senha'),
        form: _f({
          'senha_atual': 'senha-do-ajudante',
          'senha_nova': 'curta',
          'senha_repetida': 'curta',
        }),
        sessao: sessao,
      );
      expect(_mensagem(r, 'erro'), contains('8 letras'));

      r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/minha-senha'),
        form: _f({
          'senha_atual': 'senha-do-ajudante',
          'senha_nova': 'senha-trocada-1',
          'senha_repetida': 'senha-trocada-1',
        }),
        sessao: sessao,
      );
      expect(_mensagem(r, 'ok'), contains('Senha trocada'));
      final nova = _sessaoDe(r)!;
      expect(
        r.cookies.singleWhere((c) => c.startsWith('$cookieSessao=')),
        contains('Secure'),
      );
      // Senha nova: o navegador é lembrado de novo (cookie de aparelho).
      expect(
        r.cookies.where((c) => c.startsWith('$cookieAparelho=')),
        hasLength(1),
      );
      expect(
        await tela('equipe', nova, '&ver=administradores'),
        contains('Ajudante Teste'),
      );
      for (final velha in [sessao, outroAparelho]) {
        final antiga = await _pedir(
          cliente,
          'GET',
          base.resolve('/?aba=equipe'),
          sessao: velha,
        );
        expect(antiga.location, '/entrar');
      }
    });
  });

  group('equipe sem dono configurado', () {
    setUp(() => subir(nomeDono: null));

    test('avisa e não deixa criar administrador', () async {
      final sessao = await entrar(dono, 'senha-forte-1');
      final corpo = await tela('equipe', sessao, '&ver=administradores');
      expect(corpo, contains('SYSTEMAGRO_DONO'));
      expect(corpo, isNot(contains('href="/?aba=folha"')));
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/equipe/novo-administrador'),
        form: _f({
          'nome': 'Gerente Teste',
          'senha_nova': 'senha-do-gerente',
          'senha_repetida': 'senha-do-gerente',
          'senha_dono': 'senha-forte-1',
        }),
        sessao: sessao,
      );
      expect(_mensagem(r, 'erro'), contains('SYSTEMAGRO_DONO'));
      expect(await tela('folha', sessao), contains('Só o dono vê a folha'));
    });
  });

  group('no computador, sem login', () {
    setUp(() => subir(online: false));

    test(
      'equipe aponta o terminal para administradores e desativa trabalhador',
      () async {
        final r0 = await _pedir(
          cliente,
          'GET',
          base.resolve('/?aba=equipe&ver=administradores'),
        );
        expect(r0.corpo, contains('--usuarios'));
        expect(r0.corpo, isNot(contains('href="/?aba=folha"')));
        // Sem login não existe "minha senha", nem pedindo pelo endereço.
        final senha = await _pedir(
          cliente,
          'GET',
          base.resolve('/?aba=equipe&ver=senha'),
        );
        expect(
          senha.corpo,
          isNot(contains('action="/acao/equipe/minha-senha"')),
        );
        final r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/equipe/alternar-trabalhador'),
          form: 'usuario_id=${trabalhador.id}',
        );
        expect(_mensagem(r, 'ok'), contains('desativado'));
        final novo = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/equipe/novo-administrador'),
          form: _f({
            'nome': 'Gerente Teste',
            'senha_nova': 'senha-do-gerente',
            'senha_repetida': 'senha-do-gerente',
            'senha_dono': 'senha-forte-1',
          }),
        );
        expect(_mensagem(novo, 'erro'), contains('Só o dono'));
      },
    );

    test('a folha não abre no computador', () async {
      final r = await _pedir(cliente, 'GET', base.resolve('/?aba=folha'));
      expect(r.corpo, contains('não abre no painel do computador'));
      expect(r.corpo, isNot(contains(_func1)));
      final abrir = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/folha/abrir'),
        form: 'senha=senha-forte-1',
      );
      expect(_mensagem(abrir, 'erro'), contains('Só o dono'));
    });

    test('dados de exemplo continuam no computador', () async {
      final r = await _pedir(cliente, 'GET', base.resolve('/?aba=aplicar'));
      expect(r.corpo, contains('Carregar dados de exemplo'));
    });
  });

  group('folha online', () {
    setUp(subir);

    Future<String> abrirFolha(String sessao) async {
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/folha/abrir'),
        form: _f({'senha': 'senha-forte-1'}),
        sessao: sessao,
      );
      expect(_mensagem(r, 'erro'), isNull);
      return tela('folha', sessao);
    }

    test('o menu mostra a Folha só para o dono', () async {
      final doDono = await tela('aplicar', await entrar(dono, 'senha-forte-1'));
      expect(doDono, contains('href="/?aba=folha"'));
      final doOutro = await tela(
        'aplicar',
        await entrar(outroAdmin, 'senha-do-ajudante'),
      );
      expect(doOutro, isNot(contains('href="/?aba=folha"')));
    });

    test('outro administrador não vê nem abre a folha', () async {
      final sessao = await entrar(outroAdmin, 'senha-do-ajudante');
      final corpo = await tela('folha', sessao);
      expect(corpo, contains('Só o dono vê a folha'));
      expect(corpo, isNot(contains(_func1)));
      expect(corpo, isNot(contains(reais(_liquido1))));
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/folha/abrir'),
        form: _f({'senha': 'senha-do-ajudante'}),
        sessao: sessao,
      );
      expect(_mensagem(r, 'erro'), contains('Só o dono'));
      expect(await tela('folha', sessao), isNot(contains(_func1)));
    });

    test('o dono digita a senha de novo para abrir', () async {
      final sessao = await entrar(dono, 'senha-forte-1');
      var corpo = await tela('folha', sessao);
      expect(corpo, contains('Digite sua senha de novo'));
      expect(corpo, isNot(contains(_func1)));

      final errada = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/folha/abrir'),
        form: _f({'senha': 'senha-errada-0'}),
        sessao: sessao,
      );
      expect(_mensagem(errada, 'erro'), contains('Senha errada'));
      expect(await tela('folha', sessao), isNot(contains(_func1)));

      corpo = await abrirFolha(sessao);
      expect(corpo, contains(_func1));
      expect(corpo, contains(_func2));
      expect(corpo, contains(reais(_liquido1)));
      expect(corpo, contains('Novembro de 2026'));
      expect(corpo, contains('Fechar a folha'));
      expect(await tela('folha', sessao, '&ver=ano'), contains('Férias'));

      // Outra sessão do mesmo dono (outro aparelho) continua fechada.
      final outroAparelho = await entrar(dono, 'senha-forte-1');
      expect(await tela('folha', outroAparelho), isNot(contains(_func1)));
    });

    test('escolhe mês, ano e funcionário sem pôr o nome no endereço', () async {
      final sessao = await entrar(dono, 'senha-forte-1');
      await abrirFolha(sessao);
      expect(
        await tela('folha', sessao, '&mes=2026-10'),
        contains('Outubro de 2026'),
      );
      final corpo = await tela('folha', sessao, '&ver=pessoa&ano=2026&func=0');
      expect(corpo, contains('$_func1 em 2026'));
      // A lista vem em ordem alfabética (sem acento): 0 = Um, 1 = Dois.
      expect(corpo, contains('<option value="0" selected>$_func1</option>'));
      expect(corpo, isNot(contains('func=Funcion')));
    });

    test('fechar e sair fecham a folha', () async {
      final sessao = await entrar(dono, 'senha-forte-1');
      await abrirFolha(sessao);
      await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/folha/fechar'),
        form: '',
        sessao: sessao,
      );
      expect(await tela('folha', sessao), contains('Digite sua senha de novo'));

      await abrirFolha(sessao);
      await _pedir(
        cliente,
        'POST',
        base.resolve('/sair'),
        form: '',
        sessao: sessao,
      );
      // Mesmo que alguém guarde o cookie antigo, a folha já fechou.
      expect(await tela('folha', sessao), contains('Digite sua senha de novo'));
    });

    test(
      'trazer a planilha: confere antes e grava só com a confirmação',
      () async {
        final sessao = await entrar(dono, 'senha-forte-1');
        await abrirFolha(sessao);
        const dez = Competencia(2026, 12);
        final csv = escreverFolha(
          DadosFolha(
            lancamentos: [
              const LancamentoFolha(
                mes: dez,
                funcionario: _func1,
                proventos: 2800,
                totalDescontos: 454.33,
                liquido: _liquido1,
              ),
            ],
            guias: [const GuiasDoMes(mes: dez, guiaInss: 600)],
          ),
        );
        var r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/folha/importar-previa'),
          sessao: sessao,
          multipart: _envioCsv('Folha 2026 - dezembro.csv', csv),
        );
        expect(r.status, HttpStatus.seeOther);
        final token = Uri.parse(r.location!).queryParameters['previa'];
        expect(token, isNotNull, reason: r.location);
        expect((await folha.carregar()).meses, hasLength(2));

        final previa = await tela('folha', sessao, '&previa=$token');
        expect(previa, contains('Confira antes de gravar'));
        expect(previa, contains('Conferi, pode gravar'));

        // Outra sessão não usa a prévia de quem mandou.
        final outro = await entrar(dono, 'senha-forte-1');
        await abrirFolha(outro);
        r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/folha/importar-confirmar'),
          form: 'previa=$token',
          sessao: outro,
        );
        expect(_mensagem(r, 'erro'), contains('venceu'), reason: r.location);
        expect((await folha.carregar()).meses, hasLength(2));

        r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/folha/importar-confirmar'),
          form: 'previa=$token',
          sessao: sessao,
        );
        expect(_mensagem(r, 'ok'), contains('3 meses'));
        expect((await folha.carregar()).meses.last, dez);
      },
    );

    test(
      'repetido: o nome aparece na conferência e nunca no endereço',
      () async {
        final sessao = await entrar(dono, 'senha-forte-1');
        await abrirFolha(sessao);
        final dados = _folhaDeTeste();
        final repetida = DadosFolha(
          lancamentos: [...dados.lancamentos, dados.lancamentos.first],
        );
        final nome = dados.lancamentos.first.funcionario;
        var r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/folha/importar-previa'),
          sessao: sessao,
          multipart: _envioCsv('x.csv', escreverFolha(repetida)),
        );
        final token = Uri.parse(r.location!).queryParameters['previa'];
        final previa = await tela('folha', sessao, '&previa=$token');
        expect(previa, contains('Repetido: $nome duas vezes em'));

        r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/folha/importar-confirmar'),
          form: 'previa=$token',
          sessao: sessao,
        );
        expect(_mensagem(r, 'erro'), contains('tem 1 repetição.'));
        expect(Uri.decodeFull(r.location!), isNot(contains(nome)));
      },
    );

    test('arquivo que não é a folha é recusado sem gravar', () async {
      final sessao = await entrar(dono, 'senha-forte-1');
      await abrirFolha(sessao);
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/folha/importar-previa'),
        sessao: sessao,
        multipart: _envioCsv('outra.csv', 'Produto,Valor\nx,1\n'),
      );
      expect(_mensagem(r, 'erro'), isNotNull);
      expect((await folha.carregar()).meses, hasLength(2));
    });

    test('mandar a planilha com a folha fechada não passa', () async {
      final sessao = await entrar(dono, 'senha-forte-1');
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/folha/importar-previa'),
        sessao: sessao,
        multipart: _envioCsv('x.csv', escreverFolha(_folhaDeTeste())),
      );
      expect(_mensagem(r, 'erro'), contains('fechou'));
    });

    test('nada da folha vai para os logs', () async {
      final sessao = await entrar(dono, 'senha-forte-1');
      await abrirFolha(sessao);
      await tela('folha', sessao, '&func=0');
      final log = File(RegistroSeguranca.caminho).readAsStringSync();
      expect(log, contains('"evento":"senha_confirmada"'));
      expect(log, contains('"motivo":"abrir_folha"'));
      final erros = File(RegistroErros.caminho).existsSync()
          ? File(RegistroErros.caminho).readAsStringSync()
          : '';
      // Sem a hora: os microssegundos podem calhar de ter "2345".
      final hora = RegExp(r'\d{4}-\d{2}-\d{2}[T ][\d:.]+Z?');
      for (final texto in [log, erros].map((t) => t.replaceAll(hora, ''))) {
        expect(texto, isNot(contains('Exemplo Um')));
        expect(texto, isNot(contains('2345')));
        expect(texto, isNot(contains('2.345')));
      }
    });

    test('online não carrega dados de exemplo no banco', () async {
      final sessao = await entrar(dono, 'senha-forte-1');
      expect(
        await tela('aplicar', sessao),
        isNot(contains('Carregar dados de exemplo')),
      );
      final r = await _pedir(
        cliente,
        'POST',
        base.resolve('/acao/exemplo'),
        form: '',
        sessao: sessao,
      );
      expect(_mensagem(r, 'erro'), contains('exemplo'));
    });
  });

  group('folha online sem o banco da folha', () {
    setUp(() => subir(comFolha: false));

    test('explica o que falta', () async {
      final corpo = await tela('folha', await entrar(dono, 'senha-forte-1'));
      expect(corpo, contains('não está ligada'));
      expect(corpo, contains('DB_FOLHA_USER'));
    });
  });

  group('AcoesFolha', () {
    test('fecha sozinha 10 minutos depois do último uso', () {
      var agora = DateTime(2026, 12, 20, 10);
      final acoes = AcoesFolha(FolhaRepositoryMemoria(), agora: () => agora);
      expect(acoes.aberta('sessao-a'), isFalse);
      acoes.abrir('sessao-a');
      agora = agora.add(const Duration(minutes: 9));
      expect(acoes.aberta('sessao-a'), isTrue, reason: 'uso empurra o prazo');
      agora = agora.add(const Duration(minutes: 9));
      expect(acoes.aberta('sessao-a'), isTrue);
      expect(acoes.aberta('sessao-b'), isFalse);
      agora = agora.add(const Duration(minutes: 11));
      expect(acoes.aberta('sessao-a'), isFalse);
    });

    test('sem banco da folha nunca abre', () {
      final acoes = AcoesFolha(null);
      acoes.abrir('sessao-a');
      expect(acoes.aberta('sessao-a'), isFalse);
      expect(acoes.ligada, isFalse);
    });

    test('a prévia vence em 10 minutos', () async {
      var agora = DateTime(2026, 12, 20, 10);
      final acoes = AcoesFolha(FolhaRepositoryMemoria(), agora: () => agora);
      final token = await acoes.prepararImportacao([
        ArquivoCsvEnviado('f.csv', escreverFolha(_folhaDeTeste())),
      ], sessao: 's');
      expect(acoes.previa(token, 's'), isNotNull);
      expect(acoes.previa(token, 'outra'), isNull);
      agora = agora.add(const Duration(minutes: 11));
      expect(acoes.previa(token, 's'), isNull);
      expect(
        () => acoes.confirmarImportacao(token, sessao: 's'),
        throwsFormatException,
      );
    });
  });
}
