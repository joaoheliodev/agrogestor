import 'dart:io';

import 'package:caderno_fazenda/equipe/chave_pix.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

/// Vínculo de trabalho de uma pessoa da equipe (sem qualquer dado salarial).
enum VinculoPessoa {
  fixo('fixo'),
  diarista('diarista'),
  empreita('empreita'),

  /// Veio para uma época só, como a colheita, e depois sai.
  temporario('temporario');

  /// Texto gravado no banco e trocado pela API JSON.
  final String codigo;

  const VinculoPessoa(this.codigo);

  static VinculoPessoa deCodigo(String codigo) {
    final limpo = codigo.trim().toLowerCase();
    for (final v in values) {
      if (v.codigo == limpo) {
        return v;
      }
    }
    throw DadoInvalidoException(
      'vínculo',
      'use fixo, diarista, empreita ou temporario (recebido: "$codigo")',
    );
  }
}

/// Pessoa da equipe que pode trabalhar nos serviços de campo (com ou sem login
/// no celular). Não guarda salário nem valor por produção.
class PessoaEquipe extends Entidade {
  late String _nome;
  VinculoPessoa vinculo;
  bool ativo;
  int? usuarioCampoId;

  /// Temporário: dia em que chegou e dia em que foi embora.
  DateTime? dataEntrada;
  DateTime? dataSaida;
  String? _chavePix;

  PessoaEquipe({
    required String nome,
    this.vinculo = VinculoPessoa.fixo,
    this.ativo = true,
    this.usuarioCampoId,
    this.dataEntrada,
    this.dataSaida,
    this._chavePix,
    super.id,
  }) {
    this.nome = nome;
    if (usuarioCampoId != null && usuarioCampoId! <= 0) {
      throw DadoInvalidoException('usuário', 'id de usuário inválido');
    }
  }

  /// Nome da pessoa, sem espaços nas pontas (até 80 letras).
  String get nome => _nome;

  set nome(String valor) {
    _nome = dentroDoLimite(
      textoObrigatorio(valor, 'nome da pessoa'),
      'nome da pessoa',
      80,
    )!;
  }

  /// Chave Pix em que a pessoa recebe a colheita. É dado pessoal: aparece só
  /// no painel do escritório, nunca no celular nem no histórico.
  String? get chavePix => _chavePix;

  set chavePix(String? valor) => _chavePix = chavePixValida(valor);

  /// Se a pessoa ainda não tinha ido embora no [dia].
  bool estavaNoDia(DateTime dia) {
    final saida = dataSaida;
    return ativo || (saida != null && !saida.isBefore(dia));
  }

  /// Recusa um dia de saída antes do dia em que a pessoa chegou.
  void conferirSaida(DateTime dia) {
    final entrada = dataEntrada;
    if (entrada != null && dia.isBefore(entrada)) {
      throw DadoInvalidoException(
        'saída',
        '$nome chegou depois desse dia; confira a data',
      );
    }
  }

  /// A pessoa foi embora no [dia]. Continua no cadastro, com tudo o que fez.
  void sair(DateTime dia) {
    conferirSaida(dia);
    dataSaida = DateTime(dia.year, dia.month, dia.day);
    ativo = false;
  }

  /// A pessoa chegou, ou voltou, no [dia].
  void chegar(DateTime dia) {
    dataEntrada = DateTime(dia.year, dia.month, dia.day);
    dataSaida = null;
    ativo = true;
  }
}

/// Onde ficam as pessoas da equipe (com e sem celular).
abstract interface class PessoaEquipeRepository {
  Future<List<PessoaEquipe>> listar({bool soAtivas = false});

  Future<PessoaEquipe?> buscarPorId(int id);

  Future<PessoaEquipe?> buscarPorNome(String nome);

  Future<PessoaEquipe?> buscarPorUsuarioCampo(int usuarioCampoId);

  Future<PessoaEquipe> salvar(PessoaEquipe pessoa);
}

