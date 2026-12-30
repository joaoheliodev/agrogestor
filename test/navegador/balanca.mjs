// Bateria da balança da colheita num navegador de verdade: a secretária traz o
// arquivo, diz quem é cada um, guarda, corrige, paga e desfaz.
//
// Como rodar (precisa de Node 18+ e Playwright):
//   1. num terminal:  dart run test/navegador/balanca_servidor.dart
//   2. noutro:        node test/navegador/balanca.mjs
// Servidor recém-aberto a cada rodada: a bateria grava nele.
// Opcional: BALANCA=http://127.0.0.1:8091  TELAS=pasta/para/capturas
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync } from 'node:fs';

const { chromium } = createRequire(import.meta.url)('playwright');

const BASE = process.env.BALANCA || 'http://127.0.0.1:8091';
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

/** O dia de [atras] dias atrás na fazenda, como a balança escreve: 10/08/2026. */
const dia = (atras) => new Date(Date.now() - atras * 864e5 - 3 * 36e5).toISOString().slice(0, 10).split('-').reverse().join('/');
const pasta = new URL('../balanca/', import.meta.url);
/** Os dias do exemplo já passaram ou ainda não chegaram: aqui são os últimos. */
const exemplo = (nome) => readFileSync(new URL(nome, pasta)).toString('latin1')
  .replaceAll('10/08/2026', dia(3)).replaceAll('11/08/2026', dia(2)).replaceAll('12/08/2026', dia(1));
const PRIMEIRO = exemplo('exemplo_balanca.csv');
const SEGUNDO = exemplo('exemplo_balanca_2.csv');
const doBalanca = (texto, nome = 'balanca.csv') => ({ name: nome, mimeType: 'text/csv', buffer: Buffer.from(texto, 'latin1') });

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
/** O quanto a página passa da largura da tela. */
const sobraDeLado = (p) => p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);

/** A tela Colheita em uma aba do navegador, do jeito que a secretária usa. */
class Tela {
  constructor(p) { this.p = p; }
  abrir(mais = 'ver=balanca') { return this.p.goto(`${BASE}/?aba=colheita&${mais}`); }
  /** O recado do alto da página. */
  async aviso() { return limpo(await this.p.locator('.cc-avisos').innerText()); }
  /** Clica e espera a página que vem. */
  async mandar(botao) {
    await Promise.all([this.p.waitForNavigation(), this.p.click(`button:has-text("${botao}")`)]);
  }
  async trazer(arquivo) {
    await this.abrir();
    await this.p.setInputFiles('#bal_arquivo', arquivo);
    await this.mandar('Conferir o arquivo');
  }
  linha(nome) { return this.p.locator('.cc-tabela--escolha tr', { has: this.p.locator('strong', { hasText: nome }) }); }
  /** Escolhe na linha de [nome], uma pessoa ou um talhão da balança. */
  dizer(nome, quem, qual = 0) { return this.linha(nome).nth(qual).locator('select').selectOption(quem); }
  async total() { return limpo(await this.p.innerText('.cc-aplicar__conta .cc-conta')); }
  pesagens() { return this.p.locator('#sec-pesagens tbody tr'); }
  async colhido() {
    await this.abrir('ver=colhido');
    return limpo(await this.p.innerText('main'));
  }
}

const pc = await abrirAba({ viewport: { width: 1366, height: 768 } });
const tela = new Tela(pc);

// --------------------------------------------------- o que não é da balança
console.log('\nO ARQUIVO');
await caso('a primeira vez explica o que fazer', async () => {
  await tela.abrir('');
  await pc.click('main nav a:has-text("Balança")');
  contem(await pc.innerText('main'), 'Trazer o arquivo da balança');
  igual(await pc.locator('text=Arquivos guardados').count(), 0, 'lista vazia na tela');
  await foto(pc, 'balanca-1-primeira-vez');
});

await caso('sem escolher o arquivo, não sai do lugar', async () => {
  await pc.click('text=Conferir o arquivo');
  verdade(!pc.url().includes('previa'), 'mandou sem arquivo');
  verdade(await pc.locator('#bal_arquivo').evaluate((e) => !e.validity.valid), 'não pediu o arquivo');
});

