import 'package:caderno_fazenda/balanca/balanca_repository.dart';
import 'package:caderno_fazenda/balanca/balanca_service.dart';
import 'package:caderno_fazenda/balanca/contas_balanca.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/balanca_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/campos_da_balanca.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';

/// Quantas pesagens cabem em cada página.
const pesagensPorPagina = 100;

/// As pesagens que a tela mostra. Campo nulo = todas.
typedef FiltroDePesagens = ({DateTime? dia, int? talhaoId, int? pessoaId});

/// Um arquivo da balança que já foi guardado: o que entrou na colheita, cada
/// pesagem para corrigir e como desfazer.
class ArquivoDaBalanca extends ParteDaColheita {
  final ArquivoAberto aberto;
  final Map<int, Talhao> talhoes;
  final Map<int, PessoaEquipe> pessoas;
  final FiltroDePesagens filtro;
  final int pagina;
  final bool pedirConferencia;

  const ArquivoDaBalanca({
    required this.aberto,
    required this.talhoes,
    required this.pessoas,
    required this.filtro,
    required this.pagina,
    this.pedirConferencia = false,
  });

  @override
  String get aba => 'balanca';

  ImportacaoBalanca get _arquivo => aberto.importacao;

  String _link({
    DateTime? dia,
    int? talhaoId,
    int? pessoaId,
    int? pagina,
    String? ancora = 'sec-pesagens',
  }) => linkDaColheita(
    'balanca',
    mais: {
      'arquivo': '${_arquivo.id}',
      'dia': dia == null ? null : dataIso(dia),
      'talhao_id': talhaoId?.toString(),
      'pessoa_id': pessoaId?.toString(),
      'pagina': pagina?.toString(),
    },
    ancora: ancora,
  );

  String _nomeDoTalhao(int? id) =>
      talhoes[id]?.nome ?? (id == null ? 'Sem talhão' : 'Talhão #$id');

  String _nomeDaPessoa(int id) => pessoas[id]?.nome ?? 'Pessoa #$id';

  @override
  void desenhar(StringBuffer buffer) {
    final desfeita = _arquivo.desfeita;
    final soma = _arquivo.soma;
    buffer.writeln('''
<div class="cc-stack">
<section aria-labelledby="titulo-arquivo-balanca">
  <p class="cc-antes cc-no-print"><a href="${linkDaColheita('balanca')}">Ver todos os arquivos</a></p>
  <div class="cc-table-header">
    <h2 id="titulo-arquivo-balanca">Balança de ${diasDaBalanca(_arquivo)}${desfeita ? ' ${etiqueta('Desfeito', Tom.erro)}' : ''}</h2>
    <p>${quandoFoiGuardado(_arquivo)}.${desfeita ? ' ${quandoFoiDesfeito(_arquivo)}. O que está abaixo não conta mais na colheita.' : ''}</p>
  </div>
  <dl class="cc-resumo">
    <div><dt>Alqueires</dt><dd>${quantidadeBr(soma.alqueires, 2)}<small>${quantidadeBr(soma.quilos, 2)} kg</small></dd></div>
    <div><dt>Quem colheu</dt><dd>${contar(soma.pessoas, 'pessoa', 'pessoas')}<small>em ${contar(soma.pesagens, 'pesagem', 'pesagens')}</small></dd></div>
  </dl>
</section>''');
    if (!desfeita) {
      if (aberto.semValor.isNotEmpty) {
        escreverAviso(
          buffer,
          tom: Tom.pendente,
          titulo: 'Falta o valor do alqueire',
          detalheHtml:
              'Em ${esc(nomesJuntos([for (final id in aberto.semValor) _nomeDoTalhao(id)]..sort()))}. '
              'Preencha em <a href="${linkDoPesoEValor(_arquivo.primeiroDia)}">Peso e valor</a>.',
        );
      }
      _porDia(buffer);
      _pesagens(buffer);
      _desfazer(buffer);
    }
    buffer.writeln('</div>');
  }

