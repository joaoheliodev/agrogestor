import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/exceptions/registro_nao_encontrado_exception.dart';

/// Quantos lançamentos existem em cada situação.
typedef ContagemLancamentos = ({int pendentes, int aprovados, int recusados});

/// Onde ficam os usuários e os lançamentos do registro pelo celular.
///
/// Há duas versões: [CampoRepositoryMemoria] (testes e uso sem banco) e
/// `CampoRepositoryMysql` (tabelas de `banco/lancamentos_campo.sql`).
abstract interface class CampoRepository {
  /// De onde vêm os dados, para mostrar ao usuário.
  String get origem;

  /// Grava o usuário (insere sem id, atualiza com id) e o devolve com id.
  Future<UsuarioCampo> salvarUsuario(UsuarioCampo usuario);

  /// Usuário de [id], ou null.
  Future<UsuarioCampo?> buscarUsuario(int id);

  /// Todos os usuários, em ordem de nome.
  Future<List<UsuarioCampo>> listarUsuarios();

  /// Grava um lançamento novo e o devolve com id.
  ///
  /// Se já existir um lançamento com o mesmo `codigo` (envio repetido pelo
  /// celular), não grava de novo: devolve o que já estava gravado.
  Future<LancamentoCampo> inserirLancamento(LancamentoCampo lancamento);

  /// Lançamento de [id], ou null.
  Future<LancamentoCampo?> buscarLancamento(int id);

  /// Lançamentos, do mais novo para o mais antigo (ou ao contrário, com
  /// [maisAntigosPrimeiro]), filtrados por [situacao] e por [usuarioId] quando
  /// informados. Devolve até [limite], depois de pular os [pular] primeiros.
  Future<List<LancamentoCampo>> listarLancamentos({
    SituacaoLancamento? situacao,
    int? usuarioId,
    int limite = 200,
    int pular = 0,
    bool maisAntigosPrimeiro = false,
  });

  /// Conta todos os lançamentos, sem o limite de [listarLancamentos]: é o que
  /// diz quantos ainda esperam aprovação.
  Future<ContagemLancamentos> contarPorSituacao();

  /// Marca o lançamento [id] como [nova] só se ele ainda estiver pendente,
  /// numa operação só (no MySQL, `UPDATE ... WHERE situacao = 'pendente'`).
  ///
  /// Devolve `false` se outro pedido já decidiu antes (duplo clique, duas
  /// abas abertas). É o que impede uma aprovação de virar duas aplicações.
  Future<bool> reservarDecisao(
    int id,
    SituacaoLancamento nova, {
    required int decididoPor,
    required DateTime decididoEm,
    String? motivoRecusa,
  });

  /// Devolve o lançamento [id] para pendente, quando o registro da
  /// aplicação falhou depois da reserva.
  Future<void> voltarParaPendente(int id);

  /// Grava a decisão do administrador (situação, motivo, quem, quando e a
  /// aplicação criada). Lança [RegistroNaoEncontradoException].
  Future<void> salvarDecisao(LancamentoCampo lancamento);
}

/// Versão em memória: some quando o programa termina.
class CampoRepositoryMemoria implements CampoRepository {
  final _usuarios = <int, UsuarioCampo>{};
  final _lancamentos = <int, LancamentoCampo>{};
  final _validadoresFotos = <void Function(LancamentoCampo)>[];
  final _aoInserirFotos = <void Function(LancamentoCampo)>[];
  final _aoRemoverFotos = <void Function(int)>[];
  var _proximoUsuario = 1;
  var _proximoLancamento = 1;

  /// Liga um repositório de fotos em memória para registrar códigos na
  /// gravação e apagar fotos junto com o lançamento.
  void acoplarFotos({
    required void Function(LancamentoCampo lancamento) validarInsercao,
    required void Function(LancamentoCampo lancamento) aoInserir,
    required void Function(int lancamentoId) aoRemover,
  }) {
    _validadoresFotos.add(validarInsercao);
    _aoInserirFotos.add(aoInserir);
    _aoRemoverFotos.add(aoRemover);
    for (final l in _lancamentos.values) {
      aoInserir(l);
    }
  }