await caso('arquivo que não é da balança: diz o que é e não abre a conferência', async () => {
  for (const arquivo of [
    doBalanca('Nome;Valor\r\nFulano;10\r\n', 'gastos.csv'),
    { name: 'balanca.csv', mimeType: 'text/csv', buffer: Buffer.from([0x50, 0x4b, 3, 4, 0, 0, 0, 0, 1, 2, 3]) },
    { name: 'vazio.csv', mimeType: 'text/csv', buffer: Buffer.alloc(0) },
  ]) {
    await tela.trazer(arquivo);
    igual(await pc.locator('#titulo-previa-balanca').count(), 0, `abriu ${arquivo.name}`);
    verdade((await tela.aviso()).length > 20, 'não disse o motivo');
    contem(await pc.innerText('main'), 'Trazer o arquivo da balança');
  }
});

// ------------------------------------------------------------- a conferência
console.log('\nCONFERIR E GUARDAR');
await caso('mostra o que tem no arquivo, e ainda não guarda nada', async () => {
  // Uma linha com a hora errada, para ver o que a tela faz com ela.
  await tela.trazer(doBalanca(PRIMEIRO + `${dia(2)};25:31:59;2;Beltrano;613;610,5;2.5;kg;130;Usuario 20;SEDE LARANJEIRA;33\r\n`));
  contem(await pc.innerText('main'), `Balança de ${dia(3)} a ${dia(2)}`);
  contem(await tela.total(), 'Pesagens 16 Pessoas 7 Quilos 3.968 Alqueires 131,7');
  contem(await pc.innerText('main'), 'Linha 17. Hora: essa hora não existe.');
  await foto(pc, 'balanca-2-conferir');
  const conferindo = pc.url();
  const colhido = await tela.colhido();
  verdade(!colhido.includes('Da balança'), 'já entrou na colheita');
  await pc.goto(conferindo);
});

await caso('talhões que a balança corta igual: a tela avisa', async () => {
  contem(limpo(await pc.innerText('main')), '7 (sete) Cima e 7 (sete) Baixo ficam com o mesmo nome na balança');
});

await caso('guardar sem responder: diz o que falta, sem guardar', async () => {
  await pc.selectOption('#bal_servico', { label: 'Colheita manual' });
  await tela.mandar('Guardar na colheita');
  const aviso = await tela.aviso();
  contem(aviso, 'dizer quem são 7 pessoas');
  contem(aviso, 'dizer quais são 5 talhões');
  contem(aviso, 'sem as linhas que não deram para ler');
  verdade(!(await pc.innerText('main')).includes('Ver todos os arquivos'), 'guardou');
});

await caso('o nome da pessoa nova só aparece para quem é nova', async () => {
  const nome = tela.linha('Ciclana').locator('input[type=text]');
  verdade(!(await nome.isVisible()), 'pediu o nome antes da hora');
  await tela.dizer('Ciclana', 'nova');
  verdade(await nome.isVisible(), 'não pediu o nome');
  igual(await nome.inputValue(), 'Ciclana', 'o nome que veio da balança');
  await tela.dizer('Ciclana', 'fora');
  verdade(!(await nome.isVisible()), 'o nome ficou na tela');
  await tela.dizer('Ciclana', 'nova');
  // Um nome que a equipe já tem: a tela não deixa cadastrar duas vezes.
  await nome.fill('fulano da silva');
});

await caso('o nome parecido vem primeiro na lista', async () => {
  const grupo = tela.linha('Fulano').locator('optgroup').first();
  igual(await grupo.getAttribute('label'), 'Nome parecido');
  igual(limpo(await grupo.innerText()), 'Fulano da Silva');
});

