import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

/// Uma parte do banco que o programa espera encontrar, e o script que a cria.
class PecaDoBanco {
  /// Tabela (e, se preciso, coluna) que precisa existir.
  final String tabela;
  final String? coluna;

  /// Quantas casas decimais a coluna precisa ter, quando isso mudou depois que
  /// ela foi criada. Com menos casas, um valor pequeno vira zero ao gravar.
  final int? casas;

  /// Arquivo de `banco/` que cria esta parte.
  final String script;

  /// Para que serve (aparece no aviso).
  final String paraQue;

  /// `false` para o que só é preciso se a pessoa usa aquele módulo.
  final bool obrigatoria;

  const PecaDoBanco(
    this.tabela,
    this.script,
    this.paraQue, {
    this.coluna,
    this.casas,
    this.obrigatoria = true,
  });

  String get nome => coluna == null ? tabela : '$tabela.$coluna';
}

/// Tudo o que o programa usa no banco `caderno_fazenda`.
///
/// Quando uma versão nova do programa precisar de uma tabela ou coluna nova,
/// acrescente aqui, junto com o script que a cria: assim
/// `dart run bin/testar_conexao.dart` avisa qual script falta rodar no RDS,
/// em vez de o programa dar "Erro de persistência" sem explicar.
const List<PecaDoBanco> pecasDoBanco = [
  PecaDoBanco('area', 'schema.sql', 'cadastro'),
  PecaDoBanco('talhao', 'schema.sql', 'cadastro'),
  PecaDoBanco('operacao', 'schema.sql', 'cadastro'),
  PecaDoBanco('aplicador', 'schema.sql', 'cadastro'),
  PecaDoBanco('insumo', 'schema.sql', 'cadastro'),
  PecaDoBanco('aplicacao', 'schema.sql', 'aplicações'),
  PecaDoBanco('aplicacao_talhao', 'schema.sql', 'aplicações'),
  PecaDoBanco('aplicacao_insumo', 'schema.sql', 'aplicações'),
  PecaDoBanco('compra', 'schema.sql', 'entradas no galpão'),
  PecaDoBanco('item_compra', 'schema.sql', 'entradas no galpão'),
  PecaDoBanco('historico_alteracoes', 'schema.sql', 'histórico'),
  PecaDoBanco(
    'aplicacao',
    'alter_aplicacao_reaplicacao.sql',
    'chuva e reaplicação',
    coluna: 'horas_ate_chuva',
  ),
  PecaDoBanco(
    'aplicacao',
    'alter_aplicacao_reaplicacao.sql',
    'chuva e reaplicação',
    coluna: 'motivo_reaplicacao',
  ),
  PecaDoBanco('nota_fiscal_item', 'notas_fiscais.sql', 'notas fiscais'),
  PecaDoBanco('conta_despesa', 'despesas.sql', 'despesas e cheques'),
  PecaDoBanco('conta_mes', 'despesas.sql', 'despesas e cheques'),
  PecaDoBanco('pagamento_despesa', 'despesas.sql', 'despesas e cheques'),
  PecaDoBanco('parametros_fazenda', 'parametros.sql', 'parâmetros da fazenda'),
  PecaDoBanco(
    'lancamento_campo',
    'lancamentos_campo.sql',
    'registro pelo celular',
    obrigatoria: false,
  ),
  PecaDoBanco(
    'lancamento_campo',
    'lancamentos_campo_atualizar.sql',
    'registro pelo celular com "Outros"',
    coluna: 'talhao_outro',
    obrigatoria: false,
  ),
  PecaDoBanco(
    'lancamento_campo_trabalhador',
    'lancamentos_campo_atualizar.sql',
    'registro pelo celular: quem aplicou',
    obrigatoria: false,
  ),
  PecaDoBanco(
    'lancamento_campo_aplicador',
    'lancamentos_campo_atualizar.sql',
    'equipamentos do lançamento',
    obrigatoria: false,
  ),
  PecaDoBanco(
    'operacao',
    'servicos_campo.sql',
    'serviços do café (perfil)',
    coluna: 'categoria',
  ),
  PecaDoBanco(
    'operacao',
    'servicos_campo.sql',
    'serviços do café (perfil)',
    coluna: 'usa_insumo',
  ),
  PecaDoBanco(
    'operacao',
    'servicos_campo.sql',
    'serviços do café (perfil)',
    coluna: 'equipamento',
  ),
  PecaDoBanco(
    'operacao',
    'servicos_campo.sql',
    'serviços do café (perfil)',
    coluna: 'unidade_producao',
  ),
  PecaDoBanco(
    'operacao',
    'servicos_campo.sql',
    'serviços do café (perfil)',
    coluna: 'ativo',
  ),
  PecaDoBanco(
    'talhao',
    'servicos_campo.sql',
    'plantas por talhão',
    coluna: 'plantas',
  ),
  PecaDoBanco(
    'lancamento_campo',
    'servicos_campo.sql',
    'medida do serviço no celular',
    coluna: 'unidade_producao',
  ),
  PecaDoBanco(
    'pessoa_equipe',
    'servicos_campo.sql',
    'equipe (com e sem celular)',
  ),
  PecaDoBanco(
    'lancamento_campo_pessoa',
    'servicos_campo.sql',
    'produção por pessoa no celular',
  ),
  PecaDoBanco('servico', 'servicos_campo.sql', 'serviços aprovados'),
  PecaDoBanco('servico_talhao', 'servicos_campo.sql', 'talhões dos serviços'),
  PecaDoBanco(
    'servico_pessoa',
    'servicos_campo.sql',
    'produção por pessoa nos serviços',
  ),
  PecaDoBanco('copia_dados', 'anos_de_uso.sql', 'cópia dos dados'),
  PecaDoBanco(
    'pessoa_equipe',
    'colheita.sql',
    'chegada dos temporários',
    coluna: 'data_entrada',
  ),
  PecaDoBanco(
    'pessoa_equipe',
    'colheita.sql',
    'saída dos temporários',
    coluna: 'data_saida',
  ),
  PecaDoBanco(
    'pessoa_equipe',
    'colheita.sql',
    'chave Pix para o acerto da colheita',
    coluna: 'chave_pix',
  ),
  PecaDoBanco('talhao_alqueire', 'colheita.sql', 'peso e valor do alqueire'),
  PecaDoBanco(
    'pagamento_colheita',
    'colheita.sql',
    'acertos e adiantamentos da colheita',
  ),
  PecaDoBanco(
    'lancamento_campo_pessoa',
    'colheita.sql',
    'quilos da balança no celular',
    coluna: 'peso_kg',
  ),
  PecaDoBanco(
    'servico_pessoa',
    'colheita.sql',
    'quilos da balança por pessoa',
    coluna: 'peso_kg',
  ),
  PecaDoBanco(
    'servico_pessoa',
    'colheita.sql',
    'peso do alqueire usado na conta',
    coluna: 'peso_alqueire_kg',
  ),
  PecaDoBanco(
    'servico_pessoa',
    'colheita.sql',
    'valor do alqueire usado na conta',
    coluna: 'valor_alqueire',
  ),
  PecaDoBanco(
    'servico_pessoa',
    'colheita.sql',
    'colheita já paga',
    coluna: 'id_pagamento_colheita',
  ),
  PecaDoBanco(
    'parametros_fazenda',
    'colheita.sql',
    'nome da fazenda no recibo da colheita',
    coluna: 'nome_fazenda',
  ),
  PecaDoBanco(
    'conta_mes',
    'gastos.sql',
    'vários gastos do mesmo tipo no mês',
    coluna: 'numero',
  ),
  PecaDoBanco('conta_mes_pessoa', 'gastos.sql', 'gastos de cada funcionário'),
  PecaDoBanco('conta_fixa_valor', 'gastos.sql', 'gastos fixos'),
  PecaDoBanco('conta_fixa_explicacao', 'gastos.sql', 'gastos fixos'),
  PecaDoBanco('banco_lancamento', 'gastos.sql', 'extrato do banco'),
  PecaDoBanco('saldo_banco', 'gastos.sql', 'saldo do banco'),
  PecaDoBanco(
    'pagamento_despesa',
    'gastos.sql',
    'banco do cheque, "bom para", dinheiro e cartão',
    coluna: 'banco_cheque',
  ),
  PecaDoBanco('gasto_anexo', 'gastos.sql', 'foto do recibo'),
  PecaDoBanco('gasto_anexo_conteudo', 'gastos.sql', 'foto do recibo'),
  PecaDoBanco(
    'aplicacao_insumo',
    'dose_precisa.sql',
    'dose pedida com 6 casas',
    coluna: 'dose_prevista',
    casas: 6,
  ),
  PecaDoBanco(
    'aplicacao_insumo',
    'dose_precisa.sql',
    'dose aplicada com 6 casas',
    coluna: 'dose_realizada',
    casas: 6,
  ),
  PecaDoBanco('importacao_balanca', 'balanca.sql', 'arquivos da balança'),
  PecaDoBanco(
    'servico',
    'balanca.sql',
    'colheita que veio da balança',
    coluna: 'id_importacao_balanca',
  ),
  PecaDoBanco('pesagem_balanca', 'balanca.sql', 'pesagens da balança'),
  PecaDoBanco(
    'pesagem_balanca',
    'balanca.sql',
    'peso do alqueire corrigido',
    coluna: 'peso_na_conta_kg',
  ),
  PecaDoBanco('balanca_pessoa', 'balanca.sql', 'quem é quem na balança'),
  PecaDoBanco('balanca_talhao', 'balanca.sql', 'talhões na balança'),
  PecaDoBanco(
    'contagem_galpao',
    'contagem_equipamentos_fotos.sql',
    'contagem do galpão',
  ),
  PecaDoBanco(
    'aplicacao_aplicador',
    'contagem_equipamentos_fotos.sql',
    'quanto cada equipamento fez',
  ),
  PecaDoBanco(
    'lancamento_campo_foto',
    'contagem_equipamentos_fotos.sql',
    'fotos do celular',
  ),
  PecaDoBanco(
    'lancamento_campo_foto_conteudo',
    'contagem_equipamentos_fotos.sql',
    'fotos do celular',
  ),
  PecaDoBanco(
    'aplicacao',
    'calda_total.sql',
    'total de calda da aplicação',
    coluna: 'calda_total_l',
  ),
  PecaDoBanco(
    'lancamento_campo',
    'receita_celular.sql',
    'total de calda da anotação do celular',
    coluna: 'calda_total_l',
  ),
  PecaDoBanco(
    'lancamento_campo_item',
    'receita_celular.sql',
    'receita do produto',
    coluna: 'receita',
  ),
  PecaDoBanco('preco_insumo', 'preco_insumo.sql', 'preço dos produtos'),
  PecaDoBanco(
    'pessoa_equipe',
    'equipe_perfil.sql',
    'quem está sem sobrenome',
    coluna: 'sem_sobrenome',
  ),
  PecaDoBanco(
    'pessoa_equipe',
    'equipe_perfil.sql',
    'quem não aparece no celular',
    coluna: 'do_campo',
  ),
  PecaDoBanco(
    'pessoa_equipe',
    'equipe_perfil.sql',
    'observação da pessoa',
    coluna: 'observacao',
  ),
  PecaDoBanco(
    'pessoa_equipe',
    'equipe_perfil.sql',
    'preço da diária',
    coluna: 'valor_diaria',
  ),
  PecaDoBanco(
    'pessoa_equipe',
    'equipe_perfil.sql',
    'quem recebe só CLT',
    coluna: 'so_clt',
  ),
  PecaDoBanco('presenca', 'equipe_perfil.sql', 'quem foi e quem faltou'),
  PecaDoBanco('atestado', 'equipe_perfil.sql', 'atestados'),
  PecaDoBanco('atestado_conteudo', 'equipe_perfil.sql', 'papel do atestado'),
];

