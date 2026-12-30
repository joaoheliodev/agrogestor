import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/equipe/dias_da_pessoa.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart' show Competencia;
import 'package:caderno_fazenda/folha/salarios.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_equipe.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_folha.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_perfil.dart'
    show faltaAtualizarAFolha;
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show lerDataIsoOpcional;
import 'package:caderno_fazenda/painel_web/telas/tela_equipe.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe_dias.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe_perfil.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_folha.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';

/// Busca o que a parte aberta da tela **Equipe** mostra.
class CarregadorEquipe {
  final Repositorios _repos;
  final AcoesFolha _folha;

  /// Quem está vendo e se a tela é a da internet.
  final UsuarioCampo? logado;
  final String? dono;
  final bool online;

  /// Se a folha está aberta para quem está vendo. Perguntar conta como uso
  /// dela: só o salário pergunta.
  final EstadoTelaFolha Function() estadoDaFolha;

  const CarregadorEquipe(
    this._repos,
    this._folha, {
    required this.logado,
    required this.dono,
    required this.online,
    required this.estadoDaFolha,
  });

  Future<DadosTelaEquipe> carregar(
    Map<String, String> q, {
    required DateTime agora,
    required List<UsuarioCampo> usuarios,
    required List<PessoaEquipe> pessoas,
  }) async {
    final ver = q['ver'];
    final id = int.tryParse(q['pessoa_id'] ?? '');
    final pessoa = pessoas.where((p) => p.id == id).firstOrNull;
    final hoje = DateTime(agora.year, agora.month, agora.day);
    final temporarios = ver == 'temporarios';
    final marcadas = {
      for (final id in (q['dar'] ?? '').split(',')) ?int.tryParse(id),
    };
    return DadosTelaEquipe(
      usuarios: usuarios,
      logado: logado,
      dono: dono,
      online: online,
      agora: agora,
      pessoas: pessoas,
      ver: ver,
      pessoa: pessoa,
      conferir: q['conferir'] == '1',
      darPin: [
        for (final p in pessoas)
          if (marcadas.contains(p.id)) p,
      ],
      semPagar: ver == 'pessoas' && pessoa?.vinculo == VinculoPessoa.fixo
          ? await _colheitaSemPagar(pessoa!)
          : null,
      paraReceber: temporarios
          ? await _repos.colheita.porPessoa(
              const FiltroColheita(soEmAberto: true),
            )
          : const {},
      adiantado: temporarios
          ? await _repos.colheita.saldosDeAdiantamento()
          : const {},
      dia: ver == 'dias' ? await _dia(q['dia'], pessoas, hoje) : null,
      perfil: ver == 'perfil' && pessoa != null
          ? await _perfil(pessoa, q, hoje)
          : null,
    );
  }

  /// O que a pessoa colheu e ninguém pagou, para perguntar o que fazer quando
  /// ela passa a receber só CLT, ou deixa de receber.
  Future<ColheitaSemPagar> _colheitaSemPagar(PessoaEquipe pessoa) async {
    final linhas = [
      for (final l in await _repos.colheita.linhas(
        FiltroColheita(pessoaId: pessoa.id),
      ))
        if (!l.producao.pago && l.producao.soClt == pessoa.soClt) l,
    ];
    return (
      dias: {for (final l in linhas) l.data}.length,
      alqueires: somar([for (final l in linhas) l.producao.quantidade ?? 0]),
    );
  }

  Future<DadosDoDia> _dia(
    String? pedido,
    List<PessoaEquipe> pessoas,
    DateTime hoje,
  ) async {
    final escolhido = lerDataIsoOpcional(pedido) ?? hoje;
    final dia = escolhido.isAfter(hoje) ? hoje : escolhido;
    final dias = await lerDias(_repos, de: dia, ate: dia);
    return DadosDoDia(
      dia: dia,
      hoje: hoje,
      situacoes: {
        for (final MapEntry(key: id, :value) in dias.entries)
          id: ?value.em(dia),
      },
      pessoas: [
        for (final p in pessoas)
          if (dias.containsKey(p.id) ||
              (p.estavaNoDia(dia) && !(p.dataEntrada?.isAfter(dia) ?? false)))
            p,
      ],
    );
  }

  Future<DadosPerfil> _perfil(
    PessoaEquipe pessoa,
    Map<String, String> q,
    DateTime hoje,
  ) async {
    final este = Competencia.de(hoje);
    final pedido = Competencia.ler(q['mes'] ?? '') ?? este;
    final mes = pedido.compareTo(este) > 0 ? este : pedido;
    final id = pessoa.id!;
    final dias = await lerDias(
      _repos,
      de: DateTime(mes.ano),
      ate: DateTime(mes.ano, 12, 31),
      pessoaId: id,
    );
    final temSalario =
        online &&
        ehDonoDaFazenda(logado, dono) &&
        pessoa.vinculo == VinculoPessoa.fixo;
    return DadosPerfil(
      pessoa: pessoa,
      mes: mes,
      hoje: hoje,
      ano: dias[id] ?? const DiasDaPessoa(),
      atestados: await _repos.atestados.listar(pessoaId: id),
      temSalario: temSalario,
      salario: temSalario && q['parte'] == 'salario'
          ? await _salario(pessoa)
          : null,
    );
  }

  Future<DadosSalario> _salario(PessoaEquipe pessoa) async {
    final estado = estadoDaFolha();
    if (estado != EstadoTelaFolha.aberta) {
      return DadosSalario(
        estado: estado,
        motivoDesligada: _folha.motivoDesligada,
      );
    }
    try {
      return DadosSalario(
        estado: estado,
        salarios: await _folha.repo!.salarios.daPessoa(pessoa.id!),
      );
    } on PersistenciaException catch (erro) {
      if (!faltaATabelaDosSalarios(erro)) {
        rethrow;
      }
      return const DadosSalario(
        estado: EstadoTelaFolha.desligada,
        motivoDesligada: faltaAtualizarAFolha,
      );
    }
  }
}
