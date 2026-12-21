// Bateria de testes no navegador de verdade: simula um trabalhador perdido
// no celular e o administrador na tela de aprovações.
//
// Como rodar (precisa de Node 18+ e Playwright):
//   1. num terminal:  dart run bin/campo.dart --exemplo
//   2. noutro:        npm install playwright && npx playwright install chromium
//                     node test/navegador/usuario_perdido.mjs
// Opcional: BASE=http://127.0.0.1:8090  TELAS=pasta/para/capturas
//
// O servidor precisa estar recém-aberto com --exemplo (memória limpa): os
// testes contam quantos lançamentos chegaram.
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
    if (process.env.DEPURAR) {
      for (const [p, q] of [[typeof adm !== 'undefined' ? adm : null, 'adm'], [typeof cel !== 'undefined' ? cel : null, 'cel']]) {
        if (p) await p.screenshot({ path: `/tmp/falha-${falhas.length}-${q}.png`, fullPage: true }).catch(() => {});
      }
    }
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

function vigiar(pagina, quem) {
  pagina.on('pageerror', (e) => errosJs.push(quem + ': ' + e.message));
  pagina.on('dialog', (d) => { errosJs.push(quem + ': abriu janela ' + d.message()); d.dismiss(); });
}

// ---------- Conferência direta no servidor (administrador pela API) ----------
const ctxApi = await navegador.newContext();
const api = await ctxApi.newPage();
await api.goto(BASE + '/aprovacoes');
async function apiAdmin(metodo, caminho, dados) {
  return api.evaluate(async ([m, c, d]) => {
    const r = await fetch(c, { method: m, headers: d ? { 'Content-Type': 'application/json' } : {}, body: d ? JSON.stringify(d) : undefined });
    return { status: r.status, corpo: await r.json().catch(() => null) };
  }, [metodo, caminho, dados]);
}
{
  const pessoas = (await apiAdmin('GET', '/api/pessoas')).corpo;
  const chefe = pessoas.find((p) => p.papel === 'administrador');
  const r = await apiAdmin('POST', '/api/entrar', { usuarioId: chefe.id, segredo: 'admin1234' });
  if (r.status !== 200) throw new Error('administrador de teste não entrou: ' + JSON.stringify(r.corpo));
}

// ---------- Administrador (tela) ----------
const ctxAdmin = await navegador.newContext({ viewport: { width: 1280, height: 900 }, deviceScaleFactor: TELAS ? 2 : 1 });
const adm = await ctxAdmin.newPage();
adm.setDefaultTimeout(8000);
vigiar(adm, 'admin');
await adm.goto(BASE + '/aprovacoes');
async function lancamentosNoServidor() {
  const r = await apiAdmin('GET', '/api/admin/lancamentos?situacao=todos');
  return r.corpo;
}

// ---------- Celular ----------
const ctxCel = await navegador.newContext({ ...devices['Pixel 7'], deviceScaleFactor: TELAS ? 2 : devices['Pixel 7'].deviceScaleFactor });
const cel = await ctxCel.newPage();
cel.setDefaultTimeout(8000);
vigiar(cel, 'celular');
const msg = () => cel.locator('#mensagem').innerText();
const visivel = (sel) => cel.locator(sel).isVisible();
async function talhoesVisiveis() {
  return cel.locator('#lista-talhoes label:not(.marcar--outro) span').allInnerTexts();
}
async function conferir() { await cel.click('#form-aplicacao button[type=submit]'); }

console.log('\nCELULAR: entrar');
await cel.goto(BASE + '/');

await caso('lista mostra só trabalhadores (sem administrador)', async () => {
  await cel.waitForSelector('#lista-pessoas button');
  const nomes = await cel.locator('#lista-pessoas button').allInnerTexts();
  verdade(nomes.includes('Trabalhador de teste') && !nomes.some((n) => /Administrador/.test(n)), nomes.join(','));
  await foto(cel, 'cel-1-entrar');
});

await caso('PIN curto avisa que são 6 números (sem gastar tentativa)', async () => {
  await cel.click('#lista-pessoas button:has-text("Trabalhador de teste")');
  await cel.fill('#pin', '123');
  await cel.click('#botao-entrar');
  verdade((await msg()).includes('6 números'), await msg());
});

await caso('PIN errado mostra erro e limpa o campo', async () => {
  await cel.fill('#pin', '000000');
  await cel.click('#botao-entrar');
  await cel.waitForFunction(() => /errado|bloquead/i.test(document.querySelector('#mensagem').textContent));
  igual(await cel.inputValue('#pin'), '', 'PIN não foi limpo');
});

await caso('Mostrar PIN mostra os números e esconde de novo', async () => {
  await cel.fill('#pin', '123');
  await cel.click('#mostrar-pin');
  igual(await cel.getAttribute('#pin', 'type'), 'text', 'depois de Mostrar');
  igual(await cel.getAttribute('#mostrar-pin', 'aria-pressed'), 'true', 'aria-pressed');
  await cel.click('#mostrar-pin');
  igual(await cel.getAttribute('#pin', 'type'), 'password', 'depois de Esconder');
  await cel.click('#mostrar-pin'); // fica visível: "Não sou eu" e entrar escondem
});

