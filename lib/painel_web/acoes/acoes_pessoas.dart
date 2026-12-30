import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/equipe/acesso_ao_celular.dart';
import 'package:caderno_fazenda/equipe/nome_da_pessoa.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/temporarios.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logica/limites_de_bom_senso.dart';
import 'package:caderno_fazenda/logica/retrato.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart' show mesmoNome;
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show rotuloVinculo;
import 'package:caderno_fazenda/painel_web/acoes/campos_do_formulario.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';

/// Quem mandou: o administrador logado (null no computador, sem login) e de
/// onde veio o pedido.
typedef QuemMandou = ({UsuarioCampo? admin, String origem});

/// O que dizer depois de gravar, e em qual lugar da tela Equipe parar.
typedef DepoisDaPessoa = ({String? ok, Map<String, String> lugar});

/// O que a tela mostra do cadastro de [p] para mudar.
String retratoDoCadastro(PessoaEquipe p, {required bool usaCelular}) =>
    retrato([
      p.nome,
      p.semSobrenome,
      p.vinculo.codigo,
      p.dataEntrada,
      p.valorDiaria,
      p.soClt,
      usaCelular,
      p.doCampo,
      p.chavePix,
      p.observacao,
    ]);

/// Quantas pessoas ganham um PIN de cada vez. O servidor leva quase um segundo
/// para embaralhar cada um.
const int maximoDePins = 30;

