// Bateria da tela Gastos num navegador de verdade: a secretária lança com foto
// e com cheque, resolve o que ninguém explicou, confere com o extrato do banco,
// dá baixa em cheque, filtra e abre os PDFs, no computador e no celular.
//
// Como rodar (precisa de Node 18+ e Playwright):
//   1. num terminal:  dart run test/navegador/gastos_servidor.dart
//   2. noutro:        node test/navegador/gastos.mjs
// Servidor recém-aberto a cada rodada: a bateria grava nele.
// Opcional: GASTOS=http://127.0.0.1:8088  TELAS=pasta/para/capturas
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';

const { chromium } = createRequire(import.meta.url)('playwright');

const BASE = process.env.GASTOS || 'http://127.0.0.1:8088';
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
  const contexto = await navegador.newContext({ locale: 'pt-BR', timezoneId: 'America/Sao_Paulo', ...opcoes });
  const p = await contexto.newPage();
  p.setDefaultTimeout(8000);
  p.on('pageerror', (e) => errosJs.push(e.message));
  return p;
}
/** O quanto a página passa da largura da tela. */
const sobraDeLado = (p) => p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);

const pc = await abrirAba({ viewport: { width: 1366, height: 900 } });
const ver = (parte, mais = '') => pc.goto(`${BASE}/?aba=despesas&ver=${parte}${mais}`);
const aviso = async () => limpo(await pc.locator('.cc-avisos').innerText());
const h2 = async () => limpo(await pc.locator('main h2').first().innerText());
const visivel = (seletor) => pc.locator(seletor).isVisible();
const linhaDe = (texto) => pc.locator('main li', { hasText: texto });
const salvar = (botao) => pc.locator('main').getByRole('button', { name: botao, exact: true }).click();

/** Dia no fuso da fazenda, [dias] atrás: `2026-12-24`. */
const ha = (dias) => new Intl.DateTimeFormat('sv', { timeZone: 'America/Sao_Paulo' }).format(Date.now() - dias * 864e5);
const br = (iso) => iso.split('-').reverse().join('/');

/** Uma foto pesada, como a da câmera do celular. */
const fotoGrande = Buffer.from(await pc.evaluate(() => {
  const tela = document.createElement('canvas');
  [tela.width, tela.height] = [3000, 2000];
  const pincel = tela.getContext('2d');
  // Um quadradinho de cada cor: é o detalhe que faz a foto pesar.
  for (let y = 0; y < 2000; y += 8) {
    for (let x = 0; x < 3000; x += 8) {
      pincel.fillStyle = `hsl(${(x * 7 + y * 13) % 360} 60% ${20 + (x * y) % 60}%)`;
      pincel.fillRect(x, y, 8, 8);
    }
  }
  return tela.toDataURL('image/jpeg', 0.95).split(',')[1];
}), 'base64');
const fotoDaCamera = (name) => ({ name, mimeType: 'image/jpeg', buffer: fotoGrande });

// ----------------------------------------------------------------- lançar
console.log('\nLANÇAR GASTO');
await caso('os campos seguem o que foi escolhido', async () => {
  await ver('lancar');
  await pc.selectOption('#lg_conta', 'Energia');
  contem(await pc.innerText('#lg_combinado'), 'O combinado é R$ 820,00 por mês.');
  verdade(!(await pc.locator('#lg_descricao').evaluate((e) => e.required)), 'gasto fixo pediu a descrição');
  await pc.selectOption('#lg_conta', '+novo');
  verdade(await visivel('#lg_conta_nova'), 'não pediu o nome do tipo novo');
  verdade(!(await visivel('#lg_cheque')), 'pediu o cheque antes da hora');
  await pc.check('[name=forma][value=Cheque]');
  verdade(await visivel('#lg_cheque') && await visivel('#lg_quem'), 'não pediu o cheque');
  igual(await pc.inputValue('#lg_banco'), 'Banco do Brasil', 'banco do último cheque');
  await pc.check('[name=forma][value=nao]');
  verdade(await visivel('#lg_vencimento') && !(await visivel('#lg_cheque')), 'os campos do que não foi pago');
});

