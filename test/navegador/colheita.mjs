// Bateria da colheita de café num navegador de verdade: o funcionário anota no
// celular, a secretária confere em Aprovações, lança o dia, põe o peso e o
// valor do alqueire, faz o acerto e imprime o recibo.
//
// Como rodar (precisa de Node 18+ e Playwright):
//   1. num terminal:  dart run test/navegador/colheita_servidor.dart
//   2. noutro:        node test/navegador/colheita.mjs
// Servidor recém-aberto a cada rodada: a bateria grava nele.
// Opcional: COLHEITA=http://127.0.0.1:8087  TELAS=pasta/para/capturas
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';

const { chromium } = createRequire(import.meta.url)('playwright');

const BASE = process.env.COLHEITA || 'http://127.0.0.1:8087';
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
function verdade(cond, msg) { if (!cond) throw new Error(msg || 'esperava verdade'); }
function igual(a, b, msg) { if (a !== b) throw new Error(`${msg || ''} esperava ${JSON.stringify(b)}, veio ${JSON.stringify(a)}`); }
function contem(texto, trecho) { if (!texto.includes(trecho)) throw new Error(`esperava "${trecho}" em ${JSON.stringify(texto.slice(0, 400))}`); }
const limpo = (t) => t.replace(/\s+/g, ' ').trim();
async function foto(p, nome) { if (TELAS) await p.screenshot({ path: `${TELAS}/${nome}.png`, fullPage: true }); }

const navegador = await chromium.launch({
  args: ['--lang=pt-BR'],
  env: { ...process.env, LANG: 'pt_BR.UTF-8', LANGUAGE: 'pt_BR' },
});
const errosJs = [];
async function abrirAba(opcoes) {
  const contexto = await navegador.newContext({ locale: 'pt-BR', ...opcoes });
  const p = await contexto.newPage();
  p.setDefaultTimeout(8000);
  p.on('pageerror', (e) => errosJs.push(e.message));
  return p;
}
/** Outro aparelho, com o painel aberto pela administradora. */
async function abrirPainel(opcoes) {
  const p = await abrirAba(opcoes);
  await p.goto(BASE + '/entrar');
  await p.fill('#senha', 'senha-forte-1');
  await p.click('main button[type=submit]');
  await p.waitForSelector('#menu-painel', { state: 'attached' });
  return p;
}
/** O quanto a página passa da largura da tela. */
const sobraDeLado = (p) => p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);

// ------------------------------------------------ celular do funcionário
console.log('\nCELULAR DO FUNCIONÁRIO');
const cel = await abrirAba({ viewport: { width: 360, height: 740 }, isMobile: true, hasTouch: true });
const pessoaDoCelular = (nome) => cel.locator('#lista-pessoas-aplicaram .marcar', { hasText: nome });
const talhaoDoCelular = (nome) => cel.locator('#lista-talhoes .marcar', { hasText: nome });

/** Começa a colheita e marca o talhão [nome]. */
async function comecarColheita(nome) {
  await cel.click('.servico-cartao:has-text("Colheita")');
  await cel.selectOption('#area', { index: 1 });
  await talhaoDoCelular(nome).tap();
}
async function enviar() {
  await cel.click('text=Conferir antes de enviar');
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  await cel.click('#confirmar-envio');
  await cel.waitForSelector('#tela-nova:not([hidden]) #pos-envio:not([hidden])');
}

await caso('entra com o PIN', async () => {
  await cel.goto(BASE + '/campo/');
  await cel.click('text=Fulano Teste');
  await cel.fill('#pin', '123456');
  await cel.click('#botao-entrar');
  await cel.waitForSelector('#tela-nova:not([hidden])');
});

