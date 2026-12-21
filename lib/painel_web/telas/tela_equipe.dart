import 'dart:convert';

import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_equipe.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart';

const _htmlEsc = HtmlEscape();
String _esc(Object? valor) => _htmlEsc.convert(valor?.toString() ?? '');

/// Dados da aba **Equipe**.
class DadosTelaEquipe {
  /// Todos os usuários do celular e do painel (ativos e desativados).
  final List<UsuarioCampo> usuarios;

  /// Administrador logado (online), ou null no computador sem login.
  final UsuarioCampo? logado;

  /// Nome do dono (`SYSTEMAGRO_DONO`), ou null.
  final String? dono;

  /// Painel na internet, com login.
  final bool online;

  final DateTime agora;

  /// Pessoas da equipe (com e sem login no celular, sem dados salariais).
  final List<PessoaEquipe> pessoas;

  const DadosTelaEquipe({
    required this.usuarios,
    required this.logado,
    required this.dono,
    required this.online,
    required this.agora,
    this.pessoas = const [],
  });

  bool get logadoEhDono => ehDonoDaFazenda(logado, dono);
}

/// Renderiza a aba **Equipe**: quem usa o sistema, desativar trabalhador,
/// a própria senha e (só o dono) os administradores.
void renderizarAbaEquipe(StringBuffer buffer, DadosTelaEquipe tela) {
  final trabalhadores = [
    for (final u in tela.usuarios)
      if (!u.administrador) u,
  ]..sort((a, b) => _ordem(a, b));
  final administradores = [
    for (final u in tela.usuarios)
      if (u.administrador) u,
  ]..sort((a, b) => _ordem(a, b));

  _secaoPessoasEquipe(buffer, tela);
  _secaoTrabalhadores(buffer, tela, trabalhadores);
  _secaoAdministradores(buffer, tela, administradores);
  if (tela.online && tela.logado != null) {
    _secaoMinhaSenha(buffer);
  }
}

