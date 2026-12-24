import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/campos_do_gasto.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';

/// **Lançar gasto**: o que foi, quanto custou e como pagou.
class LancarGasto extends ParteDosGastos {
  final DateTime hoje;
  final OpcoesDosGastos opcoes;

  /// Os últimos lançados, do mais novo para o mais antigo.
  final List<ContaDoMes> ultimos;

  /// O gasto é esta saída do banco, que ninguém tinha lançado.
  final SituacaoDaSaida? saida;

  /// O gasto de outra saída com o mesmo texto do banco, para sugerir o tipo.
  final ContaDoMes? parecido;

  /// O gasto fixo que faltou em um mês.
  final FixoDoMes? fixo;

  /// O que já veio do endereço (o tipo e o mês).
  final String? conta;
  final Competencia? mes;

  /// De onde a pessoa veio, para voltar lá depois de salvar.
  final String? volta;

  /// As fotos que já chegaram, quando o gasto voltou para conferir.
  final String? tokenDasFotos;
  final List<String> fotos;
  final bool pedirConferencia;

  const LancarGasto({
    required this.hoje,
    required this.opcoes,
    required this.ultimos,
    this.saida,
    this.parecido,
    this.fixo,
    this.conta,
    this.mes,
    this.volta,
    this.tokenDasFotos,
    this.fotos = const [],
    this.pedirConferencia = false,
  });

  @override
  String get aba => 'lancar';

  /// Se as fotos forem grandes demais, os campos não chegam a ser lidos: o que
  /// está no endereço diz para onde voltar.
  String get _acao {
    final daqui = {'id_saida': ?saida?.saida.id?.toString(), 'volta': ?volta};
    return esc(
      Uri(
        path: '/acao/gastos/lancar',
        queryParameters: daqui.isEmpty ? null : daqui,
      ),
    );
  }

  @override
  void desenhar(StringBuffer buffer) {
    final daSaida = saida;
    final doMes = mes == null || mes!.contem(hoje) ? null : mes;
    final gasto = GastoNaTela(
      conta: conta ?? parecido?.conta,
      valor: daSaida?.falta,
      data: daSaida?.saida.data ?? hoje,
      mes: doMes,
    );
    buffer.writeln('<div class="cc-grid-2 cc-grid-lista">');
    buffer.writeln(
      '''
<form method="post" action="$_acao" enctype="multipart/form-data" class="cc-ficha" data-gasto data-rascunho>
  ${volta == null ? '' : campoVolta(volta!)}
  ${tokenDasFotos == null ? '' : '<input type="hidden" name="fotos" value="${esc(tokenDasFotos)}" data-fora-do-rascunho>'}''',
    );
    if (daSaida != null) {
      final s = daSaida.saida;
      buffer.writeln(
        '''
  <input type="hidden" name="id_saida" value="${s.id}">
  <input type="hidden" name="texto_do_banco" value="${esc(s.historico)}">
  <p class="cc-antes">Do banco saíram <strong>${esc(reais(s.valor))}</strong> em ${formatarData(s.data)}: ${esc(s.historico)}.${daSaida.falta < s.valor ? ' Falta lançar ${esc(reais(daSaida.falta))}.' : ''}</p>''',
      );
    }
    if (fixo case final f?) {
      buffer.writeln('<p class="cc-antes">${esc(f.frase)}</p>');
    }
    buffer.writeln(
      '<section class="cc-parte" aria-labelledby="titulo-o-gasto">'
      '<h2 id="titulo-o-gasto">O gasto</h2>',
    );
    escreverOQueFoi(buffer, opcoes, gasto, id: 'lg');
    buffer.writeln(
      '</section><section class="cc-parte" aria-labelledby="titulo-pagamento">'
      '<h2 id="titulo-pagamento">Pagamento</h2>',
    );
    final forma = daSaida == null
        ? null
        : formaPeloTexto(daSaida.saida.historico);
    escreverComoPagou(
      buffer,
      id: 'lg',
      forma: forma,
      numeroCheque: forma == FormaPagamento.cheque
          ? daSaida!.saida.documento
          : '',
      banco: opcoes.bancoDoCheque,
      podeFaltar: daSaida == null,
    );
    buffer.writeln('''
  <div class="cc-field cc-campo-curto" data-so-se="forma=$aindaNaoPago">
    <label class="cc-label" for="lg_vencimento">Vence em (se tiver dia)</label>
    <input id="lg_vencimento" class="cc-input" type="date" name="vencimento">
  </div>''');
    escreverFotos(buffer, id: 'lg', jaEnviadas: fotos);
    buffer.writeln('</section>');
    escreverDeQuem(buffer, opcoes.pessoas, id: 'lg');
    escreverMaisDetalhes(
      buffer,
      gasto,
      id: 'lg',
      diaDoPagamento: daSaida == null,
    );
    buffer.writeln('''
  ${caixaConferi(mostrar: pedirConferencia, texto: 'Conferi, pode salvar')}
  <button type="submit" class="cc-btn cc-btn--principal">Salvar gasto</button>
</form>''');
    _ultimos(buffer);
    buffer.writeln('</div>');
  }

  void _ultimos(StringBuffer buffer) {
    buffer.writeln(
      '<section aria-labelledby="titulo-ultimos">'
      '<div class="cc-table-header"><h2 id="titulo-ultimos">Últimos lançados</h2></div>',
    );
    if (ultimos.isEmpty) {
      buffer.writeln('<p>O que você salvar aparece aqui.</p></section>');
      return;
    }
    buffer.writeln('<ul class="cc-lista">');
    for (final g in ultimos) {
      buffer.writeln(
        '<li><span>${tituloDoGasto(g)}</span>'
        '<span class="cc-num">${esc(reais(g.valor))}</span></li>',
      );
    }
    buffer.writeln('''
</ul>
<p class="cc-abaixo"><a href="${linkDosGastos('extrato')}">Ver o extrato do mês</a></p>
</section>''');
  }
}
