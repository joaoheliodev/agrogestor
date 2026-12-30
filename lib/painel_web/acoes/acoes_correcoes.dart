import 'dart:math';

import 'package:caderno_fazenda/campo/segredo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/exceptions/exclusao_negada_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/galpao/contagem_service.dart';
import 'package:caderno_fazenda/logica/alertas_operacionais.dart';
import 'package:caderno_fazenda/logica/limites_de_bom_senso.dart';
import 'package:caderno_fazenda/logica/normalizacao_dose.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/motivo_reaplicacao.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show formatarNumeroBr;
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/repositories/interfaces/repository.dart';
import 'package:caderno_fazenda/repositories/memoria/estoque_auditoria_memoria.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/aplicacao_service.dart'
    show conferirCalda, porQueADoseEPequena;
import 'package:caderno_fazenda/services/manutencao_service.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/talhao_service.dart';

/// Tipos de registro que podem ser corrigidos ou excluídos na aba **Correções**.
enum TipoRegistroCorrecao {
  area('area', 'Área', 'Áreas', 'area'),
  talhao('talhao', 'Talhão', 'Talhões', 'talhao'),
  insumo('insumo', 'Produto', 'Produtos', 'insumo'),
  aplicador('aplicador', 'Equipamento', 'Equipamentos', 'aplicador'),
  operacao('operacao', 'Serviço', 'Serviços', 'operacao'),
  aplicacao('aplicacao', 'Aplicação', 'Aplicações', 'aplicacao');

  final String codigo;
  final String rotulo;
  final String plural;
  final String tabelaAuditoria;

  const TipoRegistroCorrecao(
    this.codigo,
    this.rotulo,
    this.plural,
    this.tabelaAuditoria,
  );

  /// A ordem das abas: primeiro o que mais se corrige.
  static const naOrdemDaTela = [
    aplicacao,
    talhao,
    insumo,
    aplicador,
    operacao,
    area,
  ];

  static TipoRegistroCorrecao? deCodigo(String? codigo) {
    if (codigo == null) return null;
    for (final t in values) {
      if (t.codigo == codigo) return t;
    }
    return null;
  }
}

/// Uma página da lista de registros que dá para corrigir.
class PaginaCorrecoes {
  /// O nome e, embaixo, o que ajuda a reconhecer o registro.
  final List<({int id, String nome, String apoio})> linhas;
  final int pagina;
  final int totalPaginas;

  const PaginaCorrecoes({
    required this.linhas,
    this.pagina = 1,
    this.totalPaginas = 1,
  });

  const PaginaCorrecoes.vazia() : this(linhas: const []);
}

/// Uma diferença campo a campo para exibir antes de confirmar a correção.
class MudancaRegistro {
  final String campo;
  final String antes;
  final String depois;

  const MudancaRegistro(this.campo, this.antes, this.depois);
}

/// Prévia de correção aguardando confirmação do usuário.
class PreviaCorrecao {
  final TipoRegistroCorrecao tipo;
  final int id;
  final String titulo;
  final List<MudancaRegistro> mudancas;
  final List<String> avisos;
  final bool exigeConfirmacaoExtra;
  final Future<void> Function({required bool confirmado}) _aplicar;

  const PreviaCorrecao({
    required this.tipo,
    required this.id,
    required this.titulo,
    required this.mudancas,
    required this.avisos,
    required this.exigeConfirmacaoExtra,
    required this._aplicar,
  });
}

/// Estado da conferência de exclusão (antes de mostrar o botão vermelho).
class ConferenciaExclusao {
  final TipoRegistroCorrecao tipo;
  final int id;
  final String descricao;
  final String? efeito;
  final bool persistente;
  final String? bloqueio;

  const ConferenciaExclusao({
    required this.tipo,
    required this.id,
    required this.descricao,
    this.efeito,
    required this.persistente,
    this.bloqueio,
  });

  bool get podeExcluir => bloqueio == null;
}

class _PreviaSalva {
  final PreviaCorrecao previa;
  final DateTime criadaEm;

  /// O que a pessoa pediu e como o registro estava, para saber se ele mudou
  /// entre a prévia e o "salvar".
  final Map<String, List<String>> form;
  final String comoEstava;

  const _PreviaSalva(this.previa, this.criadaEm, this.form, this.comoEstava);
}

