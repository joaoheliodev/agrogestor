import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/balanca/balanca_repository.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';
import 'package:mysql_client_plus/exception.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Repositório MySQL da balança (`importacao_balanca`, `pesagem_balanca`,
/// `balanca_pessoa` e `balanca_talhao`).
class BalancaRepositoryMysql implements BalancaRepository {
  final ConexaoMysql _banco;

  BalancaRepositoryMysql(this._banco);

  @override
  Future<Map<PessoaNaBalanca, int>> pessoasLigadas() {
    return _banco.usar('ler quem é quem na balança', (conexao) async {
      final r = await conexao.execute(
        'SELECT codigo, nome, id_pessoa_equipe FROM balanca_pessoa',
      );
      return {
        for (final l in r.rows)
          (codigo: l.colAt(0)!, nome: l.colAt(1)!): inteiro(l.colAt(2)),
      };
    });
  }

  @override
  Future<Map<TalhaoNaBalanca, int>> talhoesLigados() {
    return _banco.usar('ler os talhões da balança', (conexao) async {
      final r = await conexao.execute(
        'SELECT usuario, nome, id_talhao FROM balanca_talhao',
      );
      return {
        for (final l in r.rows)
          (usuario: l.colAt(0)!, nome: l.colAt(1)!): inteiro(l.colAt(2)),
      };
    });
  }

  @override
  Future<void> ligar({
    Map<PessoaNaBalanca, int> pessoas = const {},
    Map<TalhaoNaBalanca, int> talhoes = const {},
  }) {
    return _banco.transacao('guardar quem é quem na balança', (t) async {
      await _ligar(t, 'balanca_pessoa (codigo, nome, id_pessoa_equipe)', [
        for (final MapEntry(key: p, value: id) in pessoas.entries)
          (p.codigo, p.nome, id),
      ], trocar: 'id_pessoa_equipe');
      await _ligar(t, 'balanca_talhao (usuario, nome, id_talhao)', [
        for (final MapEntry(key: t, value: id) in talhoes.entries)
          (t.usuario, t.nome, id),
      ], trocar: 'id_talhao');
    });
  }

  static Future<void> _ligar(
    MySQLConnection t,
    String tabelaEColunas,
    List<(String, String, int)> ligacoes, {
    required String trocar,
  }) async {
    for (final lote in emLotes(ligacoes)) {
      final valores = [
        for (final (a, b, id) in lote)
          '(${literalSql(a)}, ${literalSql(b)}, $id)',
      ];
      await t.execute(
        'INSERT INTO $tabelaEColunas VALUES ${valores.join(', ')} AS nova '
        'ON DUPLICATE KEY UPDATE $trocar = nova.$trocar',
      );
    }
  }

  @override
  Future<Map<ChaveDaPesagem, Pesagem>> jaGuardadas(
    Iterable<ChaveDaPesagem> chaves,
  ) {
    return _banco.usar('procurar pesagens guardadas', (conexao) async {
      final achadas = <ChaveDaPesagem, Pesagem>{};
      for (final lote in emLotes(chaves.toList())) {
        final procuradas = [
          for (final (:quando, :numero) in lote)
            '(${literalSql(dataHoraSql(quando))}, $numero)',
        ];
        final r = await conexao.execute(
          'SELECT * FROM pesagem_balanca '
          'WHERE (pesada_em, numero) IN (${procuradas.join(', ')})',
        );
        for (final l in r.rows) {
          final pesagem = _paraPesagem(l.assoc());
          achadas[pesagem.chave] = pesagem;
        }
      }
      return achadas;
    });
  }

  @override
  Future<void> salvar(ImportacaoBalanca importacao) {
    return _banco.usar('salvar o arquivo da balança', (conexao) {
      final desfeitaEm = importacao.desfeitaEm;
      return gravarLinha(
        conexao,
        importacao,
        tabela: 'importacao_balanca',
        colunaId: 'id_importacao_balanca',
        nomeEntidade: 'arquivo da balança',
        valores: {
          'id_operacao': importacao.operacaoId,
          'primeiro_dia': dataSql(importacao.primeiroDia),
          'ultimo_dia': dataSql(importacao.ultimoDia),
          'pesagens': importacao.soma.pesagens,
          'pessoas': importacao.soma.pessoas,
          'quilos': importacao.soma.quilos,
          'alqueires': importacao.soma.alqueires,
          'criado_por': importacao.por,
          'criado_em': dataHoraSql(importacao.quando.toUtc()),
          'desfeito_por': importacao.desfeitaPor,
          'desfeito_em': desfeitaEm == null
              ? null
              : dataHoraSql(desfeitaEm.toUtc()),
        },
      );
    });
  }

  @override
  Future<void> incluirPesagens(
    int importacaoId,
    List<PesagemGuardada> pesagens,
  ) {
    return _banco.transacao('salvar as pesagens', (t) async {
      try {
        await inserirLinhas(t, 'pesagem_balanca', [
          for (final guardada in pesagens)
            {
              'id_importacao_balanca': importacaoId,
              ..._colunasDaBalanca(guardada.pesagem),
              ..._colunasQueMudam(guardada),
            },
        ]);
      } on MySQLServerException catch (erro) {
        if (erro.errorCode == 1062) {
          throw pesagemRepetida();
        }
        rethrow;
      }
    });
  }

  static Map<String, Object?> _colunasDaBalanca(Pesagem p) => {
    'linha': p.linha,
    'pesada_em': dataHoraSql(p.quando),
    'numero': p.numero,
    'codigo_pessoa': p.codigoPessoa,
    'nome_pessoa': p.nomePessoa,
    'usuario': p.usuario,
    'nome_talhao': p.nomeTalhao,
    'bruto_kg': p.brutoKg,
    'liquido_kg': p.liquidoKg,
    'tara_kg': p.taraKg,
    'peso_alqueire_kg': p.pesoAlqueireKg,
  };

