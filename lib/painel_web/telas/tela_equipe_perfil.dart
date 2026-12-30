import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/equipe/atestado.dart';
import 'package:caderno_fazenda/equipe/dias_da_pessoa.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart' show Competencia;
import 'package:caderno_fazenda/folha/salarios.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart'
    show mesmoNome, primeiraMaiuscula;
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart'
    show contar, dinheiroNoCampo;
import 'package:caderno_fazenda/painel_web/telas/tela_equipe.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe_pessoas.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_folha.dart';

/// O perfil de uma pessoa da equipe, com o [mes] que está na tela.
class DadosPerfil {
  final PessoaEquipe pessoa;
  final Competencia mes;
  final DateTime hoje;

  /// O que se sabe dos dias dela no ano inteiro do [mes].
  final DiasDaPessoa ano;

  /// Todos os atestados, do mais novo para o mais antigo.
  final List<Atestado> atestados;

  /// Se quem está vendo pode abrir o salário: o dono, no perfil de um fixo.
  final bool temSalario;

  /// A parte do salário, quando é ela que está aberta.
  final DadosSalario? salario;

  const DadosPerfil({
    required this.pessoa,
    required this.mes,
    required this.hoje,
    required this.ano,
    required this.atestados,
    required this.temSalario,
    this.salario,
  });

  DiasDaPessoa get doMes =>
      ano.entre(DateTime(mes.ano, mes.mes), DateTime(mes.ano, mes.mes + 1, 0));

  /// Endereço deste perfil, no mesmo mês ou em [outro].
  String link({Competencia? outro, bool? salario}) => linkDaAba(
    'equipe',
    parametros: {
      'ver': 'perfil',
      'pessoa_id': '${pessoa.id}',
      'mes': (outro ?? mes).iso,
      if (salario ?? this.salario != null) 'parte': 'salario',
    },
  );

  /// Os campos escondidos que dizem de quem é o formulário e o mês da tela.
  String get camposDoLugar =>
      '<input type="hidden" name="pessoa_id" value="${pessoa.id}">'
      '<input type="hidden" name="mes" value="${mes.iso}">';
}

/// O salário de um fixo: fechado até o dono digitar a senha de novo.
class DadosSalario {
  final EstadoTelaFolha estado;
  final String? motivoDesligada;

  /// Do mais novo para o mais antigo.
  final List<Salario> salarios;

  const DadosSalario({
    required this.estado,
    this.motivoDesligada,
    this.salarios = const [],
  });
}

/// O **perfil** de uma pessoa: o cadastro, os dias que foi e os que faltou, os
/// atestados e, para o dono, o salário.
void renderizarPerfil(
  StringBuffer buffer,
  DadosTelaEquipe tela,
  DadosPerfil perfil,
) {
  _cabeca(buffer, tela, perfil.pessoa);
  if (perfil.temSalario) {
    escreverAbas(
      buffer,
      rotulo: 'Partes do perfil',
      abas: [
        (
          href: perfil.link(salario: false),
          texto: 'Dias, faltas e atestados',
          atual: perfil.salario == null,
        ),
        (
          href: perfil.link(salario: true),
          texto: 'Salário bruto e líquido',
          atual: perfil.salario != null,
        ),
      ],
    );
  }
  if (perfil.salario case final salario?) {
    _salario(buffer, perfil, salario);
  } else {
    _dias(buffer, perfil);
  }
}

