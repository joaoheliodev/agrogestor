import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';

/// O que o escritório marcou à mão no dia de uma pessoa.
enum Presenca {
  foi('foi', 'Foi'),
  faltou('faltou', 'Faltou');

  /// Texto gravado no banco e nos formulários.
  final String codigo;
  final String texto;

  const Presenca(this.codigo, this.texto);

  /// Lança [DadoInvalidoException] se [codigo] não for uma das duas.
  static Presenca deCodigo(String codigo) =>
      values.where((p) => p.codigo == codigo).firstOrNull ??
      (throw DadoInvalidoException('dia', 'marque "Foi" ou "Faltou"'));
}

/// Uma marca feita à mão: a pessoa foi, ou faltou, no [dia].
class MarcaDePresenca {
  final int pessoaId;
  final DateTime dia;
  final Presenca presenca;
  final String por;
  final DateTime em;

  const MarcaDePresenca({
    required this.pessoaId,
    required this.dia,
    required this.presenca,
    required this.por,
    required this.em,
  });
}

/// Um dia de uma pessoa, para marcar.
typedef DiaDeAlguem = ({int pessoaId, DateTime dia});

/// Onde ficam as marcas de quem foi e de quem faltou.
///
/// Quem está num serviço aprovado do dia já conta como quem foi, sem marca
/// nenhuma aqui (ver `lib/equipe/dias_da_pessoa.dart`).
abstract interface class PresencaRepository {
  /// As marcas de [de] até [ate], de todos ou só da [pessoaId].
  Future<List<MarcaDePresenca>> listar({
    required DateTime de,
    required DateTime ate,
    int? pessoaId,
  });

  /// Troca as [marcas], todas ou nenhuma. `null` tira a marca do dia.
  Future<void> marcar(
    Map<DiaDeAlguem, Presenca?> marcas, {
    required String por,
    required DateTime em,
  });
}

/// Marcas em memória, para a demonstração e os testes.
class PresencaRepositoryMemoria implements PresencaRepository {
  final _marcas = <DiaDeAlguem, MarcaDePresenca>{};

  @override
  Future<List<MarcaDePresenca>> listar({
    required DateTime de,
    required DateTime ate,
    int? pessoaId,
  }) async => [
    for (final m in _marcas.values)
      if (!m.dia.isBefore(de) &&
          !m.dia.isAfter(ate) &&
          (pessoaId == null || m.pessoaId == pessoaId))
        m,
  ]..sort((a, b) => a.dia.compareTo(b.dia));

  @override
  Future<void> marcar(
    Map<DiaDeAlguem, Presenca?> marcas, {
    required String por,
    required DateTime em,
  }) async {
    for (final MapEntry(key: onde, value: presenca) in marcas.entries) {
      if (presenca == null) {
        _marcas.remove(onde);
      } else {
        _marcas[onde] = MarcaDePresenca(
          pessoaId: onde.pessoaId,
          dia: onde.dia,
          presenca: presenca,
          por: por,
          em: em,
        );
      }
    }
  }
}

/// Marcas na tabela `presenca` (`banco/equipe_perfil.sql`).
class PresencaRepositoryMysql implements PresencaRepository {
  final ConexaoMysql _banco;

  PresencaRepositoryMysql(this._banco);

  @override
  Future<List<MarcaDePresenca>> listar({
    required DateTime de,
    required DateTime ate,
    int? pessoaId,
  }) => _banco.usar('ler quem foi e quem faltou', (c) async {
    final r = await c.execute(
      "SELECT * FROM presenca WHERE dia BETWEEN '${dataSql(de)}' "
      "AND '${dataSql(ate)}' "
      '${pessoaId == null ? '' : 'AND id_pessoa_equipe = $pessoaId '}'
      'ORDER BY dia, id_pessoa_equipe',
    );
    return [
      for (final l in r.rows.map((l) => l.assoc()))
        MarcaDePresenca(
          pessoaId: inteiro(l['id_pessoa_equipe']),
          dia: DateTime.parse(l['dia'].toString()),
          presenca: Presenca.deCodigo(l['situacao'].toString()),
          por: l['anotado_por'].toString(),
          em: DateTime.parse(l['anotado_em'].toString()),
        ),
    ];
  });

  @override
  Future<void> marcar(
    Map<DiaDeAlguem, Presenca?> marcas, {
    required String por,
    required DateTime em,
  }) => _banco.transacao('marcar quem foi e quem faltou', (t) async {
    // Tirar e pôr de novo, em lotes: um comando por pessoa levaria segundos
    // do computador da fazenda até a AWS.
    for (final lote in emLotes(marcas.keys.toList())) {
      final quais = [
        for (final (:pessoaId, :dia) in lote) "($pessoaId, '${dataSql(dia)}')",
      ];
      await t.execute(
        'DELETE FROM presenca '
        'WHERE (id_pessoa_equipe, dia) IN (${quais.join(', ')})',
      );
    }
    await inserirLinhas(t, 'presenca', [
      for (final MapEntry(key: onde, value: presenca) in marcas.entries)
        if (presenca != null)
          {
            'id_pessoa_equipe': onde.pessoaId,
            'dia': dataSql(onde.dia),
            'situacao': presenca.codigo,
            'anotado_por': por,
            'anotado_em': dataHoraSql(em),
          },
    ]);
  });
}
