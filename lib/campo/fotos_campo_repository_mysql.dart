import 'dart:convert';
import 'dart:typed_data';

import 'package:caderno_fazenda/campo/fotos_campo.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:mysql_client_plus/exception.dart';

/// Fotos dos lançamentos do celular nas tabelas `lancamento_campo_foto` e
/// `lancamento_campo_foto_conteudo` (`banco/fotos_campo.sql`).
class FotosCampoRepositoryMysql implements FotosCampoRepository {
  final ConexaoMysql _banco;

  FotosCampoRepositoryMysql(this._banco);

  /// Mesmo tamanho de pedaço usado em `RecibosRepositoryMysql`: evita que o
  /// driver refaça o buffer inteiro ao ler fotos grandes de uma vez.
  static const _pedaco = 16 * 1024;

  static const _selectBase =
      'SELECT f.id_lancamento_campo_foto, f.id_lancamento_campo, f.codigo, '
      'f.formato, f.tamanho, f.recebida_em, '
      'c.id_lancamento_campo_foto IS NOT NULL AS tem_conteudo '
      'FROM lancamento_campo_foto f '
      'LEFT JOIN lancamento_campo_foto_conteudo c '
      'ON c.id_lancamento_campo_foto = f.id_lancamento_campo_foto ';

  @override
  Future<FotoCampo?> buscarPorId(int id) {
    return _banco.usar('buscar foto do celular', (conexao) async {
      final r = await conexao.execute(
        '$_selectBase WHERE f.id_lancamento_campo_foto = :id',
        {'id': id},
      );
      return r.rows.isEmpty ? null : _paraFoto(r.rows.first.assoc());
    });
  }

  @override
  Future<FotoCampo?> buscarPorCodigo(String codigo) {
    final limpo = codigo.trim();
    if (limpo.isEmpty || limpo.length > 64) {
      return Future.value(null);
    }
    return _banco.usar('buscar foto do celular', (conexao) async {
      final r = await conexao.execute('$_selectBase WHERE f.codigo = :codigo', {
        'codigo': limpo,
      });
      return r.rows.isEmpty ? null : _paraFoto(r.rows.first.assoc());
    });
  }

  @override
  Future<Map<int, List<FotoCampo>>> listarPorLancamentos(
    Iterable<int> lancamentoIds,
  ) {
    final ids = lancamentoIds.toSet().toList();
    if (ids.isEmpty) {
      return Future.value(const {});
    }
    final listaIn = ids.join(', ');
    return _banco.usar('listar fotos do celular', (conexao) async {
      final r = await conexao.execute(
        '$_selectBase WHERE f.id_lancamento_campo IN ($listaIn) '
        'ORDER BY f.id_lancamento_campo, f.id_lancamento_campo_foto',
      );
      final mapa = <int, List<FotoCampo>>{};
      for (final linha in r.rows) {
        final foto = _paraFoto(linha.assoc());
        mapa.putIfAbsent(foto.lancamentoId, () => <FotoCampo>[]).add(foto);
      }
      return mapa;
    });
  }

