// Bateria da tela Equipe num navegador de verdade, com cliques e digitação
// como os de quem usa: cadastro com nome curto e nome igual, PIN para vários
// de uma vez, perfil com calendário e atestado, a chamada do dia, o salário do
// dono e a lista de pessoas do celular do trabalhador.
//
// Como rodar (precisa de Node 18+ e Playwright):
//   1. num terminal:  dart run test/navegador/equipe_servidor.dart
//   2. noutro:        node test/navegador/equipe.mjs
// Servidor recém-aberto a cada rodada: a bateria grava nele.
// Opcional: EQUIPE=http://127.0.0.1:8089  TELAS=pasta/para/capturas
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';

const { chromium } = createRequire(import.meta.url)('playwright');

const BASE = process.env.EQUIPE || 'http://127.0.0.1:8089';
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
function naoContem(texto, trecho) { if (texto.includes(trecho)) throw new Error(`não esperava "${trecho}" em ${JSON.stringify(texto.slice(0, 400))}`); }
const limpo = (t) => t.replace(/\s+/g, ' ').trim();
async function foto(p, nome) { if (TELAS) await p.screenshot({ path: `${TELAS}/${nome}.png`, fullPage: true }); }

// O dia de hoje no relógio da fazenda, e outros contados dele.
const agora = new Date(Date.now() - 3 * 3600e3);
function ha(dias) {
  const d = new Date(agora);
  d.setUTCDate(d.getUTCDate() - dias);
  return d.toISOString().slice(0, 10);
}
const br = (iso) => iso.split('-').reverse().join('/');
const mesDe = (iso) => iso.slice(0, 7);

const navegador = await chromium.launch({
  args: ['--lang=pt-BR'],
  env: { ...process.env, LANG: 'pt_BR.UTF-8', LANGUAGE: 'pt_BR' },
});
const erros = [];
async function abrirAba(opcoes) {
  const contexto = await navegador.newContext({ locale: 'pt-BR', timezoneId: 'America/Sao_Paulo', ...opcoes });
  const p = await contexto.newPage();
  p.setDefaultTimeout(6000);
  p.on('pageerror', (e) => erros.push(e.message));
  p.on('response', (r) => { if (r.status() >= 500) erros.push(`${r.status()} em ${r.url()}`); });
  return p;
}
/** Outro aparelho, com o painel aberto por [quem]. */
async function abrirPainel(quem, opcoes) {
  const p = await abrirAba(opcoes);
  await p.goto(BASE + '/entrar');
  await p.selectOption('#usuario_id', { label: quem });
  await p.fill('#senha', 'senha-forte-1');
  await p.click('main button[type=submit]');
  await p.waitForSelector('#menu-painel', { state: 'attached' });
  return p;
}
const sobraDeLado = (p) => p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);

const computador = { viewport: { width: 1366, height: 850 } };
const celular = { viewport: { width: 360, height: 740 }, isMobile: true, hasTouch: true };
const pc = await abrirPainel('Dona Teste', computador);
const ver = (parte, mais = '', p = pc) => p.goto(`${BASE}/?aba=equipe&ver=${parte}${mais}`);
const aviso = async (p = pc) => limpo(await p.locator('.cc-avisos').innerText());
/** Clica e espera a página seguinte, com o recado dela. */
async function mandar(botao, p = pc) {
  await Promise.all([p.waitForNavigation(), p.click(botao)]);
  return aviso(p);
}
const linhaDe = (nome, p = pc) => p.locator('#tabela_equipe tbody tr', { has: p.getByRole('link', { name: nome, exact: true }) });
const marcar = (nome, p = pc) => linhaDe(nome, p).locator('label.cc-check-card').click();
async function abrirCadastro(nome, p = pc) {
  await ver('pessoas', '', p);
  await p.getByRole('link', { name: `Mudar o cadastro de ${nome}`, exact: true }).click();
  await p.waitForSelector('#form-mudar-pessoa');
}
async function abrirPerfil(nome, mes, p = pc) {
  await ver('pessoas', '', p);
  await p.getByRole('link', { name: nome, exact: true }).first().click();
  await p.waitForSelector('#sec-perfil');
  if (mes) {
    await p.goto(p.url().split('#')[0] + `&mes=${mes}`);
  }
}
/** O número do resumo do mês: "Foi", "Faltou", "Diárias"... */
const resumo = async (rotulo, p = pc) => limpo(await p.locator('.cc-resumo > div', { has: p.locator(`dt:text-is("${rotulo}")`) }).locator('dd').innerText());

// --------------------------------------------------- celular do trabalhador
console.log('\nCELULAR DO TRABALHADOR');
const cel = await abrirAba(celular);
const pessoasDoCelular = async () => {
  await cel.goto(BASE + '/campo/');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  // Na segunda vez o rascunho já volta com o serviço escolhido.
  const desbrota = cel.locator('.servico-cartao:has-text("Desbrota")');
  if (await desbrota.isVisible()) await desbrota.click();
  await cel.waitForSelector('#lista-pessoas-aplicaram .marcar', { state: 'attached' });
  return limpo(await cel.locator('#lista-pessoas-aplicaram').textContent());
};

await caso('entra com o PIN e não vê quem não é do campo', async () => {
  await cel.goto(BASE + '/campo/');
  await cel.click('text=Fulano de Tal');
  await cel.fill('#pin', '123456');
  await cel.click('#botao-entrar');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  const nomes = await pessoasDoCelular();
  contem(nomes, 'Beltrana Souza');
  contem(nomes, 'Zeca');
  naoContem(nomes, 'Ciclana do Escritório');
  naoContem(nomes, 'Antigo Ajudante');
  await foto(cel, 'equipe-1-celular-do-trabalhador');
});

