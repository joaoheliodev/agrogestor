// Bateria do SystemAgro ONLINE num navegador de verdade: tela de boas-vindas,
// logins do funcionário e do administrador, sair, app instalável (manifesto e
// service worker) e a tela do funcionário abrindo SEM SINAL.
//
// Como rodar (precisa de Node 18+ e Playwright):
//   1. num terminal:  dart run test/navegador/painel_online_servidor.dart
//   2. noutro:        node test/navegador/app_online.mjs
// Opcional: ONLINE=http://127.0.0.1:8085  TELAS=pasta/para/capturas
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';

const { chromium } = createRequire(import.meta.url)('playwright');

const BASE = process.env.ONLINE || 'http://127.0.0.1:8085';
const TELAS = process.env.TELAS || '';
if (TELAS) mkdirSync(TELAS, { recursive: true });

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
function verdade(cond, msg) { if (!cond) throw new Error(msg || 'esperava verdade'); }
function igual(a, b, msg) { if (a !== b) throw new Error(`${msg || ''} esperava ${JSON.stringify(b)}, veio ${JSON.stringify(a)}`); }
async function foto(p, nome) { if (TELAS) await p.screenshot({ path: `${TELAS}/${nome}.png`, fullPage: true }); }

const navegador = await chromium.launch();
const errosJs = [];

// ---------------------------------------------------------------- PC
const pc = await navegador.newContext({ viewport: { width: 1280, height: 800 } });
const pa = await pc.newPage();
pa.on('pageerror', (e) => errosJs.push('pc: ' + e.message));

console.log('\nONLINE: boas-vindas e senha do administrador');

await caso('a tela inicial dá as boas-vindas e só pede para iniciar', async () => {
  await pa.goto(BASE + '/');
  igual(await pa.innerText('h1'), 'Bem-vindo ao sistema AgroGestor');
  igual(await pa.locator('a, button, input').count(), 1, 'coisas para tocar além do Iniciar');
  igual((await pa.innerText('main a')).trim(), 'Iniciar');
  verdade(await pa.locator('main svg').first().isVisible(), 'sem a logo');
  await foto(pa, 'online-1-entrada');
});

await caso('o navegador considera o app instalável', async () => {
  const cdp = await pc.newCDPSession(pa);
  await pa.evaluate(() => navigator.serviceWorker.ready);
  const { installabilityErrors } = await cdp.send('Page.getInstallabilityErrors');
  igual(installabilityErrors.length, 0, JSON.stringify(installabilityErrors));
  const manifesto = await cdp.send('Page.getAppManifest');
  verdade(manifesto.errors.length === 0, JSON.stringify(manifesto.errors));
});

await caso('Iniciar abre os logins, e dá para trocar entre administrador e funcionário', async () => {
  await pa.click('text=Iniciar');
  igual(new URL(pa.url()).pathname, '/entrar');
  igual(await pa.innerText('h1'), 'Entrar como administrador');
  await pa.click('nav >> text=Funcionário');
  igual(new URL(pa.url()).pathname, '/campo/');
  await pa.waitForSelector('#lista-pessoas button');
  await pa.click('nav >> text=Administrador');
  igual(new URL(pa.url()).pathname, '/entrar');
});

await caso('tela do painel sem login pede a senha', async () => {
  await pa.goto(BASE + '/?aba=estoque');
  verdade(pa.url().endsWith('/entrar'), pa.url());
});

await caso('senha errada mostra aviso e não entra', async () => {
  await pa.fill('#senha', 'errada-123');
  await pa.click('button[type=submit]');
  await pa.waitForSelector('.porta__erro');
  igual((await pa.textContent('.porta__erro')).trim(), 'Nome ou senha errados.');
  verdade(pa.url().endsWith('/entrar'), pa.url());
});

await caso('senha certa abre o painel com o nome e Sair', async () => {
  await pa.fill('#senha', 'senha-forte-1');
  await pa.click('button[type=submit]');
  await pa.waitForSelector('#menu-painel');
  igual(await pa.innerText('h1'), 'Hoje na fazenda');
  igual(await pa.innerText('.cc-menu__nome'), 'Administradora Teste', 'nome do administrador');
  await foto(pa, 'online-2-painel');
});

await caso('cadastro funciona logado', async () => {
  await pa.goto(BASE + '/?aba=cadastros');
  const resposta = await pa.evaluate(async () => {
    const r = await fetch('/acao/cadastro-operacao', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: 'descricao=Operacao+do+navegador',
      redirect: 'manual',
    });
    return r.type === 'opaqueredirect' ? 303 : r.status;
  });
  igual(resposta, 303, 'resposta do cadastro');
});