await caso('a foto da câmera diminui antes de ir', async () => {
  await ver('lancar');
  await pc.setInputFiles('#lg_recibos', fotoDaCamera('IMG 0012.JPEG'));
  await pc.waitForFunction(() => document.querySelector('#lg_recibos_ajuda').textContent.includes('escolhido:'));
  igual(await pc.innerText('#lg_recibos_ajuda'), '1 arquivo escolhido: IMG 0012.jpg');
  verdade(fotoGrande.length > 5e5, `a foto de teste só tem ${fotoGrande.length} bytes`);
  const [largura, tamanho] = await pc.locator('#lg_recibos').evaluate(async (e) => [(await createImageBitmap(e.files[0])).width, e.files[0].size]);
  igual(largura, 1600, 'largura');
  verdade(tamanho < fotoGrande.length, `foi de ${fotoGrande.length} para ${tamanho} bytes`);
});

async function preencherFerramenta() {
  await pc.selectOption('#lg_conta', '+novo');
  await pc.fill('#lg_conta_nova', 'Ferramenta');
  await pc.fill('#lg_descricao', 'Motosserra');
  await pc.fill('#lg_valor', '1.480,00');
  await pc.check('[name=forma][value=Cheque]');
  await pc.fill('#lg_cheque', '000140');
  await pc.fill('#lg_quem', 'Loja exemplo');
}
await caso('cheque com foto: salva mesmo sem esperar a foto ficar pronta', async () => {
  await preencherFerramenta();
  // Escolhe a foto de novo e salva na mesma hora.
  await pc.setInputFiles('#lg_recibos', fotoDaCamera('recibo.jpg'));
  await salvar('Salvar gasto');
  await pc.waitForURL(/ok=/);
  igual(await aviso(), 'Gasto salvo: Motosserra, R$ 1.480,00. O cheque fica em Cheques até cair na conta.');
  await foto(pc, 'gastos-1-lancado');
  await pc.locator('main').getByRole('link', { name: 'Motosserra' }).first().click();
  contem(limpo(await pc.innerText('main')), 'Cheque 000140');
  const imagem = pc.locator('.cc-recibos img');
  await imagem.scrollIntoViewIfNeeded();
  await pc.waitForFunction(() => document.querySelector('.cc-recibos img').naturalWidth === 1600);
  await foto(pc, 'gastos-2-um-gasto');
});

await caso('gasto repetido: pergunta, e nada do que foi escrito se perde', async () => {
  await ver('lancar');
  await pc.selectOption('#lg_conta', 'Ferramenta');
  await pc.fill('#lg_descricao', 'Motosserra');
  await pc.fill('#lg_valor', '1.480,00');
  await pc.check('[name=forma][value=Dinheiro]');
  await pc.fill('#lg_quem', 'Loja exemplo');
  await pc.setInputFiles('#lg_recibos', fotoDaCamera('outro.jpg'));
  await pc.locator('summary', { hasText: 'É de algum funcionário?' }).click();
  await pc.getByLabel('Fulano de Teste').check();
  await salvar('Salvar gasto');
  await pc.waitForURL(/erro=/);
  contem(await aviso(), 'parece já lançado');
  igual(await pc.inputValue('#lg_descricao'), 'Motosserra');
  igual(await pc.inputValue('#lg_valor'), '1.480,00');
  igual(await pc.inputValue('#lg_conta'), 'Ferramenta');
  igual(await pc.inputValue('#lg_quem'), 'Loja exemplo');
  verdade(await pc.isChecked('[name=forma][value=Dinheiro]'), 'perdeu como pagou');
  verdade(await pc.getByLabel('Fulano de Teste').isVisible() && await pc.getByLabel('Fulano de Teste').isChecked(), 'perdeu o funcionário');
  contem(limpo(await pc.innerText('form[data-gasto]')), 'Já está aqui: outro.jpg');
  await foto(pc, 'gastos-3-conferir');
  await pc.getByLabel('Conferi, pode salvar').check();
  await salvar('Salvar gasto');
  await pc.waitForURL(/ok=/);
  await pc.locator('main').getByRole('link', { name: 'Motosserra' }).first().click();
  igual(await pc.locator('.cc-recibos li').count(), 1, 'fotos no gasto repetido');
});

