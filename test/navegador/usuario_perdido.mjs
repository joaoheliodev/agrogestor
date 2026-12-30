// Bateria de testes no navegador de verdade: simula um trabalhador perdido
// no celular e o administrador na tela de aprovações, incluindo serviços com
// produção por pessoa (opcional), fila sem sinal e compatibilidade legada.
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
async function limparForm() {
  await cel.click('[data-tela=tela-nova]');
  if (await cel.locator('#limpar-rascunho').isVisible()) await cel.click('#limpar-rascunho');
}
// Depois de escolhido, o serviço fica sozinho na tela com o botão "Trocar".
async function escolherServicoCartao(nome) {
  if (await cel.locator('#trocar-servico').isVisible()) await cel.click('#trocar-servico');
  await cel.locator('#lista-servicos .servico-cartao', { hasText: nome }).click();
}
// Quantas anotações esperam sinal, como a pessoa vê no botão "Meus".
const contaMeus = async () => (await visivel('#conta-meus')) ? cel.innerText('#conta-meus') : '';
async function qtdInputDe(nome) {
  return cel.locator('#lista-pessoas-aplicaram .pessoa-linha', { hasText: nome }).locator('.pessoa-qtd__entrada');
}
async function checkPessoa(nome) {
  const cb = cel.locator('#lista-pessoas-aplicaram .pessoa-linha', { hasText: nome }).locator('input[type=checkbox]');
  await cb.check();
}
// Quem entrou no celular vem primeiro e já marcado ("Você").
const linhaVoce = () => cel.locator('#lista-pessoas-aplicaram .pessoa-linha').first();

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
  await cel.click('#mostrar-pin');
});

await caso('"Não sou eu" volta para a lista de nomes', async () => {
  await cel.click('#trocar-pessoa');
  await cel.waitForSelector('#lista-pessoas button');
  verdade(await cel.locator('#form-pin').isHidden(), 'formulário do PIN continuou');
});

await caso('PIN certo entra na tela de anotar', async () => {
  await cel.click('#lista-pessoas button:has-text("Trabalhador de teste")');
  await cel.fill('#pin', '123456');
  await cel.click('#botao-entrar');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  igual(await cel.getAttribute('#pin', 'type'), 'password', 'PIN ficou visível depois de entrar');
});

console.log('\nCELULAR: nova ordem e formulário com usuário perdido');

await caso('bloco "O que você fez?" aparece antes de "Onde"', async () => {
  const ordem = await cel.evaluate(() => {
    const t = document.querySelector('#bloco-trabalho').getBoundingClientRect().top;
    const o = document.querySelector('#bloco-onde').getBoundingClientRect().top;
    return { trabalhoAntes: t < o };
  });
  verdade(ordem.trabalhoAntes, '#bloco-trabalho deve vir antes de #bloco-onde');
  verdade((await cel.locator('#lista-servicos .servico-cartao').count()) >= 4, 'cartões de serviço');
});

await caso('enviar tudo em branco aponta o serviço primeiro', async () => {
  await conferir();
  verdade(/serviço/i.test(await msg()), await msg());
  verdade(await cel.locator('#bloco-trabalho.com-erro').count() === 1, 'bloco do serviço não ficou marcado');
});

await caso('sem área escolhida não aparece talhão nenhum', async () => {
  igual(await talhoesVisiveis(), [], 'talhões sem área');
});

await caso('escolher a área mostra só os talhões dela', async () => {
  await cel.selectOption('#area', { label: 'Sede' });
  const t = await talhoesVisiveis();
  verdade(t.some((x) => x.startsWith('Chico1')) && !t.some((x) => /Encosta|Baixada/.test(x)), t.join(','));
});

await caso('trocar de área guarda os talhões já marcados, e o resumo diz de onde são', async () => {
  await cel.check('#lista-talhoes input[type=checkbox] >> nth=0');
  await cel.selectOption('#area', { label: 'Bela Vista' });
  const t = await talhoesVisiveis();
  verdade(t.some((x) => x.startsWith('Encosta 1')) && !t.some((x) => /Chico/.test(x)), t.join(','));
  igual(await cel.innerText('#resumo-talhoes'), '1 talhão marcado, 2,8 ha. Sede: Chico1', 'resumo só da outra área');
  await cel.locator('#lista-talhoes label', { hasText: 'Encosta 1' }).locator('input').check();
  igual(await cel.innerText('#resumo-talhoes'), '2 talhões marcados, 7 ha. Sede: Chico1; Bela Vista: Encosta 1', 'resumo das duas');
  await foto(cel, 'cel-2-duas-areas');
  await cel.locator('#lista-talhoes label', { hasText: 'Encosta 1' }).locator('input').uncheck();
  await cel.selectOption('#area', { label: 'Sede' });
  igual(await cel.locator('#lista-talhoes input[name=talhao]:checked').count(), 1, 'perdeu o talhão');
  await cel.locator('#lista-talhoes input[name=talhao]:checked').uncheck();
});

await caso('aplicação de insumo não mostra caixa de quantidade por pessoa', async () => {
  await escolherServicoCartao('Pulverização');
  await checkPessoa('Fulano');
  await cel.check('#lista-talhoes input[name=talhao] >> nth=0');
  verdade(await cel.locator('#bloco-produtos').isVisible(), 'produtos deve aparecer');
  verdade(await cel.locator('#bloco-equipamentos').isVisible(), 'equipamentos deve aparecer');
  igual(await cel.locator('#lista-pessoas-aplicaram .pessoa-qtd:visible').count(), 0, 'quantidade não deve aparecer em aplicação');
});

await caso('preencher fora de ordem (produto antes do talhão) e esquecer o talhão', async () => {
  await cel.uncheck('#lista-talhoes input[name=talhao] >> nth=0');
  await cel.selectOption('.produto__insumo >> nth=0', { label: 'Orkestra SC' });
  await cel.fill('.produto__qtd >> nth=0', '1,5');
  await cel.check('#lista-aplicadores input[name=aplicadores] >> nth=0');
  await conferir();
  verdade((await msg()).includes('talhão'), await msg());
});

await caso('quantidade de produto com letra é recusada com explicação', async () => {
  await cel.check('#lista-talhoes input[name=talhao] >> nth=0');
  await cel.fill('.produto__qtd >> nth=0', 'um e meio');
  await conferir();
  verdade((await msg()).includes('não é um número'), await msg());
});

await caso('quantidade pequena demais avisa na hora, sem esperar o envio', async () => {
  await cel.fill('.produto__qtd >> nth=0', '0,0002');
  await conferir();
  verdade((await msg()).includes('o menor é 0,001'), await msg());
});

await caso('quantidade zero ou negativa é recusada', async () => {
  await cel.fill('.produto__qtd >> nth=0', '0');
  await conferir();
  verdade((await msg()).includes('maior que zero'), await msg());
  await cel.fill('.produto__qtd >> nth=0', '-2');
  await conferir();
  verdade(/número|maior que zero/.test(await msg()), await msg());
});