await caso('no notebook (1280 x 800) o menu mostra os grupos, as telas do que abriu e o Sair sem rolar', async () => {
  for (const [aba, grupo] of [['inicio', ''], ['aplicar', 'Campo'], ['estoque', 'Galpão'], ['consumo', 'Relatórios'], ['despesas', 'Dinheiro'], ['equipe', 'Ajustes']]) {
    await pa.goto(BASE + '/?aba=' + aba);
    const menu = await pa.evaluate(() => {
      const nome = (el) => el.firstChild.textContent.trim();
      return {
        grupos: [...document.querySelectorAll('#menu-painel summary')].map(nome).join(', '),
        abertos: [...document.querySelectorAll('#menu-painel [open] > summary')].map(nome).join(', '),
        escondidos: [...document.querySelectorAll('#menu-painel :is(a, summary, form button)')]
          .filter((el) => el.matches('summary') || !el.closest('details:not([open])'))
          .filter((el) => {
            const r = el.getBoundingClientRect();
            const noMeio = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
            return r.bottom > innerHeight || !(noMeio && el.contains(noMeio));
          }).map((el) => el.textContent.trim()).join(', '),
      };
    });
    igual(menu.grupos, 'Campo, Galpão, Relatórios, Dinheiro, Ajustes', 'grupos');
    igual(menu.abertos, grupo, `grupo aberto em ${aba}`);
    igual(menu.escondidos, '', `escondidos no menu em ${aba}`);
  }
});

await caso('Equipe: o dono cria um administrador com a própria senha', async () => {
  await pa.goto(BASE + '/?aba=equipe&ver=administradores');
  await pa.fill('#na_nome', 'Gerente Navegador');
  await pa.fill('#na_nova', 'senha-do-gerente');
  await pa.fill('#na_repetida', 'senha-do-gerente');
  await pa.fill('#na_dono', 'senha-errada-0');
  await pa.click('#form-novo-admin button[type=submit]');
  await pa.waitForSelector('text=A sua senha não confere');
  await pa.fill('#na_nome', 'Gerente Navegador');
  await pa.fill('#na_nova', 'senha-do-gerente');
  await pa.fill('#na_repetida', 'senha-do-gerente');
  await pa.fill('#na_dono', 'senha-forte-1');
  await pa.click('#form-novo-admin button[type=submit]');
  await pa.waitForSelector('text=Administrador "Gerente Navegador" criado');
  verdade(await pa.locator('#sec-administradores li', { hasText: 'Gerente Navegador' }).count() === 1, 'novo administrador na lista');
  await foto(pa, 'online-7-equipe');
});

await caso('Folha: só abre com a senha de novo e mostra quanto pagar', async () => {
  await pa.click('#menu-painel summary:has-text("Dinheiro")');
  await pa.click('#menu-painel a[href="/?aba=folha"]');
  await pa.waitForSelector('#folha_senha');
  verdade(await pa.locator('text=Funcionária Navegador Um').count() === 0, 'mostrou a folha sem senha');
  await pa.fill('#folha_senha', 'senha-errada-0');
  await pa.click('#sec-abrir-folha button[type=submit]');
  await pa.waitForSelector('text=Senha errada. A folha continua fechada.');
  await pa.fill('#folha_senha', 'senha-forte-1');
  await pa.click('#sec-abrir-folha button[type=submit]');
  await pa.waitForSelector('#sec-a-pagar');
  verdade(await pa.locator('#sec-a-pagar', { hasText: 'R$ 2.345,67' }).count() === 1, 'líquido da funcionária');
  await pa.click('.cc-tabs-bar >> text=Uma pessoa');
  await pa.selectOption('#folha_func', { label: 'Funcionário Navegador Dois' });
  await pa.click('button:has-text("Mostrar")');
  await pa.waitForSelector('#sec-historico table');
  verdade(!pa.url().includes('Navegador'), 'nome no endereço: ' + pa.url());
  await foto(pa, 'online-8-folha');
});

await caso('Folha: fechar pede a senha de novo', async () => {
  await pa.click('text=Fechar a folha');
  await pa.waitForSelector('#folha_senha');
  verdade(await pa.locator('text=Funcionária Navegador Um').count() === 0, 'folha continuou aberta');
});

await caso('Sair volta para a tela inicial e o painel pede senha de novo', async () => {
  await pa.goto(BASE + '/');
  await pa.click('#menu-painel button:has-text("Sair")');
  await pa.waitForSelector('h1:has-text("Bem-vindo ao sistema AgroGestor")');
  await pa.goto(BASE + '/?aba=historico');
  verdade(pa.url().endsWith('/entrar'), pa.url());
});

await caso('sem sinal no PC, o painel mostra "Sem conexão" com atalho para anotar', async () => {
  await pc.setOffline(true);
  await pa.goto(BASE + '/?aba=estoque');
  await pa.waitForSelector('h1:has-text("Sem conexão")');
  verdade(await pa.locator('a[href="/campo/"]').isVisible(), 'sem atalho para anotar');
  await foto(pa, 'online-5-sem-conexao');
  await pc.setOffline(false);
});