await caso('"Não sei o que foi" vai para Para resolver, e a explicação tira de lá', async () => {
  await ver('lancar');
  await pc.getByLabel('Não sei o que foi').check();
  verdade(!(await visivel('#lg_descricao')), 'continuou pedindo o que foi');
  await pc.fill('#lg_valor', '77,70');
  await pc.check('[name=forma][value=Pix]');
  await salvar('Salvar gasto');
  await pc.waitForURL(/ok=/);
  await ver('resolver');
  await foto(pc, 'gastos-4-para-resolver');
  const linha = linhaDe('R$ 77,70');
  await linha.getByLabel('O que foi').fill('Lâmpadas do galpão');
  await linha.getByRole('button', { name: 'Salvar explicação' }).click();
  await pc.waitForURL(/ok=/);
  igual(await linhaDe('R$ 77,70').count(), 0, 'continua para resolver');
});

await caso('conta por pagar: avisa que vence e depois diz como pagou', async () => {
  await ver('lancar');
  await pc.selectOption('#lg_conta', 'Ferramenta');
  await pc.fill('#lg_descricao', 'Conserto da roçadeira');
  await pc.fill('#lg_valor', '230');
  await pc.check('[name=forma][value=nao]');
  await pc.fill('#lg_vencimento', ha(-2));
  await salvar('Salvar gasto');
  await pc.waitForURL(/ok=/);
  await ver('resolver');
  contem(limpo(await linhaDe('Conserto da roçadeira').innerText()), 'Vence em 2 dias');
  await linhaDe('Conserto da roçadeira').getByRole('link', { name: 'Dizer como pagou' }).click();
  igual(await pc.inputValue('#pagar_valor'), '230,00');
  await pc.locator('#pagar [name=forma][value=Dinheiro]').check();
  await salvar('Salvar pagamento');
  await pc.waitForURL(/ok=/);
  igual(await aviso(), 'Pagamento salvo.');
  verdade(!(await visivel('#pagar')), 'ainda pede o pagamento');
});

// ----------------------------------------------------------- para resolver
console.log('\nPARA RESOLVER');
await caso('o Início mostra o que falta e leva para lá', async () => {
  await pc.goto(BASE + '/');
  contem(limpo(await pc.innerText('main')), 'gasto fixo diferente');
  await pc.locator('main a[href*="ver=resolver"]').first().click();
  contem(await h2(), 'Ninguém sabe o que foi');
});

await caso('gasto fixo que veio diferente: explica e sai da lista', async () => {
  const linha = linhaDe('Energia de');
  contem(limpo(await linha.innerText()), 'R$ 1.312,40');
  await linha.getByLabel('Foi só neste mês. Por quê?').fill('Veio com multa');
  await linha.getByRole('button', { name: 'Salvar explicação' }).click();
  await pc.waitForURL(/ok=/);
  igual(await aviso(), 'Explicação de Energia salva. Ela aparece no extrato.');
  igual(await linhaDe('Energia de').count(), 0);
});

await caso('gasto fixo que ninguém lançou: já abre com o tipo e o mês', async () => {
  await linhaDe('Contador de').getByRole('link', { name: 'Lançar agora' }).click();
  igual(await pc.inputValue('#lg_conta'), 'Contador');
  verdade(await visivel('#lg_mes') && (await pc.inputValue('#lg_mes')) < ha(0).slice(0, 7), 'o mês que faltou');
  await pc.fill('#lg_valor', '650');
  await pc.check('[name=forma][value=Boleto]');
  await salvar('Salvar gasto');
  await pc.waitForURL(/ok=/);
  contem(pc.url(), 'ver=resolver');
  igual(await linhaDe('Contador de').count(), 0);
});

