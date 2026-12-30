import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/equipe/acesso_ao_celular.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_equipe.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe_dias.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe_perfil.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe_pessoas.dart';

/// O que uma pessoa colheu e ninguém pagou ainda.
typedef ColheitaSemPagar = ({int dias, double alqueires});

/// Dados da tela **Equipe** (`/?aba=equipe`).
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

  /// A parte escolhida: `celular`, `pessoas`, `dias`, `temporarios`,
  /// `administradores`, `senha` ou o `perfil` de uma pessoa.
  final String? ver;

  /// A pessoa que está sendo corrigida em Equipe toda.
  final PessoaEquipe? pessoa;

  /// O servidor pediu para conferir o preço da diária.
  final bool conferir;

  /// Quem foi marcado em Equipe toda para ganhar um PIN.
  final List<PessoaEquipe> darPin;

  /// Da [pessoa], quando ela é fixa: o que muda se ela passar a receber só
  /// CLT, ou deixar de receber.
  final ColheitaSemPagar? semPagar;

  /// Quanto cada pessoa tem de colheita para receber, para Temporários.
  final Map<int, TotalColheita> paraReceber;

  /// Adiantamento que falta descontar de cada pessoa, para Temporários.
  final Map<int, double> adiantado;

  /// O dia aberto em Dias e faltas.
  final DadosDoDia? dia;
  final DadosPerfil? perfil;

  const DadosTelaEquipe({
    required this.usuarios,
    required this.logado,
    required this.dono,
    required this.online,
    required this.agora,
    this.pessoas = const [],
    this.ver,
    this.pessoa,
    this.conferir = false,
    this.darPin = const [],
    this.semPagar,
    this.paraReceber = const {},
    this.adiantado = const {},
    this.dia,
    this.perfil,
  });

  bool get logadoEhDono => ehDonoDaFazenda(logado, dono);

  /// As partes que esta pessoa pode abrir. A senha própria só aparece quando
  /// há login.
  List<({String codigo, String texto})> get partes => [
    (codigo: 'celular', texto: 'Usam o celular'),
    (codigo: 'pessoas', texto: 'Equipe toda'),
    (codigo: 'dias', texto: 'Dias e faltas'),
    (codigo: 'temporarios', texto: 'Temporários'),
    (codigo: 'administradores', texto: 'Administradores'),
    if (logado != null) (codigo: 'senha', texto: 'Minha senha'),
  ];

  String get parte => switch (ver) {
    // Quem não existe mais não tem perfil: volta para a lista.
    'perfil' => 'pessoas',
    _ when partes.any((p) => p.codigo == ver) => ver!,
    _ => partes.first.codigo,
  };

  /// Quem entra no celular e quem pode passar a entrar.
  AcessoAoCelular get acesso => AcessoAoCelular(usuarios, pessoas);
}

/// Quem usa o celular, quem trabalha nos serviços e quem administra.
void renderizarAbaEquipe(StringBuffer buffer, DadosTelaEquipe tela) {
  final parte = tela.parte;
  escreverAbas(
    buffer,
    rotulo: 'Partes da equipe',
    abas: [
      for (final p in tela.partes)
        (
          href: linkDaAba('equipe', parametros: {'ver': p.codigo}),
          texto: p.texto,
          atual: p.codigo == parte,
        ),
    ],
  );
  if (tela.perfil case final perfil?) {
    renderizarPerfil(buffer, tela, perfil);
    return;
  }
  switch (parte) {
    case 'pessoas':
      renderizarPessoasDaEquipe(buffer, tela);
    case 'dias':
      renderizarDiasDaEquipe(buffer, tela.dia!);
    case 'temporarios':
      renderizarTemporarios(buffer, tela);
    case 'administradores':
      _administradores(buffer, tela);
    case 'senha':
      _minhaSenha(buffer);
    default:
      _usamOCelular(buffer, tela);
  }
}

/// Os itens em ordem de nome, sem diferença de acento nem de maiúscula.
List<T> porNome<T>(Iterable<T> itens, String Function(T) nome) =>
    itens.toList()
      ..sort((a, b) => normalizar(nome(a)).compareTo(normalizar(nome(b))));

