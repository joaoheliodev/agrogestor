// Bateria do painel do computador num navegador de verdade: calculadora da
// Nova Aplicação, rascunho que volta depois de erro, estoque, impressão,
// cadastros, troca de PIN e a proteção contra página de outro site.
//
// Como rodar (precisa de Node 18+ e Playwright):
//   1. num terminal:  dart run bin/painel.dart --exemplo
//   2. noutro:        node test/navegador/painel_no_navegador.mjs
// Opcional: PAINEL=http://127.0.0.1:8080  TELAS=pasta/para/capturas
//
// O painel precisa estar recém-aberto com --exemplo (memória limpa): os
// testes contam os lançamentos que chegam do celular.
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';

const { chromium } = createRequire(import.meta.url)('playwright');

const PAINEL = process.env.PAINEL || 'http://127.0.0.1:8080';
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
async function foto(pagina, nome) {
  if (TELAS) await pagina.screenshot({ path: `${TELAS}/${nome}.png`, fullPage: true });
}

const navegador = await chromium.launch();
const errosJs = [];
const ctx = await navegador.newContext({ viewport: { width: 1366, height: 900 }, deviceScaleFactor: TELAS ? 2 : 1 });
const pa = await ctx.newPage();
pa.setDefaultTimeout(8000);
pa.on('pageerror', (e) => errosJs.push(e.message));
pa.on('dialog', (d) => { errosJs.push('abriu janela ' + d.message()); d.dismiss(); });

// Entra como o trabalhador de teste no /campo montado no painel e sai. Com
// [enviar], manda um lançamento antes de sair e devolve o status do envio;
// sem, devolve 'entrou'. Se o PIN não serve, devolve 'entrar:<status>'.
async function comoTrabalhador(pin, enviar = false) {
  return pa.evaluate(async ([segredo, mandar]) => {
    const json = { 'Content-Type': 'application/json' };
    const pessoas = await (await fetch('/campo/api/pessoas')).json();
    const t = pessoas.find((p) => p.papel === 'trabalhador');
    const e = await fetch('/campo/api/entrar', { method: 'POST', headers: json, body: JSON.stringify({ usuarioId: t.id, segredo }) });
    if (e.status !== 200) return 'entrar:' + e.status;
    try {
      if (!mandar) return 'entrou';
      const cad = await (await fetch('/campo/api/cadastro')).json();
      const tal = cad.talhoes[0];
      const r = await fetch('/campo/api/lancamentos', {
        method: 'POST', headers: json, body: JSON.stringify({
          codigo: 'painel-navegador-0001', data: new Date().toISOString().slice(0, 10),
          areaId: tal.areaId, talhaoIds: [tal.id], operacaoId: cad.operacoes[0].id,
          aplicadorIds: [cad.aplicadores[0].id], itens: [{ insumoId: cad.insumos[0].id, quantidade: 2, unidade: 'L' }],
        }),
      });
      return r.status;
    } finally {
      await fetch('/campo/api/sair', { method: 'POST', headers: json, body: '{}' });
    }
  }, [pin, enviar]);
}

console.log('\nPAINEL: Nova Aplicação');

await caso('sem lançamento do celular: nada de selo no menu', async () => {
  await pa.goto(PAINEL + '/?aba=aplicar');
  igual(await pa.locator('.cc-nav-badge').count(), 0);
});

await caso('lançamento do celular esperando: selo no menu e aviso com link', async () => {
  igual(await comoTrabalhador('123456', true), 200, 'envio pelo celular');
  await pa.goto(PAINEL + '/?aba=aplicar');
  igual(await pa.locator('header .cc-nav-badge').first().innerText(), '1', 'selo');
  await pa.click('text=Conferir lançamentos do celular (1)');
  verdade(/aba=aprovacoes/.test(pa.url()), pa.url());
});

async function prepararAplicar() {
  await pa.goto(PAINEL + '/?aba=aplicar');
  await pa.selectOption('#filtro_area_aplicar', { label: 'Sede' });
  await pa.locator('input[name=talhao_ids][data-talhao-ha="2.8"]').check(); // Chico1
}
const previa = () => pa.innerText('#previa_calculo_aplicar');

