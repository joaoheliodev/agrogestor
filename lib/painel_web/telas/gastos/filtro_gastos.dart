/// Os meses e o recorte escolhidos no endereço da tela **Gastos**, lidos e
/// escritos do mesmo jeito na tela, na planilha e no PDF.
library;

import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

typedef Meses = ({Competencia de, Competencia ate});
typedef PeriodoPronto = ({String texto, Meses meses});

Meses _ano(int ano) => (de: Competencia(ano, 1), ate: Competencia(ano, 12));

/// Os períodos que mais se procuram no extrato.
List<PeriodoPronto> periodosDoExtrato(DateTime hoje) {
  final este = Competencia.de(hoje);
  final passado = este.anterior;
  return [
    (texto: 'Este mês', meses: (de: este, ate: este)),
    (texto: 'Mês passado', meses: (de: passado, ate: passado)),
    (texto: 'Este ano', meses: _ano(hoje.year)),
    (texto: 'Ano passado', meses: _ano(hoje.year - 1)),
  ];
}

/// Os períodos que servem para uma média: um mês só não diz nada.
List<PeriodoPronto> periodosDaMedia(DateTime hoje) {
  final ate = Competencia.de(hoje);
  return [
    (
      texto: 'Últimos 12 meses',
      meses: (de: Competencia(ate.ano - 1, ate.mes).seguinte, ate: ate),
    ),
    (texto: 'Este ano', meses: _ano(hoje.year)),
    (texto: 'Ano passado', meses: _ano(hoje.year - 1)),
  ];
}

/// Um botão para cada período pronto, com o escolhido marcado.
void escreverPeriodos(
  StringBuffer buffer,
  List<PeriodoPronto> prontos, {
  required Meses escolhido,
  required String Function(Map<String, String?> meses) link,
}) {
  buffer.writeln(
    '<div class="cc-chip-list" role="group" aria-label="Período">',
  );
  final jaTem = <Meses>{};
  for (final p in prontos) {
    // Em dezembro, os últimos 12 meses e este ano são os mesmos meses.
    if (!jaTem.add(p.meses)) {
      continue;
    }
    final href = link({'de': p.meses.de.iso, 'ate': p.meses.ate.iso});
    buffer.writeln(
      '<a class="cc-chip-btn" href="$href"'
      '${p.meses == escolhido ? ' aria-current="true"' : ''}>${esc(p.texto)}</a>',
    );
  }
  buffer.writeln('</div>');
}

/// Os campos de escolher outro período, com os nomes que [lerMeses] entende.
String camposDosMeses(Meses meses, {required String id}) =>
    '''
<div class="cc-field">
  <label class="cc-label" for="${id}_de">Do mês</label>
  <input id="${id}_de" class="cc-input" type="month" name="de" value="${meses.de.iso}" placeholder="Ex.: 01/2026">
</div>
<div class="cc-field">
  <label class="cc-label" for="${id}_ate">Até o mês</label>
  <input id="${id}_ate" class="cc-input" type="month" name="ate" value="${meses.ate.iso}" placeholder="Ex.: 12/2026">
</div>''';

/// Os meses do endereço. Sem nenhum, os de [padrao].
Meses lerMeses(Map<String, String> q, {required Meses padrao}) {
  final de = Competencia.ler(q['de'] ?? '');
  final ate = Competencia.ler(q['ate'] ?? '');
  if (de == null && ate == null) {
    return padrao;
  }
  final inicio = de ?? ate!;
  final fim = ate ?? inicio;
  return inicio.compareTo(fim) <= 0
      ? (de: inicio, ate: fim)
      : (de: fim, ate: inicio);
}

/// Uma palavra procurada maior que isto não acha nada e não cabe no título.
const int _maiorPalavra = 80;

FiltroGastos lerFiltroGastos(Map<String, String> q, {required DateTime hoje}) {
  String? texto(String campo) {
    final valor = q[campo]?.trim() ?? '';
    return valor.isEmpty ? null : valor;
  }

  final palavra = texto('texto') ?? '';

  final (:de, :ate) = lerMeses(q, padrao: periodosDoExtrato(hoje).first.meses);
  return FiltroGastos(
    de: de,
    ate: ate,
    conta: texto('conta'),
    idPessoa: int.tryParse(q['pessoa_id'] ?? ''),
    forma: FormaPagamento.ler(q['forma'] ?? ''),
    situacao: SituacaoNoExtrato.deCodigo(q['situacao']),
    texto: palavra.length > _maiorPalavra
        ? palavra.substring(0, _maiorPalavra)
        : palavra,
  );
}

/// "Extrato de dezembro de 2026, só Combustível, de Fulano". [pessoas] são os
/// nomes da equipe pelo número.
String tituloDoExtrato(FiltroGastos f, Map<int, String> pessoas) => [
  'Extrato de ${mesesPorExtenso(f.de, f.ate)}',
  if (f.conta != null) 'só ${f.conta}',
  if (pessoas[f.idPessoa] case final nome?) 'de $nome',
  if (f.forma != null) 'pago em ${f.forma!.texto}',
  if (f.situacao != null) f.situacao!.texto.toLowerCase(),
  if (f.texto.isNotEmpty) 'com "${f.texto}"',
].join(', ');

/// O período de um [filtro].
Meses mesesDoFiltro(FiltroGastos filtro) => (de: filtro.de, ate: filtro.ate);

/// O [filtro] como ele vai no endereço.
Map<String, String?> parametrosDoFiltro(FiltroGastos filtro) => {
  'de': filtro.de.iso,
  'ate': filtro.ate.iso,
  'conta': filtro.conta,
  'pessoa_id': filtro.idPessoa?.toString(),
  'forma': filtro.forma?.texto,
  'situacao': filtro.situacao?.codigo,
  'texto': filtro.texto,
};
