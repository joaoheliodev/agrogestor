import 'dart:convert';

import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:test/test.dart';

void main() {
  group('garantirPessoaDoLogin', () {
    late PessoaEquipeRepositoryMemoria pessoas;

    setUp(() => pessoas = PessoaEquipeRepositoryMemoria());

    test('cria a pessoa ligada ao login quando não existe', () async {
      final p = await garantirPessoaDoLogin(
        pessoas,
        usuarioCampoId: 7,
        nome: '  Fulano Teste ',
      );
      expect(p!.nome, 'Fulano Teste');
      expect(p.usuarioCampoId, 7);
      expect(p.vinculo, VinculoPessoa.fixo);
      expect(p.ativo, isTrue);
      expect(await pessoas.listar(), hasLength(1));
    });

    test('devolve a pessoa já ligada sem criar outra', () async {
      final antes = await pessoas.salvar(
        PessoaEquipe(
          nome: 'Apelido Teste',
          vinculo: VinculoPessoa.diarista,
          usuarioCampoId: 7,
        ),
      );
      final p = await garantirPessoaDoLogin(
        pessoas,
        usuarioCampoId: 7,
        nome: 'Fulano Teste',
      );
      expect(p!.id, antes.id);
      expect(p.vinculo, VinculoPessoa.diarista);
      expect(await pessoas.listar(), hasLength(1));
    });

    test('liga a pessoa sem login de mesmo nome e deixa ativa', () async {
      final antes = await pessoas.salvar(
        PessoaEquipe(
          nome: 'Fulano Teste',
          vinculo: VinculoPessoa.empreita,
          ativo: false,
        ),
      );
      final p = await garantirPessoaDoLogin(
        pessoas,
        usuarioCampoId: 7,
        nome: 'fulano teste',
      );
      expect(p!.id, antes.id);
      expect(p.usuarioCampoId, 7);
      expect(p.ativo, isTrue);
      expect(p.vinculo, VinculoPessoa.empreita);
      expect(await pessoas.listar(), hasLength(1));
    });

    test('não mistura com pessoa de mesmo nome ligada a outro login', () async {
      await pessoas.salvar(
        PessoaEquipe(nome: 'Fulano Teste', usuarioCampoId: 3),
      );
      final p = await garantirPessoaDoLogin(
        pessoas,
        usuarioCampoId: 7,
        nome: 'Fulano Teste',
      );
      expect(p, isNull);
      final todas = await pessoas.listar();
      expect(todas.single.usuarioCampoId, 3);
    });

    test(
      'corta nome comprido em 80 letras, como o servicos_campo.sql',
      () async {
        final p = await garantirPessoaDoLogin(
          pessoas,
          usuarioCampoId: 7,
          nome: 'N' * 100,
        );
        expect(p!.nome, 'N' * 80);
      },
    );
  });

  group('trabalhador aparece na equipe do celular', () {
    late Repositorios repos;
    late CampoRepositoryMemoria campo;
    late Autenticacao auth;
    late ServidorCampo servidor;
    late String sessaoAdmin;

    setUp(() async {
      repos = Repositorios.memoria();
      campo = CampoRepositoryMemoria();
      auth = Autenticacao(
        campo,
        chaveAssinatura: 'chave-de-teste-equipe-123456',
        voltas: 10,
      );
      final admin = await auth.criarUsuario(
        nome: 'Admin Teste',
        papel: PapelUsuario.administrador,
        segredo: 'admin1234',
      );
      servidor = ServidorCampo(
        repos,
        campo,
        auth,
        AprovacaoService(
          campo,
          repos,
          parametros: () =>
              ParametrosOperacionais(toleranciaSobredosePercentual: 10),
        ),
      );
      sessaoAdmin = await auth.entrar(admin.id!, 'admin1234');
    });

    Future<List<Map<String, Object?>>> pessoasDoCelular(String sessao) async {
      final r = await servidor.responder(
        PedidoCampo('GET', '/api/cadastro', sessao: sessao),
      );
      expect(r.status, 200);
      final j = r.json as Map<String, Object?>;
      return (j['pessoas'] as List).cast<Map<String, Object?>>();
    }

    test(
      'cadastrado pelo administrador já entra na lista dos colegas',
      () async {
        final colega = await auth.criarUsuario(
          nome: 'Colega Teste',
          papel: PapelUsuario.trabalhador,
          segredo: '654321',
        );
        final r = await servidor.responder(
          PedidoCampo(
            'POST',
            '/api/admin/cadastros/trabalhador',
            sessao: sessaoAdmin,
            corpo: jsonEncode({'nome': 'Novato Teste', 'pin': '123456'}),
          ),
        );
        expect(r.status, 200);
        final novatoId = (r.json as Map<String, Object?>)['id'];
        final novato = (await repos.pessoas.listar()).singleWhere(
          (p) => p.nome == 'Novato Teste',
        );
        expect(novato.usuarioCampoId, novatoId);

        // O colega abre o celular: vê o novato e se vê como "Você".
        final lista = await pessoasDoCelular(
          await auth.entrar(colega.id!, '654321'),
        );
        expect(lista.map((p) => p['nome']), contains('Novato Teste'));
        final eu = lista.singleWhere((p) => p['euMesmo'] == true);
        expect(eu['nome'], 'Colega Teste');
      },
    );

    test('trabalhador sem pessoa ganha a dele ao abrir o celular', () async {
      // Ex.: criado pelo terminal ou depois do limpar_dados.
      final trab = await auth.criarUsuario(
        nome: 'Antigo Teste',
        papel: PapelUsuario.trabalhador,
        segredo: '123456',
      );
      expect(await repos.pessoas.buscarPorUsuarioCampo(trab.id!), isNull);
      final sessao = await auth.entrar(trab.id!, '123456');

      final lista = await pessoasDoCelular(sessao);
      final eu = lista.singleWhere((p) => p['euMesmo'] == true);
      expect(eu['nome'], 'Antigo Teste');

      // Abrir de novo não duplica.
      await pessoasDoCelular(sessao);
      expect(await repos.pessoas.listar(), hasLength(1));
    });

    test('administrador não vira pessoa da equipe', () async {
      expect(await pessoasDoCelular(sessaoAdmin), isEmpty);
      expect(await repos.pessoas.listar(), isEmpty);
    });
  });
}