await caso('calculadora: líquido em L/ha mostra calda, viagens e o que sai do galpão', async () => {
  await prepararAplicar();
  await pa.fill('#taxa', '10');
  await pa.selectOption('#unidade', 'L/ha');
  await pa.fill('#dose_prevista', '0,5');
  const t = await previa();
  verdade(/2,8 ha/.test(t) && /Calda total: 28 L/.test(t) && /1 viagem/.test(t) && /1,4 L/.test(t), t);
  await foto(pa, 'painel-calculadora');
});

await caso('calculadora: "1.000" é mil, como o servidor lê', async () => {
  await pa.fill('#taxa', '1.000');
  verdade(/Calda total: 2\.800 L/.test(await previa()), await previa());
  await pa.fill('#taxa', 'dez');
  verdade(await pa.locator('#previa_calculo_aplicar').isHidden(), 'mostrou conta com calda inválida');
  await pa.fill('#taxa', '10');
});

await caso('calculadora: sólido não tem calda e conta viagens por kg', async () => {
  await pa.selectOption('#unidade', 'kg/ha');
  await pa.fill('#dose_prevista', '100');
  let t = await previa();
  verdade(!/Calda/.test(t), 'mostrou calda para sólido: ' + t);
  verdade(/280 kg/.test(t) && /4 viagens/.test(t), t);
  await pa.fill('#taxa', '');
  t = await previa();
  verdade(/280 kg/.test(t), 'sólido sem calda por ha sumiu: ' + t);
});

await caso('"Marcar todos desta área" marca e desmarca', async () => {
  await prepararAplicar();
  const grupo = pa.locator('.cc-area-group:not([hidden])');
  const botao = grupo.locator('.cc-marcar-area-btn');
  await botao.click();
  const n = await grupo.locator('input[name=talhao_ids]').count();
  igual(await grupo.locator('input[name=talhao_ids]:checked').count(), n, 'todos marcados');
  igual(await botao.innerText(), 'Desmarcar todos');
  await botao.click();
  igual(await grupo.locator('input[name=talhao_ids]:checked').count(), 0, 'desmarcados');
});

await caso('erro ao salvar (calda absurda sem "Conferi") devolve o que foi digitado', async () => {
  await prepararAplicar();
  await pa.fill('#taxa', '5000');
  await pa.selectOption('#unidade', 'L/ha');
  await pa.fill('#dose_prevista', '0,5');
  await pa.fill('#observacao', 'aplicado de manhã');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/aplicar"] button[type=submit]')]);
  verdade(/erro=/.test(pa.url()), 'não voltou com erro: ' + pa.url());
  igual(await pa.inputValue('#taxa'), '5000', 'calda');
  igual(await pa.inputValue('#observacao'), 'aplicado de manhã', 'observação');
  igual(await pa.locator('input[name=talhao_ids]:checked').count(), 1, 'talhão');
  igual(await pa.inputValue('#filtro_area_aplicar'), await pa.locator('#filtro_area_aplicar option', { hasText: 'Sede' }).getAttribute('value'), 'área');
});

await caso('marcando "Conferi" a mesma aplicação grava e o rascunho some', async () => {
  await pa.check('form[action="/acao/aplicar"] input[name=confirmado]');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/aplicar"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), 'não gravou: ' + decodeURIComponent(pa.url()));
  await pa.goto(PAINEL + '/?aba=aplicar');
  igual(await pa.inputValue('#observacao'), '', 'rascunho voltou depois de gravar');
});

console.log('\nPAINEL: estoque, histórico e impressão');

await caso('estoque: busca sem acento e "+ Entrada" preenche o formulário', async () => {
  await pa.goto(PAINEL + '/?aba=estoque');
  const linhas = await pa.locator('#tabela_estoque tbody tr').count();
  verdade(linhas >= 1, 'estoque vazio');
  await pa.fill('#filtro_texto_estoque', 'BORO');
  const visiveis = pa.locator('#tabela_estoque tbody tr:not([hidden])');
  verdade(await visiveis.count() >= 1, 'não achou Boro');
  const botao = visiveis.locator('[data-preencher-estoque-id]').first();
  await botao.click();
  igual(await pa.inputValue('#est_insumo'), await botao.getAttribute('data-preencher-estoque-id'), 'produto');
  await pa.fill('#filtro_texto_estoque', 'nada disso');
  verdade(await pa.locator('#estoque_sem_resultado').isVisible(), 'sem frase de nada encontrado');
});

