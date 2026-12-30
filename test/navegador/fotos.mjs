// Fotos que o trabalhador tira junto com a anotação: no celular, com sinal,
// sem sinal e com sinal ruim, e na tela de aprovações do administrador.
//
// Como rodar (precisa de Node 18+ e Playwright):
//   1. num terminal:  dart run bin/campo.dart --exemplo --porta=8095
//   2. noutro:        BASE=http://127.0.0.1:8095 node test/navegador/fotos.mjs
// Opcional: TELAS=pasta/para/capturas
//
// O servidor precisa estar recém-aberto com --exemplo (memória limpa).
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';

const { chromium, devices } = createRequire(import.meta.url)('playwright');

const BASE = process.env.BASE || 'http://127.0.0.1:8090';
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
function igual(atual, esperado, msg) {
  if (JSON.stringify(atual) !== JSON.stringify(esperado)) {
    throw new Error((msg || 'diferente') + ': veio ' + JSON.stringify(atual) + ', esperava ' + JSON.stringify(esperado));
  }
}
function verdade(v, msg) { if (!v) throw new Error(msg || 'esperava verdadeiro'); }

const navegador = await chromium.launch();
const erros = [];

// O que chegou ao servidor, e como está o sinal do celular para cada coisa:
// 'bom', 'sem' (a internet cai) ou 'lento' (fica subindo até soltar).
const chegou = [];
const sinal = { anotacao: 'bom', foto: 'bom' };
let tentativasDeFoto = 0;
let soltarFotos = [];

async function abrirCelular({ antes } = {}) {
  const contexto = await navegador.newContext({
    ...devices['Pixel 7'],
    deviceScaleFactor: TELAS ? 2 : devices['Pixel 7'].deviceScaleFactor,
  });
  const pagina = await contexto.newPage();
  pagina.setDefaultTimeout(8000);
  pagina.on('pageerror', (e) => erros.push(e.message));
  pagina.on('console', (m) => {
    if (/Content Security Policy/i.test(m.text())) erros.push(m.text());
  });
  if (antes) await pagina.addInitScript(antes);
  await pagina.clock.install();
  await pagina.route('**/api/lancamentos', async (rota) => {
    if (rota.request().method() !== 'POST') return rota.continue();
    if (sinal.anotacao === 'sem') return rota.abort('failed');
    chegou.push('anotação');
    return rota.continue();
  });
  await pagina.route('**/api/lancamentos/foto*', async (rota) => {
    tentativasDeFoto++;
    if (sinal.foto === 'lento') await new Promise((pronto) => soltarFotos.push(pronto));
    if (sinal.foto === 'sem') return rota.abort('failed');
    const resposta = await rota.fetch().catch(() => null);
    if (!resposta) return null;
    // O celular pode ter parado esta foto para passar uma anotação na frente.
    return rota.fulfill({ response: resposta }).then(() => chegou.push('foto'), () => {});
  });
  await pagina.goto(BASE + '/');
  return pagina;
}

async function entrar(pagina, nome, pin) {
  await pagina.locator('.nomes__pessoa', { hasText: nome }).click();
  await pagina.fill('#pin', pin);
  await pagina.click('#botao-entrar');
  await pagina.waitForSelector('#tela-nova:not([hidden])');
}

const cel = await abrirCelular();
await entrar(cel, 'Trabalhador de teste', '123456');

// Uma foto da câmera: vermelha em cima e azul embaixo, com o lugar em que foi
// feita. [orientacao] 6 é a do celular em pé, que grava a imagem deitada.
async function fotoDaCamera(largura, altura, orientacao = 1) {
  const base64 = await cel.evaluate(([l, a, deitada]) => {
    const tela = document.createElement('canvas');
    tela.width = l;
    tela.height = a;
    const pincel = tela.getContext('2d');
    pincel.fillStyle = '#c02020';
    pincel.fillRect(0, 0, l, a);
    pincel.fillStyle = '#2040c0';
    if (deitada) pincel.fillRect(l / 2, 0, l / 2, a);
    else pincel.fillRect(0, a / 2, l, a / 2);
    return tela.toDataURL('image/jpeg', 0.9).split(',')[1];
  }, [largura, altura, orientacao === 6]);
  const jpeg = Buffer.from(base64, 'base64');
  const exif = Buffer.alloc(56);
  exif.write('II*\0', 0, 'latin1');
  exif.writeUInt32LE(8, 4);
  exif.writeUInt16LE(2, 8);
  [0x0112, 3, 1, 0, orientacao, 0].forEach((v, i) => exif.writeUInt16LE(v, 10 + i * 2));
  [0x8825, 4, 1, 0, 38, 0, 0, 0].forEach((v, i) => exif.writeUInt16LE(v, 22 + i * 2));
  [1, 1, 2, 2, 0].forEach((v, i) => exif.writeUInt16LE(v, 38 + i * 2));
  exif.write('S', 48, 'latin1');
  const dados = Buffer.concat([Buffer.from('Exif\0\0', 'latin1'), exif]);
  const marca = Buffer.from([0xff, 0xe1, 0, dados.length + 2]);
  return Buffer.concat([jpeg.subarray(0, 2), marca, dados, jpeg.subarray(2)]);
}