  @override
  Future<FotoCampo?> gravarConteudo({
    required String codigo,
    required int usuarioId,
    required Uint8List bytes,
    DateTime? agora,
  }) {
    final limpo = codigo.trim();
    if (limpo.isEmpty || limpo.length > 64) {
      return Future.value(null);
    }
    return _banco.usar(
      'gravar foto do celular',
      (conexao) => conexao.transactional((t) async {
        // INNER JOIN para o FOR UPDATE não esbarrar no lado opcional de LEFT JOIN.
        final r = await t.execute(
          'SELECT f.id_lancamento_campo_foto, f.id_lancamento_campo, f.codigo, '
          'f.formato, f.tamanho, f.recebida_em, l.id_usuario_campo '
          'FROM lancamento_campo_foto f '
          'JOIN lancamento_campo l '
          'ON l.id_lancamento_campo = f.id_lancamento_campo '
          'WHERE f.codigo = :codigo FOR UPDATE',
          {'codigo': limpo},
        );
        if (r.rows.isEmpty) {
          return null;
        }
        final linha = r.rows.first.assoc();
        if (inteiro(linha['id_usuario_campo']) != usuarioId) {
          return null;
        }
        final id = inteiro(linha['id_lancamento_campo_foto']);
        if (linha['recebida_em'] != null) {
          final tem = await t.execute(
            'SELECT 1 FROM lancamento_campo_foto_conteudo '
            'WHERE id_lancamento_campo_foto = :id',
            {'id': id},
          );
          return _paraFoto({
            ...linha,
            'tem_conteudo': tem.rows.isEmpty ? 0 : 1,
          });
        }

        final formato = validarBytesFotoCampo(bytes);
        final quando = (agora ?? DateTime.now()).toUtc();
        try {
          await t.execute(
            'INSERT INTO lancamento_campo_foto_conteudo '
            '(id_lancamento_campo_foto, conteudo) '
            "VALUES ($id, FROM_BASE64('${base64.encode(bytes)}'))",
          );
        } on MySQLServerException catch (erro) {
          if (erro.errorCode == 1062) {
            throw DadoInvalidoException('foto', 'esta foto já foi enviada');
          }
          if (const {1216, 1217, 1452}.contains(erro.errorCode)) {
            throw DadoInvalidoException(
              'foto',
              'não foi possível ligar a foto ao lançamento',
            );
          }
          rethrow;
        }
        await t.execute(
          'UPDATE lancamento_campo_foto '
          'SET formato = :formato, tamanho = :tamanho, recebida_em = :em '
          'WHERE id_lancamento_campo_foto = :id',
          {
            'formato': formato.mime,
            'tamanho': bytes.length,
            'em': dataHoraSql(quando),
            'id': id,
          },
        );
        return FotoCampo(
          id: id,
          lancamentoId: inteiro(linha['id_lancamento_campo']),
          codigo: linha['codigo'].toString(),
          formato: formato,
          tamanho: bytes.length,
          recebidaEm: quando,
          temConteudo: true,
        );
      }),
    );
  }

  @override
  Future<Uint8List?> lerConteudo(int id) async {
    final tamanho = await _banco.usar('ler tamanho da foto', (conexao) async {
      final r = await conexao.execute(
        'SELECT OCTET_LENGTH(conteudo) FROM lancamento_campo_foto_conteudo '
        'WHERE id_lancamento_campo_foto = :id',
        {'id': id},
      );
      final valor = r.rows.firstOrNull?.colAt(0);
      return valor == null ? null : inteiro(valor);
    });
    if (tamanho == null || tamanho <= 0) {
      return null;
    }
    final bytes = BytesBuilder(copy: false);
    while (bytes.length < tamanho) {
      final pedaco = await _banco.usar('ler foto do celular', (conexao) async {
        final r = await conexao.execute(
          'SELECT SUBSTRING(conteudo, ${bytes.length + 1}, $_pedaco) '
          'FROM lancamento_campo_foto_conteudo '
          'WHERE id_lancamento_campo_foto = :id',
          {'id': id},
        );
        return r.rows.firstOrNull?.colAt(0) as Uint8List?;
      });
      if (pedaco == null || pedaco.isEmpty) {
        return null;
      }
      bytes.add(pedaco);
    }
    return bytes.takeBytes();
  }

  static FotoCampo _paraFoto(Map<String, Object?> l) {
    final mime = textoOuNulo(l['formato']);
    final tamanho = l['tamanho'];
    final recebida = l['recebida_em'];
    return FotoCampo(
      id: inteiro(l['id_lancamento_campo_foto']),
      lancamentoId: inteiro(l['id_lancamento_campo']),
      codigo: l['codigo'].toString(),
      formato: mime == null ? null : FormatoRecibo.doMime(mime),
      tamanho: tamanho == null ? null : inteiro(tamanho),
      recebidaEm: recebida == null
          ? null
          : _parseDataHoraUtc(recebida.toString()),
      temConteudo: inteiro(l['tem_conteudo']) == 1,
    );
  }

  static DateTime _parseDataHoraUtc(String texto) {
    final s = texto.trim().replaceFirst(' ', 'T');
    final temFuso =
        s.endsWith('Z') ||
        s.endsWith('z') ||
        RegExp(r'[+-]\d{2}:\d{2}$').hasMatch(s);
    return DateTime.parse(temFuso ? s : '${s}Z').toUtc();
  }
}
