// Teste no navegador para fotos opcionais no celular e nas aprovações.
//
// Como rodar:
//   1. dart run bin/campo.dart --exemplo --porta=8095
//   2. BASE=http://127.0.0.1:8095 NODE_PATH=.../pw/node_modules \
//      PLAYWRIGHT_CHROME=/caminho/para/chrome node test/navegador/fotos.mjs
import { createRequire } from 'node:module';
import { deflateSync } from 'node:zlib';

const { chromium, devices } = createRequire(import.meta.url)('playwright');
const BASE = process.env.BASE || 'http://127.0.0.1:8090';
const CHROME = process.env.PLAYWRIGHT_CHROME || undefined;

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
function verdade(v, msg) {
  if (!v) throw new Error(msg || 'esperava verdadeiro');
}
function igual(atual, esperado, msg) {
  if (JSON.stringify(atual) !== JSON.stringify(esperado)) {
    throw new Error((msg || 'diferente') + ': veio ' + JSON.stringify(atual) + ', esperava ' + JSON.stringify(esperado));
  }
}

// Gera um PNG válido em memória sem depender de arquivos externos.
function crc32(buf) {
  let c = ~0;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xedb88320 & -(c & 1));
  }
  return (~c) >>> 0;
}
function chunkPng(tipo, dados) {
  const t = Buffer.from(tipo, 'ascii');
  const len = Buffer.alloc(4);
  len.writeUInt32BE(dados.length, 0);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([t, dados])), 0);
  return Buffer.concat([len, t, dados, crc]);
}
function criarPng(largura, altura, r, g, b) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(largura, 0);
  ihdr.writeUInt32BE(altura, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 2; // RGB
  const linha = Buffer.alloc(1 + largura * 3);
  for (let x = 0; x < largura; x++) {
    linha[1 + x * 3] = r;
    linha[2 + x * 3] = g;
    linha[3 + x * 3] = b;
  }
  const bruto = Buffer.concat(Array.from({ length: altura }, () => linha));
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunkPng('IHDR', ihdr),
    chunkPng('IDAT', deflateSync(bruto)),
    chunkPng('IEND', Buffer.alloc(0)),
  ]);
}

const navegador = await chromium.launch({ executablePath: CHROME });
const erros = [];
const ordemEnvios = [];
let bloquearEnvios = false;
let bloquearFotos = false;

function vigiar(pagina, quem) {
  pagina.on('pageerror', (e) => erros.push(quem + ' pageerror: ' + e.message));
  pagina.on('console', (m) => {
    if (m.type() === 'error' && /Content Security Policy|CSP/i.test(m.text())) {
      erros.push(quem + ' CSP: ' + m.text());
    }
  });
}

