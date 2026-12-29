import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/services/parametros_repository.dart';

/// Persistência de [ParametrosOperacionais] na tabela `parametros_fazenda`
/// (uma linha só, `id_parametros = 1`; script `banco/parametros.sql`).
class ParametrosRepositoryMysql implements ParametrosRepository {
  final ConexaoMysql _banco;
  final ParametrosOperacionais _padrao;

  ParametrosRepositoryMysql(this._banco, {ParametrosOperacionais? padrao})
    : _padrao = padrao ?? parametrosPadraoFazenda();

  @override
  String get origem => 'MySQL na AWS (parametros_fazenda)';

  @override
  Future<ParametrosOperacionais> carregar() {
    return _banco.usar('ler parâmetros da fazenda', (conexao) async {
      final res = await conexao.execute(
        'SELECT tolerancia_sobredose_pct, limite_chuva_horas, fator_compra, '
        'nome_fazenda FROM parametros_fazenda WHERE id_parametros = 1',
      );
      if (res.rows.isEmpty) {
        return _padrao;
      }
      final linha = res.rows.first.assoc();
      return ParametrosOperacionais(
        toleranciaSobredosePercentual: decimal(
          linha['tolerancia_sobredose_pct'],
        ),
        limiteChuvaHoras: decimal(linha['limite_chuva_horas']),
        fatorCompra: decimal(linha['fator_compra']),
        nomeFazenda: linha['nome_fazenda'],
      );
    });
  }

  @override
  Future<void> gravar(ParametrosOperacionais parametros) async {
    await _banco.usar('gravar parâmetros da fazenda', (conexao) async {
      await conexao.execute(
        'INSERT INTO parametros_fazenda '
        '(id_parametros, tolerancia_sobredose_pct, limite_chuva_horas, '
        'fator_compra, nome_fazenda) '
        'VALUES (1, :tolerancia, :chuva, :fator, :nome) '
        'ON DUPLICATE KEY UPDATE '
        'tolerancia_sobredose_pct = VALUES(tolerancia_sobredose_pct), '
        'limite_chuva_horas = VALUES(limite_chuva_horas), '
        'fator_compra = VALUES(fator_compra), '
        'nome_fazenda = VALUES(nome_fazenda)',
        {
          'tolerancia': arredondar(parametros.toleranciaSobredosePercentual, 2),
          'chuva': arredondar(parametros.limiteChuvaHoras, 2),
          'fator': arredondar(parametros.fatorCompra, 4),
          'nome': parametros.nomeFazenda,
        },
      );
    });
  }
}

/// Escolhe MySQL quando [conexao] está aberta; senão, memória.
ParametrosRepository escolherRepositorioDeParametros(
  ConexaoMysql? conexao, {
  ParametrosOperacionais? padrao,
}) {
  return conexao == null
      ? ParametrosRepositoryMemoria(padrao)
      : ParametrosRepositoryMysql(conexao, padrao: padrao);
}
