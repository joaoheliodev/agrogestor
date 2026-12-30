// Bateria do painel do computador num navegador de verdade: menu lateral,
// calculadora da Nova aplicação, rascunho que volta depois de erro, estoque,
// impressão, cadastros, troca de PIN e a proteção contra página de outro site.
//
// Como rodar (precisa de Node 18+ e Playwright):
//   1. num terminal:  dart run bin/painel.dart --exemplo
//   2. noutro:        node test/navegador/painel_no_navegador.mjs
// Opcional: PAINEL=http://127.0.0.1:8080  TELAS=pasta/para/capturas
//
// O painel precisa estar recém-aberto com --exemplo (memória limpa): os
// testes contam os lançamentos que chegam do celular.
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';

const { chromium } = createRequire(import.meta.url)('playwright');

const PAINEL = process.env.PAINEL || 'http://127.0.0.1:8080';
const TELAS = process.env.TELAS || '';
if (TELAS) mkdirSync(TELAS, { recursive: true });

// O dia no fuso da fazenda, como o sistema conta. Pelo relógio UTC, das 21h à
// meia-noite de Brasília já seria amanhã.
const HOJE = new Date().toLocaleDateString('sv-SE', { timeZone: 'America/Sao_Paulo' });

let passou = 0;
const falhas = [];
async function caso(nome, fn) {
  try {
    await fn();
    passou++;
    console.log('  ok   ' + nome);
  } catch (e) {
    falhas.push(nome);
    console.log('  FALHOU ' + nome + '\n         ' + String(e.message || e).split('\n')[0]);
  }
}
function igual(atual, esperado, msg) {
  if (JSON.stringify(atual) !== JSON.stringify(esperado)) {
    throw new Error((msg || 'diferente') + ': veio ' + JSON.stringify(atual) + ', esperava ' + JSON.stringify(esperado));
  }
}
function verdade(v, msg) { if (!v) throw new Error(msg || 'esperava verdadeiro'); }
async function foto(pagina, nome) {
  if (TELAS) await pagina.screenshot({ path: `${TELAS}/${nome}.png`, fullPage: true });
}

const navegador = await chromium.launch();
const errosJs = [];
const ctx = await navegador.newContext({ viewport: { width: 1366, height: 900 }, deviceScaleFactor: TELAS ? 2 : 1 });
const pa = await ctx.newPage();
pa.setDefaultTimeout(8000);
pa.on('pageerror', (e) => errosJs.push(e.message));
pa.on('dialog', (d) => { errosJs.push('abriu janela ' + d.message()); d.dismiss(); });

// Entra como o trabalhador de teste no /campo montado no painel e sai. Com
// [enviar], manda um lançamento antes de sair e devolve o status do envio;
// sem, devolve 'entrou'. Se o PIN não serve, devolve 'entrar:<status>'.
async function comoTrabalhador(pin, enviar = false) {
  return pa.evaluate(async ([segredo, mandar, hoje]) => {
    const json = { 'Content-Type': 'application/json' };
    const pessoas = await (await fetch('/campo/api/pessoas')).json();
    const t = pessoas.find((p) => p.papel === 'trabalhador');
    const e = await fetch('/campo/api/entrar', { method: 'POST', headers: json, body: JSON.stringify({ usuarioId: t.id, segredo }) });
    if (e.status !== 200) return 'entrar:' + e.status;
    try {
      if (!mandar) return 'entrou';
      const cad = await (await fetch('/campo/api/cadastro')).json();
      const tal = cad.talhoes[0];
      const r = await fetch('/campo/api/lancamentos', {
        method: 'POST', headers: json, body: JSON.stringify({
          codigo: 'painel-navegador-0001', data: hoje,
          areaId: tal.areaId, talhaoIds: [tal.id], operacaoId: cad.operacoes[0].id,
          aplicadorIds: [cad.aplicadores[0].id], itens: [{ insumoId: cad.insumos[0].id, quantidade: 2, unidade: 'L' }],
        }),
      });
      return r.status;
    } finally {
      await fetch('/campo/api/sair', { method: 'POST', headers: json, body: '{}' });
    }
  }, [pin, enviar, HOJE]);
}

console.log('\nPAINEL: menu lateral');

await caso('o menu fica à esquerda, de alto a baixo, com todas as telas', async () => {
  await pa.goto(PAINEL + '/?aba=estoque');
  const m = await pa.evaluate(() => {
    const r = document.querySelector('#menu-painel').getBoundingClientRect();
    const c = document.querySelector('#main-content').getBoundingClientRect();
    return {
      esquerda: r.left === 0 && r.top === 0,
      altura: Math.round(r.height) === innerHeight,
      aoLado: c.left >= r.right - 1,
      telas: [...document.querySelectorAll('#menu-painel li a')].map((a) => a.firstChild.textContent.trim()),
      atual: document.querySelector('#menu-painel [aria-current=page]').textContent.trim(),
      botao: getComputedStyle(document.querySelector('#btn-menu')).display !== 'none'
        && document.querySelector('.cc-topo').getClientRects().length > 0,
    };
  });
  igual([m.esquerda, m.altura, m.aoLado, m.botao], [true, true, true, false], 'posição');
  igual(m.telas, ['Início', 'Aprovações', 'Nova aplicação', 'Serviços', 'Colheita', 'Histórico',
    'Estoque', 'Compras e notas', 'Talhão e safra', 'Preço', 'Desperdício', 'Gastos', 'Cadastros', 'Equipe',
    'Correções', 'Parâmetros', 'Cópia dos dados', 'Ajuda'], 'telas');
  igual(m.atual, 'Estoque', 'tela atual');
});

// O menu como a pessoa vê: as linhas à vista, os grupos abertos e a tela marcada.
const lerMenu = (pagina) => pagina.evaluate(() => {
  const nomes = (seletor) => [...document.querySelectorAll('#menu-painel ' + seletor)]
    .filter((el) => el.checkVisibility()).map((el) => el.firstChild.textContent.trim());
  return { linhas: nomes(':is(li a, summary)'), abertos: nomes('[open] > summary'), atual: nomes('[aria-current=page]') };
});
const grupoDoMenu = (pagina, nome) => pagina.locator('#menu-painel summary', { hasText: nome });

await caso('o menu chega curto: no Início os grupos vêm fechados', async () => {
  await pa.goto(PAINEL + '/');
  igual(await lerMenu(pa), {
    linhas: ['Início', 'Aprovações', 'Campo', 'Galpão', 'Relatórios', 'Gastos', 'Ajustes', 'Ajuda'],
    abertos: [],
    atual: ['Início'],
  });
});

await caso('clique por clique: toda tela abre pelo menu e chega com só o grupo dela aberto', async () => {
  const telas = await pa.evaluate(() => [...document.querySelectorAll('#menu-painel li a')].map((a) => ({
    nome: a.textContent.trim(),
    endereco: a.getAttribute('href'),
    grupo: a.closest('details')?.querySelector('summary').textContent.trim(),
  })));
  igual(telas.length, 18, 'telas no menu');
  for (const { nome, endereco, grupo } of telas) {
    await pa.goto(PAINEL + '/');
    if (grupo) await grupoDoMenu(pa, grupo).click();
    await Promise.all([pa.waitForNavigation(), pa.click(`#menu-painel a[href="${endereco}"]`)]);
    verdade(pa.url().endsWith(endereco), `${nome} abriu ${pa.url()}`);
    const menu = await lerMenu(pa);
    igual([menu.atual, menu.abertos], [[nome], grupo ? [grupo] : []], nome);
    verdade(await pa.locator('h1').isVisible(), nome + ' sem título');
  }
});

await caso('a linha inteira do grupo se clica: na ponta, no nome e na seta', async () => {
  await pa.goto(PAINEL + '/');
  for (const nome of ['Campo', 'Galpão', 'Relatórios', 'Ajustes']) {
    const linha = grupoDoMenu(pa, nome);
    const { width, height } = await linha.boundingBox();
    let aberto = false;
    for (const [x, y] of [[2, height / 2], [30, height / 2], [width / 2, 2], [width / 2, height - 2], [width - 19, height / 2], [width - 2, height / 2]]) {
      await linha.click({ position: { x, y } });
      aberto = !aberto;
      igual((await lerMenu(pa)).abertos, aberto ? [nome] : [], `${nome}, clique em ${Math.round(x)},${Math.round(y)}`);
    }
  }
});

