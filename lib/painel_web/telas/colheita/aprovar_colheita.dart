import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/nomes_do_campo.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/campos_da_colheita.dart';

/// O que a secretária escolhe para quem veio escrito à mão no celular.
abstract final class QuemVeioDeFora {
  /// A pessoa com o nome que veio. Se não tem cadastro, entra na equipe como
  /// temporário.
  static const comEsseNome = 'nome';

  /// Não colheu, ou já está em outra linha.
  static const tirar = 'tirar';
}

/// O formulário de aprovar a colheita que veio do celular. Quanto cada um
/// colheu já vem no campo, para conferir com o papel e corrigir ali mesmo.
class AprovarColheita {
  final LancamentoCampo lancamento;
  final NomesDoCampo nomes;
  final List<Talhao> talhoes;
  final List<Operacao> servicos;
  final List<MedidaAlqueire> medidas;
  final bool pedirConferencia;

  const AprovarColheita(
    this.lancamento, {
    required this.nomes,
    required this.talhoes,
    required this.servicos,
    required this.medidas,
    required this.pedirConferencia,
  });

  int get _id => lancamento.id ?? 0;

  /// O talhão anotado, quando é um só e está no cadastro.
  int? get _talhaoId {
    final id = lancamento.talhaoIds.singleOrNull;
    return lancamento.talhaoOutro == null && talhoes.any((t) => t.id == id)
        ? id
        : null;
  }

  /// O serviço anotado, quando está no cadastro.
  int? get _servicoId {
    final id = lancamento.operacaoId;
    return servicos.any((o) => o.id == id) ? id : null;
  }

  MedidaDoDia get _medida => switch (_talhaoId) {
    null => const MedidaDoDia(),
    final id => MedidaDoDia.em(medidas, id, lancamento.data),
  };

  /// Quem veio escrito à mão e ainda não tem o nome na equipe.
  List<String> get _naoEstaoNaEquipe => [
    for (final p in lancamento.pessoas)
      if (p.nomeOutro case final nome?
          when !(_comEsseNome(nome)?.ativo ?? false))
        nome,
  ];

  PessoaEquipe? _comEsseNome(String nome) {
    final alvo = normalizar(nome);
    for (final p in nomes.pessoas.values) {
      if (normalizar(p.nome) == alvo) {
        return p;
      }
    }
    return null;
  }

  static String _primeiroNome(String nome) => normalizar(nome).split(' ').first;

  void desenhar(
    StringBuffer buffer, {
    required void Function(StringBuffer buffer) escreverEquipamentos,
  }) {
    final deFora = _naoEstaoNaEquipe;
    if (deFora.isNotEmpty) {
      escreverAviso(
        buffer,
        tom: Tom.pendente,
        titulo:
            '${deFora.length > 3 ? '${deFora.length} pessoas' : nomesJuntos(deFora)} '
            'ainda não ${plural(deFora.length, 'está', 'estão')} na equipe',
        detalheHtml:
            'Pessoa nova entra como temporário quando você aprovar. Se já tem '
            'cadastro com outro nome, escolha o nome certo na lista.',
      );
    }
    buffer.writeln('''
  <form method="post" action="/acao/aprovar-campo" id="aprovar-$_id" class="cc-aplicar" data-colheita data-rascunho>
    <input type="hidden" name="lancamento_id" value="$_id">
    <input type="hidden" name="pessoa_count" value="${lancamento.pessoas.length}">
    <div>''');
    buffer.writeln(medidaDoTalhaoHtml(_medida));
    _quemColheu(buffer);
    _ondeEQuando(buffer, escreverEquipamentos);
    buffer.writeln('</div>');
    _total(buffer);
    buffer.writeln('</form>');
  }

  // ----------------------------------------------------------- quem colheu

  void _quemColheu(StringBuffer buffer) {
    buffer.writeln(
      '<table class="cc-tabela cc-tabela--linhas cc-tabela--curta">'
      '<thead><tr><th>Quem colheu</th><th class="cc-num" data-titulo-medida>'
      '${nomeDaMedida(emQuilos: lancamento.emQuilos)}</th></tr></thead><tbody>',
    );
    for (final (i, p) in lancamento.pessoas.indexed) {
      final campo = 'q_${_id}_$i';
      final id = p.pessoaId;
      final nome = p.nomeOutro ?? nomes.pessoas[id]?.nome ?? 'Pessoa #$id';
      final kg = p.pesoKg;
      final soClt = nomes.pessoas[id]?.soClt ?? false;
      buffer.writeln(
        '<tr><td><label for="$campo"><strong>${esc(nome)}</strong>${soClt ? '<small>Só CLT</small>' : ''}</label>',
      );
      if (id == null) {
        _quemE(buffer, i, nome);
      } else {
        buffer.writeln('<input type="hidden" name="pessoa_id_$i" value="$id">');
      }
      buffer.writeln(
        '</td><td class="cc-num">${campoDoQuanto(campo, nome: 'pessoa_qtd_$i', quanto: kg ?? p.quantidade, emAlqueires: kg == null ? null : _medida.alqueiresDe(kg), soClt: soClt)}</td></tr>',
      );
    }
    buffer.writeln('</tbody></table>');
  }