void _cabeca(StringBuffer buffer, DadosTelaEquipe tela, PessoaEquipe p) {
  final (chegou, saiu) = (p.dataEntrada, p.dataSaida);
  final detalhes = [
    vinculoPorExtenso(p),
    if (tela.acesso.usa(p)) 'usa o celular',
    if (p.valorDiaria case final valor?) 'diária de ${reais(valor)}',
    if (p.vinculo == VinculoPessoa.temporario && chegou != null)
      'chegou em ${formatarData(chegou)}',
    if (!p.ativo)
      saiu == null ? 'fora da equipe' : 'saiu em ${formatarData(saiu)}',
  ].join(', ');
  buffer.writeln('''
<p class="cc-antes cc-no-print"><a href="${linkDaAba('equipe', parametros: {'ver': 'pessoas'})}">Voltar para Equipe toda</a></p>
<section id="sec-perfil" class="cc-perfil" aria-label="${esc(p.nome)}">
  <div class="cc-table-header cc-table-header--linha">
    <div>
      <h2>${esc(p.nome)}${etiquetasDaPessoa(p)}</h2>
      <p>${esc(detalhes)}</p>
    </div>
    <a class="cc-btn cc-btn--secundario cc-no-print" href="${linkDoCadastro(p)}">Mudar o cadastro</a>
  </div>
  ${p.observacao == null ? '' : '<p class="cc-perfil__observacao">${esc(p.observacao)}</p>'}
</section>''');
}

/// O mês da tela, com o caminho para os outros.
void _mes(StringBuffer buffer, DadosPerfil perfil) {
  final mes = perfil.mes;
  final este = Competencia.de(perfil.hoje);
  buffer.writeln('''
  <div class="cc-table-header cc-table-header--linha">
    <h2>${esc(primeiraMaiuscula(mes.porExtenso))}</h2>
    <nav class="cc-row-actions cc-no-print" aria-label="Outros meses">
      <a href="${perfil.link(outro: mes.anterior)}">Mês anterior</a>
      ${mes.compareTo(este) < 0 ? '<a href="${perfil.link(outro: mes.seguinte)}">Mês seguinte</a>' : ''}
    </nav>
  </div>''');
}

// ------------------------------------------------- dias, faltas e atestados

void _dias(StringBuffer buffer, DadosPerfil perfil) {
  final pessoa = perfil.pessoa;
  final mes = perfil.doMes;
  final ano = perfil.ano;
  buffer.writeln('''
<div class="cc-grid-2 cc-grid-lista cc-grid-equipe">
<div class="cc-stack">
<section id="sec-dias-da-pessoa" aria-label="Dias e faltas">''');
  _mes(buffer, perfil);
  buffer.writeln('<dl class="cc-resumo">');
  void numero(String rotulo, String valor, [String explica = '']) =>
      buffer.writeln(
        '<div><dt>$rotulo</dt><dd>$valor'
        '${explica.isEmpty ? '' : '<small>${esc(explica)}</small>'}</dd></div>',
      );
  numero('Foi', contar(mes.foi, 'dia', 'dias'));
  numero('Faltou', contar(mes.faltou, 'dia', 'dias'));
  numero('Com atestado', contar(mes.comAtestado, 'dia', 'dias'));
  if (pessoa.valorDiaria case final valor?) {
    final dias = mes.paraReceberPorDia;
    numero(
      'Diárias',
      esc(reais(centesimos(valor) * dias / 100)),
      '${contar(dias, 'dia', 'dias')} de ${reais(valor)}',
    );
  }
  buffer.writeln('</dl>');
  buffer.writeln(
    '<p class="cc-abaixo">Em ${perfil.mes.ano}: foi ${contar(ano.foi, 'dia', 'dias')}, '
    'faltou ${contar(ano.faltou, 'dia', 'dias')} e teve '
    '${contar(ano.comAtestado, 'dia', 'dias')} com atestado.</p>',
  );
  if (pessoa.valorDiaria != null) {
    _semDiaria(buffer, mes);
  }
  _calendario(buffer, perfil, mes);
  buffer.writeln('</section>');
  _atestados(buffer, perfil);
  buffer.writeln('</div>');
  _novoAtestado(buffer, perfil);
  buffer.writeln('</div>');
}