await caso('o que foi respondido fica, e a tela diz só o que falta', async () => {
  await tela.dizer('Fulano', { label: 'Fulano da Silva' });
  await tela.dizer('Beltrano', { label: 'Beltrano Souza' });
  await tela.dizer('José Teste', { label: 'José Teste Filho' });
  await tela.dizer('Maria Exemplo', { label: 'Maria Exemplo' });
  await tela.dizer('Sicrano', { label: 'Sicrano Antunes' });
  await pc.check('text=Quem eu não responder é pessoa nova');
  await tela.dizer('BOA VISTA JABUT', { label: 'Jabuticaba (Boa Vista)' });
  await tela.dizer('MORRO 12', { label: 'Morro 12 (Sede)' });
  await tela.dizer('SEDE LARANJEIRA', { label: 'Laranjeira (Sede)' });
  await tela.dizer('BOA VISTA 7 (SE', { label: '7 (sete) Cima (Boa Vista)' }, 0);
  await tela.dizer('BOA VISTA 7 (SE', { label: '7 (sete) Baixo (Boa Vista)' }, 1);
  await pc.check('text=Guardar sem essa linha');
  await tela.mandar('Guardar na colheita');

  const aviso = await tela.aviso();
  contem(aviso, 'dizer quem é 1 pessoa');
  contem(aviso, 'responder sobre 2 colheitas que já estavam anotadas');
  verdade(!aviso.includes('talhões'), 'pediu de novo o que já foi dito: ' + aviso);
  igual(await tela.linha('Fulano').locator('select option:checked').innerText(), 'Fulano da Silva', 'a resposta');
  contem(await tela.linha('Ciclana').innerText(), 'Já tem alguém com esse nome na equipe');
  verdade(!decodeURIComponent(pc.url()).toLowerCase().includes('fulano'), 'o nome foi para o endereço da página');
  await foto(pc, 'balanca-3-falta-pouco');
});

await caso('quem já tinha colheita anotada: a tela mostra as duas', async () => {
  const parte = pc.locator('section', { has: pc.locator('#titulo-ja-anotada') });
  await parte.locator('summary').click();
  const lista = limpo(await parte.locator('ul').innerText());
  contem(lista, 'Maria Exemplo, Morro 12');
  contem(lista, 'Anotado: 9,5 alqueires. Na balança: 9,53 alqueires.');
  contem(lista, 'Fulano da Silva, Morro 12');
});

await caso('guarda, e quem já estava anotado não soma duas vezes', async () => {
  await tela.linha('Ciclana').locator('input[type=text]').fill('Ciclana Nova');
  await pc.check('text=São as mesmas, não somar');
  await tela.mandar('Guardar na colheita');
  const aviso = await tela.aviso();
  contem(aviso, `Balança de ${dia(3)} a ${dia(2)} guardada: 14 pesagens, 3.358 kg, 110,67 alqueires.`);
  contem(aviso, '2 pessoas entraram na equipe.');
  contem(aviso, '2 pesagens não somaram');
  igual(await tela.pesagens().count(), 16, 'pesagens na tela');
  igual(await tela.pesagens().filter({ hasText: 'Fora da colheita' }).count(), 2, 'fora da colheita');
  await foto(pc, 'balanca-4-guardado');
});

await caso('voltar no navegador e guardar outra vez não faz em dobro', async () => {
  await pc.goBack();
  await pc.waitForLoadState();
  if (await pc.locator('button:has-text("Guardar na colheita")').count()) {
    await tela.mandar('Guardar na colheita');
  }
  contem(await pc.innerText('main'), 'Escolha o arquivo de novo');
  igual(await pc.locator('#sec-arquivos tbody tr').count(), 1, 'arquivos guardados');
});

await caso('o mesmo arquivo de novo: nada de novo', async () => {
  await tela.trazer(doBalanca(PRIMEIRO));
  contem(await pc.innerText('main'), 'Nada de novo neste arquivo');
  igual(await pc.locator('text=Guardar na colheita').count(), 0, 'botão de guardar');
});

await caso('arquivo que repete dias: entra só o que falta, e ninguém é perguntado de novo', async () => {
  await tela.trazer(doBalanca(SEGUNDO));
  const main = limpo(await pc.innerText('main'));
  contem(main, 'Outras 4 pesagens do arquivo já estavam guardadas e não entram de novo.');
  contem(await tela.total(), 'Pesagens 4');
  igual(await pc.locator('#titulo-quem-e, #titulo-qual-talhao').count(), 0, 'perguntas repetidas');
  contem(main, '4 pessoas que o sistema já conhece');
  await foto(pc, 'balanca-5-segundo-arquivo');
});