await caso('quem dá dois cliques por costume abre o grupo, e o segundo clique não cai em outra linha', async () => {
  await pa.setViewportSize({ width: 1366, height: 500 });
  await pa.goto(PAINEL + '/?aba=aplicar');
  // Com o Campo aberto numa janela baixa, abrir Ajustes faz o menu andar.
  await grupoDoMenu(pa, 'Ajustes').dblclick({ delay: 60 });
  await pa.waitForFunction(() => document.querySelector('.cc-menu__rolagem').scrollTop > 0);
  igual((await lerMenu(pa)).abertos, ['Campo', 'Ajustes']);
  verdade(pa.url().endsWith('?aba=aplicar'), 'o segundo clique abriu ' + pa.url());
  await pa.setViewportSize({ width: 1366, height: 900 });
});

await caso('dois cliques numa tela do menu: a tela nova chega no meio, e o segundo clique não abre outra', async () => {
  // Na tela nova o Relatórios chega fechado, e as linhas de Ajustes sobem.
  await pa.goto(PAINEL + '/?aba=consumo');
  await grupoDoMenu(pa, 'Ajustes').click();
  const { x, y, height } = await pa.locator('#menu-painel a[href="/?aba=equipe"]').boundingBox();
  await pa.mouse.click(x + 60, y + height / 2);
  await pa.waitForURL('**/?aba=equipe');
  const embaixo = await pa.evaluate(([a, b]) => document.elementFromPoint(a, b).textContent.trim(), [x + 60, y + height / 2]);
  verdade(embaixo !== 'Equipe', 'as linhas não andaram, e o teste não prova nada');
  await pa.mouse.down({ clickCount: 2 });
  await pa.mouse.up({ clickCount: 2 });
  await pa.waitForTimeout(300);
  igual((await lerMenu(pa)).atual, ['Equipe'], 'o segundo clique caiu em ' + embaixo);
  await pa.mouse.click(x + 60, y + height / 2);
  await pa.waitForURL((u) => !u.href.endsWith('?aba=equipe'));
});

await caso('abrir um grupo não fecha o outro, e fechar o da tela atual não perde onde está', async () => {
  await pa.goto(PAINEL + '/?aba=estoque');
  await grupoDoMenu(pa, 'Relatórios').click();
  igual((await lerMenu(pa)).abertos, ['Galpão', 'Relatórios']);
  await grupoDoMenu(pa, 'Galpão').click();
  await pa.mouse.move(700, 400);
  const menu = await lerMenu(pa);
  igual([menu.abertos, menu.atual], [['Relatórios'], []], 'depois de fechar o Galpão');
  const fundo = (nome) => grupoDoMenu(pa, nome).evaluate((el) => getComputedStyle(el).backgroundColor);
  verdade(await fundo('Galpão') !== await fundo('Campo'), 'Galpão fechado não ficou marcado');
});

await caso('pelo teclado: Enter abre o grupo, e o Tab pula o que está fechado', async () => {
  await pa.goto(PAINEL + '/');
  const comFoco = () => pa.evaluate(() => document.activeElement.textContent.trim());
  await pa.focus('#menu-painel a[href="/?aba=aprovacoes"]');
  await pa.keyboard.press('Tab');
  await pa.keyboard.press('Tab');
  igual(await comFoco(), 'Galpão', 'dois Tabs depois de Aprovações');
  await pa.keyboard.press('Enter');
  await pa.keyboard.press('Tab');
  igual(await comFoco(), 'Estoque', 'Tab com o Galpão aberto');
  await Promise.all([pa.waitForNavigation(), pa.keyboard.press('Enter')]);
  igual((await lerMenu(pa)).atual, ['Estoque']);
});

await caso('num notebook de 1366 x 768 o menu cabe sem rolar; com tudo aberto, rola até o grupo aberto', async () => {
  await pa.setViewportSize({ width: 1366, height: 625 });
  const sobra = () => pa.evaluate(() => {
    const rolagem = document.querySelector('.cc-menu__rolagem');
    return rolagem.scrollHeight - rolagem.clientHeight;
  });
  for (const aba of ['inicio', 'aplicar', 'estoque', 'consumo', 'cadastros']) {
    await pa.goto(PAINEL + '/?aba=' + aba);
    igual(await sobra(), 0, `rola em ${aba}`);
  }
  await pa.goto(PAINEL + '/');
  for (const nome of ['Campo', 'Galpão', 'Relatórios', 'Ajustes']) await grupoDoMenu(pa, nome).click();
  verdade(await sobra() > 0, 'com tudo aberto era para rolar');
  await pa.waitForFunction(() => {
    const ultima = document.querySelector('#menu-painel a[href="/?aba=copia"]').getBoundingClientRect();
    return ultima.bottom <= document.querySelector('.cc-menu__rolagem').getBoundingClientRect().bottom;
  });
  igual(await pa.evaluate(() => scrollY), 0, 'a página rolou junto com o menu');
  await pa.setViewportSize({ width: 1366, height: 900 });
});

await caso('sem lançamento do celular: nada de número no menu', async () => {
  igual(await pa.locator('.cc-menu__conta').count(), 0);
});

await caso('lançamento do celular esperando: número no menu e aviso no Início', async () => {
  igual(await comoTrabalhador('123456', true), 200, 'envio pelo celular');
  await pa.goto(PAINEL + '/?aba=aplicar');
  igual(await pa.locator('#menu-painel .cc-menu__conta').innerText(), '1', 'número');
  await pa.goto(PAINEL + '/');
  await pa.click('text=Conferir anotações');
  verdade(/aba=aprovacoes/.test(pa.url()), pa.url());
});

console.log('\nPAINEL: Nova aplicação');

async function prepararAplicar() {
  await pa.goto(PAINEL + '/?aba=aplicar');
  await pa.selectOption('#filtro_area_aplicar', { label: 'Sede' });
  await pa.locator('input[name=talhao_ids][data-talhao-ha="2.8"]').check(); // Chico1
}
// A conta em uma linha: "Área 2,8 ha Calda 28 L ...".
const previa = async () => (await pa.innerText('#previa_calculo_aplicar')).replace(/\s+/g, ' ').trim();

await caso('calculadora: líquido em L/ha mostra calda, viagens e o que sai do galpão', async () => {
  await prepararAplicar();
  await pa.fill('#calda_total', '28');
  igual(await pa.innerText('#por_ha_calda_total'), 'Dá 10 L/ha nos 2,8 ha marcados.');
  await pa.selectOption('#unidade', 'L/ha');
  await pa.fill('#dose_prevista', '0,5');
  const t = await previa();
  igual(t, 'Área 2,8 ha Calda 28 L Viagens 1 de 70 L Vai sair do galpão 1,4 L');
  await foto(pa, 'painel-calculadora');
});

await caso('calculadora: "1.000" é mil, como o servidor lê', async () => {
  await pa.fill('#calda_total', '1.000');
  verdade(/Calda 1\.000 L/.test(await previa()), await previa());
  await pa.fill('#calda_total', 'dez');
  verdade(await pa.locator('#previa_calculo_aplicar').isHidden(), 'mostrou conta com calda inválida');
  verdade(await pa.locator('#previa_vazia').isVisible(), 'não disse o que falta preencher');
  await pa.fill('#calda_total', '28');
});

await caso('calculadora: sólido não tem calda e conta viagens por kg', async () => {
  await pa.selectOption('#unidade', 'kg/ha');
  await pa.fill('#dose_prevista', '100');
  const t = await previa();
  verdade(!/Calda/.test(t), 'mostrou calda para sólido: ' + t);
  verdade(/280 kg/.test(t) && /Viagens 4 de 70 kg/.test(t), t);
  verdade(await pa.locator('#calda_total').isHidden(), 'pediu calda para o adubo');
  igual(await pa.locator('form[action="/acao/aplicar"]').evaluate((f) => f.checkValidity()), true, 'o campo escondido não deixa salvar');
  await pa.selectOption('#unidade', 'L/ha');
  igual([await pa.locator('#calda_total').isVisible(), await pa.inputValue('#calda_total')], [true, '28'], 'a calda não voltou');
});