/// Os dias que a colheita já paga não entram na conta por dia.
void _semDiaria(StringBuffer buffer, DiasDaPessoa mes) {
  if (mes.porAlqueire > 0) {
    buffer.writeln(
      '<p>${contar(mes.porAlqueire, 'dia de colheita', 'dias de colheita')} '
      'fora dessa conta: já ${plural(mes.porAlqueire, 'é pago', 'são pagos')} '
      'por alqueire.</p>',
    );
  }
}

const _diasDaSemana = [
  ('Dom', 'domingo'),
  ('Seg', 'segunda-feira'),
  ('Ter', 'terça-feira'),
  ('Qua', 'quarta-feira'),
  ('Qui', 'quinta-feira'),
  ('Sex', 'sexta-feira'),
  ('Sáb', 'sábado'),
];

void _calendario(StringBuffer buffer, DadosPerfil perfil, DiasDaPessoa mes) {
  final Competencia(ano: ano, mes: numero) = perfil.mes;
  final primeiro = DateTime(ano, numero);
  final ultimo = DateTime(ano, numero + 1, 0).day;
  // Domingo é a primeira coluna, como na folhinha.
  final vazios = primeiro.weekday % 7;
  buffer.writeln(
    '''
  <form method="post" action="/acao/equipe/marcar-dias" id="form-calendario" class="cc-abaixo">
  ${perfil.camposDoLugar}
  <table class="cc-calendario"><caption class="cc-so-leitor">Os dias de ${esc(perfil.mes.porExtenso)}</caption><thead><tr>''',
  );
  for (final (curto, inteiro) in _diasDaSemana) {
    buffer.write('<th scope="col"><abbr title="$inteiro">$curto</abbr></th>');
  }
  buffer.writeln('</tr></thead><tbody>');
  final casas = ((vazios + ultimo) / 7).ceil() * 7;
  for (var casa = 0; casa < casas; casa++) {
    if (casa % 7 == 0) {
      buffer.write('<tr>');
    }
    final dia = casa - vazios + 1;
    if (dia < 1 || dia > ultimo) {
      buffer.write('<td></td>');
    } else {
      final data = DateTime(ano, numero, dia);
      _casa(buffer, data, mes.em(data), passou: !data.isAfter(perfil.hoje));
    }
    if (casa % 7 == 6) {
      buffer.writeln('</tr>');
    }
  }
  buffer.writeln('''
  </tbody></table>
  <p class="cc-legenda" aria-hidden="true">✓ foi, F faltou, A atestado.</p>
  <p class="cc-abaixo cc-no-print">Toque nos dias e diga o que houve. Dia de serviço aprovado já conta sozinho.</p>
  <div class="cc-actions-row cc-no-print">
    <button type="submit" class="cc-btn cc-btn--secundario" name="fazer" value="foi">Foi</button>
    <button type="submit" class="cc-btn cc-btn--secundario" name="fazer" value="faltou">Faltou</button>
    <button type="submit" class="cc-btn cc-btn--texto" name="fazer" value="tirar">Tirar a marca</button>
  </div>
  </form>''');
}

/// Um dia do calendário. O que ainda não chegou e o que tem serviço não se
/// marcam.
void _casa(
  StringBuffer buffer,
  DateTime data,
  DiaDaPessoa? dia, {
  required bool passou,
}) {
  final (classe, letra, palavra) = switch (dia?.situacao) {
    SituacaoDoDia.foi => ('foi', '✓', 'Foi'),
    SituacaoDoDia.faltou => ('faltou', 'F', 'Faltou'),
    SituacaoDoDia.atestado => ('atestado', 'A', 'Atestado'),
    null => ('', '', ''),
  };
  final conteudo =
      '<span class="cc-dia__numero">${data.day}</span>'
      '${letra.isEmpty ? '' : '<span class="cc-dia__letra" aria-hidden="true">$letra</span><span class="cc-dia__palavra">$palavra</span>'}';
  final marcavel = passou && !(dia?.servico ?? false);
  buffer.write(
    '<td class="cc-dia${classe.isEmpty ? '' : ' cc-dia--$classe'}${passou ? '' : ' cc-dia--depois'}">'
    '${marcavel ? '<label><input type="checkbox" name="dias" value="${dataIso(data)}">$conteudo</label>' : '<div${passou ? ' title="Está num serviço aprovado deste dia"' : ''}>$conteudo</div>'}'
    '</td>',
  );
}

