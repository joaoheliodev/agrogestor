import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/temporarios.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/logica/retrato.dart';
import 'package:caderno_fazenda/models/validacoes.dart' show textoObrigatorio;
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show lerDataIsoOpcional, rotuloVinculo;
import 'package:caderno_fazenda/repositories/repositorios.dart';

/// Quem mandou: o administrador logado (null no computador, sem login) e de
/// onde veio o pedido.
typedef QuemMandou = ({UsuarioCampo? admin, String origem});

/// O que dizer depois de gravar, e em qual parte da tela Equipe parar.
typedef DepoisDaPessoa = ({String ok, String ver});

/// O que a tela mostra do cadastro de [p] para mudar.
String retratoDoCadastro(PessoaEquipe p) =>
    retrato([p.nome, p.vinculo.codigo, p.dataEntrada, p.chavePix]);

/// O que a tela **Equipe** grava sobre quem trabalha nos serviços: cadastro,
/// chave Pix, chegada e saída.
///
/// A chave Pix nunca vai para o histórico nem para a mensagem da tela.
class AcoesPessoas {
  final Repositorios _repos;
  final CampoRepository _campo;
  final Autenticacao _auth;
  final DateTime Function() _agora;

  const AcoesPessoas(
    this._repos,
    this._campo,
    this._auth, {
    required this._agora,
  });

  PessoaEquipeRepository get _pessoas => _repos.pessoas;

  Temporarios get _temporarios => Temporarios(_pessoas);

  DateTime get _hoje {
    final agora = _agora();
    return DateTime(agora.year, agora.month, agora.day);
  }

  /// A parte da tela em que a pessoa aparece com a chave Pix e as datas.
  static String _parteDe(PessoaEquipe p) =>
      p.vinculo == VinculoPessoa.temporario ? 'temporarios' : 'pessoas';

  Future<DepoisDaPessoa> cadastrar(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final nome = _nome(form);
    await _nomeLivre(nome);
    final pessoa = PessoaEquipe(nome: nome, vinculo: _vinculo(form))
      ..chavePix = _opcional(form, 'chave_pix');
    if (pessoa.vinculo == VinculoPessoa.temporario) {
      pessoa.chegar(_hoje);
    }
    await _pessoas.salvar(pessoa);
    _registrar(pessoa, 'Pessoa ${_descrever(pessoa)}', quem, 'CADASTRO');
    return (ok: '"${pessoa.nome}" entrou na equipe.', ver: 'pessoas');
  }

  Future<DepoisDaPessoa> mudar(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final pessoa = await _pessoa(form);
    // A chave Pix também muda no acerto: salvar por cima voltaria a antiga.
    final visto = _opcional(form, 'visto');
    if (visto != null && visto != retratoDoCadastro(pessoa)) {
      throw const FormatException(
        'Este cadastro mudou depois que você abriu a tela e nada foi salvo. '
        'Confira e mude de novo.',
      );
    }
    final nome = _nome(form);
    await _nomeLivre(nome, exceto: pessoa.id);
    final vinculo = _vinculo(form);
    final chegou = _opcional(form, 'data_entrada') == null
        ? null
        : _diaDe(form, 'data_entrada', 'o dia da chegada');
    final antes = _descrever(pessoa);
    final chaveDeAntes = pessoa.chavePix;
    pessoa
      ..chavePix = _opcional(form, 'chave_pix')
      ..nome = nome
      ..vinculo = vinculo
      ..dataEntrada = chegou ?? pessoa.dataEntrada;
    await _pessoas.salvar(pessoa);
    final depois = _descrever(pessoa);
    _registrar(
      pessoa,
      [
        if (antes != depois) '$antes agora é $depois' else 'Mudado: $depois',
        if (chaveDeAntes != pessoa.chavePix) 'chave Pix trocada',
      ].join(', '),
      quem,
    );
    return (ok: 'Cadastro de ${pessoa.nome} salvo.', ver: _parteDe(pessoa));
  }