// ------------------------------------------------- várias pessoas de uma vez
console.log('\nEQUIPE TODA');

await caso('a barra só aparece com alguém marcado, e diz quem', async () => {
  await ver('pessoas');
  verdade(!(await pc.isVisible('#form-marcadas')), 'a barra apareceu sem ninguém marcado');
  await marcar('Beltrana Souza');
  await marcar('Zeca');
  igual(limpo(await pc.innerText('[data-marcados]')), 'Marcados: Beltrana Souza, Zeca.');
  await foto(pc, 'equipe-2-marcados');
  await marcar('Zeca');
  igual(limpo(await pc.innerText('[data-marcados]')), 'Marcados: Beltrana Souza.');
  await marcar('Beltrana Souza');
  verdade(!(await pc.isVisible('#form-marcadas')), 'a barra ficou depois de desmarcar');
});

await caso('"Marcar todos" marca e desmarca a lista inteira', async () => {
  await pc.click('text=Marcar todos');
  igual(await pc.locator('#tabela_equipe input:checked').count(), 8);
  await pc.click('text=Desmarcar todos');
  igual(await pc.locator('#tabela_equipe input:checked').count(), 0);
  verdade(!(await pc.isVisible('#form-marcadas')), 'a barra ficou');
});

await caso('ir ao perfil e voltar não deixa a barra errada', async () => {
  await marcar('Zeca');
  await pc.getByRole('link', { name: 'Beltrana Souza', exact: true }).click();
  await pc.waitForSelector('#sec-perfil');
  await pc.goBack();
  await pc.waitForSelector('#tabela_equipe');
  await pc.waitForTimeout(100);
  const marcados = await pc.locator('#tabela_equipe input:checked').count();
  igual(await pc.isVisible('#form-marcadas'), marcados > 0, `com ${marcados} marcado(s), barra`);
});

await caso('PIN com letra ou curto não sai da tela; certo dá o acesso a todos', async () => {
  await ver('pessoas');
  await marcar('Beltrana Souza');
  await marcar('Zeca');
  await pc.click('text=Dar acesso ao celular');
  await pc.waitForSelector('#form-dar-acesso');
  igual(await pc.locator('#form-dar-acesso input[inputmode=numeric]').count(), 2, 'campos de PIN');
  const [beltrana, zeca] = [pc.getByLabel('PIN de Beltrana Souza'), pc.getByLabel('PIN de Zeca')];
  await beltrana.pressSequentially('12a4567');
  igual(await beltrana.inputValue(), '12a456', 'passou de 6');
  await zeca.pressSequentially('123');
  await pc.click('#form-dar-acesso button[type=submit]');
  await pc.waitForTimeout(150);
  verdade(pc.url().includes('dar='), 'saiu da tela com o PIN errado');
  verdade(!pc.url().includes('123'), 'o PIN foi para o endereço');
  await foto(pc, 'equipe-3-dar-pin');
  await beltrana.fill('111222');
  await zeca.fill('333444');
  contem(await mandar('#form-dar-acesso button[type=submit]'), 'Beltrana Souza e Zeca já podem entrar no celular');
  contem(await linhaDe('Zeca').innerText(), 'usa o celular');
});

await caso('voltar no navegador depois de dar o PIN não dá o acesso de novo', async () => {
  await pc.goBack();
  await pc.waitForSelector('#sec-dar-acesso');
  if (await pc.isVisible('#form-dar-acesso')) {
    const campos = pc.locator('#form-dar-acesso input[inputmode=numeric]');
    for (let i = 0; i < await campos.count(); i++) await campos.nth(i).fill('999999');
    contem(await mandar('#form-dar-acesso button[type=submit]'), 'já usa o celular');
  } else {
    contem(await pc.innerText('#sec-dar-acesso'), 'já usa o celular');
  }
});

await caso('o PIN novo entra no celular de verdade', async () => {
  const outro = await abrirAba(celular);
  await outro.goto(BASE + '/campo/');
  await outro.click('text=Zeca');
  await outro.fill('#pin', '333444');
  await outro.click('#botao-entrar');
  await outro.waitForSelector('#tela-nova:not([hidden])');
  await outro.context().close();
});

await caso('"Não são do campo" tira da lista do celular, e dá para voltar', async () => {
  await ver('pessoas');
  await marcar('Beltrana Souza');
  contem(await mandar('button[value=fora]'), 'Beltrana Souza não aparece mais na lista do celular');
  contem(await linhaDe('Beltrana Souza').innerText(), 'Fora do campo');
  naoContem(await pessoasDoCelular(), 'Beltrana Souza');
  await marcar('Beltrana Souza');
  await mandar('button[value=campo]');
  naoContem(await linhaDe('Beltrana Souza').innerText(), 'Fora do campo');
  contem(await pessoasDoCelular(), 'Beltrana Souza');
});

// ------------------------------------------------------------- acrescentar
console.log('\nACRESCENTAR PESSOA');
const nova = '#form-nova-pessoa';
const avisoDoNome = () => pc.locator(`${nova} [data-aviso-do-nome]`);
/** O que o aviso do nome diz, quando aparece. */
async function dizDoNome(form = nova) {
  const aviso = pc.locator(`${form} [data-aviso-do-nome]`);
  await aviso.waitFor();
  return limpo(await aviso.innerText());
}
const quantos = async (nome) => {
  await ver('pessoas');
  return linhaDe(nome).count();
};