await caso('"Não sou eu" volta para a lista de nomes', async () => {
  await cel.click('#trocar-pessoa');
  await cel.waitForSelector('#lista-pessoas button');
  verdade(await cel.locator('#form-pin').isHidden(), 'formulário do PIN continuou');
});

await caso('PIN certo entra na tela Nova', async () => {
  await cel.click('#lista-pessoas button:has-text("Trabalhador de teste")');
  await cel.fill('#pin', '123456');
  await cel.click('#botao-entrar');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  igual(await cel.getAttribute('#pin', 'type'), 'password', 'PIN ficou visível depois de entrar');
});

console.log('\nCELULAR: formulário com usuário perdido');

await caso('enviar tudo em branco aponta a área primeiro', async () => {
  await conferir();
  verdade((await msg()).includes('área'), await msg());
  verdade(await cel.locator('#bloco-onde.com-erro').count() === 1, 'bloco da área não ficou marcado');
});

await caso('sem área escolhida não aparece talhão nenhum', async () => {
  igual(await talhoesVisiveis(), [], 'talhões sem área');
});

await caso('escolher a área mostra só os talhões dela', async () => {
  await cel.selectOption('#area', { label: 'Sede' });
  const t = await talhoesVisiveis();
  verdade(t.some((x) => x.startsWith('Chico1')) && !t.some((x) => /Encosta|Baixada/.test(x)), t.join(','));
});

await caso('trocar de área desmarca o talhão da área anterior', async () => {
  await cel.check('#lista-talhoes input[type=checkbox] >> nth=0');
  await cel.selectOption('#area', { label: 'Bela Vista' });
  const t = await talhoesVisiveis();
  verdade(t.some((x) => x.startsWith('Encosta 1')) && !t.some((x) => /Chico/.test(x)), t.join(','));
  await cel.selectOption('#area', { label: 'Sede' });
  igual(await cel.locator('#lista-talhoes input[name=talhao]:checked').count(), 0, 'talhão continuou marcado');
});

await caso('preencher fora de ordem (produto antes da área) e esquecer o talhão', async () => {
  await cel.selectOption('.produto__insumo >> nth=0', { label: 'Orkestra SC' });
  await cel.fill('.produto__qtd >> nth=0', '1,5');
  await cel.selectOption('#operacao', { index: 1 });
  await cel.check('#lista-aplicadores input[name=aplicadores] >> nth=0');
  await conferir();
  verdade((await msg()).includes('talhão'), await msg());
});

await caso('quantidade com letra é recusada com explicação', async () => {
  await cel.check('#lista-talhoes input[name=talhao] >> nth=0');
  await cel.fill('.produto__qtd >> nth=0', 'um e meio');
  await conferir();
  verdade((await msg()).includes('não é um número'), await msg());
});

await caso('quantidade zero ou negativa é recusada', async () => {
  await cel.fill('.produto__qtd >> nth=0', '0');
  await conferir();
  verdade((await msg()).includes('maior que zero'), await msg());
  await cel.fill('.produto__qtd >> nth=0', '-2');
  await conferir();
  verdade(/número|maior que zero/.test(await msg()), await msg());
});

await caso('o mesmo produto duas vezes pede para somar', async () => {
  await cel.fill('.produto__qtd >> nth=0', '1,5');
  await cel.click('#mais-produto');
  await cel.selectOption('.produto__insumo >> nth=1', { label: 'Orkestra SC' });
  await cel.fill('.produto__qtd >> nth=1', '1');
  await conferir();
  verdade((await msg()).includes('duas vezes'), await msg());
  await cel.click('.produto__remover >> nth=1');
  igual(await cel.locator('.produto').count(), 1, 'produto não saiu');
});

await caso('com um produto só, não dá para tirar o último', async () => {
  verdade(!(await cel.locator('.produto__remover').isVisible()), 'botão de tirar aparece no único produto');
});

await caso('dia no futuro é recusado', async () => {
  await cel.evaluate(() => {
    const d = document.querySelector('#data');
    d.removeAttribute('max');
    d.value = '2099-01-01';
    d.dispatchEvent(new Event('change'));
  });
  await conferir();
  verdade((await msg()).includes('depois de hoje'), await msg());
  await cel.evaluate(() => {
    const d = document.querySelector('#data');
    const agora = new Date();
    const local = agora.getFullYear() + '-' + String(agora.getMonth() + 1).padStart(2, '0') + '-' + String(agora.getDate()).padStart(2, '0');
    d.value = d.max || local;
    d.dispatchEvent(new Event('change'));
  });
});

await caso('dia apagado é recusado', async () => {
  const antes = await cel.inputValue('#data');
  await cel.fill('#data', '');
  await cel.dispatchEvent('#data', 'change');
  await conferir();
  verdade((await msg()).includes('dia'), await msg());
  await cel.fill('#data', antes);
  await cel.dispatchEvent('#data', 'change');
});

await caso('tanques negativo é recusado', async () => {
  await cel.fill('#tanques', '-3');
  await conferir();
  verdade((await msg()).includes('tanques'), await msg());
  await cel.fill('#tanques', '');
});