const receitaDe = (n) => cel.locator('.produto').nth(n).locator('.produto__dica-receita');
await caso('receita: escreve quanto vai na água e o celular diz quanto dá de produto', async () => {
  await cel.fill('.produto__qtd >> nth=0', '');
  await cel.fill('.produto__receita-qtd >> nth=0', '5');
  igual(await receitaDe(0).innerText(), 'Escreva o total de calda para ver quanto dá de produto.');
  await cel.fill('#calda', '2.000');
  igual(await receitaDe(0).innerText(), 'Em 2.000 L de calda, a receita dá 10 L.');
  igual(await cel.inputValue('.produto__qtd >> nth=0'), '10', 'não preencheu quanto gastou');
  await foto(cel, 'cel-2-receita');
  await cel.selectOption('.produto__receita-agua >> nth=0', { label: '100 litros de água' });
  igual(await cel.inputValue('.produto__qtd >> nth=0'), '100', 'a cada 100 litros');
  await cel.selectOption('.produto__receita-unidade >> nth=0', 'mL');
  await cel.fill('.produto__receita-qtd >> nth=0', '20');
  igual([await cel.inputValue('.produto__qtd >> nth=0'), await cel.inputValue('.produto__unidade >> nth=0')], ['400', 'mL'], 'menos de 1 L');
});

await caso('receita: o que a pessoa escreveu no gasto não muda sozinho', async () => {
  await cel.fill('.produto__qtd >> nth=0', '450');
  await cel.fill('#calda', '3000');
  igual(await cel.inputValue('.produto__qtd >> nth=0'), '450', 'mudou o que a pessoa escreveu');
  await cel.fill('.produto__qtd >> nth=0', '');
  igual(await cel.inputValue('.produto__qtd >> nth=0'), '', 'escreveu no campo em que a pessoa está');
  await cel.locator('.produto__qtd >> nth=0').blur();
  igual(await cel.inputValue('.produto__qtd >> nth=0'), '600', 'não voltou a conta da receita');
});