await caso('nome com menos de 5 letras pede "Sem sobrenome" e não salva sem ele', async () => {
  await ver('pessoas');
  await pc.click('#pe_nome');
  await pc.keyboard.type('Tião');
  verdade(!(await avisoDoNome().isVisible()), 'avisou no meio da palavra');
  await pc.keyboard.press('Tab');
  contem(await dizDoNome(), '"Tião" tem menos de 5 letras');
  await foto(pc, 'equipe-4-nome-curto');
  await pc.click(`${nova} button[type=submit]`);
  await pc.waitForTimeout(150);
  verdade(!pc.url().includes('ok='), 'salvou o nome curto');
  // Enter no nome também não passa.
  await pc.focus('#pe_nome');
  await pc.keyboard.press('Enter');
  await pc.waitForTimeout(150);
  verdade(!pc.url().includes('ok='), 'salvou o nome curto com Enter');
  await pc.click(`${nova} label:has-text("Sem sobrenome")`);
  await avisoDoNome().waitFor({ state: 'hidden' });
  contem(await mandar(`${nova} button[type=submit]`), '"Tião" entrou na equipe');
  contem(await linhaDe('Tião').innerText(), 'Sem sobrenome');
});

await caso('nome igual avisa na hora, com ou sem acento, e não salva', async () => {
  await ver('pessoas');
  await pc.click('#pe_nome');
  await pc.keyboard.type('  fulano   DE tal ');
  await pc.keyboard.press('Tab');
  contem(await dizDoNome(), 'Já existe "Fulano de Tal"');
  await pc.click(`${nova} button[type=submit]`);
  await pc.waitForTimeout(150);
  verdade(!pc.url().includes('ok='), 'salvou o nome repetido');
  // Sem a conferência do navegador, o servidor recusa e a tela volta com tudo.
  await pc.fill('#pe_obs', 'Texto que não pode sumir');
  await pc.evaluate((f) => { document.querySelector(f).noValidate = true; }, nova);
  contem(await mandar(`${nova} button[type=submit]`), 'Já existe "Fulano de Tal" na equipe');
  igual(await pc.inputValue('#pe_obs'), 'Texto que não pode sumir');
  contem(await dizDoNome(), 'Já existe');
  // Acrescentar o sobrenome tira o aviso.
  await pc.fill('#pe_nome', 'Fulano de Tal Filho');
  await pc.keyboard.press('Tab');
  await avisoDoNome().waitFor({ state: 'hidden' });
});

await caso('quem está desativado também é achado pelo nome', async () => {
  await ver('pessoas');
  await pc.fill('#pe_nome', 'antigo ajudante');
  await pc.keyboard.press('Tab');
  contem(await dizDoNome(), 'está desativado');
});

await caso('nome parecido avisa, mas deixa salvar', async () => {
  await ver('pessoas');
  await pc.fill('#pe_nome', 'Jose Silva');
  await pc.keyboard.press('Tab');
  contem(await dizDoNome(), 'Nome parecido na lista: José, José da Silva');
  await foto(pc, 'equipe-5-nome-parecido');
  contem(await mandar(`${nova} button[type=submit]`), 'Confira se Jose Silva não é a mesma pessoa');
});

await caso('o aviso que aparece no meio do clique não faz perder o clique', async () => {
  await ver('pessoas');
  await pc.fill('#pe_nome', 'Zeca Pagodinho');
  await Promise.all([pc.waitForNavigation(), pc.click(`${nova} button[type=submit]`, { delay: 150 })]);
  contem(await aviso(), '"Zeca Pagodinho" entrou na equipe');
  // Sem poder salvar, o aviso aparece quando o botão é solto.
  await pc.fill('#pe_nome', 'Ivo');
  await pc.click(`${nova} button[type=submit]`, { delay: 150 });
  contem(await dizDoNome(), 'menos de 5 letras');
});

await caso('a diária só aparece para o diarista, e o erro devolve o que foi escrito', async () => {
  await ver('pessoas');
  verdade(!(await pc.isVisible('#pe_diaria')), 'a diária apareceu para o fixo');
  verdade(await pc.isVisible(`${nova} label:has-text("Recebe só CLT")`), 'sumiu o só CLT do fixo');
  await pc.fill('#pe_nome', 'Nair Diarista');
  await pc.selectOption('#pe_vinculo', 'diarista');
  verdade(!(await pc.isVisible(`${nova} label:has-text("Recebe só CLT")`)), 'só CLT para diarista');
  await pc.fill('#pe_diaria', 'cento e vinte');
  await pc.fill('#pe_obs', 'Mora na vila.\nVem a pé.');
  contem(await mandar(`${nova} button[type=submit]`), 'Preço da diária: escreva só o número');
  naoContem(decodeURIComponent(pc.url()), 'cento');
  igual(await pc.inputValue('#pe_diaria'), 'cento e vinte');
  igual(await pc.inputValue('#pe_vinculo'), 'diarista');
  igual(await pc.inputValue('#pe_obs'), 'Mora na vila.\nVem a pé.');

  await pc.fill('#pe_diaria', '12000');
  contem(await mandar(`${nova} button[type=submit]`), 'marque "Conferi"');
  igual(await pc.inputValue('#pe_diaria'), '12000');
  verdade(!(await pc.isChecked(`${nova} input[name=confirmado]`)), 'Conferi já veio marcado');
  await foto(pc, 'equipe-6-conferi-a-diaria');
  await pc.fill('#pe_diaria', 'R$ 120,00');
  contem(await mandar(`${nova} button[type=submit]`), '"Nair Diarista" entrou na equipe');
  await abrirPerfil('Nair Diarista');
  contem(await pc.innerText('#sec-perfil'), 'diária de R$ 120,00');
  contem(await pc.innerText('.cc-perfil__observacao'), 'Vem a pé.');
});

