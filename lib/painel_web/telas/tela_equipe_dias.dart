import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/dias_da_pessoa.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/presenca.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart'
    show primeiraMaiuscula;
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe_pessoas.dart';

/// Um dia da equipe inteira, para marcar quem foi e quem faltou.
class DadosDoDia {
  final DateTime dia;
  final DateTime hoje;

  /// Quem estava na equipe nesse dia.
  final List<PessoaEquipe> pessoas;

  /// O que já se sabe do dia de cada uma, na chave o id dela.
  final Map<int, DiaDaPessoa> situacoes;

  const DadosDoDia({
    required this.dia,
    required this.hoje,
    required this.pessoas,
    required this.situacoes,
  });
}

/// Endereço do [dia] em Dias e faltas.
String linkDoDia(DateTime dia) =>
    linkDaAba('equipe', parametros: {'ver': 'dias', 'dia': dataIso(dia)});

/// **Dias e faltas**: a chamada de um dia.
void renderizarDiasDaEquipe(StringBuffer buffer, DadosDoDia dados) {
  final DadosDoDia(:dia, :hoje, :situacoes) = dados;
  final pessoas = porNome(dados.pessoas, (p) => p.nome);
  final antes = DateTime(dia.year, dia.month, dia.day - 1);
  final depois = DateTime(dia.year, dia.month, dia.day + 1);
  buffer.writeln('''
<section id="sec-dias" class="cc-chamada" aria-label="Dias e faltas">
  <p class="cc-antes">Quem está num serviço aprovado do dia já conta sozinho. Marque aqui o resto da equipe.</p>
  <form method="get" action="/" class="cc-filtros cc-periodo cc-no-print">
    <input type="hidden" name="aba" value="equipe">
    <input type="hidden" name="ver" value="dias">
    <div class="cc-field">
      <label class="cc-label" for="di_dia">Dia</label>
      <input id="di_dia" class="cc-input" type="date" name="dia" value="${dataIso(dia)}" max="${dataIso(hoje)}" required>
    </div>
    <button type="submit" class="cc-btn cc-btn--secundario">Ver o dia</button>
  </form>
  <div class="cc-table-header cc-table-header--linha">
    <div>
      <h2>${esc(primeiraMaiuscula(formatarDiaPorExtenso(dia)))}</h2>
      <p>${esc(_resumo(dados))}</p>
    </div>
    <nav class="cc-row-actions cc-no-print" aria-label="Outros dias">
      <a href="${linkDoDia(antes)}">Dia anterior</a>
      ${depois.isAfter(hoje) ? '' : '<a href="${linkDoDia(depois)}">Dia seguinte</a>'}
    </nav>
  </div>''');
  if (pessoas.isEmpty) {
    buffer.writeln('<p>Ninguém na equipe nesse dia.</p></section>');
    return;
  }
  escreverBusca(buffer, 'tabela_dias', pessoas.length);
  final marcadas = [
    for (final MapEntry(key: id, value: d) in situacoes.entries)
      if (d.marca case final marca?) '$id:${marca.codigo}',
  ];
  buffer.writeln('''
  <form method="post" action="/acao/equipe/dias" id="form-dias" data-rascunho>
  <input type="hidden" name="dia" value="${dataIso(dia)}">
  <input type="hidden" name="antes" value="${marcadas.join(',')}">
  <table class="cc-tabela cc-tabela--linhas cc-tabela--fichas" id="tabela_dias" data-chamada><thead><tr>
    <th>Nome</th><th>No dia</th></tr></thead><tbody>''');
  for (final p in pessoas) {
    _linha(buffer, p, situacoes[p.id]);
  }
  buffer.writeln('''
  </tbody></table>
  <p class="cc-abaixo" data-sem-resultado="tabela_dias" hidden>Ninguém com esse nome.</p>
  <div class="cc-barra cc-no-print"><button type="submit" class="cc-btn cc-btn--principal">Salvar o dia</button></div>
  </form>
</section>''');
}

/// "12 foram, 2 faltaram, 1 com atestado e 5 sem marca."
String _resumo(DadosDoDia dados) {
  int quantos(SituacaoDoDia? situacao) => dados.pessoas
      .where((p) => dados.situacoes[p.id]?.situacao == situacao)
      .length;
  final (foi, faltou, atestado, sem) = (
    quantos(SituacaoDoDia.foi),
    quantos(SituacaoDoDia.faltou),
    quantos(SituacaoDoDia.atestado),
    quantos(null),
  );
  final partes = [
    if (foi > 0) '$foi ${plural(foi, 'foi', 'foram')}',
    if (faltou > 0) '$faltou ${plural(faltou, 'faltou', 'faltaram')}',
    if (atestado > 0) '$atestado com atestado',
    if (sem > 0) '$sem sem marca',
  ];
  return partes.isEmpty ? '' : '${partes.join(', ')}.';
}

void _linha(StringBuffer buffer, PessoaEquipe p, DiaDaPessoa? dia) {
  final nome = esc(p.nome);
  buffer.write(
    '<tr data-busca="$nome"${dia?.atestado == null ? '' : ' data-atestado'}><td class="cc-nome">${nomeComPerfil(p)}'
    '${dia?.atestado == null ? '' : ' ${etiqueta('Com atestado')}'}</td><td>',
  );
  if (dia != null && dia.servico) {
    buffer.write('Foi<small>Está num serviço deste dia</small>');
  } else {
    buffer.write(
      '<div class="cc-escolha" role="radiogroup" aria-label="$nome">',
    );
    for (final (valor, texto) in [
      for (final marca in Presenca.values) (marca.codigo, marca.texto),
      ('', 'Sem marca'),
    ]) {
      buffer.write(
        '<label class="cc-check-card"><input type="radio" name="p_${p.id}" value="$valor"'
        '${valor == (dia?.marca?.codigo ?? '') ? ' checked' : ''}><span>$texto</span></label>',
      );
    }
    buffer.write('</div>');
  }
  buffer.writeln('</td></tr>');
}
