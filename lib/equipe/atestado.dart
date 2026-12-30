import 'dart:convert';
import 'dart:typed_data';

import 'package:caderno_fazenda/despesas/recibos.dart' show FormatoRecibo;
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/arquivo_no_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';

/// Um atestado médico: os dias que ele cobre e, se mandaram, a foto ou o PDF
/// do papel.
///
/// É dado de saúde (LGPD): aparece só no perfil da pessoa, no painel do
/// escritório. Não vai para o celular, para o endereço das páginas nem para o
/// histórico.
class Atestado extends Entidade {
  /// Mais dias que isto é quase sempre o ano errado.
  static const maximoDeDias = 400;

  final int pessoaId;
  final DateTime de;
  final DateTime ate;
  final String? observacao;

  /// O formato do papel, ou null quando só anotaram os dias.
  final FormatoRecibo? papel;

  /// Falso quando os dados voltaram de uma cópia, que não leva as fotos.
  final bool temPapel;
  final String por;
  final DateTime em;

  Atestado({
    required this.pessoaId,
    required this.de,
    required this.ate,
    required this.por,
    required this.em,
    String? observacao,
    this.papel,
    this.temPapel = true,
    super.id,
  }) : observacao = dentroDoLimite(
         textoOpcional(observacao),
         'observação do atestado',
         255,
       ) {
    if (ate.isBefore(de)) {
      throw DadoInvalidoException(
        'atestado',
        'o último dia não pode ser antes do primeiro',
      );
    }
    if (dias > maximoDeDias) {
      throw DadoInvalidoException('atestado', 'confira os dias: são $dias');
    }
  }

  /// Quantos dias seguidos ele cobre, contando domingo e feriado.
  int get dias =>
      DateTime.utc(
        ate.year,
        ate.month,
        ate.day,
      ).difference(DateTime.utc(de.year, de.month, de.day)).inDays +
      1;

  bool cobre(DateTime dia) => !dia.isBefore(de) && !dia.isAfter(ate);
}

/// Onde ficam os atestados.
abstract interface class AtestadoRepository {
  /// Os que cobrem algum dia entre [de] e [ate], do mais novo para o mais
  /// antigo. Sem datas, todos.
  Future<List<Atestado>> listar({int? pessoaId, DateTime? de, DateTime? ate});

  Future<Atestado?> buscarPorId(int id);

  /// Guarda um atestado novo e, se houver, o [conteudo] do papel.
  Future<void> guardar(Atestado atestado, {Uint8List? conteudo});

  Future<void> remover(Atestado atestado, {required String por});

  /// A foto ou o PDF. Null se não mandaram, ou se os dados voltaram de uma
  /// cópia de segurança.
  Future<Uint8List?> papel(Atestado atestado);
}

/// Atestados em memória, para a demonstração e os testes.
class AtestadoRepositoryMemoria implements AtestadoRepository {
  final _atestados = <int, Atestado>{};
  final _papeis = <int, Uint8List>{};
  var _ultimo = 0;

  @override
  Future<List<Atestado>> listar({
    int? pessoaId,
    DateTime? de,
    DateTime? ate,
  }) async =>
      [
        for (final a in _atestados.values)
          if ((pessoaId == null || a.pessoaId == pessoaId) &&
              (de == null || !a.ate.isBefore(de)) &&
              (ate == null || !a.de.isAfter(ate)))
            a,
      ]..sort((a, b) {
        final porDia = b.de.compareTo(a.de);
        return porDia != 0 ? porDia : b.id!.compareTo(a.id!);
      });

  @override
  Future<Atestado?> buscarPorId(int id) async => _atestados[id];

  @override
  Future<void> guardar(Atestado atestado, {Uint8List? conteudo}) async {
    atestado.definirId(++_ultimo);
    _atestados[_ultimo] = atestado;
    if (conteudo != null) {
      _papeis[_ultimo] = conteudo;
    }
  }

  @override
  Future<void> remover(Atestado atestado, {required String por}) async {
    _atestados.remove(atestado.id);
    _papeis.remove(atestado.id);
  }