await caso('"Usa o celular" pede o PIN; desmarcar não deixa o PIN atrapalhar', async () => {
  await ver('pessoas');
  await pc.fill('#pe_nome', 'Odair Celular');
  await pc.click(`${nova} label:has-text("Usa o celular")`);
  await pc.click(`${nova} button[type=submit]`);
  await pc.waitForTimeout(150);
  verdade(!pc.url().includes('ok='), 'salvou sem o PIN');
  await pc.fill('#pe_pin', '12');
  await pc.click(`${nova} label:has-text("Usa o celular")`);
  verdade(!(await pc.isVisible('#pe_pin')), 'o PIN ficou na tela');
  contem(await mandar(`${nova} button[type=submit]`), '"Odair Celular" entrou na equipe.');
  naoContem(await linhaDe('Odair Celular').innerText(), 'usa o celular');
});

await caso('clique duplo no botão cadastra uma pessoa só', async () => {
  await ver('pessoas');
  await pc.fill('#pe_nome', 'Paula Duplo');
  await Promise.all([pc.waitForNavigation(), pc.dblclick(`${nova} button[type=submit]`)]);
  await pc.waitForLoadState();
  contem(await aviso(), '"Paula Duplo" entrou na equipe');
  igual(await quantos('Paula Duplo'), 1);
});

await caso('nome com sinais, emoji e muito comprido', async () => {
  const estranho = '<img src=x onerror=alert(1)> "Q" & \'z\' 🌱';
  await ver('pessoas');
  await pc.fill('#pe_nome', estranho);
  await mandar(`${nova} button[type=submit]`);
  igual(await quantos(estranho), 1, 'na lista');
  igual(await pc.locator('#tabela_equipe img').count(), 0, 'virou página');
  await marcar(estranho);
  contem(await pc.innerText('[data-marcados]'), '<img src=x');
  await pc.fill('#pe_nome', 'Nome '.repeat(40));
  verdade((await pc.inputValue('#pe_nome')).length >= 80);
  await pc.fill('#pe_nome', '');
  await pc.click('#pe_nome');
  await pc.keyboard.insertText('Comprido '.repeat(20));
  igual((await pc.inputValue('#pe_nome')).length, 80, 'limite do nome');
});

// ------------------------------------------------------------------- mudar
console.log('\nMUDAR O CADASTRO');
const mudar = '#form-mudar-pessoa';

await caso('quem já estava com nome curto abre avisando, e mostra todas as opções', async () => {
  await abrirCadastro('José');
  contem(await dizDoNome(mudar), '"José" tem menos de 5 letras');
  for (const opcao of ['Sem sobrenome', 'Recebe só CLT', 'Usa o celular', 'Não trabalha no campo']) {
    verdade(await pc.isVisible(`${mudar} label:has-text("${opcao}")`), 'falta ' + opcao);
  }
  verdade(await pc.isVisible('#pe_obs'), 'falta a observação');
  await foto(pc, 'equipe-7-mudar');
  await pc.click(`${mudar} label:has-text("Sem sobrenome")`);
  igual(await mandar(`${mudar} button[type=submit]`), 'Cadastro de José salvo.');
  naoContem(await linhaDe('José').innerText(), 'Falta o sobrenome');
  contem(await linhaDe('José').innerText(), 'Sem sobrenome');
});

await caso('a tela aberta em dois lugares não desfaz o que o outro salvou', async () => {
  const outro = await abrirPainel('Gerente Teste', computador);
  await abrirCadastro('Zeca');
  await abrirCadastro('Zeca', outro);
  await outro.fill('#pe_obs', 'Escrito pelo gerente');
  await mandar(`${mudar} button[type=submit]`, outro);
  await pc.fill('#pe_obs', 'Escrito pela dona');
  contem(await mandar(`${mudar} button[type=submit]`), 'mudou depois que você abriu a tela');
  await abrirCadastro('Zeca');
  igual(await pc.inputValue('#pe_obs'), 'Escrito pelo gerente');
  await outro.context().close();
});

await caso('desmarcar "Usa o celular" tira a pessoa do aparelho', async () => {
  await abrirCadastro('Zeca');
  verdade(await pc.isChecked(`${mudar} input[name=celular]`), 'não veio marcado');
  await pc.click(`${mudar} label:has-text("Usa o celular")`);
  contem(await mandar(`${mudar} button[type=submit]`), 'Não entra mais no celular');
  naoContem(await linhaDe('Zeca').innerText(), 'usa o celular');
});

await caso('"Recebe só CLT" pergunta da colheita que ainda não foi paga', async () => {
  await abrirCadastro('Fulano de Tal');
  const pergunta = pc.locator(`${mudar} fieldset`, { hasText: 'Já colheu' });
  verdade(!(await pergunta.isVisible()), 'perguntou antes da hora');
  await pc.click(`${mudar} label:has-text("Recebe só CLT")`);
  contem(limpo(await pergunta.innerText()), 'Já colheu 1 dia (3,5 alqueires) e ainda não recebeu');
  await foto(pc, 'equipe-8-so-clt');
  await pc.click(`${mudar} label:has-text("Também ficam só no salário")`);
  await mandar(`${mudar} button[type=submit]`);
  contem(await linhaDe('Fulano de Tal').innerText(), 'Fixo, só CLT');
  await pc.goto(BASE + '/?aba=colheita&ver=acerto');
  naoContem(await pc.innerText('main'), 'Fulano de Tal');
  // E volta atrás.
  await abrirCadastro('Fulano de Tal');
  await pc.click(`${mudar} label:has-text("Recebe só CLT")`);
  await pc.click(`${mudar} label:has-text("Passam a ser pagos por alqueire")`);
  await mandar(`${mudar} button[type=submit]`);
  await pc.goto(BASE + '/?aba=colheita&ver=acerto');
  contem(await pc.innerText('main'), 'Fulano de Tal');
});

