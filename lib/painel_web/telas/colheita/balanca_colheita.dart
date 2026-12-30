import 'package:caderno_fazenda/balanca/balanca_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show hojeEmBrasilia;
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';

/// Quantos arquivos cabem em cada página da lista.
const arquivosPorPagina = 20;

/// **Balança**: traz o arquivo da balança e mostra os que já foram guardados.
class BalancaDaColheita extends ParteDaColheita {
  final List<ImportacaoBalanca> arquivos;
  final int total;
  final int pagina;

  /// O arquivo que a pessoa estava conferindo já saiu da espera.
  final bool passouDaHora;

  const BalancaDaColheita({
    required this.arquivos,
    required this.total,
    required this.pagina,
    this.passouDaHora = false,
  });

  @override
  String get aba => 'balanca';

  @override
  void desenhar(StringBuffer buffer) {
    buffer.writeln('<div class="cc-stack">');
    if (passouDaHora) {
      escreverAviso(
        buffer,
        tom: Tom.pendente,
        titulo: 'Escolha o arquivo de novo',
        detalheHtml:
            'O que você estava conferindo já foi guardado, ou ficou aberto '
            'por mais de uma hora.',
      );
    }
    buffer.writeln('''
<section class="cc-ficha cc-ficha--media cc-no-print" aria-labelledby="titulo-trazer-balanca">
  <h2 id="titulo-trazer-balanca" class="cc-section-title">Trazer o arquivo da balança</h2>
  <p class="cc-section-subtitle">O sistema mostra o que tem nele antes de guardar.${arquivos.isEmpty ? '' : ' Pode repetir dias que já trouxe: nada fica em dobro.'}</p>
  <form method="post" action="/acao/colheita/balanca-previa" enctype="multipart/form-data">
    <div class="cc-field">
      <label class="cc-label" for="bal_arquivo">Arquivo da balança, em CSV</label>
      <input id="bal_arquivo" class="cc-input" type="file" name="arquivo" accept=".csv,text/csv" aria-describedby="bal_arquivo_ajuda" required>
      <p id="bal_arquivo_ajuda" class="cc-ajuda-campo">Mande do jeito que a balança exportou. Abrir e salvar no Excel estraga as horas e os pesos.</p>
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Conferir o arquivo</button>
  </form>
</section>''');
    if (arquivos.isNotEmpty) {
      _guardados(buffer);
    }
    buffer.writeln('</div>');
  }

  void _guardados(StringBuffer buffer) {
    buffer.writeln(
      '''
<section id="sec-arquivos" aria-labelledby="titulo-arquivos">
  <div class="cc-table-header"><h2 id="titulo-arquivos">Arquivos guardados</h2></div>
  <div class="cc-table-scroll"><table class="cc-tabela cc-tabela--fichas"><thead><tr>
    <th>Dias</th><th class="cc-num">Pesagens</th><th class="cc-num">Pessoas</th><th class="cc-num">Quilos</th><th class="cc-num">Alqueires</th><th>Guardado</th></tr></thead><tbody>''',
    );
    for (final a in arquivos) {
      final soma = a.soma;
      final link = linkDaColheita('balanca', mais: {'arquivo': '${a.id}'});
      buffer.writeln(
        '<tr><td><a href="$link"><strong>${diasDaBalanca(a)}</strong></a>'
        '${a.desfeita ? ' ${etiqueta('Desfeito', Tom.erro)}' : ''}</td>'
        '<td class="cc-num" data-rotulo="Pesagens">${quantidadeBr(soma.pesagens.toDouble())}</td>'
        '<td class="cc-num" data-rotulo="Pessoas">${soma.pessoas}</td>'
        '<td class="cc-num" data-rotulo="Quilos">${quantidadeBr(soma.quilos, 2)}</td>'
        '<td class="cc-num" data-rotulo="Alqueires">${quantidadeBr(soma.alqueires, 2)}</td>'
        '<td data-rotulo="Guardado">${_quando(a.quando, a.por)}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
    escreverPaginas(
      buffer,
      pagina: pagina,
      totalPaginas: (total / arquivosPorPagina).ceil(),
      link: (p) => linkDaColheita(
        'balanca',
        mais: {'pagina': '$p'},
        ancora: 'sec-arquivos',
      ),
      anterior: 'Mais novos',
      proxima: 'Mais antigos',
    );
    buffer.writeln('</section>');
  }
}

/// "em 20/08/2026, por Fulana", no horário da fazenda.
String _quando(DateTime quando, String por) =>
    '${formatarData(hojeEmBrasilia(quando))}, por ${esc(por)}';

/// Quem guardou o arquivo e quando.
String quandoFoiGuardado(ImportacaoBalanca i) =>
    'Guardado em ${_quando(i.quando, i.por)}';

/// Quem desfez o arquivo e quando.
String quandoFoiDesfeito(ImportacaoBalanca i) =>
    'Desfeito em ${_quando(i.desfeitaEm!, i.desfeitaPor!)}';

/// Os dias do arquivo: "10/08/2026 a 12/08/2026".
String diasDaBalanca(ImportacaoBalanca i) =>
    deUmDiaAOutro(i.primeiroDia, i.ultimoDia);

/// "10/08/2026 a 12/08/2026", ou só o dia quando é um.
String deUmDiaAOutro(DateTime de, DateTime ate) =>
    de == ate ? formatarData(de) : '${formatarData(de)} a ${formatarData(ate)}';

/// "16 pesagens, 3.968 kg, 131,7 alqueires".
String somaPorExtenso(SomaDaBalanca soma) =>
    '${contar(soma.pesagens, 'pesagem', 'pesagens')}, '
    '${quantidadeBr(soma.quilos, 2)} kg, '
    '${alqueiresPorExtenso(soma.alqueires)}';

/// Quanto pesou 1 alqueire nessas pesagens: `32 kg` ou `26 a 33 kg`.
String pesoDoAlqueire(List<double> pesos) {
  final emOrdem = [...pesos]..sort();
  final menor = quantidadeBr(emOrdem.first, 2);
  final maior = quantidadeBr(emOrdem.last, 2);
  return menor == maior ? '$menor&nbsp;kg' : '$menor a $maior&nbsp;kg';
}
