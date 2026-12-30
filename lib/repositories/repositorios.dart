import 'package:caderno_fazenda/balanca/balanca_repository.dart';
import 'package:caderno_fazenda/balanca/balanca_repository_mysql.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/colheita_repository_mysql.dart';
import 'package:caderno_fazenda/equipe/atestado.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/presenca.dart';
import 'package:caderno_fazenda/galpao/contagem_galpao.dart';
import 'package:caderno_fazenda/galpao/contagem_repository_mysql.dart';
import 'package:caderno_fazenda/preco/preco_insumo.dart';
import 'package:caderno_fazenda/preco/preco_insumo_repository_mysql.dart';
import 'package:caderno_fazenda/repositories/interfaces/aplicacao_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/aplicador_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/area_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/insumo_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/operacao_repository.dart';
import 'package:caderno_fazenda/repositories/interfaces/talhao_repository.dart';
import 'package:caderno_fazenda/repositories/memoria/estoque_auditoria_memoria.dart';
import 'package:caderno_fazenda/repositories/memoria/repositorios_memoria.dart';
import 'package:caderno_fazenda/repositories/mysql/aplicacao_repository_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/aplicador_repository_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/area_repository_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/insumo_repository_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/leitor_consulta_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/operacao_repository_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/talhao_repository_mysql.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// Os seis repositórios do sistema, montados e prontos para usar.
///
/// É aqui que o programa escolhe de onde vêm os dados: da memória (somem
/// quando o programa termina) ou do MySQL. A demonstração (`bin/main.dart`) e
/// o menu (`bin/caderno.dart`) pedem o conjunto a esta classe, e o resto do
/// código só conhece as interfaces de `repositories/interfaces/`.
class Repositorios {
  /// Texto curto que diz de onde vêm os dados, para mostrar ao usuário.
  final String origem;

  /// `true` se o que for cadastrado continua existindo depois que o programa
  /// termina (MySQL); `false` se some (memória).
  final bool persistente;

  /// Mensagem explicativa quando o app tentou conectar na AWS, mas o banco
  /// estava offline hoje e abriu em modo local temporário.
  final String? avisoOffline;

  final AreaRepository areas;
  final TalhaoRepository talhoes;
  final InsumoRepository insumos;
  final AplicadorRepository aplicadores;
  final OperacaoRepository operacoes;
  final AplicacaoRepository aplicacoes;

  /// Pessoas da equipe (com e sem login no celular).
  final PessoaEquipeRepository pessoas;

  /// Quem foi e quem faltou, marcado à mão, e os atestados.
  final PresencaRepository presencas;
  final AtestadoRepository atestados;

  /// Serviços aprovados (com ou sem aplicação de insumo).
  final ServicoRepository servicos;

  /// Peso e valor do alqueire de cada talhão e pagamentos da colheita.
  final ColheitaRepository colheita;

  /// Arquivos da balança da colheita e quem é quem neles.
  final BalancaRepository balanca;

  /// Entradas manuais de insumos no galpão informadas na sessão atual.
  final EstoqueMemoria entradasEstoque;

  /// O que a pessoa contou de cada produto no galpão.
  final ContagemRepository contagens;

  /// O preço de cada produto, da aba Preço.
  final PrecoInsumoRepository precos;

  /// Trilha local de alterações quando o app roda sem MySQL.
  final AuditoriaMemoria auditoria;

  /// Leitor somente-leitura do MySQL (estoque físico e histórico de triggers).
  final LeitorConsultaMysql? leitorConsultaMysql;

  final ConexaoMysql? _banco;