await caso('trocar o vínculo mostra só o que vale para ele', async () => {
  await abrirCadastro('Odair Celular');
  for (const [vinculo, mostra] of [
    ['temporario', '#pe_chegou'],
    ['diarista', '#pe_diaria'],
    ['fixo', `${mudar} input[name=so_clt]`],
    ['empreita', null],
  ]) {
    await pc.selectOption('#pe_vinculo', vinculo);
    for (const campo of ['#pe_chegou', '#pe_diaria', `${mudar} label:has-text("Recebe só CLT")`]) {
      const deve = mostra !== null && (campo === mostra || (mostra.includes('so_clt') && campo.includes('CLT')));
      igual(await pc.isVisible(campo), deve, `${vinculo}: ${campo}`);
    }
  }
});

await caso('cancelar volta para a lista sem salvar', async () => {
  await pc.fill('#pe_nome', 'Não era para salvar');
  await pc.click(`${mudar} >> text=Cancelar`);
  await pc.waitForSelector(nova);
  igual(await quantos('Não era para salvar'), 0);
});

// ------------------------------------------------------------------ perfil
console.log('\nPERFIL');
const casa = (iso) => pc.locator(`.cc-dia:has(input[value="${iso}"])`);

await caso('os dias, as faltas e o atestado aparecem somados', async () => {
  await abrirPerfil('Fulano de Tal', mesDe(ha(1)));
  verdade(await pc.isVisible('text=Dirige o trator.'), 'sem a observação');
  contem(await casa(ha(1)).innerText(), 'F');
  contem(await pc.innerText('#sec-atestados'), 'Entregou o papel');
  await foto(pc, 'equipe-9-perfil');
});

await caso('marcar no calendário: foi, faltou e tirar a marca', async () => {
  await abrirPerfil('Beltrana Souza', mesDe(ha(6)));
  const antes = parseInt(await resumo('Foi'), 10);
  await casa(ha(6)).click();
  contem(await mandar('#form-calendario button[value=foi]'), '1 dia salvo');
  igual(parseInt(await resumo('Foi'), 10), antes + 1);
  await casa(ha(6)).click();
  await mandar('#form-calendario button[value=faltou]');
  igual(parseInt(await resumo('Foi'), 10), antes);
  contem(await casa(ha(6)).innerText(), 'F');
  await casa(ha(6)).click();
  await mandar('#form-calendario button[value=tirar]');
  igual(limpo(await casa(ha(6)).innerText()), String(Number(ha(6).slice(8))));
});

await caso('Enter num dia do calendário não escolhe por ninguém', async () => {
  const caixa = casa(ha(6)).locator('input');
  await caixa.focus();
  await pc.keyboard.press('Space');
  await pc.keyboard.press('Enter');
  await pc.waitForTimeout(200);
  verdade(await caixa.isChecked(), 'saiu da tela');
  await pc.keyboard.press('Space');
});

await caso('sem escolher dia, avisa', async () => {
  contem(await mandar('#form-calendario button[value=foi]'), 'Toque nos dias do calendário primeiro');
});

await caso('dia de serviço e dia que não chegou não se marcam', async () => {
  igual(await casa(ha(2)).count(), 0, 'dia de serviço');
  await abrirPerfil('Beltrana Souza');
  igual(await casa(ha(-1)).count(), 0, 'amanhã');
});

await caso('o mês anterior e o seguinte, sem passar de hoje', async () => {
  await abrirPerfil('Zeca');
  igual(await pc.locator('text=Mês seguinte').count(), 0);
  const titulo = await pc.innerText('#sec-dias-da-pessoa h2');
  await pc.click('text=Mês anterior');
  verdade((await pc.innerText('#sec-dias-da-pessoa h2')) !== titulo, 'não mudou o mês');
  await pc.click('text=Mês seguinte');
  igual(await pc.innerText('#sec-dias-da-pessoa h2'), titulo);
});

const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64');

await caso('atestado com foto: guarda, conta os dias e abre o papel', async () => {
  await abrirPerfil('Zeca', mesDe(ha(3)));
  await pc.fill('#at_de', ha(3));
  await pc.fill('#at_ate', ha(3));
  await pc.setInputFiles('#at_papel', { name: 'atestado do Zeca.png', mimeType: 'image/png', buffer: png });
  await pc.fill('#at_obs', 'Trouxe na segunda');
  igual(await mandar('#form-atestado button[type=submit]'), 'Atestado guardado.');
  naoContem(decodeURIComponent(pc.url()), 'Zeca');
  igual(await resumo('Com atestado'), '1 dia');
  contem(await pc.innerText('#sec-atestados'), 'Trouxe na segunda');
  const [papel] = await Promise.all([pc.waitForEvent('popup'), pc.click('text=Ver o papel')]);
  await papel.waitForLoadState();
  verdade(await papel.locator('img').count() === 1, 'a foto não abriu');
  await papel.close();
});

await caso('atestado com o fim antes do começo volta com o que foi escrito', async () => {
  await pc.fill('#at_de', ha(1));
  await pc.fill('#at_ate', ha(2));
  await pc.fill('#at_obs', 'Datas trocadas');
  await pc.setInputFiles('#at_papel', { name: 'papel.png', mimeType: 'image/png', buffer: png });
  // O navegador não devolve a foto: sem o recado, ela ficaria de fora.
  contem(await mandar('#form-atestado button[type=submit]'), 'o último dia não pode ser antes do primeiro. Escolha a foto de novo.');
  igual(await pc.inputValue('#at_de'), ha(1));
  igual(await pc.inputValue('#at_ate'), ha(2));
  igual(await pc.inputValue('#at_obs'), 'Datas trocadas');
});