await caso('anota em quilos, com busca de nome, e vê os alqueires', async () => {
  await comecarColheita('Chico2');
  await cel.tap('#medida-quilos');
  contem(await cel.innerText('#peso-do-alqueire'), '34 kg');
  await pessoaDoCelular('Célia').tap();
  await cel.keyboard.type('102,5');
  // Enter volta para a busca, pronta para o próximo nome.
  await cel.fill('#buscar-pessoa', 'davi');
  await pessoaDoCelular('Davi').tap();
  await cel.keyboard.type('88');
  await cel.keyboard.press('Enter');
  igual(await cel.evaluate(() => document.activeElement.id), 'buscar-pessoa', 'foco depois do Enter');
  contem(limpo(await cel.innerText('#total-turma')), '190,5');
  igual(await sobraDeLado(cel), 0, 'rolagem de lado');
  await foto(cel, 'colheita-1-celular-quilos');
});

await caso('quem não está na lista entra escrito, e o valor não aparece', async () => {
  await cel.fill('#buscar-pessoa', '');
  await cel.click('#mais-outra-pessoa');
  await cel.keyboard.type('Rita Nova');
  await cel.locator('.outra-pessoa__qtd').fill('95');
  await cel.click('text=Conferir antes de enviar');
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  const resumo = limpo(await cel.innerText('#tela-conferir'));
  contem(resumo, 'Rita Nova');
  contem(resumo, '285,5');
  verdade(!resumo.includes('R$'), 'o valor da colheita apareceu no celular do funcionário');
  await foto(cel, 'colheita-2-celular-conferir');
  await cel.click('#confirmar-envio');
  await cel.waitForSelector('#pos-envio:not([hidden])');
});

await caso('o mesmo serviço em outro talhão: a turma fica, a quantidade não', async () => {
  await cel.click('#lancar-outro-talhao');
  await talhaoDoCelular('Baixada').tap();
  await cel.tap('#medida-alqueires');
  verdade(await pessoaDoCelular('Célia').locator('input').first().isChecked(), 'a turma não ficou marcada');
  const quantos = await cel.locator('#lista-pessoas-aplicaram .marcar input[inputmode=decimal]:visible, #lista-pessoas-aplicaram input[inputmode=decimal]:visible')
    .evaluateAll((els) => els.map((e) => e.value));
  verdade(quantos.length > 0 && quantos.every((q) => q === ''), 'sobrou quantidade do outro talhão: ' + quantos);
});

await caso('um talhão de cada vez', async () => {
  await talhaoDoCelular('Chico1').tap();
  const marcados = await cel.locator('#lista-talhoes input:checked').count();
  igual(marcados, 1, 'talhões marcados');
  await talhaoDoCelular('Baixada').tap();
});

await caso('alqueires escritos como quilos: o celular avisa antes de enviar', async () => {
  await cel.tap('#medida-quilos');
  await cel.locator('#lista-pessoas-aplicaram input[inputmode=decimal]:visible').first().fill('3,5');
  await cel.click('text=Conferir antes de enviar');
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  contem(await cel.innerText('#avisos-conferir'), 'mas parecem alqueires');
  await cel.click('#voltar-corrigir');
  await cel.tap('#medida-alqueires');
});

await caso('sem sinal fica guardado no celular e vai sozinho depois', async () => {
  await cel.locator('#lista-pessoas-aplicaram input[inputmode=decimal]:visible').first().fill('3,5');
  await cel.context().setOffline(true);
  await enviar();
  await cel.waitForSelector('#aviso-fila:not([hidden])');
  await foto(cel, 'colheita-3-celular-sem-sinal');
  await cel.context().setOffline(false);
  await cel.evaluate(() => dispatchEvent(new Event('online')));
  await cel.waitForSelector('#aviso-fila', { state: 'hidden' });
  await cel.click('[data-tela=tela-meus]');
  await cel.waitForFunction(() => document.querySelectorAll('#lista-meus > li').length >= 4);
});

// ------------------------------------------------------ painel no PC
console.log('\nPAINEL: APROVAÇÕES');
const pc = await abrirPainel({ viewport: { width: 1366, height: 900 } });
const conta = async (dentro = pc) => limpo(await dentro.locator('[data-conta]').first().innerText());
async function abrir(caminho) {
  await pc.goto(BASE + caminho);
}
const aviso = async () => limpo(await pc.locator('.cc-avisos').innerText());
const cartao = (texto) => pc.locator('.cc-campo-card', { hasText: texto }).first();

