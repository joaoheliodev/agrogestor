/// O salário combinado de cada pessoa da equipe.
///
/// ATENÇÃO: é dado pessoal (LGPD). Fica no banco da folha, que só o dono abre,
/// com a senha de novo. Nunca vai para o endereço das páginas, para o log,
/// para o histórico nem para o celular.
library;

import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

/// O salário de uma pessoa a partir de um mês.
class Salario {
  final int pessoaId;

  /// Como a pessoa se chamava ao salvar. O número dela vem do outro banco,
  /// onde uma limpeza recomeça a contagem.
  final String nome;
  final Competencia desde;
  final double? bruto;

  /// O que cai na conta, já com os descontos da carteira.
  final double? liquido;
  final double? ganhoPorDia;
  final String por;
  final DateTime em;

  Salario({
    required this.pessoaId,
    required this.nome,
    required this.desde,
    required this.por,
    required this.em,
    double? bruto,
    double? liquido,
    double? ganhoPorDia,
  }) : bruto = _dinheiro(bruto, 'salário bruto'),
       liquido = _dinheiro(liquido, 'salário líquido'),
       ganhoPorDia = _dinheiro(ganhoPorDia, 'ganho por dia');

  static double? _dinheiro(double? valor, String campo) => cabeNaColuna(
    positivoOuNulo(valor, campo),
    campo,
    casas: 2,
    maximo: 99999999.99,
  );
}

/// O que a pessoa ganha num mês: o salário em vigor e o ganho por dia vezes os
/// [dias] que ela foi.
class GanhoDoMes {
  final Salario salario;
  final int dias;

  const GanhoDoMes(this.salario, this.dias);

  double get porDias => centesimos(salario.ganhoPorDia ?? 0) * dias / 100;

  /// `null` enquanto ninguém disse o salário bruto.
  double? get bruto => _com(salario.bruto);

  /// `null` enquanto ninguém disse o salário líquido.
  double? get liquido => _com(salario.liquido);

  double? _com(double? valor) => valor == null ? null : somar([valor, porDias]);
}

/// O salário que vale em [mes], da lista [salarios] do mais novo para o mais
/// antigo.
Salario? salarioEm(List<Salario> salarios, Competencia mes) =>
    salarios.where((s) => s.desde.compareTo(mes) <= 0).firstOrNull;

/// Onde ficam os salários.
abstract interface class SalariosRepository {
  /// Os salários da pessoa, do mais novo para o mais antigo.
  Future<List<Salario>> daPessoa(int pessoaId);

  /// Grava o salário. O do mesmo mês é trocado.
  Future<void> salvar(Salario salario);

  Future<void> remover(int pessoaId, Competencia desde);
}

/// Salários em memória, para os testes.
class SalariosRepositoryMemoria implements SalariosRepository {
  final _salarios = <(int, Competencia), Salario>{};

  @override
  Future<List<Salario>> daPessoa(int pessoaId) async => [
    for (final s in _salarios.values)
      if (s.pessoaId == pessoaId) s,
  ]..sort((a, b) => b.desde.compareTo(a.desde));

  @override
  Future<void> salvar(Salario salario) async =>
      _salarios[(salario.pessoaId, salario.desde)] = salario;

  @override
  Future<void> remover(int pessoaId, Competencia desde) async =>
      _salarios.remove((pessoaId, desde));
}

/// Falta rodar o `banco/folha.sql` de novo no banco da folha.
bool faltaATabelaDosSalarios(PersistenciaException erro) =>
    '${erro.causa}'.contains('1146');

/// Salários na tabela `folha_salario` (`banco/folha.sql`), com o usuário
/// próprio da folha.
class SalariosRepositoryMysql implements SalariosRepository {
  final ConexaoMysql _banco;

  SalariosRepositoryMysql(this._banco);

  static String _dia1(Competencia mes) => dataSql(DateTime(mes.ano, mes.mes));

  @override
  Future<List<Salario>> daPessoa(int pessoaId) =>
      _banco.usar('ler o salário', (c) async {
        final r = await c.execute(
          'SELECT * FROM folha_salario WHERE id_pessoa_equipe = :pessoa '
          'ORDER BY vale_desde DESC',
          {'pessoa': pessoaId},
        );
        return [
          for (final l in r.rows.map((l) => l.assoc()))
            Salario(
              pessoaId: inteiro(l['id_pessoa_equipe']),
              nome: l['nome'].toString(),
              desde: Competencia.de(DateTime.parse(l['vale_desde'].toString())),
              bruto: decimalOuNulo(l['salario_bruto']),
              liquido: decimalOuNulo(l['salario_liquido']),
              ganhoPorDia: decimalOuNulo(l['ganho_por_dia']),
              por: l['anotado_por'].toString(),
              em: DateTime.parse(l['anotado_em'].toString()),
            ),
        ];
      });

  @override
  Future<void> salvar(Salario salario) => _banco.usar('salvar o salário', (
    c,
  ) async {
    double? duasCasas(double? valor) =>
        valor == null ? null : arredondar(valor, 2);
    await c.execute(
      'REPLACE INTO folha_salario (id_pessoa_equipe, vale_desde, nome, '
      'salario_bruto, salario_liquido, ganho_por_dia, anotado_por, anotado_em) '
      'VALUES (:pessoa, :desde, :nome, :bruto, :liquido, :ganho, :por, :em)',
      {
        'pessoa': salario.pessoaId,
        'desde': _dia1(salario.desde),
        'nome': salario.nome,
        'bruto': duasCasas(salario.bruto),
        'liquido': duasCasas(salario.liquido),
        'ganho': duasCasas(salario.ganhoPorDia),
        'por': salario.por,
        'em': dataHoraSql(salario.em),
      },
    );
  });

  @override
  Future<void> remover(int pessoaId, Competencia desde) =>
      _banco.usar('tirar o salário', (c) async {
        await c.execute(
          'DELETE FROM folha_salario '
          'WHERE id_pessoa_equipe = :pessoa AND vale_desde = :desde',
          {'pessoa': pessoaId, 'desde': _dia1(desde)},
        );
      });
}