await caso('você já vem marcado em "Quem aplicou" e não dá para desmarcar', async () => {
  const eu = cel.locator('#lista-pessoas-aplicaram input[name=pessoas]:disabled');
  igual(await eu.count(), 1, 'quem enviou');
  verdade(await eu.isChecked(), 'não está marcado');
});

await caso('mais de um equipamento e mais de uma pessoa', async () => {
  await cel.check('#lista-aplicadores input[name=aplicadores] >> nth=1');
  await cel.check('#lista-pessoas-aplicaram input[name=pessoas]:not(:disabled) >> nth=0');
  igual(await cel.locator('#lista-aplicadores input[name=aplicadores]:checked').count(), 2, 'equipamentos');
});

await caso('quantidade absurda vira aviso na conferência (não bloqueia)', async () => {
  await cel.fill('.produto__qtd >> nth=0', '900');
  await conferir();
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  verdade((await cel.locator('#avisos-conferir').innerText()).includes('Parece muito'), 'sem aviso');
});

await caso('botão Voltar do celular volta ao formulário com tudo preenchido', async () => {
  await cel.goBack();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  igual(await cel.inputValue('.produto__qtd >> nth=0'), '900', 'perdeu a quantidade');
  igual(await cel.locator('#lista-aplicadores input[name=aplicadores]:checked').count(), 2, 'perdeu os equipamentos');
  await cel.fill('.produto__qtd >> nth=0', '1,5');
});

await caso('fechar e abrir a página guarda o rascunho', async () => {
  await cel.reload();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  verdade(await visivel('#aviso-rascunho'), 'sem aviso de rascunho');
  igual(await cel.inputValue('.produto__qtd >> nth=0'), '1,5', 'perdeu a quantidade');
  igual(await cel.locator('#lista-talhoes input[name=talhao]:checked').count(), 1, 'perdeu o talhão');
});

await caso('toque duplo em "Está certo, enviar" manda uma vez só', async () => {
  await cel.fill('#observacao', '<img src=x onerror="window.invadiu=1">');
  await cel.dispatchEvent('#observacao', 'input');
  await conferir();
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  await foto(cel, 'cel-3-conferir');
  await cel.locator('#confirmar-envio').dblclick();
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  const lista = await lancamentosNoServidor();
  igual(lista.length, 1, 'lançamentos no servidor');
  igual(lista[0].aplicadorIds.length, 2, 'equipamentos');
  igual(lista[0].trabalhadorIds.length, 2, 'pessoas');
  verdade(!(await visivel('#aviso-rascunho')), 'rascunho não foi limpo');
});

await caso('observação com HTML aparece como texto, sem executar', async () => {
  await cel.click('[data-tela=tela-meus]');
  await cel.waitForSelector('#lista-meus .lancamento--pendente');
  igual(await cel.evaluate(() => window.invadiu || 0), 0, 'código executou');
});

await caso('botão Voltar em "Meus" volta para "Nova" sem sair do site', async () => {
  await cel.goBack();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  verdade(cel.url().startsWith(BASE), cel.url());
});

console.log('\nCELULAR: "Outro" em todas as listas');

await caso('área "Outra" esconde os talhões e pede o nome do talhão', async () => {
  await cel.selectOption('#area', 'Outra área (não está na lista)'.length ? '__outro__' : '');
  verdade(await visivel('#area-outro'), 'campo da área');
  verdade(await visivel('#talhao-outro'), 'campo do talhão');
  igual(await talhoesVisiveis(), [], 'talhões');
  await conferir();
  verdade((await msg()).includes('nome da área'), await msg());
});

await caso('"Outro" marcado sem texto em cada lista é cobrado', async () => {
  await cel.fill('#area-outro', 'Retiro');
  await cel.dispatchEvent('#area-outro', 'input');
  await conferir();
  verdade((await msg()).includes('talhão'), await msg());
  await cel.fill('#talhao-outro', 'Baixada do córrego');
  await cel.dispatchEvent('#talhao-outro', 'input');
  await cel.selectOption('#operacao', '__outro__');
  await conferir();
  verdade((await msg()).includes('trabalho'), await msg());
  await cel.fill('#operacao-outro', 'Capina química');
  await cel.dispatchEvent('#operacao-outro', 'input');
  await cel.check('#lista-aplicadores input[name=aplicadores-outro]');
  await conferir();
  verdade((await msg()).includes('equipamento'), await msg());
  await cel.fill('#aplicador-outro', 'Bomba do vizinho');
  await cel.dispatchEvent('#aplicador-outro', 'input');
  await cel.check('#lista-pessoas-aplicaram input[name=pessoas-outro]');
  await conferir();
  verdade((await msg()).includes('quem mais aplicou'), await msg());
  await cel.fill('#pessoa-outro', 'Zé da diária');
  await cel.dispatchEvent('#pessoa-outro', 'input');
  await cel.selectOption('.produto__insumo >> nth=0', '__outro__');
  await cel.fill('.produto__qtd >> nth=0', '2');
  await conferir();
  verdade((await msg()).includes('nome do produto'), await msg());
  await cel.fill('.produto__nome-outro >> nth=0', 'Roundup');
  await cel.dispatchEvent('.produto__nome-outro >> nth=0', 'input');
  await foto(cel, 'cel-2-nova-com-outros');
});