  void _porDia(StringBuffer buffer) {
    final grupos = <(DateTime, int?), List<PesagemGuardada>>{};
    for (final p in aberto.pesagens) {
      if (p.naConta) {
        grupos.putIfAbsent((p.pesagem.dia, p.talhaoId), () => []).add(p);
      }
    }
    if (grupos.length < 2) {
      return;
    }
    buffer.writeln(
      '''
<section aria-labelledby="titulo-balanca-dia">
  <div class="cc-table-header"><h2 id="titulo-balanca-dia">Por dia e talhão</h2></div>
  <div class="cc-table-scroll${grupos.length > 12 ? ' cc-lista-alta' : ''}"><table class="cc-tabela"><thead><tr>
    <th>Dia</th><th>Talhão</th><th class="cc-num cc-hide-mobile">Pessoas</th><th class="cc-num cc-hide-mobile">1 alqueire</th><th class="cc-num">Alqueires</th></tr></thead><tbody>''',
    );
    final ordem = grupos.keys.toList()
      ..sort(
        (a, b) => switch (a.$1.compareTo(b.$1)) {
          0 => _nomeDoTalhao(a.$2).compareTo(_nomeDoTalhao(b.$2)),
          final dia => dia,
        },
      );
    for (final chave in ordem) {
      final (dia, talhaoId) = chave;
      final pesagens = grupos[chave]!;
      final soma = somarGuardadas(pesagens);
      final nome = _nomeDoTalhao(talhaoId);
      buffer.writeln(
        '<tr><td>${formatarData(dia)}</td>'
        '<td><a href="${_link(dia: dia, talhaoId: talhaoId)}" aria-label="Ver as pesagens de ${esc(nome)}, ${formatarData(dia)}"><strong>${esc(nome)}</strong></a></td>'
        '<td class="cc-num cc-hide-mobile">${soma.pessoas}</td>'
        '<td class="cc-num cc-hide-mobile">${pesoDoAlqueire([for (final p in pesagens) p.pesoAlqueireKg])}</td>'
        '<td class="cc-num">${quantidadeBr(soma.alqueires, 2)}<small>${quantidadeBr(soma.quilos, 2)}&nbsp;kg</small></td></tr>',
      );
    }
    buffer.writeln('</tbody></table></div></section>');
  }

  // ------------------------------------------------------------- pesagens

  void _pesagens(StringBuffer buffer) {
    final achadas = [
      for (final p in aberto.pesagens)
        if ((filtro.dia == null || p.pesagem.dia == filtro.dia) &&
            (filtro.talhaoId == null || p.talhaoId == filtro.talhaoId) &&
            (filtro.pessoaId == null || p.pessoaId == filtro.pessoaId))
          p,
    ];
    final paginas = (achadas.length / pesagensPorPagina).ceil();
    final atual = pagina > paginas ? paginas : pagina;
    buffer.writeln('''
<section id="sec-pesagens" aria-labelledby="titulo-pesagens">
  <div class="cc-table-header"><h2 id="titulo-pesagens">Pesagens</h2></div>''');
    _filtrar(buffer);
    if (achadas.isEmpty) {
      escreverVazio(
        buffer,
        titulo: 'Nenhuma pesagem assim neste arquivo',
        textoHtml: '<a href="${_link()}">Ver todas</a>',
      );
      buffer.writeln('</section>');
      return;
    }
    buffer.writeln(
      '''
<form method="post" action="/acao/colheita/balanca-corrigir" class="cc-aplicar">
  <input type="hidden" name="arquivo" value="${_arquivo.id}">
  <input type="hidden" name="dia" value="${filtro.dia == null ? '' : dataIso(filtro.dia!)}">
  <div>
  <table class="cc-tabela cc-tabela--fichas cc-tabela--linhas" data-marcar-todos><thead><tr>
    <th>Pessoa</th><th>Talhão</th><th class="cc-num">Quilos</th><th class="cc-num">Alqueires</th></tr></thead><tbody>''',
    );
    achadas
        .skip((atual - 1) * pesagensPorPagina)
        .take(pesagensPorPagina)
        .forEach((p) => _linha(buffer, p));
    buffer.writeln('</tbody></table>');
    escreverPaginas(
      buffer,
      pagina: atual,
      totalPaginas: paginas,
      link: (p) => _link(
        dia: filtro.dia,
        talhaoId: filtro.talhaoId,
        pessoaId: filtro.pessoaId,
        pagina: p,
      ),
      anterior: 'Anteriores',
      proxima: 'Próximas',
    );
    buffer.writeln('</div>');
    _corrigir(buffer, temDeFora: achadas.any((p) => !p.naConta));
    buffer.writeln('</form></section>');
  }

