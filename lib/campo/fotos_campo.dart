/// As fotos que o trabalhador tira junto com uma anotação.
///
/// A anotação chega primeiro, com o código de cada foto. As fotos vêm depois,
/// uma por vez, quando o sinal deixa.
library;

import 'dart:typed_data';

import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';

/// A maior foto aceita. O celular diminui antes de mandar, e a dele costuma
/// ter menos de 0,5 MB.
const int tamanhoMaximoFotoCampo = 3 * 1024 * 1024;

/// Uma foto anunciada por uma anotação. A imagem é lida à parte.
class FotoCampo {
  final int id;

  /// Falso enquanto ela não chega do celular.
  final bool recebida;

  /// Falso também quando os dados voltaram de uma cópia, que não leva a imagem.
  final bool temImagem;

  const FotoCampo({
    required this.id,
    required this.recebida,
    required this.temImagem,
  });
}

/// O que o administrador precisa saber das [fotos] que ele não vê, ou ''.
String recadoDasFotos(List<FotoCampo> fotos) {
  final faltam = fotos.where((f) => !f.recebida).length;
  final semImagem = fotos.where((f) => f.recebida && !f.temImagem).length;
  return [
    if (faltam > 0)
      '${faltam == 1 ? 'Falta chegar 1 foto' : 'Faltam chegar $faltam fotos'} '
          'do celular de quem anotou.',
    if (semImagem > 0)
      semImagem == 1
          ? '1 foto não veio na cópia dos dados.'
          : '$semImagem fotos não vieram na cópia dos dados.',
  ].join(' ');
}

/// As [fotos] de uma anotação para as telas do celular: a do trabalhador conta
/// as que faltam, e a do administrador abre as que chegaram.
Map<String, Object?> resumoDasFotos(List<FotoCampo> fotos) => {
  'total': fotos.length,
  'faltam': fotos.where((f) => !f.recebida).length,
  'ids': [
    for (final f in fotos)
      if (f.temImagem) f.id,
  ],
  'recado': recadoDasFotos(fotos),
};

/// O formato da imagem, visto pelos primeiros bytes. Null se não for JPEG, PNG
/// nem WebP.
FormatoRecibo? formatoDaFoto(Uint8List bytes) {
  final formato = FormatoRecibo.dosBytes(bytes);
  return formato != null && formato.imagem ? formato : null;
}

/// Lança [DadoInvalidoException] se [bytes] não for uma foto que dá para abrir.
void conferirFoto(Uint8List bytes) {
  if (formatoDaFoto(bytes) == null) {
    throw DadoInvalidoException('foto', 'mande uma foto em JPEG, PNG ou WebP');
  }
}

/// Onde ficam as fotos das anotações.
abstract interface class FotosCampoRepository {
  /// As fotos de cada anotação de [lancamentos], na ordem em que foram tiradas.
  Future<Map<int, List<FotoCampo>>> listarPorLancamentos(
    Iterable<int> lancamentos,
  );

  /// Guarda a imagem da foto [codigo]. A mesma foto mandada de novo não muda
  /// nada. Devolve `false` se nenhuma anotação de [usuarioId] anunciou esse
  /// código.
  Future<bool> guardar({
    required String codigo,
    required int usuarioId,
    required Uint8List imagem,
  });

  /// A imagem da foto [id], ou null se não existe ou ainda não chegou.
  Future<Uint8List?> imagem(int id);
}

/// Versão em memória. As fotos esperadas saem das próprias anotações.
class FotosCampoRepositoryMemoria implements FotosCampoRepository {
  final CampoRepository _campo;
  final _ids = <String, int>{};
  final _imagens = <int, Uint8List>{};

  FotosCampoRepositoryMemoria(this._campo);

  int _id(String codigo) => _ids[codigo] ??= _ids.length + 1;

  @override
  Future<Map<int, List<FotoCampo>>> listarPorLancamentos(
    Iterable<int> lancamentos,
  ) async => {
    for (final id in lancamentos.toSet())
      if (await _campo.buscarLancamento(id) case final lancamento?)
        id: [
          for (final codigo in lancamento.codigosFotos)
            FotoCampo(
              id: _id(codigo),
              recebida: _imagens.containsKey(_id(codigo)),
              temImagem: _imagens.containsKey(_id(codigo)),
            ),
        ],
  };

  @override
  Future<bool> guardar({
    required String codigo,
    required int usuarioId,
    required Uint8List imagem,
  }) async {
    final dele = await _campo.listarLancamentos(
      usuarioId: usuarioId,
      limite: 1 << 30,
    );
    if (!dele.any((l) => l.codigosFotos.contains(codigo))) {
      return false;
    }
    _imagens.putIfAbsent(_id(codigo), () => imagem);
    return true;
  }

  @override
  Future<Uint8List?> imagem(int id) async => _imagens[id];
}