await caso('a soma acompanha o que a secretária corrige', async () => {
  await abrir('/?aba=aprovacoes');
  const c = cartao('Zeca Novo');
  contem(await conta(c), 'Quilos 1.213');
  await c.locator('[data-quanto]').first().fill('100');
  contem(await conta(c), 'Quilos 1.224,5');
  await c.locator('[data-quanto]').first().fill('88,5');
  await foto(pc, 'colheita-4-aprovacoes');
});

await caso('trocar o talhão mostra o alqueire dele', async () => {
  const c = cartao('Zeca Novo');
  await c.getByText('Corrigir o dia, o talhão ou a medida').click();
  const talhao = c.locator('select[name=talhao_ids]');
  await talhao.selectOption({ label: 'Baixada (Sede)' });
  contem(await c.locator('[data-falta-medida]').innerText(), 'peso e o valor');
  await talhao.selectOption({ label: 'Chico2 (Sede)' });
  contem(await conta(c), 'R$ 1.141,44');
});

await caso('não aprova sem dizer quem é cada nome escrito à mão', async () => {
  const c = cartao('Zeca Novo');
  await c.getByText('Aprovar colheita').click();
  const paulo = c.getByLabel('Quem é Paulo');
  verdade(await paulo.evaluate((e) => !e.validity.valid), 'o navegador deixou passar');
  await paulo.selectOption({ label: 'É Paulo Teste' });
});

await caso('vírgula esquecida pede para conferir, e a correção não se perde', async () => {
  const c = cartao('Zeca Novo');
  await c.locator('[data-quanto]').first().fill('885');
  await c.getByText('Aprovar colheita').click();
  await pc.waitForSelector('text=Conferi, pode aprovar');
  contem(await aviso(), 'Ana Teste com 885 kg, mais do que o triplo do resto da turma');
  igual(await c.locator('[data-quanto]').first().inputValue(), '885', 'número digitado');
  igual(await c.getByLabel('Quem é Paulo').evaluate((e) => e.selectedOptions[0].text), 'É Paulo Teste');
  await c.locator('[data-quanto]').first().fill('88,5');
  await c.getByText('Aprovar colheita').click();
  await pc.waitForSelector('text=já está na Colheita');
});

await caso('quem era novo virou temporário, e a colheita abre pelo link', async () => {
  await abrir('/?aba=equipe&ver=temporarios');
  igual(await pc.getByRole('link', { name: 'Zeca Novo', exact: true }).count(), 1, 'Zeca na equipe');
  igual(await pc.getByRole('link', { name: 'Paulo', exact: true }).count(), 0, 'Paulo repetido');
  await abrir('/?aba=aprovacoes&situacao=aprovado');
  await pc.getByText('Ver na Colheita').first().click();
  contem(await pc.innerText('h2#titulo-onde-colheu'), 'Corrigir a colheita de');
});

await caso('recusar volta para o celular com o motivo, e dá para corrigir', async () => {
  await abrir('/?aba=aprovacoes');
  const c = cartao('Rita Nova');
  await c.locator('summary', { hasText: 'Recusar' }).click();
  await c.locator('[name=motivo]').fill('Faltou o Hugo');
  await c.locator('form[action$="recusar-campo"] button[type=submit]').click();
  await pc.waitForSelector('text=Anotação recusada');

  await cel.click('[data-tela=tela-nova]');
  await cel.click('[data-tela=tela-meus]');
  const recusado = cel.locator('#lista-meus > li', { hasText: 'Faltou o Hugo' });
  await recusado.waitFor();
  await recusado.getByRole('button', { name: /Corrigir/ }).click();
  await cel.waitForSelector('#tela-nova:not([hidden])');
  verdade(await cel.locator('#medida-quilos[aria-pressed=true]').isVisible(), 'perdeu a medida em quilos');
  contem(limpo(await cel.innerText('#total-turma')), '285,5');
  await cel.fill('#buscar-pessoa', 'hugo');
  await pessoaDoCelular('Hugo').tap();
  await cel.keyboard.type('77');
  await enviar();
});