/// Ações da aba **Correções** (`ManutencaoService` + `TalhaoService`).
///
/// Toda regra fica nos serviços; esta classe lê os campos brasileiros com
/// [lerNumero], monta o "antes e depois" e registra tudo na auditoria.
class AcoesCorrecoes {
  final Repositorios _repos;
  final ParametrosOperacionais Function() _parametros;
  final AuditoriaMemoria _auditoria;
  final DateTime Function() _agora;
  final ManutencaoService _servico;
  final TalhaoService _talhaoService;

  final Map<String, _PreviaSalva> _previas = {};
  static const int _maxPrevias = 15;
  static const Duration _validade = Duration(minutes: 15);

  AcoesCorrecoes(
    this._repos, {
    required this._parametros,
    AuditoriaMemoria? auditoria,
    DateTime Function()? agora,
  }) : _auditoria = auditoria ?? _repos.auditoria,
       _agora = agora ?? DateTime.now,
       _servico = ManutencaoService(
         _repos.areas,
         _repos.talhoes,
         _repos.insumos,
         _repos.aplicadores,
         _repos.operacoes,
         _repos.aplicacoes,
         servicos: _repos.servicos,
         temNoGalpao: ContagemService(_repos).temRegistro,
       ),
       _talhaoService = TalhaoService(_repos.areas, _repos.talhoes);

  /// Quantas aplicações cabem em cada página da lista. Os cadastros são poucos
  /// e vêm todos de uma vez; as aplicações passam de milhares com os anos.
  static const aplicacoesPorPagina = 50;

  String _origem(String? por) => por ?? 'painel do escritório';

  /// Os registros de um [tipo], para escolher qual corrigir.
  Future<PaginaCorrecoes> listar(
    TipoRegistroCorrecao tipo, {
    int pagina = 1,
  }) async {
    if (tipo == TipoRegistroCorrecao.aplicacao) {
      return _listarAplicacoes(pagina);
    }
    final linhas = switch (tipo) {
      TipoRegistroCorrecao.area => [
        for (final a in await _repos.areas.listarTodos())
          (id: a.id!, nome: a.nome, apoio: ''),
      ],
      TipoRegistroCorrecao.talhao => [
        for (final t in await _repos.talhoes.listarTodos())
          (
            id: t.id!,
            nome: t.nome,
            apoio: '${t.area.nome}, ${formatarNumero(t.hectares)} ha',
          ),
      ],
      TipoRegistroCorrecao.insumo => [
        for (final i in await _repos.insumos.listarTodos())
          (id: i.id!, nome: i.nome, apoio: [i.tipo, ?i.marca].join(', ')),
      ],
      TipoRegistroCorrecao.aplicador => [
        for (final a in await _repos.aplicadores.listarTodos())
          (id: a.id!, nome: a.descreverCapacidade(), apoio: ''),
      ],
      TipoRegistroCorrecao.operacao => [
        for (final o in await _repos.operacoes.listarTodos())
          (id: o.id!, nome: o.descricao, apoio: o.categoria),
      ],
      TipoRegistroCorrecao.aplicacao => throw StateError('já tratado acima'),
    };
    linhas.sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
    return PaginaCorrecoes(linhas: linhas);
  }

  Future<PaginaCorrecoes> _listarAplicacoes(int pagina) async {
    final total = await _repos.aplicacoes.contar();
    final paginas = max(1, (total / aplicacoesPorPagina).ceil());
    final atual = pagina.clamp(1, paginas);
    final aplicacoes = await _repos.aplicacoes.listarRecentes(
      limite: aplicacoesPorPagina,
      pular: (atual - 1) * aplicacoesPorPagina,
    );
    return PaginaCorrecoes(
      linhas: [
        for (final a in aplicacoes)
          (
            id: a.id!,
            nome: '${formatarData(a.data)}, ${a.operacao.descricao}',
            apoio:
                '${nomesResumidos(a.talhoes.map((t) => t.nome))} '
                '(${nomesResumidos(a.insumos.map((i) => i.insumo.nome))})',
          ),
      ],
      pagina: atual,
      totalPaginas: paginas,
    );
  }

