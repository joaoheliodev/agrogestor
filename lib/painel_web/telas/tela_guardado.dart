/// Tela **Mandar para o sistema** (`/?aba=guardado`) e o aviso dela no Início.
///
/// Só existe no computador da fazenda, ligado no MySQL.
library;

import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart'
    show descreverPagamento;
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';

/// Aviso do Início quando há algo guardado só neste computador.
void escreverAvisoGuardado(StringBuffer buffer, ResumoGuardado resumo) {
  final gastos = resumo.gastosParaOlhar;
  final notas = resumo.notasNovas;
  final quais = [
    if (gastos > 0) contar(gastos, 'gasto', 'gastos'),
    if (notas > 0) contar(notas, 'nota de compra', 'notas de compra'),
    if (notas == 0 && resumo.notas.avisos.isNotEmpty)
      'notas de compra com problema',
    if (resumo.erros.isNotEmpty) 'arquivo que não abre',
    if (resumo.temArquivoFolha) 'folha de pagamento',
  ];
  escreverAviso(
    buffer,
    tom: Tom.pendente,
    titulo: 'Ficou coisa guardada só neste computador',
    detalheHtml:
        '${esc(primeiraMaiuscula(quais.join(', ')))}. '
        '<a href="${linkDaAba('guardado')}">Conferir e mandar</a>',
  );
}

void renderizarAbaGuardado(StringBuffer buffer, ResumoGuardado resumo) {
  if (!resumo.temArquivos) {
    escreverVazio(
      buffer,
      titulo: 'Nada guardado neste computador',
      textoHtml:
          'Quando o banco de dados cai, os gastos e as notas de compra '
          'anotados pelo terminal ficam aqui até você mandar.',
      acaoHtml: '<a class="cc-btn cc-btn--secundario" href="/">Voltar</a>',
    );
    return;
  }
  buffer.writeln('<div class="cc-ficha cc-ficha--media">');
  for (final erro in resumo.erros) {
    escreverAviso(
      buffer,
      tom: Tom.erro,
      titulo: 'Não deu para ler ${erro.arquivo}',
      detalheHtml: esc(erro.mensagem),
    );
  }
  if (resumo.temArquivoFolha) {
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo: 'Há uma folha de pagamento neste computador',
      detalheHtml:
          'Ela não vai por aqui. Mande pelo site, na tela Folha, e depois tire '
          'o arquivo folha_de_pagamento.csv da pasta dados/folha.',
    );
  }
  _paraMandar(buffer, resumo);
  _aMao(buffer, resumo.gastos.conflitos);
  _lista(buffer, 'Linhas das notas com problema', [
    for (final aviso in resumo.notas.avisos)
      '<li><span>${esc(aviso)}</span></li>',
  ]);
  _guardarArquivos(buffer, resumo);
  buffer.writeln('</div>');
}

void _paraMandar(StringBuffer buffer, ResumoGuardado resumo) {
  final duvidas = resumo.gastos.duvidas;
  if (resumo.totalNovos == 0 && duvidas.isEmpty) {
    return;
  }
  buffer.writeln(
    '<form method="post" action="/acao/guardado/mandar" class="cc-parte">',
  );
  _lista(buffer, 'Gastos novos', [
    for (final g in resumo.gastos.novos)
      _linha(g.gasto.titulo, [
        if (g.gasto.descricao.isNotEmpty) g.gasto.conta,
        '${_quando(g.gasto)}. ${_pago(g)}',
      ], g.gasto.valor),
  ]);
  _lista(buffer, 'Notas de compra novas', [
    for (final n in resumo.notas.novas)
      _linha(n.produto, [
        [
          if (n.data != null) dataBr(n.data!),
          if (n.loja.isNotEmpty) n.loja,
          if (n.numeroNf.isNotEmpty) 'nota ${n.numeroNf}',
        ].join(', '),
      ], n.valorTotal),
  ]);
  if (duvidas.isNotEmpty) {
    buffer.writeln(
      '''
<section class="cc-parte" aria-labelledby="titulo-duvidas">
  <h2 id="titulo-duvidas">É o mesmo gasto ou são dois?</h2>
  <p class="cc-antes">Já há um parecido no sistema. Marque só o que for outro gasto.</p>''',
    );
    for (final GastoAConferir(:chave, :local, :noSistema) in duvidas) {
      buffer.writeln(
        '<label class="cc-check-card"><input type="checkbox" name="duvida" value="${esc(chave)}">'
        '<span>${esc(_porExtenso(local.gasto))}'
        '<small>No sistema: ${esc(_porExtenso(noSistema!.gasto))}</small></span></label>',
      );
    }
    buffer.writeln('</section>');
  }
  buffer.writeln('''
<div class="cc-actions-row cc-abaixo">
  <button type="submit" class="cc-btn cc-btn--principal">${resumo.totalNovos == 0 ? 'Mandar os marcados' : 'Mandar para o sistema'}</button>
</div>
</form>''');
}