// ------------------------------------------------ celular do administrador
console.log('\nCELULAR DO ADMINISTRADOR');
const adm = await abrirAba({ viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true });
await caso('aprova pelo celular, com a mesma conta do painel', async () => {
  await adm.goto(BASE + '/campo/aprovacoes');
  await adm.waitForSelector('#admin option', { state: 'attached' });
  await adm.fill('#senha', 'senha-forte-1');
  await adm.click('#tela-entrar button[type=submit]');
  const c = adm.locator('.cartao').filter({ has: adm.locator('h2, h3', { hasText: 'Chico2' }) }).first();
  await c.waitFor();
  contem(limpo(await c.locator('.cartao__pessoas-rodape').innerText()), '362,5 kg');
  contem(limpo(await c.locator('.cartao__pessoas-rodape').innerText()), 'alqueires R$ ');
  igual(await sobraDeLado(adm), 0, 'rolagem de lado');
  await foto(adm, 'colheita-5-celular-aprovar');
  await c.locator('.cartao__aprovar').click();
  // Célia e Davi já têm colheita no Chico2 hoje, aprovada pelo painel.
  await c.locator('.cartao__fora-do-comum:not([hidden])').waitFor();
  contem(await c.locator('.cartao__fora-do-comum').innerText(), 'confirme só se for outra pesagem');
  await c.locator('.cartao__aprovar', { hasText: 'Aprovar mesmo assim' }).click();
  await adm.waitForSelector('text=já está na Colheita');
});

// ------------------------------------------------------ painel: colheita
console.log('\nPAINEL: COLHEITA');
await caso('peso e valor: preenche o talhão que faltava', async () => {
  await abrir('/?aba=colheita&ver=medidas');
  await pc.getByLabel('Peso de 1 alqueire do talhão Baixada, em quilos').fill('32');
  await pc.getByLabel('Valor de 1 alqueire do talhão Baixada, em reais').fill('31,50');
  // Vale desde antes do que já foi colhido lá.
  const ha = new Date(Date.now() - 20 * 864e5).toISOString().slice(0, 10);
  await pc.fill('#md_desde', ha);
  await foto(pc, 'colheita-6-peso-e-valor');
  await pc.click('main form button.cc-btn--principal');
  await pc.waitForSelector('text=Peso e valor salvos em 1 talhão');
  igual(await pc.getByLabel('Valor de 1 alqueire do talhão Baixada, em reais').inputValue(), '31,5');
});

await caso('lançar o dia só com o teclado', async () => {
  await abrir('/?aba=colheita');
  await pc.selectOption('#col_talhao', { label: 'Chico1 (Sede)' });
  await pc.locator('input[name=em][value=alqueires]').check();
  contem(await pc.locator('[data-medida-do-dia]').innerText(), '30 kg');
  const campos = pc.locator('[data-quanto]');
  await campos.nth(0).focus();
  for (const quanto of ['3,5', '4', '2,75', '5']) {
    await pc.keyboard.type(quanto);
    await pc.keyboard.press('Enter');
  }
  igual(await pc.evaluate(() => document.activeElement.name), await campos.nth(4).getAttribute('name'), 'Enter foi para a pessoa errada');
  contem(await conta(), 'Alqueires 15,25');
  contem(await conta(), 'R$ 457,50');
  await foto(pc, 'colheita-7-lancar');
});

await caso('sair sem salvar avisa antes de perder a lista', async () => {
  let perguntou = false;
  pc.once('dialog', (d) => { perguntou = d.type() === 'beforeunload'; d.dismiss(); });
  await pc.click('#menu-painel a[href="/?aba=inicio"]', { noWaitAfter: true });
  await pc.waitForTimeout(400);
  verdade(perguntou, 'saiu sem perguntar');
  contem(await conta(), 'Alqueires 15,25');
  await pc.click('text=Salvar colheita');
  await pc.waitForSelector('text=4 pessoas, 15,25 alqueires, R$ 457,50.');
});