const miniaturas = (pagina = cel) => pagina.locator('#lista-fotos img').count();

async function tirarFoto(imagem, pagina = cel) {
  const antes = await miniaturas(pagina);
  await pagina.setInputFiles('#entrada-foto', { name: 'foto.jpg', mimeType: 'image/jpeg', buffer: imagem });
  await pagina.waitForFunction((n) => {
    const fotos = [...document.querySelectorAll('#lista-fotos img')];
    return fotos.length === n && fotos.every((f) => f.naturalWidth);
  }, antes + 1);
}

async function preencher(pagina = cel) {
  if (await pagina.locator('#trocar-servico').isVisible()) await pagina.click('#trocar-servico');
  await pagina.locator('#lista-servicos .servico-cartao', { hasText: 'Roçada' }).click();
  await pagina.selectOption('#area', { index: 1 });
  await pagina.locator('#lista-talhoes input[type=checkbox]').first().check();
}

async function enviar(pagina = cel) {
  await pagina.click('#form-aplicacao button[type=submit]');
  await pagina.waitForSelector('#tela-conferir:not([hidden])');
  const resumo = await pagina.innerText('#resumo-conferir');
  await pagina.click('#confirmar-envio');
  await pagina.waitForSelector('#pos-envio:not([hidden])');
  return resumo;
}

const espera = (seletor, texto, pagina = cel) => pagina.waitForFunction(
  ([s, t]) => document.querySelector(s).textContent.includes(t), [seletor, texto]);
const semAviso = (pagina = cel) => pagina.waitForSelector('#aviso-fila', { state: 'hidden' });
const abrir = (tela, pagina = cel) => pagina.click(`nav [data-tela=${tela}]`);
const guardadasNoCelular = (pagina = cel) => pagina.evaluate(() => new Promise((pronto) => {
  const pedido = indexedDB.open('campo-fotos', 1);
  pedido.onsuccess = () => {
    pedido.result.transaction('fotos').objectStore('fotos').count().onsuccess = (e) => pronto(e.target.result);
  };
}));
async function captura(nome, pagina = cel) {
  if (TELAS) await pagina.screenshot({ path: `${TELAS}/${nome}.png`, fullPage: true });
}

const foto = await fotoDaCamera(900, 600);

console.log('\nCELULAR: tirar as fotos');

await caso('a foto do celular em pé aparece em pé e menor', async () => {
  igual(await cel.innerText('#tirar-foto'), 'Tirar foto');
  await tirarFoto(await fotoDaCamera(3000, 2000, 6));
  const medida = await cel.locator('#lista-fotos img').evaluate((i) => [i.naturalWidth, i.naturalHeight]);
  igual(medida, [1067, 1600]);
  igual(await cel.innerText('#tirar-foto'), 'Tirar outra foto');
});

await caso('dá para apagar, e com três o botão some', async () => {
  await tirarFoto(foto);
  await cel.locator('#lista-fotos button').nth(1).click();
  igual(await miniaturas(), 1, 'depois de apagar');
  verdade(await cel.locator('#tirar-foto').isVisible(), 'botão com uma foto');
  await tirarFoto(foto);
  await tirarFoto(foto);
  verdade(await cel.locator('#tirar-foto').isHidden(), 'botão continuou com três fotos');
});

await caso('as fotos ficam no rascunho depois de fechar o aplicativo', async () => {
  await preencher();
  await captura('foto-1-anotar');
  await cel.reload();
  await cel.waitForFunction(() => document.querySelectorAll('#lista-fotos img').length === 3);
});