  Repositorios({
    required this.origem,
    required this.persistente,
    required this.areas,
    required this.talhoes,
    required this.insumos,
    required this.aplicadores,
    required this.operacoes,
    required this.aplicacoes,
    PessoaEquipeRepository? pessoas,
    PresencaRepository? presencas,
    AtestadoRepository? atestados,
    ServicoRepository? servicos,
    ColheitaRepository? colheita,
    BalancaRepository? balanca,
    this.avisoOffline,
    EstoqueMemoria? entradasEstoque,
    ContagemRepository? contagens,
    PrecoInsumoRepository? precos,
    AuditoriaMemoria? auditoria,
    this.leitorConsultaMysql,
    this._banco,
  }) : pessoas = pessoas ??= PessoaEquipeRepositoryMemoria(),
       presencas = presencas ?? PresencaRepositoryMemoria(),
       atestados = atestados ?? AtestadoRepositoryMemoria(),
       servicos = servicos ??= ServicoRepositoryMemoria(),
       colheita =
           colheita ??
           ColheitaRepositoryMemoria(servicos as ServicoRepositoryMemoria),
       balanca = balanca ?? BalancaRepositoryMemoria(),
       entradasEstoque = entradasEstoque ?? EstoqueMemoria(),
       contagens = contagens ?? ContagemRepositoryMemoria(),
       precos = precos ?? PrecoInsumoRepositoryMemoria(),
       auditoria = auditoria ?? AuditoriaMemoria() {
    if ((servicos, pessoas) case (
      final ServicoRepositoryMemoria servicos,
      final PessoaEquipeRepositoryMemoria pessoas,
    )) {
      servicos.recebeSoClt = pessoas.recebeSoClt;
    }
  }

  /// Repositórios provisórios em memória: não precisam de banco.
  factory Repositorios.memoria({String? avisoOffline}) {
    return Repositorios(
      origem: avisoOffline == null
          ? 'dados em memória'
          : 'modo local temporário (banco AWS offline)',
      persistente: false,
      avisoOffline: avisoOffline,
      areas: AreaRepositoryMemoria(),
      talhoes: TalhaoRepositoryMemoria(),
      insumos: InsumoRepositoryMemoria(),
      aplicadores: AplicadorRepositoryMemoria(),
      operacoes: OperacaoRepositoryMemoria(),
      aplicacoes: AplicacaoRepositoryMemoria(),
      pessoas: PessoaEquipeRepositoryMemoria(),
      servicos: ServicoRepositoryMemoria(),
    );
  }

  /// Repositórios que gravam no MySQL, pela [banco] já aberta.
  ///
  /// Quem abre e fecha a conexão é quem chama (veja [ConexaoMysql.abrir]).
  factory Repositorios.mysql(ConexaoMysql banco) {
    final talhoes = TalhaoRepositoryMysql(banco);
    final insumos = InsumoRepositoryMysql(banco);
    final aplicadores = AplicadorRepositoryMysql(banco);
    final operacoes = OperacaoRepositoryMysql(banco);
    return Repositorios(
      origem: 'MySQL na AWS',
      persistente: true,
      areas: AreaRepositoryMysql(banco),
      talhoes: talhoes,
      insumos: insumos,
      aplicadores: aplicadores,
      operacoes: operacoes,
      aplicacoes: AplicacaoRepositoryMysql(
        banco,
        operacoes: operacoes,
        aplicadores: aplicadores,
        talhoes: talhoes,
        insumos: insumos,
      ),
      pessoas: PessoaEquipeRepositoryMysql(banco),
      presencas: PresencaRepositoryMysql(banco),
      atestados: AtestadoRepositoryMysql(banco),
      servicos: ServicoRepositoryMysql(banco, operacoes: operacoes),
      colheita: ColheitaRepositoryMysql(banco),
      balanca: BalancaRepositoryMysql(banco),
      contagens: ContagemRepositoryMysql(banco),
      precos: PrecoInsumoRepositoryMysql(banco),
      leitorConsultaMysql: LeitorConsultaMysql(banco),
      banco: banco,
    );
  }

  /// Faz [tudo] de uma vez só: se algo der errado no meio, nada do que os
  /// repositórios gravaram fica. Na memória não há como voltar atrás, então
  /// quem chama confere tudo antes de gravar.
  Future<T> juntos<T>(String operacao, Future<T> Function() tudo) =>
      _banco?.transacao(operacao, (_) => tudo()) ?? tudo();
}
