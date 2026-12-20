// Bateria do AgroGestor ONLINE num navegador de verdade: porta de entrada,
// senha do administrador, sair, app instalável (manifesto e service worker)
// e o caderno do campo abrindo SEM SINAL.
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

console.log('\nONLINE: porta de entrada e senha do administrador');

await caso('a raiz mostra as duas escolhas', async () => {
  await pa.goto(BASE + '/');
  await pa.waitForSelector('text=Quem vai usar?');
  verdade(await pa.locator('a[href="/campo/"]').isVisible(), 'sem "Sou do campo"');
  verdade(await pa.locator('a[href="/entrar"]').isVisible(), 'sem "Sou administrador"');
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

await caso('aba do painel sem login pede a senha', async () => {
  await pa.goto(BASE + '/?aba=estoque');
  verdade(pa.url().endsWith('/entrar'), pa.url());
});

await caso('senha errada mostra aviso e não entra', async () => {
  await pa.fill('#senha', 'errada-123');
  await pa.click('button[type=submit]');
  await pa.waitForSelector('.entrada-erro');
  igual((await pa.textContent('.entrada-erro')).trim(), 'Nome ou senha errados.');
  verdade(pa.url().endsWith('/entrar'), pa.url());
});

await caso('senha certa abre o painel com o nome e Sair', async () => {
  await pa.fill('#senha', 'senha-forte-1');
  await pa.click('button[type=submit]');
  await pa.waitForSelector('text=Nova Aplicação');
  verdade(await pa.locator('.cc-header-sair__nome').innerText() === 'Administradora Teste', 'nome do administrador');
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

await caso('Sair volta para a porta de entrada e o painel pede senha de novo', async () => {
  await pa.goto(BASE + '/');
  await pa.click('.cc-header-sair button');
  await pa.waitForSelector('text=Quem vai usar?');
  await pa.goto(BASE + '/?aba=historico');
  verdade(pa.url().endsWith('/entrar'), pa.url());
});

await caso('sem sinal no PC, o painel mostra "Sem conexão" com atalho ao caderno', async () => {
  await pc.setOffline(true);
  await pa.goto(BASE + '/?aba=estoque');
  await pa.waitForSelector('text=Sem conexão com o servidor');
  verdade(await pa.locator('a[href="/campo/"]').isVisible(), 'sem atalho ao caderno');
  await foto(pa, 'online-5-sem-conexao');
  await pc.setOffline(false);
});

await caso('administrador no celular: abas cabem em 360 px com o botão Sair', async () => {
  const ctx = await navegador.newContext({ viewport: { width: 360, height: 740 }, isMobile: true, hasTouch: true });
  const p = await ctx.newPage();
  p.on('pageerror', (e) => errosJs.push('admin-celular: ' + e.message));
  await p.goto(BASE + '/entrar');
  await p.fill('#senha', 'senha-forte-1');
  await p.click('button[type=submit]');
  await p.waitForSelector('.cc-header-sair button');
  const largas = [];
  for (const aba of ['aplicar', 'aprovacoes', 'estoque', 'historico', 'cadastros', 'despesas', 'correcoes', 'parametros']) {
    await p.goto(BASE + '/?aba=' + aba);
    const sobra = await p.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
    if (sobra > 0) largas.push(`${aba} (+${sobra}px)`);
  }
  verdade(await p.locator('.cc-header-sair button').isVisible(), 'botão Sair escondido');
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
});
const cel = await celular.newPage();
cel.on('pageerror', (e) => errosJs.push('celular: ' + e.message));

await caso('"Sou do campo" leva ao caderno e o PIN entra', async () => {
  await cel.goto(BASE + '/');
  await cel.evaluate(() => navigator.serviceWorker.ready);
  await cel.click('a[href="/campo/"]');
  await cel.waitForSelector('#lista-pessoas button');
  await cel.click('#lista-pessoas button:has-text("Fulano Teste")');
  await cel.fill('#pin', '123456');
  await cel.click('#botao-entrar');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  await foto(cel, 'online-3-campo');
});

await caso('logado, a raiz do app leva direto ao caderno', async () => {
  await cel.goto(BASE + '/');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  igual(new URL(cel.url()).pathname, '/campo/', cel.url());
});

await caso('a tela do campo está sob o service worker', async () => {
  await cel.waitForFunction(() => !!navigator.serviceWorker.controller, null, { timeout: 10000 });
});

await caso('sem sinal, o caderno abre e deixa anotar', async () => {
  await celular.setOffline(true);
  await cel.reload();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  verdade(await cel.locator('#aviso-offline').isVisible(), 'aviso de sem sinal não apareceu');
  await foto(cel, 'online-4-sem-sinal');
});

await caso('sem sinal, abrir o app pela raiz vai para o caderno', async () => {
  await cel.goto(BASE + '/');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  igual(new URL(cel.url()).pathname, '/campo/', cel.url());
});

await caso('sem sinal, aba do painel no celular do trabalhador também vai ao caderno', async () => {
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
