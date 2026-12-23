import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show hojeEmBrasilia;
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../colheita/cenario_colheita.dart';

/// A tela Equipe nas partes Equipe toda e Temporários.
void main() {
  late Repositorios repos;
  late ServidorPainel servidor;
  late HttpClient cliente;
  final agora = hojeEmBrasilia();
  final hoje = DateTime(agora.year, agora.month, agora.day);

  setUp(() async {
    repos = Repositorios.memoria();
    servidor = ServidorPainel(
      ResultadoInicializacaoBanco(
        repositorios: repos,
        modo: ModoConexaoBanco.memoriaLocal,
        mensagemStatus: 'teste',
      ),
    );
    await servidor.iniciar(porta: 0);
    cliente = HttpClient();
  });

  tearDown(() async {
    cliente.close(force: true);
    await servidor.fechar();
  });

  Future<HttpClientResponse> pedir(String caminho, {String? corpo}) async {
    final req = await cliente.openUrl(
      corpo == null ? 'GET' : 'POST',
      Uri.parse(servidor.url!).resolve(caminho),
    );
    req.followRedirects = false;
    if (corpo != null) {
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      );
      req.write(corpo);
    }
    return req.close();
  }

  Future<String> abrir(String ver, [String mais = '']) async =>
      utf8.decodeStream(await pedir('/?aba=equipe&ver=$ver$mais'));

  /// Manda o formulário e devolve o que a tela disse: `ok` ou `erro`, e a
  /// parte em que parou.
  Future<({String? ok, String? erro, String? ver})> mandar(
    String acao,
    Map<String, Object> campos,
  ) async {
    final res = await pedir(
      '/acao/equipe/$acao',
      corpo: Uri(queryParameters: campos).query,
    );
    await res.drain<void>();
    expect(res.statusCode, HttpStatus.seeOther);
    final q = Uri.parse(res.headers.value(HttpHeaders.locationHeader)!)
        .queryParameters;
    return (ok: q['ok'], erro: q['erro'], ver: q['ver']);
  }

  Future<PessoaEquipe> pessoa(String nome) async =>
      (await repos.pessoas.buscarPorNome(nome))!;

  test('a turma chega de uma vez e sai de uma vez', () async {
    expect(await abrir('temporarios'), contains('Nenhum temporário'));

    final chegou = await mandar('chegada', {
      'nomes': 'Ana Teste\nBento Teste\nCida Teste',
      'data': dataIso(hoje),
    });
    expect(chegou.ok, '3 pessoas cadastradas.');
    expect(chegou.ver, 'temporarios');
    expect(await abrir('temporarios'), contains('3 temporários na fazenda'));

    final saiu = await mandar('saida', {
      'pessoa_ids': [
        '${(await pessoa('Ana Teste')).id}',
        '${(await pessoa('Cida Teste')).id}',
      ],
      'data': dataIso(hoje),
    });
    expect(saiu.ok, '2 pessoas saíram da equipe em ${formatarData(hoje)}.');
    final tela = await abrir('temporarios');
    expect(tela, contains('1 temporário na fazenda'));
    expect(tela, contains('2 já saíram'));

    final voltou = await mandar('voltou', {
      'pessoa_id': '${(await pessoa('Ana Teste')).id}',
    });
    expect(voltou.ok, 'Ana Teste voltou para a equipe.');
  });

  test('lista com erro não cadastra ninguém e volta para a tela', () async {
    final r = await mandar('chegada', {
      'nomes': 'Ana Teste\nBento Teste\nana teste',
      'data': dataIso(hoje),
    });
    expect(r.erro, contains('aparece duas vezes'));
    expect(r.ver, 'temporarios');
    expect(await repos.pessoas.listar(), isEmpty);

    final ano = await mandar('chegada', {
      'nomes': 'Ana Teste',
      'data': '0226-05-01',
    });
    expect(ano.erro, contains('Confira o ano'));
  });

  test('quem sai e usava o celular perde o acesso', () async {
    final login = await servidor.autenticacaoCampo.criarUsuario(
      nome: 'Davi Teste',
      papel: PapelUsuario.trabalhador,
      segredo: '123456',
    );
    final davi = await repos.pessoas.salvar(
      PessoaEquipe(
        nome: 'Davi Teste',
        vinculo: VinculoPessoa.temporario,
        usuarioCampoId: login.id,
      ),
    );

    final saiu = await mandar('saida', {
      'pessoa_ids': ['${davi.id}'],
      'data': dataIso(hoje),
    });

    expect(saiu.ok, contains('Davi Teste não entra mais no celular.'));
    expect((await servidor.campo.buscarUsuario(login.id!))!.ativo, isFalse);
    final voltou = await mandar('voltou', {'pessoa_id': '${davi.id}'});
    expect(voltou.ok, contains('reative em Usam o celular'));
  });

  test('avisa quem saiu sem acertar a colheita', () async {
    final c = await CenarioColheita.criar(repos);
    await c.lancar({c.ana: 3}, data: c.dia(6, 1));
    expect(await abrir('temporarios'), contains('3 alqueires</a>'));

    await c.medida(c.baixada, valor: 30);
    expect(await abrir('temporarios'), contains('R\$ 90,00</a>'));

    final saiu = await mandar('saida', {
      'pessoa_ids': ['${c.ana.id}', '${c.bento.id}'],
      'data': dataIso(hoje),
    });
    expect(saiu.ok, contains('Ainda falta acertar a colheita de Ana.'));
  });

  test('a chave Pix entra no cadastro e não vai para o histórico', () async {
    final novo = await mandar('nova-pessoa', {
      'nome': 'Elza Teste',
      'vinculo': 'temporario',
      'chave_pix': 'elza@example.com',
    });
    expect(novo.ok, isNotNull);
    final elza = await pessoa('Elza Teste');
    expect(elza.chavePix, 'elza@example.com');
    expect(elza.dataEntrada, hoje);
    expect(
      await abrir('pessoas', '&pessoa_id=${elza.id}'),
      contains('value="elza@example.com"'),
    );
    expect(await abrir('pessoas'), isNot(contains('elza@example.com')));

    final errada = await mandar('mudar-pessoa', {
      'pessoa_id': '${elza.id}',
      'nome': 'Elza Teste',
      'vinculo': 'temporario',
      'chave_pix': '123',
    });
    expect(errada.erro, contains('CPF'));
    expect((await pessoa('Elza Teste')).chavePix, 'elza@example.com');

    final mudou = await mandar('mudar-pessoa', {
      'pessoa_id': '${elza.id}',
      'nome': 'Elza de Teste',
      'vinculo': 'fixo',
      'chave_pix': 'outra@example.com',
    });
    expect(mudou.ok, 'Cadastro de Elza de Teste salvo.');
    final historico = [for (final e in repos.auditoria.listar()) e.resumo]
        .join('\n');
    expect(historico, contains('chave Pix trocada'));
    expect(historico, isNot(contains('example.com')));
  });

  test('não deixa dois cadastros com o mesmo nome', () async {
    await mandar('nova-pessoa', {'nome': 'Ana Teste', 'vinculo': 'fixo'});
    await mandar('nova-pessoa', {'nome': 'Bento Teste', 'vinculo': 'fixo'});
    final r = await mandar('mudar-pessoa', {
      'pessoa_id': '${(await pessoa('Bento Teste')).id}',
      'nome': 'ana teste',
      'vinculo': 'fixo',
    });
    expect(r.erro, 'Já existe "Ana Teste" na equipe.');
    expect(r.ver, 'pessoas');
  });

  test('desativar um temporário em Equipe toda é dar a saída', () async {
    await mandar('chegada', {'nomes': 'Ana Teste', 'data': dataIso(hoje)});
    final ana = await pessoa('Ana Teste');
    final r = await mandar('alternar-pessoa', {'pessoa_id': '${ana.id}'});
    expect(r.ver, 'pessoas');
    expect((ana.ativo, ana.dataSaida), (false, hoje));
  });
}