void _secaoPessoasEquipe(StringBuffer buffer, DadosTelaEquipe tela) {
  final loginsPorId = {
    for (final u in tela.usuarios)
      if (u.id != null) u.id!: u,
  };
  final pessoasOrdenadas = [...tela.pessoas]
    ..sort((a, b) {
      if (a.ativo != b.ativo) return a.ativo ? -1 : 1;
      return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
    });

  buffer.writeln('<section id="sec-pessoas-equipe" class="cc-tile">');
  buffer.writeln(
    '<h2 class="cc-section-title">Pessoas da equipe (com e sem celular)</h2>',
  );
  buffer.writeln(
    '<p class="cc-section-subtitle">Lista usada para anotar quem trabalhou nos '
    'serviços (inclui diaristas sem login no celular).</p>',
  );

  buffer.writeln(
    '<form method="post" action="/acao/equipe/nova-pessoa" '
    'id="form-nova-pessoa" style="margin-bottom:1.25rem;" autocomplete="off">',
  );
  buffer.writeln('<div class="cc-form-grid">');
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="pe_nome">Nome da pessoa</label>'
    '<input id="pe_nome" class="cc-input" type="text" name="nome" '
    'maxlength="80" placeholder="Ex.: Beltrano Teste" required>'
    '</div>',
  );
  buffer.writeln(
    '<div class="cc-field">'
    '<label class="cds--label" for="pe_vinculo">Vínculo</label>'
    '<select id="pe_vinculo" class="cc-select" name="vinculo">'
    '<option value="fixo">Fixo</option>'
    '<option value="diarista">Diarista</option>'
    '<option value="empreita">Empreita</option>'
    '</select>'
    '</div>',
  );
  buffer.writeln(
    '<div class="cc-field">'
    '<button type="submit" class="cds--btn cds--btn--primary cc-btn">'
    'Acrescentar pessoa</button>'
    '</div>',
  );
  buffer.writeln('</div></form>');

  if (pessoasOrdenadas.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Nenhuma pessoa da equipe cadastrada ainda.</p>',
    );
    buffer.writeln('</section>');
    return;
  }

  buffer.writeln('<div class="cc-table-scroll">');
  buffer.writeln(
    '<table class="cds--data-table cds--data-table--compact">'
    '<thead><tr>'
    '<th>Nome</th>'
    '<th>Vínculo</th>'
    '<th>Celular</th>'
    '<th>Situação</th>'
    '<th class="cc-no-print">Ação</th>'
    '</tr></thead><tbody>',
  );
  for (final p in pessoasOrdenadas) {
    final login = p.usuarioCampoId != null
        ? loginsPorId[p.usuarioCampoId!]
        : null;
    final celularHtml = login != null
        ? _tag('Ligado: ${login.nome}', 'blue')
        : '<span class="cc-subtext">Sem celular</span>';
    final statusHtml = p.ativo
        ? _tag('Ativo', 'green')
        : _tag('Desativado', 'cool-gray');
    final rotulo = p.ativo ? 'Desativar' : 'Reativar';
    final classe = p.ativo
        ? 'cds--btn--danger--tertiary'
        : 'cds--btn--tertiary';
    buffer.writeln(
      '<tr>'
      '<td><strong>${_esc(p.nome)}</strong></td>'
      '<td>${_esc(rotuloVinculo(p.vinculo))}</td>'
      '<td>$celularHtml</td>'
      '<td>$statusHtml</td>'
      '<td class="cc-no-print">'
      '<form method="post" action="/acao/equipe/alternar-pessoa" style="margin:0">'
      '<input type="hidden" name="pessoa_id" value="${p.id}">'
      '<button type="submit" class="cds--btn $classe cc-btn-sm" '
      'aria-label="$rotulo ${_esc(p.nome)}">$rotulo</button>'
      '</form></td>'
      '</tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
  buffer.writeln('</section>');
}

int _ordem(UsuarioCampo a, UsuarioCampo b) {
  if (a.ativo != b.ativo) {
    return a.ativo ? -1 : 1;
  }
  return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
}

String _situacao(UsuarioCampo u, DateTime agora) {
  if (!u.ativo) {
    return _tag('Desativado', 'cool-gray');
  }
  if (Autenticacao.travado(u)) {
    return _tag('Travado: troque o PIN ou a senha', 'red');
  }
  final ate = u.bloqueadoAte;
  if (ate != null && ate.isAfter(agora)) {
    final hora =
        '${ate.hour.toString().padLeft(2, '0')}:'
        '${ate.minute.toString().padLeft(2, '0')}';
    return _tag('Bloqueado até $hora', 'warm-gray');
  }
  return _tag('Ativo', 'green');
}

String _tag(String texto, String cor) =>
    '<span class="cds--tag cds--tag--sm cds--tag--$cor">'
    '<span class="cds--tag__label">${_esc(texto)}</span></span>';

void _secaoTrabalhadores(
  StringBuffer buffer,
  DadosTelaEquipe tela,
  List<UsuarioCampo> trabalhadores,
) {
  buffer.writeln('<section id="sec-trabalhadores" class="cc-tile">');
  buffer.writeln('<h2 class="cc-section-title">Trabalhadores do celular</h2>');
  buffer.writeln(
    '<p class="cc-section-subtitle">Desativar tira a pessoa de todos os '
    'aparelhos na hora (saiu da fazenda ou perdeu o celular). Para cadastrar '
    'ou trocar o PIN, use a aba <a href="/?aba=cadastros#sec-trabalhadores-campo">Cadastros</a>.</p>',
  );
  if (trabalhadores.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Nenhum trabalhador cadastrado ainda.</p>',
    );
    buffer.writeln('</section>');
    return;
  }
  buffer.writeln('<div class="cc-table-scroll">');
  buffer.writeln(
    '<table class="cds--data-table cds--data-table--compact">'
    '<thead><tr><th>Nome</th><th>Situação</th><th class="cc-no-print">Ação</th></tr></thead><tbody>',
  );
  for (final u in trabalhadores) {
    final rotulo = u.ativo ? 'Desativar' : 'Reativar';
    final classe = u.ativo
        ? 'cds--btn--danger--tertiary'
        : 'cds--btn--tertiary';
    buffer.writeln(
      '<tr><td>${_esc(u.nome)}</td><td>${_situacao(u, tela.agora)}</td>'
      '<td class="cc-no-print">'
      '<form method="post" action="/acao/equipe/alternar-trabalhador" style="margin:0">'
      '<input type="hidden" name="usuario_id" value="${u.id}">'
      '<button type="submit" class="cds--btn $classe cc-btn-sm" '
      'aria-label="$rotulo ${_esc(u.nome)}">$rotulo</button>'
      '</form></td></tr>',
    );
  }
  buffer.writeln('</tbody></table></div>');
  buffer.writeln('</section>');
}

