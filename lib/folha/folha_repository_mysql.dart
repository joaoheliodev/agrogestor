import 'dart:io';

import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/consultas_folha.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/folha/salarios.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/gravar_diferenca.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Nome padrão do banco (schema) da folha, separado do `caderno_fazenda`.
const String bancoPadraoDaFolha = 'fazenda_folha';

/// A folha nas tabelas de `banco/folha.sql`, no banco `fazenda_folha`.
///
/// A conexão é aberta com o usuário próprio da folha (`DB_FOLHA_USER`), não
/// com o do aplicativo: assim quem usa o Caderno com o usuário comum não lê
/// salário. Ver [abrirRepositorioDaFolha].
class FolhaRepositoryMysql implements FolhaRepository {
  final ConexaoMysql _banco;

  @override
  final SalariosRepository salarios;

  FolhaRepositoryMysql(this._banco)
    : salarios = SalariosRepositoryMysql(_banco);

  @override
  String get origem => 'MySQL na AWS (banco da folha, usuário próprio)';

  static Competencia _mes(Object? valor) =>
      Competencia.de(DateTime.parse(valor.toString()));

  static String _sqlMes(Competencia m) => dataSql(DateTime(m.ano, m.mes));

  @override
  Future<DadosFolha> carregar() {
    return _banco.usar('ler a folha', (conexao) async {
      final guias = await conexao.execute(
        'SELECT * FROM folha_guia_mes ORDER BY mes_referencia',
      );
      return DadosFolha(
        lancamentos: [for (final l in await _lancamentos(conexao)) l.linha],
        guias: [
          for (final g in guias.rows.map((r) => r.assoc()))
            GuiasDoMes(
              mes: _mes(g['mes_referencia']),
              guiaInss: decimal(g['guia_inss']),
              fgtsMes: decimal(g['fgts_mes']),
              fgtsRescisorio: decimal(g['fgts_rescisorio']),
              holerite: textoOuNulo(g['holerite']) ?? '',
            ),
        ],
        ocorrencias: [for (final o in await _ocorrencias(conexao)) o.linha],
      );
    });
  }

  static Future<List<LinhaGravada<LancamentoFolha>>> _lancamentos(
    MySQLConnection conexao,
  ) async {
    final resultado = await conexao.execute(
      'SELECT f.nome, f.codigo, l.* FROM folha_lancamento l '
      'JOIN folha_funcionario f '
      'ON f.id_folha_funcionario = l.id_folha_funcionario '
      'ORDER BY l.mes_referencia, f.nome',
    );
    return [
      for (final l in resultado.rows.map((r) => r.assoc()))
        (
          id: inteiro(l['id_folha_lancamento']),
          linha: LancamentoFolha(
            mes: _mes(l['mes_referencia']),
            codigo: textoOuNulo(l['codigo']) ?? '',
            funcionario: l['nome'].toString(),
            cargo: textoOuNulo(l['cargo']) ?? '',
            vinculo: textoOuNulo(l['vinculo']) ?? '',
            situacao: textoOuNulo(l['situacao']) ?? '',
            salarioBase: decimal(l['salario_base']),
            proventos: decimal(l['proventos']),
            afastamentoInss: decimal(l['afastamento_inss']),
            adiantamentoSalarial: decimal(l['adiantamento_salarial']),
            adiantamentoFerias: decimal(l['adiantamento_ferias']),
            inssDescontado: decimal(l['inss_descontado']),
            faltasValor: decimal(l['faltas_valor']),
            diasFalta: inteiro(l['dias_falta']),
            totalDescontos: decimal(l['total_descontos']),
            liquido: decimal(l['liquido']),
            rescisao: decimal(l['rescisao']),
            fgts: decimal(l['fgts']),
            ocorrencia: textoOuNulo(l['ocorrencia']) ?? '',
            holerite: textoOuNulo(l['holerite']) ?? '',
          ),
        ),
    ];
  }

  static Future<List<LinhaGravada<OcorrenciaFolha>>> _ocorrencias(
    MySQLConnection conexao,
  ) async {
    final resultado = await conexao.execute(
      'SELECT * FROM folha_ocorrencia '
      'ORDER BY mes_referencia, id_folha_ocorrencia',
    );
    return [
      for (final o in resultado.rows.map((r) => r.assoc()))
        (
          id: inteiro(o['id_folha_ocorrencia']),
          linha: OcorrenciaFolha(
            mes: _mes(o['mes_referencia']),
            funcionario: o['funcionario'].toString(),
            texto: o['texto'].toString(),
          ),
        ),
    ];
  }