await caso('conferência avisa o que vai como "Outro" e envia', async () => {
  await conferir();
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  verdade((await cel.locator('#avisos-conferir').innerText()).includes('Retiro'), 'sem aviso de Outro');
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  const l = (await lancamentosNoServidor())[0];
  igual([l.areaOutro, l.talhaoOutro, l.operacaoOutro, l.aplicadorOutro, l.trabalhadorOutro],
    ['Retiro', 'Baixada do córrego', 'Capina química', 'Bomba do vizinho', 'Zé da diária'], 'outros');
  igual(l.foraDoCadastro.length, 5, 'itens fora do cadastro');
});

console.log('\nCELULAR: sinal');

async function preencherSimples(qtd) {
  await cel.click('[data-tela=tela-nova]');
  if (await cel.locator('#limpar-rascunho').isVisible()) await cel.click('#limpar-rascunho');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.check('#lista-talhoes input[name=talhao] >> nth=0');
  await cel.selectOption('#operacao', { index: 1 });
  await cel.check('#lista-aplicadores input[name=aplicadores] >> nth=0');
  await cel.selectOption('.produto__insumo >> nth=0', { label: 'Boro Super' });
  await cel.fill('.produto__qtd >> nth=0', qtd);
  await cel.dispatchEvent('.produto__qtd >> nth=0', 'input');
}

await caso('sem sinal: guarda no celular e manda quando o sinal volta', async () => {
  await ctxCel.setOffline(true);
  await cel.evaluate(() => window.dispatchEvent(new Event('offline')));
  await preencherSimples('3');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForSelector('#aviso-fila:not([hidden])');
  verdade(await visivel('#aviso-offline'), 'sem aviso de sem sinal');
  igual(await cel.locator('#qtd-fila').innerText(), '1', 'fila');
  await foto(cel, 'cel-4-sem-sinal');
  await ctxCel.setOffline(false);
  await cel.evaluate(() => window.dispatchEvent(new Event('online')));
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden, null, { timeout: 15000 });
  igual((await lancamentosNoServidor()).length, 3, 'lançamentos');
});

await caso('sinal cai depois de chegar no servidor: reenvio não duplica', async () => {
  let cortou = false;
  await cel.route('**/api/lancamentos', async (rota) => {
    if (!cortou && rota.request().method() === 'POST') {
      cortou = true;
      await rota.fetch(); // chega no servidor...
      await rota.abort('connectionreset'); // ...mas a resposta se perde
    } else {
      await rota.continue();
    }
  });
  await preencherSimples('4');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => !document.querySelector('#aviso-fila').hidden);
  igual((await lancamentosNoServidor()).length, 4, 'chegou uma vez');
  await cel.click('#enviar-agora');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  igual((await lancamentosNoServidor()).length, 4, 'duplicou no reenvio');
  await cel.unroute('**/api/lancamentos');
});

await caso('servidor fora do ar (500): fica guardado para depois', async () => {
  await cel.route('**/api/lancamentos', (rota) => rota.request().method() === 'POST'
    ? rota.fulfill({ status: 502, body: 'Bad Gateway' }) : rota.continue());
  await preencherSimples('5');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => !document.querySelector('#aviso-fila').hidden);
  await cel.unroute('**/api/lancamentos');
  await cel.click('#enviar-agora');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  igual((await lancamentosNoServidor()).length, 5, 'lançamentos');
});

await caso('lista velha no celular (talhão apagado): abre para corrigir', async () => {
  await cel.evaluate(() => {
    const c = JSON.parse(localStorage.getItem('campo.cadastro'));
    c.talhoes.push({ id: 9999, nome: 'Talhão apagado', hectares: 1, areaId: c.areas[0].id, area: c.areas[0].nome });
    localStorage.setItem('campo.cadastro', JSON.stringify(c));
  });
  await cel.route('**/api/cadastro', (rota) => rota.abort()); // sem sinal para atualizar a lista
  await cel.reload();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.check('#lista-talhoes label:has-text("Talhão apagado") input');
  await cel.selectOption('#operacao', { index: 1 });
  await cel.check('#lista-aplicadores input[name=aplicadores] >> nth=0');
  await cel.selectOption('.produto__insumo >> nth=0', { label: 'Boro Super' });
  await cel.fill('.produto__qtd >> nth=0', '1');
  await cel.dispatchEvent('.produto__qtd >> nth=0', 'input');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.click('[data-tela=tela-meus]');
  await cel.waitForSelector('#lista-meus .lancamento--erro');
  await foto(cel, 'cel-5-meus-com-erro');
  await cel.unroute('**/api/cadastro');
  await cel.click('#lista-meus .lancamento--erro >> text=Abrir para corrigir');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  verdade((await msg()).includes('Corrija'), await msg());
  igual(await cel.inputValue('.produto__qtd >> nth=0'), '1', 'não voltou para o formulário');
});

