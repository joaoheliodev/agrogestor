// Bateria do painel aberto no computador da fazenda, num navegador de verdade:
// a senha para entrar e o envio do que ficou guardado quando o banco caiu.
//
// Como rodar (precisa de Node 18+ e Playwright):
//   1. num terminal:  dart run test/navegador/computador_servidor.dart
//   2. noutro:        node test/navegador/computador.mjs
// Servidor recém-aberto a cada rodada: a bateria grava nele.
// Opcional: COMPUTADOR=http://127.0.0.1:8092  TELAS=pasta/para/capturas
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';

const { chromium } = createRequire(import.meta.url)('playwright');

const BASE = process.env.COMPUTADOR || 'http://127.0.0.1:8092';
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
    console.log('  FALHOU ' + nome + '\n         ' + String(e.message || e).split('\n').slice(0, 3).join('\n         '));
  }
}
function igual(a, b, msg) { if (a !== b) throw new Error(`${msg || ''} esperava ${JSON.stringify(b)}, veio ${JSON.stringify(a)}`); }
function contem(texto, trecho) { if (!texto.includes(trecho)) throw new Error(`esperava "${trecho}" em ${JSON.stringify(texto.slice(0, 400))}`); }
const limpo = (t) => t.replace(/\s+/g, ' ').trim();
async function foto(p, nome) { if (TELAS) await p.screenshot({ path: `${TELAS}/${nome}.png`, fullPage: true }); }

const navegador = await chromium.launch();
const erros = [];
async function abrirAba(opcoes) {
  const contexto = await navegador.newContext({ locale: 'pt-BR', ...opcoes });
  const p = await contexto.newPage();
  p.setDefaultTimeout(8000);
  p.on('pageerror', (e) => erros.push(e.message));
  p.on('console', (m) => { if (m.type() === 'error' && !m.text().includes('401')) erros.push(m.text()); });
  return p;
}
const sobraDeLado = (p) => p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
async function mandar(p, botao) {
  await Promise.all([p.waitForNavigation(), p.click(`button:has-text("${botao}")`)]);
}
async function entrar(p, senha) {
  await p.goto(BASE + '/entrar');
  await p.fill('#senha', senha);
  await mandar(p, 'Entrar');
}
const recado = async (p) => limpo(await p.locator('.cc-avisos').first().innerText());

const pc = await abrirAba({ viewport: { width: 1366, height: 768 } });

console.log('\nA SENHA NO COMPUTADOR');
await caso('sem entrar, o painel leva para a senha', async () => {
  await pc.goto(BASE + '/');
  igual(await pc.innerText('h1'), 'Bem-vindo ao sistema AgroGestor');
  await pc.goto(BASE + '/?aba=estoque');
  igual(new URL(pc.url()).pathname, '/entrar');
  igual(await pc.locator('[data-instalar]').count(), 0, 'no computador não se instala o app');
  await foto(pc, 'computador-entrar');
});
await caso('senha errada não entra e diz por quê', async () => {
  await entrar(pc, 'senha-errada');
  contem(await pc.innerText('[role=alert]'), 'erra');
});
await caso('o funcionário não entra no painel', async () => {
  const cel = await abrirAba({ viewport: { width: 390, height: 844 } });
  await cel.goto(BASE + '/campo/');
  await cel.click('#lista-pessoas button:has-text("Trabalhador de teste")');
  await cel.fill('#pin', '123456');
  await cel.click('#botao-entrar');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  await cel.goto(BASE + '/?aba=gastos');
  igual(new URL(cel.url()).pathname, '/campo/');
  await cel.context().close();
});
await caso('com a senha certa, abre o Início', async () => {
  await entrar(pc, 'senha-forte-1');
  igual(new URL(pc.url()).pathname, '/');
  contem(await pc.innerText('body'), 'Secretária de teste');
});