console.log('\nCELULAR: sem sinal e com sinal ruim');

await caso('sem sinal, a anotação e as fotos ficam guardadas', async () => {
  sinal.anotacao = 'sem';
  sinal.foto = 'sem';
  const resumo = await enviar();
  verdade(/Fotos\s+3/.test(resumo), 'a conferência não mostra as fotos: ' + resumo);
  await espera('#pos-envio-texto', 'Guardado no celular');
  igual(await miniaturas(), 0, 'as fotos ficaram na anotação seguinte');
  await cel.reload();
  await abrir('tela-meus');
  await espera('#lista-meus', 'Com 3 fotos.');
  igual([chegou, tentativasDeFoto], [[], 0], 'foi foto antes da anotação');
  igual(await guardadasNoCelular(), 3);
});

await caso('quando o sinal volta, a anotação vai primeiro', async () => {
  sinal.anotacao = 'bom';
  sinal.foto = 'lento';
  await cel.click('#enviar-agora');
  await espera('#texto-fila', 'Faltam mandar 3 fotos. Vão sozinhas quando tiver sinal.');
  await espera('#lista-meus', 'Esperando aprovação');
  await espera('#lista-meus', 'Faltam mandar 3 fotos.');
  igual(chegou, ['anotação']);
  await captura('foto-2-meus');
});

await caso('outra anotação passa na frente da foto que está subindo', async () => {
  await abrir('tela-nova');
  await preencher();
  await enviar();
  await espera('#pos-envio-texto', 'Enviado para o administrador conferir.');
  igual(chegou, ['anotação', 'anotação']);
});

await caso('com sinal ruim, não fica gastando a internet', async () => {
  sinal.foto = 'sem';
  soltarFotos.forEach((soltar) => soltar());
  await cel.waitForTimeout(300);
  const antes = tentativasDeFoto;
  await cel.clock.fastForward('02:00');
  await cel.waitForTimeout(300);
  igual(tentativasDeFoto, antes, 'tentou de novo antes da hora');
  await cel.clock.fastForward('04:00');
  await cel.waitForTimeout(300);
  igual(tentativasDeFoto, antes + 1, 'não tentou de novo depois de cinco minutos');
});

await caso('"Enviar agora" manda as três, e "Meus" conta', async () => {
  sinal.foto = 'bom';
  await cel.click('#enviar-agora');
  await semAviso();
  igual(chegou, ['anotação', 'anotação', 'foto', 'foto', 'foto']);
  await abrir('tela-meus');
  await espera('#lista-meus', 'Esperando aprovação, com 3 fotos');
  igual(await guardadasNoCelular(), 0, 'fotos que já foram continuam no celular');
});

console.log('\nCELULAR: corrigir, repetir e trocar de pessoa');

await caso('anotação não aceita: "Corrigir" traz a foto de volta', async () => {
  await abrir('tela-nova');
  await preencher();
  await tirarFoto(foto);
  await cel.route('**/api/lancamentos', (rota) => (rota.request().method() === 'POST'
    ? rota.fulfill({ status: 400, json: { erro: 'Talhão: não existe mais.' } })
    : rota.fallback()), { times: 1 });
  await enviar();
  await espera('#pos-envio-texto', 'Não foi aceito');
  await abrir('tela-meus');
  await cel.locator('#lista-meus button', { hasText: 'Corrigir' }).first().click();
  await cel.waitForFunction(() => document.querySelectorAll('#lista-fotos img').length === 1);
  chegou.length = 0;
  await enviar();
  await cel.waitForFunction(() => document.querySelector('#pos-envio-texto').textContent.startsWith('Enviado'));
  await semAviso();
  igual(chegou, ['anotação', 'foto']);
});

await caso('o mesmo serviço em outro talhão não repete a foto', async () => {
  await cel.click('#lancar-outro-talhao');
  igual(await miniaturas(), 0);
});

await caso('arquivo que não é foto é avisado, e a anotação segue', async () => {
  await cel.setInputFiles('#entrada-foto', { name: 'x.jpg', mimeType: 'image/jpeg', buffer: Buffer.from('nada') });
  await espera('#erro-foto', 'Não deu para usar esta foto. Tire outra.');
  igual(await miniaturas(), 0);
  verdade(await cel.locator('#tirar-foto').isEnabled(), 'botão ficou travado');
});

