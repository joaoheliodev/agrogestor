import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/receita.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/exceptions/registro_nao_encontrado_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/models/aplicacao.dart';
import 'package:caderno_fazenda/models/bomba_costal.dart';
import 'package:caderno_fazenda/repositories/interfaces/aplicacao_repository.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/servicos/servico.dart';
import 'package:test/test.dart';

import 'ajuda_campo.dart';

void main() {
  late AmbienteCampo a;
  setUp(() async => a = await AmbienteCampo.criar());

  test('lançamento recebido fica pendente e não vira aplicação', () async {
    final l = await a.aprovacao.receber(a.lancamento());
    expect(l.situacao, SituacaoLancamento.pendente);
    expect(await a.repos.aplicacoes.listarTodos(), isEmpty);
  });

  test('envio repetido com o mesmo código não duplica', () async {
    final primeiro = await a.aprovacao.receber(a.lancamento());
    final repetido = await a.aprovacao.receber(a.lancamento());
    expect(repetido.id, primeiro.id);
    expect(await a.campo.listarLancamentos(), hasLength(1));
  });

  test('recusa lançamento com talhão que não existe', () {
    final l = LancamentoCampo(
      codigo: 'codigo-teste-0002',
      usuarioId: a.trabalhador.id!,
      data: DateTime(2026, 12, 11),
      operacaoId: a.dados.operacao.id!,
      aplicadorId: a.dados.drone.id!,
      talhaoIds: [999],
      itens: [ItemLancamento(insumoId: 1, quantidade: 1, unidade: 'L')],
      enviadoEm: a.agora,
    );
    expect(
      a.aprovacao.receber(l),
      throwsA(isA<RegistroNaoEncontradoException>()),
    );
  });

  test('a dose por hectare é o total gasto dividido pela área', () async {
    final l = await a.aprovacao.receber(
      a.lancamento(
        itens: [
          ItemLancamento(
            insumoId: a.dados.boro.id,
            quantidade: 1400,
            unidade: 'g',
          ),
        ],
      ),
    );
    final s = await a.aprovacao.sugerir(l);
    expect(s.areaTotalHa, 2.8);
    expect(s.doses.single.dosePorHa, closeTo(0.5, 1e-9));
    expect(s.doses.single.unidade, 'kg/ha');
  });

  test('aprovar cria a aplicação com a dose calculada', () async {
    final l = await a.aprovacao.receber(a.lancamento());
    final r = await a.aprovacao.aprovar(l.id!, a.admin, taxaLitrosPorHa: 100);
    final aplicacoes = await a.repos.aplicacoes.listarTodos();
    expect(aplicacoes, hasLength(1));
    final item = aplicacoes.single.insumos.single;
    expect(item.doseRealizada, closeTo(1.5 / 2.8, 1e-9));
    expect(item.dosePrevista, closeTo(1.5 / 2.8, 1e-9));
    expect(aplicacoes.single.observacao, contains('Celular #${l.id} (Zé)'));

    final gravado = await a.campo.buscarLancamento(l.id!);
    expect(gravado!.situacao, SituacaoLancamento.aprovado);
    expect(gravado.aplicacaoId, r.aplicacao!.id);
    expect(gravado.decididoPor, a.admin.id);
  });

  test('a correção vale para a aplicação e o original fica igual', () async {
    final l = await a.aprovacao.receber(a.lancamento());
    await a.aprovacao.aprovar(
      l.id!,
      a.admin,
      taxaLitrosPorHa: 100,
      dosesPrevistas: {a.dados.orkestra.id!: 0.5},
      correcao: CorrecaoLancamento(
        talhaoIds: [a.dados.chico1.id!, a.dados.chico2.id!],
      ),
    );
    final aplicacao = (await a.repos.aplicacoes.listarTodos()).single;
    expect(aplicacao.talhoes, hasLength(2));
    expect(aplicacao.insumos.single.dosePrevista, 0.5);
    final original = await a.campo.buscarLancamento(l.id!);
    expect(original!.talhaoIds, [a.dados.chico1.id]);
  });

  test('produto fora do cadastro precisa ser escolhido antes', () async {
    final l = await a.aprovacao.receber(
      a.lancamento(
        itens: [
          ItemLancamento(
            insumoId: null,
            produtoOutro: 'Produto novo',
            quantidade: 2,
            unidade: 'L',
          ),
        ],
      ),
    );
    await expectLater(
      a.aprovacao.aprovar(l.id!, a.admin, taxaLitrosPorHa: 100),
      throwsA(isA<DadoInvalidoException>()),
    );
    expect(await a.repos.aplicacoes.listarTodos(), isEmpty);
    expect((await a.campo.buscarLancamento(l.id!))!.pendente, isTrue);
  });

  test('recusar exige motivo e não cria aplicação', () async {
    final l = await a.aprovacao.receber(a.lancamento());
    await expectLater(
      a.aprovacao.recusar(l.id!, a.admin, '  '),
      throwsA(isA<DadoInvalidoException>()),
    );
    final recusado = await a.aprovacao.recusar(l.id!, a.admin, 'repetido');
    expect(recusado.situacao, SituacaoLancamento.recusado);
    expect(recusado.motivoRecusa, 'repetido');
    expect(await a.repos.aplicacoes.listarTodos(), isEmpty);
  });

  test('não decide duas vezes nem deixa trabalhador decidir', () async {
    final l = await a.aprovacao.receber(a.lancamento());
    await expectLater(
      a.aprovacao.recusar(l.id!, a.trabalhador, 'quero'),
      throwsA(isA<DadoInvalidoException>()),
    );
    await a.aprovacao.aprovar(l.id!, a.admin, taxaLitrosPorHa: 100);
    await expectLater(
      a.aprovacao.aprovar(l.id!, a.admin, taxaLitrosPorHa: 100),
      throwsA(isA<DadoInvalidoException>()),
    );
    expect(await a.repos.aplicacoes.listarTodos(), hasLength(1));
  });

  test('sugere o total de calda pelos tanques e a capacidade', () async {
    final l = await a.aprovacao.receber(a.lancamento(tanques: 2));
    final s = await a.aprovacao.sugerir(l);
    expect(s.caldaSugeridaL, 2 * a.dados.drone.capacidadeMaximaL!);
  });

  test('o total que o trabalhador escreveu vale mais que os tanques', () async {
    final l = await a.aprovacao.receber(
      a.lancamento(tanques: 2, caldaTotalL: 300),
    );
    expect((await a.aprovacao.sugerir(l)).caldaSugeridaL, 300);
  });

  group('receita', () {
    ItemLancamento boro({Receita? receita}) => ItemLancamento(
      insumoId: a.dados.boro.id,
      quantidade: 1400,
      unidade: 'g',
      receita: receita,
    );

    test('a dose pedida sai da receita e da calda', () async {
      // 5 L em 1.000 L: 280 L levam 1,4 L, ou 0,5 L/ha nos 2,8 ha.
      final l = await a.aprovacao.receber(
        a.lancamento(
          itens: [
            ItemLancamento(
              insumoId: a.dados.orkestra.id,
              quantidade: 1.5,
              unidade: 'L',
              receita: Receita(5, 'L/1000L'),
            ),
          ],
        ),
      );
      await a.aprovacao.aprovar(l.id!, a.admin, caldaTotalL: 280);
      final item = (await a.repos.aplicacoes.listarTodos()).single.insumos;
      expect(item.single.dosePrevista, closeTo(0.5, 1e-6));
      expect(item.single.doseRealizada, closeTo(1.5 / 2.8, 1e-6));
    });

    test('a dose pedida escrita na aprovação vale mais', () async {
      final l = await a.aprovacao.receber(
        a.lancamento(itens: [boro(receita: Receita(500, 'g/100L'))]),
      );
      await a.aprovacao.aprovar(
        l.id!,
        a.admin,
        caldaTotalL: 280,
        dosesPrevistas: {a.dados.boro.id!: 0.45},
      );
      final item = (await a.repos.aplicacoes.listarTodos()).single.insumos;
      expect(item.single.dosePrevista, 0.45);
    });

    test('produto em quilos sem receita não pede nem guarda calda', () async {
      final l = await a.aprovacao.receber(a.lancamento(itens: [boro()]));
      await a.aprovacao.aprovar(l.id!, a.admin, caldaTotalL: 280);
      final app = (await a.repos.aplicacoes.listarTodos()).single;
      expect(app.caldaTotalL, isNull);
    });

    test('produto em quilos com receita pede a calda', () async {
      final l = await a.aprovacao.receber(
        a.lancamento(itens: [boro(receita: Receita(500, 'g/100L'))]),
      );
      await expectLater(
        a.aprovacao.aprovar(l.id!, a.admin),
        throwsA(isA<DadoInvalidoException>()),
      );
      await a.aprovacao.aprovar(l.id!, a.admin, caldaTotalL: 280);
      final app = (await a.repos.aplicacoes.listarTodos()).single;
      expect(app.caldaTotalL, 280);
      expect(app.insumos.single.dosePrevista, closeTo(0.5, 1e-6));
    });

    test('litros e quilos não se misturam', () {
      expect(
        () => boro(receita: Receita(5, 'L/1000L')),
        throwsA(isA<DadoInvalidoException>()),
      );
    });
  });

  group('total de calda', () {
    test('a calda por hectare sai do total e da área', () async {
      final l = await a.aprovacao.receber(a.lancamento());
      final r = await a.aprovacao.aprovar(l.id!, a.admin, caldaTotalL: 560);
      expect(r.resultadoAplicacao!.volumeCaldaL, closeTo(560, 1e-9));
    });

    test('talhão corrigido muda a conta, e o total fica', () async {
      final l = await a.aprovacao.receber(a.lancamento());
      // 2.900 L em 2,8 ha dão 1.035 L/ha; com o Chico2 junto, 547.
      await expectLater(
        a.aprovacao.aprovar(l.id!, a.admin, caldaTotalL: 2900),
        throwsA(isA<ValorForaDoComumException>()),
      );
      final r = await a.aprovacao.aprovar(
        l.id!,
        a.admin,
        caldaTotalL: 2900,
        correcao: CorrecaoLancamento(
          talhaoIds: [a.dados.chico1.id!, a.dados.chico2.id!],
        ),
      );
      expect(r.resultadoAplicacao!.volumeCaldaL, closeTo(2900, 1e-9));
    });

    test('zero, negativo e o que não é número são recusados', () async {
      final l = await a.aprovacao.receber(a.lancamento());
      for (final total in [0.0, -5.0, double.nan, double.infinity]) {
        await expectLater(
          a.aprovacao.aprovar(
            l.id!,
            a.admin,
            caldaTotalL: total,
            confirmado: true,
          ),
          throwsA(
            isA<DadoInvalidoException>().having(
              (e) => e.frase,
              'frase',
              'Total de calda: deve ser maior que zero',
            ),
          ),
          reason: '$total',
        );
      }
      expect((await a.campo.buscarLancamento(l.id!))!.pendente, isTrue);
    });

    test('menos litros que o produto pergunta antes', () async {
      final l = await a.aprovacao.receber(a.lancamento());
      Future<void> aprovar(double total, {bool confirmado = false}) => a
          .aprovacao
          .aprovar(l.id!, a.admin, caldaTotalL: total, confirmado: confirmado);
      await expectLater(
        aprovar(1.4),
        throwsA(
          isA<ValorForaDoComumException>().having(
            (e) => e.frase,
            'frase',
            'Total de calda: 1,4 L é menos que os 1,5 L de produto. O total é '
                'a água mais o produto',
          ),
        ),
      );
      expect((await a.campo.buscarLancamento(l.id!))!.pendente, isTrue);
      await aprovar(1.4, confirmado: true);
      expect(await a.repos.aplicacoes.listarTodos(), hasLength(1));
    });

    test('produto puro, sem água, é calda do mesmo tamanho', () async {
      final l = await a.aprovacao.receber(a.lancamento());
      await a.aprovacao.aprovar(l.id!, a.admin, caldaTotalL: 1.5);
      expect(await a.repos.aplicacoes.listarTodos(), hasLength(1));
    });
  });

  test('duas aprovações ao mesmo tempo criam uma aplicação só', () async {
    final l = await a.aprovacao.receber(a.lancamento());
    final resultados = await Future.wait([
      for (var i = 0; i < 2; i++)
        a.aprovacao
            .aprovar(l.id!, a.admin, taxaLitrosPorHa: 100)
            .then<Object?>((r) => r, onError: (Object e) => e),
    ]);
    expect(resultados.whereType<DadoInvalidoException>(), hasLength(1));
    expect(await a.repos.aplicacoes.listarTodos(), hasLength(1));
  });

  test('aprovar e recusar ao mesmo tempo: só um vale', () async {
    final l = await a.aprovacao.receber(a.lancamento());
    final resultados = await Future.wait<Object?>([
      a.aprovacao
          .aprovar(l.id!, a.admin, taxaLitrosPorHa: 100)
          .then<Object?>((r) => r, onError: (Object e) => e),
      a.aprovacao
          .recusar(l.id!, a.admin, 'errado')
          .then<Object?>((r) => r, onError: (Object e) => e),
    ]);
    expect(resultados.whereType<DadoInvalidoException>(), hasLength(1));
    final gravado = await a.campo.buscarLancamento(l.id!);
    final aplicacoes = await a.repos.aplicacoes.listarTodos();
    expect(
      gravado!.situacao == SituacaoLancamento.aprovado,
      aplicacoes.length == 1,
    );
  });

  test(
    'se o registro da aplicação falha, o lançamento volta a pendente',
    () async {
      final l = await a.aprovacao.receber(a.lancamento());
      await expectLater(
        a.aprovacao.aprovar(l.id!, a.admin, taxaLitrosPorHa: 0),
        throwsA(isA<DadoInvalidoException>()),
      );
      final gravado = await a.campo.buscarLancamento(l.id!);
      expect(gravado!.pendente, isTrue);
      expect(gravado.decididoPor, isNull);
      await a.aprovacao.aprovar(l.id!, a.admin, taxaLitrosPorHa: 100);
      expect(await a.repos.aplicacoes.listarTodos(), hasLength(1));
    },
  );
  test(
    'aceita múltiplos equipamentos por operação e registra na aprovação',
    () async {
      final bomba = await a.repos.aplicadores.salvar(
        BombaCostal(modelo: 'Jacto PJH', capacidadeMaximaL: 20),
      );
      final l = await a.aprovacao.receber(
        LancamentoCampo(
          codigo: 'codigo-multi-equip-01',
          usuarioId: a.trabalhador.id!,
          data: DateTime(2026, 12, 11),
          operacaoId: a.dados.operacao.id!,
          aplicadorIds: [a.dados.drone.id!, bomba.id!, a.dados.drone.id!],
          talhaoIds: [a.dados.chico1.id!],
          itens: [
            ItemLancamento(
              insumoId: a.dados.orkestra.id,
              quantidade: 1.5,
              unidade: 'L',
            ),
          ],
          tanques: 2,
          enviadoEm: a.agora,
        ),
      );
      expect(l.aplicadorIds, [a.dados.drone.id!, bomba.id!]);
      expect(l.aplicadorId, a.dados.drone.id!);

      // Capacidades diferentes (70 L e 20 L) não chutam calda sugerida.
      final sugestao = await a.aprovacao.sugerir(l);
      expect(sugestao.caldaSugeridaL, isNull);

      final resultado = await a.aprovacao.aprovar(
        l.id!,
        a.admin,
        taxaLitrosPorHa: 100,
      );
      final aplicacoes = await a.repos.aplicacoes.listarTodos();
      expect(aplicacoes, hasLength(1));
      expect(resultado.aplicacao!.observacao, contains('Equipamentos:'));
      expect(resultado.aplicacao!.observacao, contains('drone DJI'));
      expect(
        resultado.aplicacao!.observacao,
        contains('bomba costal Jacto PJH'),
      );
    },
  );

  test('exige ao menos um equipamento válido ao criar e receber', () async {
    expect(
      () => LancamentoCampo(
        codigo: 'codigo-sem-equip-01',
        usuarioId: a.trabalhador.id!,
        data: DateTime(2026, 12, 11),
        operacaoId: a.dados.operacao.id!,
        aplicadorIds: const [],
        talhaoIds: [a.dados.chico1.id!],
        itens: [ItemLancamento(insumoId: 1, quantidade: 1, unidade: 'L')],
        enviadoEm: a.agora,
      ),
      throwsA(isA<DadoInvalidoException>()),
    );

    final invalido = LancamentoCampo(
      codigo: 'codigo-equip-999-01',
      usuarioId: a.trabalhador.id!,
      data: DateTime(2026, 12, 11),
      operacaoId: a.dados.operacao.id!,
      aplicadorIds: [a.dados.drone.id!, 9999],
      talhaoIds: [a.dados.chico1.id!],
      itens: [
        ItemLancamento(
          insumoId: a.dados.orkestra.id,
          quantidade: 1,
          unidade: 'L',
        ),
      ],
      enviadoEm: a.agora,
    );
    await expectLater(
      a.aprovacao.receber(invalido),
      throwsA(isA<RegistroNaoEncontradoException>()),
    );
  });

  test('se servicos.salvar falhar após criar aplicação, remove órfã e retry cria uma só', () async {
    final srvRepo = a.repos.servicos as ServicoRepositoryMemoria;
    final l = await a.aprovacao.receber(a.lancamento());
    srvRepo.bancoIndisponivel = true;

    await expectLater(
      a.aprovacao.aprovar(l.id!, a.admin, taxaLitrosPorHa: 100),
      throwsA(isA<PersistenciaException>()),
    );
    expect(await a.repos.aplicacoes.listarTodos(), isEmpty);
    expect((await a.campo.buscarLancamento(l.id!))!.pendente, isTrue);

    srvRepo.bancoIndisponivel = false;
    final ok = await a.aprovacao.aprovar(l.id!, a.admin, taxaLitrosPorHa: 100);
    expect(ok.aplicacao, isNotNull);
    expect(await a.repos.aplicacoes.listarTodos(), hasLength(1));
    expect(await a.repos.servicos.listar(), hasLength(1));
  });

  test(
    'se remover órfã e salvarDecisao falharem, não chama voltarParaPendente',
    () async {
      final campoFalho = _CampoQueFalhaAoSalvarDecisao(a.campo);
      final appNaoRemove = _AplicacaoQueNaoRemove(a.repos.aplicacoes);
      final reposFalho = Repositorios(
        origem: a.repos.origem,
        persistente: a.repos.persistente,
        areas: a.repos.areas,
        talhoes: a.repos.talhoes,
        operacoes: a.repos.operacoes,
        aplicadores: a.repos.aplicadores,
        insumos: a.repos.insumos,
        aplicacoes: appNaoRemove,
        pessoas: a.repos.pessoas,
        servicos: a.repos.servicos,
        auditoria: a.repos.auditoria,
      );
      final aprovacao = AprovacaoService(
        campoFalho,
        reposFalho,
        parametros: () =>
            ParametrosOperacionais(toleranciaSobredosePercentual: 10),
      );

      final srvRepo = a.repos.servicos as ServicoRepositoryMemoria;
      final l = await aprovacao.receber(a.lancamento());
      srvRepo.bancoIndisponivel = true;

      await expectLater(
        aprovacao.aprovar(l.id!, a.admin, taxaLitrosPorHa: 100),
        throwsA(isA<PersistenciaException>()),
      );
      expect(campoFalho.chamouVoltarParaPendente, isFalse);
      expect(await a.repos.aplicacoes.listarTodos(), hasLength(1));
    },
  );
}

