@Tags(['mysql'])
library;

import 'dart:io';

import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/receita.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/bomba_costal.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:test/test.dart';

/// Registro pelo celular num MySQL de verdade (`banco/lancamentos_campo.sql`):
/// grava com "Outros", várias pessoas e vários equipamentos, lê de volta e
/// aprova. Cria cadastros com nomes únicos e não apaga nada da fazenda, mas
/// só roda com `CADERNO_TESTE_PODE_APAGAR=sim` (banco de teste), porque
/// deixa linhas de teste para trás.
void main() {
  final amb = Platform.environment;
  final pode =
      (amb['DB_HOST'] ?? '').isNotEmpty &&
      amb['CADERNO_TESTE_PODE_APAGAR'] == 'sim';

  group(
    'registro pelo celular no MySQL',
    skip: pode ? null : 'precisa de DB_HOST e CADERNO_TESTE_PODE_APAGAR=sim',
    () {
      late ConexaoMysql banco;
      late Repositorios repos;
      late CampoRepositoryMysql campo;
      late AprovacaoService aprovacao;
      late UsuarioCampo ze;
      late UsuarioCampo tiao;
      late UsuarioCampo chefe;
      late Area area;
      late Talhao talhao;
      late Operacao operacao;
      late int bomba1;
      late int bomba2;
      late Insumo insumo;
      final sufixo = DateTime.now().microsecondsSinceEpoch.toString();

      setUpAll(() async {
        banco = await ConexaoMysql.abrir(ConfiguracaoBanco.doAmbiente());
        repos = Repositorios.mysql(banco);
        campo = CampoRepositoryMysql(banco);
        final auth = Autenticacao(
          campo,
          chaveAssinatura: 'chave-de-teste-com-mais-de-16',
          voltas: 10,
        );
        ze = await auth.criarUsuario(
          nome: 'Zé $sufixo',
          papel: PapelUsuario.trabalhador,
          segredo: '123456',
        );
        tiao = await auth.criarUsuario(
          nome: 'Tião $sufixo',
          papel: PapelUsuario.trabalhador,
          segredo: '654321',
        );
        chefe = await auth.criarUsuario(
          nome: 'Chefe $sufixo',
          papel: PapelUsuario.administrador,
          segredo: 'senha-forte',
        );
        area = await repos.areas.salvar(Area(nome: 'Área $sufixo'));
        talhao = await repos.talhoes.salvar(
          Talhao(nome: 'Talhão $sufixo', hectares: 2.5, area: area),
        );
        operacao = await repos.operacoes.salvar(
          Operacao(descricao: 'Pulverização $sufixo'),
        );
        bomba1 = (await repos.aplicadores.salvar(
          BombaCostal(modelo: 'A $sufixo', capacidadeMaximaL: 20),
        )).id!;
        bomba2 = (await repos.aplicadores.salvar(
          BombaCostal(modelo: 'B $sufixo', capacidadeMaximaL: 20),
        )).id!;
        insumo = await repos.insumos.salvar(
          Insumo(nome: 'Produto $sufixo', tipo: 'Fungicida'),
        );
        aprovacao = AprovacaoService(
          campo,
          repos,
          parametros: () =>
              ParametrosOperacionais(toleranciaSobredosePercentual: 10),
        );
      });

      tearDownAll(() async => banco.fechar());

      test('nome que só o banco acha igual: diz qual já existe', () async {
        final auth = Autenticacao(
          campo,
          chaveAssinatura: 'chave-de-teste-com-mais-de-16',
          voltas: 10,
        );
        Future<void> criar(String nome) => auth.criarUsuario(
          nome: '$nome $sufixo',
          papel: PapelUsuario.trabalhador,
          segredo: '123456',
        );
        for (final (nome, outro) in [
          ('Strauß', 'Strauss'),
          ('2º Turno', '2o Turno'),
          ('Andr\u00e9', 'Andre\u0301'),
        ]) {
          await criar(nome);
          await expectLater(
            criar(outro),
            throwsA(
              isA<DadoInvalidoException>().having(
                (e) => e.motivo,
                'motivo',
                'já existe "$nome $sufixo"',
              ),
            ),
          );
        }
      });

      test('grava "Outros", pessoas e equipamentos e lê igual', () async {
        final l = await aprovacao.receber(
          LancamentoCampo(
            codigo: 'mysql-outros-$sufixo',
            usuarioId: ze.id!,
            data: DateTime(2026, 12, 11),
            areaId: area.id,
            operacaoId: null,
            operacaoOutro: 'Capina "química" ção',
            aplicadorIds: [bomba1, bomba2],
            aplicadorOutro: 'Bomba do vizinho',
            talhaoIds: [talhao.id!],
            talhaoOutro: "Baixada d'água",
            trabalhadorIds: [tiao.id!],
            trabalhadorOutro: 'Zé da diária 🌱',
            caldaTotalL: 299.95,
            itens: [
              ItemLancamento(
                insumoId: insumo.id,
                quantidade: 1.5,
                unidade: 'L',
                receita: Receita(500.125, 'mL/100L'),
              ),
              ItemLancamento(
                insumoId: null,
                produtoOutro: 'Roundup',
                quantidade: 500,
                unidade: 'mL',
              ),
            ],
            enviadoEm: DateTime(2026, 12, 11, 17, 30),
          ),
        );
        final lido = (await campo.buscarLancamento(l.id!))!;
        expect(lido.areaId, area.id);
        expect(lido.operacaoId, isNull);
        expect(lido.operacaoOutro, 'Capina "química" ção');
        expect(lido.aplicadorIds, unorderedEquals([bomba1, bomba2]));
        expect(lido.aplicadorOutro, 'Bomba do vizinho');
        expect(lido.talhaoOutro, "Baixada d'água");
        expect(lido.trabalhadorIds, unorderedEquals([ze.id, tiao.id]));
        expect(lido.trabalhadorOutro, 'Zé da diária 🌱');
        expect(lido.itens.last.produtoOutro, 'Roundup');
        expect(lido.caldaTotalL, 299.95);
        expect(lido.itens.first.receita!.quantidade, 500.125);
        expect(lido.itens.first.receita!.medida, 'mL/100L');
        expect(lido.itens.last.receita, isNull);
        expect(lido.foraDoCadastro, hasLength(4));

        // Reenvio do mesmo código (sinal caiu): devolve o mesmo.
        final deNovo = await aprovacao.receber(
          LancamentoCampo(
            codigo: 'mysql-outros-$sufixo',
            usuarioId: ze.id!,
            data: DateTime(2026, 12, 11),
            operacaoId: operacao.id,
            aplicadorIds: [bomba1],
            talhaoIds: [talhao.id!],
            itens: [
              ItemLancamento(insumoId: insumo.id, quantidade: 1, unidade: 'L'),
            ],
            enviadoEm: DateTime(2026, 12, 11, 17, 31),
          ),
        );
        expect(deNovo.id, l.id);

        // Sem resolver não aprova; resolvido, aprova uma vez só mesmo com
        // dois cliques ao mesmo tempo.
        await expectLater(
          aprovacao.aprovar(l.id!, chefe, taxaLitrosPorHa: 100),
          throwsA(isA<DadoInvalidoException>()),
        );
        final correcao = CorrecaoLancamento(
          operacaoId: operacao.id,
          talhaoIds: [talhao.id!],
          aplicadorIds: [bomba1, bomba2],
          itens: [
            ItemLancamento(insumoId: insumo.id, quantidade: 1.5, unidade: 'L'),
          ],
        );
        final resultados = await Future.wait([
          for (var i = 0; i < 2; i++)
            aprovacao
                .aprovar(l.id!, chefe, taxaLitrosPorHa: 100, correcao: correcao)
                .then<Object?>((r) => r, onError: (Object e) => e),
        ]);
        expect(resultados.whereType<DadoInvalidoException>(), hasLength(1));
        final aprovado = (await campo.buscarLancamento(l.id!))!;
        expect(aprovado.situacao, SituacaoLancamento.aprovado);
        final aplicacao = await repos.aplicacoes.buscarPorId(
          aprovado.aplicacaoId!,
        );
        expect(aplicacao!.observacao, contains('Tião $sufixo'));
        expect(aplicacao.observacao, contains('Zé da diária'));
      });

      test('colheita em quilos: grava, lê e aprova com gente nova', () async {
        final colheita = await repos.operacoes.salvar(
          Operacao(
            descricao: 'Colheita $sufixo',
            categoria: 'Colheita',
            usaInsumo: false,
            equipamento: UsoEquipamento.nao,
            unidadeProducao: unidadeColheita,
          ),
        );
        final ana = await repos.pessoas.salvar(
          PessoaEquipe(nome: 'Ana $sufixo', vinculo: VinculoPessoa.temporario),
        );
        await repos.colheita.salvarMedidas([
          MedidaAlqueire(
            talhaoId: talhao.id!,
            valeDesde: DateTime(2026, 5, 1),
            pesoKg: 34,
            valor: 30,
          ),
        ]);
        final l = await aprovacao.receber(
          LancamentoCampo(
            codigo: 'mysql-colheita-$sufixo',
            usuarioId: ze.id!,
            data: DateTime(2026, 6, 11),
            operacaoId: colheita.id,
            talhaoIds: [talhao.id!],
            pessoas: [
              PessoaLancamento(pessoaId: ana.id, pesoKg: 118.55),
              PessoaLancamento(nomeOutro: 'Zeca $sufixo', pesoKg: 95),
              PessoaLancamento(pessoaId: null, nomeOutro: 'Rita $sufixo'),
            ],
            itens: const [],
            enviadoEm: DateTime(2026, 6, 11, 17, 30),
          ),
        );

        final lido = (await campo.buscarLancamento(l.id!))!;
        expect(lido.emQuilos, isTrue);
        expect(lido.totalKg, 213.55);
        expect(
          {for (final p in lido.pessoas) (p.pessoaId, p.nomeOutro, p.pesoKg)},
          {
            (ana.id, null, 118.55),
            (null, 'Zeca $sufixo', 95.0),
            (null, 'Rita $sufixo', null),
          },
        );

        final r = await aprovacao.aprovar(
          l.id!,
          chefe,
          correcao: CorrecaoLancamento(
            pessoas: [
              for (final p in lido.pessoas)
                if (p.temProducao) p,
            ],
          ),
          confirmado: true,
        );

        final zeca = (await repos.pessoas.buscarPorNome('Zeca $sufixo'))!;
        expect(zeca.vinculo, VinculoPessoa.temporario);
        expect(zeca.dataEntrada, DateTime(2026, 6, 11));
        expect(await repos.pessoas.buscarPorNome('Rita $sufixo'), isNull);
        final servico = (await repos.servicos.buscarPorId(r.servico.id!))!;
        expect(
          {
            for (final p in servico.pessoas)
              (p.pessoaId, p.pesoKg, p.quantidade, p.valor),
          },
          {(ana.id, 118.55, 3.49, 104.7), (zeca.id, 95.0, 2.79, 83.7)},
        );
      });

      test('banco recusa lançamento sem trabalho nenhum', () async {
        // A regra do CHECK no banco vale mesmo se o código falhar.
        await expectLater(
          banco.usar('teste', (c) async {
            await c.execute(
              'INSERT INTO lancamento_campo (codigo, id_usuario_campo, '
              'data_aplicacao, enviado_em) VALUES '
              "('sem-trabalho-$sufixo', ${ze.id}, '2026-12-11', NOW())",
            );
          }),
          throwsA(anything),
        );
      });
    },
  );
}