  /// Remove um lançamento em memória e dispara a limpeza em cascata das fotos.
  Future<void> removerLancamento(int id) async {
    if (_lancamentos.remove(id) != null) {
      for (final f in _aoRemoverFotos) {
        f(id);
      }
    }
  }

  @override
  String get origem => 'memória (some ao fechar)';

  @override
  Future<UsuarioCampo> salvarUsuario(UsuarioCampo usuario) async {
    if (usuario.id == null) {
      usuario.definirId(_proximoUsuario++);
    }
    _usuarios[usuario.id!] = usuario;
    return usuario;
  }

  @override
  Future<UsuarioCampo?> buscarUsuario(int id) async => _usuarios[id];

  @override
  Future<List<UsuarioCampo>> listarUsuarios() async {
    return _usuarios.values.toList()
      ..sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
  }

  @override
  Future<LancamentoCampo> inserirLancamento(LancamentoCampo lancamento) async {
    for (final existente in _lancamentos.values) {
      if (existente.codigo == lancamento.codigo) {
        return existente;
      }
    }
    for (final validar in _validadoresFotos) {
      validar(lancamento);
    }
    lancamento.definirId(_proximoLancamento++);
    _lancamentos[lancamento.id!] = lancamento;
    for (final registrar in _aoInserirFotos) {
      registrar(lancamento);
    }
    return lancamento;
  }

  @override
  Future<LancamentoCampo?> buscarLancamento(int id) async => _lancamentos[id];

  @override
  Future<List<LancamentoCampo>> listarLancamentos({
    SituacaoLancamento? situacao,
    int? usuarioId,
    int limite = 200,
    int pular = 0,
    bool maisAntigosPrimeiro = false,
  }) async {
    final lista = [
      for (final l in _lancamentos.values)
        if ((situacao == null || l.situacao == situacao) &&
            (usuarioId == null || l.usuarioId == usuarioId))
          l,
    ];
    lista.sort(
      maisAntigosPrimeiro
          ? (a, b) => a.id!.compareTo(b.id!)
          : (a, b) => b.id!.compareTo(a.id!),
    );
    return lista.skip(pular).take(limite).toList();
  }

  @override
  Future<ContagemLancamentos> contarPorSituacao() async {
    int contar(SituacaoLancamento situacao) =>
        _lancamentos.values.where((l) => l.situacao == situacao).length;
    return (
      pendentes: contar(SituacaoLancamento.pendente),
      aprovados: contar(SituacaoLancamento.aprovado),
      recusados: contar(SituacaoLancamento.recusado),
    );
  }

  @override
  Future<bool> reservarDecisao(
    int id,
    SituacaoLancamento nova, {
    required int decididoPor,
    required DateTime decididoEm,
    String? motivoRecusa,
  }) async {
    // Sem await antes da troca: confere e troca no mesmo passo.
    final l = _lancamentos[id];
    if (l == null || !l.pendente) {
      return false;
    }
    l
      ..situacao = nova
      ..decididoPor = decididoPor
      ..decididoEm = decididoEm
      ..motivoRecusa = motivoRecusa;
    return true;
  }

  @override
  Future<void> voltarParaPendente(int id) async {
    final l = _lancamentos[id];
    if (l == null) {
      return;
    }
    l
      ..situacao = SituacaoLancamento.pendente
      ..decididoPor = null
      ..decididoEm = null
      ..motivoRecusa = null
      ..aplicacaoId = null;
  }

  @override
  Future<void> salvarDecisao(LancamentoCampo lancamento) async {
    final id = lancamento.id;
    if (id == null || !_lancamentos.containsKey(id)) {
      throw RegistroNaoEncontradoException('lançamento', id ?? 0);
    }
    _lancamentos[id] = lancamento;
  }
}