class _CampoQueFalhaAoSalvarDecisao implements CampoRepository {
  final CampoRepository _base;
  bool chamouVoltarParaPendente = false;

  _CampoQueFalhaAoSalvarDecisao(this._base);

  @override
  String get origem => _base.origem;
  @override
  Future<UsuarioCampo> salvarUsuario(UsuarioCampo u) => _base.salvarUsuario(u);
  @override
  Future<UsuarioCampo?> buscarUsuario(int id) => _base.buscarUsuario(id);
  @override
  Future<List<UsuarioCampo>> listarUsuarios() => _base.listarUsuarios();
  @override
  Future<LancamentoCampo> inserirLancamento(LancamentoCampo l) =>
      _base.inserirLancamento(l);
  @override
  Future<LancamentoCampo?> buscarLancamento(int id) =>
      _base.buscarLancamento(id);
  @override
  Future<ContagemLancamentos> contarPorSituacao() => _base.contarPorSituacao();

  @override
  Future<List<LancamentoCampo>> listarLancamentos({
    SituacaoLancamento? situacao,
    int? usuarioId,
    int limite = 200,
    int pular = 0,
    bool maisAntigosPrimeiro = false,
  }) => _base.listarLancamentos(
    situacao: situacao,
    usuarioId: usuarioId,
    limite: limite,
    pular: pular,
    maisAntigosPrimeiro: maisAntigosPrimeiro,
  );
  @override
  Future<bool> reservarDecisao(
    int id,
    SituacaoLancamento nova, {
    required int decididoPor,
    required DateTime decididoEm,
    String? motivoRecusa,
  }) => _base.reservarDecisao(
    id,
    nova,
    decididoPor: decididoPor,
    decididoEm: decididoEm,
    motivoRecusa: motivoRecusa,
  );
  @override
  Future<void> voltarParaPendente(int id) {
    chamouVoltarParaPendente = true;
    return _base.voltarParaPendente(id);
  }