String _periodo(Atestado a) => a.dias == 1
    ? formatarData(a.de)
    : '${formatarData(a.de)} a ${formatarData(a.ate)}';

void _atestados(StringBuffer buffer, DadosPerfil perfil) {
  buffer.writeln('''
<section id="sec-atestados" aria-label="Atestados">
  <div class="cc-table-header"><h2>Atestados</h2></div>''');
  if (perfil.atestados.isEmpty) {
    buffer.writeln('<p>Nenhum atestado guardado.</p></section>');
    return;
  }
  buffer.writeln('<ul class="cc-pessoas">');
  for (final a in perfil.atestados) {
    final papel = a.papel == null
        ? ''
        : a.temPapel
        ? '<a href="/equipe/atestado?id=${a.id}" target="_blank" rel="noopener">Ver o papel</a>'
        : '<span class="cc-subtext">O papel não veio na cópia dos dados</span>';
    buffer.writeln('''
  <li><p><strong>${_periodo(a)}</strong>, ${contar(a.dias, 'dia', 'dias')}${a.observacao == null ? '' : '<small>${esc(a.observacao)}</small>'}</p>
    <div class="cc-pessoas__acoes cc-no-print">$papel
      <details class="cc-na-linha"><summary aria-label="Tirar o atestado de ${_periodo(a)}">Tirar</summary>
        <form method="post" action="/acao/equipe/tirar-atestado">
          ${perfil.camposDoLugar}<input type="hidden" name="atestado_id" value="${a.id}">
          <p>Os dias dele deixam de contar como atestado, e o papel é apagado.</p>
          <button type="submit" class="cc-btn cc-btn--perigo cc-btn-sm">Tirar este atestado</button>
        </form>
      </details>
    </div></li>''');
  }
  buffer.writeln('</ul></section>');
}

void _novoAtestado(StringBuffer buffer, DadosPerfil perfil) {
  final Competencia(:ano, :mes) = perfil.mes;
  final este = perfil.mes == Competencia.de(perfil.hoje);
  final de = dataIso(este ? perfil.hoje : DateTime(ano, mes));
  // O endereço repete de quem é: se a foto for grande demais, o servidor não lê
  // os campos.
  final acao = Uri(
    path: '/acao/equipe/atestado',
    queryParameters: {
      'pessoa_id': '${perfil.pessoa.id}',
      'mes': perfil.mes.iso,
    },
  );
  buffer.writeln('''
<section class="cc-ficha cc-no-print" id="sec-novo-atestado">
  <h2 class="cc-section-title">Guardar atestado</h2>
  <form method="post" action="${esc(acao)}" enctype="multipart/form-data" id="form-atestado" autocomplete="off" data-rascunho>
    ${perfil.camposDoLugar}
    <div class="cc-field">
      <label class="cc-label" for="at_de">Primeiro dia</label>
      <input id="at_de" class="cc-input" type="date" name="de" value="$de" required>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="at_ate">Último dia</label>
      <input id="at_ate" class="cc-input" type="date" name="ate" aria-describedby="at_ate_ajuda">
      <p id="at_ate_ajuda" class="cc-ajuda-campo">Em branco, vale só o primeiro dia.</p>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="at_papel">Foto do papel (se quiser)</label>
      <input id="at_papel" class="cc-input" type="file" name="papel" accept="image/*,application/pdf" aria-describedby="at_papel_ajuda" data-fotos>
      <p id="at_papel_ajuda" class="cc-ajuda-campo" data-fotos-escolhidas>Foto ou PDF.</p>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="at_obs">Observação (se quiser)</label>
      <input id="at_obs" class="cc-input" type="text" name="observacao" maxlength="255" aria-describedby="at_obs_ajuda">
      <p id="at_obs_ajuda" class="cc-ajuda-campo">Não precisa escrever a doença.</p>
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Guardar atestado</button>
  </form>
</section>''');
}