  /// O registro [id] do [tipo], ou null se ele não existe (mais).
  Future<Entidade?> buscarRegistro(TipoRegistroCorrecao tipo, int id) {
    return switch (tipo) {
      TipoRegistroCorrecao.area => _repos.areas.buscarPorId(id),
      TipoRegistroCorrecao.talhao => _repos.talhoes.buscarPorId(id),
      TipoRegistroCorrecao.insumo => _repos.insumos.buscarPorId(id),
      TipoRegistroCorrecao.aplicador => _repos.aplicadores.buscarPorId(id),
      TipoRegistroCorrecao.operacao => _repos.operacoes.buscarPorId(id),
      TipoRegistroCorrecao.aplicacao => _repos.aplicacoes.buscarPorId(id),
    };
  }

  PreviaCorrecao? buscarPrevia(String? token) {
    _limparPrevias();
    if (token == null || token.isEmpty) return null;
    return _previas[token]?.previa;
  }

  /// Monta uma prévia "antes e depois" para qualquer dos 6 tipos.
  /// Devolve `token == null` e `aviso` quando nada foi alterado.
  Future<({String? token, String? aviso})> prepararPrevia(
    Map<String, List<String>> form,
  ) async {
    final tipo = TipoRegistroCorrecao.deCodigo(_opcional(form, 'tipo'));
    if (tipo == null) {
      throw const FormatException('Tipo de registro inválido.');
    }
    final id = _inteiro(form, 'id', 'registro');
    final previa = await _montarPrevia(tipo, id, form);
    final reais = [
      for (final m in previa.mudancas)
        if (m.antes != m.depois) m,
    ];
    if (reais.isEmpty) {
      return (token: null, aviso: 'Nada foi alterado.');
    }
    final filtrada = PreviaCorrecao(
      tipo: previa.tipo,
      id: previa.id,
      titulo: previa.titulo,
      mudancas: reais,
      avisos: previa.avisos,
      exigeConfirmacaoExtra: previa.exigeConfirmacaoExtra,
      aplicar: previa._aplicar,
    );
    _limparPrevias();
    while (_previas.length >= _maxPrevias) {
      _previas.remove(_previas.keys.first);
    }
    final token = textoAleatorio();
    _previas[token] = _PreviaSalva(
      filtrada,
      _agora(),
      form,
      _comoEstava(previa),
    );
    return (token: token, aviso: null);
  }

  Future<PreviaCorrecao> _montarPrevia(
    TipoRegistroCorrecao tipo,
    int id,
    Map<String, List<String>> form,
  ) async => switch (tipo) {
    TipoRegistroCorrecao.area => await _previaArea(id, form),
    TipoRegistroCorrecao.talhao => await _previaTalhao(id, form),
    TipoRegistroCorrecao.insumo => await _previaInsumo(id, form),
    TipoRegistroCorrecao.aplicador => await _previaAplicador(id, form),
    TipoRegistroCorrecao.operacao => await _previaOperacao(id, form),
    TipoRegistroCorrecao.aplicacao => await _previaAplicacao(id, form),
  };

  static String _comoEstava(PreviaCorrecao previa) =>
      [for (final m in previa.mudancas) '${m.campo}: ${m.antes}'].join('\n');

  /// Aplica uma prévia previamente mostrada ao usuário e grava na auditoria.
  Future<String> confirmarPrevia(
    Map<String, List<String>> form, {
    String? por,
  }) async {
    final token = _obrigatorio(form, 'token', 'prévia');
    final salva = _previas[token];
    if (salva == null || _agora().difference(salva.criadaEm) > _validade) {
      _previas.remove(token);
      throw const FormatException(
        'Essa prévia expirou. Abra o registro e tente de novo.',
      );
    }
    final previa = salva.previa;
    final confirmado = _opcional(form, 'confirmado') == 'sim';
    if (previa.exigeConfirmacaoExtra && !confirmado) {
      throw ValorForaDoComumException(
        'confirmação',
        'Marque "Conferi, pode salvar" para confirmar o valor fora do comum',
      );
    }
    // Salvar grava o registro inteiro: sem esta conferência, a correção que
    // outra pessoa fez enquanto isso era desfeita sem ninguém ver.
    final agora = await _montarPrevia(previa.tipo, previa.id, salva.form);
    if (_comoEstava(agora) != salva.comoEstava) {
      _previas.remove(token);
      throw const FormatException(
        'Alguém mudou este registro enquanto você conferia. Nada foi salvo: '
        'abra o registro e confira de novo.',
      );
    }
    await previa._aplicar(confirmado: true);
    _previas.remove(token);
    final resumoMudancas = previa.mudancas
        .map((m) => '${m.campo}: ${m.antes} -> ${m.depois}')
        .join('; ');
    _auditoria.registrar(
      tabela: previa.tipo.tabelaAuditoria,
      chaveRegistro: '${previa.id}',
      acao: 'ALTERACAO',
      resumo: '${previa.titulo} ($resumoMudancas)',
      origem: _origem(por),
      dataHora: _agora(),
    );
    // O título mostra o registro como era; sem o que mudou, parecia que não
    // salvou.
    final mudou = [
      for (final m in previa.mudancas)
        '${m.campo}, de ${m.antes} para ${m.depois}',
    ];
    return 'Correção salva em ${previa.titulo}: ${mudou.join('; ')}.';
  }

