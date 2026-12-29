import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';

/// **Acertar a turma toda** (`ver=turma`): os dias, a forma de pagamento e quem
/// recebe, para fechar tudo de uma vez. Cada pessoa fica com o seu recibo.
class AcertoDaTurma extends ParteDaColheita {
  final DateTime hoje;

  /// Os dias escolhidos.
  final DateTime de;
  final DateTime ate;

  /// Quem colheu nesses dias e ainda não recebeu, só com o que é deles.
  final List<ContaDaPessoa> contas;

  /// Talhões em que falta o peso ou o valor do alqueire.
  final List<String> semMedida;

  /// Banco do último cheque lançado, para não escrever de novo.
  final String? bancoDoCheque;
  final bool pedirConferencia;

  const AcertoDaTurma({
    required this.hoje,
    required this.de,
    required this.ate,
    required this.contas,
    this.semMedida = const [],
    this.bancoDoCheque,
    this.pedirConferencia = false,
  });

  @override
  String get aba => 'acerto';

  @override
  void desenhar(StringBuffer buffer) {
    buffer.writeln('''
<div class="cc-table-header cc-table-header--linha">
  <h2>Acertar a turma toda</h2>
  <p><a href="${linkDaColheita('acerto')}">Voltar para a lista</a></p>
</div>
<form method="get" action="/" class="cc-filtros cc-periodo" data-periodo-da-turma>
  <input type="hidden" name="aba" value="colheita">
  <input type="hidden" name="ver" value="turma">
  <div class="cc-field">
    <label class="cc-label" for="tu_de">Pagar os dias de</label>
    <input id="tu_de" class="cc-input" type="date" name="de" value="${dataIso(de)}" required>
  </div>
  <div class="cc-field">
    <label class="cc-label" for="tu_ate">até</label>
    <input id="tu_ate" class="cc-input" type="date" name="ate" value="${dataIso(ate)}" required>
  </div>
  <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
</form>''');
    if (contas.isEmpty) {
      escreverVazio(
        buffer,
        titulo: 'Ninguém tem colheita para receber nesses dias',
        textoHtml: 'Escolha outros dias e toque em Mostrar.',
      );
      return;
    }
    if (semMedida.isNotEmpty) {
      buffer.writeln('<div class="cc-antes">');
      escreverFaltaMedida(buffer, semMedida);
      buffer.writeln('</div>');
    }
    _acerto(buffer);
  }

  void _acerto(StringBuffer buffer) {
    buffer.writeln('''
<form method="post" action="/acao/colheita/turma" class="cc-aplicar" data-turma data-rascunho>
  <input type="hidden" name="de" value="${dataIso(de)}">
  <input type="hidden" name="ate" value="${dataIso(ate)}">
  <div class="cc-ficha">
    <section class="cc-parte" aria-labelledby="titulo-pagamento-turma">
      <h2 id="titulo-pagamento-turma">Pagamento</h2>
      <div class="cc-field cc-campo-curto">
        <label class="cc-label" for="tu_data">Dia do pagamento</label>
        <input id="tu_data" class="cc-input" type="date" name="data" value="${dataIso(hoje)}" required>
      </div>
      <fieldset class="cc-area-group" data-se-tem-que-pagar>''');
    escreverFormas(buffer);
    buffer.writeln(
      '''
        <div ${soParaA(FormaPagamentoColheita.cheque)}>
          <div class="cc-form-grid cc-form-grid--curto">${camposDoCheque('tu', banco: bancoDoCheque)}</div>
          <p>Um cheque para cada pessoa: o número vai na lista abaixo.</p>
        </div>
      </fieldset>
    </section>
    <section class="cc-parte" aria-labelledby="titulo-quem-recebe">
      <h2 id="titulo-quem-recebe">Quem vai receber</h2>
      <p class="cc-antes">${_dias()} ${contas.any((c) => c.desconto > 0) ? 'O adiantamento já está descontado. ' : ''}Para pagar alguém de outro jeito, desmarque e faça depois.</p>''',
    );
    _pessoas(buffer);
    buffer.writeln('''
    </section>
  </div>
  <aside class="cc-aplicar__conta" aria-labelledby="titulo-conta-turma">
    <h2 id="titulo-conta-turma" class="cc-section-title">Conta do acerto</h2>
    <p data-conta-vazia hidden>Marque pelo menos uma pessoa.</p>
    <dl class="cc-conta" data-conta aria-live="polite" hidden></dl>
    <p class="cc-abaixo" role="status" data-mudou-os-dias hidden>Você mudou os dias. Toque em Mostrar para refazer a lista.</p>
    ${caixaConferi(mostrar: pedirConferencia, texto: 'Conferi, pode fechar')}
    <button type="submit" class="cc-btn cc-btn--principal">Fechar acerto da turma</button>
  </aside>
</form>''');
  }

