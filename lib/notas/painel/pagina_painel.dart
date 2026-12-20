/// A página do painel de compras (HTML, Carbon Design System e JavaScript).
///
/// Fica dentro do código para o painel funcionar sem copiar arquivos: o
/// `dart run bin/notas.dart` ou `dart run bin/painel.dart` já serve tudo.
/// Toda conta é feita no servidor (`servidor_compras.dart`); a página só pede
/// os dados em JSON e desenha com o IBM Carbon Design System (tema `cds--g10`)
/// 100% offline.
library;

import 'package:caderno_fazenda/painel_web/cabecalho_carbon.dart';

/// HTML completo da página de Compras e Notas Fiscais no tema Carbon (`cds--g10`).
final String paginaDoPainel =
    '''<!DOCTYPE html>
<html lang="pt-BR" class="cds--g10">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Compras da fazenda</title>
<link rel="icon" type="image/svg+xml" href="/assets/favicon.svg">
<link rel="stylesheet" href="/assets/carbon.min.css">
<link rel="stylesheet" href="/assets/caderno-carbon.css">
<link rel="stylesheet" href="/assets/menu-mais.css">
<script src="/assets/ui-shell.js" defer></script>
<script src="/assets/menu-mais.js" defer></script>
</head>
<body class="cds--g10">
${renderizarCabecalhoCarbon(abaAtiva: 'compras')}
<main id="main-content" class="cc-main" tabindex="-1">
  <header class="cc-page-header">
    <div>
      <p class="cc-page-header__eyebrow">Caderno de Campo · Compras e Notas Fiscais</p>
      <h1 class="cc-page-header__title">Compras da fazenda</h1>
      <p class="cc-page-header__subtitle">
        <span class="cds--tag cds--tag--cool-gray cc-tag-full">
          <span class="cds--tag__label" id="origem">Carregando…</span>
        </span>
      </p>
    </div>
    <div class="cc-period-bar">
      <div class="cc-field" style="margin-bottom:0;min-width:14.5rem">
        <label class="cds--label" for="periodo">Período</label>
        <select id="periodo" class="cc-select cc-select--light">
          <optgroup label="Períodos rápidos">
            <option value="tudo">Tudo</option>
            <option value="mes">Este mês</option>
            <option value="mesPassado">Mês passado</option>
            <option value="ano">Este ano</option>
            <option value="anoPassado">Ano passado</option>
            <option value="doze">Últimos 12 meses</option>
          </optgroup>
          <optgroup id="grupoMesesAno" label="Meses deste ano">
            <option value="mes-1">Janeiro</option>
            <option value="mes-2">Fevereiro</option>
            <option value="mes-3">Março</option>
            <option value="mes-4">Abril</option>
            <option value="mes-5">Maio</option>
            <option value="mes-6">Junho</option>
            <option value="mes-7">Julho</option>
            <option value="mes-8">Agosto</option>
            <option value="mes-9">Setembro</option>
            <option value="mes-10">Outubro</option>
            <option value="mes-11">Novembro</option>
            <option value="mes-12">Dezembro</option>
          </optgroup>
          <optgroup id="grupoOutrosMeses" label="Meses anteriores com compras" hidden></optgroup>
          <optgroup label="Personalizado">
            <option value="outroMes">Escolher mês e ano…</option>
            <option value="datas">Escolher datas…</option>
          </optgroup>
        </select>
      </div>
      <div class="cc-period-dates" id="seletorMesAno">
        <select id="mesEscolhido" class="cc-select cc-select--light" style="width:auto" aria-label="Mês">
          <option value="1">Janeiro</option>
          <option value="2">Fevereiro</option>
          <option value="3">Março</option>
          <option value="4">Abril</option>
          <option value="5">Maio</option>
          <option value="6">Junho</option>
          <option value="7">Julho</option>
          <option value="8">Agosto</option>
          <option value="9">Setembro</option>
          <option value="10">Outubro</option>
          <option value="11">Novembro</option>
          <option value="12">Dezembro</option>
        </select>
        <select id="anoEscolhido" class="cc-select cc-select--light" style="width:auto" aria-label="Ano"></select>
      </div>
      <div class="cc-period-dates" id="datas">
        <input type="date" id="inicio" class="cc-input cc-input--light" style="width:auto" aria-label="Primeiro dia">
        <span class="cc-subtext">até</span>
        <input type="date" id="fim" class="cc-input cc-input--light" style="width:auto" aria-label="Último dia">
      </div>
      <button type="button" class="cds--btn cds--btn--tertiary cc-btn-sm cc-no-print" data-imprimir-pagina>Imprimir / Salvar PDF</button>
    </div>
  </header>

  <nav class="cc-tabs-bar" aria-label="Abas de compras">
    <ul class="cc-tabs-nav">
      <li><a class="cc-tabs-link" href="#resumo">Resumo</a></li>
      <li><a class="cc-tabs-link" href="#meses">Mês a mês</a></li>
      <li><a class="cc-tabs-link" href="#tipo">Por tipo</a></li>
      <li><a class="cc-tabs-link" href="#loja">Por loja</a></li>
      <li><a class="cc-tabs-link" href="#produtos">Produtos</a></li>
      <li><a class="cc-tabs-link" href="#preco">Preço de um produto</a></li>
      <li><a class="cc-tabs-link" href="#notas">Notas fiscais</a></li>
      <li><a class="cc-tabs-link" href="#nf-tipo">NF por tipo</a></li>
      <li><a class="cc-tabs-link" href="#procurar">Procurar</a></li>
      <li><a class="cc-tabs-link" href="#importar">Importar</a></li>
      <li><a class="cc-tabs-link" href="#conferir">Conferir erros</a></li>
    </ul>
  </nav>

  <section id="conteudo" tabindex="-1" aria-live="polite"></section>
</main>
'''
    r'''
<script>
const $ = s => document.querySelector(s);
const brl = new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' });
const qtd = new Intl.NumberFormat('pt-BR', { maximumFractionDigits: 3 });
const pct = v => v.toLocaleString('pt-BR', { maximumFractionDigits: 1, minimumFractionDigits: 1 }) + '%';
const mudanca = v => {
  if (v == null) return '';
  if (Math.abs(v) < 0.05) return '<span class="cc-subtext">igual</span>';
  return `<span class="${v > 0 ? 'cc-delta-up' : 'cc-delta-down'}">${v > 0 ? '+' : '−'}${pct(Math.abs(v))}</span>`;
};
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const dinheiro = v => v == null ? '—' : brl.format(v);
const iso = d => d.toISOString().slice(0, 10);

const iconesNotif = {
  error: '<svg class="cds--inline-notification__icon" width="20" height="20" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true"><path d="M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm3.5 11.4l-1.1 1.1L10 11.1l-2.4 2.4-1.1-1.1L8.9 10 6.5 7.6l1.1-1.1L10 8.9l2.4-2.4 1.1 1.1L11.1 10l2.4 2.4z"/></svg>',
  warning: '<svg class="cds--inline-notification__icon" width="20" height="20" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true"><path d="M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm-.8 4h1.6v6.5H9.2V5zm.8 10.5c-.6 0-1.1-.5-1.1-1.1s.5-1.1 1.1-1.1 1.1.5 1.1 1.1-.5 1.1-1.1 1.1z"/></svg>',
  success: '<svg class="cds--inline-notification__icon" width="20" height="20" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true"><path d="M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm-1.4 13L4.4 9.8l1.1-1.1 3.1 3.1 6-6 1.1 1.1-7.1 7.1z"/></svg>',
};

function notif(tipo, titulo, texto) {
  return `<div class="cds--inline-notification cds--inline-notification--low-contrast cds--inline-notification--${tipo} cc-notification-full" role="alert">
    <div class="cds--inline-notification__details">
      ${iconesNotif[tipo] || ''}
      <div class="cds--inline-notification__text-wrapper">
        <div class="cds--inline-notification__title">${titulo}</div>
        ${texto ? `<div class="cds--inline-notification__subtitle">${texto}</div>` : ''}
      </div>
    </div>
  </div>`;
}

function vazioCard(titulo, desc, acao = '') {
  return `<div class="cc-empty-state">
    <h3 class="cc-empty-state__title">${titulo}</h3>
    <p class="cc-empty-state__desc">${desc}</p>
    ${acao}
  </div>`;
}

function kpiTile(rotulo, valor, ajuda = '', cor = 'purple') {
  return `<div class="cc-tile cc-kpi-tile cc-kpi-tile--${cor}">
    <div class="cc-kpi-label">${rotulo}</div>
    <div class="cc-kpi-value cc-num">${valor}</div>
    ${ajuda ? `<div class="cc-kpi-helper">${ajuda}</div>` : ''}
  </div>`;
}

const nomesMeses = [
  'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
  'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
];
let anoReferenciaMeses = new Date().getFullYear();

function intervaloMes(ano, mes1a12) {
  const d = new Date(Date.UTC(ano, mes1a12 - 1, 1));
  const y = d.getUTCFullYear();
  const m = d.getUTCMonth();
  return {
    inicio: iso(new Date(Date.UTC(y, m, 1))),
    fim: iso(new Date(Date.UTC(y, m + 1, 0))),
    nome: `${nomesMeses[m]} de ${y}`,
  };
}

function periodo() {
  const hoje = new Date(), a = hoje.getFullYear(), m = hoje.getMonth();
  const loc = (y, mo, d) => iso(new Date(Date.UTC(y, mo, d)));
  const val = $('#periodo').value;
  if (val.startsWith('mes-')) {
    return intervaloMes(anoReferenciaMeses, Number(val.slice(4)));
  }
  if (val.startsWith('ym:')) {
    const [y, mo] = val.slice(3).split('-').map(Number);
    return intervaloMes(y, mo);
  }
  switch (val) {
    case 'ano': return { inicio: loc(a, 0, 1), fim: loc(a, 11, 31), nome: 'Ano de ' + a };
    case 'anoPassado': return { inicio: loc(a - 1, 0, 1), fim: loc(a - 1, 11, 31), nome: 'Ano de ' + (a - 1) };
    case 'doze': return { inicio: loc(a, m - 11, 1), fim: loc(a, m + 1, 0), nome: 'Últimos 12 meses' };
    case 'mes': return intervaloMes(a, m + 1);
    case 'mesPassado': return intervaloMes(a, m);
    case 'outroMes': return intervaloMes(Number($('#anoEscolhido').value) || a, Number($('#mesEscolhido').value) || (m + 1));
    case 'datas': return { inicio: $('#inicio').value, fim: $('#fim').value };
    default: return {};
  }
}

async function api(caminho, extra = {}, corpo) {
  const p = new URLSearchParams({ ...periodo(), ...extra });
  for (const [k, v] of [...p]) if (!v) p.delete(k);
  const r = await fetch(caminho.replace(/^\//, '') + '?' + p, corpo === undefined ? {} : { method: 'POST', body: corpo });
  const j = await r.json();
  if (!r.ok) throw new Error(j.erro || 'Erro ' + r.status);
  return j;
}

const tela = html => { $('#conteudo').innerHTML = html; };
const erro = e => tela(notif(
  'error',
  'Não foi possível carregar as compras',
  `${esc(e.message)}. Confira se o programa ainda está aberto no terminal.`,
));

function tabela(cols, linhas, opts = {}) {
  const { titulo = '', subtitulo = '', vazio = 'Nenhuma compra neste período.' } =
    typeof opts === 'string' ? { vazio: opts } : opts;
  if (!linhas.length) {
    return vazioCard('Nada para mostrar', vazio);
  }
  const cabecalho = titulo || subtitulo
    ? `<div class="cc-table-header">${titulo ? `<h3>${titulo}</h3>` : ''}${subtitulo ? `<p>${subtitulo}</p>` : ''}</div>`
    : '';
  const th = cols.map(c => `<th class="${c.v ? 'cc-num' : ''} ${c.cls || ''}">${esc(c.t)}</th>`).join('');
  const tr = linhas.map(l =>
    `<tr ${l.attr || ''}>${cols.map((c, i) => `<td class="${c.v ? 'cc-num' : ''} ${c.cls || ''}">${l.c[i]}</td>`).join('')}</tr>${l.depois || ''}`,
  ).join('');
  return `<div class="cds--data-table-container cc-table-card">
    ${cabecalho}
    <div class="cc-table-scroll">
      <table class="cds--data-table cds--data-table--lg cds--data-table--zebra">
        <thead><tr>${th}</tr></thead>
        <tbody>${tr}</tbody>
      </table>
    </div>
  </div>`;
}

const barra = (v, max, cor = 'var(--cds-chart-1)') =>
  `<div class="cc-table-bar-track" aria-hidden="true"><div class="cc-table-bar-fill" style="width:${max > 0 ? Math.max(1, v / max * 100) : 0}%;background-color:${cor}"></div></div>`;

function tabelaGrupos(grupos, tituloColuna, extras = [], opts = {}) {
  const max = grupos.length ? grupos[0].total : 0;
  const cor = opts.cor || 'var(--cds-chart-1)';
  return tabela(
    [
      { t: tituloColuna },
      { t: 'Gasto', v: 1 },
      { t: '% do total', v: 1 },
      ...extras.map(e => e.col),
      { t: 'Proporção', cls: 'cc-table-bar-cell' },
    ],
    grupos.map(g => ({
      c: [
        esc(g.nome),
        dinheiro(g.total),
        pct(g.percentual),
        ...extras.map(e => e.val(g)),
        barra(g.total, max, cor),
      ],
    })),
    opts,
  );
}

const linhaCompra = i => [
  esc(i.data ?? '—'),
  `<strong>${esc(i.produto)}</strong><div class="cc-subtext">${esc([i.especie, i.descricao].filter(Boolean).join(' › '))}</div>`,
  i.quantidade == null ? '—' : `${qtd.format(i.quantidade)} ${esc(i.unidadeCurta)}`,
  `${esc(i.loja)}<div class="cc-subtext">${i.numeroNf ? 'NF ' + esc(i.numeroNf) : esc(i.origem)}</div>`,
  dinheiro(i.valorTotal),
];
const colsCompra = [
  { t: 'Data' },
  { t: 'Produto' },
  { t: 'Quantidade', v: 1 },
  { t: 'Loja' },
  { t: 'Total', v: 1 },
];

// ---------------- Abas ----------------
const abas = {
  async resumo() {
    const [r, meses] = await Promise.all([api('/api/resumo'), api('/api/meses')]);
    if (!r.linhas) {
      tela(r.totalDeCompras
        ? vazioCard('Nenhuma compra neste período', 'Não há compras registradas no intervalo selecionado. Escolha outro período no filtro acima.')
        : vazioCard(
            'Ainda não há compras guardadas',
            'Comece pela aba Importar para trazer a planilha do Google ou o XML de uma nota fiscal.',
            '<div class="cc-actions-row"><a class="cds--btn cds--btn--primary cc-btn" href="#importar">Ir para Importar</a></div>',
          ));
      return;
    }

    const max = Math.max(0, ...meses.map(m => m.total));
    const graficoMensal = meses.length > 1
      ? `<div class="cc-chart-box">
          <h2 class="cc-section-title">Gasto mês a mês</h2>
          <p class="cc-section-subtitle">Evolução mensal no período (${esc(meses[0].rotulo)} a ${esc(meses.at(-1).rotulo)}).</p>
          <div class="cc-chart-legend">
            <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-2)"></span>Gasto do mês (R$)</span>
            <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-1)"></span>Mês de maior gasto</span>
          </div>
          <div class="cc-column-chart" role="img" aria-label="Gasto por mês, de ${esc(meses[0].rotulo)} a ${esc(meses.at(-1).rotulo)}">
            ${meses.map(m => `<div class="cc-column-bar-wrap" title="${esc(m.rotulo)}: ${dinheiro(m.total)}"><div class="cc-column-bar${max > 0 && m.total === max ? ' cc-column-bar--pico' : ''}" style="height:${max > 0 ? Math.max(2, m.total / max * 100) : 0}%"></div></div>`).join('')}
          </div>
          <div class="cc-axis-labels">
            <span>${esc(meses[0].rotulo)}</span>
            <a href="#meses">Ver mês a mês</a>
            <span>${esc(meses.at(-1).rotulo)}</span>
          </div>
        </div>`
      : '';

    const atalhos = `<div class="cc-actions-row cc-no-print" style="margin-top:0">
      <a class="cds--btn cds--btn--primary cc-btn" href="#importar">+ Importar nota (XML ou planilha)</a>
      <a class="cds--btn cds--btn--secondary cc-btn" href="#procurar">Procurar compra</a>
      <a class="cds--btn cds--btn--tertiary cc-btn" href="#preco">Comparar preço de produto</a>
    </div>`;

    const avisoConferencia = r.problemas
      ? notif(
          'warning',
          `${r.problemas} pontos para conferir nas compras`,
          'Existem linhas repetidas ou datas trocadas na base. <a href="#conferir">Ver o que é</a>.',
        )
      : '';

    const kpis = `<div class="cc-kpi-grid">
      ${kpiTile('Gasto Total', dinheiro(r.total), `${esc(r.periodo)} · ${esc(r.primeiraData)} a ${esc(r.ultimaData)}`, 'purple')}
      ${kpiTile('Média por Mês', dinheiro(r.mediaPorMes), 'Média mensal do período selecionado', 'cyan')}
      ${kpiTile('Notas Fiscais', r.notas, 'Documentos fiscais contabilizados', 'teal')}
      ${kpiTile('Produtos Comprados', r.linhas, 'Itens lançados no período', 'yellow')}
      ${kpiTile('Maior Compra', r.maiorCompra ? dinheiro(r.maiorCompra.valorTotal) : '—', r.maiorCompra ? `${esc(r.maiorCompra.produto)} · ${esc(r.maiorCompra.loja)}` : 'Sem registro', 'green')}
    </div>`;

    tela(`<div class="cc-stack">
      ${avisoConferencia}
      ${atalhos}
      ${kpis}
      ${graficoMensal}
      <div class="cc-grid-2">
        ${tabelaGrupos(r.especies, 'Espécie', [], { titulo: 'Onde mais se gastou', cor: 'var(--cds-chart-1)' })}
        ${tabelaGrupos(r.lojas, 'Loja', [], { titulo: 'Lojas com mais gasto', cor: 'var(--cds-chart-3)' })}
      </div>
      ${tabela(colsCompra, r.ultimas.map(i => ({ c: linhaCompra(i) })), { titulo: 'Últimas compras' })}
    </div>`);
  },

  async meses() {
    const meses = await api('/api/meses');
    const max = Math.max(0, ...meses.map(m => m.total));
    const total = meses.reduce((s, m) => s + m.total, 0);
    const totalCompras = meses.reduce((s, m) => s + m.compras, 0);
    const media = meses.length ? total / meses.length : 0;
    const pico = meses.reduce((best, m) => (!best || m.total > best.total ? m : best), null);

    tela(`<div class="cc-stack">
      <div>
        <h2 class="cc-section-title">Gasto mês a mês</h2>
        <p class="cc-section-subtitle">Soma do valor total das compras de cada mês. Meses sem compra aparecem zerados.</p>
      </div>
      ${meses.length ? `<div class="cc-kpi-grid">
        ${kpiTile('Total no Período', dinheiro(total), `Em ${meses.length} ${meses.length === 1 ? 'mês' : 'meses'}`, 'purple')}
        ${kpiTile('Média Mensal', dinheiro(media), 'Valor médio por mês listado', 'cyan')}
        ${kpiTile('Maior Mês', pico ? dinheiro(pico.total) : '—', pico ? esc(pico.rotulo) : '', 'teal')}
        ${kpiTile('Compras Lançadas', totalCompras, 'Itens somados no período', 'green')}
      </div>` : ''}
      ${tabela(
        [
          { t: 'Mês' },
          { t: 'Gasto', v: 1 },
          { t: 'Compras', v: 1 },
          { t: 'Proporção', cls: 'cc-table-bar-cell' },
        ],
        meses.map(m => ({
          c: [esc(m.rotulo), dinheiro(m.total), m.compras, barra(m.total, max, 'var(--cds-chart-2)')],
        })),
      )}
    </div>`);
  },

  async tipo() {
    const [esp, tipos] = await Promise.all([api('/api/grupos', { por: 'especie' }), api('/api/grupos', { por: 'tipo' })]);
    tela(`<div class="cc-stack">
      <div>
        <h2 class="cc-section-title">Gasto por tipo</h2>
        <p class="cc-section-subtitle">Espécie é o grupo grande (Insumos, Carros, tratores…). Descrição é o tipo dentro dele (Herbicida, Gasolina…).</p>
      </div>
      ${tabelaGrupos(
        esp,
        'Espécie',
        [{ col: { t: 'Compras', v: 1, cls: 'cc-hide-mobile' }, val: g => g.compras }],
        { titulo: 'Por espécie', cor: 'var(--cds-chart-1)' },
      )}
      ${tabelaGrupos(
        tipos,
        'Espécie › descrição',
        [{ col: { t: 'Compras', v: 1, cls: 'cc-hide-mobile' }, val: g => g.compras }],
        { titulo: 'Por espécie e descrição', cor: 'var(--cds-chart-2)' },
      )}
    </div>`);
  },

  async loja() {
    const g = await api('/api/grupos', { por: 'loja' });
    tela(`<div class="cc-stack">
      <div>
        <h2 class="cc-section-title">Gasto por loja</h2>
        <p class="cc-section-subtitle">Quanto foi comprado em cada loja no período e em quantas notas.</p>
      </div>
      ${tabelaGrupos(
        g,
        'Loja',
        [{ col: { t: 'Notas', v: 1, cls: 'cc-hide-mobile' }, val: x => x.notas }],
        { cor: 'var(--cds-chart-3)' },
      )}
    </div>`);
  },

  async produtos() {
    const g = await api('/api/grupos', { por: 'produto' });
    tela(`<div class="cc-stack">
      <div>
        <h2 class="cc-section-title">Produtos em que mais se gastou</h2>
        <p class="cc-section-subtitle">Clique em um produto para ver o histórico de preço unitário.</p>
      </div>
      ${tabela(
        [
          { t: 'Produto' },
          { t: 'Gasto', v: 1 },
          { t: 'Vezes', v: 1 },
          { t: 'Quantidade', v: 1, cls: 'cc-hide-mobile' },
        ],
        g.map(x => ({
          attr: `class="cc-row-clickable" data-produto="${esc(x.nome)}" tabindex="0"`,
          c: [
            `<strong>${esc(x.nome)}</strong>`,
            dinheiro(x.total),
            x.compras,
            x.quantidade == null ? '—' : qtd.format(x.quantidade) + ' ' + esc(x.unidade),
          ],
        })),
      )}
    </div>`);
    document.querySelectorAll('tr[data-produto]').forEach(tr => {
      const ir = () => {
        tr.classList.add('cc-row-open');
        location.hash = 'preco=' + encodeURIComponent(tr.dataset.produto);
      };
      tr.onclick = ir;
      tr.onkeydown = e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); ir(); } };
    });
  },

  async preco(arg) {
    tela(`<div class="cc-stack">
      <div>
        <h2 class="cc-section-title">Histórico de preço de um produto</h2>
        <p class="cc-section-subtitle">Digite parte do nome. O preço é o total dividido pela quantidade (por litro, por kg ou por unidade), para comparar embalagens de tamanhos diferentes.</p>
      </div>
      <div class="cc-tile">
        <form id="f" class="cc-actions-row" style="margin-top:0">
          <input type="search" id="q" class="cc-input cc-input--light" style="flex:1 1 16rem" placeholder="Ex.: roçadeira, gasolina, verango" aria-label="Nome do produto" value="${esc(arg || '')}">
          <button type="submit" class="cds--btn cds--btn--primary cc-btn">Procurar</button>
        </form>
      </div>
      <ul class="cc-chip-list" id="achados"></ul>
      <div id="hist"></div>
    </div>`);

    const mostrar = async nome => {
      document.querySelectorAll('#achados button').forEach(b => b.setAttribute('aria-pressed', b.dataset.n === nome ? 'true' : 'false'));
      const h = await api('/api/preco', { produto: nome });
      if (!h) {
        $('#hist').innerHTML = vazioCard('Sem histórico comparável', 'Essas compras não têm quantidade e valor juntos.');
        return;
      }
      const v = h.variacaoTotal;
      const maxPreco = Math.max(0, ...h.pontos.map(p => p.preco));
      const graficoPreco = h.pontos.length > 1
        ? `<div class="cc-chart-box">
            <h3 class="cc-section-title">${esc(h.produto)} · evolução por ${esc(h.unidade)}</h3>
            <div class="cc-chart-legend">
              <span class="cc-legend-item"><span class="cc-legend-swatch" style="background:var(--cds-chart-2)"></span>Preço por ${esc(h.unidade)}</span>
            </div>
            <div class="cc-column-chart" role="img" aria-label="Evolução do preço de ${esc(h.produto)}">
              ${h.pontos.map(p => `<div class="cc-column-bar-wrap" title="${esc(p.data)} · ${esc(p.loja)}: ${dinheiro(p.preco)}"><div class="cc-column-bar" style="height:${maxPreco > 0 ? Math.max(3, p.preco / maxPreco * 100) : 0}%;background-color:var(--cds-chart-2)"></div></div>`).join('')}
            </div>
            <div class="cc-axis-labels">
              <span>${esc(h.pontos[0].data)}</span>
              <span>${h.pontos.length} compras</span>
              <span>${esc(h.pontos.at(-1).data)}</span>
            </div>
          </div>`
        : '';

      $('#hist').innerHTML = `<div class="cc-stack">
        <div class="cc-kpi-grid">
          ${kpiTile('Menor', dinheiro(h.menor), `Por ${esc(h.unidade)}`, 'green')}
          ${kpiTile('Médio', dinheiro(h.medio), `Em ${h.pontos.length} compras`, 'cyan')}
          ${kpiTile('Maior', dinheiro(h.maior), `Por ${esc(h.unidade)}`, 'yellow')}
          ${kpiTile('Variação total', v == null ? '—' : mudanca(v), 'Da 1ª à última compra', 'purple')}
        </div>
        ${graficoPreco}
        ${tabela(
          [
            { t: 'Data' },
            { t: 'Loja' },
            { t: 'Quantidade', v: 1 },
            { t: 'Preço por ' + h.unidade, v: 1 },
            { t: 'Mudança', v: 1 },
          ],
          h.pontos.map(p => ({
            c: [
              esc(p.data),
              esc(p.loja),
              qtd.format(p.quantidade) + ' ' + esc(p.unidadeCurta),
              dinheiro(p.preco),
              mudanca(p.variacao),
            ],
          })),
          { titulo: `${esc(h.produto)}: preço por ${esc(h.unidade)}` },
        )}
      </div>`;
    };

    const buscar = async () => {
      const q = $('#q').value.trim();
      if (!q) return;
      const lista = await api('/api/produtos', { busca: q });
      $('#achados').innerHTML = lista.length
        ? lista.map(p => `<li><button type="button" class="cc-chip-btn" data-n="${esc(p.nome)}" aria-pressed="false">${esc(p.nome)} (${p.vezes})</button></li>`).join('')
        : `<li>${vazioCard('Produto não encontrado', `Nenhum produto com “${esc(q)}” no nome neste período.`)}</li>`;
      document.querySelectorAll('#achados button').forEach(b => { b.onclick = () => mostrar(b.dataset.n); });
      const exato = lista.find(p => p.nome.toLowerCase() === q.toLowerCase());
      if (exato || lista.length === 1) mostrar((exato || lista[0]).nome);
      else $('#hist').innerHTML = '';
    };
    $('#f').onsubmit = e => { e.preventDefault(); buscar(); };
    if (arg) buscar();
    $('#q').focus();
  },

  async notas() {
    const notas = await api('/api/notas');
    tela(`<div class="cc-stack">
      <div>
        <h2 class="cc-section-title">Notas fiscais</h2>
        <p class="cc-section-subtitle">Uma linha por nota. Clique para abrir ou recolher os produtos comprados.</p>
      </div>
      ${tabela(
        [
          { t: 'Data' },
          { t: 'Loja' },
          { t: 'Número' },
          { t: 'Produtos', v: 1 },
          { t: 'Total', v: 1 },
        ],
        notas.map((n, k) => ({
          attr: `class="cc-row-clickable" data-k="${k}" tabindex="0" aria-expanded="false"`,
          c: [esc(n.data ?? '—'), esc(n.loja), esc(n.numero), n.itens.length, dinheiro(n.total)],
        })),
      )}
    </div>`);

    document.querySelectorAll('tr[data-k]').forEach(tr => {
      const abrir = () => {
        const prox = tr.nextElementSibling;
        if (prox && prox.classList.contains('cc-row-detail')) {
          prox.remove();
          tr.classList.remove('cc-row-open');
          tr.setAttribute('aria-expanded', 'false');
          return;
        }
        const n = notas[tr.dataset.k];
        tr.classList.add('cc-row-open');
        tr.setAttribute('aria-expanded', 'true');
        tr.insertAdjacentHTML(
          'afterend',
          `<tr class="cc-row-detail"><td colspan="5"><div class="cc-stack" style="gap:0.5rem">${n.itens.map(i =>
            `<div><strong>${esc(i.produto)}</strong> · ${i.quantidade == null ? '' : qtd.format(i.quantidade) + ' ' + esc(i.unidadeCurta) + ' · '}<span class="cc-num"><strong>${dinheiro(i.valorTotal)}</strong></span>${i.link.startsWith('http') ? ` · <a href="${esc(i.link)}" target="_blank" rel="noopener">abrir a nota</a>` : ''}</div>`,
          ).join('')}</div></td></tr>`,
        );
      };
      tr.onclick = abrir;
      tr.onkeydown = e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); abrir(); } };
    });
  },

  async 'nf-tipo'(arg) {
    const notas = await api('/api/notas');
    if (!notas.length) {
      tela(`<div class="cc-stack">
        <div>
          <h2 class="cc-section-title">Notas fiscais por tipo</h2>
          <p class="cc-section-subtitle">Veja as notas fiscais separadas pela espécie ou categoria dos produtos.</p>
        </div>
        ${vazioCard(
          'Nenhuma nota fiscal neste período',
          'Não há notas fiscais com número registrado no intervalo selecionado. Escolha outro período acima ou importe um XML/CSV.',
        )}
      </div>`);
      return;
    }

    const cores = [
      'var(--cds-chart-1)',
      'var(--cds-chart-2)',
      'var(--cds-chart-3)',
      'var(--cds-chart-4)',
      'var(--cds-chart-6)',
      'var(--cds-chart-7)',
      'var(--cds-chart-8)',
      'var(--cds-chart-5)',
    ];
    const norm = s => String(s ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').trim().toLowerCase();
    const rotuloBonito = s => {
      const limpo = String(s ?? '').trim();
      return limpo ? limpo.charAt(0).toUpperCase() + limpo.slice(1) : '(Sem tipo informado)';
    };

    let modo = 'especie';
    let filtroChave = '';
    const argLimpo = norm(arg || '');

    const agruparNotas = () => {
      const mapa = new Map();
      for (const n of notas) {
        const porTipoNaNota = new Map();
        for (const item of n.itens) {
          const esp = String(item.especie ?? '').trim();
          const desc = String(item.descricao ?? '').trim();
          const nomeBruto = modo === 'detalhado'
            ? (esp && desc ? `${rotuloBonito(esp)} › ${rotuloBonito(desc)}` : rotuloBonito(esp || desc))
            : rotuloBonito(esp);
          const chave = norm(nomeBruto) || '__sem_tipo__';
          if (!porTipoNaNota.has(chave)) {
            porTipoNaNota.set(chave, { nome: nomeBruto, itens: [], subtotal: 0 });
          }
          const entrada = porTipoNaNota.get(chave);
          entrada.itens.push(item);
          entrada.subtotal += item.valorTotal || 0;
        }
        const mista = porTipoNaNota.size > 1;
        for (const [chave, info] of porTipoNaNota.entries()) {
          if (!mapa.has(chave)) {
            mapa.set(chave, { chave, nome: info.nome, total: 0, qtdItens: 0, notas: [] });
          }
          const g = mapa.get(chave);
          g.total += info.subtotal;
          g.qtdItens += info.itens.length;
          g.notas.push({
            nota: n,
            subtotal: info.subtotal,
            itens: info.itens,
            mista,
          });
        }
      }
      const totalNotas = notas.reduce((s, n) => s + (n.total || 0), 0);
      const lista = [...mapa.values()].map(g => ({
        ...g,
        percentual: totalNotas > 0 ? (g.total / totalNotas) * 100 : 0,
      }));
      lista.sort((a, b) => b.total - a.total);
      return { lista, totalNotas };
    };

    const renderizar = () => {
      const { lista, totalNotas } = agruparNotas();
      if (argLimpo && !filtroChave) {
        const encontrado = lista.find(g => g.chave === argLimpo);
        if (encontrado) filtroChave = encontrado.chave;
      }
      if (filtroChave && !lista.some(g => g.chave === filtroChave)) {
        filtroChave = '';
      }
      const visiveis = filtroChave ? lista.filter(g => g.chave === filtroChave) : lista;
      const lider = lista[0];
      const maxGrupo = lider ? lider.total : 0;

      const kpis = `<div class="cc-kpi-grid">
        ${kpiTile('Tipos com NF', lista.length, modo === 'detalhado' ? 'Espécies e descrições distintas' : 'Espécies distintas no período', 'purple')}
        ${kpiTile('Notas Fiscais', notas.length, 'Documentos únicos contabilizados', 'teal')}
        ${kpiTile('Total das Notas', dinheiro(totalNotas), 'Soma líquida sem duplicar notas mistas', 'cyan')}
        ${kpiTile('Tipo com Maior Valor', lider ? esc(lider.nome) : '—', lider ? `${dinheiro(lider.total)} (${pct(lider.percentual)})` : '', 'green')}
      </div>`;

      const controles = `<div class="cc-tile">
        <div class="cc-stack" style="gap:1rem">
          <div>
            <div class="cc-kpi-label" style="margin-bottom:0.5rem">Agrupar notas fiscais por</div>
            <div class="cc-chip-list" style="margin-bottom:0">
              <button type="button" class="cc-chip-btn" data-modo-nf="especie" aria-pressed="${modo === 'especie'}">Por espécie (grupo principal)</button>
              <button type="button" class="cc-chip-btn" data-modo-nf="detalhado" aria-pressed="${modo === 'detalhado'}">Por espécie › descrição (detalhado)</button>
            </div>
          </div>
          <div>
            <div class="cc-kpi-label" style="margin-bottom:0.5rem">Filtrar tipo</div>
            <ul class="cc-chip-list" style="margin-bottom:0">
              <li><button type="button" class="cc-chip-btn" data-filtro-nf="" aria-pressed="${filtroChave === ''}">Todos os tipos (${lista.length})</button></li>
              ${lista.map(g => `<li><button type="button" class="cc-chip-btn" data-filtro-nf="${esc(g.chave)}" aria-pressed="${filtroChave === g.chave}">${esc(g.nome)} (${g.notas.length} NF)</button></li>`).join('')}
            </ul>
          </div>
        </div>
      </div>`;

      const grafico = `<div class="cc-chart-box">
        <h3 class="cc-section-title">Participação das notas por tipo</h3>
        <p class="cc-section-subtitle">Comparativo de valor das notas fiscais em cada categoria.</p>
        <div class="cc-hbar-list">
          ${lista.map((g, idx) => {
            const cor = cores[idx % cores.length];
            const largura = maxGrupo > 0 ? Math.max(2, (g.total / maxGrupo) * 100) : 0;
            return `<div>
              <div class="cc-hbar-item__head">
                <strong>${esc(g.nome)}</strong>
                <span class="cc-num">${dinheiro(g.total)} · ${pct(g.percentual)} (${g.notas.length} NF)</span>
              </div>
              <div class="cc-hbar-track" aria-hidden="true">
                <div class="cc-hbar-fill" style="width:${largura}%;background-color:${cor}"></div>
              </div>
            </div>`;
          }).join('')}
        </div>
      </div>`;

      const blocos = visiveis.map((g, idx) => {
        const blocoId = `nft-${idx}`;
        return tabela(
          [
            { t: 'Data' },
            { t: 'Número NF' },
            { t: 'Loja' },
            { t: 'Descrição / Produtos' },
            { t: 'Itens no tipo', v: 1 },
            { t: 'Valor no tipo', v: 1 },
          ],
          g.notas.map((entry, nIdx) => {
            const n = entry.nota;
            const resumoItens = [...new Set(entry.itens.map(i => i.descricao || i.produto).filter(Boolean))].slice(0, 3).join(', ');
            const badgeMista = entry.mista
              ? ' <span class="cds--tag cds--tag--sm cds--tag--cool-gray"><span class="cds--tag__label">Nota mista</span></span>'
              : '';
            return {
              attr: `class="cc-row-clickable" data-nft-grupo="${blocoId}" data-nft-idx="${nIdx}" tabindex="0" aria-expanded="false"`,
              c: [
                esc(n.data ?? '—'),
                `<span class="cc-mono">NF ${esc(n.numero)}</span>`,
                esc(n.loja),
                `<span>${esc(resumoItens || 'Itens sem descrição')}</span>${badgeMista}`,
                entry.itens.length,
                dinheiro(entry.subtotal),
              ],
            };
          }),
          {
            titulo: esc(g.nome),
            subtitulo: `${g.notas.length} ${g.notas.length === 1 ? 'nota fiscal' : 'notas fiscais'} · ${g.qtdItens} ${g.qtdItens === 1 ? 'item' : 'itens'} · Total no tipo: ${dinheiro(g.total)} (${pct(g.percentual)})`,
          },
        );
      }).join('');

      tela(`<div class="cc-stack">
        <div>
          <h2 class="cc-section-title">Notas fiscais por tipo</h2>
          <p class="cc-section-subtitle">Veja as notas fiscais separadas por tipo de gasto. Clique em uma nota para conferir os itens e abrir o link.</p>
        </div>
        ${kpis}
        ${controles}
        ${grafico}
        ${blocos}
      </div>`);

      document.querySelectorAll('button[data-modo-nf]').forEach(btn => {
        btn.onclick = () => {
          modo = btn.dataset.modoNf;
          filtroChave = '';
          renderizar();
        };
      });
      document.querySelectorAll('button[data-filtro-nf]').forEach(btn => {
        btn.onclick = () => {
          filtroChave = btn.dataset.filtroNf;
          renderizar();
        };
      });
      document.querySelectorAll('tr[data-nft-grupo]').forEach(tr => {
        const gIdx = Number(tr.dataset.nftGrupo.replace('nft-', ''));
        const nIdx = Number(tr.dataset.nftIdx);
        const entry = visiveis[gIdx].notas[nIdx];
        const abrirNota = () => {
          const prox = tr.nextElementSibling;
          if (prox && prox.classList.contains('cc-row-detail')) {
            prox.remove();
            tr.classList.remove('cc-row-open');
            tr.setAttribute('aria-expanded', 'false');
            return;
          }
          tr.classList.add('cc-row-open');
          tr.setAttribute('aria-expanded', 'true');
          const rodapeMista = entry.mista
            ? `<div class="cc-subtext">Esta NF também possui itens de outro tipo. Valor total da nota completa: <strong class="cc-num">${dinheiro(entry.nota.total)}</strong>.</div>`
            : '';
          tr.insertAdjacentHTML(
            'afterend',
            `<tr class="cc-row-detail"><td colspan="6"><div class="cc-stack" style="gap:0.5rem">${entry.itens.map(i =>
              `<div><strong>${esc(i.produto)}</strong>${i.descricao ? ` <span class="cc-subtext">(${esc(i.descricao)})</span>` : ''} · ${i.quantidade == null ? '' : qtd.format(i.quantidade) + ' ' + esc(i.unidadeCurta) + ' · '}<span class="cc-num"><strong>${dinheiro(i.valorTotal)}</strong></span>${i.link.startsWith('http') ? ` · <a href="${esc(i.link)}" target="_blank" rel="noopener">abrir a nota</a>` : ''}</div>`,
            ).join('')}${rodapeMista}</div></td></tr>`,
          );
        };
        tr.onclick = abrirNota;
        tr.onkeydown = e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); abrirNota(); } };
      });
    };

    renderizar();
  },

  async procurar(arg) {
    tela(`<div class="cc-stack">
      <div>
        <h2 class="cc-section-title">Procurar compras</h2>
        <p class="cc-section-subtitle">Procure por produto, loja, tipo ou número da nota. Pode juntar palavras: “gasolina mathias”.</p>
      </div>
      <div class="cc-tile">
        <form id="f" class="cc-actions-row" style="margin-top:0">
          <input type="search" id="q" class="cc-input cc-input--light" style="flex:1 1 16rem" aria-label="O que procurar" placeholder="Ex.: pneu, cooxupé, 433880" value="${esc(arg || '')}">
          <button type="submit" class="cds--btn cds--btn--primary cc-btn">Procurar</button>
        </form>
      </div>
      <div id="res"></div>
    </div>`);

    const buscar = async () => {
      const q = $('#q').value.trim();
      if (!q) return;
      const itens = await api('/api/procurar', { q });
      const soma = itens.reduce((s, i) => s + (i.valorTotal || 0), 0);
      $('#res').innerHTML = itens.length
        ? `<div class="cc-stack">
            <div class="cc-kpi-grid">
              ${kpiTile('Compras Encontradas', itens.length, `Filtro: “${esc(q)}”`, 'teal')}
              ${kpiTile('Valor Somado', dinheiro(soma), 'Total dos itens encontrados', 'purple')}
            </div>
            ${tabela(colsCompra, itens.map(i => ({ c: linhaCompra(i) })))}
          </div>`
        : vazioCard('Nada encontrado', `Nenhuma compra encontrada com “${esc(q)}” neste período.`);
    };
    $('#f').onsubmit = e => { e.preventDefault(); buscar(); };
    if (arg) buscar();
    $('#q').focus();
  },

  async importar() {
    tela(`<div class="cc-stack">
      <div>
        <h2 class="cc-section-title">Importar compras</h2>
        <p class="cc-section-subtitle">Três jeitos de trazer ou exportar compras. Nada é gravado antes de você conferir e confirmar.</p>
      </div>

      <section class="cc-tile cc-step-tile">
        <div class="cc-step-header">
          <span class="cc-step-badge">1</span>
          <div>
            <h3 class="cc-section-title" style="margin:0">Nota fiscal em XML</h3>
            <p class="cc-subtext" style="margin:0">O arquivo .xml que a loja manda por e-mail. Pode escolher vários de uma vez.</p>
          </div>
        </div>
        <label class="cc-file-drop">
          <span>Escolher arquivos XML</span>
          <input type="file" id="xml" accept=".xml,text/xml" multiple>
        </label>
        <div id="previaXml" style="margin-top:1rem"></div>
      </section>

      <section class="cc-tile cc-step-tile">
        <div class="cc-step-header">
          <span class="cc-step-badge">2</span>
          <div>
            <h3 class="cc-section-title" style="margin:0">Planilha do Google (CSV)</h3>
            <p class="cc-subtext" style="margin:0">No Google Sheets: Arquivo › Fazer download › Valores separados por vírgula (.csv).</p>
          </div>
        </div>
        <label class="cc-file-drop">
          <span>Escolher arquivo CSV</span>
          <input type="file" id="csv" accept=".csv,text/csv">
        </label>
        <div id="previaCsv" style="margin-top:1rem"></div>
      </section>

      <section class="cc-tile cc-step-tile">
        <div class="cc-step-header">
          <span class="cc-step-badge">3</span>
          <div>
            <h3 class="cc-section-title" style="margin:0">Levar de volta para a planilha</h3>
            <p class="cc-subtext" style="margin:0">Baixa todas as compras no formato da planilha. Importe numa cópia antes de trocar a oficial.</p>
          </div>
        </div>
        <div class="cc-actions-row">
          <a class="cds--btn cds--btn--secondary cc-btn" href="api/exportar.csv" download>Baixar CSV para a planilha</a>
        </div>
      </section>
    </div>`);

    $('#xml').onchange = async e => {
      const arquivos = await Promise.all([...e.target.files].map(async f => ({ nome: f.name, conteudo: await lerTexto(f) })));
      if (!arquivos.length) return;
      try {
        const notas = await api('/api/xml/previa', {}, JSON.stringify(arquivos));
        mostrarPreviaXml(notas);
      } catch (err) {
        $('#previaXml').innerHTML = notif('error', 'Não foi possível ler os arquivos XML', esc(err.message));
      }
    };

    $('#csv').onchange = async e => {
      const f = e.target.files[0];
      if (!f) return;
      const texto = await lerTexto(f);
      try {
        const p = await api('/api/planilha/previa', {}, texto);
        $('#previaCsv').innerHTML = `<div class="cc-stack">
          <div class="cc-kpi-grid">
            ${kpiTile('Compras Lidas', p.lidas, `${p.vazias} linhas vazias · ${p.repetidas} repetidas`, 'cyan')}
            ${kpiTile('Total da Planilha', dinheiro(p.total), 'Soma dos itens válidos', 'purple')}
            ${kpiTile('Ainda não Guardadas', p.novas, p.jaGuardadas ? `${p.jaGuardadas} já estão no sistema` : 'Base atual vazia', 'green')}
          </div>
          ${p.avisos.length ? `<details class="cc-accordion-item"><summary>${p.avisos.length} linhas com problema</summary><ul>${p.avisos.map(a => `<li>${esc(a)}</li>`).join('')}</ul></details>` : ''}
          <div class="cc-actions-row">
            <button type="button" class="cds--btn cds--btn--primary cc-btn" data-modo="acrescentar" style="max-inline-size:100%">Acrescentar só as ${p.novas} novas</button>
            ${p.jaGuardadas ? `<button type="button" class="cds--btn cds--btn--danger cc-btn" data-modo="trocar" style="max-inline-size:100%">Trocar as ${p.jaGuardadas} guardadas pela planilha</button>` : ''}
          </div>
          <div id="fimCsv"></div>
        </div>`;

        document.querySelectorAll('#previaCsv button[data-modo]').forEach(b => {
          b.onclick = async () => {
            if (b.dataset.modo === 'trocar' && b.dataset.certeza !== '1') {
              b.dataset.certeza = '1';
              b.textContent = 'Clique de novo para confirmar a troca';
              return;
            }
            try {
              const r = await api('/api/planilha/gravar', {}, JSON.stringify({ csv: texto, modo: b.dataset.modo }));
              $('#fimCsv').innerHTML = notif('success', 'Planilha gravada', `${r.gravadas} compras gravadas com sucesso.`);
              carregarOrigem();
            } catch (err) {
              $('#fimCsv').innerHTML = notif('error', 'Erro ao gravar planilha', esc(err.message));
            }
          };
        });
      } catch (err) {
        $('#previaCsv').innerHTML = notif('error', 'Não foi possível ler a planilha', esc(err.message));
      }
    };
  },

  async conferir() {
    const lista = await api('/api/conferencia');
    const grupos = {};
    lista.forEach(p => (grupos[p.titulo] ??= []).push(p));
    const dup = lista.filter(p => p.tipo === 'duplicada').length;

    tela(`<div class="cc-stack">
      <div>
        <h2 class="cc-section-title">Conferir erros</h2>
        <p class="cc-section-subtitle">Problemas encontrados em toda a base de compras (esta aba olha todas as compras, não só o período). Os números entre [ ] identificam cada registro.</p>
      </div>
      ${!lista.length
        ? notif('success', 'Base conferida', 'Nenhum problema encontrado nas compras.')
        : Object.entries(grupos).map(([t, ps]) =>
            `<details class="cc-accordion-item" ${ps[0].tipo === 'duplicada' || ps[0].tipo === 'dataDivergente' ? 'open' : ''}>
              <summary><span>${esc(t)}</span><span class="cds--tag cds--tag--sm cds--tag--warm-gray"><span class="cds--tag__label">${ps.length}</span></span></summary>
              <ul>${ps.slice(0, 200).map(p => `<li><span class="cc-mono">[${p.ids.join(', ')}]</span> ${esc(p.detalhe)}</li>`).join('')}</ul>
            </details>`,
          ).join('')}
      ${dup ? `<div class="cc-actions-row"><button type="button" class="cds--btn cds--btn--danger cc-btn" id="apagar" style="max-inline-size:100%">Apagar as cópias repetidas (fica uma de cada)</button></div><div id="fim"></div>` : ''}
    </div>`);

    if (dup) {
      $('#apagar').onclick = async e => {
        const b = e.currentTarget;
        if (b.dataset.certeza !== '1') {
          b.dataset.certeza = '1';
          b.textContent = 'Clique de novo para confirmar';
          return;
        }
        try {
          const r = await api('/api/duplicadas/apagar', {}, '');
          $('#fim').innerHTML = notif('success', 'Cópias removidas', `${r.apagadas} cópias apagadas.`);
          carregarOrigem();
        } catch (err) {
          $('#fim').innerHTML = notif('error', 'Erro ao apagar cópias', esc(err.message));
        }
      };
    }
  },
};

async function lerTexto(arquivo) {
  const bytes = await arquivo.arrayBuffer();
  const inicio = new TextDecoder('latin1').decode(bytes.slice(0, 200));
  const latin = /encoding="(iso-8859-1|latin1|windows-1252)"/i.test(inicio);
  return new TextDecoder(latin ? 'windows-1252' : 'utf-8').decode(bytes);
}

function mostrarPreviaXml(notas) {
  const html = notas.map((n, k) => n.erro
    ? notif('error', esc(n.arquivo), esc(n.erro))
    : `<div class="cc-tile nota-previa" data-k="${k}" style="margin-top:1rem">
        <div class="cc-actions-row" style="justify-content:space-between;margin-top:0;margin-bottom:0.75rem">
          <strong>NF ${esc(n.numero)} · ${esc(n.loja)}</strong>
          <span class="cc-subtext">${esc(n.data ?? 'sem data')}</span>
          <strong class="cc-num">${dinheiro(n.valorNota)}</strong>
        </div>
        <div class="cc-stack" style="gap:0.75rem">
          ${n.jaExiste ? notif('error', 'Nota já cadastrada', 'Esta nota já está nas compras. Gravar de novo duplica o gasto.') : ''}
          ${n.avisos.map(a => notif('warning', 'Atenção na leitura da nota', esc(a))).join('')}
          ${tabela(
            [
              { t: 'Produto (pode mudar)' },
              { t: 'Espécie' },
              { t: 'Descrição' },
              { t: 'Quantidade', v: 1 },
              { t: 'Total', v: 1 },
            ],
            n.linhas.map((l, j) => ({
              c: [
                `<input type="text" class="cc-input cc-input--light" data-j="${j}" data-campo="produto" value="${esc(l.produto)}" aria-label="Nome do produto"><div class="cc-subtext" style="margin-top:0.25rem">Na nota: ${esc(l.original)}</div><div class="cc-subtext">${esc(l.fonte)}${l.observacoes.length ? ' · ' + esc(l.observacoes.join('; ')) : ''}</div>`,
                `<input type="text" class="cc-input cc-input--light" data-j="${j}" data-campo="especie" value="${esc(l.especie)}" aria-label="Espécie">`,
                `<input type="text" class="cc-input cc-input--light" data-j="${j}" data-campo="descricao" value="${esc(l.descricao)}" aria-label="Descrição">`,
                qtd.format(l.quantidade) + ' ' + esc(l.unidadeCurta),
                dinheiro(l.valorTotal),
              ],
            })),
          )}
          <label class="cc-check-card">
            <input type="checkbox" class="gravar" ${n.jaExiste ? '' : 'checked'}>
            <span>Gravar esta nota</span>
          </label>
        </div>
      </div>`).join('');

  $('#previaXml').innerHTML = html + (notas.some(n => !n.erro)
    ? '<div class="cc-actions-row" style="margin-top:1rem"><button type="button" class="cds--btn cds--btn--primary cc-btn" id="gravarXml">Gravar as notas marcadas</button></div><div id="fimXml" style="margin-top:1rem"></div>'
    : '');

  const botao = $('#gravarXml');
  if (!botao) return;
  botao.onclick = async () => {
    const linhas = [];
    document.querySelectorAll('.nota-previa').forEach(div => {
      if (!div.querySelector('.gravar').checked) return;
      const n = notas[div.dataset.k];
      n.linhas.forEach((l, j) => {
        const novo = { ...l };
        div.querySelectorAll(`input[data-j="${j}"]`).forEach(inp => { novo[inp.dataset.campo] = inp.value.trim(); });
        linhas.push(novo);
      });
    });
    if (!linhas.length) {
      $('#fimXml').innerHTML = notif('warning', 'Nenhuma nota marcada', 'Marque ao menos uma nota antes de gravar.');
      return;
    }
    try {
      const r = await api('/api/xml/gravar', {}, JSON.stringify(linhas));
      $('#fimXml').innerHTML = notif('success', 'Notas gravadas', `${r.gravadas} produtos gravados. Veja no <a href="#resumo">Resumo</a>.`);
      botao.disabled = true;
      carregarOrigem();
    } catch (err) {
      $('#fimXml').innerHTML = notif('error', 'Erro ao gravar notas', esc(err.message));
    }
  };
}

function preencherAnosDisponiveis(mesesGlobais) {
  const anoAtual = new Date().getFullYear();
  const anos = new Set([anoAtual, anoAtual - 1]);
  for (const gm of mesesGlobais) {
    if (gm.ano) anos.add(gm.ano);
  }
  const ordenados = [...anos].sort((a, b) => b - a);
  const selAno = $('#anoEscolhido');
  const anterior = Number(selAno.value);
  selAno.innerHTML = ordenados.map(y => `<option value="${y}">${y}</option>`).join('');
  selAno.value = ordenados.includes(anterior) ? String(anterior) : String(anoReferenciaMeses);
}

function atualizarOpcoesMensais(mesesGlobais) {
  const selPeriodo = $('#periodo');
  const valorAnterior = selPeriodo.value;
  const anoAtual = new Date().getFullYear();
  const comCompras = mesesGlobais.filter(gm => gm.compras > 0);
  const anosComCompras = [...new Set(comCompras.map(gm => gm.ano))].sort((a, b) => b - a);
  anoReferenciaMeses = comCompras.some(gm => gm.ano === anoAtual)
    ? anoAtual
    : (anosComCompras[0] ?? anoAtual);

  const contagemAnoRef = new Map();
  for (const gm of comCompras) {
    if (gm.ano === anoReferenciaMeses) {
      contagemAnoRef.set(gm.mes, gm.compras);
    }
  }

  const grupoAno = $('#grupoMesesAno');
  grupoAno.label = `Meses de ${anoReferenciaMeses}`;
  for (let i = 1; i <= 12; i++) {
    const opt = grupoAno.querySelector(`option[value="mes-${i}"]`);
    if (!opt) continue;
    const qtdCompras = contagemAnoRef.get(i) || 0;
    const sufixo = qtdCompras ? ` (${qtdCompras} ${qtdCompras === 1 ? 'compra' : 'compras'})` : '';
    opt.textContent = `${nomesMeses[i - 1]} / ${anoReferenciaMeses}${sufixo}`;
  }

  const outros = comCompras
    .filter(gm => gm.ano !== anoReferenciaMeses)
    .sort((a, b) => (b.ano - a.ano) || (b.mes - a.mes));
  const grupoOutros = $('#grupoOutrosMeses');
  if (outros.length) {
    grupoOutros.innerHTML = outros.map(gm => {
      const mPad = String(gm.mes).padStart(2, '0');
      const sufixo = `${gm.compras} ${gm.compras === 1 ? 'compra' : 'compras'}`;
      return `<option value="ym:${gm.ano}-${mPad}">${nomesMeses[gm.mes - 1]} / ${gm.ano} (${sufixo})</option>`;
    }).join('');
    grupoOutros.hidden = false;
  } else {
    grupoOutros.innerHTML = '';
    grupoOutros.hidden = true;
  }

  preencherAnosDisponiveis(mesesGlobais);
  if ([...selPeriodo.options].some(o => o.value === valorAnterior)) {
    selPeriodo.value = valorAnterior;
  }
}

async function carregarOrigem() {
  const el = $('#origem');
  const tag = el.closest('.cds--tag');
  try {
    const [r, mesesGlobais] = await Promise.all([
      api('/api/resumo', {}),
      fetch('api/meses').then(resp => resp.ok ? resp.json() : []).catch(() => []),
    ]);
    el.textContent = `${r.totalDeCompras} compras guardadas · dados em ${r.origem}`;
    if (tag) {
      tag.classList.remove('cds--tag--red');
      tag.classList.add('cds--tag--cool-gray');
    }
    atualizarOpcoesMensais(Array.isArray(mesesGlobais) ? mesesGlobais : []);
  } catch (e) {
    el.textContent = 'Sem conexão com o programa.';
    if (tag) {
      tag.classList.remove('cds--tag--cool-gray');
      tag.classList.add('cds--tag--red');
    }
  }
}

async function abrir() {
  const [nome, arg] = (location.hash.slice(1) || 'resumo').split('=');
  const aba = abas[nome] ? nome : 'resumo';
  document.querySelectorAll('.cc-tabs-link').forEach(a => {
    const atual = a.getAttribute('href') === '#' + aba;
    a.setAttribute('aria-current', atual ? 'page' : 'false');
    if (atual) a.scrollIntoView({ block: 'nearest', inline: 'nearest' });
  });
  try { await abas[aba](arg ? decodeURIComponent(arg) : ''); } catch (e) { erro(e); }
}

$('#mesEscolhido').value = String(new Date().getMonth() + 1);
preencherAnosDisponiveis([]);

$('#periodo').onchange = () => {
  const val = $('#periodo').value;
  $('#datas').classList.toggle('is-open', val === 'datas');
  $('#seletorMesAno').classList.toggle('is-open', val === 'outroMes');
  if (val !== 'datas' || ($('#inicio').value && $('#fim').value)) abrir();
};
$('#mesEscolhido').onchange = $('#anoEscolhido').onchange = () => abrir();
$('#inicio').onchange = $('#fim').onchange = () => { if ($('#inicio').value && $('#fim').value) abrir(); };
addEventListener('hashchange', abrir);
carregarOrigem();
abrir();
</script>
</body>
</html>
''';
