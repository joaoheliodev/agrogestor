/// A foto (ou o PDF) do recibo de cada gasto.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';

/// Os formatos aceitos: os que qualquer navegador abre.
enum FormatoRecibo {
  jpeg('image/jpeg', 'jpg'),
  png('image/png', 'png'),
  webp('image/webp', 'webp'),
  pdf('application/pdf', 'pdf');

  final String mime;
  final String extensao;

  const FormatoRecibo(this.mime, this.extensao);

  bool get imagem => this != pdf;

  static FormatoRecibo doMime(String mime) =>
      values.firstWhere((f) => f.mime == mime);

  /// O formato pelo começo do arquivo. O nome e o tipo que o navegador diz não
  /// valem: qualquer um pode trocar.
  static FormatoRecibo? dosBytes(Uint8List bytes) {
    final inicio = latin1.decode(Uint8List.sublistView(bytes, 0, _ate(bytes)));
    return switch (inicio) {
      _ when inicio.startsWith('\u00FF\u00D8\u00FF') => jpeg,
      _ when inicio.startsWith('\u0089PNG') => png,
      _ when inicio.startsWith('RIFF') && inicio.startsWith('WEBP', 8) => webp,
      _ when inicio.startsWith('%PDF') => pdf,
      _ => null,
    };
  }

  static int _ate(Uint8List bytes) => bytes.length < 12 ? bytes.length : 12;
}

/// O maior recibo aceito. A tela diminui a foto antes de mandar; isto é para o
/// PDF e para o navegador que não conseguiu diminuir.
const int maiorRecibo = 10 * 1024 * 1024;

/// Quantos recibos um gasto pode ter.
const int maximoDeRecibos = 10;

/// Um recibo guardado. O conteúdo é lido à parte, só quando alguém abre.
class Recibo {
  final int id;
  final int idGasto;
  final String nome;
  final FormatoRecibo formato;
  final int tamanho;
  final String por;
  final DateTime em;

  const Recibo({
    required this.id,
    required this.idGasto,
    required this.nome,
    required this.formato,
    required this.tamanho,
    required this.por,
    required this.em,
  });
}

/// Um recibo que acabou de chegar, já conferido.
class NovoRecibo {
  final String nome;
  final FormatoRecibo formato;
  final Uint8List conteudo;

  const NovoRecibo._(this.nome, this.formato, this.conteudo);

  /// Lança [DadoInvalidoException] se não for foto nem PDF, ou se for grande
  /// demais.
  factory NovoRecibo(String nome, Uint8List conteudo) {
    const campo = 'foto do recibo';
    if (conteudo.isEmpty) {
      throw DadoInvalidoException(campo, 'o arquivo "$nome" está vazio');
    }
    if (conteudo.length > maiorRecibo) {
      throw DadoInvalidoException(
        campo,
        'o arquivo "$nome" é grande demais (o máximo são '
        '${maiorRecibo ~/ (1024 * 1024)} MB)',
      );
    }
    final formato = FormatoRecibo.dosBytes(conteudo);
    if (formato == null) {
      throw DadoInvalidoException(
        campo,
        nome.toLowerCase().endsWith('.heic')
            ? 'esta foto está num formato que só o iPhone abre. No iPhone, em '
                  'Ajustes, Câmera, Formatos, escolha "Mais Compatível" e tire '
                  'de novo'
            : 'o arquivo "$nome" não é uma foto nem um PDF',
      );
    }
    final limpo = nome.replaceAll(RegExp(r'[\u0000-\u001F/\\]'), ' ').trim();
    return NovoRecibo._(
      limpo.isEmpty
          ? 'recibo.${formato.extensao}'
          : limpo.substring(0, limpo.length < 120 ? limpo.length : 120),
      formato,
      conteudo,
    );
  }
}

/// Onde ficam os recibos.
abstract interface class RecibosRepository {
  /// Os gastos que têm algum recibo.
  Future<Set<int>> gastosComRecibo();

  /// Os recibos de um gasto, do mais antigo para o mais novo.
  Future<List<Recibo>> doGasto(int idGasto);

  Future<Recibo?> comId(int id);

  /// A foto ou o PDF. Null se foi apagado, ou se os dados voltaram de uma cópia
  /// de segurança, que não leva as fotos.
  Future<Uint8List?> conteudo(Recibo recibo);

  Future<void> guardar(
    int idGasto,
    List<NovoRecibo> novos, {
    required String por,
    required DateTime em,
  });

  Future<void> apagar(Recibo recibo, {required String por});

  /// Tira os recibos dos gastos que não estão em [gastos]: eles foram apagados.
  Future<void> manterSo(Set<int> gastos);
}

/// Recusa quando o gasto passaria de [maximoDeRecibos].
void conferirQuantosRecibos(int jaTem, int novos) {
  if (jaTem + novos > maximoDeRecibos) {
    throw DadoInvalidoException(
      'foto do recibo',
      'cada gasto aceita até $maximoDeRecibos arquivos'
          '${jaTem == 0 ? '' : ' (este já tem $jaTem)'}',
    );
  }
}

/// Recibos em memória: somem quando o programa fecha.
class RecibosRepositoryMemoria implements RecibosRepository {
  final _recibos = <int, Recibo>{};
  final _conteudos = <int, Uint8List>{};
  var _ultimo = 0;

  @override
  Future<Set<int>> gastosComRecibo() async => {
    for (final r in _recibos.values) r.idGasto,
  };

  @override
  Future<List<Recibo>> doGasto(int idGasto) async => [
    for (final r in _recibos.values)
      if (r.idGasto == idGasto) r,
  ];

  @override
  Future<Recibo?> comId(int id) async => _recibos[id];

  @override
  Future<Uint8List?> conteudo(Recibo recibo) async => _conteudos[recibo.id];