await caso('a colheita que já estava anotada: cada uma pode ter a sua resposta', async () => {
  // O Fulano passou de novo na balança à tarde: essa é outra. A da Maria, não.
  const parte = pc.locator('section', { has: pc.locator('#titulo-ja-anotada') });
  await parte.locator('summary').click();
  const da = (nome) => parte.locator('li', { hasText: nome });
  await da('Fulano da Silva').locator('text=É outra, somar').click();
  await da('Maria Exemplo').locator('text=É a mesma, não somar').click();
  await tela.mandar('Guardar na colheita');
  contem(await tela.aviso(), 'guardada: 3 pesagens');
  contem(await tela.aviso(), '1 pesagem não somou');
});

// --------------------------------------------------- a colheita e o que falta
console.log('\nDEPOIS DE GUARDAR');
await caso('Colhido mostra o que veio da balança e leva para o arquivo', async () => {
  contem(await tela.colhido(), 'Da balança');
  const linha = pc.locator('tr', { hasText: 'Jabuticaba' }).filter({ hasText: 'Da balança' }).first();
  contem(limpo(await linha.innerText()), '46,82');
  await linha.locator('a:has-text("Corrigir")').click();
  await pc.waitForSelector('#sec-pesagens');
  igual(await tela.pesagens().count(), 8, 'pesagens de Jabuticaba');
});

/** Abre um arquivo da lista. O primeiro é o último que foi guardado. */
async function abrirArquivo(qual) {
  await tela.abrir();
  await pc.locator('#sec-arquivos tbody tr').nth(qual).locator('a').click();
  await pc.waitForSelector('#titulo-arquivo-balanca');
}

await caso('talhão sem valor: o aviso leva para o dia certo, e some depois de preencher', async () => {
  await abrirArquivo(1);
  contem(limpo(await pc.innerText('main')), 'Falta o valor do alqueire Em Laranjeira.');
  await pc.locator('main a', { hasText: 'Peso e valor' }).last().click();
  igual((await pc.inputValue('#md_desde')).split('-').reverse().join('/'), dia(3), 'o dia do arquivo');
  await pc.getByLabel('Valor de 1 alqueire do talhão Laranjeira, em reais').fill('30');
  await foto(pc, 'balanca-6-peso-e-valor');
  await tela.mandar('Salvar');
  contem(await tela.aviso(), 'Peso e valor salvos em 1 talhão');
  await abrirArquivo(1);
  igual(await pc.locator('text=Falta o valor do alqueire').count(), 0, 'o aviso');
});

// ------------------------------------------------------- corrigir e desfazer
console.log('\nCORRIGIR, PAGAR E DESFAZER');
const filtrar = async (campo, qual) => {
  await pc.selectOption(`#bal_${campo}`, { label: qual });
  await tela.mandar('Mostrar');
};

await caso('achar as pesagens de uma pessoa e passar para quem é', async () => {
  await abrirArquivo(1);
  await filtrar('pessoa_id', 'Sicrano Antunes');
  igual(await tela.pesagens().count(), 1, 'pesagens do Sicrano');
  await filtrar('pessoa_id', 'Fulano da Silva');
  igual(await tela.pesagens().count(), 4, 'pesagens do Fulano');
  await filtrar('talhao_id', 'Jabuticaba');
  igual(await tela.pesagens().count(), 3, 'pesagens do Fulano em Jabuticaba');
  await pc.click('text=Marcar todos');
  igual(await pc.locator('input[name=pesagem]:checked').count(), 3, 'marcadas');
  await pc.selectOption('#cor_pessoa', { label: 'Outro Qualquer' });
  await pc.fill('#cor_motivo', 'Usou o cartão do Fulano');
  await foto(pc, 'balanca-7-corrigir');
  await tela.mandar('Salvar correção');
  contem(await tela.aviso(), '3 pesagens corrigidas.');
  await abrirArquivo(1);
  await filtrar('pessoa_id', 'Outro Qualquer');
  igual(await tela.pesagens().count(), 3, 'pesagens do Outro');
  contem(limpo(await tela.pesagens().first().innerText()), 'Usou o cartão do Fulano. Por painel do escritório.');
  // O nome que estava na balança continua na tela, para conferir.
  contem(limpo(await tela.pesagens().first().innerText()), 'Fulano, ' + dia(3));
});