await caso('descartar pede segundo toque', async () => {
  await cel.evaluate(() => {
    const f = JSON.parse(localStorage.getItem('campo.fila') || '[]');
    const u = JSON.parse(localStorage.getItem('campo.usuario'));
    f.push({ codigo: 'descartar-0001', usuarioId: u.id, data: '2026-12-01', areaId: 1, talhaoIds: [1], operacaoId: 1, aplicadorIds: [1], trabalhadorIds: [u.id], itens: [{ insumoId: 1, quantidade: 1, unidade: 'L' }], erro: 'teste' });
    localStorage.setItem('campo.fila', JSON.stringify(f));
  });
  await cel.click('[data-tela=tela-meus]');
  const botao = cel.locator('#lista-meus .lancamento--erro button:has-text("Descartar")');
  await botao.click();
  verdade((await cel.locator('#lista-meus .lancamento--erro').count()) === 1, 'sumiu no primeiro toque');
  await cel.locator('#lista-meus .lancamento--erro button:has-text("Toque de novo")').click();
  await cel.waitForFunction(() => !document.querySelector('#lista-meus .lancamento--erro'));
});

await caso('não deixa sair com coisa guardada no celular', async () => {
  await ctxCel.setOffline(true);
  await preencherSimples('2');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.click('#sair');
  verdade((await msg()).includes('Envie antes de sair'), await msg());
  verdade(await visivel('#tela-nova'), 'saiu');
});

await caso('sessão vencida: pede para entrar de novo e não perde o guardado', async () => {
  await ctxCel.clearCookies();
  await ctxCel.setOffline(false);
  await cel.evaluate(() => window.dispatchEvent(new Event('online')));
  await cel.waitForSelector('#tela-entrar:not([hidden])');
  verdade((await msg()).includes('Entre de novo'), await msg());
  igual(await cel.evaluate(() => JSON.parse(localStorage.getItem('campo.fila')).length), 1, 'perdeu a fila');
});

await caso('outra pessoa no mesmo celular não envia o lançamento alheio', async () => {
  await cel.click('#lista-pessoas button:has-text("Segundo trabalhador")');
  await cel.fill('#pin', '654321');
  await cel.click('#botao-entrar');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  await cel.waitForTimeout(800);
  igual((await lancamentosNoServidor()).length, 5, 'enviou o lançamento de outra pessoa');
  await cel.click('[data-tela=tela-meus]');
  await cel.waitForSelector('#lista-meus .lancamento--outro');
});

await caso('o dono volta, entra e o guardado vai sozinho', async () => {
  await ctxCel.clearCookies();
  await cel.reload();
  await cel.click('#lista-pessoas button:has-text("Trabalhador de teste")');
  await cel.fill('#pin', '123456');
  await cel.click('#botao-entrar');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden, null, { timeout: 15000 });
  igual((await lancamentosNoServidor()).length, 6, 'lançamentos');
});

console.log('\nADMINISTRADOR');
const amsg = () => adm.locator('#mensagem').innerText();
const limparMsg = () => adm.evaluate(() => { const m = document.querySelector('#mensagem'); m.textContent = ''; m.hidden = true; });

await caso('senha errada não entra', async () => {
  await adm.reload();
  await adm.waitForSelector('#tela-entrar:not([hidden])');
  await adm.fill('#senha', 'errada123');
  await adm.click('#form-entrar button[type=submit]');
  await adm.waitForFunction(() => !document.querySelector('#mensagem').hidden);
});

await caso('Mostrar senha do administrador', async () => {
  await adm.fill('#senha', 'admin1234');
  await adm.click('#mostrar-senha');
  igual(await adm.getAttribute('#senha', 'type'), 'text');
  await adm.click('#mostrar-senha');
  igual(await adm.getAttribute('#senha', 'type'), 'password');
  await adm.click('#mostrar-senha');
});

await caso('senha certa mostra a fila com os pendentes', async () => {
  await adm.fill('#senha', 'admin1234');
  await adm.click('#form-entrar button[type=submit]');
  await adm.waitForSelector('#tela-fila:not([hidden]) .cartao');
  igual(await adm.getAttribute('#senha', 'type'), 'password', 'senha ficou visível');
  const pendentes = (await apiAdmin('GET', '/api/admin/lancamentos')).corpo.length;
  igual(await adm.locator('#lista .cartao').count(), pendentes, 'cartões na tela');
});

const cartaoOutros = () => adm.locator('#lista .cartao', { hasText: 'Retiro' });

await caso('lançamento com "Outros" aparece em amarelo, com etiqueta', async () => {
  verdade((await cartaoOutros().locator('.etiqueta--outro').count()) >= 1, 'sem etiqueta');
  igual(await cartaoOutros().locator('.resolver-outro').count(), 4, 'caixas para resolver');
  await cartaoOutros().scrollIntoViewIfNeeded();
  await foto(adm, 'adm-1-fila-com-outros');
});

await caso('aprovar sem resolver os "Outros" é barrado', async () => {
  await cartaoOutros().locator('.cartao__taxa').fill('100');
  await cartaoOutros().locator('.cartao__aprovar').click();
  verdade((await amsg()).includes('amarelo'), await amsg());
});

await caso('cadastrar talhão sem hectares avisa', async () => {
  const caixa = cartaoOutros().locator('.cartao__outro-talhao .resolver-outro');
  await caixa.locator('button:has-text("Cadastrar e usar")').click();
  await adm.waitForFunction(() => /hectares/i.test(document.querySelector('#mensagem').textContent));
});