await caso('corrigir com a tela velha não desfaz a correção de outra pessoa', async () => {
  const corrigir = await pc.locator('a[aria-label^="Corrigir Chico1"]').first().getAttribute('href');
  const outro = await abrirPainel({ viewport: { width: 1366, height: 900 } });
  await outro.goto(BASE + corrigir);
  const numero = (p, qual) => p.locator('[data-quanto]').nth(qual);

  // Número fora do comum volta para conferir com o que foi digitado.
  await abrir(corrigir);
  await numero(pc, 0).fill('35');
  await pc.click('text=Salvar correção');
  await pc.waitForSelector('text=Conferi, pode salvar');
  igual(await numero(pc, 0).inputValue(), '35', 'número digitado');
  await numero(pc, 0).fill('3');
  await pc.click('text=Salvar correção');
  await pc.waitForSelector('text=corrigida');

  // A tela velha é recusada e passa a mostrar o que está guardado.
  await numero(outro, 1).fill('9');
  await outro.click('text=Salvar correção');
  await outro.waitForSelector('text=mudou depois que você abriu a tela');
  igual(await numero(outro, 0).inputValue(), '3', 'correção da outra pessoa');
  igual(await numero(outro, 1).inputValue(), '4', 'número que não foi salvo');
  await outro.context().close();
});

await caso('documento colado na lista de temporários não vai para o endereço', async () => {
  await abrir('/?aba=equipe&ver=temporarios');
  const lista = 'Nair Teste\nOtto Teste 111.444.777-35';
  await pc.fill('#ch_nomes', lista);
  await pc.click('#form-chegada button[type=submit]');
  await pc.waitForSelector('text=linha 2, "Otto Teste"');
  verdade(!pc.url().includes('777'), 'o documento foi para o endereço da página');
  igual(await pc.inputValue('#ch_nomes'), lista, 'a lista digitada');
});

await caso('buscar um nome na lista do acerto', async () => {
  await abrir('/?aba=colheita&ver=acerto');
  await pc.fill('#busca_acerto', 'cel');
  igual(await pc.locator('#tabela_acerto tbody tr:visible').count(), 1, 'linhas depois da busca');
  await foto(pc, 'colheita-8-para-receber');
  await pc.click('[aria-label="Fazer o acerto de Célia Teste"]');
  contem(await pc.innerText('h2'), 'Acerto de Célia Teste');
});

let diasPagos;
const diasParaPagar = () => pc.locator('input[name=dias]').evaluateAll((els) => els.map((e) => e.value));
await caso('a conta segue os dias marcados, mesmo salteados', async () => {
  const dias = pc.locator('input[name=dias]');
  const quantos = await dias.count();
  verdade(quantos >= 6, 'poucos dias para o teste: ' + quantos);
  await pc.fill('#ac_desconto', '0');
  const valores = await dias.evaluateAll((els) => els.map((e) => Number(e.dataset.valor)));
  for (let i = 0; i < quantos; i++) await dias.nth(i).setChecked(i === 1 || i === 4);
  diasPagos = (await diasParaPagar()).filter((_, i) => i === 1 || i === 4);
  const reais = ((valores[1] + valores[4]) / 100).toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' }).replace(/\s/g, ' ');
  contem(await conta(), reais);
  // O adiantamento de R$ 150 sai da conta.
  await pc.fill('#ac_desconto', '50');
  const falta = ((valores[1] + valores[4]) / 100 - 50).toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' }).replace(/\s/g, ' ');
  contem(await conta(), falta);
});

await caso('Pix pede a chave e cheque pede o número e o banco', async () => {
  await pc.check('input[name=forma][value=Pix]');
  verdade(await pc.locator('#ac_pix').isVisible(), 'não pediu a chave');
  verdade(await pc.locator('#ac_pix').evaluate((e) => e.required), 'a chave não é obrigatória');
  await pc.check('input[name=forma][value=Cheque]');
  verdade(!(await pc.locator('#ac_pix').isVisible()), 'a chave Pix ficou na tela');
  await pc.locator('form[data-acerto] input[name=cheque_numero]').fill('000124');
  await foto(pc, 'colheita-9-acerto');
  await pc.click('text=Fechar acerto');
  await pc.waitForSelector('.cc-recibo');
});

