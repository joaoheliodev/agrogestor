import 'dart:convert';

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/equipe/nome_da_pessoa.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_pessoas.dart'
    show retratoDoCadastro;
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show rotuloVinculo;
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart'
    show dinheiroNoCampo;
import 'package:caderno_fazenda/painel_web/telas/tela_equipe.dart';

/// Com mais nomes que isto a lista ganha uma busca.
const _muitos = 12;

/// Endereço do cadastro de [p], para mudar.
String linkDoCadastro(PessoaEquipe p) => linkDaAba(
  'equipe',
  parametros: {'ver': 'pessoas', 'pessoa_id': '${p.id}'},
  ancora: 'sec-nova-pessoa',
);

String _editar(PessoaEquipe p) =>
    '<a href="${linkDoCadastro(p)}" aria-label="Mudar o cadastro de ${esc(p.nome)}">Mudar</a>';

/// O nome de [p], que abre o perfil dela.
String nomeComPerfil(PessoaEquipe p) {
  final href = linkDaAba(
    'equipe',
    parametros: {'ver': 'perfil', 'pessoa_id': '${p.id}'},
  );
  return '<a href="$href"><strong>${esc(p.nome)}</strong></a>';
}

/// O que foge do normal no cadastro de [p]: sem sobrenome (ou com um nome
/// curto que ninguém marcou assim) e fora do campo.
String etiquetasDaPessoa(PessoaEquipe p) => [
  if (p.semSobrenome)
    etiqueta('Sem sobrenome', Tom.pendente)
  else if (nomeCurto(p.nome))
    etiqueta('Falta o sobrenome', Tom.pendente),
  if (!p.doCampo) etiqueta('Fora do campo'),
].map((e) => ' $e').join();

/// "Fixo, só CLT".
String vinculoPorExtenso(PessoaEquipe p) =>
    '${rotuloVinculo(p.vinculo)}${p.soClt ? ', só CLT' : ''}';

/// A busca por nome em cima da [tabela], quando a lista é comprida.
void escreverBusca(StringBuffer buffer, String tabela, int quantos) {
  if (quantos <= _muitos) {
    return;
  }
  buffer.writeln('''
  <div class="cc-field cc-busca">
    <label class="cc-label" for="busca_$tabela">Buscar pessoa</label>
    <input id="busca_$tabela" class="cc-input" type="search" data-filtra="$tabela">
  </div>''');
}

/// Os nomes que o formulário avisa se a pessoa repetir, e se cada um ainda está
/// ativo.
String nomesParaAvisar(Map<String, bool> nomes) =>
    ' data-nomes="${esc(jsonEncode(nomes))}"';

/// O nome, com a caixa "Sem sobrenome" e o lugar do aviso de nome repetido.
String campoDoNome(String id, {PessoaEquipe? pessoa}) =>
    '''
<div class="cc-field">
  <label class="cc-label" for="${id}_nome">Nome</label>
  <input id="${id}_nome" class="cc-input" type="text" name="nome" maxlength="80" value="${esc(pessoa?.nome)}" aria-describedby="${id}_nome_aviso" required>
  <p id="${id}_nome_aviso" class="cc-aviso-do-nome" role="status" data-aviso-do-nome hidden></p>
  ${_caixa('sem_sobrenome', 'Sem sobrenome', marcada: pessoa?.semSobrenome ?? false)}
</div>''';

String _caixa(
  String campo,
  String texto, {
  required bool marcada,
  String ajuda = '',
}) =>
    '<label class="cc-check-card"><input type="checkbox" name="$campo" value="sim"${marcada ? ' checked' : ''}>'
    '<span>${esc(texto)}${ajuda.isEmpty ? '' : '<small>${esc(ajuda)}</small>'}</span></label>';

// ------------------------------------------------------------- Equipe toda