/// Uma tabela com os ativos e, fechada embaixo, a dos desativados.
void comDesativados<T>(
  StringBuffer buffer, {
  String? id,
  required String cabecalho,
  required List<T> ativos,
  required List<T> desativados,
  required void Function(T item) linha,
  required String vazio,
}) {
  if (ativos.isEmpty) {
    buffer.writeln('<p>$vazio</p>');
  } else {
    buffer.writeln(
      '<div class="cc-table-scroll"><table class="cc-tabela"${id == null ? '' : ' id="$id"'}><thead><tr>$cabecalho</tr></thead><tbody>',
    );
    ativos.forEach(linha);
    buffer.writeln('</tbody></table></div>');
  }
  if (desativados.isNotEmpty) {
    final total = desativados.length;
    buffer.writeln(
      '<details class="cc-abrir cc-abaixo"><summary>$total ${plural(total, 'desativado', 'desativados')}</summary>'
      '<div class="cc-table-scroll"><table class="cc-tabela"><thead><tr>$cabecalho</tr></thead><tbody>',
    );
    desativados.forEach(linha);
    buffer.writeln('</tbody></table></div></details>');
  }
}

/// O botão que desativa ou reativa um cadastro.
String botaoAlternar({
  required String acao,
  required String campo,
  required int? id,
  required String nome,
  required bool ativo,
}) {
  final rotulo = ativo ? 'Desativar' : 'Reativar';
  return '<form method="post" action="$acao">'
      '<input type="hidden" name="$campo" value="$id">'
      '<button type="submit" class="cc-btn cc-btn--texto cc-btn-sm" '
      'aria-label="$rotulo ${esc(nome)}">$rotulo</button></form>';
}

// ---------------------------------------------------------- Usam o celular

void _usamOCelular(StringBuffer buffer, DadosTelaEquipe tela) {
  final trabalhadores = porNome(
    tela.usuarios.where((u) => !u.administrador),
    (u) => u.nome,
  );
  buffer.writeln(
    '''
<div class="cc-grid-2 cc-grid-lista cc-grid-equipe">
<section id="sec-trabalhadores" aria-label="Quem usa o celular">
  <p class="cc-antes">Desativar tira a pessoa de todos os aparelhos na hora. Use quando ela sair da fazenda ou perder o celular.</p>''',
  );
  comDesativados(
    buffer,
    cabecalho:
        '<th>Nome</th><th class="cc-no-print">PIN</th>'
        '<th class="cc-no-print"><span class="cc-so-leitor">Acesso</span></th>',
    ativos: trabalhadores.where((u) => u.ativo).toList(),
    desativados: trabalhadores.where((u) => !u.ativo).toList(),
    linha: (u) => _linhaDoTrabalhador(buffer, u, tela.agora),
    vazio: 'Ninguém cadastrado ainda. Comece pelo primeiro trabalhador.',
  );
  buffer.writeln('''
</section>
<section class="cc-ficha cc-no-print" id="sec-novo-trabalhador">
  <h2 class="cc-section-title">Novo trabalhador</h2>
  <p class="cc-section-subtitle">Ele entra no celular com o nome e este PIN.</p>
  <form method="post" action="/acao/cadastro-trabalhador" id="form-novo-trabalhador" autocomplete="off" data-rascunho${nomesParaAvisar({for (final u in tela.usuarios) u.nome: u.ativo})}>
    ${campoDoNome('c_trab')}
    <div class="cc-field">
      <label class="cc-label" for="c_trab_pin">PIN (6 números)</label>
      ${campoDoPin('c_trab_pin')}
    </div>
    <button type="submit" class="cc-btn cc-btn--principal">Cadastrar trabalhador</button>
  </form>
</section>
</div>''');
}

/// O PIN nunca fica guardado no navegador: `data-fora-do-rascunho`.
String campoDoPin(String id, {String nome = 'pin', bool escondido = false}) =>
    '<input id="$id" class="cc-input cc-input--curto" type="text" name="$nome" inputmode="numeric" '
    'minlength="6" maxlength="6" pattern="[0-9]{6}" title="6 números" autocomplete="off" '
    'data-fora-do-rascunho ${escondido ? 'data-obrigatorio' : 'required'}>';

