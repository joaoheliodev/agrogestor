import 'package:caderno_fazenda/repositories/mysql/conferencia_esquema.dart';
import 'package:test/test.dart';

/// Monta o que o banco "tem" a partir de [pecasDoBanco], tirando [sem].
({Set<String> tabelas, Map<String, int> colunas}) _bancoSem(Set<String> sem) {
  final tabelas = <String>{};
  final colunas = <String, int>{};
  for (final p in pecasDoBanco) {
    if (sem.contains(p.nome) || sem.contains(p.tabela)) {
      continue;
    }
    tabelas.add(p.tabela);
    if (p.coluna != null) {
      colunas[p.nome] = p.casas ?? 0;
    }
  }
  return (tabelas: tabelas, colunas: colunas);
}

void main() {
  test('banco completo: não falta nada', () {
    final b = _bancoSem({});
    expect(pecasQueFaltam(b.tabelas, b.colunas), isEmpty);
  });

  test('banco vazio: sugere apenas banco/systemagro.sql', () {
    final faltam = pecasQueFaltam({}, {});
    expect(faltam.map((p) => p.script), ['systemagro.sql']);
    expect(faltam.single.obrigatoria, isTrue);
  });

  test('banco do PI (sem os módulos novos): pede os scripts certos', () {
    final b = _bancoSem({
      'nota_fiscal_item',
      'conta_despesa',
      'conta_mes',
      'pagamento_despesa',
      'lancamento_campo',
      'lancamento_campo_trabalhador',
    });
    final scripts = pecasQueFaltam(b.tabelas, b.colunas).map((p) => p.script);
    expect(scripts, contains('notas_fiscais.sql'));
    expect(scripts, contains('despesas.sql'));
    expect(scripts, contains('lancamentos_campo.sql'));
    // Banco novo do celular: só o script completo, nunca o de atualizar.
    expect(scripts, isNot(contains('lancamentos_campo_atualizar.sql')));
  });

  test('celular na versão antiga: pede o script de atualizar', () {
    final b = _bancoSem({
      'lancamento_campo.talhao_outro',
      'lancamento_campo_trabalhador',
      'lancamento_campo_aplicador',
    });
    final scripts = pecasQueFaltam(b.tabelas, b.colunas).map((p) => p.script);
    expect(scripts.toSet(), {'lancamentos_campo_atualizar.sql'});
  });

  test('falta apenas lancamento_campo_aplicador: pede o atualizar', () {
    final b = _bancoSem({'lancamento_campo_aplicador'});
    final faltam = pecasQueFaltam(b.tabelas, b.colunas);
    expect(faltam.single.tabela, 'lancamento_campo_aplicador');
    expect(faltam.single.script, 'lancamentos_campo_atualizar.sql');
    expect(faltam.single.obrigatoria, isFalse);
  });

  test('banco sem os serviços do café: pede o servicos_campo.sql', () {
    // O programa lê o perfil das operações, a equipe e os serviços: sem o
    // script, o testar_conexao falha e o instalador não troca a versão.
    final b = _bancoSem({
      'operacao.categoria',
      'operacao.usa_insumo',
      'operacao.equipamento',
      'operacao.unidade_producao',
      'operacao.ativo',
      'talhao.plantas',
      'lancamento_campo.unidade_producao',
      'pessoa_equipe',
      'lancamento_campo_pessoa',
      'servico',
      'servico_talhao',
      'servico_pessoa',
    });
    final faltam = pecasQueFaltam(b.tabelas, b.colunas);
    expect(
      faltam.where((p) => p.script == 'servicos_campo.sql'),
      hasLength(12),
    );
    expect(faltam.every((p) => p.obrigatoria), isTrue);
    final conferencia = ConferenciaEsquema(
      faltando: faltam,
      triggers: 14,
      fusoServidor: 'UTC',
    );
    // A colheita, a balança e o cadastro completo da equipe usam as mesmas
    // tabelas, então os scripts deles vêm depois.
    expect(conferencia.scriptsQueFaltam, [
      'servicos_campo.sql',
      'colheita.sql',
      'balanca.sql',
      'equipe_perfil.sql',
    ]);
    expect(conferencia.completo, isFalse);
  });

  test('banco com os serviços e sem a colheita: pede só o colheita.sql', () {
    final daColheita = {
      for (final p in pecasDoBanco)
        if (p.script == 'colheita.sql') p.nome,
    };
    final b = _bancoSem(daColheita);
    final faltam = pecasQueFaltam(b.tabelas, b.colunas);
    expect({for (final p in faltam) p.nome}, daColheita);
    expect({for (final p in faltam) p.script}, {'colheita.sql'});
    // Sem o script a tela Colheita e o celular dão erro: o instalador precisa
    // parar antes de trocar a versão.
    expect(faltam.every((p) => p.obrigatoria), isTrue);
  });

  test('banco com a colheita e sem a balança: pede só o balanca.sql', () {
    final daBalanca = {
      for (final p in pecasDoBanco)
        if (p.script == 'balanca.sql') p.nome,
    };
    final b = _bancoSem(daBalanca);
    final faltam = pecasQueFaltam(b.tabelas, b.colunas);
    expect({for (final p in faltam) p.nome}, daBalanca);
    expect({for (final p in faltam) p.script}, {'balanca.sql'});
    // Todo serviço gravado passa pela coluna nova: sem ela o site não salva.
    expect(faltam.every((p) => p.obrigatoria), isTrue);
  });

  test('banco com a balança e sem as melhorias de dezembro: um script só', () {
    final novas = {
      for (final p in pecasDoBanco)
        if (p.script == 'contagem_equipamentos_fotos.sql') p.nome,
    };
    final b = _bancoSem(novas);
    final faltam = pecasQueFaltam(b.tabelas, b.colunas);
    expect({for (final p in faltam) p.nome}, novas);
    expect(
      {for (final p in faltam) p.script},
      {'contagem_equipamentos_fotos.sql'},
    );
    // A tela de Estoque já lê a contagem: o instalador precisa parar antes.
    expect(faltam.every((p) => p.obrigatoria), isTrue);
  });

  test('banco sem o cadastro completo da equipe: só o equipe_perfil.sql', () {
    final novas = {
      for (final p in pecasDoBanco)
        if (p.script == 'equipe_perfil.sql') p.nome,
    };
    expect(novas, contains('pessoa_equipe.so_clt'));
    final b = _bancoSem(novas);
    final faltam = pecasQueFaltam(b.tabelas, b.colunas);
    expect({for (final p in faltam) p.nome}, novas);
    expect({for (final p in faltam) p.script}, {'equipe_perfil.sql'});
    // Toda tela que lê a equipe usa as colunas novas: sem elas o site e o
    // celular dão erro, então o instalador precisa parar antes.
    expect(faltam.every((p) => p.obrigatoria), isTrue);
  });

  test('dose com três casas: pede o dose_precisa.sql e não troca a versão', () {
    final b = _bancoSem({});
    b.colunas['aplicacao_insumo.dose_prevista'] = 3;
    b.colunas['aplicacao_insumo.dose_realizada'] = 3;
    final faltam = pecasQueFaltam(b.tabelas, b.colunas);
    expect({for (final p in faltam) p.script}, {'dose_precisa.sql'});
    expect(faltam, hasLength(2));
    expect(faltam.every((p) => p.obrigatoria), isTrue);

    // Mais casas do que o programa usa não é problema.
    b.colunas['aplicacao_insumo.dose_prevista'] = 8;
    b.colunas['aplicacao_insumo.dose_realizada'] = 8;
    expect(pecasQueFaltam(b.tabelas, b.colunas), isEmpty);
  });

  test('banco sem a cópia dos dados: pede o anos_de_uso.sql', () {
    final b = _bancoSem({'copia_dados'});
    final faltam = pecasQueFaltam(b.tabelas, b.colunas);
    expect(faltam.single.script, 'anos_de_uso.sql');
    // Obrigatória: a tela Início já lê a tabela, então o instalador precisa
    // parar antes de trocar a versão.
    expect(faltam.single.obrigatoria, isTrue);
  });

  test('banco sem o total de calda: pede o calda_total.sql', () {
    final b = _bancoSem({'aplicacao.calda_total_l'});
    final falta = pecasQueFaltam(b.tabelas, b.colunas).single;
    expect(falta.script, 'calda_total.sql');
    // Toda aplicação lida passa por ela: o instalador precisa parar antes.
    expect(falta.obrigatoria, isTrue);
  });

  test('banco sem o preço dos produtos: pede o preco_insumo.sql', () {
    final b = _bancoSem({'preco_insumo'});
    final falta = pecasQueFaltam(b.tabelas, b.colunas).single;
    expect(falta.script, 'preco_insumo.sql');
    // Sem ela a aba Preço dá erro: o instalador precisa parar antes.
    expect(falta.obrigatoria, isTrue);
  });

  test('banco sem a receita do celular: pede o receita_celular.sql', () {
    final b = _bancoSem({
      'lancamento_campo.calda_total_l',
      'lancamento_campo_item.receita',
    });
    final faltam = pecasQueFaltam(b.tabelas, b.colunas);
    expect(faltam.map((p) => p.script).toSet(), {'receita_celular.sql'});
    // Toda anotação do celular é lida e gravada com elas.
    expect(faltam.every((p) => p.obrigatoria), isTrue);
  });

  test('falta a coluna da reaplicação: pede o ALTER', () {
    final b = _bancoSem({'aplicacao.horas_ate_chuva'});
    final faltam = pecasQueFaltam(b.tabelas, b.colunas);
    expect(faltam.single.script, 'alter_aplicacao_reaplicacao.sql');
    expect(faltam.single.obrigatoria, isTrue);
  });
}