/// **Equipe toda**: quem pode aparecer num serviço, com o cadastro de cada um.
void renderizarPessoasDaEquipe(StringBuffer buffer, DadosTelaEquipe tela) {
  final pessoas = porNome(tela.pessoas, (p) => p.nome);
  final ativas = pessoas.where((p) => p.ativo).toList();
  final fora = pessoas.where((p) => !p.ativo).toList();
  buffer.writeln('''
<div class="cc-grid-2 cc-grid-lista cc-grid-equipe">
<section id="sec-pessoas-equipe" aria-label="Equipe toda">''');
  if (ativas.isEmpty) {
    buffer.writeln('<p>Ninguém na equipe ainda.</p>');
  } else {
    buffer.writeln(
      '<p class="cc-antes">Toque no nome para ver os dias, as faltas e os atestados. Marque várias pessoas para dar o acesso ao celular de uma vez.</p>',
    );
    escreverBusca(buffer, 'tabela_equipe', ativas.length);
    _lista(buffer, tela, ativas);
    buffer.writeln('''
  <p class="cc-abaixo" data-sem-resultado="tabela_equipe" hidden>Ninguém com esse nome.</p>
  <form method="post" action="/acao/equipe/marcadas" id="form-marcadas" class="cc-barra cc-no-print" data-so-com-marcados>
    <p data-marcados="Marcados:" role="status" hidden></p>
    <div class="cc-actions-row">
      <button type="submit" class="cc-btn cc-btn--secundario" name="fazer" value="celular">Dar acesso ao celular</button>
      <button type="submit" class="cc-btn cc-btn--secundario" name="fazer" value="fora">Não são do campo</button>
      <button type="submit" class="cc-btn cc-btn--texto" name="fazer" value="campo">São do campo</button>
    </div>
  </form>''');
  }
  if (fora.isNotEmpty) {
    buffer.writeln(
      '<details class="cc-abrir cc-abaixo"><summary>${fora.length} '
      '${plural(fora.length, 'desativado', 'desativados')}</summary>',
    );
    _lista(buffer, tela, fora);
    buffer.writeln('</details>');
  }
  buffer.writeln('</section>');
  if (tela.darPin.isEmpty) {
    _cadastro(buffer, tela);
  } else {
    _darPin(buffer, tela);
  }
  buffer.writeln('</div>');
}

const _colunaDeMarcar =
    '<th class="cc-marcar cc-no-print"><span class="cc-so-leitor">Marcar</span></th>';

/// A caixa que marca [p] na lista. Fora do formulário dela, diz qual é.
String _marcar(PessoaEquipe p, {String? formulario}) =>
    '<td class="cc-marcar cc-no-print"><label class="cc-check-card">'
    '<input type="checkbox" name="pessoa_ids" value="${p.id}"${formulario == null ? '' : ' form="$formulario"'}>'
    '<span class="cc-so-leitor">${esc(p.nome)}</span></label></td>';