  /// Confere se um registro pode ser excluído (sem apagar nada).
  Future<ConferenciaExclusao> conferirExclusao(
    TipoRegistroCorrecao tipo,
    int id,
  ) async {
    final desc = await _descrever(tipo, id);
    final efeito = tipo == TipoRegistroCorrecao.aplicacao
        ? 'A aplicação e as doses dela serão apagadas. Talhões, produtos, '
              'equipamento e serviço continuam cadastrados.'
        : null;
    try {
      await _chamarExcluir(tipo, id, apenasConferir: true);
      return ConferenciaExclusao(
        tipo: tipo,
        id: id,
        descricao: desc,
        efeito: efeito,
        persistente: _repos.persistente,
      );
    } on ExclusaoNegadaException catch (erro) {
      return ConferenciaExclusao(
        tipo: tipo,
        id: id,
        descricao: desc,
        efeito: efeito,
        persistente: _repos.persistente,
        bloqueio: erro.mensagem,
      );
    }
  }

  /// Executa a exclusão (o serviço recusa de novo se alguém passou a usar).
  Future<String> excluir(Map<String, List<String>> form, {String? por}) async {
    final tipo = TipoRegistroCorrecao.deCodigo(_opcional(form, 'tipo'));
    if (tipo == null) {
      throw const FormatException('Tipo de registro inválido.');
    }
    final id = _inteiro(form, 'id', 'registro');
    final desc = await _descrever(tipo, id);
    await _chamarExcluir(tipo, id, apenasConferir: false);
    _auditoria.registrar(
      tabela: tipo.tabelaAuditoria,
      chaveRegistro: '$id',
      acao: 'EXCLUSAO',
      resumo: 'Excluído: $desc',
      origem: _origem(por),
      dataHora: _agora(),
    );
    return 'Excluído: $desc.';
  }

  // -------------------------------------------------------------------------
  // Prévias por tipo
  // -------------------------------------------------------------------------

  Future<PreviaCorrecao> _previaArea(
    int id,
    Map<String, List<String>> form,
  ) async {
    final area = await _repos.areas.exigirPorId(id, 'área');
    final nome = _obrigatorio(form, 'nome', 'nome da área');
    // Valida antes de abrir a tela de confirmação.
    final conferida = Area(nome: nome);
    final outra = await _repos.areas.buscarPorNome(conferida.nome);
    if (outra != null && !outra.mesmoRegistro(area)) {
      throw FormatException('Já existe a área "${outra.nome}".');
    }
    return PreviaCorrecao(
      tipo: TipoRegistroCorrecao.area,
      id: id,
      titulo: 'área ${area.nome}',
      mudancas: [MudancaRegistro('nome', area.nome, conferida.nome)],
      avisos: const [],
      exigeConfirmacaoExtra: false,
      aplicar: ({required bool confirmado}) async {
        await _servico.corrigirArea(id, nome: conferida.nome);
      },
    );
  }