await caso('o recibo traz os dias, o desconto, o cheque e a linha para assinar', async () => {
  const recibo = limpo(await pc.innerText('.cc-recibo'));
  igual(await pc.locator('.cc-recibo tbody tr').count(), 2, 'dias no recibo');
  contem(recibo, 'Adiantamento descontado');
  contem(recibo, 'nº 000124');
  contem(recibo, 'Célia Teste');
  await foto(pc, 'colheita-10-recibo');
  // No papel sai só o recibo.
  await pc.emulateMedia({ media: 'print' });
  verdade(!(await pc.locator('#menu-painel').isVisible()), 'o menu foi para o papel');
  verdade(!(await pc.locator('text=Imprimir recibo').isVisible()), 'os botões foram para o papel');
  await pc.emulateMedia({ media: 'screen' });
});

await caso('o dia pago some do acerto e entra nos gastos', async () => {
  await abrir('/?aba=colheita&ver=acerto');
  await pc.click('[aria-label="Fazer o acerto de Célia Teste"]');
  await pc.waitForSelector('input[name=dias]');
  const faltam = await diasParaPagar();
  verdade(!faltam.some((d) => diasPagos.includes(d)), 'dia pago ainda na lista: ' + faltam);
  await abrir('/?aba=despesas&ver=extrato');
  await pc.locator('main a', { hasText: 'Colheita: Célia Teste' }).first().click();
  await pc.click('main a:has-text("abra o recibo na Colheita")');
  contem(await pc.innerText('#sec-recibos'), 'Célia Teste');
});

await caso('desfazer devolve os dias e o recibo fica marcado', async () => {
  await abrir('/?aba=colheita&ver=recibos');
  const linha = pc.locator('#sec-recibos tbody tr').first();
  await linha.locator('summary').click();
  await linha.locator('button', { hasText: 'Desfazer' }).click();
  await pc.waitForSelector('#sec-recibos');
  contem(await pc.locator('#sec-recibos tbody tr').first().innerText(), 'Desfeito');
  await abrir('/?aba=colheita&ver=acerto');
  await pc.click('[aria-label="Fazer o acerto de Célia Teste"]');
  await pc.waitForSelector('input[name=dias]');
  const voltaram = await diasParaPagar();
  verdade(diasPagos.every((d) => voltaram.includes(d)), 'os dias não voltaram: ' + voltaram);
});

// ------------------------------------------------ painel: a turma toda
console.log('\nPAINEL: ACERTAR A TURMA TODA');
const diaIso = (atras) => new Date(Date.now() - atras * 864e5 - 3 * 36e5).toISOString().slice(0, 10);
const naLista = pc.locator('#tabela_turma tbody tr');
const naLinha = (nome) => naLista.filter({ hasText: nome });
const chequeDe = (nome) => pc.getByLabel(`Cheque nº de ${nome}`);
let recibosDaTurma = '';

await caso('todo mundo vem marcado, e a conta é de quem fica', async () => {
  await abrir('/?aba=parametros');
  await pc.fill('#par_nome', 'Fazenda Teste');
  await pc.click('text=Salvar parâmetros');
  await pc.waitForSelector('text=Parâmetros atualizados');
  await abrir('/?aba=colheita&ver=acerto');
  await pc.click('text=Acertar a turma toda');
  const pessoas = await naLista.count();
  igual(await naLista.locator('input[name=pessoa_id]:checked').count(), pessoas, 'pessoas marcadas');
  contem(await conta(), `Pessoas ${pessoas}`);
  const antes = await conta();
  await naLinha('Bento Teste').locator('input[name=pessoa_id]').uncheck();
  contem(await conta(), `Pessoas ${pessoas - 1}`);
  verdade(await conta() !== antes, 'a conta não mudou');
});