await caso('arquivo que não é foto nem PDF é recusado', async () => {
  await pc.fill('#at_ate', '');
  await pc.setInputFiles('#at_papel', { name: 'lista.txt', mimeType: 'text/plain', buffer: Buffer.from('oi') });
  contem(await mandar('#form-atestado button[type=submit]'), 'Papel do atestado:');
  igual(await pc.locator('#sec-atestados li').count(), 1);
});

await caso('tirar o atestado pede para confirmar', async () => {
  await pc.click('#sec-atestados summary');
  igual(await mandar('text=Tirar este atestado'), 'Atestado tirado.');
  contem(await pc.innerText('#sec-atestados'), 'Nenhum atestado guardado');
});

// ---------------------------------------------------------- dias e faltas
console.log('\nDIAS E FALTAS');
const doDia = (nome) => pc.locator('#tabela_dias tbody tr', { has: pc.getByRole('link', { name: nome, exact: true }) });

await caso('marcar quem faltou e dizer que o resto foi', async () => {
  await ver('dias', `&dia=${ha(9)}`);
  await doDia('Zeca').locator('label:has-text("Faltou")').click();
  await pc.click('text=Marcar que o resto foi');
  verdade(await pc.isDisabled('text=Marcar que o resto foi'), 'o botão ficou ligado');
  verdade(await doDia('Zeca').locator('input[value=faltou]').isChecked(), 'mudou quem faltou');
  verdade(await doDia('José').locator('input[value=foi]').isChecked(), 'não marcou o resto');
  await foto(pc, 'equipe-10-dias-e-faltas');
  contem(await mandar('#form-dias button.cc-btn--principal'), `Dia ${br(ha(9))} salvo`);
  contem(await pc.innerText('#sec-dias'), '1 faltou');
  verdade(await doDia('Zeca').locator('input[value=faltou]').isChecked(), 'não guardou');
});

await caso('quem tem atestado ou está num serviço fica como está', async () => {
  await ver('dias', `&dia=${ha(8)}`);
  await pc.click('text=Marcar que o resto foi');
  verdade(await doDia('Fulano de Tal').locator('input[value=""]').isChecked(), 'marcou quem tem atestado');
  await mandar('#form-dias button.cc-btn--principal');
  contem(await pc.innerText('#sec-dias'), '1 com atestado');
  await ver('dias', `&dia=${ha(2)}`);
  contem(await doDia('Beltrana Souza').innerText(), 'Está num serviço deste dia');
  igual(await doDia('Beltrana Souza').locator('input').count(), 0);
});

await caso('sair com a chamada pela metade pergunta antes', async () => {
  let perguntou = 0;
  const responder = (d) => { perguntou++; d.dismiss().catch(() => {}); };
  await doDia('Zeca').locator('label:has-text("Faltou")').click();
  pc.on('dialog', responder);
  await pc.click('text=Dia anterior').catch(() => {});
  await pc.waitForTimeout(200);
  igual(perguntou, 1, 'vezes que perguntou');
  contem(pc.url(), `dia=${ha(2)}`);
  pc.off('dialog', responder);
  await doDia('Zeca').locator('label:has-text("Sem marca")').click();
  await pc.click('text=Dia anterior');
  await pc.waitForURL(`**dia=${ha(3)}*`);
});

await caso('escolher outro dia, e o de amanhã cai em hoje', async () => {
  await pc.fill('#di_dia', ha(12));
  await pc.click('text=Ver o dia');
  await pc.waitForURL(`**dia=${ha(12)}*`);
  await ver('dias', `&dia=${ha(-3)}`);
  igual(await pc.inputValue('#di_dia'), ha(0));
  igual(await pc.locator('text=Dia seguinte').count(), 0);
});

await caso('duas telas no mesmo dia: cada uma só muda o que mexeu', async () => {
  const outro = await abrirPainel('Gerente Teste', computador);
  await ver('dias', `&dia=${ha(11)}`);
  await ver('dias', `&dia=${ha(11)}`, outro);
  await outro.locator('#tabela_dias tr', { has: outro.getByRole('link', { name: 'Zeca', exact: true }) }).locator('label:has-text("Faltou")').click();
  await mandar('#form-dias button.cc-btn--principal', outro);
  await doDia('José').locator('label:has-text("Foi")').click();
  await mandar('#form-dias button.cc-btn--principal');
  verdade(await doDia('Zeca').locator('input[value=faltou]').isChecked(), 'desfez a marca do outro');
  verdade(await doDia('José').locator('input[value=foi]').isChecked(), 'perdeu a marca');
  await outro.context().close();
});

// ----------------------------------------------------------------- salário
console.log('\nSALÁRIO');

await caso('só abre com a senha de novo', async () => {
  await abrirPerfil('Fulano de Tal');
  naoContem(await pc.innerText('main'), '2.000');
  await pc.click('text=Salário bruto e líquido');
  await pc.fill('#folha_senha', 'errada-123');
  contem(await mandar('text=Abrir o salário'), 'Senha errada');
  naoContem(await pc.innerText('main'), '2.000');
  await pc.fill('#folha_senha', 'senha-forte-1');
  await Promise.all([pc.waitForNavigation(), pc.click('text=Abrir o salário')]);
  contem(await resumo('Salário bruto'), 'R$ 2.');
  await foto(pc, 'equipe-11-salario');
});

await caso('anotar o de quem não tinha, só com o que sabe', async () => {
  await abrirPerfil('José da Silva');
  await pc.click('text=Salário bruto e líquido');
  await pc.fill('#sl_liquido', '1.731,40');
  igual(await mandar('#form-salario button[type=submit]'), 'Salário salvo.');
  naoContem(pc.url(), '731');
  contem(await resumo('Salário líquido'), 'R$ 1.731,40');
  contem(await resumo('Salário bruto'), 'Falta');
});