/// Garante que o trabalhador com login [usuarioCampoId] tenha uma pessoa da
/// equipe ligada a ele, para aparecer como "Você" no celular dele e na lista
/// "Quem trabalhou" dos colegas.
///
/// Usa, nesta ordem: a pessoa já ligada ao login; uma pessoa sem login com o
/// mesmo [nome] (liga as duas e deixa ativa); ou uma pessoa nova (vínculo
/// fixo). Devolve `null` sem mexer em nada quando o nome já é de uma pessoa
/// ligada a outro login, para não misturar duas pessoas.
Future<PessoaEquipe?> garantirPessoaDoLogin(
  PessoaEquipeRepository pessoas, {
  required int usuarioCampoId,
  required String nome,
}) async {
  final ligada = await pessoas.buscarPorUsuarioCampo(usuarioCampoId);
  if (ligada != null) {
    return ligada;
  }
  final limpo = nome.trim();
  final nomeNaEquipe = limpo.length > 80 ? limpo.substring(0, 80) : limpo;
  final mesmoNome = await pessoas.buscarPorNome(nomeNaEquipe);
  if (mesmoNome != null) {
    if (mesmoNome.usuarioCampoId != null) {
      return null;
    }
    mesmoNome
      ..usuarioCampoId = usuarioCampoId
      ..dataSaida = null
      ..ativo = true;
    return pessoas.salvar(mesmoNome);
  }
  return pessoas.salvar(
    PessoaEquipe(nome: nomeNaEquipe, usuarioCampoId: usuarioCampoId),
  );
}

/// Repositório em memória de pessoas da equipe.
class PessoaEquipeRepositoryMemoria implements PessoaEquipeRepository {
  final _registros = <int, PessoaEquipe>{};
  int _proximoId = 1;
  bool bancoIndisponivel = false;

  void _exigirBanco(String operacao) {
    if (bancoIndisponivel) {
      throw PersistenciaException(
        operacao,
        causa: const SocketException('banco fora do ar (simulado)'),
      );
    }
  }

  @override
  Future<List<PessoaEquipe>> listar({bool soAtivas = false}) async {
    _exigirBanco('listar pessoas');
    final lista = [
      for (final p in _registros.values)
        if (!soAtivas || p.ativo) p,
    ]..sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
    return lista;
  }

  @override
  Future<PessoaEquipe?> buscarPorId(int id) async {
    _exigirBanco('buscar pessoa');
    return _registros[id];
  }

  @override
  Future<PessoaEquipe?> buscarPorNome(String nome) async {
    _exigirBanco('buscar pessoa');
    final alvo = umEspacoSo(nome).toLowerCase();
    for (final p in _registros.values) {
      if (p.nome.trim().toLowerCase() == alvo) {
        return p;
      }
    }
    return null;
  }

  @override
  Future<PessoaEquipe?> buscarPorUsuarioCampo(int usuarioCampoId) async {
    _exigirBanco('buscar pessoa');
    for (final p in _registros.values) {
      if (p.usuarioCampoId == usuarioCampoId) {
        return p;
      }
    }
    return null;
  }

  @override
  Future<PessoaEquipe> salvar(PessoaEquipe pessoa) async {
    _exigirBanco('salvar pessoa');
    final nomeAlvo = pessoa.nome.trim().toLowerCase();
    for (final existente in _registros.values) {
      if (existente.mesmoRegistro(pessoa)) {
        continue;
      }
      if (existente.nome.trim().toLowerCase() == nomeAlvo) {
        throw PersistenciaException(
          'salvar pessoa',
          causa: 'UNIQUE (nome): já existe "${existente.nome}" na equipe',
        );
      }
      if (pessoa.usuarioCampoId != null &&
          existente.usuarioCampoId == pessoa.usuarioCampoId) {
        throw PersistenciaException(
          'salvar pessoa',
          causa:
              'UNIQUE (id_usuario_campo): login já vinculado a "${existente.nome}"',
        );
      }
    }
    final id = pessoa.id ?? _proximoId;
    pessoa.definirId(id);
    _registros[id] = pessoa;
    if (id >= _proximoId) {
      _proximoId = id + 1;
    }
    return pessoa;
  }
}