await caso('a foto não segura quem quer sair nem vai por outra pessoa', async () => {
  sinal.foto = 'sem';
  await preencher();
  await tirarFoto(foto);
  await enviar();
  await espera('#texto-fila', 'Falta mandar 1 foto.');
  await cel.click('#sair');
  await espera('#mensagem', 'Falta mandar 1 foto. Vai sozinha quando você entrar de novo neste celular.');
  sinal.foto = 'bom';
  const antes = tentativasDeFoto;
  await entrar(cel, 'Segundo trabalhador', '654321');
  await cel.waitForTimeout(300);
  igual(tentativasDeFoto, antes, 'mandou a foto de quem saiu');
  await cel.click('#sair');
  await entrar(cel, 'Trabalhador de teste', '123456');
  await abrir('tela-meus');
  await semAviso();
  igual(tentativasDeFoto, antes + 1);
});

await caso('foto de rascunho trocado é apagada do celular', async () => {
  await abrir('tela-nova');
  await tirarFoto(foto);
  await cel.evaluate(() => localStorage.removeItem('campo.rascunho'));
  await cel.reload();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  await cel.waitForTimeout(300);
  igual([await miniaturas(), await guardadasNoCelular()], [0, 0]);
});

for (const [nome, antes] of [
  ['sem lugar para fotos', () => { Object.defineProperty(window, 'indexedDB', { value: undefined }); }],
  ['cheio', () => {
    const guardar = IDBObjectStore.prototype.put;
    IDBObjectStore.prototype.put = function (...a) {
      const pedido = guardar.apply(this, a);
      this.transaction.abort();
      return pedido;
    };
  }],
]) {
  await caso('celular ' + nome + ': avisa, e a anotação vai sem a foto', async () => {
    const outro = await abrirCelular({ antes });
    await entrar(outro, 'Trabalhador de teste', '123456');
    await preencher(outro);
    await outro.setInputFiles('#entrada-foto', { name: 'foto.jpg', mimeType: 'image/jpeg', buffer: foto });
    await espera('#erro-foto', 'Não deu para guardar esta foto no celular. A anotação pode ir sem ela.', outro);
    if (nome === 'cheio') await captura('foto-3-celular-cheio', outro);
    await enviar(outro);
    await espera('#pos-envio-texto', 'Enviado para o administrador conferir.', outro);
    await outro.context().close();
  });
}

console.log('\nADMINISTRADOR: aprovações no celular');

await caso('vê as fotos em pé, abre grande e sem o lugar em que foram feitas', async () => {
  const adm = await abrirCelular();
  await adm.goto(BASE + '/aprovacoes');
  await adm.fill('#senha', 'admin1234');
  await adm.click('#form-entrar button[type=submit]');
  const cartao = adm.locator('.cartao', { has: adm.locator('.fotos img >> nth=2') });
  await cartao.scrollIntoViewIfNeeded();
  await cartao.locator('.fotos img').first().evaluate((i) => i.decode());
  const [link] = await cartao.locator('.fotos a').evaluateAll((a) => a.map((x) => x.href));
  const vista = await adm.evaluate(async (endereco) => {
    const bytes = new Uint8Array(await (await fetch(endereco)).arrayBuffer());
    const imagem = new Image();
    imagem.src = endereco;
    await imagem.decode();
    const tela = document.createElement('canvas');
    tela.width = 1;
    tela.height = 2;
    const pincel = tela.getContext('2d');
    pincel.drawImage(imagem, 0, 0, 1, 2);
    const [emCima, embaixo] = [pincel.getImageData(0, 0, 1, 1).data, pincel.getImageData(0, 1, 1, 1).data];
    return {
      medida: [imagem.naturalWidth, imagem.naturalHeight],
      exif: new TextDecoder('latin1').decode(bytes).includes('Exif'),
      vermelhoEmCima: emCima[0] > emCima[2],
      azulEmbaixo: embaixo[2] > embaixo[0],
    };
  }, link);
  igual(vista, { medida: [1067, 1600], exif: false, vermelhoEmCima: true, azulEmbaixo: true });
  if (TELAS) await cartao.screenshot({ path: `${TELAS}/foto-4-aprovar-celular.png` });
  await adm.context().close();
});

await caso('nenhum erro na página', async () => igual(erros, []));

await navegador.close();
console.log(`\n${passou} passaram, ${falhas.length} falharam`);
if (falhas.length) {
  console.log('Falhas: ' + falhas.join(' | '));
  process.exit(1);
}
