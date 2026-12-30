import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';

/// Quantas mudanças de peso e valor cabem em cada página.
const medidasPorPagina = 50;

/// **Peso e valor**: quanto pesa e quanto vale 1 alqueire de cada talhão, com
/// a data em que passou a valer.
class PesoEValor extends ParteDaColheita {
  final DateTime hoje;
  final List<Talhao> talhoes;

  /// Todas as medidas, da mais nova para a mais antiga.
  final List<MedidaAlqueire> medidas;
  final int pagina;
  final bool pedirConferencia;

  /// O dia em que o peso ou o valor começa a faltar, para quem vem de um aviso
  /// ([linkDoPesoEValor]). A tabela mostra o que valia nesse dia.
  final DateTime? desde;

  const PesoEValor({
    required this.hoje,
    required this.talhoes,
    required this.medidas,
    this.desde,
    this.pagina = 1,
    this.pedirConferencia = false,
  });

  @override
  String get aba => 'medidas';

  /// Na primeira vez, desde o começo do ano: pega a colheita que já foi
  /// lançada. Depois, a partir do dia do aviso, ou de hoje.
  DateTime get _valeDesde {
    final comecoDoAno = DateTime(hoje.year);
    final pedido = desde ?? hoje;
    return medidas.isEmpty && pedido.isAfter(comecoDoAno)
        ? comecoDoAno
        : pedido;
  }

  @override
  void desenhar(StringBuffer buffer) {
    if (talhoes.isEmpty) {
      escreverVazio(
        buffer,
        titulo: 'Nenhum talhão cadastrado',
        textoHtml:
            'Cadastre os talhões em <a href="${linkDaAba('cadastros', parametros: {'ver': 'talhoes'})}">Cadastros</a>.',
      );
      return;
    }
    buffer.writeln('<div class="cc-stack">');
    _tabela(buffer);
    _historico(buffer);
    buffer.writeln('</div>');
  }

  void _tabela(StringBuffer buffer) {
    buffer.writeln(
      '''
<form method="post" action="/acao/colheita/medidas" class="cc-ficha cc-ficha--estreita" data-rascunho>
  <section class="cc-parte" aria-labelledby="titulo-medidas">
  <h2 id="titulo-medidas">Peso e valor de 1 alqueire</h2>
  ${desde == null ? '' : '<input type="hidden" name="era_desde" value="${dataIso(desde!)}">'}
  <div class="cc-field">
    <label class="cc-label" for="md_desde">Vale a partir de</label>
    <input id="md_desde" class="cc-input cc-campo-curto" type="date" name="desde" value="${dataIso(_valeDesde)}" aria-describedby="md_desde_ajuda" required>
    <p id="md_desde_ajuda" class="cc-ajuda-campo">O que foi colhido antes desse dia continua com o peso e o valor antigos.</p>
  </div>
  <div class="cc-filtros cc-antes" data-mesmo-valor hidden>
    <div class="cc-field">
      <label class="cc-label" for="md_todos">Mesmo valor em todos (R\$)</label>
      <input id="md_todos" class="cc-input" type="text" inputmode="decimal" autocomplete="off">
    </div>
    <button type="button" class="cc-btn cc-btn--secundario">Repetir em todos</button>
  </div>
  <table class="cc-tabela cc-tabela--linhas cc-antes"><thead><tr>
    <th>Talhão</th><th class="cc-num">Peso (kg)</th><th class="cc-num">Valor (R\$)</th></tr></thead><tbody>''',
    );
    for (final t in talhoes) {
      final m = MedidaDoDia.em(medidas, t.id!, desde ?? hoje);
      final nome = esc(t.nome);
      final peso = _campo(
        'peso_${t.id}',
        m.pesoKg,
        rotulo: 'Peso de 1 alqueire do talhão $nome, em quilos',
      );
      final valor = _campo(
        'valor_${t.id}',
        m.valor,
        rotulo: 'Valor de 1 alqueire do talhão $nome, em reais',
      );
      buffer.writeln(
        '<tr><td><strong>$nome</strong><small>${esc(t.area.nome)}</small></td>'
        '<td class="cc-num">$peso</td><td class="cc-num">$valor</td></tr>',
      );
    }
    buffer.writeln('''
  </tbody></table>
  </section>
  ${caixaConferi(mostrar: pedirConferencia, texto: 'Conferi, pode salvar')}
  <button type="submit" class="cc-btn cc-btn--principal">Salvar</button>
</form>''');
  }

  /// O número que já vale, para mudar. O `era_` diz ao servidor em quais a
  /// pessoa mexeu.
  static String _campo(String nome, double? valor, {required String rotulo}) {
    final texto = valor == null ? '' : quantidadeBr(valor, 2);
    return '<input type="hidden" name="era_$nome" value="$texto">'
        '<input class="cc-input cc-input--numero" type="text" '
        'inputmode="decimal" name="$nome" value="$texto" autocomplete="off" '
        'aria-label="$rotulo">';
  }

  void _historico(StringBuffer buffer) {
    if (medidas.isEmpty) {
      return;
    }
    final paginas = (medidas.length / medidasPorPagina).ceil();
    final atual = pagina.clamp(1, paginas);
    final nomes = {for (final t in talhoes) t.id!: t.nome};
    buffer.writeln('''
<details class="cc-abrir" id="sec-mudancas"${pagina > 1 ? ' open' : ''}>
  <summary>O que já foi anotado</summary>
  <div>
  <div class="cc-table-scroll"><table class="cc-tabela"><thead><tr>
    <th>A partir de</th><th>Talhão</th><th class="cc-num">Peso</th><th class="cc-num">Valor</th>
    <th><span class="cc-so-leitor">Tirar</span></th></tr></thead><tbody>''');
    for (final m
        in medidas
            .skip((atual - 1) * medidasPorPagina)
            .take(medidasPorPagina)) {
      final nome = esc(nomes[m.talhaoId] ?? 'Talhão #${m.talhaoId}');
      buffer.writeln(
        '<tr><td>${formatarData(m.valeDesde)}</td><td><strong>$nome</strong></td>'
        '<td class="cc-num">${m.pesoKg == null ? '' : '${quantidadeBr(m.pesoKg!, 2)} kg'}</td>'
        '<td class="cc-num">${m.valor == null ? '' : esc(reais(m.valor!))}</td>'
        '<td><form method="post" action="/acao/colheita/tirar-medida">'
        '<input type="hidden" name="medida_id" value="${m.id}">'
        '<button type="submit" class="cc-btn cc-btn--texto cc-btn-sm" aria-label="Tirar o que foi anotado para $nome a partir de ${formatarData(m.valeDesde)}">Tirar</button></form></td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
    escreverPaginas(
      buffer,
      pagina: atual,
      totalPaginas: paginas,
      link: (p) => linkDaColheita(
        'medidas',
        mais: {'pagina': '$p'},
        ancora: 'sec-mudancas',
      ),
    );
    buffer.writeln('</div></details>');
  }
}