  Future<PreviaCorrecao> _previaTalhao(
    int id,
    Map<String, List<String>> form,
  ) async {
    final talhao = await _repos.talhoes.exigirPorId(id, 'talhão');
    final nome = _obrigatorio(form, 'nome', 'nome do talhão');
    final hectares = _numero(form, 'hectares', 'hectares');
    final plantas = _inteiroOpcionalBr(form, 'plantas', 'quantas plantas');
    final conferido = Talhao(
      nome: nome,
      hectares: hectares,
      plantas: plantas,
      area: talhao.area,
    );
    final outro = talhao.area.id == null
        ? null
        : await _repos.talhoes.buscarPorAreaENome(
            talhao.area.id!,
            conferido.nome,
          );
    if (outro != null && !outro.mesmoRegistro(talhao)) {
      throw FormatException(
        'Já existe o talhão "${conferido.nome}" nesta área.',
      );
    }
    final avisos = <String>[];
    var extra = false;
    if (hectares > hectaresMaximoComum) {
      extra = true;
      avisos.add(
        '${formatarCompacto(hectares)} ha é muito grande; confira se não '
        'faltou a vírgula.',
      );
    }
    if (hectares != talhao.hectares) {
      final usos = await _repos.aplicacoes.listarPorTalhao(id);
      if (usos.isNotEmpty) {
        final q = usos.length;
        avisos.add(
          '$q ${plural(q, 'aplicação já registrada usa', 'aplicações já registradas usam')} '
          'este talhão: a área e as quantidades passam a usar o novo tamanho.',
        );
      }
    }
    String fmtPlantas(int? v) =>
        v == null ? '(vazio)' : formatarNumeroBr(v, maximoCasas: 0);
    return PreviaCorrecao(
      tipo: TipoRegistroCorrecao.talhao,
      id: id,
      titulo: 'talhão ${descreverTalhao(talhao)}',
      mudancas: [
        MudancaRegistro('nome', talhao.nome, conferido.nome),
        MudancaRegistro(
          'hectares',
          formatarCompacto(talhao.hectares),
          formatarCompacto(hectares),
        ),
        MudancaRegistro(
          'plantas (pés)',
          fmtPlantas(talhao.plantas),
          fmtPlantas(conferido.plantas),
        ),
      ],
      avisos: avisos,
      exigeConfirmacaoExtra: extra,
      aplicar: ({required bool confirmado}) async {
        await _talhaoService.corrigir(
          id,
          nome: conferido.nome,
          hectares: hectares,
          plantas: conferido.plantas,
          limparPlantas: conferido.plantas == null,
          confirmado: confirmado,
        );
      },
    );
  }

  Future<PreviaCorrecao> _previaInsumo(
    int id,
    Map<String, List<String>> form,
  ) async {
    final insumo = await _repos.insumos.exigirPorId(id, 'insumo');
    final nome = _obrigatorio(form, 'nome', 'nome do produto');
    final tipo = _obrigatorio(form, 'tipo_insumo', 'tipo do produto');
    final marca = _opcional(form, 'marca');
    final conferido = Insumo(nome: nome, tipo: tipo, marca: marca);
    for (final outro in await _repos.insumos.listarPorTipo(conferido.tipo)) {
      if (outro.nome.trim().toLowerCase() ==
              conferido.nome.trim().toLowerCase() &&
          !outro.mesmoRegistro(insumo)) {
        throw FormatException(
          'Já existe "${outro.nome}" do tipo ${outro.tipo}.',
        );
      }
    }
    return PreviaCorrecao(
      tipo: TipoRegistroCorrecao.insumo,
      id: id,
      titulo: 'produto ${descreverInsumo(insumo)}',
      mudancas: [
        MudancaRegistro('nome', insumo.nome, conferido.nome),
        MudancaRegistro('tipo', insumo.tipo, conferido.tipo),
        MudancaRegistro(
          'marca',
          insumo.marca ?? '(vazio)',
          conferido.marca ?? '(vazio)',
        ),
      ],
      avisos: const [],
      exigeConfirmacaoExtra: false,
      aplicar: ({required bool confirmado}) async {
        await _servico.corrigirInsumo(
          id,
          nome: conferido.nome,
          tipo: conferido.tipo,
          marca: conferido.marca,
        );
      },
    );
  }