/// Resultado da conferência do banco.
class ConferenciaEsquema {
  /// O que falta, na ordem de [pecasDoBanco].
  final List<PecaDoBanco> faltando;

  /// Quantos triggers de auditoria existem (o `triggers.sql` cria 14).
  final int triggers;

  /// Fuso horário do servidor MySQL (`@@time_zone` / `@@system_time_zone`).
  final String fusoServidor;

  const ConferenciaEsquema({
    required this.faltando,
    required this.triggers,
    required this.fusoServidor,
  });

  /// Scripts que faltam rodar, sem repetir, na ordem certa.
  List<String> get scriptsQueFaltam => <String>{
    for (final p in faltando)
      if (p.obrigatoria) p.script,
  }.toList();

  bool get completo => scriptsQueFaltam.isEmpty;
}

/// Confere, só lendo, se o banco tem tudo o que o programa usa.
Future<ConferenciaEsquema> conferirEsquema(ConexaoMysql banco) {
  return banco.usar('conferir as tabelas do banco', (conexao) async {
    final colunas = <String, int>{};
    final r = await conexao.execute(
      'SELECT CONVERT(table_name USING utf8mb4) AS t, '
      'CONVERT(column_name USING utf8mb4) AS c, '
      'COALESCE(numeric_scale, 0) AS casas '
      'FROM information_schema.columns WHERE table_schema = DATABASE()',
    );
    final tabelas = <String>{};
    for (final linha in r.rows) {
      final t = linha.colAt(0)!.toLowerCase();
      tabelas.add(t);
      colunas['$t.${linha.colAt(1)!.toLowerCase()}'] = int.parse(
        linha.colAt(2)!,
      );
    }
    final faltando = pecasQueFaltam(tabelas, colunas);
    final trig = await conexao.execute(
      'SELECT COUNT(*) FROM information_schema.triggers '
      'WHERE trigger_schema = DATABASE()',
    );
    final fuso = await conexao.execute(
      'SELECT @@time_zone, @@system_time_zone',
    );
    final f = fuso.rows.first;
    return ConferenciaEsquema(
      faltando: faltando,
      triggers: int.parse(trig.rows.first.colAt(0) ?? '0'),
      fusoServidor: '${f.colAt(0)} (${f.colAt(1)})',
    );
  });
}