// ----------------------------------------------------------------- salário

void _salario(StringBuffer buffer, DadosPerfil perfil, DadosSalario dados) {
  if (dados.estado == EstadoTelaFolha.fechada) {
    escreverSenhaDaFolha(
      buffer,
      motivo:
          'O salário fica junto da folha. Fecha sozinho depois de 10 '
          'minutos parado.',
      botao: 'Abrir o salário',
      camposDoLugar: perfil.camposDoLugar,
    );
    return;
  }
  if (dados.estado != EstadoTelaFolha.aberta) {
    escreverVazio(
      buffer,
      titulo: 'O salário não abre neste servidor',
      textoHtml: esc(dados.motivoDesligada ?? 'Falta ligar o banco da folha.'),
    );
    return;
  }
  buffer.writeln('''
<form method="post" action="/acao/folha/fechar" class="cc-linha-de-aviso cc-no-print">
  ${perfil.camposDoLugar}
  <p>O salário fecha sozinho 10 minutos depois do último clique.</p>
  <button type="submit" class="cc-btn cc-btn--secundario cc-btn-sm">Fechar o salário</button>
</form>
<div class="cc-grid-2 cc-grid-lista cc-grid-equipe">
<div class="cc-stack">
<section id="sec-salario" aria-label="Salário do mês">''');
  _mes(buffer, perfil);
  final salario = salarioEm(dados.salarios, perfil.mes);
  if (salario == null) {
    buffer.writeln(
      '<p>Ninguém anotou o salário de ${esc(perfil.mes.porExtenso)}. '
      'Preencha só o que você sabe.</p>',
    );
  } else {
    _ganhoDoMes(buffer, perfil, salario);
  }
  buffer.writeln('</section>');
  _salariosAnotados(buffer, perfil, dados.salarios);
  buffer.writeln('</div>');
  _mudarSalario(buffer, perfil, salario);
  buffer.writeln('</div>');
}

void _ganhoDoMes(StringBuffer buffer, DadosPerfil perfil, Salario salario) {
  final pessoa = perfil.pessoa;
  final mes = perfil.doMes;
  final ganho = GanhoDoMes(salario, pessoa.soClt ? 0 : mes.paraReceberPorDia);
  if (!mesmoNome(salario.nome, pessoa.nome)) {
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo: 'Este salário foi anotado para ${salario.nome}',
      detalheHtml: 'Confira se é a mesma pessoa e salve de novo.',
    );
  }
  String mais(double? salario) => salario == null
      ? 'Ninguém anotou'
      : ganho.porDias > 0
      ? '${reais(salario)} do salário e ${reais(ganho.porDias)} por dia'
      : '';
  buffer.writeln('<dl class="cc-resumo">');
  for (final (rotulo, total, explica) in [
    ('Salário bruto', ganho.bruto, mais(salario.bruto)),
    ('Salário líquido', ganho.liquido, mais(salario.liquido)),
    if (ganho.porDias > 0)
      (
        'Ganho por dia',
        ganho.porDias,
        '${contar(ganho.dias, 'dia', 'dias')} de ${reais(salario.ganhoPorDia!)}',
      ),
  ]) {
    buffer.writeln(
      '<div><dt>$rotulo</dt><dd>${total == null ? 'Falta' : esc(reais(total))}'
      '${explica.isEmpty ? '' : '<small>${esc(explica)}</small>'}</dd></div>',
    );
  }
  buffer.writeln('</dl>');
  if (pessoa.soClt) {
    buffer.writeln(
      '<p class="cc-abaixo">Recebe só CLT: sem ganho por dia e sem ganhar pelos alqueires.</p>',
    );
  } else if (salario.ganhoPorDia != null) {
    _semDiaria(buffer, mes);
  }
  buffer.writeln(
    '<p class="cc-abaixo">${mes.faltou > 0 ? 'Faltou ${contar(mes.faltou, 'dia', 'dias')} neste mês. ' : ''}'
    'As faltas não são descontadas aqui: o líquido é o que você anotou.</p>',
  );
}

