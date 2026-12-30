/// Tela **Mandar para o sistema** (`/?aba=guardado`) e aviso amarelo na tela
/// Início.
///
/// Só existe no computador do escritório quando conectado ao MySQL.
library;

import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart'
    show contar;

/// Aviso amarelo exibido no topo da tela Início quando ficou algo guardado
/// localmente neste computador.
void escreverAvisoGuardadoInicio(StringBuffer buffer, ResumoGuardado resumo) {
  if (!resumo.temAlgo) {
    return;
  }
  final partes = [
    if (resumo.gastosParaOlhar > 0)
      contar(resumo.gastosParaOlhar, 'gasto', 'gastos'),
    if (resumo.notasNovas > 0)
      contar(resumo.notasNovas, 'nota de compra', 'notas de compra'),
  ];
  final detalhe = StringBuffer();
  if (partes.isNotEmpty) {
    final total = resumo.gastosParaOlhar + resumo.notasNovas;
    detalhe.write(
      '${total == 1 ? 'Ficou' : 'Ficaram'} aqui ${partes.join(' e ')}. ',
    );
  }
  if (resumo.temArquivoFolha) {
    detalhe.write('A folha também tem um arquivo neste computador. ');
  }
  if (resumo.erros.isNotEmpty) {
    detalhe.write(
      'Há ${contar(resumo.erros.length, 'arquivo que não deu para ler', 'arquivos que não deram para ler')}. ',
    );
  }
  if (resumo.notas.avisos.isNotEmpty) {
    detalhe.write(
      'O arquivo de notas tem ${contar(resumo.notas.avisos.length, 'aviso', 'avisos')}. ',
    );
  }
  detalhe.write('<a href="${linkDaAba('guardado')}">Mandar para o sistema</a>');
  escreverAviso(
    buffer,
    tom: Tom.pendente,
    titulo: 'Ficou coisa guardada só neste computador.',
    detalheHtml: detalhe.toString(),
  );
}

/// Corpo da tela `/?aba=guardado`.
void renderizarAbaGuardado(StringBuffer buffer, ResumoGuardado resumo) {
  if (!resumo.temArquivos) {
    escreverVazio(
      buffer,
      titulo: 'Nada guardado neste computador',
      textoHtml:
          'Quando o computador trabalhar sem conexão com o banco, os gastos e '
          'as notas de compra ficam guardados aqui até você mandar.',
      acaoHtml: '<p class="cc-actions-row"><a class="cc-btn cc-btn--secundario" href="/">Voltar ao início</a></p>',
    );
    return;
  }

  buffer.writeln('<div class="cc-stack">');

  if (resumo.temArquivoFolha) {
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo:
          'A folha também tem um arquivo neste computador. Mande pelo site, '
          'na tela Folha.',
    );
  }

  for (final erro in resumo.erros) {
    escreverAviso(
      buffer,
      tom: Tom.erro,
      titulo: 'Não deu para ler ${erro.arquivo}',
      detalheHtml: esc(erro.mensagem),
    );
  }

  if (resumo.notas.avisos.isNotEmpty) {
    final itens = [for (final aviso in resumo.notas.avisos) esc(aviso)]
        .join('<br>');
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo: 'Avisos ao ler notas_fiscais.csv (o arquivo fica aqui para você conferir)',
      detalheHtml: itens,
    );
  }

  _tabelaResumo(buffer, resumo);

  final podeEnviar =
      resumo.totalNovos > 0 ||
      resumo.gastos.duvidas.isNotEmpty ||
      (resumo.gastos.jaNoSistema > 0 &&
          resumo.gastos.conflitos.isEmpty &&
          resumo.gastos.duvidas.isEmpty &&
          resumo.erros.isEmpty) ||
      (resumo.notas.jaNoSistema > 0 &&
          resumo.notas.avisos.isEmpty &&
          resumo.erros.isEmpty);

  if (podeEnviar) {
    buffer.writeln(
      '<form method="post" action="/acao/guardado/mandar" class="cc-stack">',
    );
  }

  _secaoNovos(buffer, resumo);
  _secaoDuvidas(buffer, resumo.gastos.duvidas);

  if (podeEnviar) {
    final rotulo = _rotuloBotao(resumo);
    buffer.writeln('<div class="cc-actions-row">');
    if (resumo.totalNovos > 0 && resumo.gastos.duvidas.isNotEmpty) {
      buffer.writeln(
        '<p class="cc-subtext">Os gastos marcados na lista de dúvida entram junto.</p>',
      );
    }
    buffer.writeln(
      '<button type="submit" class="cc-btn cc-btn--principal">${esc(rotulo)}</button>',
    );
    buffer.writeln('</div></form>');
  }

  _secaoConflitos(buffer, resumo.gastos.conflitos);

  buffer.writeln('</div>');
}