await caso('com outros dias escolhidos, só fecha depois de Mostrar', async () => {
  const fechar = pc.locator('button', { hasText: 'Fechar acerto da turma' });
  await pc.fill('#tu_de', diaIso(6));
  await pc.fill('#tu_ate', diaIso(1));
  verdade(await fechar.isDisabled(), 'deixou fechar com a lista dos outros dias');
  verdade(await pc.locator('[data-mudou-os-dias]').isVisible(), 'não disse o que fazer');
  await pc.click('text=Mostrar');
  await pc.waitForURL(/ate=/);
  verdade(await fechar.isEnabled(), 'não deixa fechar');
  contem(await pc.innerText('#titulo-quem-recebe + p'), 'de ' + diaIso(6).split('-').reverse().join('/'));
});

await caso('Pix: Enter anda nas chaves que faltam e não fecha sozinho', async () => {
  await pc.check('input[name=forma][value=Pix]');
  const chaves = pc.locator('input[name^=chave_]:visible');
  const quantas = await chaves.count();
  verdade(quantas > 1, 'chaves para escrever: ' + quantas);
  await chaves.first().focus();
  for (let i = 0; i < quantas; i++) await pc.keyboard.press('Enter');
  igual(limpo(await pc.evaluate(() => document.activeElement.textContent)), 'Fechar acerto da turma', 'onde o Enter parou');
  contem(pc.url(), 'ver=turma');
  // Quem sai da lista não precisa da chave.
  const daGilda = pc.getByLabel('Chave Pix de Gilda Teste');
  verdade(await daGilda.isEnabled(), 'não pede a chave da Gilda');
  await naLinha('Gilda Teste').locator('input[name=pessoa_id]').uncheck();
  verdade(await daGilda.isDisabled(), 'ainda pede a chave da Gilda');
  await foto(pc, 'colheita-11-turma-pix');
  await pc.click('text=Marcar todos');
  verdade(await daGilda.isEnabled(), 'marcar todos não pediu a chave da Gilda');
});

await caso('folha de cheque repetida pergunta, e nada do que foi escrito se perde', async () => {
  await pc.check('input[name=forma][value=Cheque]');
  await pc.click('text=Desmarcar todos');
  contem(await pc.innerText('[data-conta-vazia]'), 'Marque pelo menos uma pessoa');
  for (const nome of ['Ana Teste', 'Davi Teste', 'Elza Teste']) {
    await naLinha(nome).locator('input[name=pessoa_id]').check();
  }
  await pc.fill('#tu_banco', 'Banco Teste');
  await chequeDe('Ana Teste').fill('000301');
  await chequeDe('Davi Teste').fill('000302');
  await chequeDe('Elza Teste').fill('000302');
  await pc.click('text=Fechar acerto da turma');
  await pc.waitForSelector('text=Conferi, pode fechar');
  contem(await aviso(), 'Já existe cheque com o nº 000302');
  igual(await naLista.locator('input[name=pessoa_id]:checked').count(), 3, 'pessoas marcadas');
  igual(await chequeDe('Ana Teste').inputValue(), '000301', 'número do cheque da Ana');
  igual(await chequeDe('Elza Teste').inputValue(), '000302', 'número do cheque da Elza');
  contem(await conta(), 'Pessoas 3');
  await chequeDe('Elza Teste').fill('000303');
  await foto(pc, 'colheita-12-turma-cheque');
  await pc.click('text=Fechar acerto da turma');
  await pc.waitForSelector('.cc-recibo');
});