/// Repositório MySQL de pessoas da equipe (`pessoa_equipe`).
class PessoaEquipeRepositoryMysql implements PessoaEquipeRepository {
  final ConexaoMysql _banco;

  PessoaEquipeRepositoryMysql(this._banco);

  static const _selecao =
      'SELECT id_pessoa_equipe, nome, vinculo, ativo, id_usuario_campo, '
      'data_entrada, data_saida, chave_pix FROM pessoa_equipe';

  @override
  Future<List<PessoaEquipe>> listar({bool soAtivas = false}) {
    return _banco.usar('listar pessoas da equipe', (conexao) async {
      final where = soAtivas ? 'WHERE ativo = 1' : '';
      final r = await conexao.execute('$_selecao $where ORDER BY nome');
      return [for (final linha in r.rows) _paraPessoa(linha.assoc())];
    });
  }

  @override
  Future<PessoaEquipe?> buscarPorId(int id) {
    return _banco.usar('buscar pessoa da equipe', (conexao) async {
      final r = await conexao.execute(
        '$_selecao WHERE id_pessoa_equipe = :id',
        {'id': id},
      );
      return r.rows.isEmpty ? null : _paraPessoa(r.rows.first.assoc());
    });
  }

  @override
  Future<PessoaEquipe?> buscarPorNome(String nome) {
    return _banco.usar('buscar pessoa da equipe', (conexao) async {
      final r = await conexao.execute('$_selecao WHERE nome = :nome', {
        'nome': umEspacoSo(nome),
      });
      return r.rows.isEmpty ? null : _paraPessoa(r.rows.first.assoc());
    });
  }

  @override
  Future<PessoaEquipe?> buscarPorUsuarioCampo(int usuarioCampoId) {
    return _banco.usar('buscar pessoa da equipe', (conexao) async {
      final r = await conexao.execute('$_selecao WHERE id_usuario_campo = :u', {
        'u': usuarioCampoId,
      });
      return r.rows.isEmpty ? null : _paraPessoa(r.rows.first.assoc());
    });
  }

  @override
  Future<PessoaEquipe> salvar(PessoaEquipe pessoa) {
    return _banco.usar('salvar pessoa da equipe', (conexao) async {
      await gravarLinha(
        conexao,
        pessoa,
        tabela: 'pessoa_equipe',
        colunaId: 'id_pessoa_equipe',
        nomeEntidade: 'pessoa',
        valores: {
          'nome': pessoa.nome,
          'vinculo': pessoa.vinculo.codigo,
          'ativo': pessoa.ativo ? 1 : 0,
          'id_usuario_campo': pessoa.usuarioCampoId,
          'data_entrada': pessoa.dataEntrada == null
              ? null
              : dataSql(pessoa.dataEntrada!),
          'data_saida': pessoa.dataSaida == null
              ? null
              : dataSql(pessoa.dataSaida!),
          'chave_pix': pessoa.chavePix,
        },
      );
      return pessoa;
    });
  }

  PessoaEquipe _paraPessoa(Map<String, dynamic> l) {
    final usuarioRaw = l['id_usuario_campo'];
    return PessoaEquipe(
      id: inteiro(l['id_pessoa_equipe']),
      nome: l['nome'].toString(),
      vinculo: VinculoPessoa.deCodigo(l['vinculo'].toString()),
      ativo: l['ativo'].toString() == '1',
      usuarioCampoId: usuarioRaw == null ? null : inteiro(usuarioRaw),
      dataEntrada: _dataOuNula(l['data_entrada']),
      dataSaida: _dataOuNula(l['data_saida']),
      chavePix: textoOuNulo(l['chave_pix']),
    );
  }

  static DateTime? _dataOuNula(Object? valor) =>
      valor == null ? null : DateTime.parse(valor.toString());
}