void _linhaDoTrabalhador(StringBuffer buffer, UsuarioCampo u, DateTime agora) {
  final travado = u.ativo && Autenticacao.travado(u);
  final trocarPin = u.ativo
      ? '''
<details class="cc-na-linha"${travado ? ' open' : ''}>
<summary aria-label="Trocar o PIN de ${esc(u.nome)}">Trocar PIN</summary>
<form method="post" action="/acao/trocar-pin-trabalhador" autocomplete="off">
  <input type="hidden" name="usuario_id" value="${u.id}">
  <label class="cc-label" for="pin_novo_${u.id}">PIN novo (6 números)</label>
  ${campoDoPin('pin_novo_${u.id}')}
  <button type="submit" class="cc-btn cc-btn--principal cc-btn-sm">Salvar PIN</button>
</form></details>'''
      : '';
  buffer.writeln(
    '<tr><td><strong>${esc(u.nome)}</strong>${_foraDoNormal(u, agora, 'Dê um PIN novo para liberar.')}</td>'
    '<td class="cc-no-print">$trocarPin</td>'
    '<td class="cc-no-print">${botaoAlternar(acao: '/acao/equipe/alternar-trabalhador', campo: 'usuario_id', id: u.id, nome: u.nome, ativo: u.ativo)}</td></tr>',
  );
}

/// O que impede a pessoa de entrar agora, se houver.
String _foraDoNormal(UsuarioCampo u, DateTime agora, String comoLiberar) {
  if (!u.ativo) {
    return '';
  }
  if (Autenticacao.travado(u)) {
    return ' ${etiqueta('Travado', Tom.erro)}<small>Errou muitas vezes. $comoLiberar</small>';
  }
  final ate = u.bloqueadoAte;
  if (ate != null && ate.isAfter(agora)) {
    String dois(int n) => n.toString().padLeft(2, '0');
    return ' ${etiqueta('Bloqueado até ${dois(ate.hour)}h${dois(ate.minute)}', Tom.pendente)}'
        '<small>Errou algumas vezes. Libera sozinho.</small>';
  }
  return '';
}

// --------------------------------------------------------- Administradores

void _administradores(StringBuffer buffer, DadosTelaEquipe tela) {
  final dono = tela.dono?.trim() ?? '';
  final administradores = porNome(
    tela.usuarios.where((u) => u.administrador),
    (u) => u.nome,
  );
  final podeMexer = tela.online && tela.logadoEhDono;
  if (podeMexer) {
    buffer.writeln('<div class="cc-grid-2 cc-grid-lista cc-grid-equipe">');
  }
  buffer.writeln(
    '<section id="sec-administradores" aria-label="Administradores">'
    '<p class="cc-antes">${_quemCuidaDosAdministradores(tela, dono)}</p>',
  );
  if (administradores.isEmpty) {
    buffer.writeln('<p>Nenhum administrador cadastrado ainda.</p>');
  } else {
    buffer.writeln('<ul class="cc-pessoas">');
    for (final u in administradores) {
      _administrador(buffer, tela, u, dono, podeMexer: podeMexer);
    }
    buffer.writeln('</ul>');
  }
  buffer.writeln('</section>');
  if (podeMexer) {
    buffer.writeln('''
<section class="cc-ficha cc-no-print" id="sec-novo-administrador">
  <h2 class="cc-section-title">Novo administrador</h2>
  <form method="post" action="/acao/equipe/novo-administrador" id="form-novo-admin" autocomplete="off">
    <div class="cc-field">
      <label class="cc-label" for="na_nome">Nome</label>
      <input id="na_nome" class="cc-input" type="text" name="nome" maxlength="80" autocomplete="off" required>
    </div>
    ${_camposSenhaNova('na')}
    ${_campoSenhaDono('na')}
    <button type="submit" class="cc-btn cc-btn--principal">Criar administrador</button>
  </form>
</section>
</div>''');
  }
}

String _quemCuidaDosAdministradores(DadosTelaEquipe tela, String dono) {
  if (!tela.online) {
    if (tela.logado != null) {
      return 'Neste painel do computador, os administradores são cuidados pelo '
          'terminal: <code>dart run bin/campo.dart --mysql --usuarios</code>. '
          'No endereço da internet, o dono faz isso por aqui.';
    }
    return 'Neste painel, sem login, os administradores são cuidados pelo '
        'terminal: <code>dart run bin/campo.dart --mysql --usuarios</code>. '
        'No endereço da internet, o dono faz isso por aqui.';
  }
  if (dono.isEmpty) {
    return 'O servidor ainda não sabe quem é o dono, por isso ninguém cria '
        'administrador por aqui e a folha fica fechada. Quem instalou o '
        'sistema precisa pôr o nome do dono em <code>SYSTEMAGRO_DONO</code>.';
  }
  if (!tela.logadoEhDono) {
    return 'Só o dono (${esc(dono)}) cria administradores e troca a senha deles.';
  }
  return 'Quem administra confere as anotações e vê o painel inteiro, menos a '
      'folha. Cada mudança aqui pede a sua senha de novo.';
}