await caso('corrigir sem dizer o que está certo: explica, e a pesagem fica', async () => {
  await pc.locator('input[name=pesagem]').first().check();
  await pc.fill('#cor_motivo', 'Teste');
  await tela.mandar('Salvar correção');
  verdade((await tela.aviso()).length > 20, 'não disse o que falta');
  igual(await pc.locator('text=1 pesagem corrigida').count(), 0, 'corrigiu sem nada para mudar');
});

await caso('tirar da colheita e pôr de volta', async () => {
  await abrirArquivo(1);
  await filtrar('pessoa_id', 'Sicrano Antunes');
  const mudar = async (o_que, motivo) => {
    await pc.locator('input[name=pesagem]').first().check();
    await pc.selectOption('#cor_conta', { label: o_que });
    await pc.fill('#cor_motivo', motivo);
    await tela.mandar('Salvar correção');
    contem(await tela.aviso(), '1 pesagem corrigida.');
    await abrirArquivo(1);
    await filtrar('pessoa_id', 'Sicrano Antunes');
  };
  await mudar('Tirar da colheita', 'Pesou a sacaria vazia');
  contem(await tela.pesagens().first().innerText(), 'Fora da colheita');
  await mudar('Pôr de volta na colheita', 'Era café mesmo');
  verdade(!(await tela.pesagens().first().innerText()).includes('Fora da colheita'), 'continuou fora');
});

await caso('o peso do alqueire estava errado: troca, e a conta acompanha', async () => {
  const doJose = async () => {
    await abrirArquivo(1);
    await filtrar('pessoa_id', 'José Teste Filho');
  };
  const mudar = async (peso) => {
    await pc.click('text=Marcar todos');
    await pc.fill('#cor_peso', peso);
    await pc.fill('#cor_motivo', 'O peso ficou o do outro talhão');
    await tela.mandar('Salvar correção');
  };
  await doJose();
  // 301,5 kg a 32 e 96,5 kg a 30.
  igual(await tela.pesagens().count(), 2, 'pesagens do José');
  await mudar('32');
  contem(await tela.aviso(), '1 pesagem corrigida.');
  await doJose();
  const trocada = tela.pesagens().filter({ hasText: 'na balança, 30 kg' });
  igual(await trocada.count(), 1, 'pesagem com o peso trocado');
  contem(limpo(await trocada.innerText()), '3,02 32 kg cada na balança, 30 kg');
  await foto(pc, 'balanca-7-peso-certo');

  // Vírgula no lugar errado: pergunta antes.
  await mudar('3,2');
  contem(await tela.aviso(), '3,2 kg é fora do comum');
  verdade(await pc.locator('text=Conferi, está certo').isVisible(), 'não perguntou');
  await doJose();
  igual(await trocada.count(), 1, 'gravou o que era para perguntar');
});

/** Paga em dinheiro tudo o que [nome] tem para receber. */
async function pagar(nome) {
  await tela.abrir('ver=acerto');
  await pc.click(`[aria-label="Fazer o acerto de ${nome}"]`);
  await pc.check('input[name=forma][value=Dinheiro]');
  await tela.mandar('Fechar acerto');
  await pc.waitForSelector('.cc-recibo');
}

await caso('o recibo mostra os quilos da balança', async () => {
  await pagar('Beltrano Souza');
  const recibo = limpo(await pc.innerText('.cc-recibo'));
  // 245,5 kg a 32 o alqueire e 260 kg a 26: cada pesagem com o seu peso.
  contem(recibo, '505,5 kg na balança, média de 28,61 kg o alqueire');
  contem(recibo, '17,67');
  await foto(pc, 'balanca-8-recibo');
});

