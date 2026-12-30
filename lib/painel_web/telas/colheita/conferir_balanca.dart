import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/balanca/balanca_repository.dart';
import 'package:caderno_fazenda/balanca/contas_balanca.dart';
import 'package:caderno_fazenda/balanca/previa_balanca.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_balanca.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/balanca_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/campos_da_balanca.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';

/// Quantas linhas de cada lista de problemas aparecem.
const _linhasDeProblema = 20;

/// Quantas colheitas já anotadas aparecem para responder uma por uma. As outras
/// seguem a resposta de todas.
const _repetidasNaTela = 200;

/// O que tem no arquivo da balança que a pessoa escolheu, e o que falta dizer
/// para guardar.
class ConferirBalanca extends ParteDaColheita {
  final String senha;
  final ArquivoParaConferir conferindo;
  final PreviaBalanca previa;
  final List<PessoaEquipe> pessoas;
  final List<Talhao> talhoes;

  /// Serviços contados em alqueires.
  final List<Operacao> servicos;

  /// O serviço que já vem marcado.
  final int? servicoId;

  const ConferirBalanca({
    required this.senha,
    required this.conferindo,
    required this.previa,
    required this.pessoas,
    required this.talhoes,
    required this.servicos,
    required this.servicoId,
  });

  @override
  String get aba => 'balanca';

  @override
  void desenhar(StringBuffer buffer) {
    if (previa.novas.isEmpty) {
      _nadaNovo(buffer);
      return;
    }
    final dias = diasDe(previa.novas);
    buffer.writeln(
      '''
<form method="post" action="/acao/colheita/balanca-guardar" class="cc-aplicar">
  <input type="hidden" name="previa" value="${esc(senha)}">
  <input type="hidden" name="visto" value="${previa.visto}">
  <div class="cc-ficha">
    <section class="cc-parte" aria-labelledby="titulo-previa-balanca">
      <h2 id="titulo-previa-balanca">Balança de ${deUmDiaAOutro(dias.first, dias.last)}</h2>
      <p class="cc-antes">Nada foi guardado ainda.${previa.jaGuardadas == 0 ? '' : ' ${_jaGuardadas()}'}</p>''',
    );
    if (previa.outraColheita) {
      escreverAviso(
        buffer,
        tom: Tom.pendente,
        titulo: 'O último arquivo guardado foi de outra colheita',
        detalheHtml:
            'Os códigos da balança podem ter mudado de dono. Confira quem é '
            'cada um.',
      );
    }
    _porDia(buffer);
    buffer.writeln('</section>');
    _avisos(buffer);
    _pessoas(buffer);
    _talhoes(buffer);
    _repetidas(buffer);
    _recusadas(buffer);
    _diferentes(buffer);
    _conhecidos(buffer);
    buffer.writeln('</div>');
    _guardar(buffer);
    buffer.writeln('</form>');
  }

  String _jaGuardadas() => previa.jaGuardadas == 1
      ? 'Outra pesagem do arquivo já estava guardada e não entra de novo.'
      : 'Outras ${previa.jaGuardadas} pesagens do arquivo já estavam guardadas '
            'e não entram de novo.';

  void _nadaNovo(StringBuffer buffer) {
    buffer.writeln('<div class="cc-stack">');
    escreverVazio(
      buffer,
      titulo: 'Nada de novo neste arquivo',
      textoHtml: 'As pesagens dele já estão guardadas.',
      acaoHtml:
          '<a class="cc-btn cc-btn--secundario" href="${linkDaColheita('balanca')}">Voltar</a>',
    );
    _recusadas(buffer, perguntar: false);
    _diferentes(buffer);
    buffer.writeln('</div>');
  }

  // ------------------------------------------------------------ o que veio