  void _filtrar(StringBuffer buffer) {
    final dias = {for (final p in aberto.pesagens) p.pesagem.dia}.toList()
      ..sort();
    final onde = {for (final p in aberto.pesagens) ?p.talhaoId}.toList()
      ..sort((a, b) => _emOrdem(_nomeDoTalhao(a), _nomeDoTalhao(b)));
    final quem = {for (final p in aberto.pesagens) p.pessoaId}.toList()
      ..sort((a, b) => _emOrdem(_nomeDaPessoa(a), _nomeDaPessoa(b)));
    final filtrado =
        filtro.dia != null ||
        filtro.talhaoId != null ||
        filtro.pessoaId != null;
    if (!filtrado && aberto.pesagens.length <= 12) {
      return;
    }
    buffer.writeln('''
<form method="get" action="/" class="cc-filtros cc-antes cc-no-print">
  <input type="hidden" name="aba" value="colheita">
  <input type="hidden" name="ver" value="balanca">
  <input type="hidden" name="arquivo" value="${_arquivo.id}">''');
    void campo<T>(
      String nome,
      String rotulo,
      String todos,
      List<T> itens,
      String Function(T item) valor,
      String Function(T item) texto,
      T? escolhido,
    ) {
      buffer.writeln(
        '''
  <div class="cc-field">
    <label class="cc-label" for="bal_$nome">$rotulo</label>
    <select id="bal_$nome" class="cc-select" name="$nome"><option value="">$todos</option>''',
      );
      escreverOpcoes(
        buffer,
        itens,
        valor: valor,
        texto: texto,
        escolhida: escolhido == null ? null : valor(escolhido),
      );
      buffer.writeln('</select></div>');
    }

    campo('dia', 'Dia', 'Todos', dias, dataIso, formatarData, filtro.dia);
    campo(
      'talhao_id',
      'Talhão',
      'Todos',
      onde,
      (id) => '$id',
      _nomeDoTalhao,
      filtro.talhaoId,
    );
    campo(
      'pessoa_id',
      'Pessoa',
      'Todas',
      quem,
      (id) => '$id',
      _nomeDaPessoa,
      filtro.pessoaId,
    );
    buffer.writeln('''
  <button type="submit" class="cc-btn cc-btn--secundario">Mostrar</button>
  ${filtrado ? '<a class="cc-btn cc-btn--texto" href="${_link()}">Ver todas</a>' : ''}
</form>''');
  }

  static int _emOrdem(String a, String b) =>
      normalizar(a).compareTo(normalizar(b));

  void _linha(StringBuffer buffer, PesagemGuardada p) {
    final PesagemGuardada(:pesagem, :naConta) = p;
    final nome = _nomeDaPessoa(p.pessoaId);
    final paga = aberto.pagas.contains(p.id);
    final naBalanca = '${pesagem.nomePessoa}, ${dataEHora(pesagem.quando)}';
    final situacao = [
      if (paga) etiqueta('Já recebeu', Tom.certo),
      if (!naConta) etiqueta('Fora da colheita', Tom.pendente),
      if (p.motivo case final motivo?)
        '<small>${esc(comPonto(motivo))} Por ${esc(p.mudadaPor)}.</small>',
    ].join(' ');
    buffer.writeln(
      '<tr><td><label class="cc-check-card"><input type="checkbox" ${paga ? 'disabled' : 'name="pesagem" value="${p.id}:${retratoDaPesagem(p)}"'}>'
      '<span>${esc(nome)}<small>${esc(naBalanca)}</small></span></label></td>'
      '<td>${esc(_nomeDoTalhao(p.talhaoId))} $situacao</td>'
      '<td class="cc-num" data-rotulo="Quilos">${quantidadeBr(pesagem.liquidoKg, 2)}</td>'
      '<td class="cc-num" data-rotulo="Alqueires">${quantidadeBr(p.alqueires, 2)}<small>${quantidadeBr(p.pesoAlqueireKg, 2)}&nbsp;kg&nbsp;cada</small>'
      '${p.pesoAlqueireKg == pesagem.pesoAlqueireKg ? '' : '<small>na&nbsp;balança, ${quantidadeBr(pesagem.pesoAlqueireKg, 2)}&nbsp;kg</small>'}</td></tr>',
    );
  }