await caso('receita: letra, zero e medidas que não combinam são explicados', async () => {
  await cel.fill('.produto__receita-qtd >> nth=0', 'cinco');
  await cel.fill('.produto__qtd >> nth=0', '600');
  await conferir();
  verdade((await msg()).includes('Receita: use um número maior que zero'), await msg());
  await cel.fill('.produto__receita-qtd >> nth=0', '20');
  await cel.selectOption('.produto__unidade >> nth=0', 'kg');
  await conferir();
  verdade((await msg()).includes('Use litros nos dois ou quilos nos dois'), await msg());
  await cel.selectOption('.produto__unidade >> nth=0', 'L');
  await cel.fill('#calda', 'muita');
  await conferir();
  verdade((await msg()).includes('Total de calda: use um número'), await msg());
  await cel.fill('#calda', '');
  await cel.fill('.produto__receita-qtd >> nth=0', '');
  verdade(await receitaDe(0).isHidden(), 'a conta ficou sem a receita');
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

await caso('pessoa marcada pode ser desmarcada (fiscal pode lançar a turma)', async () => {
  await cel.locator('#lista-pessoas-aplicaram input[name=pessoas]').first().uncheck();
  igual(await cel.locator('#lista-pessoas-aplicaram input[name=pessoas]:disabled').count(), 0, 'nenhuma pessoa deve estar travada');
  await checkPessoa('Fulano');
});

await caso('mais de um equipamento e mais de uma pessoa', async () => {
  await cel.check('#lista-aplicadores input[name=aplicadores] >> nth=1');
  await checkPessoa('Beltrano');
  igual(await cel.locator('#lista-aplicadores input[name=aplicadores]:checked').count(), 2, 'equipamentos');
  igual(await cel.locator('#lista-pessoas-aplicaram input[name=pessoas]:checked').count(), 2, 'pessoas');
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

await caso('toque duplo em "Está certo, enviar" manda uma vez só (aplicação com produto)', async () => {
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
  igual(lista[0].pessoas.length, 2, 'pessoas');
  verdade(await visivel('#lancar-outro-talhao'), 'botão pós-envio não apareceu');
  verdade(!(await visivel('#aviso-rascunho')), 'rascunho não foi limpo');
});

await caso('observação com HTML aparece como texto, sem executar', async () => {
  await cel.click('[data-tela=tela-meus]');
  await cel.waitForSelector('#lista-meus .lancamento--pendente');
  igual(await cel.evaluate(() => window.invadiu || 0), 0, 'código executou');
});

await caso('botão Voltar em "Meus" volta para "Anotar" sem sair do site', async () => {
  await cel.goBack();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  verdade(cel.url().startsWith(BASE), cel.url());
});

await caso('dois talhões de áreas diferentes, com receita, numa anotação só', async () => {
  await limparForm();
  await escolherServicoCartao('Pulverização');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.locator('#lista-talhoes label', { hasText: 'Chico2' }).locator('input').check();
  await cel.selectOption('#area', { label: 'Bela Vista' });
  await cel.click('#marcar-area');
  await cel.click('#marcar-area');
  igual(await cel.innerText('#resumo-talhoes'), '1 talhão marcado, 3,8 ha. Sede: Chico2', '"Desmarcar todos" mexeu na outra área');
  await cel.locator('#lista-talhoes label', { hasText: 'Baixada' }).locator('input').check();
  await checkPessoa('Fulano');
  await cel.check('#lista-aplicadores input[name=aplicadores] >> nth=0');
  await cel.fill('#calda', '1.500');
  await cel.selectOption('.produto__insumo >> nth=0', { label: 'Orkestra SC' });
  await cel.fill('.produto__receita-qtd >> nth=0', '2');
  await cel.fill('#observacao', 'duas-areas');
  // Gastou mais do que a receita: avisa, sem travar.
  await cel.fill('.produto__qtd >> nth=0', '4');
  await conferir();
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  verdade((await cel.innerText('#avisos-conferir')).includes('Pela receita dava 3 L de Orkestra SC, e você escreveu 4 L'), await cel.innerText('#avisos-conferir'));
  await cel.goBack();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  await cel.fill('.produto__qtd >> nth=0', '3,2');
  await cel.reload();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  igual([await cel.inputValue('#calda'), await cel.inputValue('.produto__receita-qtd >> nth=0'), await cel.inputValue('.produto__qtd >> nth=0')],
    ['1.500', '2', '3,2'], 'o rascunho perdeu a receita');
  await conferir();
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  const conferindo = await cel.innerText('#tela-conferir');
  for (const frase of ['Sede e Bela Vista', 'Sede: Chico2; Bela Vista: Baixada', '3,2 L (receita: 2 L a cada 1.000 L)', '1.500 L']) {
    verdade(conferindo.includes(frase), 'sem "' + frase + '": ' + conferindo);
  }
  await foto(cel, 'cel-3-conferir-duas-areas');
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  const l = (await lancamentosNoServidor()).find((x) => x.observacao === 'duas-areas');
  igual([l.areaId, l.talhaoIds.length, l.caldaTotal, l.itens[0].receita, l.itens[0].receitaMedida], [null, 2, 1500, 2, 'L/1000L'], 'o que chegou');
});

await caso('área fora da lista vai sozinha, e a tela avisa que desmarcou', async () => {
  await limparForm();
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.locator('#lista-talhoes label', { hasText: 'Chico1' }).locator('input').check();
  await cel.selectOption('#area', '__outro__');
  verdade((await msg()).includes('vai numa anotação só dela'), await msg());
  await cel.selectOption('#area', { label: 'Sede' });
  igual(await cel.locator('#lista-talhoes input[type=checkbox]:checked').count(), 0, 'talhão continuou marcado');
});

await caso('"Outro talhão" fica na área em que foi escrito', async () => {
  await cel.check('#lista-talhoes input[name=talhao-outro]');
  await cel.selectOption('#area', { label: 'Bela Vista' });
  verdade(await cel.locator('#resumo-talhoes').isHidden(), 'guardou "Outro talhão" sem nome');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.check('#lista-talhoes input[name=talhao-outro]');
  await cel.fill('#talhao-outro', 'Grota');
  await cel.selectOption('#area', { label: 'Bela Vista' });
  verdade(!(await visivel('#talhao-outro')), 'o campo ficou na outra área');
  await cel.locator('#lista-talhoes label', { hasText: 'Baixada' }).locator('input').check();
  igual(await cel.innerText('#resumo-talhoes'), '2 talhões marcados, 3 ha. Bela Vista: Baixada; Sede: Grota (outro)');
  await cel.locator('#lista-talhoes label', { hasText: 'Baixada' }).locator('input').uncheck();
  await cel.selectOption('#area', { label: 'Sede' });
  igual(await cel.inputValue('#talhao-outro'), 'Grota', 'perdeu o nome');
  await cel.uncheck('#lista-talhoes input[name=talhao-outro]');
});

console.log('\nCELULAR: serviços com produção opcional (Desbrota / Roçada)');

await caso('desbrota com 3 pessoas e o total certo (formato brasileiro)', async () => {
  await limparForm();
  await escolherServicoCartao('Desbrota');
  verdade(await cel.locator('#bloco-produtos').isHidden(), 'produtos deve sumir na desbrota');
  verdade(await cel.locator('#bloco-equipamentos').isHidden(), 'equipamentos deve sumir na desbrota');
  verdade(await cel.locator('#bloco-tanques').isHidden(), 'tanques deve sumir na desbrota');
  verdade(await cel.locator('#bloco-choveu').isHidden(), 'chuva deve sumir na desbrota');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.locator('#lista-talhoes label', { hasText: 'Chico1' }).locator('input').check();
  igual(await linhaVoce().locator('label.marcar span').innerText(), 'Trabalhador de teste (você)', 'quem entrou vem primeiro');
  verdade(await linhaVoce().locator('input[type=checkbox]').isChecked(), '"Você" deve vir marcado');
  // O fiscal lança a turma sem ele mesmo.
  await linhaVoce().locator('input[type=checkbox]').uncheck();
  await checkPessoa('Fulano');
  await checkPessoa('Beltrano');
  await (await qtdInputDe('Fulano')).fill('400');
  await (await qtdInputDe('Beltrano')).fill('350');
  await cel.click('#mais-outra-pessoa');
  await cel.locator('.outra-pessoa__nome >> nth=0').fill('Ciclano diarista');
  await cel.locator('.outra-pessoa__qtd >> nth=0').fill('450');
  await cel.dispatchEvent('.outra-pessoa__qtd >> nth=0', 'input');
  igual(await cel.innerText('#total-turma'), 'Total da turma: 1.200 plantas', 'total da turma');
  await foto(cel, 'cel-desbrota-3-pessoas');
  await conferir();
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  verdade((await cel.innerText('#rodape-conferir-producao')).includes('1.200 plantas'), 'total no conferir');
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  const desb = (await lancamentosNoServidor()).find((x) => x.operacaoId && x.totalProducao === 1200);
  verdade(Boolean(desb), 'desbrota de 1200 não chegou');
  igual(desb.pessoas.length, 3, '3 pessoas na desbrota');
});

await caso('"Lançar o mesmo serviço em outro talhão" copia serviço e pessoas e zera talhão e quantidades', async () => {
  await cel.click('#lancar-outro-talhao');
  igual(await cel.locator('#servico-escolhido-nome').innerText(), 'Desbrota', 'serviço copiado');
  igual(await cel.locator('#lista-talhoes input[name=talhao]:checked').count(), 0, 'talhão deve vir zerado');
  igual(await cel.locator('#lista-pessoas-aplicaram input[name=pessoas]:checked').count(), 2, 'pessoas copiadas');
  igual(await (await qtdInputDe('Fulano')).inputValue(), '', 'quantidade deve vir zerada');
  igual(await cel.locator('.outra-pessoa__nome >> nth=0').inputValue(), 'Ciclano diarista', 'outra pessoa copiada');
  igual(await cel.locator('.outra-pessoa__qtd >> nth=0').inputValue(), '', 'qtd da outra pessoa zerada');
});

await caso('desbrota com 2 talhões esconde caixas, avisa e restaura valores ao desmarcar', async () => {
  await cel.locator('#lista-talhoes label', { hasText: 'Chico1' }).locator('input').check();
  await (await qtdInputDe('Fulano')).fill('300');
  await (await qtdInputDe('Beltrano')).fill('200');
  await cel.locator('#lista-talhoes label', { hasText: 'Chico2' }).locator('input').check();
  verdade(await cel.locator('#aviso-multi-talhao').isVisible(), 'aviso multi-talhão não apareceu');
  igual(await cel.locator('#lista-pessoas-aplicaram .pessoa-qtd:visible').count(), 0, 'caixas devem sumir com 2 talhões');
  verdade(await cel.locator('#total-turma').isHidden(), 'total deve sumir com 2 talhões');
  // Desmarca o extra e verifica que os números voltam intactos
  await cel.locator('#lista-talhoes label', { hasText: 'Chico2' }).locator('input').uncheck();
  verdade(await cel.locator('#aviso-multi-talhao').isHidden(), 'aviso deveria sumir com 1 talhão');
  igual(await (await qtdInputDe('Fulano')).inputValue(), '300', 'valor de Fulano deveria voltar');
  igual(await (await qtdInputDe('Beltrano')).inputValue(), '200', 'valor de Beltrano deveria voltar');
  // Marca o extra de novo e envia sem quantidade
  await cel.locator('#lista-talhoes label', { hasText: 'Chico2' }).locator('input').check();
  await cel.fill('#observacao', 'desbrota-multi-talhao');
  await cel.dispatchEvent('#observacao', 'input');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  const multi = (await lancamentosNoServidor()).find((x) => x.observacao === 'desbrota-multi-talhao');
  verdade(Boolean(multi), 'multi-talhão não chegou');
  igual(multi.talhaoIds.length, 2, '2 talhões');
  igual(multi.totalProducao, null, 'deve ir sem quantidade');
});

await caso('desbrota com uma pessoa sem quantidade soma só as outras', async () => {
  await limparForm();
  await escolherServicoCartao('Desbrota');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.locator('#lista-talhoes label', { hasText: 'Chico1' }).locator('input').check();
  await checkPessoa('Fulano');
  await checkPessoa('Beltrano');
  await (await qtdInputDe('Fulano')).fill('500');
  // Beltrano fica em branco
  igual(await cel.innerText('#total-turma'), 'Total da turma: 500 plantas', 'total parcial');
  await cel.fill('#observacao', 'desbrota-parcial');
  await cel.dispatchEvent('#observacao', 'input');
  await conferir();
  verdade((await cel.innerText('#corpo-conferir-producao')).includes('não informado'), 'mostra não informado');
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  const p = (await lancamentosNoServidor()).find((x) => x.observacao === 'desbrota-parcial');
  igual(p.totalProducao, 500, 'soma só quem tem número');
  verdade(p.pessoas.some((x) => x.quantidade === null), 'Beltrano com quantidade null');
});

await caso('desbrota sem quantidade nenhuma vai sem total', async () => {
  await limparForm();
  await escolherServicoCartao('Desbrota');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.locator('#lista-talhoes label', { hasText: 'Chico1' }).locator('input').check();
  await checkPessoa('Fulano');
  verdade(await cel.locator('#total-turma').isHidden(), 'sem número não mostra total');
  await cel.fill('#observacao', 'desbrota-sem-qtd');
  await cel.dispatchEvent('#observacao', 'input');
  await conferir();
  igual(await cel.locator('#rodape-conferir-producao tr').count(), 0, 'sem linha de total no conferir');
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  const s = (await lancamentosNoServidor()).find((x) => x.observacao === 'desbrota-sem-qtd');
  igual(s.totalProducao, null, 'totalProducao null');
});

await caso('várias "Outra pessoa" com quantidade, "Você" junto e serviço com equipamento opcional', async () => {
  await limparForm();
  await escolherServicoCartao('Roçada');
  // Equipamento opcional aparece fechado em <details>
  verdade(await cel.locator('#detalhes-equipamentos').isVisible(), 'details de equipamento opcional');
  igual(await cel.locator('#detalhes-equipamentos').getAttribute('open'), null, 'deve começar fechado');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.locator('#lista-talhoes label', { hasText: 'Chico1' }).locator('input').check();
  verdade(await linhaVoce().locator('input[type=checkbox]').isChecked(), '"Você" deve vir marcado');
  await linhaVoce().locator('.pessoa-qtd__entrada').fill('5');
  await cel.click('#mais-outra-pessoa');
  await cel.locator('.outra-pessoa__nome >> nth=0').fill('Diarista Alfa');
  await cel.locator('.outra-pessoa__qtd >> nth=0').fill('12');
  await cel.click('#mais-outra-pessoa');
  await cel.locator('.outra-pessoa__nome >> nth=1').fill('Diarista Beta');
  await cel.locator('.outra-pessoa__qtd >> nth=1').fill('8');
  igual(await cel.innerText('#total-turma'), 'Total da turma: 25 linhas', 'soma de você e das duas outras');
  await cel.fill('#observacao', 'rocada-duas-outras');
  await cel.dispatchEvent('#observacao', 'input');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  const r = (await lancamentosNoServidor()).find((x) => x.observacao === 'rocada-duas-outras');
  igual(r.pessoas.length, 3, 'você e duas outras pessoas');
  igual(r.pessoas.filter((x) => x.nomeOutro).length, 2, 'duas outras pessoas');
  const voce = r.pessoas.find((x) => x.pessoaId !== null);
  igual(voce && voce.nome, 'Trabalhador de teste', 'você vai pela equipe, não como "Outra pessoa"');
  igual(voce && voce.quantidade, 5, 'sua quantidade');
  igual(r.totalProducao, 25, 'total 25 linhas');
});

await caso('aviso não bloqueante quando a quantidade passa das plantas do talhão ou do triplo da turma', async () => {
  await limparForm();
  await escolherServicoCartao('Desbrota');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.locator('#lista-talhoes label', { hasText: 'Chico1' }).locator('input').check(); // 8400 plantas
  await checkPessoa('Fulano');
  await checkPessoa('Beltrano');
  await (await qtdInputDe('Fulano')).fill('100');
  await (await qtdInputDe('Beltrano')).fill('9.000'); // > 3x mediana (4550) e > 8400
  await conferir();
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  const txtAvisos = await cel.innerText('#avisos-conferir');
  verdade(txtAvisos.includes('8.400 plantas') || txtAvisos.includes('total do talhão'), 'falta aviso de plantas: ' + txtAvisos);
  await cel.click('#voltar-corrigir');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  await (await qtdInputDe('Beltrano')).fill('1.000'); // > 3x mediana de [100, 1000]=550 -> não, vamos usar 3 pessoas
  await cel.click('#mais-outra-pessoa');
  await cel.locator('.outra-pessoa__nome >> nth=0').fill('Terceiro');
  await cel.locator('.outra-pessoa__qtd >> nth=0').fill('100');
  // Agora mediana = 100, 1.000 > 3 * 100
  await conferir();
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  verdade((await cel.innerText('#avisos-conferir')).includes('triplo'), 'falta aviso de quem fez muito mais');
  // Não trava: pode enviar!
  verdade(!(await cel.locator('#confirmar-envio').isDisabled()), 'aviso não pode travar o envio');
  await cel.click('#voltar-corrigir');
});

console.log('\nCELULAR: "Outro" em todas as listas');

await caso('área "Outra" esconde os talhões e pede o nome do talhão', async () => {
  await limparForm();
  await escolherServicoCartao('Outro serviço');
  await cel.fill('#operacao-outro', 'Capina química');
  await cel.dispatchEvent('#operacao-outro', 'input');
  await cel.selectOption('#area', '__outro__');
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
  // Trabalho Outro sem texto
  await cel.fill('#operacao-outro', '');
  await cel.dispatchEvent('#operacao-outro', 'input');
  await conferir();
  verdade(/serviço/i.test(await msg()), await msg());
  await cel.fill('#operacao-outro', 'Capina química');
  await cel.dispatchEvent('#operacao-outro', 'input');
  // Equipamento opcional: abre <details>
  await cel.locator('#detalhes-equipamentos summary').click();
  await cel.check('#lista-aplicadores input[name=aplicadores-outro]');
  await conferir();
  verdade((await msg()).includes('equipamento'), await msg());
  await cel.fill('#aplicador-outro', 'Bomba do vizinho');
  await cel.dispatchEvent('#aplicador-outro', 'input');
  // Outra pessoa
  await cel.click('#mais-outra-pessoa');
  await cel.locator('.outra-pessoa__nome >> nth=0').fill('Zé da diária');
  await cel.dispatchEvent('.outra-pessoa__nome >> nth=0', 'input');
  // Produto Outro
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
  const l = (await lancamentosNoServidor()).find((x) => x.areaOutro === 'Retiro');
  const pessoaOutra = l.pessoas.find((p) => p.nomeOutro);
  igual([l.areaOutro, l.talhaoOutro, l.operacaoOutro, l.aplicadorOutro, pessoaOutra ? pessoaOutra.nomeOutro : null],
    ['Retiro', 'Baixada do córrego', 'Capina química', 'Bomba do vizinho', 'Zé da diária'], 'outros');
  igual(l.foraDoCadastro.length, 6, 'itens fora do cadastro');
});

console.log('\nCELULAR: sinal e formato antigo');

async function preencherSimples(qtd) {
  await limparForm();
  await escolherServicoCartao('Pulverização');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.check('#lista-talhoes input[name=talhao] >> nth=0');
  await checkPessoa('Fulano');
  await cel.check('#lista-aplicadores input[name=aplicadores] >> nth=0');
  await cel.selectOption('.produto__insumo >> nth=0', { label: 'Boro Super' });
  await cel.fill('.produto__qtd >> nth=0', qtd);
  await cel.dispatchEvent('.produto__qtd >> nth=0', 'input');
}

const contarLancamentos = async () => (await lancamentosNoServidor()).length;

await caso('sem sinal: serviço sem produto guarda no celular e vai quando o sinal volta', async () => {
  const antes = await contarLancamentos();
  await ctxCel.setOffline(true);
  await cel.evaluate(() => window.dispatchEvent(new Event('offline')));
  await limparForm();
  await escolherServicoCartao('Desbrota');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.locator('#lista-talhoes label', { hasText: 'Chico1' }).locator('input').check();
  await checkPessoa('Fulano');
  await (await qtdInputDe('Fulano')).fill('250');
  await cel.fill('#observacao', 'desbrota-offline');
  await cel.dispatchEvent('#observacao', 'input');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForSelector('#aviso-fila:not([hidden])');
  verdade(/Sem sinal/.test(await cel.innerText('#texto-fila')), 'sem aviso de sem sinal: ' + await cel.innerText('#texto-fila'));
  verdade(await cel.locator('#enviar-agora').isHidden(), 'sem sinal não adianta oferecer "Enviar agora"');
  verdade(/Guardado no celular/.test(await cel.innerText('#pos-envio-texto')), await cel.innerText('#pos-envio-texto'));
  igual(await contaMeus(), '1', 'fila');
  await foto(cel, 'cel-4-sem-sinal');
  await ctxCel.setOffline(false);
  await cel.evaluate(() => window.dispatchEvent(new Event('online')));
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden, null, { timeout: 15000 });
  igual(await contarLancamentos(), antes + 1, 'lançamento offline não chegou');
});

await caso('item guardado no formato antigo (trabalhadorIds) ainda é aceito pelo servidor', async () => {
  const antes = await contarLancamentos();
  await cel.evaluate(() => {
    const f = JSON.parse(localStorage.getItem('campo.fila') || '[]');
    const u = JSON.parse(localStorage.getItem('campo.usuario'));
    const c = JSON.parse(localStorage.getItem('campo.cadastro'));
    const d = new Date();
    const hoje = d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
    f.push({
      codigo: 'formato-antigo-0001',
      usuarioId: u.id,
      data: hoje,
      areaId: c.areas[0].id,
      talhaoIds: [c.talhoes[0].id],
      operacaoId: c.operacoes.find((o) => o.usaInsumo).id,
      aplicadorIds: [c.aplicadores[0].id],
      trabalhadorIds: [u.id],
      trabalhadorOutro: 'Zezinho Legado',
      itens: [{ insumoId: c.insumos[0].id, quantidade: 1.5, unidade: 'L' }],
      observacao: 'item-formato-antigo',
    });
    localStorage.setItem('campo.fila', JSON.stringify(f));
  });
  await Promise.all([
    cel.waitForResponse((r) => r.url().includes('/api/lancamentos') && r.request().method() === 'POST' && r.status() === 200),
    cel.evaluate(() => window.dispatchEvent(new Event('online'))),
  ]);
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden, null, { timeout: 15000 });
  igual(await contarLancamentos(), antes + 1, 'item legado não foi aceito');
  const legado = (await lancamentosNoServidor()).find((x) => x.observacao === 'item-formato-antigo');
  verdade(Boolean(legado) && legado.trabalhadorOutro === 'Zezinho Legado', 'dados legados preservados');
});

await caso('sinal cai depois de chegar no servidor: reenvio não duplica', async () => {
  const antes = await contarLancamentos();
  let cortou = false;
  await cel.route('**/api/lancamentos', async (rota) => {
    if (!cortou && rota.request().method() === 'POST') {
      cortou = true;
      await rota.fetch();
      await rota.abort('connectionreset');
    } else {
      await rota.continue();
    }
  });
  await preencherSimples('4');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => !document.querySelector('#aviso-fila').hidden);
  igual(await contarLancamentos(), antes + 1, 'chegou uma vez');
  await cel.click('#enviar-agora');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  igual(await contarLancamentos(), antes + 1, 'duplicou no reenvio');
  await cel.unroute('**/api/lancamentos');
});

await caso('servidor fora do ar (502): fica guardado para depois', async () => {
  const antes = await contarLancamentos();
  await cel.route('**/api/lancamentos', (rota) => rota.request().method() === 'POST'
    ? rota.fulfill({ status: 502, body: 'Bad Gateway' }) : rota.continue());
  await preencherSimples('5');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => !document.querySelector('#aviso-fila').hidden);
  await cel.unroute('**/api/lancamentos');
  await cel.click('#enviar-agora');
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden);
  igual(await contarLancamentos(), antes + 1, 'lançamentos');
});