// ------------------------------------------------------------------ banco
console.log('\nBANCO');
const linhaDoExtrato = ([dia, valor, texto, cheque = '']) => [
  '<STMTTRN>', '<TRNTYPE>OTHER', `<DTPOSTED>${dia.replaceAll('-', '')}120000[-3:BRT]`, `<TRNAMT>${valor}`,
  `<FITID>${dia}${valor}`, ...(cheque ? [`<CHECKNUM>${cheque}`] : []), `<MEMO>${texto}`, '</STMTTRN>',
].join('\r\n');
const extratoDoBanco = Buffer.from([
  'OFXHEADER:100\r\nDATA:OFXSGML\r\nVERSION:102\r\nENCODING:USASCII\r\nCHARSET:1252\r\n',
  '<OFX>\r\n<BANKMSGSRSV1><STMTTRNRS><STMTRS>\r\n<BANKACCTFROM>\r\n<BANKID>001\r\n<ACCTID>12345-6\r\n</BANKACCTFROM>\r\n<BANKTRANLIST>',
  ...[
    [ha(1), '-10675.00', 'CHEQUE COMPENSADO', '000131'],
    [ha(1), '-123.45', 'PIX ENVIADO LOJA NOVA'],
    [ha(0), '-300.00', 'APLICACAO POUPANCA'],
    [ha(0), '5000.00', 'PIX RECEBIDO'],
  ].map(linhaDoExtrato),
  '</BANKTRANLIST>\r\n<LEDGERBAL>\r\n<BALAMT>21582.10', `<DTASOF>${ha(0).replaceAll('-', '')}`,
  '</LEDGERBAL>\r\n</STMTRS></STMTTRNRS></BANKMSGSRSV1>\r\n</OFX>',
].join('\r\n'), 'latin1');

await caso('arquivo errado: diz o que fazer', async () => {
  await ver('banco');
  await pc.setInputFiles('#ofx_arquivo', { name: 'extrato.pdf', mimeType: 'application/pdf', buffer: Buffer.from('%PDF-1.4 teste') });
  await salvar('Conferir o extrato');
  await pc.waitForURL(/erro=/);
  contem(await aviso(), 'OFX');
});

await caso('a prévia conta o que vai mudar antes de guardar', async () => {
  await pc.setInputFiles('#ofx_arquivo', { name: 'extrato.ofx', mimeType: 'application/x-ofx', buffer: extratoDoBanco });
  await salvar('Conferir o extrato');
  await pc.waitForSelector('#titulo-previa');
  const previa = limpo(await pc.innerText('main'));
  contem(previa, 'Nada foi guardado ainda.');
  contem(previa, '3 saídas novas, R$ 11.098,45');
  contem(previa, `1 cheque caiu 000131 em ${br(ha(1))}`);
  contem(previa, '2 saídas que ninguém lançou');
  contem(previa, 'Fica de fora: 1 entrada');
  await foto(pc, 'gastos-5-previa-do-banco');
  await salvar('Guardar extrato');
  await pc.waitForURL(/ok=/);
  contem(await aviso(), 'Extrato guardado: 3 saídas novas. 1 cheque caiu. Agora diga o que foram as 2 que ninguém lançou.');
  await foto(pc, 'gastos-6-banco');
});

await caso('o que saiu do banco vira gasto com o valor, o dia e o Pix prontos', async () => {
  await linhaDe('PIX ENVIADO LOJA NOVA').getByRole('link', { name: 'Resolver' }).click();
  contem(await h2(), `R$ 123,45 saíram do banco em ${br(ha(1))}`);
  await foto(pc, 'gastos-7-resolver-saida');
  await pc.getByRole('link', { name: 'Lançar este gasto' }).click();
  igual(await pc.inputValue('#lg_valor'), '123,45');
  igual(await pc.inputValue('#lg_data'), ha(1));
  verdade(await pc.isChecked('[name=forma][value=Pix]'), 'não marcou Pix');
  await pc.selectOption('#lg_conta', 'Ferramenta');
  await pc.fill('#lg_descricao', 'Jogo de chaves');
  await salvar('Salvar gasto');
  await pc.waitForURL(/ok=/);
  contem(await aviso(), 'Bateu com o extrato do banco.');
  contem(pc.url(), 'ver=banco');
  igual(await linhaDe('PIX ENVIADO LOJA NOVA').count(), 0);
});

await caso('o que não é gasto: um toque no motivo pronto e sai da lista', async () => {
  await linhaDe('APLICACAO POUPANCA').getByRole('link', { name: 'Resolver' }).click();
  await pc.locator('summary', { hasText: 'Não é gasto da fazenda' }).click();
  await pc.getByRole('button', { name: 'Aplicação ou poupança' }).click();
  igual(await pc.inputValue('#motivo_saida'), 'Aplicação ou poupança');
  await salvar('Salvar');
  await pc.waitForURL(/ok=/);
  contem(await aviso(), 'Não conta como gasto');
});