String _rotuloBotao(ResumoGuardado r) {
  if (r.totalNovos == 1) {
    return 'Mandar o 1 novo';
  }
  if (r.totalNovos > 1) {
    return 'Mandar os ${r.totalNovos} novos';
  }
  if (r.gastos.duvidas.isNotEmpty) {
    return 'Mandar os gastos marcados';
  }
  return 'Guardar arquivos em enviados';
}

void _tabelaResumo(StringBuffer buffer, ResumoGuardado resumo) {
  buffer.writeln('''
  <section aria-labelledby="titulo-resumo-guardado">
    <div class="cc-table-header">
      <h2 id="titulo-resumo-guardado">Resumo do que ficou aqui</h2>
      <p>Os arquivos enviados vão para a pasta de enviados. Nada é apagado.</p>
    </div>
    <div class="cc-table-scroll">
      <table class="cc-tabela">
        <thead>
          <tr>
            <th>O que ficou</th>
            <th class="cc-num">Novos</th>
            <th class="cc-num">Já estão no sistema</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>Gastos</td>
            <td class="cc-num">${resumo.gastosNovos}</td>
            <td class="cc-num">${resumo.gastos.jaNoSistema}</td>
          </tr>
          <tr>
            <td>Notas de compra</td>
            <td class="cc-num">${resumo.notasNovas}</td>
            <td class="cc-num">${resumo.notas.jaNoSistema}</td>
          </tr>
        </tbody>
      </table>
    </div>
  </section>''');
}

void _secaoNovos(StringBuffer buffer, ResumoGuardado resumo) {
  if (resumo.totalNovos == 0) {
    return;
  }
  if (resumo.gastos.novos.isNotEmpty) {
    buffer.writeln('''
  <section aria-labelledby="titulo-gastos-novos">
    <div class="cc-table-header">
      <h2 id="titulo-gastos-novos">${contar(resumo.gastosNovos, 'gasto novo', 'gastos novos')}</h2>
    </div>
    <ul class="cc-lista">''');
    for (final item in resumo.gastos.novos) {
      buffer.writeln(
        '<li><span><strong>${esc(item.gasto.conta)}</strong> — '
        '${esc(_descreverGasto(item.gasto))}</span>'
        '<span class="cc-subtext">${esc(_resumoPagamentos(item.pagamentos))}</span></li>',
      );
    }
    buffer.writeln('</ul></section>');
  }
  if (resumo.notas.novas.isNotEmpty) {
    buffer.writeln('''
  <section aria-labelledby="titulo-notas-novas">
    <div class="cc-table-header">
      <h2 id="titulo-notas-novas">${contar(resumo.notasNovas, 'nota de compra nova', 'notas de compra novas')}</h2>
    </div>
    <ul class="cc-lista">''');
    for (final item in resumo.notas.novas) {
      final partes = [
        if (item.data != null) dataBr(item.data!),
        if (item.loja.isNotEmpty) item.loja,
        if (item.numeroNf.isNotEmpty) 'NF ${item.numeroNf}',
        if (item.valorTotal != null) reais(item.valorTotal!),
      ];
      buffer.writeln(
        '<li><span><strong>${esc(item.produto)}</strong></span>'
        '<span class="cc-subtext">${esc(partes.join(', '))}</span></li>',
      );
    }
    buffer.writeln('</ul></section>');
  }
}