await caso('impressão esconde menu, formulários, botões e a coluna Ação', async () => {
  await pa.goto(PAINEL + '/?aba=estoque');
  await pa.emulateMedia({ media: 'print' });
  try {
    const escondidos = await pa.evaluate(() => ['header.cds--header', 'form', '[data-imprimir-pagina]', '#tabela_estoque th.cc-no-print']
      .map((s) => { const el = document.querySelector(s); return !el || getComputedStyle(el).display === 'none'; }));
    igual(escondidos, [true, true, true, true]);
  } finally {
    await pa.emulateMedia({ media: 'screen' });
  }
});

await caso('histórico com títulos em palavras simples', async () => {
  await pa.goto(PAINEL + '/?aba=historico');
  verdade(await pa.locator('text=Últimas Alterações Registradas').count() === 1, 'título novo da auditoria');
});

console.log('\nPAINEL: cadastros e aprovações');

await caso('cadastros: listas do que já existe e troca de PIN', async () => {
  await pa.goto(PAINEL + '/?aba=cadastros');
  verdade(await pa.locator('.cc-cad-item', { hasText: 'Boro Super' }).count() >= 1, 'lista de produtos');
  await pa.fill('#trocar_pin_novo_painel', '135790');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/trocar-pin-trabalhador"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  igual(await comoTrabalhador('135790'), 'entrou', 'PIN novo');
  igual(await comoTrabalhador('123456'), 'entrar:401', 'PIN velho');
});

await caso('página de outro site não troca PIN nem grava pelo painel', async () => {
  const ctxOutro = await navegador.newContext();
  const outro = await ctxOutro.newPage();
  await outro.goto('data:text/html,<form id=f method=post action="' + PAINEL +
    '/acao/trocar-pin-trabalhador"><input name=usuario_id value=1><input name=pin value=111111></form>' +
    '<script>document.getElementById("f").submit()</script>');
  await outro.waitForTimeout(1500);
  await ctxOutro.close();
  igual(await comoTrabalhador('111111'), 'entrar:401', 'outro site trocou o PIN');
  igual(await comoTrabalhador('135790'), 'entrou', 'PIN de antes');
});

await caso('aprovação no painel: "Trabalho confirmado" e motivo rápido', async () => {
  await pa.goto(PAINEL + '/?aba=aprovacoes');
  verdade(await pa.locator('select[name=operacao_id]').count() >= 1, 'sem escolha do trabalho');
  const chip = pa.locator('[data-motivo-rapido][data-alvo-motivo]').first();
  await chip.click();
  igual(await pa.inputValue('#' + await chip.getAttribute('data-alvo-motivo')), await chip.getAttribute('data-motivo-rapido'));
  await foto(pa, 'painel-aprovacoes');
});

await caso('compras abre com botão de imprimir', async () => {
  await pa.goto(PAINEL + '/compras/');
  await pa.waitForSelector('[data-imprimir-pagina]');
});

console.log('\nPAINEL: Despesas, Correções e Parâmetros (desktop)');

await caso('despesas: cadastra conta, lança conta do mês, cheque e dá baixa', async () => {
  await pa.goto(PAINEL + '/?aba=despesas');
  await pa.fill('#desp_cad_nome', 'Energia Teste');
  await pa.selectOption('#desp_cad_tipo', 'Fixa');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/despesas/cadastrar-conta"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));

  await pa.selectOption('#lc_conta', 'Energia Teste');
  await pa.fill('#lc_mes', '2026-12');
  await pa.fill('#lc_valor', '1.200,00');
  await pa.fill('#lc_venc', '15/12/2026');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/despesas/lancar-conta"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));

  await pa.selectOption('#lp_conta', 'Energia Teste');
  await pa.selectOption('#lp_forma', 'Cheque');
  verdade(await pa.locator('#lp_num_cheque').isVisible(), 'campo cheque não apareceu');
  await pa.fill('#lp_num_cheque', '000999');
  await pa.fill('#lp_quem', 'Fulano');
  await pa.fill('#lp_valor', '1.200,00');
  await pa.fill('#lp_data', '10/12/2026');
  await pa.fill('#lp_mes', '2026-12');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/despesas/lancar-pagamento"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));

  await pa.goto(PAINEL + '/?aba=despesas');
  verdade(await pa.locator('text=000999').count() >= 1, 'cheque não apareceu');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/despesas/dar-baixa"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  await foto(pa, 'painel-despesas');
});