await caso('talhões de duas áreas na mesma aplicação', async () => {
  await pa.goto(PAINEL + '/?aba=cadastros&ver=areas');
  await pa.fill('#c_area_nome', 'Várzea');
  await Promise.all([pa.waitForNavigation(), pa.click('button:text-is("Cadastrar área")')]);
  await pa.goto(PAINEL + '/?aba=cadastros&ver=talhoes');
  await pa.selectOption('#c_tal_area', { label: 'Várzea' });
  await pa.fill('#c_tal_nome', 'Brejo');
  await pa.fill('#c_tal_ha', '3,2');
  await Promise.all([pa.waitForNavigation(), pa.click('button:text-is("Cadastrar talhão")')]);
  await prepararAplicar();
  await pa.selectOption('#filtro_area_aplicar', { label: 'Várzea' });
  igual(await pa.locator('input[name=talhao_ids]:visible').count(), 1, 'talhões à vista');
  await pa.locator('input[name=talhao_ids]:visible').check();
  igual(await pa.innerText('#resumo_talhoes_aplicar'), '2 talhões, 6 ha. Sede: Chico1; Várzea: Brejo');
  await pa.fill('#calda_total', '600');
  igual(await pa.innerText('#por_ha_calda_total'), 'Dá 100 L/ha nos 6 ha marcados.');
  // Dose por 100 litros: 600 L levam 1,2 L.
  await pa.selectOption('#unidade', 'L/100L');
  await pa.fill('#dose_prevista', '0,2');
  verdade(/Vai sair do galpão 1,2 L/.test(await previa()), await previa());
  await foto(pa, 'painel-duas-areas');
});

await caso('"Marcar todos desta área" marca e desmarca', async () => {
  await prepararAplicar();
  const grupo = pa.locator('[data-area-group]:not([hidden])');
  const botao = grupo.locator('button');
  await botao.click();
  const n = await grupo.locator('input[name=talhao_ids]').count();
  igual(await grupo.locator('input[name=talhao_ids]:checked').count(), n, 'todos marcados');
  igual(await botao.innerText(), 'Desmarcar todos');
  await botao.click();
  igual(await grupo.locator('input[name=talhao_ids]:checked').count(), 0, 'desmarcados');
});

await caso('erro ao salvar (calda absurda sem "Conferi") devolve o que foi digitado', async () => {
  await prepararAplicar();
  await pa.fill('#calda_total', '14.000');
  await pa.selectOption('#unidade', 'L/ha');
  await pa.fill('#dose_prevista', '0,5');
  await pa.fill('#observacao', 'aplicado de manhã');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/aplicar"] button[type=submit]')]);
  verdade(/erro=/.test(pa.url()), 'não voltou com erro: ' + pa.url());
  igual(await pa.locator('form[action="/acao/aplicar"] input[name=confirmado]').isChecked(), false, '"Conferi" já veio marcado');
  igual(await pa.inputValue('#calda_total'), '14.000', 'calda');
  igual(await pa.inputValue('#observacao'), 'aplicado de manhã', 'observação');
  igual(await pa.locator('input[name=talhao_ids]:checked').count(), 1, 'talhão');
  igual(await pa.inputValue('#filtro_area_aplicar'), await pa.locator('#filtro_area_aplicar option', { hasText: 'Sede' }).getAttribute('value'), 'área');
});

await caso('marcando "Conferi" a mesma aplicação grava e o rascunho some', async () => {
  await pa.check('form[action="/acao/aplicar"] input[name=confirmado]');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/aplicar"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), 'não gravou: ' + decodeURIComponent(pa.url()));
  await pa.goto(PAINEL + '/?aba=aplicar');
  igual(await pa.inputValue('#observacao'), '', 'rascunho voltou depois de gravar');
  igual(await pa.locator('input[name=confirmado]').count(), 0, '"Conferi" apareceu sem motivo');
});

console.log('\nPAINEL: estoque, histórico e impressão');

await caso('estoque: busca sem acento e "Anotar entrada" preenche o formulário', async () => {
  await pa.goto(PAINEL + '/?aba=estoque');
  const linhas = await pa.locator('#tabela_estoque tbody tr').count();
  verdade(linhas >= 1, 'estoque vazio');
  await pa.fill('#filtro_texto_estoque', 'BORO');
  const visiveis = pa.locator('#tabela_estoque tbody tr:not([hidden])');
  verdade(await visiveis.count() >= 1, 'não achou Boro');
  const botao = visiveis.locator('[data-preencher-estoque-id]').first();
  await botao.click();
  igual(await pa.inputValue('#est_insumo'), await botao.getAttribute('data-preencher-estoque-id'), 'produto');
  await pa.fill('#filtro_texto_estoque', 'nada disso');
  verdade(await pa.locator('[data-sem-resultado=tabela_estoque]').isVisible(), 'sem frase de nada encontrado');
});

const contar = async (produto) => {
  await pa.goto(PAINEL + '/?aba=estoque');
  await pa.locator('#tabela_estoque tbody tr', { hasText: produto }).getByText('Contar', { exact: true }).click();
  await pa.waitForSelector('form[data-contagem]');
};
const mandar = async (texto) => {
  await Promise.all([pa.waitForNavigation(), pa.click(`button[type=submit]:text-is("${texto}")`)]);
  return decodeURIComponent(pa.url()).replaceAll('+', ' ');
};

await caso('contar: a diferença aparece enquanto escreve e o saldo muda', async () => {
  await pa.goto(PAINEL + '/?aba=estoque');
  await pa.selectOption('#est_insumo', { label: 'Boro Super (Fertilizante)' });
  await pa.fill('#est_qtd', '42');
  verdade(/ok=/.test(await mandar('Anotar entrada')), 'a entrada não gravou: ' + pa.url());

  await contar('Boro Super');
  igual(await pa.locator('#cont_insumo option:checked').innerText(), 'Boro Super (Fertilizante)');
  igual(await pa.locator('[data-previa]:visible').count(), 0, 'avisou antes de escrever');
  const previa = pa.locator('[data-previa]:visible');
  for (const [quanto, titulo] of [['37,5', 'Faltam 4,5 L'], ['42', 'A conta bateu'], ['50', 'Tem 8 L a mais'], ['x', 'Confira antes de guardar'], ['37,5', 'Faltam 4,5 L']]) {
    await pa.fill('#cont_qtd', quanto);
    await previa.getByText(titulo, { exact: true }).waitFor();
    igual(await previa.count(), 1, 'avisos ao escrever ' + quanto);
  }
  await foto(pa, 'contar');
  await pa.fill('#cont_qtd', '');
  await previa.waitFor({ state: 'hidden' });

  await pa.fill('#cont_qtd', '37,5');
  const url = await mandar('Guardar a contagem');
  verdade(url.includes('Contagem de Boro Super guardada. Faltavam 4,5 L, e o saldo agora é 37,5 L.'), url);
  const linha = await pa.locator('#tabela_estoque tbody tr', { hasText: 'Boro Super' }).innerText();
  verdade(/37,5 L\s+contado em/.test(linha), linha);
  await foto(pa, 'estoque-contado');
});

await caso('contar: número fora do comum volta escrito e pede "Conferi"', async () => {
  await contar('Boro Super');
  await pa.fill('#cont_qtd', '375');
  verdade(/erro=/.test(await mandar('Guardar a contagem')), 'guardou sem perguntar');
  igual(await pa.inputValue('#cont_qtd'), '375', 'o que foi escrito');
  igual(await pa.locator('form[data-contagem] input[name=confirmado]').isChecked(), false, '"Conferi" já veio marcado');
  await foto(pa, 'contar-conferi');
});

await caso('contar: o que faltou vai para o Desperdício, e desfazer tira', async () => {
  await pa.goto(PAINEL + '/?aba=desperdicio');
  const falta = pa.locator('tr', { hasText: 'Boro Super' }).filter({ hasText: '4,5 L' });
  verdade(await falta.count() >= 1, 'a falta não está no Desperdício');
  await foto(pa, 'desperdicio-contagem');
  await contar('Boro Super');
  await pa.click('summary:has-text("Desfazer")');
  await foto(pa, 'contagem-desfazer');
  verdade(/desfeita/.test(await mandar('Desfazer a contagem')), pa.url());
  await pa.goto(PAINEL + '/?aba=estoque');
  const linha = await pa.locator('#tabela_estoque tbody tr', { hasText: 'Boro Super' }).innerText();
  verdade(/42 L/.test(linha) && !/contado/.test(linha), linha);
  await pa.goto(PAINEL + '/?aba=desperdicio');
  igual(await falta.count(), 0, 'a falta continuou no Desperdício');
});