void _aMao(StringBuffer buffer, List<GastoAConferir> conflitos) {
  if (conflitos.isEmpty) {
    return;
  }
  buffer.writeln('''
<section class="cc-parte" aria-labelledby="titulo-a-mao">
  <h2 id="titulo-a-mao">Confira à mão</h2>
  <p class="cc-antes">Estes não vão por aqui. Se o certo for o deste computador, arrume na tela Gastos.</p>
  <ul class="cc-lista">''');
  for (final GastoAConferir(:local, :noSistema) in conflitos) {
    buffer.writeln(
      noSistema == null
          ? _linha(local.gasto.titulo, [
              _quando(local.gasto),
              'Fala de pessoas da equipe, mas o arquivo não diz o nome delas',
            ], local.gasto.valor)
          : '<li><span>${tituloDoGasto(noSistema.gasto)}'
                '<small>Neste computador: ${esc(_pago(local))}</small>'
                '<small>No sistema: ${esc(_pago(noSistema))}</small></span>'
                '<span class="cc-num">${esc(reais(local.gasto.valor))}</span></li>',
    );
  }
  buffer.writeln('</ul></section>');
}

/// Quando não há mais o que mandar, a pessoa tira os arquivos do caminho. Sem
/// isso o aviso do Início não sumiria nunca.
void _guardarArquivos(StringBuffer buffer, ResumoGuardado resumo) {
  if (resumo.totalNovos > 0 || !resumo.temParaGuardar) {
    return;
  }
  final prontos = resumo.gastos.jaNoSistema + resumo.notas.jaNoSistema;
  final jaEstao = switch (prontos) {
    0 => '',
    1 => 'O outro item deste computador já está no sistema. ',
    _ => 'Os outros $prontos itens deste computador já estão no sistema. ',
  };
  buffer.writeln('''
<section class="cc-parte" aria-labelledby="titulo-guardar">
  <h2 id="titulo-guardar">Já conferiu tudo?</h2>
  <p class="cc-antes">${jaEstao}Guarde os arquivos, e o aviso some do Início. Eles vão para a pasta de enviados, e nada é apagado.</p>
  <form method="post" action="/acao/guardado/guardar-arquivos">
    <button type="submit" class="cc-btn cc-btn--secundario">Guardar os arquivos</button>
  </form>
</section>''');
}

/// Uma parte com título e uma linha por item. A lista comprida rola.
void _lista(StringBuffer buffer, String titulo, List<String> linhas) {
  if (linhas.isEmpty) {
    return;
  }
  buffer.writeln('''
<section class="cc-parte">
  <h2>${esc(titulo)} (${linhas.length})</h2>
  <div${linhas.length > 12 ? ' class="cc-lista-alta"' : ''}><ul class="cc-lista">
    ${linhas.join('\n    ')}
  </ul></div>
</section>''');
}

String _linha(String titulo, List<String> embaixo, double? valor) =>
    '<li><span>${esc(titulo)}'
    '${[for (final texto in embaixo)
      if (texto.isNotEmpty) '<small>${esc(texto)}</small>'].join()}</span>'
    '<span class="cc-num">${valor == null ? '' : esc(reais(valor))}</span></li>';

String _quando(ContaDoMes g) =>
    g.data == null ? primeiraMaiuscula(g.mes.porExtenso) : dataBr(g.data!);

String _porExtenso(ContaDoMes g) => [
  g.titulo,
  if (g.descricao.isNotEmpty) g.conta,
  _quando(g).toLowerCase(),
  reais(g.valor),
].join(', ');

String _pago(GastoComPagamentos g) => g.pagamentos.isEmpty
    ? 'Sem pagamento lançado'
    : [
        for (final p in g.pagamentos)
          '${descreverPagamento(p)}, ${reais(p.valor)}'
              '${p.quemRecebeu.isEmpty ? '' : ', ${p.quemRecebeu}'}',
      ].join('. ');
