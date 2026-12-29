import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/exceptions/talhao_invalido_exception.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/servicos/servico.dart';
import 'package:test/test.dart';

void main() {
  group('Operacao (perfil de serviço)', () {
    test('compatibilidade: padrão é aplicação com equipamento obrigatório', () {
      final op = Operacao(descricao: 'Pulverização');
      expect(op.categoria, 'Aplicação');
      expect(op.usaInsumo, isTrue);
      expect(op.equipamento, UsoEquipamento.obrigatorio);
      expect(op.unidadeProducao, isNull);
      expect(op.contaProducao, isFalse);
      expect(op.ativo, isTrue);
    });

    test('serviço sem insumo pode dispensar equipamento e contar produção', () {
      final op = Operacao(
        descricao: 'Desbrota',
        categoria: 'Tratos culturais',
        usaInsumo: false,
        equipamento: UsoEquipamento.nao,
        unidadeProducao: 'plantas',
      );
      expect(op.contaProducao, isTrue);
      expect(op.unidadeProducao, 'plantas');
      expect(op.equipamento.codigo, 'nao');
      expect(UsoEquipamento.deCodigo('opcional'), UsoEquipamento.opcional);
    });

    test('recusa usaInsumo = true sem equipamento obrigatório', () {
      expect(
        () => Operacao(
          descricao: 'Adubação foliar',
          usaInsumo: true,
          equipamento: UsoEquipamento.opcional,
        ),
        throwsA(isA<DadoInvalidoException>()),
      );
      expect(
        () => Operacao(
          descricao: 'Formicida',
          usaInsumo: true,
          equipamento: UsoEquipamento.nao,
        ),
        throwsA(isA<DadoInvalidoException>()),
      );
    });

    test('recusa categoria ou unidade de produção desconhecida', () {
      expect(
        () => Operacao(descricao: 'Teste', categoria: 'Inexistente'),
        throwsA(isA<DadoInvalidoException>()),
      );
      expect(
        () => Operacao(
          descricao: 'Teste',
          usaInsumo: false,
          equipamento: UsoEquipamento.nao,
          unidadeProducao: 'caixas',
        ),
        throwsA(isA<DadoInvalidoException>()),
      );
    });
  });

  group('Talhao.plantas', () {
    test('aceita null ou inteiro positivo e recusa <= 0', () {
      final area = Area(nome: 'Sítio Teste', id: 1);
      final t1 = Talhao(nome: 'T1', hectares: 2.5, area: area);
      expect(t1.plantas, isNull);
      final t2 = Talhao(nome: 'T2', hectares: 2.8, area: area, plantas: 8400);
      expect(t2.plantas, 8400);
      expect(
        () => Talhao(nome: 'T3', hectares: 1, area: area, plantas: 0),
        throwsA(isA<TalhaoInvalidoException>()),
      );
      expect(
        () => Talhao(nome: 'T4', hectares: 1, area: area, plantas: -5),
        throwsA(isA<TalhaoInvalidoException>()),
      );
    });
  });

  group('PessoaEquipeRepositoryMemoria', () {
    test(
      'salva, filtra ativas, busca por nome/usuário e impede duplicidade',
      () async {
        final repo = PessoaEquipeRepositoryMemoria();
        final p1 = await repo.salvar(
          PessoaEquipe(
            nome: 'Fulano',
            vinculo: VinculoPessoa.fixo,
            usuarioCampoId: 1,
          ),
        );
        final p2 = await repo.salvar(
          PessoaEquipe(
            nome: 'Beltrano',
            vinculo: VinculoPessoa.diarista,
            ativo: false,
          ),
        );
        expect(p1.id, isNotNull);
        expect(await repo.listar(), hasLength(2));
        expect(await repo.listar(soAtivas: true), [p1]);
        expect((await repo.buscarPorNome('fulano'))?.id, p1.id);
        expect((await repo.buscarPorUsuarioCampo(1))?.id, p1.id);
        expect(p2.vinculo, VinculoPessoa.diarista);

        await expectLater(
          repo.salvar(PessoaEquipe(nome: 'FULANO')),
          throwsA(isA<PersistenciaException>()),
        );
        await expectLater(
          repo.salvar(PessoaEquipe(nome: 'Cicrano', usuarioCampoId: 1)),
          throwsA(isA<PersistenciaException>()),
        );
      },
    );
  });

  group('LancamentoCampo (formato novo e antigo)', () {
    final desbrota = Operacao(
      id: 3,
      descricao: 'Desbrota',
      categoria: 'Tratos culturais',
      usaInsumo: false,
      equipamento: UsoEquipamento.nao,
      unidadeProducao: 'plantas',
    );
    final pulverizacao = Operacao(id: 1, descricao: 'Pulverização');

    test(
      'aceita desbrota sem produto, sem equipamento e com quantidade opcional',
      () {
        final l = LancamentoCampo(
          codigo: 'serv-desbrota-001',
          usuarioId: 1,
          data: DateTime(2026, 12, 20),
          operacaoId: desbrota.id,
          talhaoIds: [1],
          pessoas: [
            PessoaLancamento(pessoaId: 1, quantidade: 350),
            PessoaLancamento(nomeOutro: 'Beltrano', quantidade: null),
          ],
          itens: const [],
          enviadoEm: DateTime(2026, 12, 20, 12),
        );
        l.validarComOperacao(desbrota);
        expect(l.formatoNovo, isTrue);
        expect(l.totalProducao, 350);
        expect(l.foraDoCadastro, ['pessoa "Beltrano"']);
      },
    );

    test(
      'sem nenhuma quantidade, totalProducao é null e permite vários talhões',
      () {
        final l = LancamentoCampo(
          codigo: 'serv-desbrota-002',
          usuarioId: 1,
          data: DateTime(2026, 12, 20),
          operacaoId: desbrota.id,
          talhaoIds: [1, 2],
          pessoas: [PessoaLancamento(pessoaId: 1)],
          itens: const [],
          enviadoEm: DateTime(2026, 12, 20, 12),
        );
        l.validarComOperacao(desbrota);
        expect(l.totalProducao, isNull);
      },
    );

    test('com alguma quantidade recusa mais de um talhão', () {
      expect(
        () => LancamentoCampo(
          codigo: 'serv-desbrota-003',
          usuarioId: 1,
          data: DateTime(2026, 12, 20),
          operacaoId: desbrota.id,
          talhaoIds: [1, 2],
          pessoas: [PessoaLancamento(pessoaId: 1, quantidade: 100)],
          itens: const [],
          enviadoEm: DateTime(2026, 12, 20, 12),
        ),
        throwsA(isA<DadoInvalidoException>()),
      );
    });

    test('recusa quantidade em serviço que não conta produção', () {
      final l = LancamentoCampo(
        codigo: 'serv-pulv-001',
        usuarioId: 1,
        data: DateTime(2026, 12, 20),
        operacaoId: pulverizacao.id,
        aplicadorIds: [1],
        talhaoIds: [1],
        pessoas: [PessoaLancamento(pessoaId: 1, quantidade: 10)],
        itens: [ItemLancamento(insumoId: 1, quantidade: 2, unidade: 'L')],
        enviadoEm: DateTime(2026, 12, 20, 12),
      );
      expect(
        () => l.validarComOperacao(pulverizacao),
        throwsA(isA<DadoInvalidoException>()),
      );
    });

    test(
      'trabalho Outro aceita quantidade somente com unidadeProducaoOutro',
      () {
        expect(
          () => LancamentoCampo(
            codigo: 'serv-outro-001',
            usuarioId: 1,
            data: DateTime(2026, 12, 20),
            operacaoId: null,
            operacaoOutro: 'Serviço novo',
            talhaoIds: [1],
            pessoas: [PessoaLancamento(pessoaId: 1, quantidade: 5)],
            itens: const [],
            enviadoEm: DateTime(2026, 12, 20, 12),
          ),
          throwsA(isA<DadoInvalidoException>()),
        );

        final ok = LancamentoCampo(
          codigo: 'serv-outro-002',
          usuarioId: 1,
          data: DateTime(2026, 12, 20),
          operacaoId: null,
          operacaoOutro: 'Serviço novo',
          unidadeProducaoOutro: 'linhas',
          talhaoIds: [1],
          pessoas: [PessoaLancamento(pessoaId: 1, quantidade: 5)],
          itens: const [],
          enviadoEm: DateTime(2026, 12, 20, 12),
        );
        expect(ok.totalProducao, 5);
      },
    );

    test('formato antigo continua exigindo produto e equipamento', () {
      expect(
        () => LancamentoCampo(
          codigo: 'serv-antigo-001',
          usuarioId: 1,
          data: DateTime(2026, 12, 20),
          operacaoId: 1,
          talhaoIds: [1],
          itens: const [],
          enviadoEm: DateTime(2026, 12, 20, 12),
        ),
        throwsA(isA<DadoInvalidoException>()),
      );
    });

    test('produção que o banco arredondaria para zero é recusada', () {
      final recusa = throwsA(isA<DadoInvalidoException>());
      expect(() => ProducaoPessoa(pessoaId: 1, quantidade: 0.004), recusa);
      expect(() => PessoaLancamento(pessoaId: 1, quantidade: 0.004), recusa);
      expect(ProducaoPessoa(pessoaId: 1, quantidade: 0.01).quantidade, 0.01);
    });

    test(
      'Servico.totalProducao retorna null quando ninguém informou quantidade',
      () {
        final sSem = Servico(
          operacao: desbrota,
          data: DateTime(2026, 12, 20),
          talhaoIds: [1],
          pessoas: [ProducaoPessoa(pessoaId: 1)],
          unidadeProducao: 'plantas',
        );
        expect(sSem.totalProducao, isNull);
        final sCom = Servico(
          operacao: desbrota,
          data: DateTime(2026, 12, 20),
          talhaoIds: [1],
          pessoas: [
            ProducaoPessoa(pessoaId: 1, quantidade: 200),
            ProducaoPessoa(pessoaId: 2),
            ProducaoPessoa(pessoaId: 3, quantidade: 150),
          ],
          unidadeProducao: 'plantas',
        );
        expect(sCom.totalProducao, 350);
      },
    );
  });
}