try {
  const ctxCel = await navegador.newContext({ ...devices['Pixel 7'] });
  const cel = await ctxCel.newPage();
  cel.setDefaultTimeout(10000);
  vigiar(cel, 'cel');

  await cel.route('**/api/lancamentos', async (route) => {
    if (route.request().method() !== 'POST') return route.continue();
    if (bloquearEnvios) return route.abort('failed');
    ordemEnvios.push('lancamento');
    return route.continue();
  });
  await cel.route('**/api/lancamentos/foto*', async (route) => {
    if (bloquearEnvios || bloquearFotos) return route.abort('failed');
    ordemEnvios.push('foto');
    return route.continue();
  });

  const pngGrande = criarPng(2000, 1000, 40, 130, 60);
  const png2 = criarPng(400, 300, 200, 120, 40);
  const png3 = criarPng(300, 400, 50, 90, 180);

  await cel.goto(BASE + '/');
  await cel.locator('.nomes__pessoa', { hasText: 'Trabalhador de teste' }).click();
  await cel.fill('#pin', '123456');
  await cel.click('#botao-entrar');
  await cel.waitForSelector('#tela-nova:not([hidden])');

  await caso('tirar foto, apagar e tirar 3 fotos', async () => {
    const semStyle = await cel.locator('#bloco-fotos [style]').count();
    igual(semStyle, 0, 'sem atributos style no bloco de fotos');
    igual(await cel.innerText('#tirar-foto'), 'Tirar foto', 'rótulo inicial');

    await cel.setInputFiles('#entrada-foto', { name: 'a.png', mimeType: 'image/png', buffer: pngGrande });
    await cel.waitForFunction(() => document.querySelectorAll('#lista-fotos .foto-miniatura').length === 1);
    igual(await cel.innerText('#tirar-foto'), 'Tirar outra foto', 'rótulo após 1ª foto');
    const src = await cel.getAttribute('#lista-fotos .foto-miniatura__img', 'src');
    verdade(src && src.startsWith('data:image/jpeg;base64,'), 'miniatura em data URL JPEG');

    await cel.click('#lista-fotos .foto-miniatura__remover');
    await cel.waitForFunction(() => document.querySelectorAll('#lista-fotos .foto-miniatura').length === 0);
    igual(await cel.innerText('#tirar-foto'), 'Tirar foto', 'rótulo volta ao apagar');

    for (const [nome, buf] of [['f1.png', pngGrande], ['f2.png', png2], ['f3.png', png3]]) {
      const antes = await cel.locator('#lista-fotos .foto-miniatura').count();
      await cel.setInputFiles('#entrada-foto', { name: nome, mimeType: 'image/png', buffer: buf });
      await cel.waitForFunction((n) => document.querySelectorAll('#lista-fotos .foto-miniatura').length === n, antes + 1);
    }
    verdade(await cel.locator('#tirar-foto').isHidden(), 'botão some na 3ª foto');
  });

  await caso('preenche anotação, recarrega com fotos e envia offline', async () => {
    // Recarrega para provar que as fotos do rascunho ficam no IndexedDB.
    await cel.reload();
    await cel.waitForSelector('#tela-nova:not([hidden])');
    await cel.waitForFunction(() => document.querySelectorAll('#lista-fotos .foto-miniatura').length === 3);

    await cel.locator('#lista-servicos .servico-cartao', { hasText: 'Roçada' }).click();
    await cel.selectOption('#area', { index: 1 });
    await cel.locator('#lista-talhoes input[type=checkbox]').first().check();
    await cel.click('#form-aplicacao button[type=submit]');
    await cel.waitForSelector('#tela-conferir:not([hidden])');
    const resumo = await cel.innerText('#resumo-conferir');
    verdade(/Fotos\s+3/.test(resumo), 'resumo deve mostrar Fotos 3: ' + resumo);

    bloquearEnvios = true;
    await cel.click('#confirmar-envio');
    await cel.waitForSelector('#aviso-fila:not([hidden])');
    await cel.waitForTimeout(300);
    igual(ordemEnvios, [], 'nada enviado enquanto sem sinal');

    // Recarrega ainda sem sinal: anotação e fotos continuam guardadas.
    await cel.reload();
    await cel.waitForSelector('#aviso-fila:not([hidden])');
  });

  await caso('sinal volta: anotação vai antes e aviso mostra fotos pendentes', async () => {
    bloquearEnvios = false;
    bloquearFotos = true;
    await cel.click('#enviar-agora');
    await cel.waitForFunction(() => /Faltam mandar 3 fotos/.test(document.querySelector('#texto-fila').textContent));
    igual(ordemEnvios, ['lancamento'], 'anotação deve chegar antes das fotos');

    await cel.click('[data-tela=tela-meus]');
    await cel.waitForFunction(() => /Faltam mandar 3 fotos/.test(document.querySelector('#lista-meus').textContent));
  });

  await caso('fotos chegam depois e "Meus" mostra contagem recebida', async () => {
    bloquearFotos = false;
    await cel.click('#enviar-agora');
    await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
    igual(ordemEnvios, ['lancamento', 'foto', 'foto', 'foto'], 'ordem anotação -> 3 fotos');

    await cel.click('[data-tela=tela-meus]');
    await cel.waitForFunction(() => /Esperando aprovação, com 3 fotos/.test(document.querySelector('#lista-meus').textContent));
  });

  await caso('admin vê as 3 fotos redimensionadas em /aprovacoes', async () => {
    const ctxAdm = await navegador.newContext({ viewport: { width: 1280, height: 900 } });
    const adm = await ctxAdm.newPage();
    adm.setDefaultTimeout(10000);
    vigiar(adm, 'adm');

    await adm.goto(BASE + '/aprovacoes');
    await adm.fill('#senha', 'admin1234');
    await adm.click('#form-entrar button[type=submit]');
    await adm.waitForSelector('#tela-fila:not([hidden])');
    await adm.waitForFunction(() => document.querySelectorAll('.cartao__foto img').length === 3);

    const dims = await adm.evaluate(() =>
      Array.from(document.querySelectorAll('.cartao__foto img')).map((img) => ({
        ok: img.complete && img.naturalWidth > 0,
        w: img.naturalWidth,
        h: img.naturalHeight,
      })),
    );
    verdade(dims.every((d) => d.ok), 'todas as imagens devem carregar: ' + JSON.stringify(dims));
    verdade(Math.max(dims[0].w, dims[0].h) <= 1600, 'imagem 2000px deve ser reduzida <= 1600px: ' + JSON.stringify(dims[0]));
  });

  await caso('sem erros JS nem violações CSP', async () => {
    igual(erros, [], 'erros no navegador');
  });
} finally {
  await navegador.close();
}

console.log(`\nResultado fotos.mjs: ${passou} passou, ${falhas.length} falhou.`);
if (falhas.length) process.exit(1);