/// As [pessoas], todas ativas ou todas fora da equipe. Só as ativas têm a
/// caixa para marcar.
void _lista(
  StringBuffer buffer,
  DadosTelaEquipe tela,
  List<PessoaEquipe> pessoas,
) {
  final ativas = pessoas.first.ativo;
  final acesso = tela.acesso;
  final parecidos = nomesParecidos([for (final p in pessoas) p.nome]);
  buffer.writeln(
    '<div class="cc-table-scroll"><table class="cc-tabela cc-tabela--linhas"'
    '${ativas ? ' id="tabela_equipe" data-marcar-todos' : ''}><thead><tr>'
    '${ativas ? _colunaDeMarcar : ''}'
    '<th>Nome</th>'
    '<th class="cc-no-print"><span class="cc-so-leitor">Cadastro</span></th>'
    '</tr></thead><tbody>',
  );
  for (final p in pessoas) {
    final nome = esc(p.nome);
    final login = acesso.usa(p) ? acesso.loginDe(p) : null;
    // "José" pode ser qualquer José da lista. Já em "José Silva", avisar de
    // cada "José" encheria a tela.
    final iguais = [
      for (final outro in ativas ? parecidos[p.nome]! : const <String>[])
        if (pareceSemSobrenome(p.nome) || !pareceSemSobrenome(outro)) outro,
    ];
    final detalhes = [
      vinculoPorExtenso(p),
      if (login != null)
        login.nome == p.nome
            ? 'usa o celular'
            : 'usa o celular como ${login.nome}',
    ].join(', ');
    buffer.writeln(
      '<tr data-busca="$nome">'
      '${ativas ? _marcar(p, formulario: 'form-marcadas') : ''}'
      '<td class="cc-nome">${nomeComPerfil(p)}${etiquetasDaPessoa(p)}<small>${esc(detalhes)}</small>'
      '${iguais.isEmpty ? '' : '<small>Nome parecido: ${esc(nomesJuntos(iguais))}</small>'}</td>'
      '<td class="cc-no-print"><div class="cc-row-actions">${_editar(p)}'
      '${botaoAlternar(acao: '/acao/equipe/alternar-pessoa', campo: 'pessoa_id', id: p.id, nome: p.nome, ativo: p.ativo)}</div></td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
}

/// Um PIN para cada pessoa marcada na lista.
void _darPin(StringBuffer buffer, DadosTelaEquipe tela) {
  final acesso = tela.acesso;
  final voltar = linkDaAba('equipe', parametros: {'ver': 'pessoas'});
  final podem = <PessoaEquipe>[];
  // Quem já teve acesso com outro nome continua com ele na tela de entrar.
  String nomeNoCelular(PessoaEquipe p) {
    final login = acesso.loginPara(p)?.nome ?? p.nome;
    return login == p.nome ? '' : ' (no celular, ${esc(login)})';
  }

  buffer.writeln('''
<section class="cc-ficha cc-ficha--antes cc-no-print" id="sec-dar-acesso">
  <h2 class="cc-section-title">Dar acesso ao celular</h2>''');
  for (final p in porNome(tela.darPin, (p) => p.nome)) {
    if (acesso.impedimento(p) case final motivo?) {
      buffer.writeln('<p class="cc-antes">${esc(motivo)}</p>');
    } else {
      podem.add(p);
    }
  }
  if (podem.isEmpty) {
    buffer.writeln(
      '<a class="cc-btn cc-btn--secundario" href="$voltar">Voltar</a></section>',
    );
    return;
  }
  buffer.writeln(
    '''
  <p class="cc-antes">Escolha um PIN de 6 números para cada pessoa. Ela entra no celular com o nome e o PIN.</p>
  <form method="post" action="/acao/equipe/dar-acesso" id="form-dar-acesso" autocomplete="off">''',
  );
  for (final p in podem) {
    buffer.writeln('''
    <div class="cc-field">
      <label class="cc-label" for="pin_${p.id}">PIN de ${esc(p.nome)}${nomeNoCelular(p)}</label>
      ${campoDoPin('pin_${p.id}', nome: 'pin_${p.id}')}
    </div>''');
  }
  buffer.writeln('''
    <div class="cc-actions-row">
      <button type="submit" class="cc-btn cc-btn--principal">Dar acesso</button>
      <a class="cc-btn cc-btn--texto" href="$voltar">Cancelar</a>
    </div>
  </form>
</section>''');
}

/// O cadastro de uma pessoa: em branco para acrescentar, ou o de
/// [DadosTelaEquipe.pessoa] para mudar. Só o nome é obrigatório.
void _cadastro(StringBuffer buffer, DadosTelaEquipe tela) {
  final pessoa = tela.pessoa;
  final usaCelular = pessoa != null && tela.acesso.usa(pessoa);
  final acao = pessoa == null ? 'nova-pessoa' : 'mudar-pessoa';
  final outros = {
    for (final p in tela.pessoas)
      if (p.id != pessoa?.id) p.nome: p.ativo,
  };
  buffer.writeln(
    '''
<section class="cc-ficha${pessoa == null ? '' : ' cc-ficha--antes'} cc-no-print" id="sec-nova-pessoa">
  <h2 class="cc-section-title">${pessoa == null ? 'Acrescentar pessoa' : 'Mudar o cadastro'}</h2>
  <form method="post" action="/acao/equipe/$acao" id="form-$acao" autocomplete="off" data-rascunho${nomesParaAvisar(outros)}>''',
  );
  if (pessoa != null) {
    buffer.writeln(
      '<input type="hidden" name="pessoa_id" value="${pessoa.id}">'
      '<input type="hidden" name="visto" value="${retratoDoCadastro(pessoa, usaCelular: usaCelular)}">',
    );
  }
  buffer.writeln(campoDoNome('pe', pessoa: pessoa));
  _vinculo(buffer, tela);
  _celular(buffer, tela, usaCelular: usaCelular);
  buffer.writeln('''
    <div class="cc-field">
      ${_caixa('fora_do_campo', 'Não trabalha no campo', marcada: !(pessoa?.doCampo ?? true), ajuda: 'Não aparece na lista do celular de quem anota.')}
    </div>
    <div class="cc-field">
      <label class="cc-label" for="pe_pix">Chave Pix (se tiver)</label>
      <input id="pe_pix" class="cc-input" type="text" name="chave_pix" maxlength="77" value="${esc(pessoa?.chavePix)}" aria-describedby="pe_pix_ajuda">
      <p id="pe_pix_ajuda" class="cc-ajuda-campo">CPF, celular com DDD, e-mail ou chave aleatória.</p>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="pe_obs">Observação (se quiser)</label>
      <textarea id="pe_obs" class="cc-input" name="observacao" rows="3" maxlength="500">
${esc(pessoa?.observacao)}</textarea>
    </div>
    ${caixaConferi(mostrar: tela.conferir, texto: 'Conferi: o preço da diária é esse mesmo')}
    <div class="cc-actions-row">
      <button type="submit" class="cc-btn cc-btn--principal">${pessoa == null ? 'Acrescentar pessoa' : 'Salvar'}</button>
      ${pessoa == null ? '' : '<a class="cc-btn cc-btn--texto" href="${linkDaAba('equipe', parametros: {'ver': 'pessoas'})}">Cancelar</a>'}
    </div>
  </form>
</section>''');
}

/// O vínculo e o que só vale para cada um: o dia em que o temporário chegou, a
/// diária do diarista e o "só CLT" do fixo.
void _vinculo(StringBuffer buffer, DadosTelaEquipe tela) {
  final pessoa = tela.pessoa;
  final chegou = pessoa == null ? tela.agora : pessoa.dataEntrada;
  buffer.writeln('''
    <div class="cc-field">
      <label class="cc-label" for="pe_vinculo">Vínculo</label>
      <select id="pe_vinculo" class="cc-select" name="vinculo">''');
  escreverOpcoes(
    buffer,
    VinculoPessoa.values,
    valor: (v) => v.codigo,
    texto: rotuloVinculo,
    escolhida: pessoa?.vinculo.codigo,
  );
  buffer.writeln(
    '''
      </select>
    </div>
    <div class="cc-field" data-so-se="vinculo=temporario">
      <label class="cc-label" for="pe_chegou">Chegou em</label>
      <input id="pe_chegou" class="cc-input" type="date" name="data_entrada" value="${chegou == null ? '' : dataIso(chegou)}">
    </div>
    <div class="cc-field" data-so-se="vinculo=diarista">
      <label class="cc-label" for="pe_diaria">Preço da diária (se quiser)</label>
      <input id="pe_diaria" class="cc-input cc-input--curto" type="text" name="valor_diaria" inputmode="decimal" maxlength="15" value="${dinheiroNoCampo(pessoa?.valorDiaria)}" placeholder="Ex.: 120,00">
    </div>
    <div class="cc-field" data-so-se="vinculo=fixo">
      ${_caixa('so_clt', 'Recebe só CLT', marcada: pessoa?.soClt ?? false, ajuda: 'Não ganha por dia nem pelos alqueires que colher.')}''',
  );
  if (tela.semPagar case final semPagar? when semPagar.dias > 0) {
    _colheitaAntiga(buffer, semPagar, eraSoClt: pessoa!.soClt);
  }
  buffer.writeln('</div>');
}

/// O que fazer com o que o fixo já colheu e não recebeu quando ele passa a
/// receber só CLT ([eraSoClt] falso), ou deixa de receber.
void _colheitaAntiga(
  StringBuffer buffer,
  ColheitaSemPagar semPagar, {
  required bool eraSoClt,
}) {
  final (:dias, :alqueires) = semPagar;
  final quanto =
      '${contar(dias, 'dia', 'dias')}'
      '${alqueires > 0 ? ' (${alqueiresPorExtenso(alqueires)})' : ''}';
  final (pergunta, fica, muda) = eraSoClt
      ? (
          'Colheu $quanto recebendo só CLT. E esses dias?',
          'Continuam sem pagamento por alqueire',
          'Passam a ser pagos por alqueire',
        )
      : (
          'Já colheu $quanto e ainda não recebeu. E esses dias?',
          'Continuam a ser pagos por alqueire',
          'Também ficam só no salário',
        );
  buffer.writeln('''
      <fieldset class="cc-area-group" data-so-se="so_clt=${eraSoClt ? '' : 'sim'}">
        <legend class="cc-area-group__legend">${esc(pergunta)}</legend>
        <label class="cc-check-card"><input type="radio" name="colheita_antiga" value="fica" checked><span>$fica</span></label>
        <label class="cc-check-card"><input type="radio" name="colheita_antiga" value="muda"><span>$muda</span></label>
      </fieldset>''');
}

/// Se a pessoa usa o celular, com o PIN de quem passa a usar.
void _celular(
  StringBuffer buffer,
  DadosTelaEquipe tela, {
  required bool usaCelular,
}) {
  final pessoa = tela.pessoa;
  final motivo = pessoa == null || usaCelular
      ? null
      : tela.acesso.impedimento(pessoa);
  if (motivo != null) {
    buffer.writeln('<p class="cc-ajuda-campo cc-antes">${esc(motivo)}</p>');
    return;
  }
  buffer.writeln('<div class="cc-field">');
  if (usaCelular) {
    buffer.writeln(
      '''
      ${_caixa('celular', 'Usa o celular', marcada: true, ajuda: 'Desmarcar tira a pessoa de todos os aparelhos.')}
      <p class="cc-ajuda-campo">Para trocar o PIN, vá em <a href="${linkDaAba('equipe', parametros: {'ver': 'celular'})}">Usam o celular</a>.</p>''',
    );
  } else {
    buffer.writeln('''
      ${_caixa('celular', 'Usa o celular', marcada: false, ajuda: 'Anota os serviços e as aplicações do campo.')}
      <div data-so-se="celular=sim">
        <label class="cc-label" for="pe_pin">PIN (6 números)</label>
        ${campoDoPin('pe_pin', escondido: true)}
      </div>''');
  }
  buffer.writeln('</div>');
}

// ------------------------------------------------------------- Temporários

/// **Temporários**: quem veio só para a colheita, a chegada e a saída.
void renderizarTemporarios(StringBuffer buffer, DadosTelaEquipe tela) {
  final temporarios = porNome(
    tela.pessoas.where((p) => p.vinculo == VinculoPessoa.temporario),
    (p) => p.nome,
  );
  final aqui = temporarios.where((p) => p.ativo).toList();
  final fora = temporarios.where((p) => !p.ativo).toList();
  buffer.writeln('''
<div class="cc-grid-2 cc-grid-lista cc-grid-equipe">
<section id="sec-temporarios" aria-label="Temporários">''');
  if (aqui.isEmpty) {
    escreverVazio(
      buffer,
      titulo: 'Nenhum temporário na fazenda agora',
      textoHtml:
          'Quando a turma da colheita chegar, escreva os nomes e cadastre '
          'todos de uma vez.',
    );
  } else {
    _naFazenda(buffer, tela, aqui);
  }
  if (fora.isNotEmpty) {
    _jaSairam(buffer, tela, fora);
  }
  buffer.writeln('</section>');
  _chegada(buffer, tela);
  buffer.writeln('</div>');
}

String _dia(DateTime? dia) => dia == null ? '' : formatarData(dia);

/// Quanto falta pagar à pessoa, com o caminho para o acerto. É o mesmo valor
/// da lista do acerto, já sem o adiantamento.
String _faltaPagar(DadosTelaEquipe tela, PessoaEquipe p) {
  final total = tela.paraReceber[p.id];
  if (total == null || total.vazio) {
    return '';
  }
  final quanto = total.valor > 0
      ? reais(faltaPagar(total.valor, tela.adiantado[p.id] ?? 0))
      : alqueiresPorExtenso(total.alqueires);
  final href = linkDaColheita('acerto', mais: {'pessoa_id': '${p.id}'});
  return '<a href="$href">${esc(quanto)}</a>';
}

void _naFazenda(
  StringBuffer buffer,
  DadosTelaEquipe tela,
  List<PessoaEquipe> aqui,
) {
  buffer.writeln('''
  <div class="cc-table-header">
    <h2>${contar(aqui.length, 'temporário', 'temporários')} na fazenda</h2>
    <p>Marque quem foi embora para dar a saída.</p>
  </div>''');
  escreverBusca(buffer, 'tabela_temporarios', aqui.length);
  buffer.writeln('''
  <form method="post" action="/acao/equipe/saida" id="form-saida" data-rascunho>
  <table class="cc-tabela cc-tabela--linhas" id="tabela_temporarios" data-marcar-todos><thead><tr>
    $_colunaDeMarcar<th>Nome</th><th class="cc-hide-mobile">Chegou em</th><th class="cc-num">Falta pagar</th>
    <th><span class="cc-so-leitor">Cadastro</span></th></tr></thead><tbody>''');
  for (final p in aqui) {
    buffer.writeln(
      '<tr data-busca="${esc(p.nome)}">'
      '${_marcar(p)}<td class="cc-nome">${nomeComPerfil(p)}${etiquetasDaPessoa(p)}</td>'
      '<td class="cc-hide-mobile">${_dia(p.dataEntrada)}</td>'
      '<td class="cc-num">${_faltaPagar(tela, p)}</td>'
      '<td><div class="cc-row-actions">${_editar(p)}</div></td></tr>',
    );
  }
  buffer.writeln('''
  </tbody></table>
  <p class="cc-abaixo" data-sem-resultado="tabela_temporarios" hidden>Ninguém com esse nome.</p>
  <p class="cc-abaixo" data-marcados="Vai dar a saída de" role="status" hidden></p>
  <div class="cc-filtros cc-depois">
    <div class="cc-field">
      <label class="cc-label" for="sa_data">Dia da saída</label>
      <input id="sa_data" class="cc-input" type="date" name="data" value="${dataIso(tela.agora)}" required>
    </div>
    <button type="submit" class="cc-btn cc-btn--secundario">Dar a saída</button>
  </div>
  <p class="cc-ajuda-campo">O que a pessoa fez continua guardado. Quem tem colheita para receber continua no Acerto.</p>
  </form>''');
}

void _jaSairam(
  StringBuffer buffer,
  DadosTelaEquipe tela,
  List<PessoaEquipe> fora,
) {
  buffer.writeln('''
  <details class="cc-abrir cc-depois"><summary>${contar(fora.length, 'já saiu', 'já saíram')}</summary>
  <div class="cc-table-scroll"><table class="cc-tabela"><thead><tr>
    <th>Nome</th><th>Chegou em</th><th>Saiu em</th><th class="cc-num">Falta pagar</th>
    <th><span class="cc-so-leitor">Voltou</span></th></tr></thead><tbody>''');
  for (final p in fora) {
    buffer.writeln(
      '<tr><td class="cc-nome">${nomeComPerfil(p)}</td><td>${_dia(p.dataEntrada)}</td>'
      '<td>${_dia(p.dataSaida)}</td><td class="cc-num">${_faltaPagar(tela, p)}</td>'
      '<td><form method="post" action="/acao/equipe/voltou"><input type="hidden" name="pessoa_id" value="${p.id}">'
      '<button type="submit" class="cc-btn cc-btn--texto cc-btn-sm" aria-label="${esc(p.nome)} voltou">Voltou</button></form></td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div></details>');
}

void _chegada(StringBuffer buffer, DadosTelaEquipe tela) {
  buffer.writeln('''
<section class="cc-ficha cc-no-print cc-grudado" id="sec-chegada">
  <h2 class="cc-section-title">Chegou gente nova</h2>
  <form method="post" action="/acao/equipe/chegada" id="form-chegada" autocomplete="off" data-rascunho>
    <div class="cc-field">
      <label class="cc-label" for="ch_nomes">Nomes, um em cada linha</label>
      <textarea id="ch_nomes" class="cc-input" name="nomes" rows="8" aria-describedby="ch_nomes_ajuda" required></textarea>
      <p id="ch_nomes_ajuda" class="cc-ajuda-campo">Pode colar uma lista pronta. Se duas pessoas têm o mesmo nome, escreva o sobrenome ou o apelido.</p>
    </div>
    <div class="cc-field">
      <label class="cc-label" for="ch_data">Dia em que chegaram</label>
      <input id="ch_data" class="cc-input" type="date" name="data" value="${dataIso(tela.agora)}" required>
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Cadastrar todos</button>
  </form>
</section>''');
}
