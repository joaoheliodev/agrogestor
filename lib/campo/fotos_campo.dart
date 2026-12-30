/// Fotos opcionais enviadas pelo celular junto com um lançamento de campo.
///
/// O lançamento chega primeiro com os códigos esperados ([codigosFotos]); cada
/// arquivo chega depois, quando o sinal deixar, sem nunca atrasar a anotação.
library;

import 'dart:typed_data';

import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';

/// Quantas fotos cabem em um lançamento do celular.
const int maxFotosPorLancamento = 3;

/// Maior foto aceita pelo servidor (3 MB). O celular diminui antes de enviar.
const int tamanhoMaximoFotoCampo = 3 * 1024 * 1024;

/// Metadados de uma foto esperada ou já recebida. Os bytes ficam separados.
class FotoCampo {
  final int id;
  final int lancamentoId;
  final String codigo;
  final FormatoRecibo? formato;
  final int? tamanho;
  final DateTime? recebidaEm;

  /// Falso quando ainda não chegou ou quando voltou de uma cópia sem blobs.
  final bool temConteudo;

  const FotoCampo({
    required this.id,
    required this.lancamentoId,
    required this.codigo,
    this.formato,
    this.tamanho,
    this.recebidaEm,
    this.temConteudo = false,
  });

  /// `true` depois que o celular conseguiu entregar o arquivo pelo menos uma vez.
  bool get recebida => recebidaEm != null;

  /// `true` quando o celular anunciou o código mas a foto ainda não chegou.
  bool get pendente => recebidaEm == null;

  Map<String, Object?> toJson() => {
    'id': id,
    'codigo': codigo,
    'recebida': recebida,
    'temConteudo': temConteudo,
    'formato': formato?.mime,
    'tamanho': tamanho,
  };
}

/// Resumo de fotos devolvido nas listas do trabalhador e do administrador.
Map<String, Object?> resumoFotosJson(List<FotoCampo> fotos) {
  final recebidas = fotos.where((f) => f.recebida).length;
  return {
    'esperadas': fotos.length,
    'recebidas': recebidas,
    'faltam': fotos.length - recebidas,
    'lista': [for (final f in fotos) f.toJson()],
  };
}

/// Confere tamanho e assinatura mágica dos bytes da foto. Aceita apenas
/// JPEG, PNG e WebP (nunca PDF, SVG ou texto).
FormatoRecibo validarBytesFotoCampo(Uint8List bytes) {
  if (bytes.isEmpty) {
    throw DadoInvalidoException('foto', 'a foto está vazia');
  }
  if (bytes.length > tamanhoMaximoFotoCampo) {
    throw DadoInvalidoException(
      'foto',
      'a foto é grande demais (o máximo são '
          '${tamanhoMaximoFotoCampo ~/ (1024 * 1024)} MB)',
    );
  }
  final formato = FormatoRecibo.dosBytes(bytes);
  if (formato == null || !formato.imagem) {
    throw DadoInvalidoException('foto', 'envie uma foto em JPEG, PNG ou WebP');
  }
  return formato;
}

/// Onde ficam os metadados e o conteúdo das fotos do celular.
abstract interface class FotosCampoRepository {
  Future<FotoCampo?> buscarPorId(int id);

  Future<FotoCampo?> buscarPorCodigo(String codigo);

  /// Busca todas as fotos de [lancamentoIds] em lote, evitando N+1.
  Future<Map<int, List<FotoCampo>>> listarPorLancamentos(
    Iterable<int> lancamentoIds,
  );

  /// Grava o conteúdo da foto anunciada em [codigo], conferindo que o
  /// lançamento pertence a [usuarioId].
  ///
  /// Devolve `null` se o código não existir ou pertencer a outro usuário.
  /// Se a foto já foi recebida antes, devolve a existente sem duplicar.
  Future<FotoCampo?> gravarConteudo({
    required String codigo,
    required int usuarioId,
    required Uint8List bytes,
    DateTime? agora,
  });

  /// Bytes da foto, ou `null` se não existir ou estiver sem conteúdo.
  Future<Uint8List?> lerConteudo(int id);
}