  /// Tira da lista de quem trabalha, ou devolve para ela.
  Future<DepoisDaPessoa> alternar(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final pessoa = await _pessoa(form);
    if (pessoa.vinculo == VinculoPessoa.temporario) {
      final depois = pessoa.ativo
          ? await _darSaida({pessoa.id!}, _hoje, quem)
          : await voltou(form, quem);
      return (ok: depois.ok, ver: 'pessoas');
    }
    pessoa.ativo = !pessoa.ativo;
    await _pessoas.salvar(pessoa);
    _registrar(
      pessoa,
      '${pessoa.ativo ? 'Reativada' : 'Desativada'}: ${pessoa.nome}',
      quem,
    );
    return (
      ok: pessoa.ativo
          ? '"${pessoa.nome}" voltou para a lista de quem trabalha.'
          : '"${pessoa.nome}" saiu da lista de quem trabalha. O que já '
                'fez continua guardado.',
      ver: 'pessoas',
    );
  }

  // ----------------------------------------------------------- temporários

  Future<DepoisDaPessoa> chegaram(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final dia = _diaDe(form, 'data', 'o dia da chegada');
    final nomes = Temporarios.lerNomes(form['nomes']?.firstOrNull ?? '');
    final r = await _temporarios.chegaram(nomes, dia);
    for (final p in r.novos) {
      _registrar(p, 'Pessoa ${_descrever(p)}', quem, 'CADASTRO');
    }
    for (final p in r.voltaram) {
      _registrar(p, 'Voltou: ${_descrever(p)}', quem);
    }
    return (
      ok: [
        if (r.novos.isNotEmpty)
          '${r.novos.length} '
              '${plural(r.novos.length, 'pessoa cadastrada', 'pessoas cadastradas')}.',
        if (r.voltaram.isNotEmpty)
          '${_nomes(r.voltaram)} já '
              '${plural(r.voltaram.length, 'tinha cadastro e voltou', 'tinham cadastro e voltaram')}.',
        if (r.jaEstavam.isNotEmpty)
          '${_nomes(r.jaEstavam)} já '
              '${plural(r.jaEstavam.length, 'estava', 'estavam')} na equipe.',
      ].join(' '),
      ver: 'temporarios',
    );
  }

  /// Dá a saída de quem foi marcado. Quem entra no celular perde o acesso.
  Future<DepoisDaPessoa> sairam(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final dia = _diaDe(form, 'data', 'o dia da saída');
    if (dia.isAfter(_hoje)) {
      throw DadoInvalidoException('dia da saída', 'ainda não chegou');
    }
    return _darSaida(
      {
        for (final id in form['pessoa_ids'] ?? const <String>[])
          ?int.tryParse(id),
      },
      dia,
      quem,
    );
  }

  Future<DepoisDaPessoa> _darSaida(
    Set<int> ids,
    DateTime dia,
    QuemMandou quem,
  ) async {
    final sairam = await _temporarios.sairam(ids, dia);
    final semCelular = <PessoaEquipe>[];
    for (final p in sairam) {
      _registrar(p, 'Saiu em ${formatarData(dia)}: ${p.nome}', quem);
      if (await _tirarDoCelular(p, quem)) {
        semCelular.add(p);
      }
    }
    final emAberto = await _repos.colheita.porPessoa(
      const FiltroColheita(soEmAberto: true),
    );
    final aReceber = [
      for (final p in sairam)
        if (emAberto.containsKey(p.id)) p,
    ];
    return (
      ok: [
        '${sairam.length == 1 ? '${sairam.single.nome} saiu' : '${sairam.length} pessoas saíram'} '
            'da equipe em ${formatarData(dia)}.',
        if (semCelular.isNotEmpty)
          '${_nomes(semCelular)} não '
              '${plural(semCelular.length, 'entra', 'entram')} mais no celular.',
        if (aReceber.isNotEmpty)
          'Ainda falta acertar a colheita de ${_nomes(aReceber)}.',
      ].join(' '),
      ver: 'temporarios',
    );
  }

