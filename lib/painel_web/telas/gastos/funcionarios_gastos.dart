import 'package:caderno_fazenda/despesas/gastos_por_pessoa.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/filtro_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';

/// **Funcionários**: quanto cada um custou além do salário, e a média por mês.
/// Com [pessoa], só dele.
class FuncionariosDosGastos extends ParteDosGastos {
  final DateTime hoje;
  final GastosPorPessoa gastos;

  /// Quem dá para escolher: a equipe de hoje e quem saiu e teve gasto.
  final List<PessoaEquipe> pessoas;
  final PessoaEquipe? pessoa;

  const FuncionariosDosGastos({
    required this.hoje,
    required this.gastos,
    required this.pessoas,
    this.pessoa,
  });

  @override
  String get aba => 'funcionarios';

  Meses get _meses => (de: gastos.de, ate: gastos.ate);

  String _link(Map<String, String?> mais) => linkDosGastos(
    'funcionarios',
    mais: {
      'de': gastos.de.iso,
      'ate': gastos.ate.iso,
      'pessoa_id': pessoa?.id?.toString(),
      ...mais,
    },
  );

  @override
  void desenhar(StringBuffer buffer) {
    buffer.writeln('<div class="cc-stack">');
    _escolher(buffer);
    final um = pessoa;
    if (um == null) {
      _todos(buffer);
    } else {
      _daPessoa(buffer, um);
    }
    buffer.writeln('</div>');
  }

  void _escolher(StringBuffer buffer) {
    final prontos = periodosDaMedia(hoje);
    buffer.writeln('<section class="cc-no-print" aria-label="Período">');
    escreverPeriodos(buffer, prontos, escolhido: _meses, link: _link);
    final aberto = pessoa != null || !prontos.any((p) => p.meses == _meses);
    buffer.writeln(
      '''
<details class="cc-abrir cc-mais-filtros"${aberto ? ' open' : ''}>
  <summary>Escolher um funcionário ou outro período</summary>
  <form method="get" action="/" class="cc-filtros">
    <input type="hidden" name="aba" value="despesas">
    <input type="hidden" name="ver" value="funcionarios">
    <div class="cc-field">
      <label class="cc-label" for="fg_pessoa">Funcionário</label>
      <select id="fg_pessoa" class="cc-select" name="pessoa_id"><option value="">Todos</option>''',
    );
    escreverOpcoes(
      buffer,
      pessoas,
      valor: (p) => p.id,
      texto: (p) => p.nome,
      escolhida: pessoa?.id,
    );
    buffer.writeln('''
      </select>
    </div>
    ${camposDosMeses(_meses, id: 'fg')}
    <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
    <a class="cc-btn cc-btn--texto" href="${linkDosGastos('funcionarios')}">Limpar</a>
  </form>
</details>
</section>''');
  }