  // ------------------------------------------------- corrigir e desfazer

  void _corrigir(StringBuffer buffer, {required bool temDeFora}) {
    buffer.writeln('''
<aside class="cc-aplicar__conta" aria-labelledby="titulo-corrigir-pesagens">
  <h2 id="titulo-corrigir-pesagens" class="cc-section-title">Corrigir</h2>
  <p class="cc-antes">Marque as pesagens erradas e diga o que está certo.</p>
  <div class="cc-field">
    <label class="cc-label" for="cor_pessoa">Pessoa certa</label>
    <select id="cor_pessoa" class="cc-select" name="pessoa_certa"><option value="">Não mudar</option>${OpcoesDePessoa(pessoas.values).html(escolhida: null)}</select>
  </div>
  <div class="cc-field">
    <label class="cc-label" for="cor_talhao">Talhão certo</label>
    <select id="cor_talhao" class="cc-select" name="talhao_certo"><option value="">Não mudar</option>${opcoesDeTalhao(talhoes.values, escolhido: null)}</select>
  </div>
  <div class="cc-field">
    <label class="cc-label" for="cor_peso">Peso certo de 1 alqueire (kg)</label>
    <input id="cor_peso" class="cc-input" type="text" inputmode="decimal" name="peso_certo" autocomplete="off" placeholder="Não mudar">
  </div>
  <div class="cc-field">
    <label class="cc-label" for="cor_conta">Entra na colheita?</label>
    <select id="cor_conta" class="cc-select" name="conta">${opcoesFixas({'': 'Não mudar', 'tirar': 'Tirar da colheita', if (temDeFora) 'voltar': 'Pôr de volta na colheita'}, '')}</select>
  </div>
  <div class="cc-field">
    <label class="cc-label" for="cor_motivo">Motivo</label>
    <input id="cor_motivo" class="cc-input" type="text" name="motivo" maxlength="255" autocomplete="off" required>
  </div>
  <label class="cc-check-card"><input type="checkbox" name="nos_proximos" value="sim"><span>Já vir com essa pessoa e esse talhão nos próximos arquivos</span></label>
  ${caixaConferi(mostrar: pedirConferencia, texto: 'Conferi, está certo')}
  <button type="submit" class="cc-btn cc-btn--principal">Salvar correção</button>
</aside>''');
  }

  void _desfazer(StringBuffer buffer) {
    buffer.writeln(
      '<details class="cc-recusar cc-no-print"><summary>Desfazer este arquivo</summary>',
    );
    buffer.writeln(
      aberto.pagas.isEmpty
          ? '''
<form method="post" action="/acao/colheita/balanca-desfazer">
  <input type="hidden" name="arquivo" value="${_arquivo.id}">
  <input type="hidden" name="visto" value="${aberto.visto}">
  <p class="cc-antes">Tudo o que veio dele sai da colheita, com as correções. Ele continua na lista, como desfeito, e você pode mandar o arquivo de novo.</p>
  <button type="submit" class="cc-btn cc-btn--perigo">Desfazer arquivo</button>
</form>'''
          : '<p>Alguém já recebeu por este arquivo. Para desfazer, primeiro desfaça o acerto em <a href="${linkDaColheita('recibos')}">Recibos</a>.</p>',
    );
    buffer.writeln('</details>');
  }
}