/// O que falta, comparando [pecasDoBanco] com as [tabelas] e [colunas]
/// (`tabela.coluna`, em minúsculas, com as casas decimais de cada uma) que o
/// banco tem.
///
/// Banco sem nenhuma tabela: basta rodar `banco/systemagro.sql`, que já cria
/// tudo de uma vez (sem nome de banco escrito dentro).
///
/// Banco sem nenhuma tabela do celular: basta o `lancamentos_campo.sql`, que
/// já cria a versão completa. O `lancamentos_campo_atualizar.sql` é só para
/// quem rodou a versão antiga, e daria "Duplicate" num banco novo.
List<PecaDoBanco> pecasQueFaltam(
  Set<String> tabelas,
  Map<String, int> colunas,
) {
  if (tabelas.isEmpty) {
    return const [
      PecaDoBanco(
        'nenhuma tabela',
        'systemagro.sql',
        'estrutura completa do banco',
      ),
    ];
  }
  final faltando = [
    for (final p in pecasDoBanco)
      if (p.coluna == null
          ? !tabelas.contains(p.tabela)
          : (colunas[p.nome] ?? -1) < (p.casas ?? 0))
        p,
  ];
  if (!tabelas.contains('lancamento_campo')) {
    faltando.removeWhere((p) => p.script == 'lancamentos_campo_atualizar.sql');
  }
  return faltando;
}