await caso('lista velha no celular (talhão apagado): abre para corrigir', async () => {
  await cel.evaluate(() => {
    const c = JSON.parse(localStorage.getItem('campo.cadastro'));
    c.talhoes.push({ id: 9999, nome: 'Talhão apagado', hectares: 1, areaId: c.areas[0].id, area: c.areas[0].nome });
    localStorage.setItem('campo.cadastro', JSON.stringify(c));
  });
  await cel.route('**/api/cadastro', (rota) => rota.abort());
  await cel.reload();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  await escolherServicoCartao('Pulverização');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.check('#lista-talhoes label:has-text("Talhão apagado") input');
  await checkPessoa('Fulano');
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
  const antes = await contarLancamentos();
  await cel.click('#lista-pessoas button:has-text("Segundo trabalhador")');
  await cel.fill('#pin', '654321');
  await cel.click('#botao-entrar');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  await cel.waitForTimeout(800);
  igual(await contarLancamentos(), antes, 'enviou o lançamento de outra pessoa');
  await cel.click('[data-tela=tela-meus]');
  await cel.waitForSelector('#lista-meus .lancamento--outro');
});

await caso('o dono volta, entra e o guardado vai sozinho', async () => {
  const antes = await contarLancamentos();
  await ctxCel.clearCookies();
  await cel.reload();
  await cel.click('#lista-pessoas button:has-text("Trabalhador de teste")');
  await cel.fill('#pin', '123456');
  await Promise.all([
    cel.waitForResponse((r) => r.url().includes('/api/lancamentos') && r.request().method() === 'POST' && r.status() === 200),
    cel.click('#botao-entrar'),
  ]);
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden, null, { timeout: 15000 });
  igual(await contarLancamentos(), antes + 1, 'lançamento guardado não chegou');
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

await caso('filtro rápido por categoria separa Tratos culturais e Aplicação', async () => {
  await adm.waitForSelector('#filtros-categoria:not([hidden])');
  await adm.locator('#filtros-categoria button', { hasText: 'Tratos culturais' }).click();
  const tratosVisiveis = await adm.locator('#lista .cartao:not([hidden])').count();
  verdade(tratosVisiveis >= 3, 'esperava serviços de tratos culturais');
  await adm.locator('#filtros-categoria button', { hasText: 'Todas' }).click();
});

await caso('administrador corrige uma quantidade, cadastra "Outra pessoa" e aprova serviço sem calda', async () => {
  const c = adm.locator('#lista .cartao', { hasText: '1.200 plantas' });
  await c.scrollIntoViewIfNeeded();
  // Botão de aprovar travado enquanto "Outra pessoa" não é resolvida
  verdade(await c.locator('.cartao__aprovar').isDisabled(), 'deveria travar enquanto Ciclano não é resolvido');
  // Serviço sem produto não mostra produtos nem calda
  verdade(await c.locator('.cartao__grupo-produtos').isHidden(), 'produtos deve estar escondido');
  verdade(await c.locator('.cartao__bloco-calda').isHidden(), 'calda deve estar escondida');
  // Motivos rápidos de serviço
  verdade((await c.locator('[data-motivo-rapido="Faltou alguém"]').count()) === 1, 'motivo rápido Faltou alguém');
  // Corrige a quantidade de Fulano (400 -> 410) e cadastra Ciclano
  await c.locator('.cartao__pessoas tr:not(.linha-pessoa-producao--outro)', { hasText: 'Fulano' }).locator('.linha-pessoa__qtd').fill('410');
  await c.locator('.cartao__pessoas .pessoa-outro-cadastrar').click();
  await adm.waitForFunction(() => /foi para a equipe/i.test(document.querySelector('#mensagem').textContent));
  verdade(!(await c.locator('.cartao__aprovar').isDisabled()), 'aprovar deveria liberar após cadastrar pessoa');
  verdade((await c.locator('.cartao__pessoas-rodape').innerText()).includes('1.210'), 'total ao vivo deveria atualizar para 1.210');
  await c.locator('.cartao__aprovar').click();
  await adm.waitForFunction(() => /virou o serviço #/.test(document.querySelector('#mensagem').textContent));
});

const cartaoOutros = () => adm.locator('#lista .cartao', { hasText: 'Retiro' });

await caso('lançamento com "Outros" aparece em amarelo, com etiqueta e pessoa pendente', async () => {
  verdade((await cartaoOutros().locator('.etiqueta--outro').count()) >= 1, 'sem etiqueta');
  igual(await cartaoOutros().locator('.resolver-outro').count(), 4, 'caixas para resolver');
  verdade(await cartaoOutros().locator('.cartao__aprovar').isDisabled(), 'travado por Zé da diária');
  await cartaoOutros().scrollIntoViewIfNeeded();
  await foto(adm, 'adm-1-fila-com-outros');
});

await caso('aprovar sem resolver os "Outros" é barrado', async () => {
  // Resolve a pessoa primeiro para o botão liberar
  await cartaoOutros().locator('.pessoa-outro-cadastrar').click();
  await adm.waitForFunction(() => /Zé da diária/.test(document.querySelector('#mensagem').textContent));
  await cartaoOutros().locator('.cartao__calda').fill('100');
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
  await c.locator('.cartao__calda').fill('100');
  await c.locator('.cartao__aprovar').click();
  await adm.waitForFunction(() => /aprovado/.test(document.querySelector('#mensagem').textContent));
});

await caso('serviço sem produto aprova sem calda', async () => {
  const c = adm.locator('#lista .cartao', { hasText: 'desbrota-sem-qtd' });
  await limparMsg();
  verdade(await c.locator('.cartao__bloco-calda').isHidden(), 'sem campo de calda');
  await c.locator('.cartao__aprovar').click();
  await adm.waitForFunction(() => /virou o serviço #/.test(document.querySelector('#mensagem').textContent));
});

await caso('duas áreas e receita: já vem marcado, e a tela diz quanto devia ter ido', async () => {
  const c = adm.locator('#lista .cartao', { hasText: 'duas-areas' });
  verdade((await c.innerText()).includes('Sede e Bela Vista'), 'sem as duas áreas');
  igual(await c.locator('.cartao__talhoes input:checked:visible').count(), 2, 'talhões à vista');
  igual([await c.locator('.cartao__calda').inputValue(), await c.locator('.linha-produto__receita').inputValue()], ['1.500', '2'], 'não veio preenchido');
  igual(await c.locator('.cartao__pela-receita').innerText(), 'Pela receita, 1.500 L de calda levam 3 L de Orkestra SC (gastou 3,2).');
  await c.locator('.linha-produto__receita-medida').selectOption('mL/100L');
  await c.locator('.linha-produto__receita').fill('200');
  igual(await c.locator('.cartao__pela-receita').innerText(), 'Pela receita, 1.500 L de calda levam 3 L de Orkestra SC (gastou 3,2).', 'por 100 L');
  await foto(adm, 'adm-3-receita-duas-areas');

  // Em quilos não vai na água: sai o total. Com receita, volta.
  await c.locator('.linha-produto__receita').fill('');
  await c.locator('.linha-produto__unidade').selectOption('kg');
  verdade(await c.locator('.cartao__bloco-calda').isHidden(), 'pediu calda para quilos');
  await c.locator('.linha-produto__receita').fill('2');
  await c.locator('.linha-produto__receita-medida').selectOption('kg/1000L');
  verdade(await c.locator('.cartao__bloco-calda').isVisible(), 'quilos com receita vai na água');
  await c.locator('.linha-produto__receita').fill('');
  await limparMsg();
  await c.locator('.cartao__aprovar').click();
  await adm.waitForFunction(() => /aprovado/.test(document.querySelector('#mensagem').textContent));
});

await caso('dois equipamentos: pergunta quanto cada um fez, e completa o último', async () => {
  const c = adm.locator('#lista .cartao', { hasText: 'Orkestra SC' }).first();
  verdade(await c.locator('.cartao__bloco-calda').isHidden(), 'pediu a calda única');
  const fez = c.locator('.linha-parte:visible .linha-parte__fez');
  igual(await fez.count(), 2, 'linhas');
  await fez.first().fill('1');
  verdade(/a área toda dos talhões marcados/.test(await c.locator('.cartao__soma').innerText()), 'não completou a área');
  const resto = await fez.last().inputValue();
  await fez.first().fill('1,5');
  verdade(await fez.last().inputValue() !== resto, 'não refez a conta');
  await fez.last().fill('90');
  verdade(/ha a mais que a área/.test(await c.locator('.cartao__soma').innerText()), await c.locator('.cartao__soma').innerText());
  // Cada um escreve o total de litros dele, e a tela diz quanto dá por hectare.
  const porHa = c.locator('.linha-parte:visible .linha-parte__por-ha');
  await c.locator('.linha-parte:visible .linha-parte__calda').first().fill('300');
  igual(await porHa.first().innerText(), 'Dá 200 L/ha', 'por hectare');
  await c.locator('.linha-parte:visible .linha-parte__calda').first().fill('7.500');
  await c.locator('.linha-parte:visible .linha-parte__calda').last().fill('10');
  await limparMsg();
  await c.locator('.cartao__aprovar').click();
  await adm.waitForFunction(() => /somam 91,5 ha/.test(document.querySelector('#mensagem').textContent));
  // Quem não sabe volta para a calda única; desmarcando, nada se perdeu.
  await c.locator('.cartao__sem-divisao').check();
  verdade(await c.locator('.cartao__bloco-calda').isVisible(), 'sem a calda única');
  igual(await fez.count(), 0, 'ainda pede a divisão');
  const talhoesDoCartao = c.locator('.cartao__talhoes input:checked');
  const ha = (await talhoesDoCartao.evaluateAll((cs) => cs.map((x) => x.closest('label').innerText)))
    .reduce((soma, t) => soma + Number(t.match(/\(([\d,]+) ha\)/)[1].replace(',', '.')), 0);
  await c.locator('.cartao__calda').fill('1.400');
  const br = (n) => n.toLocaleString('pt-BR', { maximumFractionDigits: 2 });
  igual(await c.locator('.cartao__por-ha').innerText(), `Dá ${br(1400 / ha)} L/ha nos ${br(ha)} ha marcados.`, 'por hectare');
  // Sem talhão marcado não há por quanto dividir; marcando de novo, a conta volta.
  const talhao = await talhoesDoCartao.elementHandles();
  for (const t of talhao) await t.uncheck();
  igual(await c.locator('.cartao__por-ha').innerText(), 'Marque os talhões para ver quanto dá por hectare.');
  for (const t of talhao) await t.check();
  verdade((await c.locator('.cartao__por-ha').innerText()).startsWith('Dá '), 'a conta não voltou');
  await foto(adm, 'adm-3-calda-total');
  await c.locator('.cartao__sem-divisao').uncheck();
  igual(await fez.first().inputValue(), '1,5', 'perdeu o que estava escrito');
  await fez.last().fill('');
  await fez.last().blur();
  await foto(adm, 'adm-3-dois-equipamentos');
});

await caso('calda absurda pede "Aprovar mesmo assim" e aprova (aplicação com produto)', async () => {
  const c = adm.locator('#lista .cartao', { hasText: 'Orkestra SC' }).first();
  await limparMsg();
  await c.locator('.cartao__aprovar').click();
  await c.locator('.cartao__fora-do-comum:not([hidden])').waitFor();
  igual(await c.locator('.cartao__aprovar').innerText(), 'Aprovar mesmo assim', 'texto do botão');
  await foto(adm, 'adm-3-aprovar-mesmo-assim');
  await c.locator('.cartao__aprovar').click();
  await adm.waitForFunction(() => /aprovado/.test(document.querySelector('#mensagem').textContent));
});

await caso('duplo clique em aprovar cria uma aplicação só', async () => {
  const antes = (await apiAdmin('GET', '/api/admin/lancamentos?situacao=aprovado')).corpo.length;
  const c = adm.locator('#lista .cartao', { hasText: 'Boro Super' }).first();
  await limparMsg();
  await c.locator('.cartao__calda').fill('100');
  await c.locator('.cartao__aprovar').dblclick();
  await adm.waitForFunction(() => document.querySelector('#mensagem').textContent ||
    [...document.querySelectorAll('#lista .cartao .cartao__fora-do-comum')].some((el) => !el.hidden));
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
  const c = adm.locator('#lista .cartao', { hasText: 'desbrota-parcial' });
  await limparMsg();
  await c.locator('.cartao__recusa summary').click();
  await c.locator('.cartao__recusar').click();
  verdade((await amsg()).includes('motivo'), await amsg());
  await c.locator('.cartao__motivo').fill('Quantidade errada, anote de novo');
  await c.locator('.cartao__recusar').click();
  await adm.waitForFunction(() => /recusado/.test(document.querySelector('#mensagem').textContent));
  await cel.click('[data-tela=tela-meus]');
  await cel.waitForSelector('#lista-meus .lancamento--recusado');
  const txtRec = await cel.locator('#lista-meus .lancamento--recusado').innerText();
  verdade(txtRec.includes('Quantidade errada'), 'motivo');
  verdade(txtRec.includes('500 plantas'), 'total no Meus: ' + txtRec);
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

await caso('cadastros: talhão com plantas e trabalho com perfil', async () => {
  await adm.selectOption('#cad-talhao-area', { label: 'Sede' });
  await adm.fill('#cad-talhao-nome', 'Cafezal Teste');
  await adm.fill('#cad-talhao-hectares', '2,0');
  await adm.fill('#cad-talhao-plantas', '6000');
  await adm.click('#form-cad-talhao button[type=submit]');
  await adm.waitForFunction(() => /Cafezal Teste/.test(document.querySelector('#mensagem').textContent));
  await adm.click('#qtd-cad-talhoes');
  verdade((await adm.innerText('#lista-cad-talhoes')).includes('6.000 plantas'), 'plantas na lista');

  await adm.fill('#cad-operacao-nome', 'Poda teste');
  await adm.selectOption('#cad-operacao-categoria', 'Tratos culturais');
  await adm.selectOption('#cad-operacao-usa-insumo', 'nao');
  await adm.selectOption('#cad-operacao-equipamento', 'nao');
  await adm.selectOption('#cad-operacao-unidade', 'plantas');
  await adm.click('#form-cad-operacao button[type=submit]');
  await adm.waitForFunction(() => /Poda teste/.test(document.querySelector('#mensagem').textContent));
  await adm.click('#qtd-cad-operacoes');
  verdade((await adm.innerText('#lista-cad-operacoes')).includes('conta plantas'), 'perfil na lista');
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
  await limparForm();
  await cel.click('#data-ontem');
  igual(await cel.inputValue('#data'), await diaNoCelular(1), 'Ontem');
  igual(await cel.getAttribute('#data-ontem', 'aria-pressed'), 'true', 'Ontem não ficou marcado');
  await cel.click('#data-hoje');
  igual(await cel.inputValue('#data'), await diaNoCelular(0), 'Hoje');
});

await caso('perto do botão está escrito o que falta', async () => {
  const t = await cel.innerText('#progresso-form');
  verdade(/^Falta dizer .*onde foi/.test(t), t);
});

await caso('dica de dose por hectare; laranja só quando foge do comum', async () => {
  await escolherServicoCartao('Pulverização');
  await cel.selectOption('#area', { label: 'Sede' });
  await cel.locator('#lista-talhoes label', { hasText: 'Chico1' }).locator('input').check();
  await cel.selectOption('.produto__insumo >> nth=0', { label: 'Boro Super' });
  await cel.selectOption('.produto__unidade >> nth=0', 'L');
  await cel.fill('.produto__qtd >> nth=0', '5');
  const dica = cel.locator('.produto__dica-dose >> nth=0');
  await dica.waitFor({ state: 'visible' });
  verdade(/2,8 ha.*1,79 L por hectare/.test(await dica.innerText()), await dica.innerText());
  await cel.fill('.produto__qtd >> nth=0', '500');
  igual(await cel.locator('.produto__dica-dose--alerta').count(), 1, 'sem alerta para 178 L/ha');
  await cel.selectOption('.produto__unidade >> nth=0', 'kg');
  await cel.fill('.produto__qtd >> nth=0', '300');
  igual(await cel.locator('.produto__dica-dose--alerta').count(), 0, 'alerta falso para adubo');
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

await caso('com tudo preenchido o "Falta dizer" some e o lançamento vai', async () => {
  await checkPessoa('Fulano');
  await cel.check('#lista-aplicadores input[name=aplicadores] >> nth=0');
  await cel.fill('#tanques', '3');
  await cel.fill('#observacao', 'conferir a bomba');
  await cel.dispatchEvent('#observacao', 'input');
  verdade(await cel.locator('#progresso-form').isHidden(), await cel.innerText('#progresso-form'));
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForFunction(() => /Enviado/.test(document.querySelector('#pos-envio-texto').textContent), null, { timeout: 15000 });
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

await caso('servidor sem responder (com Wi-Fi): avisa "Sem sinal" e conta 1 em "Meus"', async () => {
  igual(await contaMeus(), '', 'antes');
  await cel.route('**/api/**', (r) => r.abort('connectionrefused'));
  await cel.fill('#observacao', 'conferir a bomba (corrigido)');
  await cel.dispatchEvent('#observacao', 'input');
  await conferir();
  await cel.click('#confirmar-envio');
  await cel.waitForSelector('#aviso-fila:not([hidden])');
  await cel.waitForFunction(() => /Sem sinal/.test(document.querySelector('#texto-fila').textContent));
  igual(await contaMeus(), '1', 'número no botão Meus');
  await cel.unroute('**/api/**');
  await cel.evaluate(() => window.dispatchEvent(new Event('online')));
  await cel.waitForFunction(() => document.querySelector('#aviso-fila').hidden, null, { timeout: 15000 });
  verdade(await cel.locator('#aviso-offline').isHidden(), 'continuou dizendo que está sem sinal');
  igual(await contaMeus(), '', 'número no botão Meus depois');
});

await caso('ajuda contextual envia contextoTela no celular e no administrador', async () => {
  let ctxCel = null;
  await cel.route('**/api/ajuda', async (rota) => {
    ctxCel = JSON.parse(rota.request().postData() || '{}').contextoTela || null;
    await rota.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify({ resposta: 'ok', usouIa: false }) });
  });
  await limparForm();
  await escolherServicoCartao('Desbrota');
  await cel.click('[data-tela=tela-ajuda]');
  await cel.fill('#ajuda-pergunta', 'Como lanço?');
  await cel.click('#ajuda-enviar');
  await cel.waitForTimeout(300);
  await cel.unroute('**/api/ajuda');
  igual(ctxCel, 'desbrota_producao', 'contextoTela celular');

  let ctxAdm = null;
  await adm.route('**/api/admin/ajuda', async (rota) => {
    ctxAdm = JSON.parse(rota.request().postData() || '{}').contextoTela || null;
    await rota.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify({ resposta: 'ok', usouIa: false }) });
  });
  await adm.click('#aba-cadastros');
  await adm.click('#aba-ajuda');
  await adm.fill('#admin-ajuda-pergunta', 'Como cadastro?');
  await adm.click('#admin-ajuda-enviar');
  await adm.waitForTimeout(300);
  await adm.unroute('**/api/admin/ajuda');
  igual(ctxAdm, 'cadastros_campo', 'contextoTela admin');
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
    for (const termo of ['chico1', 'encosta', 'orkestra', 'pulverizacao']) {
      await adm.fill('#busca-fila', termo);
      const errados = await adm.evaluate((t) => [...document.querySelectorAll('#lista .cartao')].filter((c) => {
        const dados = (c.querySelector('.cartao__titulo').textContent + ' ' +
          c.querySelector('.cartao__quando').textContent + ' ' +
          c.querySelector('.cartao__dados').textContent)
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
  await c.locator('.cartao__recusa summary').click();
  await c.locator('[data-motivo-rapido="Lançamento repetido"]').click();
  igual(await c.locator('.cartao__motivo').inputValue(), 'Lançamento repetido');
  await c.locator('.cartao__motivo').fill('');
});

await caso('celular 360px sem rolagem horizontal e alvos de toque >= 56px', async () => {
  await cel.setViewportSize({ width: 360, height: 740 });
  try {
    const problemas = [];
    for (const telaId of ['tela-nova', 'tela-meus', 'tela-ajuda']) {
      await cel.click(`[data-tela="${telaId}"]`);
      await cel.waitForTimeout(150);
      const med = await cel.evaluate((id) => {
        const raiz = document.getElementById(id);
        const baixos = [];
        if (raiz) {
          for (const el of raiz.querySelectorAll('button, input:not([type=checkbox]):not([type=hidden]), select, textarea, label.marcar, summary')) {
            if (el.closest('[hidden]')) continue;
            const r = el.getBoundingClientRect();
            if (r.width === 0 || r.height === 0) continue;
            if (r.height < 55.5) {
              baixos.push((el.id || el.className || el.tagName) + '=' + Math.round(r.height) + 'px');
            }
          }
        }
        return { scroll: document.documentElement.scrollWidth, inner: window.innerWidth, baixos };
      }, telaId);
      if (med.scroll > med.inner) {
        problemas.push(`${telaId}: scrollWidth=${med.scroll} > innerWidth=${med.inner}`);
      }
      if (med.baixos.length) {
        problemas.push(`${telaId}: alvos baixos (${med.baixos.slice(0, 8).join(', ')})`);
      }
    }
    igual(problemas, [], 'problemas em 360px');
  } finally {
    await cel.setViewportSize({ width: 412, height: 915 });
  }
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