  String _dias() => de == ate
      ? 'Cada pessoa recebe o que colheu em ${formatarData(de)}.'
      : 'Cada pessoa recebe tudo o que colheu de ${formatarData(de)} a '
            '${formatarData(ate)}.';

  void _pessoas(StringBuffer buffer) {
    final lista = [...contas]
      ..sort(
        (a, b) =>
            normalizar(a.pessoa.nome).compareTo(normalizar(b.pessoa.nome)),
      );
    if (lista.length > 12) {
      buffer.writeln('''
<div class="cc-field cc-busca">
  <label class="cc-label" for="busca_turma">Buscar pessoa</label>
  <input id="busca_turma" class="cc-input" type="search" data-filtra="tabela_turma">
</div>''');
    }
    buffer.writeln(
      '''
<table class="cc-tabela cc-tabela--linhas cc-tabela--dias" id="tabela_turma" data-marcar-todos><thead><tr>
  <th>Pessoa</th><th><span class="cc-so-leitor">Chave Pix ou cheque</span></th><th class="cc-num">Vai receber</th></tr></thead><tbody>''',
    );
    for (final conta in lista) {
      _linha(buffer, conta);
    }
    buffer.writeln(
      '''
</tbody></table>
<p class="cc-abaixo" data-sem-resultado="tabela_turma" hidden>Ninguém com esse nome para receber.</p>''',
    );
  }

  void _linha(StringBuffer buffer, ContaDaPessoa conta) {
    final p = conta.pessoa;
    final nome = esc(p.nome);
    final dias = contar(conta.dias.length, 'dia', 'dias');
    final celulas = conta.diaSemValor != null
        ? [
            '<td><span class="cc-check-card"><input type="checkbox" disabled aria-label="$nome, falta o valor">'
                '<span>$nome<small>$dias</small></span></span></td>',
            '<td></td>',
            '<td class="cc-num">${etiqueta('Falta o valor', Tom.pendente)}</td>',
          ]
        : [
            '<td><label class="cc-check-card"><input type="checkbox" name="pessoa_id" value="${p.id}" checked '
                'data-alqueires="${centesimos(conta.alqueires)}" data-colheita="${centesimos(conta.colheita)}" data-desconto="${centesimos(conta.desconto)}">'
                '<span>$nome<small class="cc-inteiro">$dias, ${quantidadeBr(conta.alqueires, 2)} alq.</small></span></label>'
                '<input type="hidden" name="visto_${p.id}" value="${retratoDaConta(conta)}" data-fora-do-rascunho></td>',
            '<td>${conta.aPagar > 0 ? _comoRecebe(p) : ''}</td>',
            '<td class="cc-num">${esc(reais(conta.aPagar))}${_jaRecebeu(conta.desconto)}</td>',
          ];
    buffer.writeln('<tr data-busca="$nome">${celulas.join()}</tr>');
  }

  /// O adiantamento, que já saiu do valor a receber.
  static String _jaRecebeu(double desconto) => desconto == 0
      ? ''
      : '<small>já recebeu ${esc(reais(desconto)).replaceAll(' ', '&nbsp;')}</small>';

  /// A chave Pix, ou o campo para ela quando falta no cadastro, e o campo do
  /// número do cheque. Aparece só o da forma escolhida.
  static String _comoRecebe(PessoaEquipe p) {
    const pix = FormaPagamentoColheita.pix;
    const cheque = FormaPagamentoColheita.cheque;
    return [
      p.chavePix != null
          ? '<p ${soParaA(pix)}>Chave Pix: ${esc(p.chavePix)}</p>'
          : _campo(pix, 'Chave Pix', p, nome: 'chave_${p.id}', maximo: 77),
      _campo(cheque, 'Cheque nº', p, nome: 'cheque_${p.id}', maximo: 20),
    ].join();
  }

  static String _campo(
    FormaPagamentoColheita forma,
    String rotulo,
    PessoaEquipe p, {
    required String nome,
    required int maximo,
  }) =>
      '<label class="cc-campo-na-linha" ${soParaA(forma)}><span>$rotulo</span>'
      '<input class="cc-input" type="text" name="$nome" maxlength="$maximo" autocomplete="off" '
      'aria-label="$rotulo de ${esc(p.nome)}" data-obrigatorio></label>';
}