void _administrador(
  StringBuffer buffer,
  DadosTelaEquipe tela,
  UsuarioCampo u,
  String dono, {
  required bool podeMexer,
}) {
  final ehDono =
      dono.isNotEmpty && u.nome.trim().toLowerCase() == dono.toLowerCase();
  final eu = tela.logado?.id != null && tela.logado!.id == u.id;
  final papeis = [
    if (ehDono) 'Dono',
    if (eu) 'Você',
    if (!u.ativo) 'Desativado',
  ];
  buffer.writeln(
    '<li><p><strong>${esc(u.nome)}</strong>'
    '${papeis.isEmpty ? '' : ' <span class="cc-subtext">${papeis.join(', ')}</span>'}'
    '${_foraDoNormal(u, tela.agora, 'O dono troca a senha para liberar.')}</p>',
  );
  if (podeMexer && !eu) {
    final alternar = u.ativo ? 'Desativar' : 'Reativar';
    buffer.writeln('''
<div class="cc-pessoas__acoes">
<details class="cc-na-linha">
<summary aria-label="Trocar a senha de ${esc(u.nome)}">Trocar a senha</summary>
<form method="post" action="/acao/equipe/senha-administrador" autocomplete="off">
  <input type="hidden" name="usuario_id" value="${u.id}">
  ${_camposSenhaNova('sa_${u.id}')}
  ${_campoSenhaDono('sa_${u.id}')}
  <button type="submit" class="cc-btn cc-btn--principal cc-btn-sm">Trocar a senha</button>
</form></details>
<details class="cc-na-linha">
<summary aria-label="$alternar ${esc(u.nome)}">$alternar</summary>
<form method="post" action="/acao/equipe/alternar-administrador" autocomplete="off">
  <input type="hidden" name="usuario_id" value="${u.id}">
  ${_campoSenhaDono('aa_${u.id}')}
  <button type="submit" class="cc-btn ${u.ativo ? 'cc-btn--perigo' : 'cc-btn--principal'} cc-btn-sm">$alternar</button>
</form></details>
</div>''');
  }
  buffer.writeln('</li>');
}

// ------------------------------------------------------------- Minha senha

void _minhaSenha(StringBuffer buffer) {
  buffer.writeln('''
<section id="sec-minha-senha" class="cc-ficha cc-ficha--estreita" aria-label="Minha senha">
  <p class="cc-antes">Trocar a senha tira você dos outros aparelhos. Neste você continua.</p>
  <form method="post" action="/acao/equipe/minha-senha" id="form-minha-senha">
    <div class="cc-field">
      <label class="cc-label" for="ms_atual">Senha atual</label>
      <input id="ms_atual" class="cc-input" type="password" name="senha_atual" autocomplete="current-password" required>
    </div>
    ${_camposSenhaNova('ms')}
    <button type="submit" class="cc-btn cc-btn--principal">Trocar minha senha</button>
  </form>
</section>''');
}

String _camposSenhaNova(String prefixo) =>
    '''
<div class="cc-field">
  <label class="cc-label" for="${prefixo}_nova">Senha nova</label>
  <input id="${prefixo}_nova" class="cc-input" type="password" name="senha_nova" minlength="8" autocomplete="new-password" aria-describedby="${prefixo}_nova_ajuda" required>
  <p id="${prefixo}_nova_ajuda" class="cc-ajuda-campo">Pelo menos 8 letras ou números.</p>
</div>
<div class="cc-field">
  <label class="cc-label" for="${prefixo}_repetida">Repita a senha nova</label>
  <input id="${prefixo}_repetida" class="cc-input" type="password" name="senha_repetida" minlength="8" autocomplete="new-password" required>
</div>''';

String _campoSenhaDono(String prefixo) =>
    '''
<div class="cc-field">
  <label class="cc-label" for="${prefixo}_dono">Sua senha, para confirmar</label>
  <input id="${prefixo}_dono" class="cc-input" type="password" name="senha_dono" autocomplete="current-password" required>
</div>''';