await caso('impressão esconde menu, formulários, botões e a coluna de ação', async () => {
  await pa.goto(PAINEL + '/?aba=estoque');
  await pa.emulateMedia({ media: 'print' });
  try {
    const escondidos = await pa.evaluate(() => ['#menu-painel', '.cc-topo', '#secao_entrada_galpao', '[data-imprimir-pagina]', '#tabela_estoque th.cc-no-print']
      .map((s) => document.querySelector(s).getClientRects().length === 0));
    igual(escondidos, [true, true, true, true, true]);
    verdade(await pa.locator('.cc-impresso').isVisible(), 'a folha impressa saiu sem o nome do sistema');
  } finally {
    await pa.emulateMedia({ media: 'screen' });
  }
});

await caso('histórico mostra a aplicação e a última alteração no sistema', async () => {
  await pa.goto(PAINEL + '/?aba=historico');
  verdade(await pa.locator('text=Últimas alterações registradas no sistema').count() === 1, 'título da auditoria');
  const hoje = HOJE.split('-').reverse().join('/');
  const linha = pa.locator('tr[id^="app-"]', { hasText: hoje });
  verdade(await linha.count() === 1, 'a aplicação de hoje não está no histórico');
  verdade((await linha.innerText()).includes('Chico1'), await linha.innerText());
});

console.log('\nPAINEL: cadastros e aprovações');