// ---------------------------------------------------------------- cheques
console.log('\nCHEQUES');
await caso('o cheque do extrato caiu sozinho; o saldo diz se o dinheiro dá', async () => {
  await ver('cheques');
  igual(await pc.locator('#titulo-aguardando ~ *, main tbody tr', { hasText: '000131' }).locator('visible=true').count(), 0, '000131 ainda espera');
  await pc.fill('#saldo_valor', '5.000,00');
  await salvar('Salvar saldo');
  await pc.waitForURL(/ok=/);
  contem(limpo(await pc.innerText('main')), 'Se todos os cheques caírem, faltam');
  await foto(pc, 'gastos-8-cheques');
});

const cheque = (numero) => pc.locator('main tbody tr', { hasText: numero });
await caso('baixa com o dia errado volta com o dia que a pessoa escreveu', async () => {
  await cheque('000127').locator('[name=dia]').fill(ha(200));
  await cheque('000127').getByRole('button', { name: 'Caiu' }).click();
  await pc.waitForURL(/erro=/);
  igual(await cheque('000127').locator('[name=dia]').inputValue(), ha(200));
  await cheque('000127').locator('[name=dia]').fill(ha(1));
  await cheque('000127').getByRole('button', { name: 'Caiu' }).click();
  await pc.waitForURL(/ok=/);
  igual(await aviso(), `Cheque 000127 caiu em ${br(ha(1))}.`);
});

await caso('marcou o cheque errado: desfaz', async () => {
  await pc.locator('summary', { hasText: 'Cheques que já caíram' }).click();
  await cheque('000127').getByRole('button', { name: 'Não caiu, desfazer' }).click();
  await pc.waitForURL(/ok=/);
  verdade(await cheque('000127').getByRole('button', { name: 'Caiu' }).isVisible(), 'não voltou a esperar');
});

// --------------------------------------------------------------- extrato
console.log('\nEXTRATO E PDF');
/** Clica e devolve o PDF que abriu na aba nova. */
async function abrirPdf(nome) {
  const botao = pc.getByRole('link', { name: nome });
  const [aba] = await Promise.all([pc.context().waitForEvent('page'), botao.click()]);
  await aba.close();
  const r = await pc.request.get(BASE + await botao.getAttribute('href'));
  igual(r.status(), 200);
  igual(r.headers()['content-type'], 'application/pdf');
  igual((await r.body()).subarray(0, 5).toString(), '%PDF-');
  return r.headers()['content-disposition'];
}
await caso('os dois PDFs abrem em outra aba, e a tela continua', async () => {
  await ver('extrato');
  await foto(pc, 'gastos-9-extrato');
  contem(await abrirPdf('PDF para a dona da fazenda'), `extrato-da-fazenda-${ha(0).slice(0, 7)}.pdf`);
  contem(await abrirPdf('PDF desta lista'), `gastos-${ha(0).slice(0, 7)}.pdf`);
  contem(await h2(), 'Extrato de');
});

await caso('filtra por tipo, e a lista, a planilha e o PDF seguem', async () => {
  await pc.locator('summary', { hasText: 'Outro período' }).click();
  await pc.selectOption('#ex_conta', 'Ferramenta');
  await pc.fill('#ex_texto', 'motosserra');
  await salvar('Mostrar');
  contem(await h2(), 'só Ferramenta, com "motosserra"');
  contem(limpo(await pc.innerText('.cc-resumo')), 'R$ 2.960,00 2 gastos');
  igual(await pc.getByRole('link', { name: 'PDF para a dona da fazenda' }).count(), 0, 'botão da dona com filtro');
  await abrirPdf('PDF desta lista');
  const planilha = await pc.request.get(BASE + await pc.getByRole('link', { name: 'Planilha', exact: true }).getAttribute('href'));
  igual((await planilha.text()).trim().split('\n').filter((l) => l.includes('Motosserra')).length, 2, 'linhas da planilha');
});

await caso('a barra de um tipo filtra por ele', async () => {
  await ver('extrato');
  await pc.locator('[aria-labelledby=titulo-por-tipo] a').first().click();
  contem(await h2(), ', só ');
});

await caso('gastos e média de um funcionário, até o gasto por gasto', async () => {
  await ver('funcionarios');
  contem(limpo(await pc.innerText('main')), 'Média de cada um, por mês');
  await foto(pc, 'gastos-10-funcionarios');
  await pc.locator('main tbody').getByRole('link', { name: 'Fulano de Teste' }).click();
  contem(await h2(), 'Fulano de Teste, ');
  contem(limpo(await pc.innerText('.cc-resumo')), 'Média por mês R$ ');
  await pc.getByRole('link', { name: 'Ver gasto por gasto no extrato' }).click();
  contem(await h2(), 'de Fulano de Teste');
});