await caso('valor errado avisa sem pôr o número no endereço', async () => {
  await pc.fill('#sl_bruto', '1700');
  contem(await mandar('#form-salario button[type=submit]'), 'não pode ser maior que o bruto');
  naoContem(pc.url(), '1700');
  naoContem(pc.url(), '1731');
  await pc.fill('#sl_bruto', 'uns 2 mil');
  contem(await mandar('#form-salario button[type=submit]'), 'Salário bruto: escreva só o número');
  contem(await resumo('Salário líquido'), 'R$ 1.731,40');
});

await caso('fechar e voltar no navegador não mostra o salário', async () => {
  await Promise.all([pc.waitForNavigation(), pc.click('text=Fechar o salário')]);
  await pc.goBack();
  await pc.waitForLoadState();
  await pc.waitForTimeout(200);
  naoContem(await pc.innerText('main'), '1.731');
});

await caso('outro administrador não vê o salário', async () => {
  const outro = await abrirPainel('Gerente Teste', computador);
  await abrirPerfil('Fulano de Tal', null, outro);
  naoContem(await outro.innerText('main'), 'Salário');
  await outro.goto(outro.url() + '&parte=salario');
  naoContem(await outro.innerText('main'), 'Salário');
  await outro.context().close();
});

// ------------------------------------------------- Usam o celular, Temporários
console.log('\nUSAM O CELULAR E TEMPORÁRIOS');

await caso('novo trabalhador: nome curto, igual e certo', async () => {
  await ver('celular');
  const form = '#form-novo-trabalhador';
  await pc.fill('#c_trab_nome', 'Bia');
  await pc.fill('#c_trab_pin', '555666');
  await pc.click(`${form} button[type=submit]`);
  await pc.waitForTimeout(150);
  verdade(!pc.url().includes('ok='), 'salvou o nome curto');
  contem(await dizDoNome(form), 'menos de 5 letras');
  await pc.fill('#c_trab_nome', 'fulano de tal');
  await pc.keyboard.press('Tab');
  contem(await dizDoNome(form), 'Já existe "Fulano de Tal"');
  await pc.fill('#c_trab_nome', 'Bia');
  await pc.click(`${form} label:has-text("Sem sobrenome")`);
  contem(await mandar(`${form} button[type=submit]`), '"Bia" já pode entrar no celular');
  await ver('pessoas');
  contem(await linhaDe('Bia').innerText(), 'Sem sobrenome');
});

await caso('a turma chega e sai, com a busca escondendo parte dela', async () => {
  await ver('temporarios');
  const turma = Array.from({ length: 14 }, (_, i) => `Turmeiro ${String.fromCharCode(65 + i)} Teste`);
  await pc.fill('#ch_nomes', turma.join('\n'));
  contem(await mandar('text=Cadastrar todos'), '14 pessoas cadastradas');
  await ver('temporarios');
  await pc.fill('#busca_tabela_temporarios', 'turmeiro b');
  await pc.click('text=Marcar todos');
  igual(limpo(await pc.innerText('[data-marcados]')), 'Vai dar a saída de Turmeiro B Teste.');
  // Enter na busca não dá a saída.
  await pc.focus('#busca_tabela_temporarios');
  await pc.keyboard.press('Enter');
  await pc.waitForTimeout(150);
  verdade(!pc.url().includes('ok='), 'Enter na busca deu a saída');
  contem(await mandar('#form-saida button[type=submit]'), 'Turmeiro B Teste saiu da equipe');
});

await caso('com muita gente, a busca de Equipe toda e da chamada', async () => {
  await ver('pessoas');
  await pc.fill('#busca_tabela_equipe', 'jose');
  igual(await pc.locator('#tabela_equipe tbody tr:visible').count(), 3);
  await pc.click('text=Marcar todos');
  igual(await pc.locator('#tabela_equipe input:checked').count(), 3, 'marcou quem a busca escondeu');
  await pc.fill('#busca_tabela_equipe', 'ninguém assim');
  verdade(await pc.isVisible('[data-sem-resultado="tabela_equipe"]'), 'sem o aviso de lista vazia');
  await ver('dias', `&dia=${ha(0)}`);
  await pc.fill('#busca_tabela_dias', 'turmeiro');
  await pc.click('text=Marcar que o resto foi');
  // Quem saiu hoje ainda estava na equipe hoje.
  igual(await pc.locator('#tabela_dias input[value=foi]:checked').count(), 14);
  await pc.focus('#busca_tabela_dias');
  await pc.keyboard.press('Enter');
  await pc.waitForTimeout(150);
  verdade(!pc.url().includes('ok='), 'Enter na busca salvou a chamada');
  contem(await mandar('#form-dias button.cc-btn--principal'), 'salvo');
});

// --------------------------------------------- colheita de quem recebe só CLT
console.log('\nCOLHEITA DE QUEM RECEBE SÓ CLT');

await caso('o trabalhador anota todos, sem ver quem recebe só CLT', async () => {
  await cel.goto(BASE + '/campo/');
  await cel.waitForSelector('#tela-nova:not([hidden])');
  if (await cel.isVisible('#trocar-servico')) await cel.click('#trocar-servico');
  await cel.click('.servico-cartao:has-text("Colheita")');
  await cel.selectOption('#area', { index: 1 });
  await cel.locator('#lista-talhoes .marcar', { hasText: 'Baixada' }).tap();
  await cel.tap('#medida-alqueires');
  for (const [nome, quanto] of [['Beltrana Souza', '2'], ['Sicrano Pereira', '3']]) {
    await cel.locator('#lista-pessoas-aplicaram .marcar', { hasText: nome }).tap();
    await cel.keyboard.type(quanto);
  }
  naoContem(await cel.innerText('#tela-nova'), 'CLT');
  await cel.click('text=Conferir antes de enviar');
  await cel.waitForSelector('#tela-conferir:not([hidden])');
  await cel.click('#confirmar-envio');
  await cel.waitForSelector('#pos-envio:not([hidden])');
});