  @override
  Future<void> gravar(DadosFolha dados) {
    final repetidos = ligacoesDaFolhaQueFaltam(dados);
    if (repetidos.isNotEmpty) {
      throw DadoInvalidoException(
        'folha',
        'cada funcionário só pode aparecer uma vez em cada mês, e as guias '
            'uma vez por mês. Repetido: ${repetidos.take(5).join('; ')}'
            '${repetidos.length > 5 ? ' (e mais ${repetidos.length - 5})' : ''}',
      );
    }
    return _banco.usar('gravar a folha', (conexao) async {
      await conexao.transactional((t) => _gravarDiferenca(t, dados));
    });
  }

  /// Deixa o banco igual a [dados] sem tocar nos meses que não mudaram.
  static Future<void> _gravarDiferenca(
    MySQLConnection t,
    DadosFolha dados,
  ) async {
    final funcionariosAntes = await t.execute(
      'SELECT id_folha_funcionario, nome, codigo FROM folha_funcionario',
    );
    final lancamentosAntes = await _lancamentos(t);
    // O cadastro sai da própria folha: a primeira linha de cada pessoa.
    final pessoas = <String, _Funcionario>{};
    for (final l in dados.lancamentos) {
      pessoas.putIfAbsent(
        l.chaveFuncionario,
        () => (nome: l.funcionario, codigo: l.codigo),
      );
    }
    final funcionarios = Diferenca<_Funcionario>(
      noBanco: [
        for (final f in funcionariosAntes.rows.map((r) => r.assoc()))
          (
            id: inteiro(f['id_folha_funcionario']),
            linha: (nome: f['nome'].toString(), codigo: f['codigo'].toString()),
          ),
      ],
      nova: pessoas.values,
      chave: (f) => chaveDoFuncionario(f.nome),
      conteudo: (f) => f,
    );
    final lancamentos = Diferenca(
      noBanco: lancamentosAntes,
      nova: dados.lancamentos,
      chave: (l) => (l.chaveFuncionario, l.mes),
      conteudo: (l) => (l.chaveFuncionario, conteudoDaLinha(_colunas(l))),
    );
    final ocorrencias = Diferenca(
      noBanco: await _ocorrencias(t),
      nova: dados.ocorrencias,
      chave: (o) => (o.mes, o.funcionario, o.texto),
      conteudo: (o) => (o.mes, o.funcionario, o.texto),
    );

    // O lançamento depende do funcionário: apaga primeiro o lançamento e
    // grava primeiro o funcionário.
    await apagarLinhas(
      t,
      'folha_lancamento',
      'id_folha_lancamento',
      lancamentos.apagar,
    );
    await apagarLinhas(
      t,
      'folha_ocorrencia',
      'id_folha_ocorrencia',
      ocorrencias.apagar,
    );
    await apagarLinhas(
      t,
      'folha_funcionario',
      'id_folha_funcionario',
      funcionarios.apagar,
    );

    final ids = {
      for (final f in funcionariosAntes.rows.map((r) => r.assoc()))
        chaveDoFuncionario('${f['nome']}'): inteiro(f['id_folha_funcionario']),
    };
    for (final f in funcionarios.alterar) {
      await atualizarLinha(
        t,
        'folha_funcionario',
        'id_folha_funcionario',
        f.id,
        {'nome': f.linha.nome, 'codigo': f.linha.codigo},
        entidade: 'funcionário',
      );
    }
    final novos = await inserirLinhas(t, 'folha_funcionario', [
      for (final f in funcionarios.inserir)
        {'nome': f.nome, 'codigo': f.codigo},
    ]);
    for (final (i, f) in funcionarios.inserir.indexed) {
      ids[chaveDoFuncionario(f.nome)] = novos[i];
    }

    for (final l in lancamentos.alterar) {
      await atualizarLinha(
        t,
        'folha_lancamento',
        'id_folha_lancamento',
        l.id,
        _colunas(l.linha),
        entidade: 'lançamento da folha',
      );
    }
    await inserirLinhas(t, 'folha_lancamento', [
      for (final l in lancamentos.inserir)
        {'id_folha_funcionario': ids[l.chaveFuncionario], ..._colunas(l)},
    ]);
    await inserirLinhas(t, 'folha_ocorrencia', [
      for (final o in ocorrencias.inserir)
        {
          'mes_referencia': _sqlMes(o.mes),
          'funcionario': o.funcionario,
          'texto': o.texto,
        },
    ]);

    // São doze linhas por ano: trocar todas é mais simples que comparar.
    await t.execute('DELETE FROM folha_guia_mes');
    await inserirLinhas(t, 'folha_guia_mes', [
      for (final g in dados.guias)
        {
          'mes_referencia': _sqlMes(g.mes),
          'guia_inss': arredondar(g.guiaInss, 2),
          'fgts_mes': arredondar(g.fgtsMes, 2),
          'fgts_rescisorio': arredondar(g.fgtsRescisorio, 2),
          'holerite': g.holerite,
        },
    ]);
  }