  Future<PreviaCorrecao> _previaAplicador(
    int id,
    Map<String, List<String>> form,
  ) async {
    final ap = await _repos.aplicadores.exigirPorId(id, 'aplicador');
    final modelo = _opcional(form, 'modelo');
    final litros = _numeroOpcional(form, 'litros', 'capacidade em litros');
    final kg = _numeroOpcional(form, 'kg', 'capacidade em kg');
    if (litros != null && litros <= 0) {
      throw const FormatException(
        'Capacidade em litros deve ser maior que zero.',
      );
    }
    if (kg != null && kg <= 0) {
      throw const FormatException('Capacidade em kg deve ser maior que zero.');
    }
    return PreviaCorrecao(
      tipo: TipoRegistroCorrecao.aplicador,
      id: id,
      titulo: 'equipamento ${ap.descreverCapacidade()}',
      mudancas: [
        MudancaRegistro('modelo', ap.modelo ?? '(vazio)', modelo ?? '(vazio)'),
        MudancaRegistro(
          'capacidade (L)',
          ap.capacidadeMaximaL == null
              ? '(vazio)'
              : formatarCompacto(ap.capacidadeMaximaL!),
          litros == null ? '(vazio)' : formatarCompacto(litros),
        ),
        MudancaRegistro(
          'capacidade (kg)',
          ap.capacidadeMaximaKg == null
              ? '(vazio)'
              : formatarCompacto(ap.capacidadeMaximaKg!),
          kg == null ? '(vazio)' : formatarCompacto(kg),
        ),
      ],
      avisos: const [],
      exigeConfirmacaoExtra: false,
      aplicar: ({required bool confirmado}) async {
        await _servico.corrigirAplicador(
          id,
          modelo: modelo,
          capacidadeMaximaL: litros,
          capacidadeMaximaKg: kg,
        );
      },
    );
  }

  Future<PreviaCorrecao> _previaOperacao(
    int id,
    Map<String, List<String>> form,
  ) async {
    final op = await _repos.operacoes.exigirPorId(id, 'operação');
    final descricao = _obrigatorio(form, 'descricao', 'descrição');
    final temPerfil = _opcional(form, 'tem_perfil') == '1';
    final categoria = _opcional(form, 'categoria') ?? op.categoria;
    final usaInsumo = temPerfil
        ? (form['usa_insumo']?.contains('sim') ?? false)
        : op.usaInsumo;
    final equipTexto = _opcional(form, 'equipamento');
    final equipamento = equipTexto != null
        ? UsoEquipamento.deCodigo(equipTexto)
        : op.equipamento;
    final unidadeProducao = temPerfil
        ? _opcional(form, 'unidade_producao')
        : op.unidadeProducao;
    final conferida = Operacao(
      descricao: descricao,
      categoria: categoria,
      usaInsumo: usaInsumo,
      equipamento: equipamento,
      unidadeProducao: unidadeProducao,
    );
    final outra = await _repos.operacoes.buscarPorDescricao(
      conferida.descricao,
    );
    if (outra != null && !outra.mesmoRegistro(op)) {
      throw FormatException('Já existe o serviço "${outra.descricao}".');
    }
    return PreviaCorrecao(
      tipo: TipoRegistroCorrecao.operacao,
      id: id,
      titulo: 'serviço ${op.descricao}',
      mudancas: [
        MudancaRegistro('descrição', op.descricao, conferida.descricao),
        MudancaRegistro('categoria', op.categoria, conferida.categoria),
        MudancaRegistro(
          'usa produto',
          op.usaInsumo ? 'sim' : 'não',
          conferida.usaInsumo ? 'sim' : 'não',
        ),
        MudancaRegistro(
          'equipamento',
          op.equipamento.codigo,
          conferida.equipamento.codigo,
        ),
        MudancaRegistro(
          'medida da produção',
          op.unidadeProducao ?? '(nenhuma)',
          conferida.unidadeProducao ?? '(nenhuma)',
        ),
      ],
      avisos: const [],
      exigeConfirmacaoExtra: false,
      aplicar: ({required bool confirmado}) async {
        await _servico.corrigirOperacao(
          id,
          descricao: conferida.descricao,
          categoria: conferida.categoria,
          usaInsumo: conferida.usaInsumo,
          equipamento: conferida.equipamento,
          unidadeProducao: conferida.unidadeProducao,
          atualizarUnidade: true,
        );
      },
    );
  }