await caso('ao aprovar, os alqueires contam e o dinheiro não', async () => {
  const adm = await abrirAba(celular);
  await adm.goto(BASE + '/campo/aprovacoes');
  await adm.waitForSelector('#admin option', { state: 'attached' });
  await adm.selectOption('#admin', { label: 'Dona Teste' });
  await adm.fill('#senha', 'senha-forte-1');
  await adm.click('#tela-entrar button[type=submit]');
  const cartao = adm.locator('.cartao', { hasText: 'Baixada' }).first();
  await cartao.waitFor();
  // 2 alqueires a R$ 30; os 3 do Sicrano ficam no salário dele.
  igual(limpo(await cartao.locator('.cartao__pessoas-rodape').innerText()), 'Total da turma 5 alqueires R$ 60,00');
  await foto(adm, 'equipe-12-celular-aprovar');
  await cartao.locator('.cartao__aprovar').click();
  await adm.waitForSelector('text=já está na Colheita');
  await adm.context().close();
  await pc.goto(BASE + '/?aba=colheita&ver=acerto');
  const acerto = await pc.innerText('main');
  contem(acerto, 'Beltrana Souza');
  naoContem(acerto, 'Sicrano Pereira');
});

// --------------------------------------------------------- telas pequenas
console.log('\nPAINEL NO CELULAR (360 px)');
// Uma tecla presa no nome e na observação: a tela não pode ficar mais larga.
await ver('pessoas');
await pc.fill('#pe_nome', 'W'.repeat(80));
await pc.fill('#pe_obs', 'M'.repeat(300));
await mandar(`${nova} button[type=submit]`);
const mini = await abrirPainel('Dona Teste', celular);
await mini.goto(BASE + '/?aba=equipe&ver=pessoas');
const idDe = async (nome) => new URL(await linhaDe(nome, mini).getByRole('link', { name: nome, exact: true }).getAttribute('href'), BASE).searchParams.get('pessoa_id');
const [fulano, zeca, bia, teclaPresa] = [await idDe('Fulano de Tal'), await idDe('Zeca'), await idDe('Bia'), await idDe('W'.repeat(80))];
for (const [nome, caminho] of [
  ['Usam o celular', '&ver=celular'],
  ['Equipe toda', '&ver=pessoas'],
  ['Mudar o cadastro', `&ver=pessoas&pessoa_id=${fulano}`],
  ['Dar PIN', `&ver=pessoas&dar=${zeca},${bia}`],
  ['Dias e faltas', '&ver=dias'],
  ['Temporários', '&ver=temporarios'],
  ['Perfil', `&ver=perfil&pessoa_id=${fulano}`],
  ['Salário', `&ver=perfil&pessoa_id=${fulano}&parte=salario`],
  ['Perfil de nome sem fim', `&ver=perfil&pessoa_id=${teclaPresa}`],
  ['PIN de nome sem fim', `&ver=pessoas&dar=${teclaPresa}`],
  ['Recado sem fim', `&ver=pessoas&erro=${'J'.repeat(200)}`],
]) {
  await caso(`${nome}: cabe na tela e dá para tocar com o dedo`, async () => {
    await mini.goto(BASE + '/?aba=equipe' + caminho);
    igual(await sobraDeLado(mini), 0, 'pixels a mais');
    const pequenos = await mini.evaluate(() => [...document.querySelectorAll('main button, main .cc-btn, main .cc-check-card, main input:not([type=hidden]):not([type=checkbox]):not([type=radio]), main select, main .cc-dia label')]
      .filter((e) => e.checkVisibility() && e.getBoundingClientRect().height < 40)
      .map((e) => `${e.tagName} ${e.textContent.trim().slice(0, 20) || e.id} ${Math.round(e.getBoundingClientRect().height)}px`));
    igual(pequenos.join(', '), '', 'pequeno para o dedo');
    await foto(mini, 'equipe-mini-' + nome.toLowerCase().normalize('NFD').replace(/[^a-z]/g, ''));
  });
}

await caso('no celular: tocar nos nomes, dar falta e ver a barra sempre à vista', async () => {
  await mini.goto(BASE + '/?aba=equipe&ver=pessoas');
  await linhaDe('Zeca', mini).locator('label.cc-check-card').tap();
  const barra = await mini.locator('#form-marcadas').boundingBox();
  verdade(barra && barra.y + barra.height <= 741 && barra.y >= 0, 'a barra ficou fora da tela: ' + JSON.stringify(barra));
  await mini.goto(`${BASE}/?aba=equipe&ver=dias&dia=${ha(13)}`);
  await mini.locator('#tabela_dias tr', { has: mini.getByRole('link', { name: 'Zeca', exact: true }) }).locator('label:has-text("Faltou")').tap();
  const salvar = await mini.locator('#form-dias .cc-barra').boundingBox();
  verdade(salvar && salvar.y + salvar.height <= 741, 'Salvar o dia fora da tela');
  contem(await mandar('#form-dias button.cc-btn--principal', mini), 'salvo');
});

console.log('');
await caso('nenhum erro de JavaScript nem do servidor', async () => {
  igual(erros.length, 0, erros.join(' | '));
});

await navegador.close();
console.log(`\n${passou} passaram, ${falhas.length} falharam`);
if (falhas.length) process.exit(1);