  static Map<String, Object?> _colunas(LancamentoFolha l) => {
    'mes_referencia': _sqlMes(l.mes),
    'cargo': l.cargo,
    'vinculo': l.vinculo,
    'situacao': l.situacao,
    'salario_base': arredondar(l.salarioBase, 2),
    'proventos': arredondar(l.proventos, 2),
    'afastamento_inss': arredondar(l.afastamentoInss, 2),
    'adiantamento_salarial': arredondar(l.adiantamentoSalarial, 2),
    'adiantamento_ferias': arredondar(l.adiantamentoFerias, 2),
    'inss_descontado': arredondar(l.inssDescontado, 2),
    'faltas_valor': arredondar(l.faltasValor, 2),
    'dias_falta': l.diasFalta,
    'total_descontos': arredondar(l.totalDescontos, 2),
    'liquido': arredondar(l.liquido, 2),
    'rescisao': arredondar(l.rescisao, 2),
    'fgts': arredondar(l.fgts, 2),
    'ocorrencia': l.ocorrencia,
    'holerite': l.holerite,
  };
}

typedef _Funcionario = ({String nome, String codigo});

/// O repositório da folha escolhido ao abrir o programa, com o aviso para
/// mostrar e a conexão própria (para fechar no fim).
class InicioFolha {
  final FolhaRepository repositorio;
  final String aviso;
  final ConexaoMysql? conexao;

  const InicioFolha(this.repositorio, this.aviso, [this.conexao]);
}

/// As variáveis do `.env` (ou do ambiente) da folha:
/// `DB_FOLHA_USER`, `DB_FOLHA_PASSWORD` e, opcional, `DB_FOLHA_NAME`.
Map<String, String> _variaveis(Map<String, String>? ambiente) {
  if (ambiente != null) {
    return {
      for (final e in ambiente.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value,
    };
  }
  final mapa = <String, String>{};
  for (final candidato in const ['.env.local', '.env']) {
    final arquivo = File(candidato);
    if (arquivo.existsSync()) {
      mapa.addAll(lerArquivoEnv(arquivo.readAsStringSync()));
      break;
    }
  }
  for (final e in Platform.environment.entries) {
    if (e.value.trim().isNotEmpty) {
      mapa[e.key] = e.value;
    }
  }
  return mapa;
}

/// Escolhe onde guardar a folha.
///
/// Só vai para o MySQL quando [tentarMysql] (o `--mysql` do programa) e o
/// `.env` tem o usuário próprio da folha (`DB_FOLHA_USER` e
/// `DB_FOLHA_PASSWORD`). Sem isso, ou se a conexão falhar, a folha fica no
/// arquivo local [arquivoPadraoDaFolha], fora do git. Nunca usa o usuário do
/// aplicativo.
Future<InicioFolha> abrirRepositorioDaFolha({
  required bool tentarMysql,
  Map<String, String>? ambiente,
  Future<ConexaoMysql> Function(ConfiguracaoBanco config)? abridor,
  String arquivo = arquivoPadraoDaFolha,
}) async {
  final local = FolhaRepositoryArquivo(arquivo);
  if (!tentarMysql) {
    return InicioFolha(
      local,
      'A folha fica em $arquivo (só neste computador).',
    );
  }
  final v = _variaveis(ambiente);
  final usuario = v['DB_FOLHA_USER']?.trim() ?? '';
  final senha = v['DB_FOLHA_PASSWORD'] ?? '';
  if (usuario.isEmpty || senha.isEmpty) {
    return InicioFolha(
      local,
      'A folha fica em $arquivo (só neste computador). Para guardá-la no '
      'banco, crie o usuário da folha (banco/folha.sql) e preencha '
      'DB_FOLHA_USER e DB_FOLHA_PASSWORD no .env.',
    );
  }
  try {
    final base = ConfiguracaoBanco.carregar(ambiente: ambiente);
    final config = ConfiguracaoBanco(
      host: base.host,
      porta: base.porta,
      nomeBanco: (v['DB_FOLHA_NAME']?.trim().isNotEmpty ?? false)
          ? v['DB_FOLHA_NAME']!.trim()
          : bancoPadraoDaFolha,
      usuario: usuario,
      senha: senha,
      certificadoTls: base.certificadoTls,
      usarTls: base.usarTls,
      timeoutConexao: base.timeoutConexao,
      origemConfiguracao: base.origemConfiguracao,
    );
    final conexao = await (abridor ?? ConexaoMysql.abrir)(config);
    return InicioFolha(
      FolhaRepositoryMysql(conexao),
      'A folha está no MySQL (banco ${config.nomeBanco}, usuário da folha).',
      conexao,
    );
  } on PersistenciaException catch (erro) {
    return InicioFolha(
      local,
      'Não conectei no banco da folha (${erro.causa}). A folha fica em '
      '$arquivo por enquanto.',
    );
  } on SystemAgroException catch (erro) {
    return InicioFolha(
      local,
      'Configuração do banco da folha com problema ($erro). A folha fica em '
      '$arquivo por enquanto.',
    );
  }
}