await caso('correções: corrige área com prévia, bloqueia exclusão em uso e exclui livre', async () => {
  await pa.goto(PAINEL + '/?aba=correcoes');
  await pa.locator('a[href*="acao=corrigir&tipo=area"]').first().click();
  await pa.fill('#cor_nome', 'Sede Atualizada');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/correcoes/previa"] button[type=submit]')]);
  verdade(await pa.locator('text=O que vai mudar').count() === 1, 'sem tela de prévia');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/correcoes/confirmar"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  verdade(await pa.locator('text=Sede Atualizada').count() >= 1, 'nome não atualizou');

  await pa.locator('a[href*="acao=excluir&tipo=area"]').first().click();
  verdade(await pa.locator('text=Não dá para excluir agora').count() === 1, 'área em uso liberou exclusão');
  igual(await pa.locator('form[action="/acao/correcoes/excluir"]').count(), 0, 'mostrou botão excluir para item em uso');

  // Excluir talhão livre (Chico2 não tem aplicação).
  await pa.goto(PAINEL + '/?aba=correcoes');
  const excTalhao = pa.locator('tr', { hasText: 'Chico2' }).locator('a[href*="acao=excluir&tipo=talhao"]');
  if (await excTalhao.count() > 0) {
    await excTalhao.first().click();
    verdade(await pa.locator('text=Confirmar exclusão').count() === 1, 'sem tela confirmar');
    await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/correcoes/excluir"] button[type=submit]')]);
    verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  }
  await foto(pa, 'painel-correcoes');
});

await caso('parâmetros: salva novos valores e persiste ao recarregar', async () => {
  await pa.goto(PAINEL + '/?aba=parametros');
  await pa.fill('#par_tolerancia', '15');
  await pa.fill('#par_chuva', '4,5');
  await pa.fill('#par_fator', '0,92');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/parametros/salvar"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  igual(await pa.inputValue('#par_tolerancia'), '15', 'tolerância');
  igual(await pa.inputValue('#par_chuva'), '4,5', 'chuva');
  igual(await pa.inputValue('#par_fator'), '0,92', 'fator');
  await foto(pa, 'painel-parametros');
});

console.log('\nPAINEL: serviços, cadastros B4 e equipe');