/// Versão em memória, acoplada a [CampoRepositoryMemoria] para registrar os
/// códigos na gravação do lançamento e apagar as fotos em cascata.
class FotosCampoRepositoryMemoria implements FotosCampoRepository {
  final CampoRepositoryMemoria? _campo;
  final _porId = <int, FotoCampo>{};
  final _porCodigo = <String, int>{};
  final _conteudos = <int, Uint8List>{};
  var _proximoId = 1;

  FotosCampoRepositoryMemoria([this._campo]) {
    _campo?.acoplarFotos(
      validarInsercao: _validarInsercao,
      aoInserir: _registrarDoLancamento,
      aoRemover: _removerDoLancamento,
    );
  }

  void _validarInsercao(LancamentoCampo lancamento) {
    for (final codigo in lancamento.codigosFotos) {
      if (_porCodigo.containsKey(codigo.toLowerCase())) {
        throw DadoInvalidoException(
          'fotos',
          'já existe uma foto com esse código',
        );
      }
    }
  }

  void _registrarDoLancamento(LancamentoCampo lancamento) {
    final lancamentoId = lancamento.id;
    if (lancamentoId == null) {
      return;
    }
    for (final codigo in lancamento.codigosFotos) {
      final chave = codigo.toLowerCase();
      if (_porCodigo.containsKey(chave)) {
        continue;
      }
      final id = _proximoId++;
      _porId[id] = FotoCampo(
        id: id,
        lancamentoId: lancamentoId,
        codigo: codigo,
      );
      _porCodigo[chave] = id;
    }
  }

  void _removerDoLancamento(int lancamentoId) {
    final remover = [
      for (final f in _porId.values)
        if (f.lancamentoId == lancamentoId) f,
    ];
    for (final f in remover) {
      _porId.remove(f.id);
      _porCodigo.remove(f.codigo.toLowerCase());
      _conteudos.remove(f.id);
    }
  }

  /// Simula uma foto cuja linha voltou da cópia sem o arquivo binário.
  void removerConteudo(int id) {
    final atual = _porId[id];
    if (atual == null) {
      return;
    }
    _conteudos.remove(id);
    _porId[id] = FotoCampo(
      id: atual.id,
      lancamentoId: atual.lancamentoId,
      codigo: atual.codigo,
      formato: atual.formato,
      tamanho: atual.tamanho,
      recebidaEm: atual.recebidaEm,
      temConteudo: false,
    );
  }

  @override
  Future<FotoCampo?> buscarPorId(int id) async => _porId[id];

  @override
  Future<FotoCampo?> buscarPorCodigo(String codigo) async {
    final id = _porCodigo[codigo.trim().toLowerCase()];
    return id == null ? null : _porId[id];
  }

  @override
  Future<Map<int, List<FotoCampo>>> listarPorLancamentos(
    Iterable<int> lancamentoIds,
  ) async {
    final alvo = lancamentoIds.toSet();
    final resultado = <int, List<FotoCampo>>{};
    for (final f in _porId.values) {
      if (alvo.contains(f.lancamentoId)) {
        resultado.putIfAbsent(f.lancamentoId, () => <FotoCampo>[]).add(f);
      }
    }
    for (final lista in resultado.values) {
      lista.sort((a, b) => a.id.compareTo(b.id));
    }
    return resultado;
  }

  @override
  Future<FotoCampo?> gravarConteudo({
    required String codigo,
    required int usuarioId,
    required Uint8List bytes,
    DateTime? agora,
  }) async {
    final limpo = codigo.trim();
    if (limpo.isEmpty || limpo.length > 64) {
      return null;
    }
    final id = _porCodigo[limpo.toLowerCase()];
    if (id == null) {
      return null;
    }
    final atual = _porId[id]!;
    final lancamento = await _campo?.buscarLancamento(atual.lancamentoId);
    if (lancamento == null || lancamento.usuarioId != usuarioId) {
      return null;
    }
    if (atual.recebida) {
      return atual;
    }
    final formato = validarBytesFotoCampo(bytes);
    final salva = FotoCampo(
      id: atual.id,
      lancamentoId: atual.lancamentoId,
      codigo: atual.codigo,
      formato: formato,
      tamanho: bytes.length,
      recebidaEm: (agora ?? DateTime.now()).toUtc(),
      temConteudo: true,
    );
    _porId[id] = salva;
    _conteudos[id] = Uint8List.fromList(bytes);
    return salva;
  }

  @override
  Future<Uint8List?> lerConteudo(int id) async => _conteudos[id];
}