/// O que a tela **Equipe** grava sobre quem trabalha: o cadastro, o acesso ao
/// celular, a chegada e a saída.
///
/// Chave Pix, preço da diária e observação são dados da pessoa: nunca vão para
/// o histórico nem para a mensagem da tela.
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

  /// Cadastra uma pessoa. [rapido] é o botão de Aprovações, que só manda o
  /// nome e o vínculo.
  Future<DepoisDaPessoa> cadastrar(
    Map<String, List<String>> form,
    QuemMandou quem, {
    bool rapido = false,
  }) async {
    final pessoa = _comoNaTela(form);
    if (rapido) {
      pessoa.semSobrenome = pareceSemSobrenome(pessoa.nome);
    }
    final equipe = await _pessoas.listar();
    _conferirNome(pessoa, equipe);
    _conferirDiaria(pessoa, null, confirmado: form.confirmado);
    if (form.marcado('celular')) {
      await _darAcesso([(pessoa, form.texto('pin'))], equipe, quem);
    } else {
      await _pessoas.salvar(pessoa);
    }
    _registrar(pessoa, 'Pessoa ${_descrever(pessoa)}', quem, 'CADASTRO');
    return (
      ok:
          '"${pessoa.nome}" entrou na equipe'
          '${pessoa.usuarioCampoId == null ? '' : ' e já pode entrar no celular com o PIN'}.'
          '${_avisoDeParecidos([pessoa], equipe)}',
      lugar: const {'ver': 'pessoas'},
    );
  }

  Future<DepoisDaPessoa> mudar(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final antes = await _pessoa(form);
    final equipe = await _pessoas.listar();
    final usava = AcessoAoCelular(
      await _campo.listarUsuarios(),
      equipe,
    ).usa(antes);
    // A chave Pix também muda no acerto: salvar por cima voltaria a antiga.
    final visto = form.texto('visto');
    if (visto != null && visto != retratoDoCadastro(antes, usaCelular: usava)) {
      throw const FormatException(
        'Este cadastro mudou depois que você abriu a tela e nada foi salvo. '
        'Confira e mude de novo.',
      );
    }
    final pessoa = _comoNaTela(form, antes);
    _conferirNome(pessoa, equipe, antes: antes);
    _conferirDiaria(pessoa, antes, confirmado: form.confirmado);
    final mudancas = _oQueMudou(antes, pessoa);
    final nomeNovo = antes.nome != pessoa.nome;
    final trocarColheita =
        antes.soClt != pessoa.soClt && form.texto('colheita_antiga') == 'muda';

    final vaiUsar = form.marcado('celular');
    if (vaiUsar && !usava) {
      await _darAcesso([(pessoa, form.texto('pin'))], equipe, quem);
    }
    await _repos.juntos('salvar o cadastro', () async {
      await _pessoas.salvar(pessoa);
      if (trocarColheita) {
        await _repos.colheita.trocarSoClt(pessoa.id!, soClt: pessoa.soClt);
      }
    });
    final perdeu = usava && !vaiUsar && await _tirarDoCelular(pessoa, quem);
    _registrar(pessoa, mudancas, quem);
    return (
      ok: [
        'Cadastro de ${pessoa.nome} salvo.',
        if (vaiUsar && !usava) 'Já pode entrar no celular com o PIN.',
        if (perdeu) 'Não entra mais no celular.',
        if (nomeNovo) _avisoDeParecidos([pessoa], equipe).trim(),
      ].where((frase) => frase.isNotEmpty).join(' '),
      lugar: {
        'ver': pessoa.vinculo == VinculoPessoa.temporario
            ? 'temporarios'
            : 'pessoas',
      },
    );
  }

  /// Tira da lista de quem trabalha, ou devolve para ela.
  Future<DepoisDaPessoa> alternar(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    const lugar = {'ver': 'pessoas'};
    final pessoa = await _pessoa(form);
    if (pessoa.vinculo == VinculoPessoa.temporario) {
      final depois = pessoa.ativo
          ? await _darSaida({pessoa.id!}, _hoje, quem)
          : await voltou(form, quem);
      return (ok: depois.ok, lugar: lugar);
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
      lugar: lugar,
    );
  }

  /// "Novo trabalhador", em Usam o celular. Quem já está na equipe com esse
  /// nome passa a entrar com o PIN; quem não está entra nela também.
  Future<DepoisDaPessoa> novoTrabalhador(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final nome =
        form.texto('nome') ?? (throw const FormatException('Preencha o nome.'));
    final semSobrenome = form.marcado('sem_sobrenome');
    conferirNomeCurto(nome, semSobrenome: semSobrenome);
    final igual = (await _campo.listarUsuarios())
        .where((u) => !u.administrador && mesmoNome(u.nome, nome))
        .firstOrNull;
    if (igual != null) {
      throw FormatException(
        'Já existe "${igual.nome}" no celular. Se é a mesma pessoa, toque em '
        '${igual.ativo ? 'Trocar PIN' : 'Reativar'} na lista; se é outra, '
        'escreva o sobrenome ou o apelido.',
      );
    }
    final equipe = await _pessoas.listar();
    final conhecida = equipe.where((p) => mesmoNome(p.nome, nome)).firstOrNull;
    final pessoa =
        conhecida ?? PessoaEquipe(nome: nome, semSobrenome: semSobrenome);
    if (conhecida == null) {
      _conferirNome(pessoa, equipe);
    }
    final pin = form.texto('pin');
    _conferirPin(nome, pin);
    pessoa
      ..ativo = true
      ..dataSaida = null;
    await _darAcesso([(pessoa, pin)], equipe, quem);
    if (conhecida == null) {
      _registrar(pessoa, 'Pessoa ${_descrever(pessoa)}', quem, 'CADASTRO');
    }
    return (
      ok: conhecida == null
          ? '"${pessoa.nome}" já pode entrar no celular com o PIN.'
                '${_avisoDeParecidos([pessoa], equipe)}'
          : '"${pessoa.nome}" já estava na equipe e agora entra no celular '
                'com o PIN.',
      lugar: const {'ver': 'celular'},
    );
  }

  // -------------------------------------------------------- várias de uma vez

  /// Faz o mesmo com todas as pessoas marcadas em Equipe toda.
  Future<DepoisDaPessoa> comAsMarcadas(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final ids = {
      for (final id in form['pessoa_ids'] ?? const <String>[])
        ?int.tryParse(id),
    };
    final marcadas = [
      for (final p in await _pessoas.listar(soAtivas: true))
        if (ids.contains(p.id)) p,
    ];
    if (marcadas.isEmpty) {
      throw const FormatException('Marque pelo menos uma pessoa da lista.');
    }
    switch (form.texto('fazer')) {
      case 'celular' when marcadas.length > maximoDePins:
        throw const FormatException(
          'Marque até $maximoDePins pessoas de cada vez para dar o PIN.',
        );
      case 'celular':
        return (
          ok: null,
          lugar: {'ver': 'pessoas', 'dar': marcadas.map((p) => p.id).join(',')},
        );
      case 'campo':
        return _mudarDoCampo(marcadas, true, quem);
      case 'fora':
        return _mudarDoCampo(marcadas, false, quem);
      default:
        throw const FormatException(
          'Escolha o que fazer com quem está marcado.',
        );
    }
  }

  Future<DepoisDaPessoa> _mudarDoCampo(
    List<PessoaEquipe> marcadas,
    bool doCampo,
    QuemMandou quem,
  ) async {
    final mudam = marcadas.where((p) => p.doCampo != doCampo).toList();
    await _repos.juntos('mudar quem é do campo', () async {
      for (final p in mudam) {
        p.doCampo = doCampo;
        await _pessoas.salvar(p);
      }
    });
    for (final p in mudam) {
      _registrar(
        p,
        '${p.nome} ${doCampo ? 'voltou para a' : 'saiu da'} lista do celular',
        quem,
      );
    }
    final aparece = plural(marcadas.length, 'aparece', 'aparecem');
    return (
      ok:
          '${_nomes(marcadas)} ${doCampo ? aparece : 'não $aparece mais'} '
          'na lista do celular.',
      lugar: const {'ver': 'pessoas'},
    );
  }

  /// Quem está no formulário dos PINs, para a tela voltar com as mesmas
  /// pessoas.
  static String quemVaiGanharPin(Map<String, List<String>> form) => [
    for (final campo in form.keys)
      if (campo.startsWith('pin_')) campo.substring(4),
  ].join(',');

  /// Dá um PIN a cada pessoa do formulário (`pin_<id>`): ou todas ganham, ou
  /// nenhuma.
  Future<DepoisDaPessoa> darAcesso(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final equipe = await _pessoas.listar();
    final pedidos = [
      for (final p in equipe)
        if (form.containsKey('pin_${p.id}')) (p, form.texto('pin_${p.id}')),
    ];
    if (pedidos.isEmpty) {
      throw const FormatException('Marque pelo menos uma pessoa da lista.');
    }
    if (pedidos.length > maximoDePins) {
      throw const FormatException('Dê até $maximoDePins PINs de cada vez.');
    }
    await _darAcesso(pedidos, equipe, quem);
    final pessoas = [for (final (p, _) in pedidos) p];
    return (
      ok:
          '${_nomes(pessoas)} já ${plural(pessoas.length, 'pode', 'podem')} '
          'entrar no celular. ${plural(pessoas.length, 'Passe o PIN só para essa pessoa', 'Passe para cada pessoa só o PIN dela')}.',
      lugar: const {'ver': 'pessoas'},
    );
  }

  /// Confere todos os [pedidos] e só então grava, um de cada vez, com a pessoa
  /// junto. O login vem primeiro: se algo falhar no meio, repetir aproveita o
  /// login que já existe.
  Future<void> _darAcesso(
    List<(PessoaEquipe, String?)> pedidos,
    List<PessoaEquipe> equipe,
    QuemMandou quem,
  ) async {
    final acesso = AcessoAoCelular(await _campo.listarUsuarios(), equipe);
    for (final (pessoa, pin) in pedidos) {
      if (acesso.impedimento(pessoa) case final motivo?) {
        throw FormatException(motivo);
      }
      _conferirPin(pessoa.nome, pin);
    }
    final por = _por(quem);
    final porId = quem.admin?.id;
    for (final (pessoa, pin) in pedidos) {
      var login = acesso.loginPara(pessoa);
      if (login == null) {
        login = await _auth.criarUsuario(
          nome: pessoa.nome,
          papel: PapelUsuario.trabalhador,
          segredo: pin!,
          por: por,
          porId: porId,
          origem: quem.origem,
        );
      } else {
        await _auth.trocarSegredo(
          login,
          pin!,
          por: por,
          porId: porId,
          origem: quem.origem,
        );
        if (!login.ativo) {
          await _auth.alterarAtivo(
            login,
            true,
            por: por,
            porId: porId,
            origem: quem.origem,
          );
        }
      }
      pessoa.usuarioCampoId = login.id;
      await _pessoas.salvar(pessoa);
      _registrar(pessoa, 'Passou a usar o celular: ${pessoa.nome}', quem);
    }
  }

  static final _pin = RegExp(r'^[0-9]{6}$');

  static void _conferirPin(String nome, String? pin) {
    if (pin == null || !_pin.hasMatch(pin)) {
      throw DadoInvalidoException('PIN de $nome', 'use 6 números');
    }
  }

  // ----------------------------------------------------------- temporários

  Future<DepoisDaPessoa> chegaram(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final dia = _diaDe(form, 'data', 'o dia da chegada');
    final nomes = Temporarios.lerNomes(form['nomes']?.firstOrNull ?? '');
    final equipe = await _pessoas.listar();
    final r = await _temporarios.chegaram(nomes, dia);
    for (final p in r.novos) {
      _registrar(p, 'Pessoa ${_descrever(p)}', quem, 'CADASTRO');
    }
    for (final p in r.voltaram) {
      _registrar(p, 'Voltou: ${_descrever(p)}', quem);
    }
    return (
      ok:
          '${[if (r.novos.isNotEmpty) '${r.novos.length} '
                '${plural(r.novos.length, 'pessoa cadastrada', 'pessoas cadastradas')}.', if (r.voltaram.isNotEmpty) '${_nomes(r.voltaram)} já '
                '${plural(r.voltaram.length, 'tinha cadastro e voltou', 'tinham cadastro e voltaram')}.', if (r.jaEstavam.isNotEmpty) '${_nomes(r.jaEstavam)} já '
                '${plural(r.jaEstavam.length, 'estava', 'estavam')} na equipe.'].join(' ')}'
          '${_avisoDeParecidos(r.novos, equipe)}',
      lugar: _emTemporarios,
    );
  }

  static const _emTemporarios = {'ver': 'temporarios'};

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
      lugar: _emTemporarios,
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
      lugar: _emTemporarios,
    );
  }

  // ----------------------------------------------------------------- apoio

  /// A pessoa como o formulário mandou. O que ele não mostra fica como está
  /// em [antes].
  PessoaEquipe _comoNaTela(
    Map<String, List<String>> form, [
    PessoaEquipe? antes,
  ]) {
    final vinculo = VinculoPessoa.deCodigo(form.texto('vinculo') ?? 'fixo');
    final temporario = vinculo == VinculoPessoa.temporario;
    final chegou = temporario && form.texto('data_entrada') != null
        ? _diaDe(form, 'data_entrada', 'o dia da chegada')
        : null;
    final pessoa = PessoaEquipe(
      id: antes?.id,
      nome:
          form.texto('nome') ??
          (throw const FormatException('Preencha o nome.')),
      vinculo: vinculo,
      ativo: antes?.ativo ?? true,
      usuarioCampoId: antes?.usuarioCampoId,
      dataEntrada: chegou ?? antes?.dataEntrada ?? (temporario ? _hoje : null),
      dataSaida: antes?.dataSaida,
      semSobrenome: form.marcado('sem_sobrenome'),
      doCampo: !form.marcado('fora_do_campo'),
      observacao: form.texto('observacao'),
      valorDiaria: vinculo == VinculoPessoa.diarista ? _diaria(form) : null,
      soClt: form.marcado('so_clt'),
    )..chavePix = form.texto('chave_pix');
    if (pessoa.dataSaida case final saida? when !pessoa.ativo) {
      pessoa.conferirSaida(saida);
    }
    return pessoa;
  }

  /// O erro não repete o que foi escrito: ele vai no endereço da página.
  static double? _diaria(Map<String, List<String>> form) {
    final escrita = form.texto('valor_diaria');
    return escrita == null
        ? null
        : lerNumero(escrita.replaceFirst(RegExp(r'^R\$\s*'), '')) ??
              (throw DadoInvalidoException(
                'preço da diária',
                'escreva só o número, como 120,00',
              ));
  }

  static void _conferirDiaria(
    PessoaEquipe pessoa,
    PessoaEquipe? antes, {
    required bool confirmado,
  }) {
    final valor = pessoa.valorDiaria;
    if (confirmado || valor == null || valor == antes?.valorDiaria) {
      return;
    }
    if (valor < diariaMinimaComum || valor > diariaMaximaComum) {
      throw ValorForaDoComumException(
        'preço da diária',
        'está fora do que se costuma pagar',
      );
    }
  }

  static void _conferirNome(
    PessoaEquipe pessoa,
    List<PessoaEquipe> equipe, {
    PessoaEquipe? antes,
  }) {
    if (pessoa.nome != antes?.nome && !Temporarios.pareceNome(pessoa.nome)) {
      throw const FormatException(
        'Escreva só o nome da pessoa, sem telefone nem documento.',
      );
    }
    conferirNomeCurto(pessoa.nome, semSobrenome: pessoa.semSobrenome);
    final igual = equipe
        .where(
          (p) => !p.mesmoRegistro(pessoa) && mesmoNome(p.nome, pessoa.nome),
        )
        .firstOrNull;
    if (igual == null) {
      return;
    }
    throw FormatException(
      igual.ativo
          ? 'Já existe "${igual.nome}" na equipe. Se é outra pessoa, escreva o '
                'sobrenome ou o apelido, para não misturar as duas.'
          : '"${igual.nome}" já tem cadastro e está fora da equipe. Se é a '
                'mesma pessoa, toque em Reativar na lista; se é outra, escreva '
                'o sobrenome ou o apelido.',
    );
  }

  /// Para o fim do recado de quem acabou de entrar: "Confira se José não é a
  /// mesma pessoa que José Silva.", ou vazio.
  static String _avisoDeParecidos(
    List<PessoaEquipe> novas,
    List<PessoaEquipe> equipe,
  ) {
    final parecidos = nomesParecidos({
      for (final p in equipe)
        if (p.ativo && !novas.any(p.mesmoRegistro)) p.nome,
      for (final p in novas) p.nome,
    });
    final duvidas = [
      for (final p in novas)
        if (parecidos[p.nome] case final outros? when outros.isNotEmpty)
          '${p.nome} não é a mesma pessoa que ${nomesJuntos(outros)}',
    ];
    return switch (duvidas) {
      [] => '',
      [final uma] => ' Confira se $uma.',
      [final uma, ...] =>
        ' Confira se $uma. Há mais ${duvidas.length - 1} '
            '${plural(duvidas.length - 1, 'nome parecido', 'nomes parecidos')} '
            'na lista.',
    };
  }

  static String _oQueMudou(PessoaEquipe antes, PessoaEquipe depois) {
    final era = _descrever(antes);
    final ficou = _descrever(depois);
    return [
      if (era != ficou) '$era agora é $ficou' else 'Mudado: $ficou',
      if (antes.semSobrenome != depois.semSobrenome)
        depois.semSobrenome ? 'sem sobrenome' : 'com sobrenome',
      if (antes.soClt != depois.soClt)
        depois.soClt ? 'recebe só CLT' : 'não recebe mais só CLT',
      if (antes.doCampo != depois.doCampo)
        depois.doCampo ? 'é do campo' : 'não é do campo',
      if (antes.valorDiaria != depois.valorDiaria) 'preço da diária trocado',
      if (antes.chavePix != depois.chavePix) 'chave Pix trocada',
      if (antes.observacao != depois.observacao) 'observação trocada',
    ].join(', ');
  }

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

  Future<PessoaEquipe> _pessoa(Map<String, List<String>> form) async {
    final id = int.tryParse(form.texto('pessoa_id') ?? '');
    final pessoa = id == null ? null : await _pessoas.buscarPorId(id);
    if (pessoa == null) {
      throw const FormatException('Escolha uma pessoa da lista.');
    }
    return pessoa;
  }

  /// Um dia perto de hoje: longe demais é ano digitado errado.
  DateTime _diaDe(Map<String, List<String>> form, String campo, String oQue) {
    final dia = form.data(campo, oQue);
    final longe = dia.difference(_hoje).inDays;
    if (longe > 60 || longe < -3660) {
      throw FormatException('Confira o ano: ${formatarData(dia)}.');
    }
    return dia;
  }
}