await caso('sai um recibo para cada pessoa, com o nome da fazenda', async () => {
  recibosDaTurma = new URL(pc.url()).pathname + '?id=' + new URL(pc.url()).searchParams.get('id');
  contem(await aviso(), 'Acerto de 3 pessoas salvo');
  const recibos = pc.locator('.cc-recibo');
  igual(await recibos.count(), 3, 'recibos');
  for (const [i, nome, cheque] of [[0, 'Ana Teste', '000301'], [1, 'Davi Teste', '000302'], [2, 'Elza Teste', '000303']]) {
    const texto = limpo(await recibos.nth(i).innerText());
    contem(texto, 'Recebi de Fazenda Teste a quantia de');
    contem(texto, nome);
    contem(texto, `Cheque nº ${cheque}, Banco Teste`);
  }
  await foto(pc, 'colheita-13-recibos-da-turma');
  // No papel saem só os recibos, e o da pessoa não se parte entre duas folhas.
  await pc.emulateMedia({ media: 'print' });
  verdade(!(await pc.locator('#menu-painel').isVisible()), 'o menu foi para o papel');
  verdade(!(await pc.locator('text=Quanto pagar a cada pessoa').isVisible()), 'a lista foi para o papel');
  igual(await recibos.first().evaluate((e) => getComputedStyle(e).breakInside), 'avoid');
  await pc.emulateMedia({ media: 'screen' });
  // Quem paga no terreiro, com o celular na mão, vê a mesma lista.
  const tela = pc.viewportSize();
  await pc.setViewportSize({ width: 360, height: 740 });
  verdade(await pc.locator('text=Quanto pagar a cada pessoa').isVisible(), 'a lista sumiu no celular');
  igual(await sobraDeLado(pc), 0, 'pixels a mais no celular');
  await foto(pc, 'colheita-14-recibos-da-turma-celular');
  await pc.setViewportSize(tela);
});

await caso('quem já recebeu sai da turma, e desfazer todos devolve', async () => {
  const daAna = async () => {
    await abrir(`/?aba=colheita&ver=turma&de=${diaIso(6)}&ate=${diaIso(1)}`);
    return naLinha('Ana Teste').count();
  };
  igual(await daAna(), 0, 'a Ana na lista depois de receber');
  await abrir(recibosDaTurma + '&novo=1');
  await pc.click('text=Saiu errado? Desfazer todos');
  await pc.click('button:has-text("Desfazer 3 recibos")');
  await pc.waitForSelector('text=3 recibos desfeitos');
  igual(await daAna(), 1, 'a Ana na lista depois de desfazer');
  await abrir(recibosDaTurma + '&novo=1');
  igual(await pc.locator('.cc-recibo__desfeito').count(), 3, 'recibos marcados como desfeitos');
  verdade(!(await pc.locator('main').innerText()).includes('salvo'), 'ainda diz que salvou');
  igual(await pc.locator('text=Quanto pagar a cada pessoa').count(), 0, 'ainda manda pagar');
});

// --------------------------------------------------------- telas pequenas
console.log('\nPAINEL NO CELULAR (360 px)');
const mini = await abrirPainel({ viewport: { width: 360, height: 740 }, isMobile: true, hasTouch: true });
for (const [nome, caminho] of [
  ['Aprovações', '/?aba=aprovacoes'],
  ['Lançar', '/?aba=colheita'],
  ['Acerto', '/?aba=colheita&ver=acerto'],
  ['Acertar a turma', '/?aba=colheita&ver=turma'],
  ['Recibos da turma', recibosDaTurma + '&novo=1'],
  ['Colhido', '/?aba=colheita&ver=colhido'],
  ['Recibos', '/?aba=colheita&ver=recibos'],
  ['Peso e valor', '/?aba=colheita&ver=medidas'],
  ['Temporários', '/?aba=equipe&ver=temporarios'],
]) {
  await caso(`${nome}: cabe na tela, sem rolar de lado`, async () => {
    await mini.goto(BASE + caminho);
    igual(await sobraDeLado(mini), 0, 'pixels a mais');
    await foto(mini, 'colheita-mini-' + nome.toLowerCase().replace(/\W/g, ''));
  });
}

console.log('');
await caso('nenhum erro de JavaScript', async () => {
  igual(errosJs.length, 0, errosJs.join(' | '));
});

await navegador.close();
console.log(`\n${passou} passaram, ${falhas.length} falharam`);
if (falhas.length) process.exit(1);