void _salariosAnotados(
  StringBuffer buffer,
  DadosPerfil perfil,
  List<Salario> salarios,
) {
  if (salarios.isEmpty) {
    return;
  }
  String valor(double? v) => v == null ? '' : esc(reais(v));
  buffer.writeln('''
<section id="sec-salarios" aria-label="Salários anotados">
  <div class="cc-table-header"><h2>Salários anotados</h2><p>Cada um vale até começar o seguinte.</p></div>
  <table class="cc-tabela cc-tabela--fichas"><thead><tr>
    <th>Vale desde</th><th class="cc-num">Bruto</th><th class="cc-num">Líquido</th><th class="cc-num">Por dia</th>
    <th><span class="cc-so-leitor">Tirar</span></th></tr></thead><tbody>''');
  for (final s in salarios) {
    buffer.writeln('''
  <tr><td><strong>${esc(primeiraMaiuscula(s.desde.porExtenso))}</strong></td>
    <td class="cc-num" data-rotulo="Bruto">${valor(s.bruto)}</td>
    <td class="cc-num" data-rotulo="Líquido">${valor(s.liquido)}</td>
    <td class="cc-num" data-rotulo="Por dia">${valor(s.ganhoPorDia)}</td>
    <td class="cc-no-print"><details class="cc-na-linha"><summary aria-label="Tirar o salário de ${esc(s.desde.porExtenso)}">Tirar</summary>
      <form method="post" action="/acao/equipe/tirar-salario">
        ${perfil.camposDoLugar}<input type="hidden" name="desde" value="${s.desde.iso}">
        <button type="submit" class="cc-btn cc-btn--perigo cc-btn-sm">Tirar este salário</button>
      </form></details></td></tr>''');
  }
  buffer.writeln('</tbody></table></section>');
}

/// Salário não fica no rascunho do navegador: este formulário não tem
/// `data-rascunho`.
void _mudarSalario(StringBuffer buffer, DadosPerfil perfil, Salario? atual) {
  String campo(String id, String nome, String rotulo, double? valor) =>
      '''
    <div class="cc-field">
      <label class="cc-label" for="$id">$rotulo</label>
      <input id="$id" class="cc-input cc-campo-curto" type="text" name="$nome" inputmode="decimal" maxlength="15" value="${dinheiroNoCampo(valor)}" autocomplete="off">
    </div>''';
  buffer.writeln('''
<section class="cc-ficha cc-no-print" id="sec-mudar-salario">
  <h2 class="cc-section-title">${atual == null ? 'Anotar o salário' : 'Mudar o salário'}</h2>
  <form method="post" action="/acao/equipe/salario" id="form-salario" autocomplete="off">
    ${perfil.camposDoLugar}
    ${campo('sl_bruto', 'bruto', 'Salário bruto por mês (R\$)', atual?.bruto)}
    ${campo('sl_liquido', 'liquido', 'Salário líquido por mês (R\$)', atual?.liquido)}
    ${perfil.pessoa.soClt ? '' : campo('sl_por_dia', 'por_dia', 'Ganho por dia que foi (R\$), se tiver', atual?.ganhoPorDia)}
    <div class="cc-field">
      <label class="cc-label" for="sl_desde">Vale a partir de</label>
      <input id="sl_desde" class="cc-input cc-campo-curto" type="month" name="desde" value="${perfil.mes.iso}" placeholder="Ex.: 12/2026" aria-describedby="sl_desde_ajuda" required>
      <p id="sl_desde_ajuda" class="cc-ajuda-campo">O que valia antes desse mês fica guardado.</p>
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Salvar o salário</button>
  </form>
</section>''');
}