  @override
  Future<Uint8List?> papel(Atestado atestado) async => _papeis[atestado.id];
}

/// Atestados nas tabelas `atestado` e `atestado_conteudo`
/// (`banco/equipe_perfil.sql`).
class AtestadoRepositoryMysql implements AtestadoRepository {
  final ConexaoMysql _banco;

  AtestadoRepositoryMysql(this._banco);

  static Atestado _atestado(Map<String, Object?> l) => Atestado(
    id: inteiro(l['id_atestado']),
    pessoaId: inteiro(l['id_pessoa_equipe']),
    de: DateTime.parse(l['de'].toString()),
    ate: DateTime.parse(l['ate'].toString()),
    observacao: textoOuNulo(l['observacao']),
    papel: l['papel_tipo'] == null
        ? null
        : FormatoRecibo.doMime(l['papel_tipo'].toString()),
    temPapel: inteiro(l['tem_papel']) == 1,
    por: l['anotado_por'].toString(),
    em: DateTime.parse(l['anotado_em'].toString()),
  );

  Future<List<Atestado>> _ler(List<String> condicoes) =>
      _banco.usar('ler atestados', (c) async {
        final r = await c.execute(
          'SELECT a.*, c.id_atestado IS NOT NULL AS tem_papel '
          'FROM atestado a LEFT JOIN atestado_conteudo c '
          'ON c.id_atestado = a.id_atestado '
          '${condicoes.isEmpty ? '' : 'WHERE ${condicoes.join(' AND ')} '}'
          'ORDER BY a.de DESC, a.id_atestado DESC',
        );
        return [for (final l in r.rows) _atestado(l.assoc())];
      });

  @override
  Future<List<Atestado>> listar({int? pessoaId, DateTime? de, DateTime? ate}) =>
      _ler([
        if (pessoaId != null) 'a.id_pessoa_equipe = $pessoaId',
        if (de != null) "a.ate >= '${dataSql(de)}'",
        if (ate != null) "a.de <= '${dataSql(ate)}'",
      ]);

  @override
  Future<Atestado?> buscarPorId(int id) async =>
      (await _ler(['a.id_atestado = $id'])).firstOrNull;

  @override
  Future<void> guardar(Atestado atestado, {Uint8List? conteudo}) async {
    final id = await _banco.transacao('guardar o atestado', (t) async {
      final novo = await inserirLinha(t, 'atestado', {
        'id_pessoa_equipe': atestado.pessoaId,
        'de': dataSql(atestado.de),
        'ate': dataSql(atestado.ate),
        'observacao': atestado.observacao,
        'papel_tipo': atestado.papel?.mime,
        'anotado_por': atestado.por,
        'anotado_em': dataHoraSql(atestado.em),
      });
      if (conteudo != null) {
        await t.execute(
          'INSERT INTO atestado_conteudo (id_atestado, conteudo) '
          "VALUES ($novo, FROM_BASE64('${base64.encode(conteudo)}'))",
        );
      }
      return novo;
    });
    atestado.definirId(id);
  }

  @override
  Future<void> remover(Atestado atestado, {required String por}) =>
      _banco.transacao('tirar o atestado', (t) async {
        final r = await t.execute(
          'DELETE FROM atestado WHERE id_atestado = :id',
          {'id': atestado.id},
        );
        if (r.affectedRows > BigInt.zero) {
          // O histórico não se apaga: nele fica só quem tirou, sem os dias
          // nem a observação.
          await anotarNoHistorico(
            t,
            tabela: 'atestado',
            id: atestado.id!,
            acao: 'DELETE',
            dados: {'id_pessoa_equipe': atestado.pessoaId},
            por: por,
          );
        }
      });

  @override
  Future<Uint8List?> papel(Atestado atestado) => lerArquivoNoBanco(
    _banco,
    tabela: 'atestado_conteudo',
    chave: 'id_atestado',
    id: atestado.id!,
  );
}