  static Map<String, Object?> _colunasQueMudam(PesagemGuardada p) => {
    'id_pessoa_equipe': p.pessoaId,
    'id_talhao': p.talhaoId,
    'peso_na_conta_kg': p.pesoAlqueireKg,
    'alqueires': p.alqueires,
    'id_servico': p.servicoId,
    'motivo': p.motivo,
    'mudada_por': p.mudadaPor,
  };

  @override
  Future<void> mudarPesagens(List<PesagemGuardada> mudadas) {
    // Quase sempre muitas mudam para a mesma coisa: vão num comando só.
    final iguais = <String, List<PesagemGuardada>>{};
    for (final p in mudadas) {
      iguais.putIfAbsent(conteudoDaLinha(_colunasQueMudam(p)), () => []).add(p);
    }
    return _banco.transacao('mudar as pesagens', (t) async {
      for (final grupo in iguais.values) {
        final valores = _colunasQueMudam(grupo.first);
        final trocar = [for (final c in valores.keys) '$c = :$c'].join(', ');
        for (final lote in emLotes(grupo)) {
          await t.execute(
            'UPDATE pesagem_balanca SET $trocar '
            'WHERE id_pesagem_balanca IN (${lote.map((p) => p.id).join(', ')})',
            valores,
          );
        }
      }
    });
  }

  @override
  Future<void> apagarPesagens(int importacaoId) {
    return _banco.usar('apagar as pesagens', (conexao) {
      return conexao.execute(
        'DELETE FROM pesagem_balanca WHERE id_importacao_balanca = :id',
        {'id': importacaoId},
      );
    });
  }

  @override
  Future<List<ImportacaoBalanca>> importacoes({
    required int limite,
    int pular = 0,
  }) {
    return _banco.usar('listar os arquivos da balança', (conexao) async {
      final r = await conexao.execute(
        'SELECT * FROM importacao_balanca '
        'ORDER BY id_importacao_balanca DESC LIMIT $limite OFFSET $pular',
      );
      return [for (final l in r.rows) _paraImportacao(l.assoc())];
    });
  }

  @override
  Future<int> contarImportacoes() {
    return _banco.usar('contar os arquivos da balança', (conexao) async {
      final r = await conexao.execute(
        'SELECT COUNT(*) FROM importacao_balanca',
      );
      return inteiro(r.rows.first.colAt(0));
    });
  }

  @override
  Future<ImportacaoBalanca?> buscar(int id) {
    return _banco.usar('buscar o arquivo da balança', (conexao) async {
      final r = await conexao.execute(
        'SELECT * FROM importacao_balanca WHERE id_importacao_balanca = :id',
        {'id': id},
      );
      return r.rows.isEmpty ? null : _paraImportacao(r.rows.first.assoc());
    });
  }

  @override
  Future<List<PesagemGuardada>> pesagens(int importacaoId) {
    return _banco.usar('ler as pesagens', (conexao) async {
      final r = await conexao.execute(
        'SELECT * FROM pesagem_balanca WHERE id_importacao_balanca = :id '
        'ORDER BY pesada_em, numero',
        {'id': importacaoId},
      );
      return [for (final l in r.rows) _paraGuardada(l.assoc())];
    });
  }

  static ImportacaoBalanca _paraImportacao(Map<String, dynamic> l) =>
      ImportacaoBalanca(
        id: inteiro(l['id_importacao_balanca']),
        operacaoId: _inteiroOuNulo(l['id_operacao']),
        primeiroDia: DateTime.parse('${l['primeiro_dia']}'),
        ultimoDia: DateTime.parse('${l['ultimo_dia']}'),
        soma: (
          pesagens: inteiro(l['pesagens']),
          pessoas: inteiro(l['pessoas']),
          quilos: decimal(l['quilos']),
          alqueires: decimal(l['alqueires']),
        ),
        por: '${l['criado_por']}',
        quando: DateTime.parse('${l['criado_em']}Z'),
        desfeitaPor: textoOuNulo(l['desfeito_por']),
        desfeitaEm: l['desfeito_em'] == null
            ? null
            : DateTime.parse('${l['desfeito_em']}Z'),
      );

  static PesagemGuardada _paraGuardada(Map<String, dynamic> l) =>
      PesagemGuardada(
        id: inteiro(l['id_pesagem_balanca']),
        pesagem: _paraPesagem(l),
        pesoAlqueireKg: decimal(l['peso_na_conta_kg']),
        alqueires: decimal(l['alqueires']),
        pessoaId: inteiro(l['id_pessoa_equipe']),
        talhaoId: _inteiroOuNulo(l['id_talhao']),
        naConta: l['id_servico'] != null,
        servicoId: _inteiroOuNulo(l['id_servico']),
        motivo: textoOuNulo(l['motivo']),
        mudadaPor: textoOuNulo(l['mudada_por']),
      );

  static Pesagem _paraPesagem(Map<String, dynamic> l) => Pesagem(
    linha: inteiro(l['linha']),
    quando: DateTime.parse('${l['pesada_em']}'),
    numero: inteiro(l['numero']),
    codigoPessoa: '${l['codigo_pessoa']}',
    nomePessoa: '${l['nome_pessoa']}',
    usuario: '${l['usuario']}',
    nomeTalhao: '${l['nome_talhao']}',
    brutoKg: decimal(l['bruto_kg']),
    liquidoKg: decimal(l['liquido_kg']),
    taraKg: decimal(l['tara_kg']),
    pesoAlqueireKg: decimal(l['peso_alqueire_kg']),
  );

  static int? _inteiroOuNulo(Object? valor) =>
      valor == null ? null : inteiro(valor);
}