await caso('cadastrar na hora: área nova + talhão, trabalho, equipamento e produto', async () => {
  const c = cartaoOutros();
  const talhao = c.locator('.cartao__outro-talhao .resolver-outro');
  await talhao.locator('input >> nth=1').fill('2,5');
  await talhao.locator('button:has-text("Cadastrar e usar")').click();
  await adm.waitForFunction(() => document.querySelector('.cartao__outro-talhao .resolver-outro--ok'));
  await c.locator('.cartao__outro-operacao button:has-text("Cadastrar e usar")').click();
  await c.locator('.cartao__outro-operacao .resolver-outro--ok').waitFor();
  await c.locator('.cartao__outro-aplicador button:has-text("Cadastrar e usar")').click();
  await c.locator('.cartao__outro-aplicador .resolver-outro--ok').waitFor();
  const produto = c.locator('.linha-produto .resolver-outro');
  await produto.locator('input >> nth=1').fill('Herbicida');
  await produto.locator('button:has-text("Cadastrar e usar")').click();
  await c.locator('.linha-produto .resolver-outro--ok').waitFor();
  igual(await c.locator('.cartao__talhoes input:checked').count(), 1, 'talhão novo marcado');
  await foto(adm, 'adm-2-outros-resolvidos');
});

await caso('aprovar com os "Outros" resolvidos vira aplicação', async () => {
  const c = cartaoOutros();
  await limparMsg();
  await c.locator('.cartao__taxa').fill('100');
  await c.locator('.cartao__aprovar').click();
  await adm.waitForFunction(() => /aprovado/.test(document.querySelector('#mensagem').textContent));
});

await caso('calda absurda pede "Aprovar mesmo assim" e aprova', async () => {
  const c = adm.locator('#lista .cartao').first();
  await limparMsg();
  await c.locator('.cartao__taxa').fill('5000');
  await c.locator('.cartao__aprovar').click();
  await c.locator('.cartao__fora-do-comum:not([hidden])').waitFor();
  igual(await c.locator('.cartao__aprovar').innerText(), 'Aprovar mesmo assim', 'texto do botão');
  await foto(adm, 'adm-3-aprovar-mesmo-assim');
  await c.locator('.cartao__aprovar').click();
  await adm.waitForFunction(() => /aprovado/.test(document.querySelector('#mensagem').textContent));
});

await caso('duplo clique em aprovar cria uma aplicação só', async () => {
  const antes = (await apiAdmin('GET', '/api/admin/lancamentos?situacao=aprovado')).corpo.length;
  const c = adm.locator('#lista .cartao').first();
  await limparMsg();
  await c.locator('.cartao__taxa').fill('100');
  await c.locator('.cartao__aprovar').dblclick();
  // Aplicação igual no mesmo dia pede confirmação: confirma também com
  // duplo clique.
  await adm.waitForFunction(() => document.querySelector('#mensagem').textContent ||
    !document.querySelector('#lista .cartao .cartao__fora-do-comum').hidden);
  if (await c.locator('.cartao__fora-do-comum').isVisible()) {
    await c.locator('.cartao__aprovar').dblclick();
    await adm.waitForFunction(() => document.querySelector('#mensagem').textContent);
  }
  verdade((await amsg()).includes('aprovado'), await amsg());
  await adm.waitForTimeout(500);
  const depois = (await apiAdmin('GET', '/api/admin/lancamentos?situacao=aprovado')).corpo.length;
  igual(depois - antes, 1, 'aprovações');
});

await caso('recusar sem motivo é barrado; com motivo o trabalhador vê', async () => {
  const c = adm.locator('#lista .cartao').first();
  await limparMsg();
  await c.locator('.cartao__recusar').click();
  verdade((await amsg()).includes('motivo'), await amsg());
  await c.locator('.cartao__motivo').fill('Quantidade errada, anote de novo');
  await c.locator('.cartao__recusar').click();
  await adm.waitForFunction(() => /recusado/.test(document.querySelector('#mensagem').textContent));
  await cel.click('[data-tela=tela-meus]');
  await cel.waitForSelector('#lista-meus .lancamento--recusado');
  verdade((await cel.locator('#lista-meus .lancamento--recusado').innerText()).includes('Quantidade errada'), 'motivo');
  await foto(cel, 'cel-6-meus');
});

await caso('observação com HTML não executa na tela do administrador', async () => {
  await adm.selectOption('#filtro', 'todos');
  await adm.waitForTimeout(500);
  igual(await adm.evaluate(() => window.invadiu || 0), 0, 'código executou');
});

await caso('cadastros: PIN de 4 números é recusado', async () => {
  await adm.click('#aba-cadastros');
  await adm.fill('#cad-trab-nome', 'Novato');
  await adm.fill('#cad-trab-pin', '1234');
  await adm.click('#form-cad-trabalhador button[type=submit]');
  const barrado = await adm.evaluate(() => !document.querySelector('#form-cad-trabalhador').checkValidity());
  verdade(barrado || (await amsg()).includes('6 números'), 'PIN curto passou');
  const nomes = (await apiAdmin('GET', '/api/pessoas')).corpo.map((p) => p.nome);
  verdade(!nomes.includes('Novato'), 'cadastrou com PIN curto');
});