void _secaoAdministradores(
  StringBuffer buffer,
  DadosTelaEquipe tela,
  List<UsuarioCampo> administradores,
) {
  final dono = tela.dono?.trim() ?? '';
  buffer.writeln('<section id="sec-administradores" class="cc-tile">');
  buffer.writeln('<h2 class="cc-section-title">Administradores</h2>');
  if (administradores.isEmpty) {
    buffer.writeln(
      '<p class="cc-subtext">Nenhum administrador cadastrado ainda.</p>',
    );
  } else {
    buffer.writeln('<div class="cc-table-scroll">');
    buffer.writeln(
      '<table class="cds--data-table cds--data-table--compact">'
      '<thead><tr><th>Nome</th><th>Situação</th></tr></thead><tbody>',
    );
    for (final u in administradores) {
      final ehDono =
          dono.isNotEmpty && u.nome.trim().toLowerCase() == dono.toLowerCase();
      final eu = tela.logado?.id != null && tela.logado!.id == u.id;
      final marcas = [
        if (ehDono) _tag('Dono', 'purple'),
        if (eu) _tag('Você', 'blue'),
      ].join(' ');
      buffer.writeln(
        '<tr><td>${_esc(u.nome)} $marcas</td>'
        '<td>${_situacao(u, tela.agora)}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }

  if (!tela.online) {
    buffer.writeln(
      '<p class="cc-subtext">No computador, sem login, os administradores são '
      'cuidados pelo terminal: <code>dart run bin/campo.dart --mysql '
      '--usuarios</code>. Online, o dono faz isso aqui.</p>',
    );
    buffer.writeln('</section>');
    return;
  }
  if (dono.isEmpty) {
    buffer.writeln(
      '<p class="cc-alert-explain" role="status">O servidor ainda não sabe quem '
      'é o dono. Coloque <code>SYSTEMAGRO_DONO=</code> com o nome do seu '
      'administrador no <code>.env</code> do servidor e reinicie. Até lá, '
      'ninguém cria administradores aqui e a folha fica fechada.</p>',
    );
    buffer.writeln('</section>');
    return;
  }
  if (!tela.logadoEhDono) {
    buffer.writeln(
      '<p class="cc-subtext">Só o dono (${_esc(dono)}) cria administradores e '
      'troca a senha deles.</p>',
    );
    buffer.writeln('</section>');
    return;
  }

  final outros = [
    for (final u in administradores)
      if (u.id != tela.logado!.id) u,
  ];
  buffer.writeln(
    '<p class="cc-section-subtitle">Cada ação aqui pede a <strong>sua</strong> '
    'senha de novo, para ninguém criar um administrador num painel que ficou '
    'aberto.</p>',
  );
  buffer.writeln('<div class="cc-grid-2">');

  buffer.writeln(
    '<form method="post" action="/acao/equipe/novo-administrador" '
    'id="form-novo-admin" autocomplete="off">',
  );
  buffer.writeln('<h3 class="cc-section-title">Novo administrador</h3>');
  buffer.writeln(
    _campoTexto('na_nome', 'nome', 'Nome', autocomplete: 'off', maxlength: 80),
  );
  buffer.writeln(_camposSenhaNova('na'));
  buffer.writeln(_campoSenhaDono('na'));
  buffer.writeln(
    '<button type="submit" class="cds--btn cds--btn--primary cc-btn">'
    'Criar administrador</button>',
  );
  buffer.writeln('</form>');

  buffer.writeln('<div>');
  if (outros.isEmpty) {
    buffer.writeln('<h3 class="cc-section-title">Outros administradores</h3>');
    buffer.writeln(
      '<p class="cc-subtext">Por enquanto só você. Quem você criar aparece '
      'aqui para trocar a senha ou desativar.</p>',
    );
  } else {
    buffer.writeln(
      '<form method="post" action="/acao/equipe/senha-administrador" '
      'id="form-senha-admin" autocomplete="off">',
    );
    buffer.writeln(
      '<h3 class="cc-section-title">Trocar a senha de outro administrador</h3>',
    );
    buffer.writeln(_seletor('sa_quem', outros));
    buffer.writeln(_camposSenhaNova('sa'));
    buffer.writeln(_campoSenhaDono('sa'));
    buffer.writeln(
      '<button type="submit" class="cds--btn cds--btn--secondary cc-btn">'
      'Trocar a senha</button>',
    );
    buffer.writeln('</form>');

    buffer.writeln(
      '<form method="post" action="/acao/equipe/alternar-administrador" '
      'id="form-alternar-admin" autocomplete="off" style="margin-top:1.5rem">',
    );
    buffer.writeln('<h3 class="cc-section-title">Desativar ou reativar</h3>');
    buffer.writeln(_seletor('aa_quem', outros, comSituacao: true));
    buffer.writeln(_campoSenhaDono('aa'));
    buffer.writeln(
      '<button type="submit" class="cds--btn cds--btn--danger--tertiary cc-btn">'
      'Desativar ou reativar</button>',
    );
    buffer.writeln('</form>');
  }
  buffer.writeln('</div>');
  buffer.writeln('</div>');
  buffer.writeln('</section>');
}

void _secaoMinhaSenha(StringBuffer buffer) {
  buffer.writeln(
    '<section id="sec-minha-senha" class="cc-tile" style="max-width:44rem;">',
  );
  buffer.writeln('<h2 class="cc-section-title">Minha senha</h2>');
  buffer.writeln(
    '<p class="cc-section-subtitle">Pelo menos 8 letras. Trocar a senha tira '
    'você dos outros aparelhos; neste você continua.</p>',
  );
  buffer.writeln(
    '<form method="post" action="/acao/equipe/minha-senha" id="form-minha-senha">',
  );
  buffer.writeln(
    '<div class="cc-field"><label class="cds--label" for="ms_atual">Senha atual</label>'
    '<input id="ms_atual" class="cc-input" type="password" name="senha_atual" '
    'autocomplete="current-password" required></div>',
  );
  buffer.writeln(_camposSenhaNova('ms'));
  buffer.writeln(
    '<button type="submit" class="cds--btn cds--btn--primary cc-btn">'
    'Trocar minha senha</button>',
  );
  buffer.writeln('</form>');
  buffer.writeln('</section>');
}

String _campoTexto(
  String id,
  String nome,
  String rotulo, {
  String autocomplete = 'off',
  int maxlength = 80,
}) =>
    '<div class="cc-field"><label class="cds--label" for="$id">$rotulo</label>'
    '<input id="$id" class="cc-input" type="text" name="$nome" '
    'maxlength="$maxlength" autocomplete="$autocomplete" required></div>';

String _camposSenhaNova(String prefixo) =>
    '<div class="cc-field"><label class="cds--label" for="${prefixo}_nova">Senha nova</label>'
    '<input id="${prefixo}_nova" class="cc-input" type="password" name="senha_nova" '
    'minlength="8" autocomplete="new-password" required>'
    '<p class="cds--form__helper-text">Pelo menos 8 letras.</p></div>'
    '<div class="cc-field"><label class="cds--label" for="${prefixo}_repetida">Repita a senha nova</label>'
    '<input id="${prefixo}_repetida" class="cc-input" type="password" name="senha_repetida" '
    'minlength="8" autocomplete="new-password" required></div>';

String _campoSenhaDono(String prefixo) =>
    '<div class="cc-field"><label class="cds--label" for="${prefixo}_dono">Sua senha (para confirmar)</label>'
    '<input id="${prefixo}_dono" class="cc-input" type="password" name="senha_dono" '
    'autocomplete="current-password" required></div>';

String _seletor(
  String id,
  List<UsuarioCampo> usuarios, {
  bool comSituacao = false,
}) {
  final opcoes = StringBuffer();
  for (final u in usuarios) {
    final extra = comSituacao
        ? (u.ativo ? ' (ativo: desativar)' : ' (desativado: reativar)')
        : '';
    opcoes.write(
      '<option value="${u.id}">${_esc(u.nome)}${_esc(extra)}</option>',
    );
  }
  return '<div class="cc-field"><label class="cds--label" for="$id">Administrador</label>'
      '<select id="$id" class="cc-select" name="usuario_id" required>$opcoes</select></div>';
}
