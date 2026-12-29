import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_pessoas.dart'
    show retratoDoCadastro;
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show rotuloVinculo;
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe.dart';

/// Com mais nomes que isto a lista ganha uma busca.
const _muitos = 12;

String _editar(PessoaEquipe p) {
  final href = linkDaAba(
    'equipe',
    parametros: {'ver': 'pessoas', 'pessoa_id': '${p.id}'},
    ancora: 'sec-nova-pessoa',
  );
  return '<a href="$href" aria-label="Mudar o cadastro de ${esc(p.nome)}">Mudar</a>';
}

void _busca(StringBuffer buffer, String tabela) {
  buffer.writeln('''
  <div class="cc-field cc-busca">
    <label class="cc-label" for="busca_$tabela">Buscar pessoa</label>
    <input id="busca_$tabela" class="cc-input" type="search" data-filtra="$tabela">
  </div>''');
}

// ------------------------------------------------------------- Equipe toda

/// **Equipe toda**: quem pode aparecer num serviço, com o cadastro de cada um.
void renderizarPessoasDaEquipe(StringBuffer buffer, DadosTelaEquipe tela) {
  final logins = {
    for (final u in tela.usuarios)
      if (u.id != null) u.id!: u,
  };
  final pessoas = porNome(tela.pessoas, (p) => p.nome);
  final ativas = pessoas.where((p) => p.ativo).toList();
  buffer.writeln(
    '''
<div class="cc-grid-2 cc-grid-lista">
<section id="sec-pessoas-equipe" aria-label="Equipe toda">
  <p class="cc-antes">Quem pode aparecer num serviço, com ou sem celular. É desta lista que se escolhe quem trabalhou.</p>''',
  );
  if (ativas.length > _muitos) {
    _busca(buffer, 'tabela_equipe');
  }
  comDesativados(
    buffer,
    id: 'tabela_equipe',
    cabecalho:
        '<th>Nome</th><th>Vínculo</th>'
        '<th class="cc-no-print"><span class="cc-so-leitor">Cadastro</span></th>',
    ativos: ativas,
    desativados: pessoas.where((p) => !p.ativo).toList(),
    linha: (p) {
      final login = logins[p.usuarioCampoId];
      final celular = login == null
          ? ''
          : login.nome == p.nome
          ? '<small>Usa o celular</small>'
          : '<small>Usa o celular como ${esc(login.nome)}</small>';
      buffer.writeln(
        '<tr data-busca="${esc(p.nome)}"><td><strong>${esc(p.nome)}</strong>$celular</td>'
        '<td>${esc(rotuloVinculo(p.vinculo))}</td>'
        '<td class="cc-no-print"><div class="cc-row-actions">${_editar(p)}'
        '${botaoAlternar(acao: '/acao/equipe/alternar-pessoa', campo: 'pessoa_id', id: p.id, nome: p.nome, ativo: p.ativo)}</div></td></tr>',
      );
    },
    vazio: 'Ninguém na equipe ainda.',
  );
  buffer.writeln(
    '<p class="cc-abaixo" data-sem-resultado="tabela_equipe" hidden>Ninguém com esse nome.</p></section>',
  );
  _cadastro(
    buffer,
    tela.pessoas.where((p) => p.id == tela.pessoaId).firstOrNull,
  );
  buffer.writeln('</div>');
}

/// O cadastro de uma pessoa: em branco para acrescentar, ou o de [pessoa]
/// para mudar.
void _cadastro(StringBuffer buffer, PessoaEquipe? pessoa) {
  final acao = pessoa == null ? 'nova-pessoa' : 'mudar-pessoa';
  buffer.writeln(
    '''
<section class="cc-ficha cc-no-print cc-grudado" id="sec-nova-pessoa">
  <h2 class="cc-section-title">${pessoa == null ? 'Acrescentar pessoa' : 'Mudar o cadastro'}</h2>''',
  );
  if (pessoa == null) {
    buffer.writeln(
      '<p class="cc-section-subtitle">Para quem trabalha e não usa o celular.</p>',
    );
  }
  buffer.writeln(
    '''
  <form method="post" action="/acao/equipe/$acao" id="form-$acao" autocomplete="off" data-rascunho>''',
  );
  if (pessoa != null) {
    buffer.writeln(
      '<input type="hidden" name="pessoa_id" value="${pessoa.id}">'
      '<input type="hidden" name="visto" value="${retratoDoCadastro(pessoa)}">',
    );
  }
  buffer.writeln('''
    <div class="cc-field">
      <label class="cc-label" for="pe_nome">Nome</label>
      <input id="pe_nome" class="cc-input" type="text" name="nome" maxlength="80" value="${esc(pessoa?.nome)}" required>
    </div>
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
  buffer.writeln('''
      </select>
    </div>''');
  if (pessoa != null && pessoa.vinculo == VinculoPessoa.temporario) {
    final chegou = pessoa.dataEntrada;
    buffer.writeln('''
    <div class="cc-field">
      <label class="cc-label" for="pe_chegou">Chegou em</label>
      <input id="pe_chegou" class="cc-input" type="date" name="data_entrada" value="${chegou == null ? '' : dataIso(chegou)}">
    </div>''');
  }
  buffer.writeln(
    '''
    <div class="cc-field">
      <label class="cc-label" for="pe_pix">Chave Pix (se tiver)</label>
      <input id="pe_pix" class="cc-input" type="text" name="chave_pix" maxlength="77" value="${esc(pessoa?.chavePix)}" aria-describedby="pe_pix_ajuda">
      <p id="pe_pix_ajuda" class="cc-ajuda-campo">CPF, celular com DDD, e-mail ou chave aleatória.</p>
    </div>
    <div class="cc-actions-row">
      <button type="submit" class="cc-btn cc-btn--principal">${pessoa == null ? 'Acrescentar pessoa' : 'Salvar'}</button>''',
  );
  if (pessoa != null) {
    buffer.writeln(
      '<a class="cc-btn cc-btn--texto" href="${linkDaAba('equipe', parametros: {'ver': 'pessoas'})}">Cancelar</a>',
    );
  }
  buffer.writeln('''
    </div>
  </form>
</section>''');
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
<div class="cc-grid-2 cc-grid-lista">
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
  if (aqui.length > _muitos) {
    _busca(buffer, 'tabela_temporarios');
  }
  buffer.writeln('''
  <form method="post" action="/acao/equipe/saida" id="form-saida" data-rascunho>
  <table class="cc-tabela cc-tabela--linhas" id="tabela_temporarios" data-marcar-todos><thead><tr>
    <th>Nome</th><th class="cc-hide-mobile">Chegou em</th><th class="cc-num">Falta pagar</th>
    <th><span class="cc-so-leitor">Cadastro</span></th></tr></thead><tbody>''');
  for (final p in aqui) {
    buffer.writeln(
      '<tr data-busca="${esc(p.nome)}">'
      '<td><label class="cc-check-card"><input type="checkbox" name="pessoa_ids" value="${p.id}"><span>${esc(p.nome)}</span></label></td>'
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
      '<tr><td><strong>${esc(p.nome)}</strong></td><td>${_dia(p.dataEntrada)}</td>'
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