  /// `true` quando a pessoa usava o celular e deixou de usar.
  Future<bool> _tirarDoCelular(PessoaEquipe pessoa, QuemMandou quem) async {
    final id = pessoa.usuarioCampoId;
    final usuario = id == null ? null : await _campo.buscarUsuario(id);
    if (usuario == null || !usuario.ativo || usuario.administrador) {
      return false;
    }
    await _auth.alterarAtivo(
      usuario,
      false,
      por: _por(quem),
      porId: quem.admin?.id,
      origem: quem.origem,
    );
    return true;
  }

  Future<DepoisDaPessoa> voltou(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final pessoa = await _temporarios.voltou((await _pessoa(form)).id!, _hoje);
    _registrar(pessoa, 'Voltou: ${_descrever(pessoa)}', quem);
    final id = pessoa.usuarioCampoId;
    final usuario = id == null ? null : await _campo.buscarUsuario(id);
    return (
      ok:
          '${pessoa.nome} voltou para a equipe.'
          '${usuario == null || usuario.ativo ? '' : ' Para entrar no celular de novo, reative em Usam o celular.'}',
      ver: 'temporarios',
    );
  }

  // ----------------------------------------------------------------- apoio

  static String _nomes(List<PessoaEquipe> pessoas) =>
      nomesJuntos([for (final p in pessoas) p.nome]);

  static String _descrever(PessoaEquipe p) =>
      '${p.nome} (${rotuloVinculo(p.vinculo).toLowerCase()})';

  static String _por(QuemMandou quem) =>
      quem.admin?.nome ?? 'painel do escritório';

  void _registrar(
    PessoaEquipe pessoa,
    String resumo,
    QuemMandou quem, [
    String acao = 'ALTERACAO',
  ]) => _repos.auditoria.registrar(
    tabela: 'pessoa_equipe',
    chaveRegistro: '${pessoa.id}',
    acao: acao,
    resumo: resumo,
    origem: _por(quem),
  );

  Future<void> _nomeLivre(String nome, {int? exceto}) async {
    final existente = await _pessoas.buscarPorNome(nome);
    if (existente != null && existente.id != exceto) {
      throw FormatException('Já existe "${existente.nome}" na equipe.');
    }
  }

  Future<PessoaEquipe> _pessoa(Map<String, List<String>> form) async {
    final id = int.tryParse(_opcional(form, 'pessoa_id') ?? '');
    final pessoa = id == null ? null : await _pessoas.buscarPorId(id);
    if (pessoa == null) {
      throw const FormatException('Escolha uma pessoa da lista.');
    }
    return pessoa;
  }

  /// O nome como vai ser guardado, com um espaço só entre as palavras: é com
  /// ele que se procura se a pessoa já existe.
  static String _nome(Map<String, List<String>> form) => textoObrigatorio(
    _opcional(form, 'nome') ??
        (throw const FormatException('Preencha o nome.')),
    'nome',
  );

  static VinculoPessoa _vinculo(Map<String, List<String>> form) =>
      VinculoPessoa.deCodigo(_opcional(form, 'vinculo') ?? 'fixo');

  /// Um dia perto de hoje: longe demais é ano digitado errado.
  DateTime _diaDe(Map<String, List<String>> form, String campo, String oQue) {
    final dia = lerDataIsoOpcional(_opcional(form, campo));
    if (dia == null) {
      throw FormatException('Preencha $oQue.');
    }
    final longe = dia.difference(_hoje).inDays;
    if (longe > 60 || longe < -3660) {
      throw FormatException('Confira o ano: ${formatarData(dia)}.');
    }
    return dia;
  }

  static String? _opcional(Map<String, List<String>> form, String campo) {
    final valor = form[campo]?.firstOrNull?.trim();
    return valor == null || valor.isEmpty ? null : valor;
  }
}
