import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show protegerCelulaCsv;

/// O extrato em `.csv`, um gasto por linha, para abrir no Excel.
///
/// O que saiu do banco e ninguém lançou vem no fim, com o valor numa coluna só
/// dele: assim a soma dos gastos dá o mesmo total da tela.
String escreverExtratoEmPlanilha(
  ExtratoDeGastos extrato, {
  required Map<int, String> pessoas,
  required Set<int> comRecibo,
}) {
  // Sem o ponto do milhar: o Google Planilhas confunde 1.250 com 1,25.
  String dinheiro(double valor) =>
      valor.toStringAsFixed(2).replaceFirst('.', ',');
  final deQuem = pessoas[extrato.filtro.idPessoa];
  final semLancamento = extrato.semLancamento;
  final linhas = <List<String>>[
    [
      'Dia',
      'Mês',
      'O que foi',
      'Tipo',
      'Funcionários',
      'Valor (R\$)',
      if (deQuem != null) 'Parte de $deQuem (R\$)',
      'Falta pagar (R\$)',
      'Como pagou',
      'Quem recebeu',
      'Observação',
      'Explicação',
      'Recibo',
      if (semLancamento.isNotEmpty) 'Saiu do banco sem lançamento (R\$)',
    ],
    for (final g in extrato.gastos)
      [
        g.gasto.data == null ? '' : formatarData(g.gasto.data!),
        g.gasto.mes.curto,
        g.gasto.titulo,
        g.gasto.conta,
        [
          for (final p in g.gasto.pessoas)
            pessoas[p.idPessoa] ?? 'alguém que saiu',
        ].join(', '),
        dinheiro(g.gasto.valor),
        if (deQuem != null) dinheiro(g.valor),
        g.falta > 0 ? dinheiro(g.falta) : '',
        g.pagamentos.map(descreverPagamento).join('; '),
        {
          for (final p in g.pagamentos)
            if (p.quemRecebeu.isNotEmpty) p.quemRecebeu,
        }.join(', '),
        g.gasto.observacao,
        g.gasto.semExplicacao ? 'Ninguém explicou' : g.gasto.explicacao,
        comRecibo.contains(g.gasto.id) ? 'sim' : '',
        if (semLancamento.isNotEmpty) '',
      ],
    for (final s in semLancamento)
      [
        formatarData(s.saida.data),
        '',
        s.saida.historico,
        'Ninguém lançou',
        '',
        '',
        if (deQuem != null) '',
        '',
        '',
        '',
        '',
        'Ninguém explicou',
        '',
        dinheiro(s.falta),
      ],
  ];
  // O começo marca o arquivo como UTF-8 para o Excel acertar os acentos.
  return '\uFEFF${[for (final l in linhas) l.map(protegerCelulaCsv).join(';')].join('\n')}\n';
}