await caso('serviço sem produto: envia pelo celular, aprova sem calda, aparece em Serviços e no CSV', async () => {
  // Envia uma Desbrota (3.400 plantas em Chico1, que tem 8.400 = 40%) pelo celular.
  const statusEnvio = await pa.evaluate(async () => {
    const json = { 'Content-Type': 'application/json' };
    const usuarios = await (await fetch('/campo/api/pessoas')).json();
    const t = usuarios.find((p) => p.papel === 'trabalhador');
    const e = await fetch('/campo/api/entrar', {
      method: 'POST', headers: json, body: JSON.stringify({ usuarioId: t.id, segredo: '135790' }),
    });
    if (e.status !== 200) return 'entrar:' + e.status;
    try {
      const cad = await (await fetch('/campo/api/cadastro')).json();
      const desbrota = cad.operacoes.find((o) => o.nome === 'Desbrota');
      const chico1 = cad.talhoes.find((x) => x.nome === 'Chico1');
      const fulano = cad.pessoas[0];
      const agora = new Date();
      const dataLocal = [
        agora.getFullYear(),
        String(agora.getMonth() + 1).padStart(2, '0'),
        String(agora.getDate()).padStart(2, '0'),
      ].join('-');
      const r = await fetch('/campo/api/lancamentos', {
        method: 'POST', headers: json, body: JSON.stringify({
          codigo: 'painel-navegador-servico-0001',
          data: dataLocal,
          areaId: chico1.areaId,
          talhaoIds: [chico1.id],
          operacaoId: desbrota.id,
          pessoas: [{ pessoaId: fulano.id, quantidade: 3400 }],
          itens: [],
          aplicadorIds: [],
        }),
      });
      return r.status;
    } finally {
      await fetch('/campo/api/sair', { method: 'POST', headers: json, body: '{}' });
    }
  });
  igual(statusEnvio, 200, 'envio da desbrota pelo celular');

  // Aprova no painel sem calda (botão "Aprovar serviço").
  await pa.goto(PAINEL + '/?aba=aprovacoes');
  const cartaoDesbrota = pa.locator('article.cc-campo-card', { hasText: 'Desbrota' }).first();
  verdade(await cartaoDesbrota.locator('text=Sem produto').count() >= 1, 'sem selo Sem produto');
  igual(await cartaoDesbrota.locator('input[name=taxa]').count(), 0, 'mostrou campo de calda para serviço sem produto');
  await Promise.all([pa.waitForNavigation(), cartaoDesbrota.locator('button:has-text("Aprovar serviço")').click()]);
  verdade(/Servi%C3%A7o|Serviço/.test(pa.url()) || /ok=/.test(pa.url()), decodeURIComponent(pa.url()));

  // Aba Serviços mostra filtros, andamento por talhão (40%) e CSV com ";".
  await pa.goto(PAINEL + '/?aba=servicos');
  await pa.waitForSelector('h1:has-text("Serviços da Fazenda")');
  await pa.selectOption('#srv_categoria', 'Tratos culturais');
  await Promise.all([pa.waitForNavigation(), pa.click('#form-filtro-servicos button[type=submit]')]);
  const corpoServ = await pa.innerText('.cc-main');
  verdade(corpoServ.includes('3.400 de 8.400 plantas, 40%'), 'sem barra de 40%: ' + corpoServ.slice(0, 400));

  const hrefCsv = await pa.locator('a:has-text("Salvar cópia (CSV)")').getAttribute('href');
  verdade(hrefCsv && hrefCsv.startsWith('/exportar/servicos.csv'), 'link CSV inválido: ' + hrefCsv);
  const csvTexto = await pa.evaluate(async (url) => (await fetch(url)).text(), hrefCsv);
  verdade(csvTexto.includes('Dia;Serviço;Categoria;'), 'CSV sem separador ;');
  verdade(csvTexto.includes('3.400'), 'CSV sem total brasileiro 3.400');
  await foto(pa, 'painel-servicos');
});