// ------------------------------------------------------- corrigir e ajustar
console.log('\nCORRIGIR E AJUSTAR');
await caso('a tela velha não desfaz a correção de outra pessoa', async () => {
  await ver('lancar');
  const gasto = await pc.locator('main').getByRole('link', { name: 'Jogo de chaves' }).first().getAttribute('href');
  const outra = await abrirAba({ viewport: { width: 1366, height: 900 } });
  const abrirCorrecao = (p) => p.locator('summary', { hasText: 'Corrigir este gasto' }).click();
  for (const p of [outra, pc]) {
    await p.goto(BASE + gasto);
    await abrirCorrecao(p);
  }

  // Um engano volta com o que foi escrito, e a correção segue.
  await pc.fill('#cg_descricao', 'Jogo de chaves de fenda');
  await pc.fill('#cg_valor', 'cento e vinte');
  await salvar('Salvar correção');
  await pc.waitForURL(/erro=/);
  igual(await pc.inputValue('#cg_descricao'), 'Jogo de chaves de fenda', 'o que a pessoa escreveu');
  await pc.fill('#cg_valor', '123,45');
  await salvar('Salvar correção');
  await pc.waitForURL(/ok=/);

  // Quem ficou com a tela aberta não salva por cima, e vê como está agora.
  await outra.fill('#cg_valor', '999,00');
  await outra.locator('main').getByRole('button', { name: 'Salvar correção', exact: true }).click();
  await outra.waitForSelector('text=mudou depois que você abriu a tela');
  await foto(outra, 'tela-velha');
  await abrirCorrecao(outra);
  igual(await outra.inputValue('#cg_descricao'), 'Jogo de chaves de fenda', 'a correção da outra pessoa');
  igual(await outra.inputValue('#cg_valor'), '123,45', 'o valor guardado');
  await outra.context().close();
});

await caso('corrige o valor e apaga o gasto', async () => {
  await ver('lancar');
  await pc.locator('main').getByRole('link', { name: 'Jogo de chaves' }).first().click();
  await pc.locator('summary', { hasText: 'Corrigir este gasto' }).click();
  await pc.fill('#cg_descricao', 'Jogo de chaves de boca');
  await salvar('Salvar correção');
  await pc.waitForURL(/ok=/);
  contem(await h2(), 'Jogo de chaves de boca, R$ 123,45');
  await pc.locator('summary', { hasText: 'Apagar este gasto' }).click();
  await salvar('Apagar gasto');
  await pc.waitForURL(/ok=/);
  contem(await aviso(), 'Gasto apagado: Jogo de chaves de boca, R$ 123,45.');
  await ver('banco');
  igual(await linhaDe('PIX ENVIADO LOJA NOVA').count(), 1, 'a saída não voltou para resolver');
});

await caso('apaga uma foto só depois de confirmar', async () => {
  await ver('lancar');
  await pc.locator('main').getByRole('link', { name: 'Motosserra' }).first().click();
  const recibo = pc.locator('.cc-recibos li').first();
  await recibo.locator('summary').click();
  contem(await recibo.innerText(), 'não dá para trazer de volta');
  await recibo.getByRole('button', { name: 'Apagar recibo' }).click();
  await pc.waitForURL(/ok=/);
  igual(await pc.locator('.cc-recibos li').count(), 0);
});

await caso('gasto fixo novo, com o tipo criado na hora', async () => {
  await ver('tipos');
  await foto(pc, 'gastos-11-tipos-e-fixos');
  await pc.selectOption('#fixo_conta', '+novo');
  await pc.fill('#fixo_conta_nova', 'Seguro do trator');
  await pc.fill('#fixo_valor', '210,50');
  await pc.fill('#fixo_dia', '28');
  await salvar('Salvar gasto fixo');
  await pc.waitForURL(/ok=/);
  const linha = pc.locator('main tbody tr', { hasText: 'Seguro do trator' });
  contem(limpo(await linha.innerText()), 'R$ 210,50');
  await linha.locator('summary').click();
  await linha.getByRole('button', { name: 'Não vem mais todo mês' }).click();
  await pc.waitForURL(/ok=/);
  igual(await pc.locator('main tbody tr', { hasText: 'Seguro do trator' }).count(), 0);
});