  Future<PreviaCorrecao> _previaAplicacao(
    int id,
    Map<String, List<String>> form,
  ) async {
    final app = await _repos.aplicacoes.exigirPorId(id, 'aplicação');
    final dataTexto = _obrigatorio(form, 'data', 'data da aplicação');
    final data = lerDataIso(dataTexto);
    final observacao = _opcional(form, 'observacao');
    final horas = _numeroOpcional(form, 'horas_chuva', 'horas até a chuva');
    if (horas != null && horas < 0) {
      throw const FormatException('Horas até a chuva não pode ser negativa.');
    }
    final motivoTexto = _opcional(form, 'motivo');
    var motivo = motivoTexto == null
        ? null
        : MotivoReaplicacao.deCodigo(motivoTexto);
    final limiteChuva = _parametros().limiteChuvaHoras;
    final avisos = <String>[];
    if (horas != null &&
        avaliarChuva(horas, limiteHoras: limiteChuva) ==
            DecisaoChuva.reaplicar &&
        motivo == null) {
      motivo = MotivoReaplicacao.chuva;
      avisos.add(
        'A chuva veio antes do limite de ${formatarCompacto(limiteChuva)} h: '
        'o motivo fica gravado como chuva.',
      );
    }

    // Sem o campo, a tela não perguntou: fica a que está.
    final calda = form.containsKey('calda_total')
        ? positivoOuNulo(
            _numeroOpcional(form, 'calda_total', 'total de calda'),
            'total de calda',
          )
        : app.caldaTotalL;

    final mudancas = <MudancaRegistro>[
      MudancaRegistro('data', formatarData(app.data), formatarData(data)),
      MudancaRegistro(
        'observação',
        app.observacao ?? '(vazio)',
        observacao ?? '(vazio)',
      ),
      MudancaRegistro(
        'chuva (horas)',
        app.horasAteChuva == null
            ? '(vazio)'
            : formatarCompacto(app.horasAteChuva!),
        horas == null ? '(vazio)' : formatarCompacto(horas),
      ),
      MudancaRegistro(
        'motivo de reaplicação',
        app.motivoReaplicacao?.texto ?? '(nenhum)',
        motivo?.texto ?? '(nenhum)',
      ),
      MudancaRegistro(
        'total de calda',
        _litros(app.caldaTotalL),
        _litros(calda),
      ),
    ];

    final doses = <int, double>{};
    var suspeita = false;
    for (final item in app.insumos) {
      final insumoId = item.insumo.id!;
      final bruto = _opcional(form, 'dose_$insumoId');
      if (bruto == null) {
        continue;
      }
      final digitada = _parseNumero(bruto, 'dose de ${item.insumo.nome}');
      if (digitada < 0) {
        throw FormatException(
          'A dose de ${item.insumo.nome} não pode ser negativa.',
        );
      }
      final unPadrao = item.unidade == UnidadeDose.litrosPorHectare
          ? 'L/ha'
          : 'kg/ha';
      final un = _opcional(form, 'unidade_$insumoId') ?? unPadrao;
      final convertida = normalizarDoseInformada(digitada, un, 1);
      final base = item.unidade.texto;
      final atual = item.doseRealizada;
      if (atual != null && (atual - convertida.valor).abs() <= 0.000001) {
        continue;
      }
      doses[insumoId] = convertida.valor;
      final depois = '${escreverDose(convertida.valor)} $base';
      mudancas.add(
        MudancaRegistro(
          'dose realizada de ${item.insumo.nome}',
          atual == null
              ? 'ainda não informada'
              : '${escreverDose(atual)} $base',
          '$depois (${formatarCompacto(digitada, 6)} $un)',
        ),
      );
      final pequena = porQueADoseEPequena(convertida.valor, item.unidade);
      if (pequena != null) {
        suspeita = true;
        avisos.add('Dose aplicada de ${item.insumo.nome}: $pequena.');
      }
      if (convertida.valor > item.dosePrevista * 10) {
        suspeita = true;
        avisos.add(
          'A dose realizada de ${item.insumo.nome} ($depois) é mais de 10 vezes '
          'a prevista (${escreverDose(item.dosePrevista)} $base). '
          'Confira a unidade.',
        );
      }
    }
    if (calda != app.caldaTotalL) {
      try {
        conferirCalda(app, calda, doses: doses);
      } on ValorForaDoComumException catch (e) {
        suspeita = true;
        avisos.add('${primeiraMaiuscula(e.campo)}: ${e.motivo}.');
      }
    }

    return PreviaCorrecao(
      tipo: TipoRegistroCorrecao.aplicacao,
      id: id,
      titulo: 'aplicação ${descreverAplicacao(app)}',
      mudancas: mudancas,
      avisos: avisos,
      exigeConfirmacaoExtra: suspeita,
      aplicar: ({required bool confirmado}) async {
        await _servico.corrigirAplicacao(
          id,
          data: data,
          observacao: observacao,
          horasAteChuva: horas,
          motivoReaplicacao: motivo,
          caldaTotalL: calda,
          dosesRealizadas: doses,
          confirmado: confirmado,
        );
      },
    );
  }