  void _porDia(StringBuffer buffer) {
    final grupos = <(DateTime, TalhaoNaBalanca), List<Pesagem>>{};
    for (final p in previa.novas) {
      grupos.putIfAbsent((p.dia, p.talhao), () => []).add(p);
    }
    final escolhido = {for (final t in previa.talhoes) t.nome: t.talhaoId};
    final nomes = {for (final t in talhoes) t.id!: t.nome};
    final ordem = grupos.keys.toList()
      ..sort(
        (a, b) => switch (a.$1.compareTo(b.$1)) {
          0 => a.$2.nome.compareTo(b.$2.nome),
          final dia => dia,
        },
      );
    buffer.writeln(
      '''
<div class="cc-table-scroll${ordem.length > 12 ? ' cc-lista-alta' : ''}"><table class="cc-tabela"><thead><tr>
  <th>Dia</th><th>Talhão</th><th class="cc-num cc-hide-mobile">Pessoas</th><th class="cc-num cc-hide-mobile">1 alqueire</th><th class="cc-num">Alqueires</th></tr></thead><tbody>''',
    );
    for (final chave in ordem) {
      final (dia, talhao) = chave;
      final pesagens = grupos[chave]!;
      final soma = somarPesagens(pesagens);
      final nome = nomes[escolhido[talhao]];
      buffer.writeln(
        '<tr><td>${formatarData(dia)}</td>'
        '<td><strong>${esc(nome ?? talhao.nome)}</strong>'
        '<small>${esc(nome == null ? talhao.usuario : talhao.nome)}</small></td>'
        '<td class="cc-num cc-hide-mobile">${soma.pessoas}</td>'
        '<td class="cc-num cc-hide-mobile">${pesoDoAlqueire([for (final p in pesagens) p.pesoAlqueireKg])}</td>'
        '<td class="cc-num">${quantidadeBr(soma.alqueires, 2)}<small>${quantidadeBr(soma.quilos, 2)}&nbsp;kg</small></td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div>');
  }

  void _avisos(StringBuffer buffer) {
    if (previa.avisos.isEmpty) {
      return;
    }
    final conferi = previa.vistoDosAvisos;
    buffer.writeln('''
<section class="cc-parte" aria-labelledby="titulo-fora-do-comum">
  <h2 id="titulo-fora-do-comum">Fora do comum</h2>
  <ul class="cc-lista">
    ${[for (final a in previa.avisos.take(_linhasDeProblema)) '<li>${esc(a)}</li>'].join('\n')}
  </ul>
  ${_eMais(previa.avisos.length)}
  <label class="cc-check-card cc-conferi"><input type="checkbox" name="conferi" value="$conferi"${conferindo.escolhas.conferi == conferi ? ' checked' : ''}><span>Conferi, está certo</span></label>
</section>''');
  }

  static String _eMais(int total, [int mostradas = _linhasDeProblema]) =>
      total <= mostradas
      ? ''
      : '<p class="cc-abaixo">E mais ${total - mostradas}.</p>';

  // ---------------------------------------------------------- quem é quem

  void _pessoas(StringBuffer buffer) {
    final novas = [
      for (final p in previa.pessoas)
        if (!p.conhecida) p,
    ];
    if (novas.isEmpty) {
      return;
    }
    final faltam = novas.where((p) => p.quem == null).length;
    buffer.writeln(
      '''
<section class="cc-parte" aria-labelledby="titulo-quem-e">
  <h2 id="titulo-quem-e">Quem é cada um</h2>
  <p class="cc-antes">O sistema ainda não conhece ${novas.length == 1 ? 'este nome' : 'estes nomes'} da balança. É só dizer uma vez: nos próximos arquivos já vem certo.</p>''',
    );
    _tabelaDePessoas(buffer, 'tabela_quem_e', novas);
    if (faltam > 1) {
      buffer.writeln(
        '<label class="cc-check-card cc-abaixo"><input type="checkbox" name="cadastrar_todas" value="sim">'
        '<span>Quem eu não responder é pessoa nova: cadastrar com o nome da balança</span></label>',
      );
    }
    buffer.writeln('</section>');
  }

  void _tabelaDePessoas(
    StringBuffer buffer,
    String id,
    List<PessoaNaPrevia> quais,
  ) {
    if (quais.length > 12) {
      buffer.writeln('''
  <div class="cc-field cc-busca">
    <label class="cc-label" for="busca_$id">Buscar pessoa</label>
    <input id="busca_$id" class="cc-input" type="search" data-filtra="$id">
  </div>''');
    }
    buffer.writeln(
      '<table class="cc-tabela cc-tabela--fichas cc-tabela--linhas cc-tabela--escolha" id="$id"><thead><tr>'
      '<th>Na balança</th><th>Colheu</th><th>Quem é</th></tr></thead><tbody>',
    );
    final equipe = OpcoesDePessoa(pessoas);
    for (final p in quais) {
      final n = conferindo.pessoas[p.nome]!;
      final nome = p.nome.nome;
      final quem = p.quem;
      final escolhida = quem == null
          ? ''
          : quem.nomeNovo != null
          ? 'nova'
          : '${quem.pessoaId ?? 'fora'}';
      buffer.writeln('''
<tr data-busca="${esc(nome)}">
  <td><strong>${esc(nome)}</strong><small>código ${esc(p.nome.codigo)}</small></td>
  <td>${_quanto(p.soma)}</td>
  <td><select class="cc-select" name="pessoa_$n" aria-label="Quem é ${esc(nome)}">
    ${opcoesFixas(const {'': 'Escolha', 'nova': 'Cadastrar pessoa nova', 'fora': 'Deixar de fora por enquanto'}, escolhida)}
    ${equipe.html(parecidas: p.parecidas, escolhida: quem?.pessoaId)}</select>
    <div data-so-se="pessoa_$n=nova"><input class="cc-input" type="text" name="nome_$n" value="${esc(quem?.nomeNovo ?? nome)}" maxlength="80" autocomplete="off" aria-label="Nome para cadastrar ${esc(nome)}"></div>
    ${p.problema == null ? '' : '<p class="cc-ruim">${esc(p.problema)}</p>'}</td>
</tr>''');
    }
    buffer.writeln('</tbody></table>');
    if (quais.length > 12) {
      buffer.writeln(
        '<p class="cc-abaixo" data-sem-resultado="$id" hidden>Ninguém com esse nome no arquivo.</p>',
      );
    }
  }

  static String _quanto(SomaDaBalanca soma) =>
      '${alqueiresPorExtenso(soma.alqueires)}'
      '<small>${contar(soma.pesagens, 'pesagem', 'pesagens')}, ${quantidadeBr(soma.quilos, 2)}&nbsp;kg</small>';

  void _talhoes(StringBuffer buffer) {
    final novos = [
      for (final t in previa.talhoes)
        if (!t.conhecido) t,
    ];
    if (novos.isEmpty) {
      return;
    }
    buffer.writeln(
      '''
<section class="cc-parte" aria-labelledby="titulo-qual-talhao">
  <h2 id="titulo-qual-talhao">Qual é cada talhão</h2>
  <p class="cc-antes">A balança corta os nomes compridos. Também é só dizer uma vez.</p>''',
    );
    final confundem = {
      for (final t in novos)
        if (t.cortadosIguais.isNotEmpty)
          nomesJuntos([for (final x in t.cortadosIguais) x.nome]),
    };
    for (final nomes in confundem) {
      buffer.writeln(
        '<p class="cc-antes">${esc(nomes)} ficam com o mesmo nome na balança, '
        'por isso a tela pergunta toda vez. Se este arquivo tiver pesagens de '
        'mais de um, guarde em um deles e depois corrija as outras.</p>',
      );
    }
    _tabelaDeTalhoes(buffer, novos);
    buffer.writeln('</section>');
  }

  void _tabelaDeTalhoes(StringBuffer buffer, List<TalhaoNaPrevia> quais) {
    buffer.writeln(
      '<table class="cc-tabela cc-tabela--fichas cc-tabela--linhas cc-tabela--escolha"><thead><tr>'
      '<th>Na balança</th><th>Colheram</th><th>Qual é</th></tr></thead><tbody>',
    );
    for (final t in quais) {
      final n = conferindo.talhoes[t.nome]!;
      final nome = t.nome.nome;
      final escolhido = t.deFora ? 'fora' : '${t.talhaoId ?? ''}';
      buffer.writeln('''
<tr>
  <td><strong>${esc(nome)}</strong><small>${esc(t.nome.usuario)}</small></td>
  <td>${_quanto(t.soma)}</td>
  <td><select class="cc-select" name="talhao_$n" aria-label="Qual é ${esc(nome)}, ${esc(t.nome.usuario)}">
    ${opcoesFixas(const {'': 'Escolha', 'fora': 'Deixar de fora por enquanto'}, escolhido)}
    ${opcoesDeTalhao(talhoes, parecidos: t.parecidos, escolhido: t.talhaoId)}</select></td>
</tr>''');
    }
    buffer.writeln('</tbody></table>');
  }

  /// O que já se sabia de outros arquivos: não precisa de resposta, mas dá para
  /// trocar.
  void _conhecidos(StringBuffer buffer) {
    final sabidas = [
      for (final p in previa.pessoas)
        if (p.conhecida) p,
    ];
    final sabidos = [
      for (final t in previa.talhoes)
        if (t.conhecido) t,
    ];
    if (sabidas.isEmpty && sabidos.isEmpty) {
      return;
    }
    buffer.writeln('<div class="cc-parte">');
    if (sabidas.isNotEmpty) {
      final aberto =
          previa.outraColheita || sabidas.any((p) => p.problema != null);
      buffer.writeln(
        '<details class="cc-abrir"${aberto ? ' open' : ''}><summary>'
        '${contar(sabidas.length, 'pessoa que o sistema já conhece', 'pessoas que o sistema já conhece')}</summary><div>',
      );
      _tabelaDePessoas(buffer, 'tabela_conhecidas', sabidas);
      buffer.writeln('</div></details>');
    }
    if (sabidos.isNotEmpty) {
      buffer.writeln(
        '<details class="cc-abrir"><summary>'
        '${contar(sabidos.length, 'talhão que o sistema já conhece', 'talhões que o sistema já conhece')}</summary><div>',
      );
      _tabelaDeTalhoes(buffer, sabidos);
      buffer.writeln('</div></details>');
    }
    buffer.writeln('</div>');
  }

  // -------------------------------------------------------------- dúvidas

  /// Uma pergunta só, que vale para todas. Quem precisa responder diferente
  /// abre a lista.
  void _repetidas(StringBuffer buffer) {
    final repetidas = previa.repetidas;
    if (repetidas.isEmpty) {
      return;
    }
    final respostas = {for (final r in repetidas) r.eAMesma};
    final igual = respostas.length == 1;
    final varias = repetidas.length > 1;
    buffer.writeln(
      '''
<section class="cc-parte" aria-labelledby="titulo-ja-anotada">
  <h2 id="titulo-ja-anotada">Já tinha colheita anotada</h2>
  <p class="cc-antes">${varias ? 'Em ${repetidas.length} casos, a pessoa já tem colheita anotada à mão ou pelo celular no mesmo dia e talhão. São as mesmas que passaram na balança?' : 'Esta pessoa já tem colheita anotada à mão ou pelo celular no mesmo dia e talhão. É a mesma que passou na balança?'}</p>''',
    );
    if (varias) {
      buffer.writeln(
        '${_eAMesma('mesma_todas', igual ? respostas.single : null, varias: true)}'
        '<details class="cc-abrir"${igual ? '' : ' open'}><summary>Ver quem são e responder um por um</summary><div>',
      );
    }
    final nomes = {for (final p in pessoas) p.id!: p.nome};
    final onde = {for (final t in talhoes) t.id!: t.nome};
    buffer.writeln('<ul class="cc-pessoas">');
    for (final r in repetidas.take(_repetidasNaTela)) {
      buffer.writeln(
        '<li><p><strong>${esc(nomes[r.qual.pessoaId])}</strong>, ${esc(onde[r.qual.talhaoId])}, ${formatarData(r.qual.dia)}'
        '<small>Anotado: ${esc(_anotado(r))}. Na balança: ${alqueiresPorExtenso(r.naBalanca.alqueires)}.</small></p>'
        '${_eAMesma(campoDaRepetida(r.qual), varias && igual ? null : r.eAMesma)}</li>',
      );
    }
    buffer.writeln('</ul>');
    if (varias) {
      buffer.writeln(
        '${_eMais(repetidas.length, _repetidasNaTela)}</div></details>',
      );
    }
    buffer.writeln('</section>');
  }

  static String _anotado(ColheitaRepetida r) {
    final semPeso = r.anotadas.any((p) => p.quantidade == null);
    return semPeso
        ? '${quantidadeBr(somar([for (final p in r.anotadas) p.pesoKg ?? 0]), 2)} kg'
        : alqueiresPorExtenso(
            somar([for (final p in r.anotadas) p.quantidade!]),
          );
  }

  static String _eAMesma(String campo, bool? resposta, {bool varias = false}) =>
      '''
<div class="cc-check-grid cc-check-grid--curto">
  <label class="cc-check-card"><input type="radio" name="$campo" value="sim"${resposta == true ? ' checked' : ''}><span>${varias ? 'São as mesmas, não somar' : 'É a mesma, não somar'}</span></label>
  <label class="cc-check-card"><input type="radio" name="$campo" value="nao"${resposta == false ? ' checked' : ''}><span>${varias ? 'São outras, somar' : 'É outra, somar'}</span></label>
</div>''';

  void _recusadas(StringBuffer buffer, {bool perguntar = true}) {
    final recusadas = previa.recusadas;
    if (recusadas.isEmpty) {
      return;
    }
    buffer.writeln('''
<section class="cc-parte" aria-labelledby="titulo-recusadas">
  <h2 id="titulo-recusadas">${recusadas.length == 1 ? '1 linha não deu para ler' : '${recusadas.length} linhas não deram para ler'}</h2>
  <ul class="cc-lista">
    ${[for (final r in recusadas.take(_linhasDeProblema)) '<li>${esc(comPonto('Linha ${r.linha}. ${r.motivo}'))}</li>'].join('\n')}
  </ul>
  ${_eMais(recusadas.length)}''');
    if (perguntar) {
      buffer.writeln(
        '<label class="cc-check-card cc-conferi"><input type="checkbox" name="sem_recusadas" value="sim"${conferindo.escolhas.semAsRecusadas ? ' checked' : ''}>'
        '<span>${recusadas.length == 1 ? 'Guardar sem essa linha' : 'Guardar sem essas linhas'}</span></label>',
      );
    }
    buffer.writeln('</section>');
  }

  void _diferentes(StringBuffer buffer) {
    final diferentes = previa.diferentes;
    if (diferentes.isEmpty) {
      return;
    }
    String como(Pesagem p) =>
        '${p.nomePessoa}, ${p.nomeTalhao}, ${quantidadeBr(p.liquidoKg, 2)} kg, '
        'alqueire de ${quantidadeBr(p.pesoAlqueireKg, 2)} kg';
    buffer.writeln('''
<section class="cc-parte" aria-labelledby="titulo-diferentes">
  <h2 id="titulo-diferentes">Já guardadas com outros dados</h2>
  <p class="cc-antes">Estas pesagens não mudam. Se o arquivo novo é que está certo, corrija no arquivo em que elas estão.</p>
  <ul class="cc-lista">''');
    for (final d in diferentes.take(_linhasDeProblema)) {
      buffer.writeln(
        '<li><span>Pesagem ${d.guardada.numero}, ${dataEHora(d.guardada.quando)}'
        '<small>Guardada: ${esc(como(d.guardada))}</small>'
        '<small>Neste arquivo: ${esc(como(d.noArquivo))}</small></span></li>',
      );
    }
    buffer.writeln('</ul>${_eMais(diferentes.length)}</section>');
  }

  // -------------------------------------------------------------- guardar

  void _guardar(StringBuffer buffer) {
    final soma = somarPesagens(previa.novas);
    final linhas = {
      'Pesagens': quantidadeBr(soma.pesagens.toDouble()),
      'Pessoas': '${soma.pessoas}',
      'Quilos': quantidadeBr(soma.quilos, 2),
      'Alqueires': quantidadeBr(soma.alqueires, 2),
    };
    buffer.writeln('''
<aside class="cc-aplicar__conta" aria-labelledby="titulo-total-balanca">
  <h2 id="titulo-total-balanca" class="cc-section-title">Total</h2>
  <dl class="cc-conta">
    ${[for (final MapEntry(key: nome, value: quanto) in linhas.entries) '<div><dt>$nome</dt><dd>$quanto</dd></div>'].join('\n')}
  </dl>''');
    if (servicos.isEmpty) {
      buffer.writeln(
        '<p class="cc-abaixo">Falta um serviço contado em alqueires. Cadastre em '
        '<a href="${linkDaAba('cadastros', parametros: {'ver': 'servicos'})}">Cadastros</a> '
        'e volte aqui.</p>',
      );
    } else if (servicos.length == 1) {
      buffer.writeln(
        '<input type="hidden" name="operacao_id" value="${servicos.single.id}">',
      );
    } else {
      buffer.writeln(
        '''
  <div class="cc-field cc-abaixo">
    <label class="cc-label" for="bal_servico">Serviço</label>
    <select id="bal_servico" class="cc-select" name="operacao_id" required><option value="">Escolha</option>''',
      );
      escreverOpcoes(
        buffer,
        servicos,
        valor: (o) => o.id,
        texto: (o) => o.descricao,
        escolhida: servicoId,
      );
      buffer.writeln('</select></div>');
    }
    buffer.writeln('''
  <button type="submit" class="cc-btn cc-btn--principal">Guardar na colheita</button>
  <a class="cc-btn cc-btn--texto" href="${linkDaColheita('balanca')}">Cancelar</a>
</aside>''');
  }
}