await caso('cadastros: lista do que já existe; troca de PIN em Equipe', async () => {
  await pa.goto(PAINEL + '/?aba=cadastros&ver=produtos');
  verdade(await pa.locator('#tabela_cadastro tr', { hasText: 'Boro Super' }).count() === 1, 'lista de produtos');
  await pa.goto(PAINEL + '/?aba=equipe');
  await pa.click('text=Trocar PIN');
  await pa.fill('form[action="/acao/trocar-pin-trabalhador"] input[name=pin]', '135790');
  await Promise.all([pa.waitForNavigation(), pa.click('text=Salvar PIN')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  igual(await comoTrabalhador('135790'), 'entrou', 'PIN novo');
  igual(await comoTrabalhador('123456'), 'entrar:401', 'PIN velho');
});

await caso('página de outro site não troca PIN nem grava pelo painel', async () => {
  const ctxOutro = await navegador.newContext();
  const outro = await ctxOutro.newPage();
  await outro.goto('data:text/html,<form id=f method=post action="' + PAINEL +
    '/acao/trocar-pin-trabalhador"><input name=usuario_id value=1><input name=pin value=111111></form>' +
    '<script>document.getElementById("f").submit()</script>');
  await outro.waitForTimeout(1500);
  await ctxOutro.close();
  igual(await comoTrabalhador('111111'), 'entrar:401', 'outro site trocou o PIN');
  igual(await comoTrabalhador('135790'), 'entrou', 'PIN de antes');
});

await caso('aprovação no painel: corrigir fica fechado e o motivo pronto preenche', async () => {
  await pa.goto(PAINEL + '/?aba=aprovacoes');
  const servico = pa.locator('select[name=operacao_id]').first();
  igual(await servico.isVisible(), false, 'o formulário de corrigir já veio aberto');
  await pa.click('text=Corrigir antes de aprovar');
  igual(await servico.isVisible(), true, 'sem escolha do serviço');
  await pa.locator('.cc-recusar summary').first().click();
  const chip = pa.locator('[data-motivo-rapido][data-alvo-motivo]').first();
  await chip.click();
  igual(await pa.inputValue('#' + await chip.getAttribute('data-alvo-motivo')), await chip.getAttribute('data-motivo-rapido'));
  await foto(pa, 'painel-aprovacoes');
});

await caso('compras abre no mesmo menu, com o período e o botão de imprimir', async () => {
  await pa.goto(PAINEL + '/compras/');
  await pa.waitForSelector('[data-imprimir-pagina]');
  igual((await pa.innerText('#menu-painel [aria-current=page]')).trim(), 'Compras e notas');
  verdade(await pa.locator('#periodo').isVisible(), 'sem a escolha do período');
});

console.log('\nPAINEL: Gastos, Correções e Parâmetros (desktop)');

await caso('gastos: um gasto pago em cheque espera em Cheques até cair na conta', async () => {
  await pa.goto(PAINEL + '/?aba=despesas');
  igual((await pa.innerText('.cc-tabs-bar [aria-current=page]')).trim(), 'Lançar gasto', 'Gastos não abriu em lançar');
  await pa.fill('#lg_descricao', 'Conserto da bomba');
  await pa.fill('#lg_conta_nova', 'Manutenção de máquina');
  await pa.fill('#lg_valor', '1.200,00');
  await pa.fill('#lg_data', HOJE);
  verdade(!(await pa.locator('#lg_cheque').isVisible()), 'pediu o cheque antes de escolher cheque');
  await pa.check('input[name=forma][value=Cheque]');
  verdade(await pa.locator('#lg_cheque').isVisible(), 'campo do cheque não apareceu');
  await pa.fill('#lg_cheque', '000999');
  await pa.fill('#lg_banco', 'Banco do Brasil');
  await pa.fill('#lg_quem', 'Oficina Teste');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/gastos/lancar"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));

  await pa.goto(PAINEL + '/?aba=despesas&ver=cheques');
  const cheque = pa.locator('tr', { hasText: '000999' });
  verdade(/Conserto da bomba/.test(await cheque.innerText()), 'cheque sem o gasto que ele pagou');
  await foto(pa, 'painel-gastos');
  await Promise.all([pa.waitForNavigation(), cheque.locator('button', { hasText: 'Caiu' }).click()]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  verdade(await pa.locator('text=Nenhum cheque esperando').count() === 1, 'o cheque que caiu continuou esperando');

  for (const parte of ['resolver', 'extrato', 'banco', 'funcionarios', 'tipos']) {
    await pa.goto(PAINEL + `/?aba=despesas&ver=${parte}`);
    igual(await pa.locator('.cc-tabs-bar [aria-current=page]').count(), 1, `parte ${parte}`);
  }
});

await caso('correções: corrige área com prévia, bloqueia exclusão em uso e exclui livre', async () => {
  await pa.goto(PAINEL + '/?aba=correcoes&tipo=area');
  await pa.locator('#tabela_correcoes a', { hasText: 'Corrigir' }).first().click();
  await pa.fill('#cor_nome', 'Sede Atualizada');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/correcoes/previa"] button[type=submit]')]);
  verdade(await pa.locator('h2:has-text("O que vai mudar")').isVisible(), 'sem tela de prévia');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/correcoes/confirmar"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  verdade(await pa.locator('text=Sede Atualizada').count() >= 1, 'nome não atualizou');

  await pa.goto(PAINEL + '/?aba=correcoes&tipo=area');
  await pa.locator('#tabela_correcoes tr', { hasText: 'Sede Atualizada' }).locator('a', { hasText: 'Excluir' }).click();
  verdade(await pa.locator('text=Não dá para excluir agora').count() === 1, 'área em uso liberou exclusão');
  igual(await pa.locator('form[action="/acao/correcoes/excluir"]').count(), 0, 'mostrou botão excluir para item em uso');

  // Excluir talhão livre (Chico2 não tem aplicação).
  await pa.goto(PAINEL + '/?aba=correcoes&tipo=talhao');
  await foto(pa, 'painel-correcoes');
  await pa.locator('#tabela_correcoes tr', { hasText: 'Chico2' }).locator('a', { hasText: 'Excluir' }).click();
  verdade(await pa.locator('text=Excluir de vez?').count() === 1, 'excluiu sem perguntar');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/correcoes/excluir"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  await pa.goto(PAINEL + '/?aba=correcoes&tipo=talhao');
  igual(await pa.locator('#tabela_correcoes tr', { hasText: 'Chico2' }).count(), 0, 'o talhão excluído continua na lista');
});

await caso('parâmetros: salva novos valores e persiste ao recarregar', async () => {
  await pa.goto(PAINEL + '/?aba=parametros');
  await pa.fill('#par_tolerancia', '15');
  await pa.fill('#par_chuva', '4,5');
  await pa.fill('#par_fator', '0,92');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/parametros/salvar"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  igual(await pa.inputValue('#par_tolerancia'), '15', 'tolerância');
  igual(await pa.inputValue('#par_chuva'), '4,5', 'chuva');
  igual(await pa.inputValue('#par_fator'), '0,92', 'fator');
  await foto(pa, 'painel-parametros');
});

console.log('\nPAINEL: serviços, cadastros e equipe');

await caso('serviço sem produto: envia pelo celular, aprova sem calda, aparece em Serviços e no CSV', async () => {
  // Envia uma Desbrota (3.400 plantas em Chico1, que tem 8.400 = 40%) pelo celular.
  const statusEnvio = await pa.evaluate(async (hoje) => {
    const json = { 'Content-Type': 'application/json' };
    const usuarios = await (await fetch('/campo/api/pessoas')).json();
    const t = usuarios.find((p) => p.papel === 'trabalhador');
    const e = await fetch('/campo/api/entrar', {
      method: 'POST', headers: json, body: JSON.stringify({ usuarioId: t.id, segredo: '135790' }),
    });
    if (e.status !== 200) return 'entrar:' + e.status;
    try {
      const cad = await (await fetch('/campo/api/cadastro')).json();
      const desbrota = cad.operacoes.find((o) => o.nome === 'Desbrota');
      const chico1 = cad.talhoes.find((x) => x.nome === 'Chico1');
      const fulano = cad.pessoas[0];
      const r = await fetch('/campo/api/lancamentos', {
        method: 'POST', headers: json, body: JSON.stringify({
          codigo: 'painel-navegador-servico-0001',
          data: hoje,
          areaId: chico1.areaId,
          talhaoIds: [chico1.id],
          operacaoId: desbrota.id,
          pessoas: [{ pessoaId: fulano.id, quantidade: 3400 }],
          itens: [],
          aplicadorIds: [],
        }),
      });
      return r.status;
    } finally {
      await fetch('/campo/api/sair', { method: 'POST', headers: json, body: '{}' });
    }
  }, HOJE);
  igual(statusEnvio, 200, 'envio da desbrota pelo celular');

  // Aprova no painel sem calda (botão "Aprovar serviço").
  await pa.goto(PAINEL + '/?aba=aprovacoes');
  const cartaoDesbrota = pa.locator('article.cc-campo-card', { has: pa.locator('h2', { hasText: 'Desbrota' }) });
  igual(await cartaoDesbrota.locator('input[name=calda_total]').count(), 0, 'mostrou campo de calda para serviço sem produto');
  await Promise.all([pa.waitForNavigation(), cartaoDesbrota.locator('button:has-text("Aprovar serviço")').click()]);
  verdade(/Servi%C3%A7o|Serviço/.test(pa.url()) || /ok=/.test(pa.url()), decodeURIComponent(pa.url()));

  // Aba Serviços mostra filtros, andamento por talhão (40%) e CSV com ";".
  await pa.goto(PAINEL + '/?aba=servicos');
  igual(await pa.innerText('h1'), 'Serviços');
  await pa.click('summary:has-text("Outro período, serviço, talhão ou pessoa")');
  await pa.selectOption('#srv_categoria', 'Tratos culturais');
  await Promise.all([pa.waitForNavigation(), pa.click('#form-filtro-servicos button[type=submit]')]);
  const corpoServ = await pa.innerText('.cc-main');
  verdade(corpoServ.includes('3.400 de 8.400 plantas, 40%'), 'sem o andamento de 40%: ' + corpoServ.slice(0, 400));

  const hrefCsv = await pa.locator('a:has-text("Baixar planilha")').getAttribute('href');
  verdade(hrefCsv && hrefCsv.startsWith('/exportar/servicos.csv'), 'link CSV inválido: ' + hrefCsv);
  const csvTexto = await pa.evaluate(async (url) => (await fetch(url)).text(), hrefCsv);
  verdade(csvTexto.includes('Dia;Serviço;Categoria;'), 'CSV sem separador ;');
  verdade(csvTexto.includes('3.400'), 'CSV sem total brasileiro 3.400');
  await foto(pa, 'painel-servicos');
});

await caso('cadastros: cadastra tipo de serviço sem produto, desativa e reativa', async () => {
  await pa.goto(PAINEL + '/?aba=cadastros&ver=servicos');
  await pa.fill('#c_op_desc', 'Desbrota Teste');
  await pa.selectOption('#c_op_categoria', 'Tratos culturais');
  await pa.uncheck('#c_op_usa_insumo');
  await pa.selectOption('#c_op_equipamento', 'nao');
  await pa.selectOption('#c_op_unidade', 'plantas');
  await Promise.all([pa.waitForNavigation(), pa.click('#form-cadastro-operacao button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));

  const linha = pa.locator('#sec-cad-operacoes tr', { hasText: 'Desbrota Teste' });
  verdade(await linha.count() === 1, 'Desbrota Teste não apareceu na lista');
  verdade((await linha.innerText()).includes('Não'), 'a lista não diz que o serviço não usa produto');
  await Promise.all([pa.waitForNavigation(), linha.locator('button:has-text("Desativar")').click()]);
  igual(await linha.count(), 0, 'o desativado continua na lista principal');

  await pa.click('#sec-cad-operacoes details.cc-abrir summary');
  const guardado = pa.locator('#sec-cad-operacoes details.cc-abrir li', { hasText: 'Desbrota Teste' });
  await Promise.all([pa.waitForNavigation(), guardado.locator('button:has-text("Reativar")').click()]);
  igual(await linha.count(), 1, 'não reativou');
});

await caso('equipe: cadastra pessoa sem celular e desativa', async () => {
  await pa.goto(PAINEL + '/?aba=equipe&ver=pessoas');
  await pa.fill('#pe_nome', 'Beltrano Teste');
  await pa.selectOption('#pe_vinculo', 'diarista');
  await Promise.all([pa.waitForNavigation(), pa.click('#form-nova-pessoa button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));

  const linha = pa.locator('#sec-pessoas-equipe tr', { has: pa.getByRole('link', { name: 'Beltrano Teste', exact: true, includeHidden: true }) });
  verdade(await linha.count() === 1, 'Beltrano Teste não apareceu na lista');
  const texto = await linha.innerText();
  verdade(texto.includes('Diarista'), 'dados errados: ' + texto);
  await Promise.all([pa.waitForNavigation(), linha.locator('button:has-text("Desativar")').click()]);
  await pa.click('#sec-pessoas-equipe summary:has-text("desativad")');
  verdade((await linha.innerText()).includes('Reativar'), 'não desativou');
});

await caso('cadastros: cadastra talhão com quantidade de plantas (pés)', async () => {
  await pa.goto(PAINEL + '/?aba=cadastros&ver=talhoes');
  await pa.fill('#c_tal_nome', 'Talhão Plantas Teste');
  await pa.fill('#c_tal_ha', '2,5');
  await pa.fill('#c_tal_plantas', '7.500');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/cadastro-talhao"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  const linha = pa.locator('#tabela_cadastro tr', { hasText: 'Talhão Plantas Teste' });
  igual(await linha.count(), 1, 'talhão não apareceu');
  verdade((await linha.innerText()).includes('7.500'), 'plantas não exibidas');
});

console.log('\nPAINEL: celular 360x740 (todas as abas)');

await caso('Nova aplicação sem a medida: não salva, e o campo aparece abaixo da barra do topo', async () => {
  const ctxMob = await navegador.newContext({ viewport: { width: 360, height: 740 } });
  const mob = await ctxMob.newPage();
  mob.setDefaultTimeout(8000);
  await mob.goto(PAINEL + '/?aba=aplicar');
  igual(await mob.inputValue('#unidade'), '', 'a medida já veio escolhida');
  await mob.selectOption('#filtro_area_aplicar', { index: 1 });
  await mob.locator('input[name=talhao_ids]:visible').first().check();
  await mob.fill('#dose_prevista', '0,4');
  igual(await mob.locator('#previa_calculo_aplicar').isHidden(), true, 'fez a conta sem a medida');
  await mob.click('form[action="/acao/aplicar"] button[type=submit]');
  await mob.waitForFunction(() => document.activeElement.id === 'unidade');
  const [rotulo, barra] = await mob.evaluate(() => [
    document.querySelector('label[for=unidade]').getBoundingClientRect().top,
    document.querySelector('.cc-topo').getBoundingClientRect().bottom,
  ]);
  verdade(rotulo >= barra, `o campo ficou atrás da barra: ${rotulo} e ${barra}`);
  verdade(/aba=aplicar$/.test(mob.url()), 'saiu da tela: ' + mob.url());
  await ctxMob.close();
});

// O trator de 600 L e o drone de 70 L, nos 5,3 ha dos dois talhões que ficaram.
const parte = (nome, campo) => pa.locator(`[data-equipamento]:visible:has-text("${nome}") input`).nth(campo);
const somaDaDivisao = () => pa.innerText('[data-soma-da-divisao]');
async function doisEquipamentos() {
  await pa.goto(PAINEL + '/?aba=aplicar');
  await pa.selectOption('#filtro_area_aplicar', { index: 1 });
  for (const ha of ['2.8', '2.5']) await pa.locator(`input[name=talhao_ids][data-talhao-ha="${ha}"]`).check();
  await pa.selectOption('#unidade', 'L/ha');
  await pa.fill('#dose_prevista', '0,5');
  for (const nome of ['Trator Valtra', 'Drone DJI']) await pa.locator('label', { hasText: nome }).locator('input[name=aplicador_ids]').check();
}

await caso('dois equipamentos: cada um diz quanto fez, e o último se completa', async () => {
  await pa.goto(PAINEL + '/?aba=aplicar');
  igual(await pa.locator('[data-divisao]').count(), 0, 'dividiu com um equipamento só');
  await pa.goto(PAINEL + '/?aba=cadastros&ver=equipamentos');
  await pa.fill('#c_ap_mod', 'Valtra');
  await pa.fill('#c_ap_l', '600');
  await pa.fill('#c_ap_kg', '500');
  verdade(/ok=/.test(await mandar('Cadastrar equipamento')), pa.url());

  await doisEquipamentos();
  verdade(await pa.locator('#calda_total').isHidden(), 'a calda única continua lá');
  igual(await somaDaDivisao(), 'Os talhões marcados têm 5,3 ha.');
  await parte('Trator', 0).fill('4');
  igual(await parte('Drone', 0).inputValue(), '1,3', 'resto da área');
  await parte('Trator', 1).fill('800');
  verdade(await pa.locator('#previa_calculo_aplicar').isHidden(), 'fez a conta sem a calda do drone');
  await parte('Drone', 1).fill('13');
  igual(await somaDaDivisao(), 'Somam 5,3 ha, a área toda dos talhões marcados.');
  igual(await previa(), 'Área 5,3 ha Calda 813 L Viagens 3, somando todos Vai sair do galpão 2,65 L');
  igual(await pa.locator('[data-viagens]:visible').allInnerTexts(), ['1', '2'], 'viagens do drone e do trator');
  igual(await pa.locator('[data-por-ha]:visible').allInnerTexts(), ['10', '200'], 'por hectare');
  await foto(pa, 'painel-dois-equipamentos');

  await parte('Trator', 0).fill('3');
  igual(await parte('Drone', 0).inputValue(), '2,3', 'o resto depois de corrigir');
  await parte('Drone', 0).fill('3');
  igual(await somaDaDivisao(), 'Somam 6 ha: 0,7 ha a mais que a área dos talhões marcados.');
  await parte('Trator', 0).fill('');
  igual(await parte('Trator', 0).inputValue(), '', 'escreveu no campo em que a pessoa está');
  await parte('Trator', 0).blur();
  igual(await parte('Trator', 0).inputValue(), '2,3', 'não completou ao sair do campo');

  // Adubo não vai em calda.
  await pa.selectOption('#unidade', 'kg/ha');
  await pa.fill('#dose_prevista', '300');
  igual(await pa.locator('[data-divisao] input[type=text]:visible').count(), 2, 'pediu calda para o adubo');
  igual(await pa.locator('[data-viagens]:visible').allInnerTexts(), ['13', '2'], 'viagens por quilo');
});

await caso('dois equipamentos: o erro volta com tudo escrito, e depois grava', async () => {
  await doisEquipamentos();
  for (const [nome, fez, calda] of [['Trator', '4', '800'], ['Drone', '3', '13']]) {
    await parte(nome, 0).fill(fez);
    await parte(nome, 1).fill(calda);
  }
  verdade(/somam 7 ha, e os talhões marcados têm 5,3 ha/.test(await mandar('Salvar aplicação')), decodeURIComponent(pa.url()));
  igual([await parte('Trator', 0).inputValue(), await parte('Trator', 1).inputValue()], ['4', '800'], 'o trator');
  igual([await parte('Drone', 0).inputValue(), await parte('Drone', 1).inputValue()], ['3', '13'], 'o drone');
  await parte('Drone', 0).fill('1,3');
  verdade(/ok=/.test(await mandar('Salvar aplicação')), decodeURIComponent(pa.url()));
  await pa.goto(PAINEL + '/?aba=historico');
  const linha = await pa.locator('table tr', { hasText: 'Trator Valtra: 4 ha com 800 L (200 L/ha)' }).first().innerText();
  verdade(/Drone DJI: 1,3 ha com 13 L \(10 L\/ha\)/.test(linha) && /Calda: 813 L, somando todos/.test(linha), linha);
  await foto(pa, 'painel-historico-calda');
});

await caso('dois equipamentos: quem não sabe a divisão põe uma calda só', async () => {
  await doisEquipamentos();
  await pa.locator('input[name=sem_divisao]').check();
  igual(await pa.locator('[data-equipamento]:visible').count(), 0, 'ainda pede a divisão');
  await pa.fill('#calda_total', '795');
  verdade(/Calda 795 L/.test(await previa()), await previa());
  // Já há outra igual no dia: a tela volta como estava e pede "Conferi".
  verdade(/já existe uma igual/.test(await mandar('Salvar aplicação')), decodeURIComponent(pa.url()));
  igual([await pa.locator('input[name=sem_divisao]').isChecked(), await pa.inputValue('#calda_total')], [true, '795'], 'não voltou como estava');
  await pa.locator('input[name=confirmado]').check();
  verdade(/ok=/.test(await mandar('Salvar aplicação')), decodeURIComponent(pa.url()));
  await pa.goto(PAINEL + '/?aba=historico');
  const anotado = await pa.innerText('.cc-main');
  verdade(/Equipamentos: drone DJI, trator Valtra/.test(anotado) && /Calda: 795 L \(150 L\/ha\)/.test(anotado), 'não anotou os dois');
});

await caso('dois equipamentos: a secretária aprova o que veio do celular', async () => {
  const status = await pa.evaluate(async (ontem) => {
    const json = { 'Content-Type': 'application/json' };
    const usuarios = await (await fetch('/campo/api/pessoas')).json();
    const t = usuarios.find((p) => p.papel === 'trabalhador');
    await fetch('/campo/api/entrar', { method: 'POST', headers: json, body: JSON.stringify({ usuarioId: t.id, segredo: '135790' }) });
    try {
      const cad = await (await fetch('/campo/api/cadastro')).json();
      const talhao = cad.talhoes.find((x) => x.nome === 'Chico1');
      return (await fetch('/campo/api/lancamentos', {
        method: 'POST', headers: json, body: JSON.stringify({
          codigo: 'painel-navegador-dois-0001', data: ontem, areaId: talhao.areaId, talhaoIds: [talhao.id],
          operacaoId: cad.operacoes.find((o) => o.usaInsumo).id, aplicadorIds: cad.aplicadores.map((a) => a.id),
          itens: [{ insumoId: cad.insumos[0].id, quantidade: 1.4, unidade: 'L' }],
        }),
      })).status;
    } finally {
      await fetch('/campo/api/sair', { method: 'POST', headers: json, body: '{}' });
    }
  }, new Date(Date.parse(HOJE) - 864e5).toISOString().slice(0, 10));
  igual(status, 200, 'envio pelo celular');
  await pa.goto(PAINEL + '/?aba=aprovacoes');
  const cartao = pa.locator('article', { has: pa.locator('[data-divisao]:visible') });
  igual(await cartao.count(), 1, 'cartões com dois equipamentos');
  const total = cartao.locator('input[name=calda_total]');
  verdade(await total.isHidden(), 'pediu a calda única');
  await parte('Trator', 0).fill('2');
  igual(await parte('Drone', 0).inputValue(), '0,8', 'resto da área');
  // Aqui cada um escreve o total de litros, e a tela diz quanto dá por hectare.
  await parte('Trator', 1).fill('400');
  await parte('Drone', 1).fill('70');
  igual(await cartao.locator('[data-por-ha]:visible').allInnerTexts(), ['87,5', '200'], 'por hectare');
  igual(await cartao.locator('[data-viagens]:visible').allInnerTexts(), ['1', '1'], 'viagens');
  await parte('Drone', 1).fill('8');
  await foto(pa, 'painel-aprovar-dois-equipamentos');

  // Quem não sabe a parte de cada um escreve o total dos dois.
  const porHa = cartao.locator('[data-calda-por-ha]');
  await cartao.locator('input[name=sem_divisao]').check();
  igual(await porHa.innerText(), '', 'fez conta sem o total');
  await total.fill('1.400');
  igual(await porHa.innerText(), 'Dá 500 L/ha nos 2,8 ha marcados.');
  await foto(pa, 'painel-aprovar-calda-total');
  await cartao.locator('summary', { hasText: 'Corrigir antes de aprovar' }).click();
  // A receita diz quanto devia ter ido. Em quilos e sem receita, sai a calda.
  const receita = cartao.locator('input[name=item_receita_0]');
  await receita.fill('1');
  verdade(/^Pela receita, 1\.400 L de calda levam 1,4 L de .+ \(gastou 1,4\)\.$/.test(await cartao.locator('[data-pela-receita]').innerText()),
    await cartao.locator('[data-pela-receita]').innerText());
  await foto(pa, 'painel-aprovar-receita');
  await receita.fill('');
  verdade(await cartao.locator('[data-pela-receita]').isHidden(), 'conta sem a receita');
  await cartao.locator('select[name=item_un_0]').selectOption('kg');
  verdade(await total.isHidden(), 'pediu calda para quilos');
  igual(await cartao.locator('label:has(input[name=sem_divisao])').innerText(), 'Não sei quanto cada um fez.');
  await cartao.locator('select[name=item_un_0]').selectOption('L');
  verdade(await total.isVisible(), 'a calda não voltou');
  await cartao.locator('input[name=talhao_ids][data-talhao-ha="2.5"]').check();
  igual(await porHa.innerText(), 'Dá 264,15 L/ha nos 5,3 ha marcados.', 'outro talhão');
  await cartao.locator('input[name=talhao_ids][data-talhao-ha="2.5"]').uncheck();
  await cartao.locator('input[name=talhao_ids][data-talhao-ha="2.8"]').uncheck();
  igual(await porHa.innerText(), 'Marque os talhões para ver quanto dá por hectare.');
  await cartao.locator('input[name=talhao_ids][data-talhao-ha="2.8"]').check();

  // Menos que o produto: volta com o que estava escrito e pede para conferir.
  await total.fill('1');
  await Promise.all([pa.waitForNavigation(), cartao.locator('button:has-text("Aprovar aplicação")').click()]);
  verdade(/1 L é menos que os 1,4 L de produto/.test(decodeURIComponent(pa.url()).replaceAll('+', ' ')), decodeURIComponent(pa.url()));
  igual([await total.inputValue(), await porHa.innerText()], ['1', 'Dá 0,36 L/ha nos 2,8 ha marcados.'], 'não voltou como estava');
  verdade(await cartao.locator('input[name=confirmado]').isVisible(), 'sem a caixa Conferi');
  await cartao.locator('input[name=sem_divisao]').uncheck();
  igual([await parte('Trator', 0).inputValue(), await parte('Trator', 1).inputValue()], ['2', '400'], 'perdeu a parte do trator');
  await Promise.all([pa.waitForNavigation(), cartao.locator('button:has-text("Aprovar aplicação")').click()]);
  verdade(/virou a aplicação #/.test(decodeURIComponent(pa.url()).replaceAll('+', ' ')), decodeURIComponent(pa.url()));
  await pa.goto(PAINEL + '/?aba=historico');
  verdade(/Trator Valtra: 2 ha com 400 L \(200 L\/ha\)/.test(await pa.innerText('.cc-main')), 'sem a divisão no Histórico');
});

await caso('preço: escreve por litro, a área escolhida continua e o talhão mostra os reais', async () => {
  await pa.goto(PAINEL + '/?aba=preco');
  await pa.selectOption('#pr_area', { index: 1 });
  await Promise.all([pa.waitForNavigation(), pa.click('button:text-is("Mostrar")')]);
  const area = new URL(pa.url()).searchParams.get('area_id');
  const linha = pa.locator('tr', { hasText: 'Chico1' });
  verdade(/sem preço/.test(await linha.innerText()), await linha.innerText());
  await foto(pa, 'preco-sem-preco');
  // Só o produto usado fica à vista: os outros esperam em "Outros produtos".
  const campo = pa.locator('#precos input[inputmode=decimal]:visible');
  igual(await campo.count(), 1, 'campos à vista');
  const quanto = Number((await linha.innerText()).match(/: ([\d.,]+) L/)[1].replace(',', '.'));

  await campo.fill('45,9');
  const url = await mandar('Salvar preços');
  verdade(/ok=/.test(url), url);
  const depois = new URL(pa.url()).searchParams;
  igual([depois.get('aba'), depois.get('area_id')], ['preco', area], 'a tela depois de salvar');
  igual(await campo.inputValue(), '45,90', 'o preço guardado');
  const reais = (quanto * 45.9).toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' }).replace(/\s/g, ' ');
  const texto = (await linha.innerText()).replace(/\s+/g, ' ');
  verdade(texto.includes(reais) && !/sem preço/.test(texto), `esperava ${reais} em: ${texto}`);
  await foto(pa, 'preco');
});

await caso('preço: vírgula esquecida volta escrita e pede "Conferi"; apagar tira o preço', async () => {
  const campo = pa.locator('#precos input[inputmode=decimal]:visible');
  await campo.fill('4590');
  verdade(/erro=/.test(await mandar('Salvar preços')), 'guardou sem perguntar');
  igual(await campo.inputValue(), '4590', 'o que foi escrito');
  igual(await pa.locator('#precos input[name=confirmado]').isChecked(), false, '"Conferi" já veio marcado');
  await foto(pa, 'preco-conferi');
  await campo.fill('');
  verdade(/ok=/.test(await mandar('Salvar preços')), pa.url());
  igual(await campo.inputValue(), '', 'o preço não saiu');
  verdade(/sem preço/.test(await pa.locator('tr', { hasText: 'Chico1' }).innerText()), 'o gasto continuou');
  // Fica com preço, para a tela estreita ser medida com os reais.
  await campo.fill('45,9');
  verdade(/ok=/.test(await mandar('Salvar preços')), pa.url());
});

await caso('mobile 360x740: menu abre, fecha com Esc e nenhuma tela rola para o lado', async () => {
  const ctxMob = await navegador.newContext({ viewport: { width: 360, height: 740 }, deviceScaleFactor: TELAS ? 2 : 1 });
  const mob = await ctxMob.newPage();
  mob.setDefaultTimeout(8000);
  mob.on('pageerror', (e) => errosJs.push('mobile: ' + e.message));
  mob.on('dialog', (d) => { errosJs.push('mobile dialog: ' + d.message()); d.dismiss(); });

  const menuAberto = () => mob.locator('#menu-painel a').first().isVisible();
  await mob.goto(PAINEL + '/?aba=aplicar');
  igual(await menuAberto(), false, 'o menu já veio aberto por cima da tela');
  await mob.click('#btn-menu');
  igual(await menuAberto(), true, 'o menu não abriu');
  await mob.keyboard.press('Escape');
  await mob.locator('#menu-painel').waitFor({ state: 'hidden' });

  const abas = [
    '/?aba=inicio',
    '/?aba=aplicar',
    '/?aba=servicos',
    ...['lancar', 'acerto', 'colhido', 'recibos', 'medidas'].map((v) => '/?aba=colheita&ver=' + v),
    '/?aba=aprovacoes',
    '/?aba=estoque',
    '/?aba=consumo',
    '/?aba=preco',
    '/?aba=desperdicio',
    '/?aba=historico',
    ...['areas', 'talhoes', 'produtos', 'equipamentos', 'servicos'].map((v) => '/?aba=cadastros&ver=' + v),
    '/?aba=correcoes',
    ...['lancar', 'resolver', 'extrato', 'cheques', 'banco', 'funcionarios', 'tipos'].map((v) => '/?aba=despesas&ver=' + v),
    '/?aba=parametros',
    ...['celular', 'pessoas'].map((v) => '/?aba=equipe&ver=' + v),
    '/?aba=copia',
    '/?aba=ajuda',
    '/compras/',
  ];
  const problemas = [];
  for (const rota of abas) {
    await mob.goto(PAINEL + rota);
    await mob.waitForLoadState('domcontentloaded');
    const med = await mob.evaluate(() => ({
      scroll: document.documentElement.scrollWidth,
      inner: window.innerWidth,
      btnBaixos: Array.from(document.querySelectorAll('.cc-main button, .cc-main a.cc-btn, .cc-main summary, .cc-main .cc-row-actions a'))
        .filter((el) => {
          const r = el.getBoundingClientRect();
          return r.width > 0 && r.height > 0 && r.height < 43.5;
        })
        .map((el) => `${el.textContent.trim().slice(0, 24)}=${Math.round(el.getBoundingClientRect().height)}px`),
    }));
    if (med.scroll > med.inner) {
      problemas.push(`${rota}: scrollWidth=${med.scroll} > innerWidth=${med.inner}`);
    }
    if (med.btnBaixos.length) {
      problemas.push(`${rota}: botões baixos (${med.btnBaixos.join(', ')})`);
    }
    if (TELAS && ['/?aba=inicio', '/?aba=despesas&ver=lancar', '/?aba=correcoes', '/?aba=parametros'].includes(rota)) {
      await foto(mob, 'mobile-' + new URLSearchParams(rota.slice(2)).get('aba'));
    }
  }
  await ctxMob.close();
  igual(problemas, [], 'problemas mobile');
});

await caso('no celular: tocar no grupo mostra as telas sem fechar o menu; tocar na tela abre ela', async () => {
  const ctxMob = await navegador.newContext({ viewport: { width: 360, height: 740 }, isMobile: true, hasTouch: true });
  const mob = await ctxMob.newPage();
  mob.setDefaultTimeout(8000);
  mob.on('pageerror', (e) => errosJs.push('celular: ' + e.message));
  await mob.goto(PAINEL + '/?aba=estoque');
  await mob.tap('#btn-menu');
  igual((await lerMenu(mob)).abertos, ['Galpão'], 'ao abrir o menu');
  await grupoDoMenu(mob, 'Relatórios').tap();
  igual((await lerMenu(mob)).abertos, ['Galpão', 'Relatórios'], 'depois de tocar em Relatórios');
  const baixas = await mob.evaluate(() => [...document.querySelectorAll('#menu-painel :is(li a, summary)')]
    .filter((el) => el.checkVisibility() && el.getBoundingClientRect().height < 44).map((el) => el.textContent.trim()));
  igual(baixas, [], 'linhas baixas para o dedo');

  // Fechou o grupo e o menu: na volta, o menu mostra de novo onde está.
  await grupoDoMenu(mob, 'Galpão').tap();
  await mob.tap('#btn-fechar-menu');
  await mob.locator('#menu-painel').waitFor({ state: 'hidden' });
  await mob.tap('#btn-menu');
  igual((await lerMenu(mob)).atual, ['Estoque'], 'o menu voltou sem mostrar a tela atual');

  await Promise.all([mob.waitForNavigation(), mob.tap('#menu-painel a[href="/?aba=desperdicio"]')]);
  igual(await mob.innerText('h1'), 'Desperdício');
  igual(await mob.locator('#menu-painel').isVisible(), false, 'o menu ficou por cima da tela nova');
  await ctxMob.close();
});

await caso('no celular: quem toca duas vezes por costume não vai parar em outra tela', async () => {
  const ctxMob = await navegador.newContext({ viewport: { width: 360, height: 740 }, isMobile: true, hasTouch: true });
  const mob = await ctxMob.newPage();
  mob.setDefaultTimeout(8000);
  mob.on('pageerror', (e) => errosJs.push('celular: ' + e.message));
  const tocarDuasVezes = async (alvo) => {
    const { x, y, width, height } = await alvo.boundingBox();
    await mob.touchscreen.tap(x + width / 2, y + height / 2);
    await mob.waitForTimeout(200);
    await mob.touchscreen.tap(x + width / 2, y + height / 2);
    await mob.waitForTimeout(300);
  };
  const estado = async () => [await mob.locator('#menu-painel').isVisible(), mob.url().replace(PAINEL, '')];

  // A logo leva ao Início, e fica embaixo do dedo nos dois casos: a do menu
  // aparece no lugar do botão Menu, e a da tela, no lugar do Fechar.
  await mob.goto(PAINEL + '/?aba=estoque');
  await tocarDuasVezes(mob.locator('#btn-menu'));
  igual(await estado(), [true, '/?aba=estoque'], 'dois toques em Menu');
  await tocarDuasVezes(grupoDoMenu(mob, 'Relatórios'));
  igual((await lerMenu(mob)).abertos, ['Galpão', 'Relatórios'], 'dois toques em Relatórios');
  await tocarDuasVezes(mob.locator('#btn-fechar-menu'));
  igual(await estado(), [false, '/?aba=estoque'], 'dois toques em Fechar');

  // Aparelho que conta os dois toques como primeiro.
  igual(await grupoDoMenu(mob, 'Ajustes').evaluate((grupo) => {
    for (let i = 0; i < 2; i++) {
      grupo.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, detail: 1, clientX: 90, clientY: 400 }));
    }
    return grupo.parentElement.open;
  }), true, 'dois toques contados como primeiro');
  await ctxMob.close();
});

await caso('Início: o que espera por você primeiro, depois a semana, o galpão e as aplicações', async () => {
  await pa.goto(PAINEL + '/');
  igual(await pa.innerText('h1'), 'Hoje na fazenda');
  const html = await pa.innerText('.cc-main');
  const ordem = ['do celular para conferir', 'Serviços desta semana', 'Para repor no galpão', 'Últimas aplicações']
    .map((titulo) => html.indexOf(titulo));
  verdade(ordem.every((p, i) => p >= 0 && (i === 0 || p > ordem[i - 1])), 'ordem: ' + ordem.join(','));
  verdade(html.includes('3.400 de 8.400 plantas, 40%'), 'sem o andamento da semana no Início');
  await foto(pa, 'painel-inicio');
});

await caso('logo e nome SystemAgro no painel, no celular e nas aprovações do celular', async () => {
  const soSystemAgro = async (onde) => {
    const titulo = await pa.title();
    verdade(titulo.includes('SystemAgro') && !/Caderno de Campo|AgroGestor/.test(titulo), `${onde}: ${titulo}`);
  };
  for (const largura of [1366, 1280]) {
    await pa.setViewportSize({ width: largura, height: 800 });
    await pa.goto(PAINEL + '/');
    igual((await pa.innerText('#menu-painel .cc-marca')).trim(), 'SystemAgro', 'marca do menu');
    verdade(await pa.locator('#menu-painel .cc-marca svg').isVisible(), 'menu sem a logo');
    await soSystemAgro('painel');
  }
  await pa.setViewportSize({ width: 1366, height: 900 });

  await pa.goto(PAINEL + '/campo/');
  verdade((await pa.textContent('.topo__marca')).includes('SystemAgro'), 'marca celular');
  igual(await pa.locator('.topo .topo__logo').count(), 1, 'celular sem a logo');
  await soSystemAgro('celular');

  await pa.goto(PAINEL + '/campo/aprovacoes');
  verdade((await pa.textContent('.topo__marca')).includes('SystemAgro'), 'marca aprovações');
  await soSystemAgro('aprovações');
});

await caso('aba Ajuda abre perguntas rápidas e formulário do ajudante', async () => {
  await pa.goto(PAINEL + '/?aba=ajuda');
  await pa.waitForSelector('#form-painel-ajuda');
  verdade(await pa.locator('details.cc-help-faq__item').count() > 0, 'sem perguntas comuns na Ajuda');
  verdade(await pa.locator('#painel-ajuda-pergunta').isVisible(), 'campo de pergunta ausente');
  verdade(await pa.locator('#painel-ajuda-enviar').isVisible(), 'botão enviar ausente');
  verdade(await pa.locator('#painel-ajuda-limpar').isVisible(), 'botão limpar ausente');
});

await caso('nenhum erro de JavaScript nem janela de alerta', async () => {
  igual(errosJs, [], 'erros');
});

await navegador.close();
console.log(`\n${passou} passaram, ${falhas.length} falharam.`);
if (falhas.length) {
  console.log('Falharam: ' + falhas.join(' | '));
  process.exit(1);
}
