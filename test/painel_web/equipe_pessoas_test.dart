import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show hojeEmBrasilia;
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../colheita/cenario_colheita.dart';
import 'painel_de_teste.dart';

/// A tela Equipe nas partes Equipe toda e Temporários.
void main() {
  late Repositorios repos;
  late PainelDeTeste painel;
  final agora = hojeEmBrasilia();
  final hoje = DateTime(agora.year, agora.month, agora.day);

  setUp(() async {
    repos = Repositorios.memoria();
    painel = await PainelDeTeste.ligar(repos);
  });

  tearDown(() => painel.desligar());

  Future<String> abrir(String ver, [String mais = '']) =>
      painel.abrir('/?aba=equipe&ver=$ver$mais');

  /// Manda o formulário e devolve o que a tela disse: `ok` ou `erro`, e a
  /// parte em que parou.
  Future<({String? ok, String? erro, String? ver})> mandar(
    String acao,
    Map<String, Object> campos,
  ) async {
    final foi = await painel.mandar('equipe/$acao', campos);
    final q = foi.queryParameters;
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
    expect(
      r.erro,
      'Nomes: "ana teste" aparece duas vezes; se são duas pessoas, escreva o '
      'sobrenome ou o apelido de cada uma.',
    );
    expect(r.ver, 'temporarios');
    expect(await repos.pessoas.listar(), isEmpty);

    final ano = await mandar('chegada', {
      'nomes': 'Ana Teste',
      'data': '0226-05-01',
    });
    expect(ano.erro, contains('Confira o ano'));
  });

  test('documento colado na lista não vai para o endereço da página', () async {
    final foi = await painel.mandar('equipe/chegada', {
      'nomes': 'Ana Teste\nBento Teste 111.444.777-35',
      'data': dataIso(hoje),
    });
    expect(
      foi.queryParameters['erro'],
      'Nomes: escreva só o nome em cada linha, sem telefone nem documento '
      '(linha 2, "Bento Teste").',
    );
    expect('$foi', isNot(contains('777')));
    expect(await repos.pessoas.listar(), isEmpty);
  });

  test('quem sai e usava o celular perde o acesso', () async {
    final login = await painel.servidor.autenticacaoCampo.criarUsuario(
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
    expect(
      (await painel.servidor.campo.buscarUsuario(login.id!))!.ativo,
      isFalse,
    );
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
    final bento = await pessoa('Bento Teste');
    for (final nome in ['ana teste', 'Ana  Teste']) {
      for (final (acao, id) in [
        ('mudar-pessoa', '${bento.id}'),
        ('nova-pessoa', ''),
      ]) {
        final r = await mandar(acao, {
          'pessoa_id': id,
          'nome': nome,
          'vinculo': 'fixo',
        });
        expect(
          r.erro,
          'Já existe "Ana Teste" na equipe. Se é outra pessoa, escreva o '
          'sobrenome ou o apelido, para não misturar as duas.',
          reason: '$acao $nome',
        );
        expect(r.ver, 'pessoas');
      }
    }
  });

  test('a tela velha não volta a chave Pix que mudou no meio', () async {
    final ana = await repos.pessoas.salvar(PessoaEquipe(nome: 'Ana Teste'));
    final tela = await abrir('pessoas', '&pessoa_id=${ana.id}');
    final campos = {
      'pessoa_id': '${ana.id}',
      'visto': RegExp('name="visto" value="([^"]+)"').firstMatch(tela)![1]!,
      'vinculo': 'fixo',
    };
    final certo = await mandar('mudar-pessoa', {
      ...campos,
      'nome': 'Ana Teste',
      'chave_pix': 'ana@example.com',
    });
    expect(certo.ok, 'Cadastro de Ana Teste salvo.');

    final velha = await mandar('mudar-pessoa', {...campos, 'nome': 'Ana Lima'});
    expect(velha.erro, contains('mudou depois que você abriu a tela'));
    expect((await pessoa('Ana Teste')).chavePix, 'ana@example.com');
  });

  test('desativar um temporário em Equipe toda é dar a saída', () async {
    await mandar('chegada', {'nomes': 'Ana Teste', 'data': dataIso(hoje)});
    final ana = await pessoa('Ana Teste');
    final r = await mandar('alternar-pessoa', {'pessoa_id': '${ana.id}'});
    expect(r.ver, 'pessoas');
    expect((ana.ativo, ana.dataSaida), (false, hoje));
  });
}