  Future<String> _descrever(TipoRegistroCorrecao tipo, int id) async {
    return switch (tipo) {
      TipoRegistroCorrecao.area =>
        'área ${(await _repos.areas.exigirPorId(id, 'área')).nome}',
      TipoRegistroCorrecao.talhao =>
        'talhão ${descreverTalhao(await _repos.talhoes.exigirPorId(id, 'talhão'))}',
      TipoRegistroCorrecao.insumo =>
        'produto ${descreverInsumo(await _repos.insumos.exigirPorId(id, 'insumo'))}',
      TipoRegistroCorrecao.aplicador =>
        'equipamento ${(await _repos.aplicadores.exigirPorId(id, 'aplicador')).descreverCapacidade()}',
      TipoRegistroCorrecao.operacao =>
        'serviço ${(await _repos.operacoes.exigirPorId(id, 'operação')).descricao}',
      TipoRegistroCorrecao.aplicacao =>
        'aplicação ${descreverAplicacao(await _repos.aplicacoes.exigirPorId(id, 'aplicação'))}',
    };
  }

  Future<void> _chamarExcluir(
    TipoRegistroCorrecao tipo,
    int id, {
    required bool apenasConferir,
  }) async {
    switch (tipo) {
      case TipoRegistroCorrecao.area:
        await _servico.excluirArea(id, apenasConferir: apenasConferir);
      case TipoRegistroCorrecao.talhao:
        await _servico.excluirTalhao(id, apenasConferir: apenasConferir);
      case TipoRegistroCorrecao.insumo:
        await _servico.excluirInsumo(id, apenasConferir: apenasConferir);
      case TipoRegistroCorrecao.aplicador:
        await _servico.excluirAplicador(id, apenasConferir: apenasConferir);
      case TipoRegistroCorrecao.operacao:
        await _servico.excluirOperacao(id, apenasConferir: apenasConferir);
      case TipoRegistroCorrecao.aplicacao:
        await _servico.excluirAplicacao(id, apenasConferir: apenasConferir);
    }
  }

  void _limparPrevias() {
    final agora = _agora();
    _previas.removeWhere((_, v) => agora.difference(v.criadaEm) > _validade);
  }

  static String _obrigatorio(
    Map<String, List<String>> form,
    String chave,
    String rotulo,
  ) {
    final v = form[chave]?.firstOrNull?.trim() ?? '';
    if (v.isEmpty) {
      throw FormatException('Preencha o campo "$rotulo".');
    }
    return v;
  }

  static String? _opcional(Map<String, List<String>> form, String chave) {
    final v = form[chave]?.firstOrNull?.trim();
    return v == null || v.isEmpty ? null : v;
  }

  static int _inteiro(
    Map<String, List<String>> form,
    String chave,
    String rotulo,
  ) {
    final v = int.tryParse(_obrigatorio(form, chave, rotulo));
    if (v == null || v <= 0) {
      throw FormatException('Escolha um $rotulo válido.');
    }
    return v;
  }

  static double _numero(
    Map<String, List<String>> form,
    String chave,
    String rotulo,
  ) => _parseNumero(_obrigatorio(form, chave, rotulo), rotulo);

  static String _litros(double? valor) =>
      valor == null ? '(vazio)' : '${formatarNumeroBr(valor)} L';

  static double? _numeroOpcional(
    Map<String, List<String>> form,
    String chave,
    String rotulo,
  ) {
    final bruto = _opcional(form, chave);
    return bruto == null ? null : _parseNumero(bruto, rotulo);
  }

  static int? _inteiroOpcionalBr(
    Map<String, List<String>> form,
    String chave,
    String rotulo,
  ) {
    final bruto = _opcional(form, chave);
    if (bruto == null) return null;
    final numero = lerNumero(bruto);
    if (numero == null ||
        !numero.isFinite ||
        numero <= 0 ||
        numero != numero.truncateToDouble()) {
      throw FormatException(
        'Use um número inteiro maior que zero para $rotulo (ex.: 8.400).',
      );
    }
    return numero.toInt();
  }

  static double _parseNumero(String bruto, String rotulo) {
    final v = lerNumero(bruto);
    if (v == null) {
      throw FormatException('Número inválido para $rotulo (use 2,8 ou 2.8).');
    }
    return v;
  }
}