  @override
  Future<void> salvarDecisao(LancamentoCampo lancamento) async {
    throw PersistenciaException('salvar decisão (simulado)');
  }
}

class _AplicacaoQueNaoRemove implements AplicacaoRepository {
  final AplicacaoRepository _base;

  _AplicacaoQueNaoRemove(this._base);

  @override
  Future<Aplicacao> salvar(Aplicacao entidade) => _base.salvar(entidade);
  @override
  Future<Aplicacao?> buscarPorId(int id) => _base.buscarPorId(id);
  @override
  Future<List<Aplicacao>> listarTodos() => _base.listarTodos();
  @override
  Future<bool> remover(int id) async => false;
  @override
  Future<List<Aplicacao>> listarPorPeriodo(DateTime de, DateTime ate) =>
      _base.listarPorPeriodo(de, ate);
  @override
  Future<List<Aplicacao>> listarPorTalhao(int talhaoId) =>
      _base.listarPorTalhao(talhaoId);
  @override
  Future<List<Aplicacao>> listarRecentes({
    required int limite,
    int pular = 0,
  }) => _base.listarRecentes(limite: limite, pular: pular);
  @override
  Future<int> contar() => _base.contar();
  @override
  Future<List<DateTime>> listarMeses() => _base.listarMeses();
  @override
  Future<List<SaidaDeInsumo>> somarSaidas({required DateTime recentesDesde}) =>
      _base.somarSaidas(recentesDesde: recentesDesde);
}
