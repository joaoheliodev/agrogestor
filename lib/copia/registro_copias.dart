import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

/// Depois de quantos dias sem cópia o painel lembra de baixar outra.
const diasParaLembrarDaCopia = 35;

/// Quando a última cópia dos dados foi baixada, e por quem.
typedef UltimaCopia = ({DateTime feitaEm, String? feitaPor, int linhas});

/// Anota cada cópia baixada, para o painel lembrar de fazer a próxima.
abstract interface class RegistroCopias {
  Future<UltimaCopia?> ultima();

  Future<void> anotar(UltimaCopia copia);
}

class RegistroCopiasMemoria implements RegistroCopias {
  UltimaCopia? _ultima;

  @override
  Future<UltimaCopia?> ultima() async => _ultima;

  @override
  Future<void> anotar(UltimaCopia copia) async => _ultima = copia;
}

/// Na tabela `copia_dados` (`banco/anos_de_uso.sql`).
class RegistroCopiasMysql implements RegistroCopias {
  final ConexaoMysql _banco;

  RegistroCopiasMysql(this._banco);

  @override
  Future<UltimaCopia?> ultima() {
    return _banco.usar('ver a última cópia dos dados', (conexao) async {
      final r = await conexao.execute(
        'SELECT feita_em, feita_por, linhas FROM copia_dados '
        'ORDER BY id_copia DESC LIMIT 1',
      );
      final linha = r.rows.firstOrNull;
      return linha == null
          ? null
          : (
              feitaEm: DateTime.parse(linha.colByName('feita_em').toString()),
              feitaPor: textoOuNulo(linha.colByName('feita_por')),
              linhas: inteiro(linha.colByName('linhas')),
            );
    });
  }

  @override
  Future<void> anotar(UltimaCopia copia) {
    return _banco.usar('anotar a cópia dos dados', (conexao) async {
      await inserirLinha(conexao, 'copia_dados', {
        'feita_em': copia.feitaEm
            .toIso8601String()
            .substring(0, 19)
            .replaceFirst('T', ' '),
        'feita_por': copia.feitaPor,
        'linhas': copia.linhas,
      });
    });
  }
}
