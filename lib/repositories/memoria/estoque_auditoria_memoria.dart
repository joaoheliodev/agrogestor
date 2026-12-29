/// Armazenamento em memória para entradas físicas no galpão e histórico
/// de auditoria local quando o aplicativo roda sem MySQL.
library;

/// Entrada física de um insumo registrada no galpão na sessão atual.
class EntradaEstoqueRegistro {
  final int id;
  final int insumoId;
  final double quantidadeBase;
  final String unidadeBase;
  final String comoInformada;
  final DateTime data;
  final String? observacao;

  const EntradaEstoqueRegistro({
    required this.id,
    required this.insumoId,
    required this.quantidadeBase,
    required this.unidadeBase,
    required this.comoInformada,
    required this.data,
    this.observacao,
  });
}

/// Evento de auditoria exibido na aba Histórico (seja vindo dos triggers do
/// MySQL ou das ações feitas na sessão local).
class EventoAuditoria {
  final int id;
  final DateTime dataHora;
  final String tabela;
  final String chaveRegistro;
  final String acao;
  final String resumo;
  final String origem;

  const EventoAuditoria({
    required this.id,
    required this.dataHora,
    required this.tabela,
    required this.chaveRegistro,
    required this.acao,
    required this.resumo,
    required this.origem,
  });
}

/// Guarda as entradas de estoque informadas manualmente na sessão atual.
class EstoqueMemoria {
  final List<EntradaEstoqueRegistro> _entradas = [];
  int _proximoId = 1;

  /// Registra uma entrada física já convertida para `L/ha` (`L`) ou `kg/ha` (`kg`).
  EntradaEstoqueRegistro registrar({
    required int insumoId,
    required double quantidadeBase,
    required String unidadeBase,
    required String comoInformada,
    DateTime? data,
    String? observacao,
  }) {
    final agora = data ?? DateTime.now();
    final registro = EntradaEstoqueRegistro(
      id: _proximoId++,
      insumoId: insumoId,
      quantidadeBase: quantidadeBase,
      unidadeBase: unidadeBase,
      comoInformada: comoInformada,
      data: DateTime(agora.year, agora.month, agora.day),
      observacao: observacao?.trim().isEmpty == true
          ? null
          : observacao?.trim(),
    );
    _entradas.add(registro);
    return registro;
  }

  /// Lista todas as entradas da sessão, da mais recente para a mais antiga.
  List<EntradaEstoqueRegistro> listar() {
    return List.unmodifiable(_entradas.reversed);
  }
}

/// Guarda eventos de auditoria quando o app opera em memória.
class AuditoriaMemoria {
  final List<EventoAuditoria> _eventos = [];
  int _proximoId = 1;

  /// Registra um evento na trilha de auditoria local.
  void registrar({
    required String tabela,
    required String chaveRegistro,
    required String acao,
    required String resumo,
    String origem = 'sessão local',
    DateTime? dataHora,
  }) {
    _eventos.add(
      EventoAuditoria(
        id: _proximoId++,
        dataHora: dataHora ?? DateTime.now(),
        tabela: tabela,
        chaveRegistro: chaveRegistro,
        acao: acao,
        resumo: resumo,
        origem: origem,
      ),
    );
  }

  /// Lista os eventos mais recentes primeiro. Com [antesDe], só os que vieram
  /// antes desse número.
  List<EventoAuditoria> listar({int limite = 50, int? antesDe}) =>
      List.unmodifiable(
        _eventos.reversed
            .where((e) => antesDe == null || e.id < antesDe)
            .take(limite),
      );
}