  @override
  Future<void> guardar(
    int idGasto,
    List<NovoRecibo> novos, {
    required String por,
    required DateTime em,
  }) async {
    conferirQuantosRecibos((await doGasto(idGasto)).length, novos.length);
    for (final n in novos) {
      final id = ++_ultimo;
      _recibos[id] = Recibo(
        id: id,
        idGasto: idGasto,
        nome: n.nome,
        formato: n.formato,
        tamanho: n.conteudo.length,
        por: por,
        em: em,
      );
      _conteudos[id] = n.conteudo;
    }
  }

  @override
  Future<void> apagar(Recibo recibo, {required String por}) async {
    _recibos.remove(recibo.id);
    _conteudos.remove(recibo.id);
  }

  @override
  Future<void> manterSo(Set<int> gastos) async {
    final sobram = [
      for (final r in _recibos.values)
        if (!gastos.contains(r.idGasto)) r,
    ];
    for (final r in sobram) {
      await apagar(r, por: '');
    }
  }
}

/// Recibos em arquivos, quando o programa roda sem banco: um arquivo por
/// recibo e um `recibos.json` com a lista.
class RecibosRepositoryArquivo implements RecibosRepository {
  final Directory pasta;

  RecibosRepositoryArquivo(String caminho) : pasta = Directory(caminho);

  File get _lista => File('${pasta.path}/recibos.json');

  File _arquivo(Recibo r) =>
      File('${pasta.path}/${r.id}.${r.formato.extensao}');

  Future<T> _tentar<T>(String oQue, Future<T> Function() fazer) async {
    try {
      return await fazer();
    } on FileSystemException catch (erro) {
      throw PersistenciaException('$oQue ${pasta.path}', causa: erro.message);
    } on FormatException catch (erro) {
      throw PersistenciaException('$oQue ${pasta.path}', causa: erro.message);
    }
  }

  Future<(int, List<Recibo>)> _ler() => _tentar('ler', () async {
    if (!await _lista.exists()) {
      return (0, <Recibo>[]);
    }
    final json = jsonDecode(await _lista.readAsString()) as Map;
    return (
      json['ultimo'] as int,
      [
        for (final r in (json['recibos'] as List).cast<Map>())
          Recibo(
            id: r['id'] as int,
            idGasto: r['gasto'] as int,
            nome: r['nome'] as String,
            formato: FormatoRecibo.doMime(r['tipo'] as String),
            tamanho: r['tamanho'] as int,
            por: r['por'] as String,
            em: DateTime.parse(r['em'] as String),
          ),
      ],
    );
  });

  Future<void> _escrever(int ultimo, List<Recibo> recibos) =>
      _tentar('gravar', () async {
        final temporario = File('${_lista.path}.tmp');
        await temporario.writeAsString(
          jsonEncode({
            'ultimo': ultimo,
            'recibos': [
              for (final r in recibos)
                {
                  'id': r.id,
                  'gasto': r.idGasto,
                  'nome': r.nome,
                  'tipo': r.formato.mime,
                  'tamanho': r.tamanho,
                  'por': r.por,
                  'em': r.em.toIso8601String(),
                },
            ],
          }),
          flush: true,
        );
        await temporario.rename(_lista.path);
      });

  @override
  Future<Set<int>> gastosComRecibo() async => {
    for (final r in (await _ler()).$2) r.idGasto,
  };

  @override
  Future<List<Recibo>> doGasto(int idGasto) async => [
    for (final r in (await _ler()).$2)
      if (r.idGasto == idGasto) r,
  ];

  @override
  Future<Recibo?> comId(int id) async =>
      (await _ler()).$2.where((r) => r.id == id).firstOrNull;

  @override
  Future<Uint8List?> conteudo(Recibo recibo) => _tentar('ler', () async {
    final arquivo = _arquivo(recibo);
    return await arquivo.exists() ? arquivo.readAsBytes() : null;
  });

  @override
  Future<void> guardar(
    int idGasto,
    List<NovoRecibo> novos, {
    required String por,
    required DateTime em,
  }) async {
    var (ultimo, recibos) = await _ler();
    conferirQuantosRecibos(
      recibos.where((r) => r.idGasto == idGasto).length,
      novos.length,
    );
    for (final n in novos) {
      final recibo = Recibo(
        id: ++ultimo,
        idGasto: idGasto,
        nome: n.nome,
        formato: n.formato,
        tamanho: n.conteudo.length,
        por: por,
        em: em,
      );
      await _tentar('gravar', () async {
        await pasta.create(recursive: true);
        await _arquivo(recibo).writeAsBytes(n.conteudo, flush: true);
      });
      recibos = [...recibos, recibo];
    }
    await _escrever(ultimo, recibos);
  }

  @override
  Future<void> apagar(Recibo recibo, {required String por}) =>
      _tirar((r) => r.id == recibo.id);

  @override
  Future<void> manterSo(Set<int> gastos) =>
      _tirar((r) => !gastos.contains(r.idGasto));

  Future<void> _tirar(bool Function(Recibo) sai) async {
    final (ultimo, recibos) = await _ler();
    final saem = recibos.where(sai).toList();
    if (saem.isEmpty) {
      return;
    }
    await _escrever(ultimo, recibos.where((r) => !sai(r)).toList());
    await _tentar('apagar', () async {
      for (final r in saem) {
        if (await _arquivo(r).exists()) {
          await _arquivo(r).delete();
        }
      }
    });
  }
}

/// Quantos megas ou quilos, para mostrar ao lado do nome.
String tamanhoDoRecibo(Recibo r) {
  final kb = r.tamanho / 1024;
  return kb < 1000 ? '${kb.ceil()} KB' : '${quantidadeBr(kb / 1024, 1)} MB';
}