  /// De quem é o nome que veio escrito à mão. Já vem respondido, menos quando
  /// alguém da equipe tem o mesmo primeiro nome: pode ser a mesma pessoa.
  void _quemE(StringBuffer buffer, int i, String nome) {
    final conhecida = _comEsseNome(nome);
    final outras = [
      for (final p in nomes.pessoas.values)
        if (p.ativo && p.id != conhecida?.id) p,
    ];
    final parecida =
        conhecida == null &&
        outras.any((p) => _primeiroNome(p.nome) == _primeiroNome(nome));
    buffer.writeln('''
<select class="cc-select" name="pessoa_id_$i" aria-label="Quem é ${esc(nome)}" required>
  <option value="">Escolha quem é</option>
  <option value="${QuemVeioDeFora.comEsseNome}"${parecida ? '' : ' selected'}>${switch (conhecida) {
      null => 'Pessoa nova',
      PessoaEquipe(ativo: true) => 'Já está na equipe',
      _ => 'Já trabalhou aqui',
    }}</option>
  <option value="${QuemVeioDeFora.tirar}">Tirar da lista</option>''');
    escreverOpcoes(
      buffer,
      outras,
      valor: (p) => p.id,
      texto: (p) => 'É ${p.nome}',
    );
    buffer.writeln('</select>');
  }

  // --------------------------------------------------------- onde e quando

  void _ondeEQuando(
    StringBuffer buffer,
    void Function(StringBuffer buffer) escreverEquipamentos,
  ) {
    final l = lancamento;
    final escolhido = _talhaoId;
    final servico = _servicoId;
    final falta = escolhido == null || servico == null;
    buffer.writeln(
      '''
<details class="cc-corrigir"${falta ? ' open' : ''}>
  <summary>Corrigir o dia, o talhão ou a medida</summary>
  <div>
    <div class="cc-form-grid">
      <div class="cc-field">
        <label class="cc-label" for="dia_$_id">Dia</label>
        <input id="dia_$_id" class="cc-input" type="date" name="data" value="${dataIso(l.data)}" required>
      </div>
      <div class="cc-field">
        <label class="cc-label" for="talhao_$_id">Talhão</label>
        <select id="talhao_$_id" class="cc-select" name="talhao_ids" data-talhao-colheita required>''',
    );
    if (escolhido == null) {
      buffer.writeln(
        '<option value="">Escolha (veio: ${esc(nomesJuntos(nomes.nomesDosTalhoes(l)))})</option>',
      );
    }
    for (final t in talhoes) {
      buffer.writeln(opcaoDeTalhao(t, medidas, escolhido: t.id == escolhido));
    }
    buffer.writeln(
      '''
        </select>
      </div>
      <div class="cc-field">
        <label class="cc-label" for="servico_$_id">Serviço</label>
        <select id="servico_$_id" class="cc-select" name="operacao_id" required>''',
    );
    if (servico == null) {
      buffer.writeln(
        '<option value="">Escolha (veio: ${esc(nomes.trabalho(l))})</option>',
      );
    }
    escreverOpcoes(
      buffer,
      servicos,
      valor: (o) => o.id,
      texto: (o) => o.descricao,
      escolhida: servico,
    );
    buffer.writeln('</select></div></div>');
    escreverEmQueMedida(buffer, emQuilos: l.emQuilos);
    escreverEquipamentos(buffer);
    buffer.writeln('</div></details>');
  }

  // ----------------------------------------------------------------- total

  void _total(StringBuffer buffer) {
    final medida = _medida;
    final colheram = [
      for (final p in lancamento.pessoas)
        if (p.temProducao) p,
    ];
    double? alqueiresDe(PessoaLancamento p) =>
        p.pesoKg == null ? p.quantidade : medida.alqueiresDe(p.pesoKg!);
    final alqueires = [for (final p in colheram) ?alqueiresDe(p)];
    final valores = [
      for (final p in colheram)
        if (!(nomes.pessoas[p.pessoaId]?.soClt ?? false))
          if (alqueiresDe(p) case final a?) ?medida.valorDe(a),
    ];
    final linhas = [
      if (colheram.isNotEmpty) ('Pessoas', '${colheram.length}'),
      if (lancamento.totalKg case final kg?) ('Quilos', quantidadeBr(kg, 2)),
      if (alqueires.isNotEmpty)
        ('Alqueires', quantidadeBr(somar(alqueires), 2)),
      if (valores.isNotEmpty) ('Valor', reais(somar(valores))),
    ];
    buffer.writeln('''
    <div class="cc-aplicar__conta">
      <h3 class="cc-section-title">Total</h3>
      <p data-conta-vazia${linhas.isEmpty ? '' : ' hidden'}>Ninguém tem quantidade anotada. Escreva quanto cada um colheu para entrar no acerto.</p>
      <dl class="cc-conta" data-conta aria-live="polite"${linhas.isEmpty ? ' hidden' : ''}>${[for (final (rotulo, valor) in linhas) '<div><dt>$rotulo</dt><dd>${esc(valor)}</dd></div>'].join()}</dl>
      ${faltaMedidaHtml('Pode aprovar assim', falta: [if (_talhaoId != null && lancamento.emQuilos && medida.pesoKg == null) 'peso', if (_talhaoId != null && medida.valor == null) 'valor'])}
      ${caixaConferi(mostrar: pedirConferencia, texto: 'Conferi, pode aprovar')}
      <button type="submit" class="cc-btn cc-btn--principal">Aprovar colheita</button>
    </div>''');
  }
}
