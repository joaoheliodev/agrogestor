import 'dart:io';

import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/consultas_folha.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

/// Nome padrão do banco (schema) da folha, separado do `caderno_fazenda`.
const String bancoPadraoDaFolha = 'fazenda_folha';

/// A folha nas tabelas de `banco/folha.sql`, no banco `fazenda_folha`.
///
/// A conexão é aberta com o usuário próprio da folha (`DB_FOLHA_USER`), não
/// com o do aplicativo: assim quem usa o Caderno com o usuário comum não lê
/// salário. Ver [abrirRepositorioDaFolha].
class FolhaRepositoryMysql implements FolhaRepository {
  final ConexaoMysql _banco;

  FolhaRepositoryMysql(this._banco);

  @override
  String get origem => 'MySQL na AWS (banco da folha, usuário próprio)';

  static DateTime _mes(Object? valor) => DateTime.parse(valor.toString());

  static String _sqlMes(Competencia m) => dataSql(DateTime(m.ano, m.mes));

  @override
  Future<DadosFolha> carregar() {
    return _banco.usar('ler a folha', (conexao) async {
      final dados = DadosFolha();
      final lanc = await conexao.execute(
        'SELECT f.nome, f.codigo, l.* FROM folha_lancamento l '
        'JOIN folha_funcionario f '
        'ON f.id_folha_funcionario = l.id_folha_funcionario '
        'ORDER BY l.mes_referencia, f.nome',
      );
      for (final linha in lanc.rows) {
        final l = linha.assoc();
        double d(String c) => decimal(l[c]);
        dados.lancamentos.add(
          LancamentoFolha(
            mes: Competencia.de(_mes(l['mes_referencia'])),
            codigo: textoOuNulo(l['codigo']) ?? '',
            funcionario: l['nome'].toString(),
            cargo: textoOuNulo(l['cargo']) ?? '',
            vinculo: textoOuNulo(l['vinculo']) ?? '',
            situacao: textoOuNulo(l['situacao']) ?? '',
            salarioBase: d('salario_base'),
            proventos: d('proventos'),
            afastamentoInss: d('afastamento_inss'),
            adiantamentoSalarial: d('adiantamento_salarial'),
            adiantamentoFerias: d('adiantamento_ferias'),
            inssDescontado: d('inss_descontado'),
            faltasValor: d('faltas_valor'),
            diasFalta: inteiro(l['dias_falta']),
            totalDescontos: d('total_descontos'),
            liquido: d('liquido'),
            rescisao: d('rescisao'),
            fgts: d('fgts'),
            ocorrencia: textoOuNulo(l['ocorrencia']) ?? '',
            holerite: textoOuNulo(l['holerite']) ?? '',
          ),
        );
      }
      final guias = await conexao.execute(
        'SELECT * FROM folha_guia_mes ORDER BY mes_referencia',
      );
      for (final linha in guias.rows) {
        final g = linha.assoc();
        dados.guias.add(
          GuiasDoMes(
            mes: Competencia.de(_mes(g['mes_referencia'])),
            guiaInss: decimal(g['guia_inss']),
            fgtsMes: decimal(g['fgts_mes']),
            fgtsRescisorio: decimal(g['fgts_rescisorio']),
            holerite: textoOuNulo(g['holerite']) ?? '',
          ),
        );
      }
      final ocorrencias = await conexao.execute(
        'SELECT * FROM folha_ocorrencia '
        'ORDER BY mes_referencia, id_folha_ocorrencia',
      );
      for (final linha in ocorrencias.rows) {
        final o = linha.assoc();
        dados.ocorrencias.add(
          OcorrenciaFolha(
            mes: Competencia.de(_mes(o['mes_referencia'])),
            funcionario: o['funcionario'].toString(),
            texto: o['texto'].toString(),
          ),
        );
      }
      return dados;
    });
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
      await conexao.transactional((t) async {
        await t.execute('DELETE FROM folha_lancamento');
        await t.execute('DELETE FROM folha_guia_mes');
        await t.execute('DELETE FROM folha_ocorrencia');
        await t.execute('DELETE FROM folha_funcionario');
        final ids = <String, int>{};
        for (final l in dados.lancamentos) {
          var id = ids[l.chaveFuncionario];
          if (id == null) {
            final r = await t.execute(
              'INSERT INTO folha_funcionario (nome, codigo) '
              'VALUES (:nome, :codigo)',
              {'nome': l.funcionario, 'codigo': l.codigo},
            );
            id = r.lastInsertID.toInt();
            ids[l.chaveFuncionario] = id;
          }
          await t.execute(
            'INSERT INTO folha_lancamento (id_folha_funcionario, '
            'mes_referencia, cargo, vinculo, situacao, salario_base, '
            'proventos, afastamento_inss, adiantamento_salarial, '
            'adiantamento_ferias, inss_descontado, faltas_valor, dias_falta, '
            'total_descontos, liquido, rescisao, fgts, ocorrencia, holerite) '
            'VALUES (:id, :mes, :cargo, :vinculo, :situacao, :base, '
            ':proventos, :afast, :adiant, :ferias, :inss, :faltas, :dias, '
            ':descontos, :liquido, :rescisao, :fgts, :ocorrencia, :holerite)',
            {
              'id': id,
              'mes': _sqlMes(l.mes),
              'cargo': l.cargo,
              'vinculo': l.vinculo,
              'situacao': l.situacao,
              'base': arredondar(l.salarioBase, 2),
              'proventos': arredondar(l.proventos, 2),
              'afast': arredondar(l.afastamentoInss, 2),
              'adiant': arredondar(l.adiantamentoSalarial, 2),
              'ferias': arredondar(l.adiantamentoFerias, 2),
              'inss': arredondar(l.inssDescontado, 2),
              'faltas': arredondar(l.faltasValor, 2),
              'dias': l.diasFalta,
              'descontos': arredondar(l.totalDescontos, 2),
              'liquido': arredondar(l.liquido, 2),
              'rescisao': arredondar(l.rescisao, 2),
              'fgts': arredondar(l.fgts, 2),
              'ocorrencia': l.ocorrencia,
              'holerite': l.holerite,
            },
          );
        }
        for (final g in dados.guias) {
          await t.execute(
            'INSERT INTO folha_guia_mes (mes_referencia, guia_inss, fgts_mes, '
            'fgts_rescisorio, holerite) VALUES (:mes, :inss, :fgts, '
            ':rescisorio, :holerite)',
            {
              'mes': _sqlMes(g.mes),
              'inss': arredondar(g.guiaInss, 2),
              'fgts': arredondar(g.fgtsMes, 2),
              'rescisorio': arredondar(g.fgtsRescisorio, 2),
              'holerite': g.holerite,
            },
          );
        }
        for (final o in dados.ocorrencias) {
          await t.execute(
            'INSERT INTO folha_ocorrencia (mes_referencia, funcionario, texto) '
            'VALUES (:mes, :funcionario, :texto)',
            {
              'mes': _sqlMes(o.mes),
              'funcionario': o.funcionario,
              'texto': o.texto,
            },
          );
        }
      });
    });
  }
}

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