await caso('administrador no celular: as telas cabem em 360 px e o Sair está no menu', async () => {
  const ctx = await navegador.newContext({ viewport: { width: 360, height: 740 }, isMobile: true, hasTouch: true });
  const p = await ctx.newPage();
  p.on('pageerror', (e) => errosJs.push('admin-celular: ' + e.message));
  await p.goto(BASE + '/entrar');
  await p.selectOption('#usuario_id', { label: 'Administradora Teste' });
  await p.fill('#senha', 'senha-forte-1');
  await p.click('button[type=submit]');
  await p.waitForSelector('#btn-menu');
  await p.goto(BASE + '/?aba=folha');
  await p.fill('#folha_senha', 'senha-forte-1');
  await p.click('#sec-abrir-folha button[type=submit]');
  await p.waitForSelector('#sec-a-pagar');
  const largas = [];
  const telas = ['inicio', 'aplicar', 'aprovacoes', 'estoque', 'historico', 'cadastros', 'despesas', 'correcoes', 'parametros',
    'copia', 'equipe', 'equipe&ver=administradores', 'equipe&ver=senha',
    'folha&ver=ano', 'folha&ver=pessoa&func=2', 'folha&ver=planilha', 'folha'];
  for (const aba of telas) {
    await p.goto(BASE + '/?aba=' + aba);
    const sobra = await p.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
    if (sobra > 0) largas.push(`${aba} (+${sobra}px)`);
  }
  verdade(await p.locator('#sec-a-pagar').isVisible(), 'folha aberta no celular');
  await foto(p, 'online-9-folha-celular');
  await p.click('#btn-menu');
  verdade(await p.locator('#menu-painel button:has-text("Sair")').isVisible(), 'botão Sair escondido');
  await foto(p, 'online-6-admin-celular');
  await ctx.close();
  igual(largas.length, 0, 'rolam para o lado: ' + largas.join(', '));
});

// ----------------------------------------------------------- CELULAR
console.log('\nONLINE: celular do trabalhador, com e sem sinal');
const celular = await navegador.newContext({
  viewport: { width: 390, height: 780 },
  isMobile: true,
  hasTouch: true,
  userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
});
const cel = await celular.newPage();
cel.on('pageerror', (e) => errosJs.push('celular: ' + e.message));

await caso('no celular o Iniciar abre o login do funcionário, e o PIN entra', async () => {
  await cel.goto(BASE + '/');
  igual(await cel.innerText('h1'), 'Bem-vindo ao sistema AgroGestor');
  await cel.evaluate(() => navigator.serviceWorker.ready);
  await cel.click('text=Iniciar');
  igual(new URL(cel.url()).pathname, '/campo/');
  await cel.waitForSelector('#lista-pessoas button');
  await cel.click('#lista-pessoas button:has-text("Fulano Teste")');
  await cel.fill('#pin', '123456');
  await cel.click('#botao-entrar');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  await foto(cel, 'online-3-campo');
});

await caso('logado, o app abre direto na tela de anotar', async () => {
  await cel.goto(BASE + '/');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  igual(new URL(cel.url()).pathname, '/campo/', cel.url());
});

await caso('a tela do campo está sob o service worker', async () => {
  await cel.waitForFunction(() => !!navigator.serviceWorker.controller, null, { timeout: 10000 });
});

await caso('sem sinal, a tela abre e deixa anotar', async () => {
  await celular.setOffline(true);
  await cel.reload();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  verdade(await cel.locator('#aviso-offline').isVisible(), 'aviso de sem sinal não apareceu');
  await foto(cel, 'online-4-sem-sinal');
});

await caso('sem sinal, abrir o app vai para a tela de anotar', async () => {
  await cel.goto(BASE + '/');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  igual(new URL(cel.url()).pathname, '/campo/', cel.url());
});

await caso('sem sinal, tela do painel no celular do funcionário também vai para a de anotar', async () => {
  await cel.goto(BASE + '/?aba=estoque');
  await cel.waitForSelector('#tela-nova:not([hidden])');
});

await caso('com sinal de volta, tudo normal', async () => {
  await celular.setOffline(false);
  await cel.goto(BASE + '/campo/');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  verdade(await cel.locator('#aviso-offline').isHidden(), 'aviso de sem sinal ficou');
});

await caso('nenhum erro de JavaScript', async () => {
  igual(errosJs.length, 0, errosJs.join(' | '));
});

await navegador.close();
console.log(`\n${passou} passaram, ${falhas.length} falharam.`);
if (falhas.length) {
  console.log('Falharam: ' + falhas.join(' | '));
  process.exit(1);
}