await caso('cadastros B4: cadastra tipo de serviço sem produto e desativa/reativa', async () => {
  await pa.goto(PAINEL + '/?aba=cadastros');
  await pa.fill('#c_op_desc', 'Desbrota Teste');
  await pa.selectOption('#c_op_categoria', 'Tratos culturais');
  await pa.uncheck('#c_op_usa_insumo');
  await pa.selectOption('#c_op_equipamento', 'nao');
  await pa.selectOption('#c_op_unidade', 'plantas');
  await Promise.all([pa.waitForNavigation(), pa.click('#form-cadastro-operacao button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));

  const linha = pa.locator('#sec-cad-operacoes tr', { hasText: 'Desbrota Teste' });
  verdade(await linha.count() === 1, 'Desbrota Teste não apareceu na lista');
  verdade((await linha.innerText()).includes('Sem produto'), 'perfil sem produto ausente');
  await Promise.all([pa.waitForNavigation(), linha.locator('button:has-text("Desativar")').click()]);
  verdade((await pa.locator('#sec-cad-operacoes tr', { hasText: 'Desbrota Teste' }).innerText()).includes('Desativado'), 'não desativou');
});

await caso('cadastros B4: cadastra pessoa da equipe sem celular e desativa', async () => {
  await pa.goto(PAINEL + '/?aba=equipe');
  await pa.fill('#pe_nome', 'Beltrano Teste');
  await pa.selectOption('#pe_vinculo', 'diarista');
  await Promise.all([pa.waitForNavigation(), pa.click('#form-nova-pessoa button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));

  const linha = pa.locator('#sec-pessoas-equipe tr', { hasText: 'Beltrano Teste' });
  verdade(await linha.count() === 1, 'Beltrano Teste não apareceu na lista');
  const texto = await linha.innerText();
  verdade(texto.includes('Diarista') && texto.includes('Sem celular'), 'dados errados: ' + texto);
  await Promise.all([pa.waitForNavigation(), linha.locator('button:has-text("Desativar")').click()]);
  verdade((await pa.locator('#sec-pessoas-equipe tr', { hasText: 'Beltrano Teste' }).innerText()).includes('Desativado'), 'não desativou');
});

await caso('cadastros B4: cadastra talhão com quantidade de plantas (pés)', async () => {
  await pa.goto(PAINEL + '/?aba=cadastros');
  await pa.fill('#c_tal_nome', 'Talhão Plantas Teste');
  await pa.fill('#c_tal_ha', '2,5');
  await pa.fill('#c_tal_plantas', '7.500');
  await Promise.all([pa.waitForNavigation(), pa.click('form[action="/acao/cadastro-talhao"] button[type=submit]')]);
  verdade(/ok=/.test(pa.url()), decodeURIComponent(pa.url()));
  verdade(await pa.locator('.cc-cad-item', { hasText: 'Talhão Plantas Teste' }).count() === 1, 'talhão não apareceu');
  verdade((await pa.locator('.cc-cad-item', { hasText: 'Talhão Plantas Teste' }).innerText()).includes('7.500 plantas'), 'plantas não exibidas');
});

console.log('\nPAINEL: celular 360x740 (todas as abas)');

await caso('mobile 360x740: menu abre e nenhuma aba rola para o lado', async () => {
  const ctxMob = await navegador.newContext({ viewport: { width: 360, height: 740 }, deviceScaleFactor: TELAS ? 2 : 1 });
  const mob = await ctxMob.newPage();
  mob.setDefaultTimeout(8000);
  mob.on('pageerror', (e) => errosJs.push('mobile: ' + e.message));
  mob.on('dialog', (d) => { errosJs.push('mobile dialog: ' + d.message()); d.dismiss(); });

  await mob.goto(PAINEL + '/?aba=aplicar');
  await mob.click('#btn-menu-mobile');
  verdade(await mob.locator('#menu-mobile-painel').isVisible(), 'menu mobile não abriu');
  await mob.keyboard.press('Escape');

  const abas = [
    '/?aba=inicio',
    '/?aba=aplicar',
    '/?aba=servicos',
    '/?aba=aprovacoes',
    '/?aba=estoque',
    '/?aba=consumo',
    '/?aba=desperdicio',
    '/?aba=historico',
    '/?aba=cadastros',
    '/?aba=correcoes',
    '/?aba=despesas',
    '/?aba=parametros',
    '/?aba=equipe',
    '/?aba=ajuda',
    '/compras/',
  ];
  const problemas = [];
  for (const rota of abas) {
    await mob.goto(PAINEL + rota);
    await mob.waitForLoadState('domcontentloaded');
    const med = await mob.evaluate(() => ({
      scroll: document.documentElement.scrollWidth,
      inner: window.innerWidth,
      btnBaixos: Array.from(document.querySelectorAll('.cc-main button, .cc-main a.cds--btn'))
        .filter((el) => {
          const r = el.getBoundingClientRect();
          return r.width > 0 && r.height > 0 && r.height < 43.5;
        })
        .map((el) => `${el.textContent.trim().slice(0, 24)}=${Math.round(el.getBoundingClientRect().height)}px`),
    }));
    if (med.scroll > med.inner) {
      problemas.push(`${rota}: scrollWidth=${med.scroll} > innerWidth=${med.inner}`);
    }
    if (med.btnBaixos.length) {
      problemas.push(`${rota}: botões baixos (${med.btnBaixos.join(', ')})`);
    }
    if (TELAS && (rota === '/?aba=inicio' || rota === '/?aba=despesas' || rota === '/?aba=correcoes' || rota === '/?aba=parametros')) {
      await foto(mob, 'mobile-' + rota.split('=')[1]);
    }
  }
  await ctxMob.close();
  igual(problemas, [], 'problemas mobile');
});

await caso('página inicial "Hoje na Fazenda" mostra as 5 seções, serviços da semana e atalho Serviços', async () => {
  await pa.goto(PAINEL + '/');
  await pa.waitForSelector('h1:has-text("Hoje na Fazenda")');
  const html = await pa.innerText('.cc-main');
  const iPend = html.indexOf('1. Pendentes para aprovar');
  const iEst = html.indexOf('2. Estoque baixo');
  const iUlt = html.indexOf('3. Últimas aplicações');
  const iServ = html.indexOf('4. Serviços da semana por talhão');
  const iAta = html.indexOf('5. Atalhos');
  verdade(iPend >= 0 && iPend < iEst && iEst < iUlt && iUlt < iServ && iServ < iAta, 'ordem das 5 seções: ' + [iPend, iEst, iUlt, iServ, iAta].join(','));
  verdade(await pa.locator('a:has-text("Conferir pendentes")').isVisible(), 'sem Conferir pendentes');
  verdade(await pa.locator('.cc-atalhos-grid a:has-text("Nova aplicação")').isVisible(), 'sem atalho Nova aplicação');
  verdade(await pa.locator('.cc-atalhos-grid a:has-text("Serviços")').isVisible(), 'sem atalho Serviços');
  verdade(await pa.locator('.cc-atalhos-grid a:has-text("Despesas")').isVisible(), 'sem atalho Despesas');
  verdade(html.includes('3.400 de 8.400 plantas, 40%'), 'sem andamento da semana no Início');
  await foto(pa, 'painel-inicio');
});

await caso('nome SystemAgro nas 3 telas e selo do cabeçalho em uma linha (1366 e 1280 px)', async () => {
  await pa.setViewportSize({ width: 1366, height: 900 });
  await pa.goto(PAINEL + '/');
  const marcaPainel = (await pa.innerText('header .cds--header__name')).trim();
  igual(marcaPainel, 'SystemAgro', 'marca painel');
  const tituloPainel = await pa.title();
  verdade(tituloPainel.includes('SystemAgro') && !tituloPainel.includes('Caderno de Campo'), tituloPainel);
  const selo1366 = await pa.evaluate(() => {
    const label = document.querySelector('.cc-header-global-status .cds--tag__label');
    if (!label) return { ok: false, motivo: 'selo ausente' };
    const range = document.createRange();
    range.selectNodeContents(label);
    const rects = range.getClientRects();
    const r = label.getBoundingClientRect();
    return {
      ok: rects.length === 1 && r.height <= 32,
      linhas: rects.length,
      altura: r.height,
      texto: label.textContent.trim(),
    };
  });
  verdade(selo1366.ok, 'selo 1366px: ' + JSON.stringify(selo1366));

  await pa.setViewportSize({ width: 1280, height: 800 });
  await pa.waitForTimeout(100);
  const selo1280 = await pa.evaluate(() => {
    const label = document.querySelector('.cc-header-global-status .cds--tag__label');
    if (!label) return { ok: false, motivo: 'selo ausente' };
    const range = document.createRange();
    range.selectNodeContents(label);
    const rects = range.getClientRects();
    const r = label.getBoundingClientRect();
    return {
      ok: rects.length === 1 && r.height <= 32,
      linhas: rects.length,
      altura: r.height,
      texto: label.textContent.trim(),
    };
  });
  verdade(selo1280.ok, 'selo 1280px: ' + JSON.stringify(selo1280));
  await pa.setViewportSize({ width: 1366, height: 900 });

  await pa.goto(PAINEL + '/campo/');
  igual((await pa.innerText('.topo__sistema')).trim(), 'SystemAgro', 'marca celular');
  igual((await pa.innerText('.topo__titulo')).trim(), 'Anotar serviço', 'título celular');
  verdade((await pa.title()).includes('SystemAgro') && !(await pa.title()).includes('Caderno de Campo'), await pa.title());

  await pa.goto(PAINEL + '/campo/aprovacoes');
  verdade((await pa.innerText('.topo__sistema')).includes('SystemAgro'), 'marca aprovações');
  verdade((await pa.title()).includes('SystemAgro') && !(await pa.title()).includes('Caderno de Campo'), await pa.title());
});

await caso('aba Ajuda abre perguntas rápidas e formulário do ajudante', async () => {
  await pa.goto(PAINEL + '/?aba=ajuda');
  await pa.waitForSelector('#form-painel-ajuda');
  await pa.waitForSelector('.cc-help-faq details');
  const temFaq = await pa.locator('.cc-help-faq details').count();
  verdade(temFaq > 0, 'sem perguntas rápidas na aba Ajuda');
  verdade(await pa.locator('#painel-ajuda-pergunta').isVisible(), 'campo de pergunta ausente');
  verdade(await pa.locator('#painel-ajuda-enviar').isVisible(), 'botão enviar ausente');
  verdade(await pa.locator('#painel-ajuda-limpar').isVisible(), 'botão limpar ausente');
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