void _secaoDuvidas(StringBuffer buffer, List<GastoLocal> duvidas) {
  if (duvidas.isEmpty) {
    return;
  }
  buffer.writeln('''
  <section aria-labelledby="titulo-gastos-duvida">
    <div class="cc-table-header">
      <h2 id="titulo-gastos-duvida">É o mesmo gasto ou são dois?</h2>
      <p>Já existe no sistema um gasto igual ou que só muda no dia ou na observação. Marque só os que forem outro gasto de verdade.</p>
    </div>
    <div class="cc-stack">''');
  for (final d in duvidas) {
    buffer.writeln(
      '<label class="cc-check-card">'
      '<input type="checkbox" name="duvida" value="${esc(d.chave)}">'
      '<span><strong>${esc(d.gasto.conta)}</strong> — '
      '${esc(_descreverGasto(d.gasto))}'
      '${d.pagamentos.isEmpty ? '' : ' (${esc(_resumoPagamentos(d.pagamentos))})'}'
      '</span></label>',
    );
  }
  buffer.writeln('</div></section>');
}

void _secaoConflitos(StringBuffer buffer, List<ConflitoGasto> conflitos) {
  if (conflitos.isEmpty) {
    return;
  }
  buffer.writeln('''
  <section aria-labelledby="titulo-conflitos-guardado">
    <div class="cc-table-header">
      <h2 id="titulo-conflitos-guardado">Confira à mão</h2>
      <p>Estes gastos não vão sozinhos e nada é sobrescrito no sistema.</p>
    </div>
    <div class="cc-stack">''');
  for (final c in conflitos) {
    final motivo = switch (c.motivo) {
      MotivoConflitoGasto.pagamentoDiferente => 'Pagamento diferente',
      MotivoConflitoGasto.pessoaInexistente =>
        'Marca uma pessoa que não está na equipe do sistema',
      MotivoConflitoGasto.tipoDeContaDiferente =>
        'Tipo de gasto diferente do sistema',
    };
    buffer.writeln('<article class="cc-ficha cc-stack">');
    buffer.writeln(
      '<p>${etiqueta(motivo, Tom.pendente)} <strong>${esc(c.local.gasto.conta)}</strong> — ${esc(_descreverGasto(c.local.gasto))}</p>',
    );
    switch (c.motivo) {
      case MotivoConflitoGasto.pagamentoDiferente:
        buffer.writeln('<div class="cc-grid-2">');
        buffer.writeln(
          '<div><p class="cc-subtext"><strong>Neste computador</strong></p>'
          '<p>${esc(_resumoPagamentos(c.local.pagamentos))}</p></div>',
        );
        buffer.writeln(
          '<div><p class="cc-subtext"><strong>No sistema</strong></p>'
          '<p>${esc(_resumoPagamentos(c.pagamentosNoSistema))}</p></div>',
        );
        buffer.writeln('</div>');
      case MotivoConflitoGasto.pessoaInexistente:
        buffer.writeln(
          '<p class="cc-subtext">Abra a tela Gastos e lance este item '
          'escolhendo a pessoa certa da equipe.</p>',
        );
      case MotivoConflitoGasto.tipoDeContaDiferente:
        buffer.writeln(
          '<p class="cc-subtext">Neste computador está como '
          '${esc(c.tipoLocal?.texto ?? '')}, mas no sistema já existe como '
          '${esc(c.tipoSistema?.texto ?? '')}.</p>',
        );
    }
    buffer.writeln('</article>');
  }
  buffer.writeln('</div></section>');
}

String _descreverGasto(ContaDoMes g) => [
  if (g.descricao.isNotEmpty) g.descricao,
  g.mes.porExtenso,
  if (g.data != null) 'dia ${dataBr(g.data!)}',
  reais(g.valor),
].join(', ');

String _resumoPagamentos(List<Pagamento> pags) {
  if (pags.isEmpty) {
    return 'Sem pagamento lançado';
  }
  return [
    for (final p in pags)
      [
        p.forma.texto,
        reais(p.valor),
        if (p.data != null) 'em ${dataBr(p.data!)}',
        if (p.eCheque && p.numeroCheque.trim().isNotEmpty)
          'cheque ${p.numeroCheque.trim()}',
        if (p.quemRecebeu.isNotEmpty) p.quemRecebeu,
        if (p.eCheque && p.dataDesconto != null)
          'descontado em ${dataBr(p.dataDesconto!)}',
      ].join(' '),
  ].join('; ');
}