  void _todos(StringBuffer buffer) {
    final g = gastos;
    if (g.pessoas.isEmpty) {
      escreverVazio(
        buffer,
        titulo: 'Nenhum gasto de funcionário neste período',
        textoHtml:
            'Quando lançar um remédio, um uniforme ou uma passagem em '
            '<a href="${linkDosGastos('lancar')}">Lançar gasto</a>, abra '
            '"É de algum funcionário?" e marque de quem é.',
      );
      return;
    }
    final colheita = centavos(g.pessoas.fold(0.0, (s, p) => s + p.colheita));
    buffer.writeln(
      '''
<section aria-labelledby="titulo-funcionarios">
  <div class="cc-table-header">
    <h2 id="titulo-funcionarios">Gastos com funcionários, ${esc(mesesPorExtenso(g.de, g.ate))}</h2>
    <p>Além do salário, que não entra aqui.</p>
  </div>
  <dl class="cc-resumo cc-antes">
    <div><dt>Total</dt><dd>${esc(reais(g.total))}<small>${contar(g.quantosComGasto, 'funcionário', 'funcionários')}</small></dd></div>
    <div><dt>Média de cada um, por mês</dt><dd>${esc(reais(g.mediaPorFuncionario))}</dd></div>
    ${colheita > 0 ? '<div><dt>Pago pela colheita, à parte</dt><dd>${esc(reais(colheita))}</dd></div>' : ''}
  </dl>
  <div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr>
    <th>Funcionário</th><th>Em que foi</th><th class="cc-num">Média por mês</th><th class="cc-num">Total</th></tr></thead><tbody>''',
    );
    for (final p in g.pessoas) {
      final tipos = nomesResumidos([for (final t in p.porTipo) t.conta]);
      buffer.writeln(
        '<tr><td><a href="${_link({'pessoa_id': '${p.pessoa.id}'})}">${esc(p.pessoa.nome)}</a>'
        '${p.pessoa.ativo ? '' : '<small>Não está mais na fazenda</small>'}</td>'
        '<td>${esc(tipos)}${p.colheita > 0 ? '<small>Colheita: ${esc(reais(p.colheita))}, fora do total</small>' : ''}</td>'
        '<td class="cc-num" data-rotulo="Média por mês">${esc(reais(p.mediaPorMes))}</td>'
        '<td class="cc-num" data-rotulo="Total">${esc(reais(p.total))}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div></section>');
  }

  void _daPessoa(StringBuffer buffer, PessoaEquipe um) {
    final resumo = gastos.daPessoa(um.id!);
    final voltar =
        '<p class="cc-antes cc-no-print"><a href="${_link({'pessoa_id': null})}">Ver todos os funcionários</a></p>';
    if (resumo == null) {
      buffer.writeln(voltar);
      escreverVazio(
        buffer,
        titulo:
            'Nenhum gasto de ${um.nome} em '
            '${mesesPorExtenso(gastos.de, gastos.ate)}',
      );
      return;
    }
    buffer.writeln('''
<section aria-labelledby="titulo-pessoa">
  $voltar
  <div class="cc-table-header">
    <h2 id="titulo-pessoa">${esc(um.nome)}, ${esc(mesesPorExtenso(gastos.de, gastos.ate))}</h2>
    <p>Além do salário, que não entra aqui.</p>
  </div>
  <dl class="cc-resumo">
    <div><dt>Total</dt><dd>${esc(reais(resumo.total))}</dd></div>
    <div><dt>Média por mês</dt><dd>${esc(reais(resumo.mediaPorMes))}<small>em ${contar(resumo.porMes.length, 'mês', 'meses')}</small></dd></div>
    ${gastos.quantosComGasto > 1 ? '<div><dt>Média de todos, por mês</dt><dd>${esc(reais(gastos.mediaPorFuncionario))}</dd></div>' : ''}
    ${resumo.colheita > 0 ? '<div><dt>Pago pela colheita, à parte</dt><dd>${esc(reais(resumo.colheita))}</dd></div>' : ''}
  </dl>
  <p class="cc-abaixo cc-no-print"><a href="${linkDosGastos('extrato', mais: {'de': gastos.de.iso, 'ate': gastos.ate.iso, 'pessoa_id': '${um.id}'})}">Ver gasto por gasto no extrato</a></p>
</section>''');
    if (resumo.total <= 0) {
      return;
    }
    buffer.writeln('<div class="cc-grid-2">');
    _barras(buffer, 'por-tipo', 'Em que foi', 'Tipo', [
      for (final t in resumo.porTipo) (nome: t.conta, valor: t.valor),
    ]);
    _barras(buffer, 'por-mes', 'Mês a mês', 'Mês', [
      for (final m in resumo.porMes) (nome: m.mes.porExtenso, valor: m.valor),
    ]);
    buffer.writeln('</div>');
  }

  static void _barras(
    StringBuffer buffer,
    String id,
    String titulo,
    String rotulo,
    List<({String nome, double valor})> linhas,
  ) {
    buffer.writeln('''
<section aria-labelledby="titulo-$id">
  <div class="cc-table-header"><h2 id="titulo-$id">$titulo</h2></div>''');
    escreverBarras(buffer, rotulo: rotulo, linhas: linhas);
    buffer.writeln('</section>');
  }
}