await caso('cadastros: caixas de capacidade L e kg alinhadas', async () => {
  const l = await adm.locator('#cad-aplicador-litros').boundingBox();
  const k = await adm.locator('#cad-aplicador-kg').boundingBox();
  verdade(Math.abs(l.y - k.y) < 1 && Math.abs(l.height - k.height) < 1, JSON.stringify([l, k]));
  await foto(adm, 'adm-4-cadastros');
});

await caso('cadastros: trocar PIN de quem esqueceu', async () => {
  await adm.selectOption('#trocar-pin-usuario', { label: 'Segundo trabalhador' });
  await adm.fill('#trocar-pin-novo', '777777');
  await adm.click('#form-trocar-pin button[type=submit]');
  await adm.waitForFunction(() => /PIN de Segundo trabalhador trocado/.test(document.querySelector('#mensagem').textContent));
});

console.log('\nCELULAR: atalhos, dicas e "Corrigir e enviar de novo"');

const diaNoCelular = (menos) => cel.evaluate((m) => {
  const d = new Date();
  d.setDate(d.getDate() - m);
  return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
}, menos);

await caso('Hoje e Ontem trocam o dia com um toque', async () => {
  await cel.click('[data-tela=tela-nova]');
  if (await cel.locator('#limpar-rascunho').isVisible()) await cel.click('#limpar-rascunho');
  await cel.click('#data-ontem');
  igual(await cel.inputValue('#data'), await diaNoCelular(1), 'Ontem');
  verdade(await cel.locator('#data-ontem.botao--atalho-ativo').count() === 1, 'Ontem não ficou marcado');
  await cel.click('#data-hoje');
  igual(await cel.inputValue('#data'), await diaNoCelular(0), 'Hoje');
});

await caso('progresso diz quantas partes faltam', async () => {
  const t = await cel.innerText('#progresso-form');
  verdade(/Faltam \d de 4/.test(t), t);
});

await caso('dica de dose por hectare; laranja só quando foge do comum', async () => {
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.locator('#lista-talhoes label', { hasText: 'Chico1' }).locator('input').check(); // 2,8 ha
  await cel.selectOption('.produto__insumo >> nth=0', { label: 'Boro Super' });
  await cel.selectOption('.produto__unidade >> nth=0', 'L');
  await cel.fill('.produto__qtd >> nth=0', '5');
  const dica = cel.locator('.produto__dica-dose >> nth=0');
  await dica.waitFor({ state: 'visible' });
  verdade(/2,8 ha.*1,79 L por hectare/.test(await dica.innerText()), await dica.innerText());
  await cel.fill('.produto__qtd >> nth=0', '500'); // 178 L/ha: calda anotada como produto
  igual(await cel.locator('.produto__dica-dose--alerta').count(), 1, 'sem alerta para 178 L/ha');
  await cel.selectOption('.produto__unidade >> nth=0', 'kg');
  await cel.fill('.produto__qtd >> nth=0', '300'); // 107 kg/ha de adubo é normal
  igual(await cel.locator('.produto__dica-dose--alerta').count(), 0, 'alerta falso para adubo');
  // o mesmo em fungicida é kg no lugar de g
  await cel.selectOption('.produto__insumo >> nth=0', { label: 'Orkestra SC' });
  igual(await cel.locator('.produto__dica-dose--alerta').count(), 1, 'sem alerta para 107 kg/ha de fungicida');
  await cel.selectOption('.produto__insumo >> nth=0', { label: 'Boro Super' });
  await cel.selectOption('.produto__unidade >> nth=0', 'L');
  await cel.fill('.produto__qtd >> nth=0', '5');
});

await caso('aviso de chuva com menos de 3 horas', async () => {
  await cel.selectOption('#choveu', 'sim');
  await cel.fill('#horas-chuva', '2');
  await cel.locator('#dica-chuva').waitFor({ state: 'visible' });
  await cel.fill('#horas-chuva', '5');
  await cel.locator('#dica-chuva').waitFor({ state: 'hidden' });
  await cel.fill('#horas-chuva', '2');
});

await caso('progresso fica verde com tudo preenchido e o lançamento vai', async () => {
  await cel.selectOption('#operacao', { index: 1 });
  await cel.check('#lista-aplicadores input[name=aplicadores] >> nth=0');
  await cel.fill('#tanques', '3');
  await cel.fill('#observacao', 'conferir a bomba');
  await cel.dispatchEvent('#observacao', 'input');
  verdade(/Tudo preenchido/.test(await cel.innerText('#progresso-form')), await cel.innerText('#progresso-form'));
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => /enviado/.test(document.querySelector('#mensagem').textContent), null, { timeout: 15000 });
});

{
  const l = (await lancamentosNoServidor()).find((x) => x.observacao === 'conferir a bomba');
  await apiAdmin('POST', '/api/admin/lancamentos/' + l.id + '/recusar', { motivo: 'Talhão errado' });
}