await caso('quem já recebeu: a pesagem não se marca, e o arquivo não se desfaz', async () => {
  await abrirArquivo(1);
  await filtrar('pessoa_id', 'Beltrano Souza');
  igual(await tela.pesagens().count(), 3, 'pesagens do Beltrano');
  igual(await tela.pesagens().filter({ hasText: 'Já recebeu' }).count(), 3, 'pagas');
  igual(await pc.locator('input[name=pesagem]').count(), 0, 'pesagens pagas para marcar');
  await pc.click('text=Desfazer este arquivo');
  contem(limpo(await pc.innerText('details.cc-recusar')), 'primeiro desfaça o acerto em Recibos');
  igual(await pc.locator('button:has-text("Desfazer arquivo")').count(), 0, 'botão de desfazer');
});

await caso('desfazer tira da colheita, e o mesmo arquivo pode voltar', async () => {
  await abrirArquivo(0);
  await pc.click('text=Desfazer este arquivo');
  await foto(pc, 'balanca-9-desfazer');
  await tela.mandar('Desfazer arquivo');
  contem(await tela.aviso(), 'desfeita. Saiu da colheita: 3 pesagens');
  contem(await pc.locator('#sec-arquivos tbody tr').first().innerText(), 'Desfeito');
  await tela.trazer(doBalanca(SEGUNDO));
  contem(await tela.total(), 'Pesagens 4');
});

// ------------------------------------------- sem JavaScript e no celular
console.log('\nSEM JAVASCRIPT');
const semJs = await abrirAba({ viewport: { width: 1366, height: 768 }, javaScriptEnabled: false });
const simples = new Tela(semJs);
const PARECIDO = `${dia(1)};09:00:00;9;Pessoa Nova;102,5;100;2.5;kg;900;Usuario 9;SEDE PINHEIRO;25\r\n`;
await caso('traz, responde e guarda', async () => {
  await simples.trazer(doBalanca(PARECIDO));
  await simples.dizer('Pessoa Nova', 'nova');
  await simples.linha('Pessoa Nova').locator('input[type=text]').fill('Zeferina Teste');
  await simples.dizer('SEDE PINHEIRO', { label: 'Pinheiro (Sede)' });
  await semJs.selectOption('#bal_servico', { label: 'Colheita manual' });
  await simples.mandar('Guardar na colheita');
  contem(await simples.aviso(), 'guardada: 1 pesagem, 100 kg, 4 alqueires. 1 pessoa entrou na equipe.');
  contem(await semJs.innerText('main'), 'Zeferina Teste');
});

console.log('\nPAINEL NO CELULAR (360 px)');
const mini = await abrirAba({ viewport: { width: 360, height: 740 }, isMobile: true, hasTouch: true });
const doCelular = new Tela(mini);
await caso('a secretária também traz o arquivo pelo celular', async () => {
  await doCelular.trazer(doBalanca(SEGUNDO));
  igual(await sobraDeLado(mini), 0, 'pixels a mais na conferência');
  await foto(mini, 'balanca-mini-conferir');
  await mini.check('text=São as mesmas, não somar');
  await doCelular.mandar('Guardar na colheita');
  contem(await doCelular.aviso(), 'guardada: 2 pesagens, 773,5 kg');
  igual(await sobraDeLado(mini), 0, 'pixels a mais no arquivo');
  await foto(mini, 'balanca-mini-guardado');
});
for (const [nome, caminho] of [
  ['Balança', 'ver=balanca'],
  ['Um arquivo corrigido e pago', 'ver=balanca&arquivo=1'],
  ['Um dia e um talhão', `ver=balanca&arquivo=1&dia=${dia(3).split('/').reverse().join('-')}&talhao_id=1`],
  ['Colhido', 'ver=colhido'],
  ['Lançar', `ver=lancar&dia=${dia(3).split('/').reverse().join('-')}`],
]) {
  await caso(`${nome}: cabe na tela, sem rolar de lado`, async () => {
    await doCelular.abrir(caminho);
    igual(await sobraDeLado(mini), 0, 'pixels a mais');
    await foto(mini, 'balanca-mini-' + nome.toLowerCase().replace(/\W/g, ''));
  });
}

console.log('');
await caso('nenhum erro de JavaScript', async () => {
  igual(errosJs.length, 0, errosJs.join(' | '));
});

await navegador.close();
console.log(`\n${passou} passaram, ${falhas.length} falharam`);
if (falhas.length) process.exit(1);