await caso('planilha antiga: mostra o que muda antes de trazer', async () => {
  await pc.locator('summary', { hasText: 'Planilha de despesas' }).click();
  await pc.setInputFiles('#planilha_arquivos', {
    name: 'cadastro.csv',
    mimeType: 'text/csv',
    buffer: Buffer.from('Nome da conta,Tipo,Ainda em uso?,Observação\nÁgua do poço,Fixa,TRUE,\n'),
  });
  await salvar('Conferir os arquivos');
  await pc.waitForSelector('#titulo-planilha');
  contem(limpo(await pc.innerText('main')), 'Confira o que vai mudar');
  await foto(pc, 'gastos-12-planilha');
  await salvar('Trazer a planilha');
  await pc.waitForURL(/ok=/);
  contem(await aviso(), 'Planilha trazida.');
  await ver('extrato', '&texto=motosserra');
  contem(limpo(await pc.innerText('.cc-resumo')), '2 gastos');
});

await caso('o Histórico conta em palavras simples', async () => {
  await pc.goto(BASE + '/?aba=historico');
  await pc.locator('summary', { hasText: 'Últimas alterações' }).click();
  const historico = limpo(await pc.innerText('#mudancas'));
  contem(historico, 'Gasto lançado: Motosserra, R$ 1.480,00');
  contem(historico, 'Gasto apagado: Jogo de chaves de boca');
  verdade(!/[A-Z]{4,}_|IMPORTACAO|LANCAMENTO/.test(historico), `código no lugar da palavra: ${historico}`);
  await foto(pc, 'gastos-13-historico');
  await pc.goto(BASE + '/?aba=historico&mudancas_antes=3#mudancas');
  verdade(await visivel('#mudancas table'), 'as mais antigas vieram fechadas');
  await pc.getByRole('link', { name: 'Voltar para as últimas' }).click();
  await pc.waitForURL((u) => !u.search.includes('mudancas_antes'));
});

// ------------------------------------------------- cabe em qualquer tela
console.log('\nLARGURAS');
await ver('extrato');
const umGasto = new URL(await pc.locator('#sec-gastos tbody a').first().getAttribute('href'), BASE).searchParams.get('id');
await ver('banco');
const umaSaida = new URL(await linhaDe('PIX ENVIADO LOJA NOVA').getByRole('link').getAttribute('href'), BASE).searchParams.get('saida');
const partes = {
  'lançar': 'lancar',
  'para resolver': 'resolver',
  extrato: 'extrato',
  'ano a ano': `extrato&ano=${ha(0).slice(0, 4)}`,
  'um gasto': `gasto&id=${umGasto}`,
  cheques: 'cheques',
  banco: 'banco',
  'uma saída': `banco&saida=${umaSaida}`,
  'funcionários': 'funcionarios',
  'tipos e fixos': 'tipos',
};
for (const [largura, celular] of [[320, true], [390, true], [768, true], [1440, false]]) {
  await caso(`${largura} px: nenhuma parte rola de lado`, async () => {
    const p = await abrirAba({ viewport: { width: largura, height: 800 }, isMobile: celular, hasTouch: celular });
    const passam = [];
    for (const [nome, parte] of Object.entries(partes)) {
      await p.goto(`${BASE}/?aba=despesas&ver=${parte}`);
      await p.evaluate(() => document.querySelectorAll('main details').forEach((d) => { d.open = true; }));
      const sobra = await sobraDeLado(p);
      if (sobra > 0) passam.push(`${nome} (${sobra} px)`);
      if (largura === 390) await foto(p, 'gastos-mini-' + parte.split('&').slice(0, 2).join('-').replace(/=.*/, ''));
    }
    await p.context().close();
    igual(passam.join(', '), '', 'passam da tela:');
  });
}

console.log('');
await caso('nenhum erro de JavaScript', async () => {
  igual(errosJs.length, 0, errosJs.join(' | '));
});

await navegador.close();
console.log(`\n${passou} passaram, ${falhas.length} falharam`);
if (falhas.length) process.exit(1);