console.log('\nO QUE FICOU GUARDADO NO COMPUTADOR');
await caso('o Início avisa e leva para a tela', async () => {
  contem(await pc.innerText('main'), '4 gastos, 2 notas de compra.');
  await foto(pc, 'computador-aviso');
  await pc.click('text=Conferir e mandar');
  igual(await pc.innerText('h1'), 'Mandar para o sistema');
  const tela = limpo(await pc.innerText('main'));
  contem(tela, 'Gastos novos (2)');
  contem(tela, 'Cheque 850123');
  contem(tela, 'No sistema: Gasolina, Combustível');
  contem(tela, 'Neste computador: Dinheiro');
  contem(tela, 'Linhas das notas com problema (1)');
  igual(await pc.locator('input[name=duvida]:checked').count(), 0, 'dúvida já marcada');
  await foto(pc, 'computador-mandar');
});
await caso('na tela estreita, nada sobra de lado', async () => {
  await pc.setViewportSize({ width: 390, height: 844 });
  igual(await sobraDeLado(pc), 0, 'pixels a mais');
  await foto(pc, 'computador-mandar-mini');
  await pc.setViewportSize({ width: 1366, height: 768 });
});
await caso('manda os novos e deixa o resto para conferir', async () => {
  await mandar(pc, 'Mandar para o sistema');
  contem(await recado(pc), '2 gastos e 2 notas de compra foram para o sistema. 2 gastos continuam');
  const tela = limpo(await pc.innerText('main'));
  contem(tela, 'Já conferiu tudo?');
  if (tela.includes('Gastos novos')) throw new Error('os que foram ainda aparecem como novos');
  await foto(pc, 'computador-conferir');
});
await caso('marca o que é outro gasto e manda', async () => {
  await pc.check('input[name=duvida]');
  await mandar(pc, 'Mandar os marcados');
  contem(await recado(pc), '1 gasto foi para o sistema. 1 gasto continua');
});
await caso('o que foi está em Gastos, com o cheque', async () => {
  await pc.goto(BASE + '/?aba=despesas&ver=extrato');
  const gastos = await pc.innerText('main');
  contem(gastos, '200 litros de diesel');
  contem(gastos, 'Gasolina da moto');
});
await caso('guarda os arquivos e o aviso some do Início', async () => {
  await pc.goto(BASE + '/?aba=guardado');
  await mandar(pc, 'Guardar os arquivos');
  contem(await recado(pc), 'Os arquivos ficaram guardados em');
  contem(await pc.innerText('main'), 'Nada guardado neste computador');
  await pc.goto(BASE + '/');
  if ((await pc.innerText('main')).includes('Conferir e mandar')) throw new Error('o aviso continua');
});

console.log('\nTROCAR A SENHA E SAIR');
await caso('troca a própria senha em Equipe', async () => {
  await pc.goto(BASE + '/?aba=equipe&ver=senha');
  for (const [campo, valor] of [['senha_atual', 'senha-forte-1'], ['senha_nova', 'outra-senha-2'], ['senha_repetida', 'outra-senha-2']]) {
    await pc.fill(`[name=${campo}]`, valor);
  }
  await foto(pc, 'computador-trocar-senha');
  await mandar(pc, 'Trocar');
  contem(await recado(pc), 'Senha trocada');
});
await caso('sair fecha o painel, e só a senha nova abre', async () => {
  await mandar(pc, 'Sair');
  await pc.goto(BASE + '/?aba=gastos');
  igual(new URL(pc.url()).pathname, '/entrar');
  await entrar(pc, 'senha-forte-1');
  igual(new URL(pc.url()).pathname, '/entrar');
  await entrar(pc, 'outra-senha-2');
  igual(new URL(pc.url()).pathname, '/');
});

console.log('');
await caso('nenhum erro de JavaScript', async () => {
  igual(erros.length, 0, erros.join(' | '));
});

await navegador.close();
console.log(`\n${passou} passaram, ${falhas.length} falharam`);
if (falhas.length) process.exit(1);
