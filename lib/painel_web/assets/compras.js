// Tela "Compras e notas" (/compras/). A página só desenha: toda conta vem
// pronta da API (lib/notas/painel/servidor_compras.dart).
//
// Cada parte tem endereço próprio (#notas?q=pneu&pagina=2), então o botão
// Voltar do navegador funciona e dá para guardar um link.
(function () {
  'use strict';

  const conteudo = document.getElementById('conteudo');
  const seletor = document.getElementById('periodo');
  if (!conteudo || !seletor) return;

  const $ = (s) => document.querySelector(s);
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => (
    { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]
  ));
  const reais = new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' });
  const inteiroReais = new Intl.NumberFormat('pt-BR', {
    style: 'currency', currency: 'BRL', maximumFractionDigits: 0,
  });
  const numeroBr = new Intl.NumberFormat('pt-BR', { maximumFractionDigits: 3 });
  const dinheiro = (v) => (v == null ? 'sem valor' : reais.format(v));
  const porcento = (v) => v.toLocaleString('pt-BR', { maximumFractionDigits: 1 }) + '%';
  const contar = (n, um, varios) => `${numeroBr.format(n)} ${n === 1 ? um : varios}`;
  const quantidade = (i) => (
    i.quantidade == null ? '' : `${numeroBr.format(i.quantidade)} ${esc(i.unidadeCurta)}`
  );
  const nomeDoTipo = (nome) => nome || 'Sem tipo';

  // ------------------------------------------------------------ período

  const iso = (d) => d.toISOString().slice(0, 10);
  const doMes = (ano, mes) => ({
    inicio: iso(new Date(Date.UTC(ano, mes, 1))),
    fim: iso(new Date(Date.UTC(ano, mes + 1, 0))),
  });

  function periodo() {
    const hoje = new Date();
    const ano = hoje.getFullYear();
    const mes = hoje.getMonth();
    const valor = seletor.value;
    const [tipo, a, m] = valor.split('-');
    if (tipo === 'ano') return { inicio: `${a}-01-01`, fim: `${a}-12-31` };
    if (tipo === 'em') return doMes(Number(a), Number(m) - 1);
    switch (valor) {
      case 'mes': return doMes(ano, mes);
      case 'mesPassado': return doMes(ano, mes - 1);
      case 'datas': return { inicio: $('#inicio').value, fim: $('#fim').value };
      case 'doze': return { inicio: doMes(ano, mes - 11).inicio, fim: doMes(ano, mes).fim };
      default: return {};
    }
  }

  const nomeDoMes = (ano, mes) => new Date(Date.UTC(ano, mes - 1, 1))
    .toLocaleDateString('pt-BR', { month: 'long', year: 'numeric', timeZone: 'UTC' });

  // Os anos e os meses que têm compra entram na lista do período.
  async function montarPeriodos() {
    const meses = (await api('meses', {}, { semPeriodo: true })).filter((m) => m.compras > 0);
    const anos = [...new Set(meses.map((m) => m.ano))].sort((a, b) => b - a);
    const grupo = (rotulo, opcoes) => {
      if (!opcoes.length) return;
      const el = document.createElement('optgroup');
      el.label = rotulo;
      for (const [valor, texto] of opcoes) el.append(new Option(texto, valor));
      seletor.append(el);
    };
    grupo('Ano', anos.map((a) => [`ano-${a}`, String(a)]));
    grupo('Mês', meses.reverse().slice(0, 24)
      .map((m) => [`em-${m.ano}-${m.mes}`, nomeDoMes(m.ano, m.mes)]));
    // Sem compra no último ano, começa mostrando tudo em vez de uma tela vazia.
    const limite = new Date();
    limite.setMonth(limite.getMonth() - 11, 1);
    const temRecente = meses.some((m) => new Date(m.ano, m.mes, 0) >= limite);
    if (!temRecente) seletor.value = 'tudo';
  }

  // ------------------------------------------------------------ API

  class SessaoAcabou extends Error {}

  async function api(caminho, extra = {}, { corpo, semPeriodo = false } = {}) {
    const p = new URLSearchParams();
    for (const [k, v] of Object.entries({ ...(semPeriodo ? {} : periodo()), ...extra })) {
      if (v) p.set(k, v);
    }
    let resposta;
    try {
      resposta = await fetch(`api/${caminho}?${p}`, corpo === undefined ? {} : { method: 'POST', body: corpo });
    } catch (e) {
      throw new Error('Sem internet agora. Confira o sinal e tente de novo.');
    }
    if (!(resposta.headers.get('content-type') || '').includes('json')) {
      throw new SessaoAcabou('A sua sessão acabou.');
    }
    const dados = await resposta.json();
    if (!resposta.ok) throw new Error(dados.erro || 'Não deu certo agora. Tente de novo.');
    return dados;
  }

  // ------------------------------------------------------------ peças

  const desenhos = {
    success: 'M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm-1.4 13L4.4 9.8l1.1-1.1 3.1 3.1 6-6 1.1 1.1-7.1 7.1z',
    warning: 'M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm-.8 4h1.6v6.5H9.2V5zm.8 10.5c-.6 0-1.1-.5-1.1-1.1s.5-1.1 1.1-1.1 1.1.5 1.1 1.1-.5 1.1-1.1 1.1z',
    error: 'M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm3.5 11.4l-1.1 1.1L10 11.1l-2.4 2.4-1.1-1.1L8.9 10 6.5 7.6l1.1-1.1L10 8.9l2.4-2.4 1.1 1.1L11.1 10l2.4 2.4z',
  };

  const aviso = (tipo, titulo, detalhe = '') => `
    <div class="cc-aviso cc-aviso--${tipo}" role="${tipo === 'error' ? 'alert' : 'status'}">
      <svg class="cc-aviso__icone" width="22" height="22" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true"><path d="${desenhos[tipo]}"/></svg>
      <div><p class="cc-aviso__titulo">${titulo}</p>${detalhe ? `<p class="cc-aviso__detalhe">${detalhe}</p>` : ''}</div>
    </div>`;

  const avisoDeErro = (e) => (e instanceof SessaoAcabou
    ? aviso('error', 'A sua sessão acabou', '<a href="/entrar">Entre de novo</a> para continuar.')
    : aviso('error', esc(e.message)));

  const vazio = (titulo, texto = '', acao = '') => `
    <div class="cc-empty-state">
      <h2 class="cc-empty-state__title">${titulo}</h2>
      ${texto ? `<p class="cc-empty-state__desc">${texto}</p>` : ''}
      ${acao}
    </div>`;

  const secao = (titulo, corpo, linha = '') => `
    <section>
      <div class="cc-table-header"><h2>${titulo}</h2>${linha ? `<p>${linha}</p>` : ''}</div>
      ${corpo}
    </section>`;

  const fatos = (lista) => `<dl class="cc-resumo">${lista.map(([rotulo, valor, detalhe]) => `
    <div><dt>${rotulo}</dt><dd>${valor}${detalhe ? `<small>${detalhe}</small>` : ''}</dd></div>`).join('')}</dl>`;

  const barra = (valor, maior) => `
    <div class="cc-table-bar-track" aria-hidden="true"><div class="cc-table-bar-fill" style="width:${maior > 0 ? Math.max(1, (valor / maior) * 100) : 0}%"></div></div>`;

  // cols: [texto, classe]; linhas: vetores de HTML pronto, ou HTML da linha.
  const tabela = (cols, linhas, rodape = '') => `
    <div class="cc-table-scroll"><table class="cc-tabela">
      <thead><tr>${cols.map(([t, c = '']) => `<th class="${c}">${t}</th>`).join('')}</tr></thead>
      <tbody>${linhas.map((l) => (typeof l === 'string' ? l
    : `<tr>${l.map((v, i) => `<td class="${cols[i][1] || ''}">${v}</td>`).join('')}</tr>`)).join('')}</tbody>
      ${rodape ? `<tfoot>${rodape}</tfoot>` : ''}
    </table></div>`;

  const endereco = (parte, q = {}) => {
    const p = new URLSearchParams();
    for (const [k, v] of Object.entries(q)) if (v) p.set(k, v);
    return esc(`#${parte}${p.size ? `?${p}` : ''}`);
  };
  const ir = (parte, q) => {
    const a = document.createElement('a');
    a.innerHTML = `<i data-h="${endereco(parte, q)}"></i>`;
    location.hash = a.firstChild.dataset.h;
  };

  // Colunas por mês. O mês mais caro fica escuro e com o valor em cima; os
  // outros mostram o valor ao passar o mouse, e a tabela de Gastos tem todos.
  function colunasPorMes(meses) {
    const maior = Math.max(...meses.map((m) => m.total));
    const cabeNome = meses.length <= 14;
    const curto = (m) => m.rotulo.split('/')[0];
    // Perto da ponta o valor encosta na coluna, para não sair da tela.
    const lado = (i) => {
      const onde = meses.length < 2 ? 0.5 : i / (meses.length - 1);
      return onde < 0.1 ? ' cc-column-valor--inicio' : onde > 0.9 ? ' cc-column-valor--fim' : '';
    };
    return `
      <div class="cc-column-chart${cabeNome ? ' cc-column-chart--nomes' : ''}" role="img" aria-label="Gasto por mês, de ${esc(meses[0].rotulo)} a ${esc(meses.at(-1).rotulo)}. O maior foi ${inteiroReais.format(maior)}.">
        ${meses.map((m, i) => {
    const pico = m.total === maior && maior > 0;
    return `<div class="cc-column-bar-wrap" title="${esc(m.rotulo)}: ${dinheiro(m.total)}" style="--alto:${maior > 0 ? ((m.total / maior) * 100).toFixed(1) : 0}%">
          <div class="cc-column-bar${pico ? ' cc-column-bar--pico' : ''}"></div>
          ${pico ? `<span class="cc-column-valor${lado(i)}">${inteiroReais.format(m.total)}</span>` : ''}
          ${cabeNome ? `<span class="cc-column-nome">${esc(curto(m))}</span>` : ''}
        </div>`;
  }).join('')}
      </div>
      ${cabeNome ? '' : `<div class="cc-axis-labels"><span>${esc(meses[0].rotulo)}</span><span>${esc(meses.at(-1).rotulo)}</span></div>`}`;
  }

  // Preço por data: linha com um ponto por compra. O eixo não começa no zero,
  // e por isso traz escrito o menor e o maior valor.
  function linhaDePreco(h) {
    const L = 720;
    const A = 200;
    const margem = { cima: 16, baixo: 28, lado: 12 };
    const dia = (br) => { const [d, m, a] = br.split('/').map(Number); return Date.UTC(a, m - 1, d); };
    const xs = h.pontos.map((p) => dia(p.data));
    const [x0, x1] = [Math.min(...xs), Math.max(...xs)];
    const folga = (h.maior - h.menor) * 0.12 || h.maior * 0.1 || 1;
    const [y0, y1] = [h.menor - folga, h.maior + folga];
    const X = (v) => margem.lado + (x1 === x0 ? 0.5 : (v - x0) / (x1 - x0)) * (L - 2 * margem.lado);
    const Y = (v) => margem.cima + (1 - (v - y0) / (y1 - y0)) * (A - margem.cima - margem.baixo);
    const pontos = h.pontos.map((p, i) => [X(xs[i]), Y(p.preco), p]);
    const guia = (v) => `<line x1="0" x2="${L}" y1="${Y(v)}" y2="${Y(v)}"/>`;
    return `
      <figure class="cc-linha-de-preco">
        <svg viewBox="0 0 ${L} ${A}" role="img" aria-label="Preço de ${esc(h.produto)} por ${esc(h.unidade)}, de ${esc(h.pontos[0].data)} a ${esc(h.pontos.at(-1).data)}: de ${dinheiro(h.pontos[0].preco)} para ${dinheiro(h.pontos.at(-1).preco)}.">
          <g class="cc-linha-de-preco__guias">${guia(h.maior)}${guia(h.menor)}</g>
          <polyline points="${pontos.map(([x, y]) => `${x.toFixed(1)},${y.toFixed(1)}`).join(' ')}"/>
          ${pontos.map(([x, y, p]) => `<circle cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="5"><title>${esc(p.data)}, ${esc(p.loja)}: ${dinheiro(p.preco)}</title></circle>`).join('')}
        </svg>
        <figcaption class="cc-axis-labels"><span>${esc(h.pontos[0].data)}</span><span>${esc(h.pontos.at(-1).data)}</span></figcaption>
      </figure>`;
  }

  const semCompraNoPeriodo = () => vazio(
    'Nenhuma compra neste período',
    'Escolha outro período aí em cima.',
  );

  // ------------------------------------------------------------ partes

  let vez = 0;
  const mostrar = (html) => { conteudo.innerHTML = html; };

  const partes = {
    async resumo(q, atual) {
      const [r, meses] = await Promise.all([api('resumo'), api('meses')]);
      if (!atual()) return;
      if (!r.totalDeCompras) {
        mostrar(vazio(
          'Nenhuma compra guardada ainda',
          'Traga o XML de uma nota fiscal ou a planilha de compras que você já usa.',
          '<a class="cc-btn cc-btn--principal" href="#importar">Trazer compras</a>',
        ));
        return;
      }
      if (!r.linhas) {
        mostrar(semCompraNoPeriodo());
        return;
      }
      const lista = (grupos, parte, chave) => {
        const maior = grupos[0].total;
        return tabela(
          [['Nome'], ['Gasto', 'cc-num'], ['Do total', 'cc-num'], ['', 'cc-table-bar-cell']],
          grupos.map((g) => [
            `<a href="${endereco('notas', { [chave]: g.nome })}">${esc(g.nome)}</a>`,
            dinheiro(g.total),
            porcento((g.total / r.total) * 100),
            barra(g.total, maior),
          ]),
        ) + `<p class="cc-abaixo"><a href="#gastos?por=${parte}">Ver todos</a></p>`;
      };
      const maior = r.maiorCompra;
      mostrar(`
        ${r.problemas ? aviso('warning', contar(r.problemas, 'compra para conferir', 'compras para conferir'), 'Pode haver compra repetida, sem valor ou com a data trocada. <a href="#conferir">Ver quais são</a>.') : ''}
        ${fatos([
    ['Gasto no período', dinheiro(r.total), `${esc(r.primeiraData)} a ${esc(r.ultimaData)}`],
    ['Média por mês', dinheiro(r.mediaPorMes)],
    ['Notas', numeroBr.format(r.notas), contar(r.linhas, 'produto', 'produtos')],
    ...(maior ? [['Maior compra', dinheiro(maior.valorTotal), `${esc(maior.produto)}, ${esc(maior.loja)}`]] : []),
  ])}
        ${meses.length > 1 ? secao('Gasto por mês', colunasPorMes(meses)) : ''}
        <div class="cc-grid-2">
          ${secao('Onde mais se gastou', lista(r.especies, 'tipo', 'tipo'))}
          ${secao('Em qual loja', lista(r.lojas, 'loja', 'q'))}
        </div>
        ${secao('Últimas compras', tabela(
    [['Dia'], ['Produto'], ['Quantidade', 'cc-num cc-hide-mobile'], ['Loja', 'cc-hide-mobile'], ['Valor', 'cc-num']],
    r.ultimas.map((i) => [
      esc(i.data ?? 'sem data'),
      `${esc(i.produto)}<small>${esc([i.especie, i.descricao].filter(Boolean).join(', '))}</small>`,
      quantidade(i),
      esc(i.loja),
      dinheiro(i.valorTotal),
    ]),
  ))}`);
    },

    async notas(q, atual) {
      const busca = q.get('q') || '';
      const tipo = q.get('tipo') || '';
      const r = await api('notas', { q: busca, tipo, pagina: q.get('pagina') });
      if (!atual()) return;
      const opcoes = r.tipos.map((t) => {
        const valor = t.nome || '-';
        return `<option value="${esc(valor)}"${valor === tipo ? ' selected' : ''}>${esc(nomeDoTipo(t.nome))} (${numeroBr.format(t.notas)})</option>`;
      }).join('');
      const filtrando = busca || tipo;
      const pagina = (n, texto) => `<a class="cc-btn cc-btn--secundario cc-btn-sm" href="${endereco('notas', { q: busca, tipo, pagina: n })}">${texto}</a>`;
      const nota = (n, k) => {
        const mostrados = n.itens.filter((i) => !i.fora);
        const nomes = [...new Set(mostrados.map((i) => i.produto))];
        const resumo = nomes.slice(0, 2).join(', ') + (nomes.length > 2 ? ` e mais ${nomes.length - 2}` : '');
        return `<tr class="cc-row-clickable" data-nota="${k}">
          <td>${esc(n.data ?? 'sem data')}</td>
          <td>${esc(n.loja || 'Sem loja')}<small>${n.numero ? `Nota ${esc(n.numero)}` : 'Sem nota'}</small></td>
          <td class="cc-hide-mobile">${esc(resumo)}</td>
          <td class="cc-num">${dinheiro(filtrando ? n.doFiltro : n.total)}${filtrando && n.doFiltro !== n.total ? `<small>de ${dinheiro(n.total)}</small>` : ''}</td>
          <td class="cc-no-print"><button type="button" class="cc-btn cc-btn--texto cc-btn-sm" aria-expanded="false" aria-label="Ver os produtos desta nota">Ver</button></td>
        </tr>`;
      };
      mostrar(`
        <form class="cc-filtros cc-no-print" id="form-notas">
          <div class="cc-field cc-busca">
            <label class="cc-label" for="q">Procurar</label>
            <input type="search" id="q" class="cc-input" placeholder="Produto, loja ou número da nota" value="${esc(busca)}">
          </div>
          <div class="cc-field">
            <label class="cc-label" for="tipo">Tipo</label>
            <select id="tipo" class="cc-select"><option value="">Todos</option>${opcoes}</select>
          </div>
          <button type="submit" class="cc-btn cc-btn--secundario">Procurar</button>
        </form>
        ${r.total === 0
    ? (filtrando ? vazio('Nada encontrado', `Nenhuma compra com esse nome neste período. <a href="#notas">Limpar a busca</a>.`) : semCompraNoPeriodo())
    : `<section aria-label="Notas">
          <p class="cc-antes"><strong>${contar(r.total, 'nota', 'notas')}</strong>, ${dinheiro(r.valor)}${filtrando ? ' no que você procurou' : ''}</p>
          ${tabela([['Dia'], ['Loja'], ['Produtos', 'cc-hide-mobile'], ['Valor', 'cc-num'], ['<span class="cc-so-leitor">Abrir</span>', 'cc-no-print']], r.notas.map(nota))}
          ${r.paginas > 1 ? `<nav class="cc-paginas" aria-label="Páginas">
            ${r.pagina > 1 ? pagina(r.pagina - 1, 'Mais novas') : ''}
            <span>Página ${r.pagina} de ${r.paginas}</span>
            ${r.pagina < r.paginas ? pagina(r.pagina + 1, 'Mais antigas') : ''}
          </nav>` : ''}
        </section>`}`);

      $('#form-notas').addEventListener('submit', (e) => {
        e.preventDefault();
        ir('notas', { q: $('#q').value.trim(), tipo: $('#tipo').value });
      });
      $('#tipo').addEventListener('change', () => ir('notas', { q: $('#q').value.trim(), tipo: $('#tipo').value }));
      conteudo.querySelectorAll('tr[data-nota]').forEach((tr) => {
        tr.addEventListener('click', () => abrirNota(tr, r.notas[tr.dataset.nota]));
      });
    },

    async gastos(q, atual) {
      const por = ['mes', 'tipo', 'loja', 'produto'].includes(q.get('por')) ? q.get('por') : 'mes';
      const escolha = `<div class="cc-chip-list cc-no-print" role="group" aria-label="Separar o gasto">
        ${[['mes', 'Por mês'], ['tipo', 'Por tipo'], ['loja', 'Por loja'], ['produto', 'Por produto']]
    .map(([v, t]) => `<a class="cc-chip-btn" href="#gastos?por=${v}"${v === por ? ' aria-current="true"' : ''}>${t}</a>`).join('')}
      </div>`;
      if (por === 'mes') {
        const meses = (await api('meses')).reverse();
        if (!atual()) return;
        const total = meses.reduce((s, m) => s + m.total, 0);
        const maior = Math.max(0, ...meses.map((m) => m.total));
        mostrar(escolha + (meses.length ? tabela(
          [['Mês'], ['Gasto', 'cc-num'], ['Produtos', 'cc-num'], ['', 'cc-table-bar-cell']],
          meses.map((m) => [esc(m.rotulo), dinheiro(m.total), numeroBr.format(m.compras), barra(m.total, maior)]),
          `<tr><th>Total</th><td class="cc-num">${dinheiro(total)}</td><td class="cc-num">${numeroBr.format(meses.reduce((s, m) => s + m.compras, 0))}</td><td class="cc-table-bar-cell"></td></tr>`,
        ) : semCompraNoPeriodo()));
        return;
      }
      const grupos = await api('grupos', { por: por === 'tipo' ? 'especie' : por });
      if (!atual()) return;
      if (!grupos.length) {
        mostrar(escolha + semCompraNoPeriodo());
        return;
      }
      const maior = grupos[0].total;
      const linhas = [];
      for (const g of grupos) {
        const semNome = g.nome === '(não informado)';
        const nome = semNome ? 'Não informado' : g.nome;
        const link = {
          tipo: endereco('notas', { tipo: semNome ? '-' : g.nome }),
          loja: semNome ? '' : endereco('notas', { q: g.nome }),
          produto: endereco('preco', { produto: g.nome }),
        }[por];
        linhas.push([
          link ? `<a href="${link}">${esc(nome)}</a>` : esc(nome),
          dinheiro(g.total),
          porcento(g.percentual),
          por === 'produto'
            ? `${contar(g.compras, 'vez', 'vezes')}${g.quantidade == null ? '' : `<small>${numeroBr.format(g.quantidade)} ${esc(g.unidade)}</small>`}`
            : numeroBr.format(g.notas),
          barra(g.total, maior),
        ]);
        const partesDoTipo = (g.partes || []).filter((p) => p.nome !== '(não informado)');
        for (const p of partesDoTipo) {
          linhas.push(`<tr class="cc-linha-de-dentro"><td>${esc(p.nome)}</td><td class="cc-num">${dinheiro(p.total)}</td><td></td><td class="cc-num">${numeroBr.format(p.notas)}</td><td class="cc-table-bar-cell"></td></tr>`);
        }
      }
      const titulos = { tipo: 'Tipo', loja: 'Loja', produto: 'Produto' };
      const limite = 100;
      const desenhar = (todas) => {
        mostrar(escolha + tabela(
          [[titulos[por]], ['Gasto', 'cc-num'], ['Do total', 'cc-num'], [por === 'produto' ? 'Comprado' : 'Notas', 'cc-num'], ['', 'cc-table-bar-cell']],
          todas ? linhas : linhas.slice(0, limite),
        ) + (!todas && linhas.length > limite
          ? `<div><button type="button" class="cc-btn cc-btn--secundario" id="ver-todos">Mostrar os outros ${numeroBr.format(linhas.length - limite)}</button></div>` : ''));
        const botao = $('#ver-todos');
        if (botao) botao.addEventListener('click', () => desenhar(true));
      };
      desenhar(false);
    },

    async preco(q, atual) {
      const busca = q.get('q') || '';
      const produto = q.get('produto') || '';
      const [lista, h] = await Promise.all([
        api('produtos', { busca: busca || produto }),
        produto ? api('preco', { produto }) : null,
      ]);
      if (!atual()) return;
      const nomes = lista.filter((p) => p.nome !== produto);
      let historico = '';
      if (produto && !h) {
        historico = vazio('Sem preço para comparar', 'As compras deste produto não têm quantidade e valor juntos neste período.');
      } else if (h) {
        const ultimo = h.pontos.at(-1);
        const mudou = h.variacaoTotal;
        const mudanca = (v) => (v == null ? '' : Math.abs(v) < 0.05 ? 'igual'
          : `<span class="${v > 0 ? 'cc-delta-up' : 'cc-delta-down'}">${v > 0 ? 'subiu' : 'caiu'} ${porcento(Math.abs(v))}</span>`);
        historico = `
          <section>
            <div class="cc-table-header"><h2>${esc(h.produto)}</h2><p>Preço por ${esc(h.unidade)}: o valor pago dividido pela quantidade, para comparar embalagens de tamanhos diferentes.</p></div>
            ${fatos([
    ['Última compra', dinheiro(ultimo.preco), `${esc(ultimo.data)}, ${esc(ultimo.loja)}`],
    ['Menor', dinheiro(h.menor)],
    ['Maior', dinheiro(h.maior)],
    ...(mudou == null ? [] : [['Desde a primeira', mudanca(mudou)]]),
  ])}
            ${h.pontos.length > 1 && h.maior > h.menor ? linhaDePreco(h) : ''}
          </section>
          ${tabela(
    [['Dia'], ['Loja'], ['Quantidade', 'cc-num'], [`Por ${esc(h.unidade)}`, 'cc-num'], ['Em relação à anterior', 'cc-num']],
    [...h.pontos].reverse().map((p) => [
      esc(p.data), esc(p.loja), quantidade(p), dinheiro(p.preco), mudanca(p.variacao),
    ]),
  )}`;
      }
      mostrar(`
        <form class="cc-filtros cc-no-print" id="form-preco">
          <div class="cc-field cc-busca">
            <label class="cc-label" for="q">Produto</label>
            <input type="search" id="q" class="cc-input" placeholder="Ex.: gasolina" value="${esc(busca || produto)}">
          </div>
          <button type="submit" class="cc-btn cc-btn--secundario">Procurar</button>
        </form>
        ${historico}
        ${nomes.length ? `<section class="cc-no-print"><p class="cc-antes">${produto ? 'Outros produtos parecidos' : busca ? 'Escolha o produto' : 'Os mais comprados'}</p>
          <ul class="cc-chip-list">${nomes.slice(0, 24).map((p) => `<li><a class="cc-chip-btn" href="${endereco('preco', { produto: p.nome })}">${esc(p.nome)} (${numeroBr.format(p.vezes)})</a></li>`).join('')}</ul></section>`
    : produto ? '' : vazio('Produto não encontrado', 'Nenhuma compra com esse nome neste período.')}`);
      $('#form-preco').addEventListener('submit', (e) => {
        e.preventDefault();
        const texto = $('#q').value.trim();
        const exato = nomes.find((p) => p.nome.toLowerCase() === texto.toLowerCase());
        ir('preco', exato ? { produto: exato.nome } : { q: texto });
      });
    },

    async importar() {
      mostrar(`
        <section class="cc-ficha">
          <h2 class="cc-section-title">Nota fiscal em XML</h2>
          <p class="cc-section-subtitle">É o arquivo .xml que a loja manda por e-mail. Dá para escolher vários de uma vez. Nada é gravado antes de você conferir.</p>
          <label class="cc-file-drop">
            <span>Escolher arquivos XML</span>
            <input type="file" id="xml" accept=".xml,text/xml" multiple>
          </label>
          <div id="previa-xml" class="cc-abaixo" aria-live="polite"></div>
        </section>
        <section class="cc-ficha">
          <h2 class="cc-section-title">Planilha de compras</h2>
          <p class="cc-section-subtitle">No Google Planilhas, use Arquivo, Fazer download, Valores separados por vírgula (.csv), e escolha o arquivo aqui.</p>
          <label class="cc-file-drop">
            <span>Escolher a planilha (.csv)</span>
            <input type="file" id="csv" accept=".csv,text/csv">
          </label>
          <div id="previa-csv" class="cc-abaixo" aria-live="polite"></div>
        </section>
        <section>
          <h2 class="cc-section-title">Levar as compras para uma planilha</h2>
          <p class="cc-section-subtitle">Baixa todas as compras, nas mesmas colunas da planilha.</p>
          <a class="cc-btn cc-btn--secundario cc-abaixo" href="api/exportar.csv" download>Baixar planilha (.csv)</a>
        </section>`);
      $('#xml').addEventListener('change', escolherXml);
      $('#csv').addEventListener('change', escolherPlanilha);
    },

    async conferir(q, atual) {
      const lista = await api('conferencia');
      if (!atual()) return;
      if (!lista.length) {
        mostrar(aviso('success', 'Nada para conferir', 'Nenhuma compra repetida, sem valor ou com a data trocada.'));
        return;
      }
      const grupos = new Map();
      for (const p of lista) {
        if (!grupos.has(p.titulo)) grupos.set(p.titulo, []);
        grupos.get(p.titulo).push(p);
      }
      const repetidas = lista.filter((p) => p.tipo === 'duplicada').length;
      const onde = (p) => {
        const i = p.linhas[0];
        return [i.data, i.loja, i.numeroNf && `nota ${i.numeroNf}`, i.valorTotal != null && dinheiro(i.valorTotal)].filter(Boolean).join(', ');
      };
      mostrar(`
        <p class="cc-frase">O que parece errado em todas as compras guardadas, de qualquer data.</p>
        <div>${[...grupos].map(([titulo, ps], k) => `
          <details class="cc-abrir"${k === 0 ? ' open' : ''}>
            <summary>${esc(titulo)} (${numeroBr.format(ps.length)})</summary>
            <div>
              ${ps[0].tipo === 'duplicada' ? `<div id="apagar-repetidas" class="cc-antes"><button type="button" class="cc-btn cc-btn--perigo" id="apagar">Apagar as repetidas</button></div>` : ''}
              <ul class="cc-lista">${ps.slice(0, 100).map((p) => `<li><span>${esc(p.detalhe)}</span><span class="cc-subtext">${esc(onde(p))}</span></li>`).join('')}</ul>
              ${ps.length > 100 ? `<p class="cc-subtext cc-abaixo">E mais ${numeroBr.format(ps.length - 100)}.</p>` : ''}
            </div>
          </details>`).join('')}</div>`);
      const botao = $('#apagar');
      if (botao) {
        botao.addEventListener('click', () => perguntar(
          $('#apagar-repetidas'),
          `Apagar as cópias de ${contar(repetidas, 'compra repetida', 'compras repetidas')}? Fica uma de cada.`,
          'Apagar as cópias',
          async () => {
            const r = await api('duplicadas/apagar', {}, { corpo: '' });
            mostrar(aviso('success', `${contar(r.apagadas, 'cópia apagada', 'cópias apagadas')}`, '<a href="#resumo">Voltar ao resumo</a>'));
          },
        ));
      }
    },
  };

  function abrirNota(tr, n) {
    const botao = tr.querySelector('button');
    const aberta = tr.nextElementSibling;
    if (aberta && aberta.classList.contains('cc-row-detail')) {
      aberta.remove();
      tr.classList.remove('cc-row-open');
      botao.setAttribute('aria-expanded', 'false');
      botao.textContent = 'Ver';
      return;
    }
    tr.classList.add('cc-row-open');
    botao.setAttribute('aria-expanded', 'true');
    botao.textContent = 'Fechar';
    const link = n.itens.map((i) => i.link).find((l) => /^https?:\/\//.test(l));
    const linha = document.createElement('tr');
    linha.className = 'cc-row-detail';
    linha.innerHTML = `<td colspan="5">
      <ul class="cc-lista">${n.itens.map((i) => `<li${i.fora ? ' class="cc-subtext"' : ''}>
        <span>${esc(i.produto)}<small class="cc-linha-2">${esc([i.especie, i.descricao].filter(Boolean).join(', '))}</small></span>
        <span class="cc-num">${quantidade(i)}${i.quantidade == null ? '' : ', '}<strong>${dinheiro(i.valorTotal)}</strong></span>
      </li>`).join('')}</ul>
      ${link ? `<p class="cc-abaixo"><a href="${esc(link)}" target="_blank" rel="noopener noreferrer">Abrir a nota</a></p>` : ''}
    </td>`;
    tr.after(linha);
  }

  // Pergunta no próprio lugar do botão, antes de apagar ou trocar.
  function perguntar(lugar, pergunta, sim, fazer) {
    const antes = [...lugar.childNodes];
    lugar.innerHTML = `<div class="cc-aviso cc-aviso--warning" role="alertdialog"><div>
      <p class="cc-aviso__titulo">${pergunta}</p>
      <div class="cc-actions-row"><button type="button" class="cc-btn cc-btn--perigo" data-sim>${sim}</button><button type="button" class="cc-btn cc-btn--secundario" data-nao>Não apagar</button></div>
    </div></div>`;
    lugar.querySelector('[data-nao]').addEventListener('click', () => lugar.replaceChildren(...antes));
    lugar.querySelector('[data-sim]').addEventListener('click', async (e) => {
      e.currentTarget.disabled = true;
      try {
        await fazer();
      } catch (erro) {
        lugar.innerHTML = avisoDeErro(erro);
      }
    });
    lugar.querySelector('[data-nao]').focus();
  }

  // ------------------------------------------------------------ trazer

  // As notas em XML antigas vêm em ISO-8859-1.
  async function lerTexto(arquivo) {
    const bytes = await arquivo.arrayBuffer();
    const comeco = new TextDecoder('latin1').decode(bytes.slice(0, 200));
    const antigo = /encoding="(iso-8859-1|latin1|windows-1252)"/i.test(comeco);
    return new TextDecoder(antigo ? 'windows-1252' : 'utf-8').decode(bytes);
  }

  async function escolherXml(evento) {
    const previa = $('#previa-xml');
    const escolhidos = [...evento.target.files];
    evento.target.value = '';
    if (!escolhidos.length) return;
    previa.innerHTML = '<p>Lendo as notas…</p>';
    try {
      const arquivos = await Promise.all(
        escolhidos.map(async (f) => ({ nome: f.name, conteudo: await lerTexto(f) })),
      );
      mostrarNotasLidas(previa, await api('xml/previa', {}, { corpo: JSON.stringify(arquivos) }));
    } catch (e) {
      previa.innerHTML = avisoDeErro(e);
    }
  }

  function mostrarNotasLidas(previa, notas) {
    const campo = (j, nome, valor, rotulo) => `<input type="text" class="cc-input" data-j="${j}" data-campo="${nome}" value="${esc(valor)}" aria-label="${rotulo}">`;
    previa.innerHTML = `<div class="cc-stack">${notas.map((n, k) => (n.erro
      ? aviso('error', esc(n.arquivo), esc(n.erro))
      : `<section data-lida="${k}">
          <div class="cc-table-header"><h3>${esc(n.loja)}, nota ${esc(n.numero)}</h3><p>${esc(n.data ?? 'sem data')}, ${dinheiro(n.valorNota)}</p></div>
          ${n.jaExiste ? aviso('warning', 'Esta nota já está guardada', 'Se gravar de novo, o gasto conta em dobro.') : ''}
          ${n.repetida ? aviso('warning', 'Esta nota veio duas vezes nos arquivos que você escolheu', 'Grave uma só.') : ''}
          ${n.avisos.map((a) => aviso('warning', esc(a))).join('')}
          ${tabela(
    [['Produto'], ['Tipo'], ['Detalhe'], ['Quantidade', 'cc-num'], ['Valor', 'cc-num']],
    n.linhas.map((l, j) => [
      `${campo(j, 'produto', l.produto, 'Produto')}<small>Na nota: ${esc(l.original)}</small>${l.observacoes.length ? `<small>${esc(l.observacoes.join('. '))}</small>` : ''}`,
      campo(j, 'especie', l.especie, 'Tipo'),
      campo(j, 'descricao', l.descricao, 'Detalhe'),
      quantidade(l),
      dinheiro(l.valorTotal),
    ]),
  )}
          <label class="cc-check-card"><input type="checkbox" data-gravar${n.jaExiste || n.repetida ? '' : ' checked'}><span>Gravar esta nota</span></label>
        </section>`)).join('')}
        ${notas.some((n) => !n.erro) ? '<div><button type="button" class="cc-btn cc-btn--principal" id="gravar-xml">Gravar as notas marcadas</button></div>' : ''}
      </div>`;
    const botao = $('#gravar-xml');
    if (!botao) return;
    botao.addEventListener('click', async () => {
      const linhas = [];
      previa.querySelectorAll('[data-lida]').forEach((bloco) => {
        if (!bloco.querySelector('[data-gravar]').checked) return;
        const { linhas: lidas, jaExiste } = notas[bloco.dataset.lida];
        lidas.forEach((l, j) => {
          const nova = { ...l, jaExiste };
          bloco.querySelectorAll(`[data-j="${j}"]`).forEach((c) => { nova[c.dataset.campo] = c.value; });
          linhas.push(nova);
        });
      });
      if (!linhas.length) {
        botao.insertAdjacentHTML('beforebegin', aviso('warning', 'Marque pelo menos uma nota para gravar.'));
        return;
      }
      botao.disabled = true;
      try {
        const r = await api('xml/gravar', {}, { corpo: JSON.stringify(linhas) });
        previa.innerHTML = aviso('success', `${contar(r.gravadas, 'produto guardado', 'produtos guardados')}`, '<a href="#notas">Ver as notas</a>');
      } catch (e) {
        botao.disabled = false;
        botao.insertAdjacentHTML('beforebegin', avisoDeErro(e));
      }
    });
  }

  async function escolherPlanilha(evento) {
    const previa = $('#previa-csv');
    const arquivo = evento.target.files[0];
    evento.target.value = '';
    if (!arquivo) return;
    previa.innerHTML = '<p>Lendo a planilha…</p>';
    try {
      const csv = await lerTexto(arquivo);
      const p = await api('planilha/previa', {}, { corpo: csv });
      const gravar = async (modo) => {
        const r = await api('planilha/gravar', {}, { corpo: JSON.stringify({ csv, modo }) });
        previa.innerHTML = aviso('success', `${contar(r.gravadas, 'compra guardada', 'compras guardadas')}`, '<a href="#resumo">Ver o resumo</a>');
      };
      previa.innerHTML = `<div class="cc-stack">
        ${fatos([
    ['Compras na planilha', numeroBr.format(p.lidas), p.repetidas ? `${contar(p.repetidas, 'repetida', 'repetidas')}, que não entram` : ''],
    ['Valor', dinheiro(p.total)],
    ['Novas', numeroBr.format(p.novas), p.jaGuardadas ? `${numeroBr.format(p.jaGuardadas)} já estão guardadas` : ''],
  ])}
        ${p.avisos.length ? `<details class="cc-abrir"><summary>${contar(p.avisos.length, 'linha com problema', 'linhas com problema')}</summary><ul class="cc-lista">${p.avisos.slice(0, 200).map((a) => `<li>${esc(a)}</li>`).join('')}</ul></details>` : ''}
        ${p.novas ? `<div><button type="button" class="cc-btn cc-btn--principal" id="acrescentar">Guardar ${p.novas === 1 ? 'a compra nova' : `as ${numeroBr.format(p.novas)} compras novas`}</button></div>` : '<p>Tudo o que está na planilha já está guardado aqui.</p>'}
        ${p.jaGuardadas ? `<details class="cc-abrir"><summary>A planilha é a certa e quero trocar tudo</summary><div id="trocar-tudo"><p class="cc-antes">Apaga as ${numeroBr.format(p.jaGuardadas)} compras guardadas aqui e põe as da planilha no lugar.</p><button type="button" class="cc-btn cc-btn--perigo" id="trocar">Trocar tudo pela planilha</button></div></details>` : ''}
      </div>`;
      const acrescentar = $('#acrescentar');
      if (acrescentar) {
        acrescentar.addEventListener('click', async () => {
          acrescentar.disabled = true;
          try { await gravar('acrescentar'); } catch (e) { previa.innerHTML = avisoDeErro(e); }
        });
      }
      const trocar = $('#trocar');
      if (trocar) {
        trocar.addEventListener('click', () => perguntar(
          $('#trocar-tudo'),
          `Apagar as ${numeroBr.format(p.jaGuardadas)} compras guardadas e pôr as da planilha no lugar?`,
          'Trocar tudo',
          () => gravar('trocar'),
        ));
      }
    } catch (e) {
      previa.innerHTML = avisoDeErro(e);
    }
  }

  // ------------------------------------------------------------ navegação

  // Endereços das abas de antes, para links guardados continuarem abrindo.
  const antigos = {
    meses: 'gastos?por=mes',
    tipo: 'gastos?por=tipo',
    loja: 'gastos?por=loja',
    produtos: 'gastos?por=produto',
    'nf-tipo': 'gastos?por=tipo',
    procurar: 'notas',
  };

  async function abrir() {
    const [nome, resto = ''] = location.hash.slice(1).split('?');
    if (antigos[nome]) {
      location.replace(`#${antigos[nome]}`);
      return;
    }
    const parte = Object.hasOwn(partes, nome) ? nome : 'resumo';
    document.querySelectorAll('.cc-tabs-link').forEach((a) => {
      if (a.getAttribute('href') === `#${parte}`) a.setAttribute('aria-current', 'page');
      else a.removeAttribute('aria-current');
    });
    $('#filtro-periodo').hidden = parte === 'importar' || parte === 'conferir';
    vez += 1;
    const minha = vez;
    const atual = () => minha === vez;
    const demora = setTimeout(() => {
      if (atual() && !conteudo.childElementCount) mostrar('<p class="cc-subtext">Abrindo as compras…</p>');
    }, 400);
    try {
      await partes[parte](new URLSearchParams(resto), atual);
    } catch (e) {
      if (atual()) mostrar(avisoDeErro(e));
    } finally {
      clearTimeout(demora);
    }
  }

  function mudouPeriodo() {
    const datas = seletor.value === 'datas';
    document.querySelectorAll('[data-datas]').forEach((el) => { el.hidden = !datas; });
    if (datas && !($('#inicio').value && $('#fim').value)) return;
    // Outro período começa da primeira página.
    const [nome, resto = ''] = location.hash.slice(1).split('?');
    const q = new URLSearchParams(resto);
    if (q.has('pagina')) {
      q.delete('pagina');
      location.replace(`#${nome}?${q}`);
      return;
    }
    abrir();
  }

  seletor.addEventListener('change', mudouPeriodo);
  $('#inicio').addEventListener('change', mudouPeriodo);
  $('#fim').addEventListener('change', mudouPeriodo);
  addEventListener('hashchange', abrir);
  montarPeriodos().catch(() => {}).finally(abrir);
}());