await caso('Meus: filtros separam recusados e avisam quando não tem nada', async () => {
  await cel.click('[data-tela=tela-nova]');
  await cel.fill('#observacao', 'anotação começada');
  await cel.dispatchEvent('#observacao', 'input');
  await Promise.all([
    cel.waitForResponse((r) => r.url().includes('api/lancamentos/meus')),
    cel.click('[data-tela=tela-meus]'),
  ]);
  await cel.waitForSelector('#filtros-meus:not([hidden])');
  try {
    await cel.click('[data-filtro-meus=recusado]');
    const visiveis = cel.locator('#lista-meus > li:not([hidden])');
    verdade(await visiveis.count() >= 1, 'recusados');
    igual(await cel.locator('#lista-meus > li.lancamento--recusado:not([hidden])').count(), await visiveis.count(), 'só recusados');
    await cel.click('[data-filtro-meus=celular]');
    verdade(/Nada em "No celular"/.test(await cel.innerText('#lista-meus')), await cel.innerText('#lista-meus'));
  } finally {
    await cel.click('[data-filtro-meus=todos]');
  }
});

const botaoCopiar = () => cel.locator('#lista-meus li.lancamento--recusado', { hasText: 'Talhão errado' }).locator('button');

await caso('"Corrigir e enviar de novo" pede segundo toque se tem anotação começada', async () => {
  await botaoCopiar().click();
  verdade(/Toque de novo/.test(await botaoCopiar().innerText()), await botaoCopiar().innerText());
  verdade(await visivel('#tela-meus'), 'trocou o formulário no primeiro toque');
  await botaoCopiar().click();
  await cel.waitForSelector('#tela-nova:not([hidden])');
});

await caso('a cópia do recusado traz tudo, até tanques, chuva e observação', async () => {
  igual(await cel.locator('#area option:checked').innerText(), 'Sede', 'área');
  igual(await cel.locator('#lista-talhoes input[name=talhao]:checked').count(), 1, 'talhões');
  igual(await cel.inputValue('.produto__qtd >> nth=0'), '5', 'quantidade');
  igual(await cel.inputValue('#tanques'), '3', 'tanques');
  igual(await cel.inputValue('#choveu'), 'sim', 'choveu');
  igual(await cel.inputValue('#horas-chuva'), '2', 'horas');
  igual(await cel.inputValue('#observacao'), 'conferir a bomba', 'observação');
  verdade((await msg()).includes('Talhão errado'), await msg());
});

await caso('servidor sem responder (com Wi-Fi): selo "Sem sinal" e "Meus (1)"', async () => {
  igual(await cel.innerText('#status-sinal'), 'Com sinal', 'antes');
  await cel.route('**/api/**', (r) => r.abort('connectionrefused'));
  await cel.fill('#observacao', 'conferir a bomba (corrigido)');
  await cel.dispatchEvent('#observacao', 'input');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForSelector('#aviso-fila:not([hidden])');
  await cel.waitForFunction(() => document.querySelector('#status-sinal').textContent === 'Sem sinal');
  igual(await cel.innerText('[data-tela=tela-meus]'), 'Meus (1)', 'aba Meus');
  await cel.unroute('**/api/**');
  await cel.evaluate(() => window.dispatchEvent(new Event('online')));
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden, null, { timeout: 15000 });
  igual(await cel.innerText('#status-sinal'), 'Com sinal', 'depois');
  igual(await cel.innerText('[data-tela=tela-meus]'), 'Meus', 'aba Meus depois');
});

console.log('\nADMINISTRADOR: busca e motivos rápidos');

await caso('busca da fila olha só os dados do lançamento, sem acento', async () => {
  await adm.click('#aba-fila');
  await adm.selectOption('#filtro', 'pendente');
  await Promise.all([
    adm.waitForResponse((r) => r.url().includes('api/admin/lancamentos')),
    adm.click('#atualizar'),
  ]);
  await adm.waitForSelector('#lista .cartao');
  try {
    await adm.fill('#busca-fila', 'CONFERIR A BOMBA (CORRIGIDO)');
    igual(await adm.locator('#lista .cartao:not([hidden])').count(), 1, 'cartão da observação');
    // Todo talhão e produto aparece na parte de decidir de todo cartão: a busca
    // não pode olhar ali.
    for (const termo of ['chico1', 'encosta', 'orkestra', 'pulverizacao']) {
      await adm.fill('#busca-fila', termo);
      const errados = await adm.evaluate((t) => [...document.querySelectorAll('#lista .cartao')].filter((c) => {
        const dados = (c.querySelector('.cartao__titulo').textContent + ' ' + c.querySelector('.cartao__dados').textContent)
          .normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
        return dados.includes(t) === c.hidden;
      }).length, termo);
      igual(errados, 0, 'cartões errados para ' + termo);
    }
    await adm.fill('#busca-fila', 'nada com isso');
    await adm.waitForSelector('.fila-vazia--busca');
  } finally {
    await adm.fill('#busca-fila', '');
  }
});

await caso('motivo rápido preenche o campo de recusa', async () => {
  const c = adm.locator('#lista .cartao').first();
  await c.locator('[data-motivo-rapido="Lançamento repetido"]').click();
  igual(await c.locator('.cartao__motivo').inputValue(), 'Lançamento repetido');
  await c.locator('.cartao__motivo').fill('');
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
