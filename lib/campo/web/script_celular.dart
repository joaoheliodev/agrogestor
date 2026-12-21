/// Comportamento da tela do celular: login, formulário, conferência, fila
/// guardada no celular e envio quando houver sinal.
///
/// Todo texto que veio de fora entra na página por `textContent`, nunca por
/// `innerHTML`, para ninguém conseguir injetar código pela observação.
///
/// Pensado para quem se perde: o que foi digitado fica guardado (rascunho)
/// mesmo se fechar a página, o botão Voltar do celular volta de tela em vez
/// de sair, toque duplo não manda duas vezes, e o que não foi aceito pode
/// ser aberto de novo para corrigir.
const scriptCelular = r'''
'use strict';

const CHAVE_FILA = 'campo.fila';
const CHAVE_CADASTRO = 'campo.cadastro';
const CHAVE_USUARIO = 'campo.usuario';
const CHAVE_RASCUNHO = 'campo.rascunho';
const CHAVE_FAQ = 'campo.ajuda.faq';
const OUTRO = '__outro__';
const LIMITE_QTD = 9999999;
const TEMPO_LIMITE_MS = 20000;

const $ = (id) => document.getElementById(id);
let cadastro = lerLocal(CHAVE_CADASTRO, null);
let usuario = null;
let pessoaEscolhida = null;
let enviando = false;
let entrando = false;
let estado = null;
let pronto = null; // lançamento conferido, esperando "Está certo, enviar"
let confirmandoDescarte = null;
let confirmandoTroca = null;
let filtroMeus = 'todos';
let historicoAjuda = [];
let perguntandoAjuda = false;
// O celular pode dizer que tem rede (Wi-Fi da sede, 4G fraco) e mesmo assim
// o pedido não chegar ao servidor. Isto guarda se o último pedido falhou.
let servidorSemResposta = false;

// ---------------- Guardar no celular ----------------

function lerLocal(chave, padrao) {
  try {
    const t = localStorage.getItem(chave);
    return t ? JSON.parse(t) : padrao;
  } catch (e) {
    return padrao;
  }
}

function gravarLocal(chave, valor) {
  try {
    localStorage.setItem(chave, JSON.stringify(valor));
    return true;
  } catch (e) {
    mensagem('A memória do celular está cheia. Envie o que está guardado.', 'erro');
    return false;
  }
}

function fila() {
  const f = lerLocal(CHAVE_FILA, []);
  return Array.isArray(f) ? f : [];
}

function minhaFila() {
  return fila().filter((x) => !usuario || x.usuarioId === usuario.id || x.usuarioId == null);
}

// ---------------- Tela ----------------

function mensagem(texto, tipo) {
  const m = $('mensagem');
  m.textContent = texto;
  m.className = 'mensagem' + (tipo ? ' mensagem--' + tipo : '');
  m.hidden = !texto;
  if (texto) window.scrollTo(0, 0);
}

async function api(metodo, caminho, dados) {
  const controle = typeof AbortController === 'function' ? new AbortController() : null;
  const relogio = controle ? setTimeout(() => controle.abort(), TEMPO_LIMITE_MS) : null;
  const opcoes = { method: metodo, credentials: 'same-origin', headers: {} };
  if (controle) opcoes.signal = controle.signal;
  if (dados !== undefined) {
    opcoes.headers['Content-Type'] = 'application/json';
    opcoes.body = JSON.stringify(dados);
  }
  try {
    let r;
    try {
      r = await fetch(caminho, opcoes);
    } catch (e) {
      marcarRespostaDoServidor(false);
      throw e;
    }
    marcarRespostaDoServidor(true);
    let corpo = null;
    try { corpo = await r.json(); } catch (e) { corpo = null; }
    return { status: r.status, corpo: corpo };
  } finally {
    if (relogio) clearTimeout(relogio);
  }
}

const TELAS = ['tela-entrar', 'tela-nova', 'tela-conferir', 'tela-meus', 'tela-ajuda'];

function mostrarTela(id, semHistorico) {
  if (!TELAS.includes(id)) id = 'tela-nova';
  for (const t of document.querySelectorAll('.tela')) t.hidden = t.id !== id;
  $('menu').hidden = id === 'tela-entrar';
  for (const b of document.querySelectorAll('[data-tela]')) {
    b.classList.toggle('botao--ativo', b.dataset.tela === id);
  }
  if (!semHistorico && id !== 'tela-entrar') {
    const hash = '#' + id.replace('tela-', '');
    if (location.hash !== hash) history.pushState({ tela: id }, '', hash);
  }
  if (id === 'tela-meus') {
    filtroMeus = 'todos';
    desenharMeus();
  } else if (id === 'tela-ajuda') {
    carregarAjuda();
  }
  window.scrollTo(0, 0);
}

// Botão Voltar do celular: volta de tela em vez de sair da página.
function aoVoltar() {
  if (!usuario) return;
  const id = 'tela-' + (location.hash.replace('#', '') || 'nova');
  if (id === 'tela-conferir' && !pronto) {
    mostrarTela('tela-nova', true);
    return;
  }
  mensagem('');
  mostrarTela(id, true);
}

function atualizarAvisos() {
  const n = minhaFila().length;
  $('qtd-fila').textContent = String(n);
  $('aviso-fila').hidden = n === 0;
  $('aviso-offline').hidden = navigator.onLine;
  atualizarSelo();
  const abaMeus = document.querySelector('[data-tela="tela-meus"] .botao--menu__rotulo') ||
    document.querySelector('[data-tela="tela-meus"]');
  if (abaMeus) abaMeus.textContent = n > 0 ? 'Meus (' + n + ')' : 'Meus';
}

function atualizarSelo() {
  const sinal = $('status-sinal');
  if (!sinal) return;
  // A falha só conta enquanto tem coisa esperando para ir: é aí que o
  // trabalhador precisa saber por que não foi.
  const travado = servidorSemResposta && minhaFila().some((x) => !x.erro);
  const online = navigator.onLine && !travado;
  sinal.textContent = online ? 'Com sinal' : 'Sem sinal';
  sinal.classList.toggle('topo__sinal--online', online);
  sinal.classList.toggle('topo__sinal--offline', !online);
}

function marcarRespostaDoServidor(respondeu) {
  if (servidorSemResposta === !respondeu) return;
  servidorSemResposta = !respondeu;
  atualizarSelo();
}

function destacar(idBloco) {
  for (const e of document.querySelectorAll('.com-erro')) e.classList.remove('com-erro');
  const bloco = idBloco && $(idBloco);
  if (bloco) {
    bloco.classList.add('com-erro');
    const campo = bloco.querySelector('input:not([type=checkbox]), select, textarea');
    if (campo && !campo.closest('[hidden]')) {
      try { campo.focus({ preventScroll: true }); } catch (e) { campo.focus(); }
    }
    bloco.scrollIntoView({ block: 'center' });
  }
}

class ErroFormulario extends Error {
  constructor(texto, bloco) {
    super(texto);
    this.bloco = bloco;
  }
}

// ---------------- Entrar ----------------

async function mostrarEntrar(texto) {
  usuario = null;
  mostrarTela('tela-entrar', true);
  $('form-pin').hidden = true;
  $('tentar-de-novo').hidden = true;
  $('nome-usuario').hidden = true;
  const lista = $('lista-pessoas');
  lista.replaceChildren();
  lista.hidden = false;
  if (texto) mensagem(texto, 'erro');
  let r;
  try { r = await api('GET', 'api/pessoas'); } catch (e) {
    mensagem('Sem sinal para entrar. Tente de novo perto da sede.', 'erro');
    $('tentar-de-novo').hidden = false;
    return;
  }
  for (const p of r.corpo || []) {
    if (p.papel !== 'trabalhador') continue;
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'botao botao--grande';
    b.textContent = p.nome;
    b.addEventListener('click', () => escolherPessoa(p));
    lista.appendChild(b);
  }
  if (!lista.children.length) {
    mensagem('Nenhum trabalhador cadastrado. Peça ao administrador.', 'erro');
  }
}

function definirVisibilidadeSegredo(idCampo, idBotao, mostrar) {
  const campo = $(idCampo);
  const botao = $(idBotao);
  if (!campo || !botao) return;
  campo.type = mostrar ? 'text' : 'password';
  botao.textContent = mostrar ? 'Esconder' : 'Mostrar';
  botao.setAttribute('aria-pressed', mostrar ? 'true' : 'false');
}

function escolherPessoa(p) {
  pessoaEscolhida = p;
  mensagem('');
  $('pessoa-escolhida').textContent = p.nome;
  $('lista-pessoas').hidden = true;
  $('form-pin').hidden = false;
  $('pin').value = '';
  definirVisibilidadeSegredo('pin', 'mostrar-pin', false);
  $('pin').focus();
}

async function entrar(evento) {
  evento.preventDefault();
  if (entrando) return;
  const pin = $('pin').value.trim();
  if (!/^[0-9]{6}$/.test(pin)) {
    mensagem('O PIN tem 6 números. Confira e digite de novo.', 'erro');
    $('pin').focus();
    return;
  }
  entrando = true;
  $('botao-entrar').disabled = true;
  try {
    const r = await api('POST', 'api/entrar', { usuarioId: pessoaEscolhida.id, segredo: pin });
    if (r.status !== 200) {
      $('pin').value = '';
      mensagem((r.corpo && r.corpo.erro) || 'Não deu para entrar.', 'erro');
      return;
    }
    gravarLocal(CHAVE_USUARIO, r.corpo);
    definirVisibilidadeSegredo('pin', 'mostrar-pin', false);
    mensagem('');
    await iniciarLogado(r.corpo);
  } catch (e) {
    mensagem('Sem sinal para entrar. Tente de novo perto da sede.', 'erro');
  } finally {
    entrando = false;
    $('botao-entrar').disabled = false;
  }
}

async function sair() {
  if (minhaFila().length) {
    mensagem('Ainda há lançamentos guardados no celular. Envie antes de sair.', 'erro');
    return;
  }
  try { await api('POST', 'api/sair', {}); } catch (e) { /* sem sinal */ }
  localStorage.removeItem(CHAVE_USUARIO);
  definirVisibilidadeSegredo('pin', 'mostrar-pin', false);
  mostrarEntrar();
}

// ---------------- Listas do cadastro ----------------

async function carregarCadastro() {
  try {
    const r = await api('GET', 'api/cadastro');
    if (r.status === 200 && r.corpo) {
      cadastro = r.corpo;
      gravarLocal(CHAVE_CADASTRO, cadastro);
    }
  } catch (e) { /* sem sinal: usa o guardado */ }
}

function lista(nome) {
  return (cadastro && Array.isArray(cadastro[nome])) ? cadastro[nome] : [];
}

function acharPorId(nome, id) {
  return lista(nome).find((x) => String(x.id) === String(id)) || null;
}

function nomeDe(nome, id) {
  const achado = acharPorId(nome, id);
  return achado ? achado.nome : '(não está mais na lista)';
}

function opcao(select, valor, texto) {
  const o = document.createElement('option');
  o.value = valor;
  o.textContent = texto;
  select.appendChild(o);
}

function dataIsoLocal(d) {
  return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' +
    String(d.getDate()).padStart(2, '0');
}

function hoje() {
  return dataIsoLocal(new Date());
}

function ontem() {
  const d = new Date();
  d.setDate(d.getDate() - 1);
  return dataIsoLocal(d);
}

function atualizarAtalhosData() {
  const v = $('data').value;
  $('data-hoje').classList.toggle('botao--atalho-ativo', v === hoje());
  $('data-ontem').classList.toggle('botao--atalho-ativo', v === ontem());
}

function escolherDataRapida(valor) {
  if (!estado) return;
  estado.data = valor;
  $('data').value = valor;
  atualizarAtalhosData();
  salvarRascunho();
}

function formatarNumero(n, casas) {
  return Number(n).toLocaleString('pt-BR', { maximumFractionDigits: casas ?? 2 });
}

// Aceita "1,5", "1.5", "1.000,5" e " 2 ". Devolve null se vazio e NaN se
// não for número.
function numero(texto) {
  let t = String(texto ?? '').trim().replace(/\s/g, '');
  if (t === '') return null;
  if (t.includes(',') && t.includes('.')) t = t.replace(/\./g, '').replace(',', '.');
  else t = t.replace(',', '.');
  if (!/^[0-9]*\.?[0-9]+$|^[0-9]+\.$/.test(t)) return NaN;
  return Number(t);
}

// ---------------- Rascunho (o que está sendo anotado) ----------------

function estadoVazio() {
  return {
    usuarioId: usuario ? usuario.id : null,
    data: hoje(),
    area: '', areaOutro: '',
    talhoes: [], talhaoOutroMarcado: false, talhaoOutro: '',
    operacao: '', operacaoOutro: '',
    aplicadores: [], aplicadorOutroMarcado: false, aplicadorOutro: '',
    pessoas: usuario ? [usuario.id] : [], pessoaOutroMarcado: false, pessoaOutro: '',
    produtos: [{ insumo: '', nome: '', qtd: '', unidade: '' }],
    tanques: '', choveu: 'nao', horas: '', observacao: '',
  };
}

function atualizarProgressoFormulario() {
  const el = $('progresso-form');
  if (!el || !estado) return;
  const ondeOk = estado.area === OUTRO
    ? Boolean(estado.areaOutro.trim() && estado.talhaoOutro.trim())
    : Boolean(estado.area && (estado.talhoes.length > 0 || (estado.talhaoOutroMarcado && estado.talhaoOutro.trim())));
  const trabalhoOk = estado.operacao === OUTRO
    ? Boolean(estado.operacaoOutro.trim())
    : Boolean(estado.operacao);
  const equipOk = estado.aplicadores.length > 0 ||
    (estado.aplicadorOutroMarcado && Boolean(estado.aplicadorOutro.trim()));
  const produtosOk = estado.produtos.length > 0 && estado.produtos.every((p) => {
    const temNome = p.insumo === OUTRO ? Boolean(p.nome.trim()) : Boolean(p.insumo);
    const q = numero(p.qtd);
    return temNome && q !== null && !Number.isNaN(q) && q > 0;
  });

  const etapas = [
    ['bloco-onde', ondeOk],
    ['bloco-trabalho', trabalhoOk],
    ['bloco-equipamentos', equipOk],
    ['bloco-produtos', produtosOk],
  ];
  let prontas = 0;
  for (const [id, ok] of etapas) {
    const bloco = $(id);
    if (bloco) bloco.classList.toggle('grupo--pronto', ok);
    if (ok) prontas++;
  }
  const faltam = etapas.length - prontas;
  el.classList.toggle('progresso-form--ok', faltam === 0);
  const texto = faltam === 0
    ? 'Tudo preenchido! Toque em "Conferir antes de enviar".'
    : 'Faltam ' + faltam + ' de ' + etapas.length + ' partes obrigatórias.';
  // Só troca quando muda: a frase é lida em voz alta (aria-live) e não deve
  // repetir a cada letra digitada.
  if (el.textContent !== texto) el.textContent = texto;
  atualizarPlacaFormulario();
}

function atualizarPlacaFormulario() {
  const titulo = $('placa-form-servico');
  const local = $('placa-form-local');
  if (!titulo || !local || !estado) return;
  let servico = 'Anotar serviço';
  if (estado.operacao === OUTRO) {
    servico = estado.operacaoOutro.trim() || 'Outro serviço';
  } else if (estado.operacao) {
    servico = nomeDe('operacoes', Number(estado.operacao)) || 'Anotar serviço';
  }
  const partesLocal = [];
  if (estado.area === OUTRO) {
    if (estado.areaOutro.trim()) partesLocal.push(estado.areaOutro.trim());
    if (estado.talhaoOutro.trim()) partesLocal.push(estado.talhaoOutro.trim());
  } else if (estado.area) {
    const areaNome = nomeDe('areas', Number(estado.area));
    if (areaNome) partesLocal.push(areaNome);
    const tals = (estado.talhoes || []).map((id) => nomeDe('talhoes', Number(id))).filter(Boolean);
    if (estado.talhaoOutroMarcado && estado.talhaoOutro.trim()) tals.push(estado.talhaoOutro.trim());
    if (tals.length) partesLocal.push(tals.join(', '));
  }
  const textoLocal = partesLocal.length ? partesLocal.join(' · ') : 'Escolha a área e o talhão';
  if (titulo.textContent !== servico) titulo.textContent = servico;
  if (local.textContent !== textoLocal) local.textContent = textoLocal;
}

function salvarRascunho() {
  if (estado) gravarLocal(CHAVE_RASCUNHO, estado);
  atualizarProgressoFormulario();
}

function rascunhoTemConteudo(e) {
  if (!e) return false;
  return Boolean(e.area || e.talhoes.length || e.operacao || e.aplicadores.length ||
    e.produtos.some((p) => p.insumo || p.qtd) || e.tanques || e.observacao);
}

function montarFormulario(novo) {
  if (!cadastro) {
    mensagem('Abra esta tela uma vez com sinal para baixar as listas.', 'erro');
    cadastro = { areas: [], talhoes: [], operacoes: [], aplicadores: [], insumos: [], trabalhadores: [], unidades: ['L', 'mL', 'kg', 'g'] };
  }
  const guardado = novo ? null : lerLocal(CHAVE_RASCUNHO, null);
  estado = (guardado && guardado.usuarioId === usuario.id && Array.isArray(guardado.produtos))
    ? Object.assign(estadoVazio(), guardado)
    : estadoVazio();
  if (!estado.produtos.length) estado.produtos.push({ insumo: '', nome: '', qtd: '', unidade: '' });
  if (!estado.pessoas.includes(usuario.id)) estado.pessoas.unshift(usuario.id);
  $('aviso-rascunho').hidden = !rascunhoTemConteudo(guardado && guardado.usuarioId === usuario.id ? guardado : null);
  for (const e of document.querySelectorAll('.com-erro')) e.classList.remove('com-erro');

  $('data').value = estado.data;
  $('data').max = hoje();
  $('data').min = '2000-01-01';
  atualizarAtalhosData();
  montarAreas();
  montarOperacoes();
  montarMarcar('lista-aplicadores', lista('aplicadores'), 'aplicadores',
    'aplicadorOutroMarcado', 'campo-aplicador-outro', 'aplicador-outro', 'aplicadorOutro',
    'Outro equipamento (não está na lista)', descreverAplicador);
  montarPessoas();
  desenharProdutos();
  $('tanques').value = estado.tanques;
  $('choveu').value = estado.choveu === 'sim' ? 'sim' : 'nao';
  $('horas-chuva').value = estado.horas;
  $('campo-horas').hidden = estado.choveu !== 'sim';
  atualizarDicaChuva();
  $('observacao').value = estado.observacao;
  atualizarProgressoFormulario();
}

function descreverAplicador(a) {
  const extras = [];
  if (a.capacidadeLitros != null) extras.push(formatarNumero(a.capacidadeLitros, 1) + ' L');
  if (a.capacidadeKg != null) extras.push(formatarNumero(a.capacidadeKg, 1) + ' kg');
  return a.nome + (extras.length ? ' (máx. ' + extras.join(' / ') + ')' : '');
}

// Área: escolhe a área e só os talhões dela aparecem.
function montarAreas() {
  const select = $('area');
  select.replaceChildren();
  const areas = lista('areas');
  opcao(select, '', areas.length ? 'Escolha a área' : 'Nenhuma área na lista');
  for (const a of areas) opcao(select, String(a.id), a.nome);
  opcao(select, OUTRO, 'Outra área (não está na lista)');
  if (estado.area && estado.area !== OUTRO && !acharPorId('areas', estado.area)) estado.area = '';
  if (!estado.area && areas.length === 1) estado.area = String(areas[0].id);
  select.value = estado.area;
  $('area-outro').value = estado.areaOutro;
  desenharTalhoes();
}

function talhoesDaArea() {
  if (!estado.area || estado.area === OUTRO) return [];
  return lista('talhoes').filter((t) => String(t.areaId) === String(estado.area));
}

function trocarArea() {
  if (!estado) return;
  const nova = $('area').value;
  if (nova === estado.area) return;
  estado.area = nova;
  // Talhões de outra área não valem mais: some com eles para não ir junto.
  const daArea = new Set(talhoesDaArea().map((t) => t.id));
  estado.talhoes = estado.talhoes.filter((id) => daArea.has(id));
  if (nova === OUTRO) estado.talhaoOutroMarcado = true;
  salvarRascunho();
  desenharTalhoes();
}

function desenharTalhoes() {
  const caixa = $('lista-talhoes');
  caixa.replaceChildren();
  const areaOutra = estado.area === OUTRO;
  $('campo-area-outro').hidden = !areaOutra;
  $('cabecalho-talhoes').hidden = !estado.area;
  if (!estado.area) {
    avisoVazio(caixa, 'Escolha a área acima para ver os talhões dela.');
    $('campo-talhao-outro').hidden = true;
    $('marcar-area').hidden = true;
    atualizarResumoTalhoes();
    return;
  }
  const visiveis = talhoesDaArea();
  if (areaOutra) {
    avisoVazio(caixa, 'Área fora da lista: escreva o nome do talhão abaixo.');
  } else if (!visiveis.length) {
    avisoVazio(caixa, 'Esta área ainda não tem talhão na lista. Use "Outro talhão".');
  }
  for (const t of visiveis) {
    caixa.appendChild(caixaDeMarcar('talhao', t.id,
      t.nome + ' (' + formatarNumero(t.hectares, 2) + ' ha)',
      estado.talhoes.includes(t.id),
      (marcado) => {
        estado.talhoes = estado.talhoes.filter((x) => x !== t.id);
        if (marcado) estado.talhoes.push(t.id);
        salvarRascunho();
        atualizarBotaoMarcarArea();
        atualizarResumoTalhoes();
      }));
  }
  if (areaOutra) {
    estado.talhaoOutroMarcado = true;
    $('campo-talhao-outro').hidden = false;
  } else {
    caixa.appendChild(caixaDeMarcar('talhao-outro', OUTRO, 'Outro talhão (não está na lista)',
      estado.talhaoOutroMarcado, (marcado) => {
        estado.talhaoOutroMarcado = marcado;
        $('campo-talhao-outro').hidden = !marcado;
        salvarRascunho();
        if (marcado) $('talhao-outro').focus();
      }, true));
    $('campo-talhao-outro').hidden = !estado.talhaoOutroMarcado;
  }
  $('talhao-outro').value = estado.talhaoOutro;
  atualizarBotaoMarcarArea();
  atualizarResumoTalhoes();
}

function caixaDeMarcar(nome, valor, texto, marcado, aoMudar, ehOutro) {
  const l = document.createElement('label');
  l.className = 'marcar' + (ehOutro ? ' marcar--outro' : '');
  const c = document.createElement('input');
  c.type = 'checkbox';
  c.name = nome;
  c.value = String(valor);
  c.checked = Boolean(marcado);
  c.addEventListener('change', () => aoMudar(c.checked));
  const s = document.createElement('span');
  s.textContent = texto;
  l.append(c, s);
  return l;
}

function atualizarBotaoMarcarArea() {
  const visiveis = talhoesDaArea();
  const botao = $('marcar-area');
  if (visiveis.length < 2) { botao.hidden = true; return; }
  const todos = visiveis.every((t) => estado.talhoes.includes(t.id));
  botao.textContent = todos ? 'Desmarcar todos' : 'Marcar todos';
  botao.hidden = false;
}

function alternarMarcarArea() {
  const visiveis = talhoesDaArea();
  const todos = visiveis.every((t) => estado.talhoes.includes(t.id));
  estado.talhoes = todos ? [] : visiveis.map((t) => t.id);
  salvarRascunho();
  desenharTalhoes();
}

const ROTULO_UNIDADE = {
  L: 'Litros (L)',
  mL: 'Mililitros (mL)',
  kg: 'Quilos (kg)',
  g: 'Gramas (g)',
};

// Acima disto por hectare o celular pede para conferir: a dica do produto fica
// laranja e a tela de conferir avisa. Defensivo fica em poucos litros ou
// quilos por hectare (50 já é muito e pega quem escolheu kg em vez de g).
// Adubo e corretivo sólidos passam fácil de 100 kg/ha: para eles o aviso só
// vem acima de 1.000 kg/ha (vírgula esquecida).
const ALERTA_POR_HA = 50;
const ALERTA_POR_HA_ADUBO_SOLIDO = 1000;
const PALAVRAS_DE_ADUBO = /fertiliz|adubo|corretiv|calcario|gesso|ureia|npk|esterco|composto|potassio|fosfato/;

function semAcento(texto) {
  return String(texto || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
}

function limitePorHa(insumoId, nomeOutro, unidade) {
  if (unidade !== 'kg' && unidade !== 'g') return ALERTA_POR_HA;
  const ins = insumoId && insumoId !== OUTRO ? acharPorId('insumos', insumoId) : null;
  const texto = semAcento(ins ? (ins.tipo || '') + ' ' + (ins.nome || '') : nomeOutro);
  return PALAVRAS_DE_ADUBO.test(texto) ? ALERTA_POR_HA_ADUBO_SOLIDO : ALERTA_POR_HA;
}

function areaTalhoesMarcados() {
  return talhoesDaArea()
    .filter((t) => estado && estado.talhoes.includes(t.id))
    .reduce((s, t) => s + Number(t.hectares || 0), 0);
}

function atualizarPreviasDose() {
  const ha = areaTalhoesMarcados();
  for (const card of document.querySelectorAll('#lista-produtos .produto')) {
    const dica = card.querySelector('.produto__dica-dose');
    if (!dica) continue;
    const qtd = numero(card.querySelector('.produto__qtd').value);
    const unidade = card.querySelector('.produto__unidade').value || 'L';
    const limite = limitePorHa(card.querySelector('.produto__insumo').value,
      card.querySelector('.produto__nome-outro').value, unidade);
    if (!(ha > 0) || qtd === null || Number.isNaN(qtd) || !(qtd > 0)) {
      dica.hidden = true;
      dica.classList.remove('produto__dica-dose--alerta');
      dica.textContent = '';
      continue;
    }
    const base = (unidade === 'mL' || unidade === 'g') ? qtd / 1000 : qtd;
    const porHa = base / ha;
    const liquido = unidade === 'L' || unidade === 'mL';
    const sigla = liquido ? 'L' : 'kg';
    dica.hidden = false;
    if (porHa > limite) {
      dica.classList.add('produto__dica-dose--alerta');
      dica.textContent = 'Atenção: dá ' + formatarNumero(porHa, 2) + ' ' + sigla +
        ' por hectare. Confira a vírgula e se a medida é ' +
        (liquido ? 'Litros ou Mililitros.' : 'Quilos ou Gramas.');
    } else {
      dica.classList.remove('produto__dica-dose--alerta');
      dica.textContent = 'Nos talhões marcados (' + formatarNumero(ha, 2) +
        ' ha): dá ' + formatarNumero(porHa, 2) + ' ' + sigla + ' por hectare.';
    }
  }
}

function atualizarResumoTalhoes() {
  const resumo = $('resumo-talhoes');
  const marcados = talhoesDaArea().filter((t) => estado.talhoes.includes(t.id));
  if (!marcados.length) {
    resumo.hidden = true;
    atualizarPreviasDose();
    return;
  }
  const ha = marcados.reduce((s, t) => s + Number(t.hectares || 0), 0);
  resumo.textContent = marcados.length + ' talhão(ões) marcado(s), ' + formatarNumero(ha, 2) + ' ha no total';
  resumo.hidden = false;
  atualizarPreviasDose();
}

function avisoVazio(pai, texto) {
  const p = document.createElement('p');
  p.className = 'aviso-vazio';
  p.textContent = texto;
  pai.appendChild(p);
}

function montarOperacoes() {
  const select = $('operacao');
  select.replaceChildren();
  const ops = lista('operacoes');
  opcao(select, '', 'Escolha o trabalho');
  for (const o of ops) opcao(select, String(o.id), o.nome);
  opcao(select, OUTRO, 'Outro trabalho (não está na lista)');
  if (estado.operacao && estado.operacao !== OUTRO && !acharPorId('operacoes', estado.operacao)) estado.operacao = '';
  select.value = estado.operacao;
  $('operacao-outro').value = estado.operacaoOutro;
  $('campo-operacao-outro').hidden = estado.operacao !== OUTRO;
}

// Lista de marcar com "Outro" no fim (equipamentos e pessoas).
function montarMarcar(idLista, itens, chave, chaveOutro, idCampoOutro, idEntradaOutro, chaveTexto, textoOutro, descrever) {
  const caixa = $(idLista);
  caixa.replaceChildren();
  const validos = new Set(itens.map((i) => i.id));
  estado[chave] = estado[chave].filter((id) => validos.has(id) || (usuario && id === usuario.id));
  if (!itens.length) avisoVazio(caixa, 'Nada na lista ainda. Use "Outro".');
  for (const i of itens) {
    const ehVoce = chave === 'pessoas' && usuario && i.id === usuario.id;
    const caixaItem = caixaDeMarcar(chave, i.id, ehVoce ? i.nome + ' (você)' : descrever(i),
      estado[chave].includes(i.id), (marcado) => {
        estado[chave] = estado[chave].filter((x) => x !== i.id);
        if (marcado || ehVoce) estado[chave].push(i.id);
        salvarRascunho();
      });
    if (ehVoce) {
      const c = caixaItem.querySelector('input');
      c.checked = true;
      c.disabled = true;
    }
    caixa.appendChild(caixaItem);
  }
  caixa.appendChild(caixaDeMarcar(chave + '-outro', OUTRO, textoOutro, estado[chaveOutro], (marcado) => {
    estado[chaveOutro] = marcado;
    $(idCampoOutro).hidden = !marcado;
    salvarRascunho();
    if (marcado) $(idEntradaOutro).focus();
  }, true));
  $(idCampoOutro).hidden = !estado[chaveOutro];
  $(idEntradaOutro).value = estado[chaveTexto];
}

function montarPessoas() {
  const pessoas = lista('trabalhadores').slice();
  if (usuario && !pessoas.some((p) => p.id === usuario.id)) pessoas.unshift({ id: usuario.id, nome: usuario.nome });
  pessoas.sort((a, b) => (a.id === usuario.id ? -1 : b.id === usuario.id ? 1 : a.nome.localeCompare(b.nome)));
  montarMarcar('lista-pessoas-aplicaram', pessoas, 'pessoas', 'pessoaOutroMarcado',
    'campo-pessoa-outro', 'pessoa-outro', 'pessoaOutro', 'Outra pessoa (não está na lista)',
    (p) => p.nome);
}

function desenharProdutos() {
  const caixa = $('lista-produtos');
  caixa.replaceChildren();
  estado.produtos.forEach((p, indice) => caixa.appendChild(linhaProduto(p, indice)));
  atualizarPreviasDose();
}

function linhaProduto(p, indice) {
  const no = $('modelo-produto').content.firstElementChild.cloneNode(true);
  no.dataset.indice = String(indice);
  const insumo = no.querySelector('.produto__insumo');
  opcao(insumo, '', 'Escolha o produto');
  for (const i of lista('insumos')) opcao(insumo, String(i.id), i.nome);
  opcao(insumo, OUTRO, 'Outro produto (não está na lista)');
  if (p.insumo && p.insumo !== OUTRO && !acharPorId('insumos', p.insumo)) p.insumo = '';
  insumo.value = p.insumo;
  const caixaOutro = no.querySelector('.produto__outro');
  caixaOutro.hidden = p.insumo !== OUTRO;
  const nome = no.querySelector('.produto__nome-outro');
  nome.value = p.nome;
  const qtd = no.querySelector('.produto__qtd');
  qtd.value = p.qtd;
  const unidade = no.querySelector('.produto__unidade');
  for (const u of (cadastro.unidades || ['L', 'mL', 'kg', 'g'])) opcao(unidade, u, ROTULO_UNIDADE[u] || u);
  if (!p.unidade) p.unidade = unidade.options[0] ? unidade.options[0].value : 'L';
  unidade.value = p.unidade;

  insumo.addEventListener('change', () => {
    p.insumo = insumo.value;
    caixaOutro.hidden = p.insumo !== OUTRO;
    if (p.insumo === OUTRO) nome.focus();
    salvarRascunho();
    atualizarPreviasDose(); // o limite do aviso depende do produto (adubo ou não)
  });
  nome.addEventListener('input', () => {
    p.nome = nome.value;
    salvarRascunho();
    atualizarPreviasDose();
  });
  qtd.addEventListener('input', () => {
    p.qtd = qtd.value;
    salvarRascunho();
    atualizarPreviasDose();
  });
  unidade.addEventListener('change', () => {
    p.unidade = unidade.value;
    salvarRascunho();
    atualizarPreviasDose();
  });
  no.querySelector('.produto__remover').addEventListener('click', () => {
    if (estado.produtos.length <= 1) return;
    estado.produtos.splice(estado.produtos.indexOf(p), 1);
    salvarRascunho();
    desenharProdutos();
  });
  return no;
}

function adicionarProduto() {
  if (estado.produtos.length >= 20) {
    mensagem('No máximo 20 produtos por aplicação.', 'erro');
    return;
  }
  estado.produtos.push({ insumo: '', nome: '', qtd: '', unidade: '' });
  salvarRascunho();
  desenharProdutos();
  const ultimo = $('lista-produtos').lastElementChild;
  if (ultimo) ultimo.querySelector('select').focus();
}

// Campos simples: cada digitação vai para o rascunho.
function ligarCampo(id, chave, evento) {
  $(id).addEventListener(evento || 'input', () => {
    if (!estado) return;
    estado[chave] = $(id).value;
    salvarRascunho();
  });
}

// ---------------- Conferir e montar o envio ----------------

function codigoNovo() {
  if (window.crypto && crypto.randomUUID) return crypto.randomUUID();
  const b = new Uint8Array(16);
  crypto.getRandomValues(b);
  return Array.from(b, (x) => x.toString(16).padStart(2, '0')).join('');
}

function textoOutro(texto, rotulo, bloco) {
  const t = String(texto || '').trim();
  if (!t) throw new ErroFormulario('Escreva ' + rotulo + ' (você marcou "Outro").', bloco);
  if (t.length > 120) throw new ErroFormulario('Escreva ' + rotulo + ' com até 120 letras.', bloco);
  return t;
}

// Lê o rascunho e devolve o lançamento pronto para enviar, ou lança
// ErroFormulario dizendo o que falta e onde.
function montarLancamento() {
  const e = estado;
  const d = { usuarioId: usuario.id };
  if (!/^\d{4}-\d{2}-\d{2}$/.test(e.data || '')) throw new ErroFormulario('Escolha o dia da aplicação.', 'bloco-data');
  if (e.data > hoje()) throw new ErroFormulario('O dia da aplicação não pode ser depois de hoje.', 'bloco-data');
  if (e.data < '2000-01-01') throw new ErroFormulario('Confira o ano do dia da aplicação.', 'bloco-data');
  d.data = e.data;

  if (!e.area) throw new ErroFormulario('Escolha a área onde aplicou.', 'bloco-onde');
  if (e.area === OUTRO) {
    d.areaOutro = textoOutro(e.areaOutro, 'o nome da área', 'bloco-onde');
    d.talhaoIds = [];
    d.talhaoOutro = textoOutro(e.talhaoOutro, 'o nome do talhão', 'bloco-onde');
  } else {
    d.areaId = Number(e.area);
    const daArea = new Set(talhoesDaArea().map((t) => t.id));
    d.talhaoIds = e.talhoes.filter((id) => daArea.has(id));
    if (e.talhaoOutroMarcado) d.talhaoOutro = textoOutro(e.talhaoOutro, 'o nome do talhão', 'bloco-onde');
    if (!d.talhaoIds.length && !d.talhaoOutro) {
      throw new ErroFormulario('Marque pelo menos um talhão (ou "Outro talhão").', 'bloco-onde');
    }
  }

  if (!e.operacao) throw new ErroFormulario('Escolha o trabalho feito.', 'bloco-trabalho');
  if (e.operacao === OUTRO) d.operacaoOutro = textoOutro(e.operacaoOutro, 'qual foi o trabalho', 'bloco-trabalho');
  else d.operacaoId = Number(e.operacao);

  d.aplicadorIds = e.aplicadores.filter((id) => acharPorId('aplicadores', id));
  if (e.aplicadorOutroMarcado) d.aplicadorOutro = textoOutro(e.aplicadorOutro, 'qual equipamento', 'bloco-equipamentos');
  if (!d.aplicadorIds.length && !d.aplicadorOutro) {
    throw new ErroFormulario('Marque pelo menos um equipamento (ou "Outro equipamento").', 'bloco-equipamentos');
  }

  d.trabalhadorIds = Array.from(new Set([usuario.id, ...e.pessoas]));
  if (e.pessoaOutroMarcado) d.trabalhadorOutro = textoOutro(e.pessoaOutro, 'o nome de quem mais aplicou', 'bloco-pessoas');

  d.itens = [];
  const vistos = new Set();
  e.produtos.forEach((p, i) => {
    const n = e.produtos.length > 1 ? ' (produto ' + (i + 1) + ')' : '';
    if (!p.insumo) throw new ErroFormulario('Escolha o produto' + n + '.', 'bloco-produtos');
    const qtd = numero(p.qtd);
    if (qtd === null) throw new ErroFormulario('Diga quanto gastou' + n + '.', 'bloco-produtos');
    if (Number.isNaN(qtd)) throw new ErroFormulario('"' + p.qtd + '" não é um número' + n + '. Use só números e vírgula, ex.: 1,5', 'bloco-produtos');
    if (!(qtd > 0)) throw new ErroFormulario('A quantidade gasta precisa ser maior que zero' + n + '.', 'bloco-produtos');
    if (qtd > LIMITE_QTD) throw new ErroFormulario('Quantidade grande demais' + n + '. Confira.', 'bloco-produtos');
    const item = { quantidade: qtd, unidade: p.unidade || 'L' };
    let chave;
    if (p.insumo === OUTRO) {
      const nome = String(p.nome || '').trim();
      if (!nome) throw new ErroFormulario('Escreva o nome do produto' + n + ' (você marcou "Outro").', 'bloco-produtos');
      if (nome.length > 80) throw new ErroFormulario('Nome do produto com até 80 letras' + n + '.', 'bloco-produtos');
      item.produtoOutro = nome;
      chave = 'outro:' + nome.toLowerCase();
    } else {
      item.insumoId = Number(p.insumo);
      chave = 'id:' + p.insumo;
    }
    if (vistos.has(chave)) {
      throw new ErroFormulario('O mesmo produto está duas vezes. Some as quantidades numa linha só.', 'bloco-produtos');
    }
    vistos.add(chave);
    d.itens.push(item);
  });

  const tanques = numero(e.tanques);
  if (tanques !== null) {
    if (Number.isNaN(tanques) || !(tanques > 0)) throw new ErroFormulario('Bombas ou tanques: use um número maior que zero, ou deixe em branco.', 'bloco-tanques');
    if (tanques > 999999) throw new ErroFormulario('Número de tanques grande demais. Confira.', 'bloco-tanques');
    d.tanques = tanques;
  }
  if (e.choveu === 'sim') {
    const horas = numero(e.horas);
    if (horas !== null && (Number.isNaN(horas) || horas < 0 || horas > 9999)) {
      throw new ErroFormulario('Horas até a chuva: use um número, ex.: 2,5', 'campo-horas');
    }
    d.horasAteChuva = horas ?? 0;
  }
  const obs = String(e.observacao || '').trim();
  if (obs) d.observacao = obs.slice(0, 255);
  return d;
}

// Avisos que não impedem o envio, só pedem atenção.
function avisosDoLancamento(d) {
  const avisos = [];
  const dias = (new Date(hoje()) - new Date(d.data)) / 86400000;
  if (dias > 30) avisos.push('O dia da aplicação é de mais de um mês atrás. Está certo?');
  const ha = d.talhaoIds.reduce((s, id) => s + Number((acharPorId('talhoes', id) || {}).hectares || 0), 0);
  if (ha > 0) {
    for (const i of d.itens) {
      const base = (i.unidade === 'mL' || i.unidade === 'g') ? i.quantidade / 1000 : i.quantidade;
      const porHa = base / ha;
      if (porHa > limitePorHa(i.insumoId, i.produtoOutro, i.unidade)) {
        avisos.push('Deu ' + formatarNumero(porHa, 1) + ' ' + ((i.unidade === 'L' || i.unidade === 'mL') ? 'L' : 'kg') +
          ' por hectare de ' + nomeProduto(i) + '. Parece muito: confira a vírgula e a medida (L, mL, kg, g).');
      }
    }
  }
  if (d.tanques && d.tanques > 500) avisos.push('Mais de 500 tanques? Confira o número.');
  const foraDaLista = [d.areaOutro, d.talhaoOutro, d.operacaoOutro, d.aplicadorOutro]
    .concat(d.itens.map((i) => i.produtoOutro)).filter(Boolean);
  if (foraDaLista.length) {
    avisos.push('Vai como "Outro" (o administrador confere): ' + foraDaLista.join(', ') + '.');
  }
  return avisos;
}

function nomeProduto(i) {
  return i.insumoId ? nomeDe('insumos', i.insumoId) : i.produtoOutro + ' (outro)';
}

function linhaResumo(dl, rotulo, valor) {
  const dt = document.createElement('dt');
  dt.textContent = rotulo;
  const dd = document.createElement('dd');
  dd.textContent = valor;
  dl.append(dt, dd);
}

function descreverLancamento(d) {
  const linhas = [];
  linhas.push(['Dia', d.data.split('-').reverse().join('/')]);
  linhas.push(['Área', d.areaId ? nomeDe('areas', d.areaId) : d.areaOutro + ' (outra)']);
  const talhoes = (d.talhaoIds || []).map((id) => nomeDe('talhoes', id));
  if (d.talhaoOutro) talhoes.push(d.talhaoOutro + ' (outro)');
  linhas.push(['Talhões', talhoes.join(', ')]);
  linhas.push(['Trabalho', d.operacaoId ? nomeDe('operacoes', d.operacaoId) : d.operacaoOutro + ' (outro)']);
  const equip = (d.aplicadorIds || []).map((id) => nomeDe('aplicadores', id));
  if (d.aplicadorOutro) equip.push(d.aplicadorOutro + ' (outro)');
  linhas.push(['Equipamentos', equip.join(' + ')]);
  const pessoas = (d.trabalhadorIds || []).map((id) =>
    (usuario && id === usuario.id) ? usuario.nome : nomeDe('trabalhadores', id));
  if (d.trabalhadorOutro) pessoas.push(d.trabalhadorOutro);
  linhas.push(['Quem aplicou', pessoas.join(', ')]);
  linhas.push(['Produtos', d.itens.map((i) => nomeProduto(i) + ': ' +
    formatarNumero(i.quantidade, 3) + ' ' + i.unidade).join('; ')]);
  if (d.tanques != null) linhas.push(['Tanques', formatarNumero(d.tanques, 2)]);
  linhas.push(['Chuva', d.horasAteChuva == null ? 'Não choveu' : 'Choveu ' + formatarNumero(d.horasAteChuva, 1) + ' h depois']);
  if (d.observacao) linhas.push(['Observação', d.observacao]);
  return linhas;
}

function conferir(evento) {
  evento.preventDefault();
  let d;
  try { d = montarLancamento(); } catch (e) {
    mensagem(e.message, 'erro');
    destacar(e.bloco);
    return;
  }
  mensagem('');
  destacar(null);
  d.codigo = codigoNovo();
  pronto = d;
  const dl = $('resumo-conferir');
  dl.replaceChildren();
  for (const [rotulo, valor] of descreverLancamento(d)) linhaResumo(dl, rotulo, valor);
  const placaServ = $('placa-conferir-servico');
  const placaLoc = $('placa-conferir-local');
  if (placaServ && placaLoc) {
    const serv = d.operacaoId ? nomeDe('operacoes', d.operacaoId) : (d.operacaoOutro + ' (outro)');
    const area = d.areaId ? nomeDe('areas', d.areaId) : (d.areaOutro + ' (outra)');
    const tals = (d.talhaoIds || []).map((id) => nomeDe('talhoes', id));
    if (d.talhaoOutro) tals.push(d.talhaoOutro + ' (outro)');
    const dia = d.data ? d.data.split('-').reverse().join('/') : '';
    placaServ.textContent = serv;
    placaLoc.textContent = [area, tals.join(', '), dia].filter(Boolean).join(' · ');
  }
  const caixa = $('avisos-conferir');
  caixa.replaceChildren();
  for (const a of avisosDoLancamento(d)) {
    const li = document.createElement('li');
    li.textContent = a;
    caixa.appendChild(li);
  }
  caixa.hidden = !caixa.children.length;
  $('confirmar-envio').disabled = false;
  mostrarTela('tela-conferir');
}

function confirmarEnvio() {
  const d = pronto;
  if (!d) { mostrarTela('tela-nova'); return; }
  pronto = null;
  $('confirmar-envio').disabled = true; // toque duplo não manda duas vezes
  const f = fila();
  if (!f.some((x) => x.codigo === d.codigo)) {
    d.guardadoEm = new Date().toISOString();
    f.push(d);
    if (!gravarLocal(CHAVE_FILA, f)) { $('confirmar-envio').disabled = false; pronto = d; return; }
  }
  localStorage.removeItem(CHAVE_RASCUNHO);
  montarFormulario(true);
  history.replaceState({ tela: 'tela-nova' }, '', '#nova');
  mostrarTela('tela-nova', true);
  mensagem(navigator.onLine ? 'Anotado! Enviando...' : 'Anotado e guardado no celular. Vai sozinho quando tiver sinal.', 'ok');
  atualizarAvisos();
  enviarFila();
}

function voltarCorrigir() {
  pronto = null;
  history.back();
  setTimeout(() => { if ($('tela-conferir').hidden === false) mostrarTela('tela-nova'); }, 300);
}

function limparRascunho() {
  localStorage.removeItem(CHAVE_RASCUNHO);
  montarFormulario(true);
  mensagem('Formulário limpo.', 'ok');
}

// ---------------- Envio ----------------

async function enviarFila() {
  if (enviando || !usuario) return;
  enviando = true;
  let enviados = 0;
  try {
    for (const item of minhaFila()) {
      if (item.erro) continue;
      let r;
      try {
        const { guardadoEm, erro, usuarioId, ...dados } = item;
        r = await api('POST', 'api/lancamentos', dados);
      } catch (e) {
        break; // sem sinal ou demorou demais: tenta de novo depois
      }
      if (r.status === 200) {
        // Se o sinal caiu depois de chegar, o reenvio volta 200 com o
        // mesmo código e não duplica.
        gravarLocal(CHAVE_FILA, fila().filter((x) => x.codigo !== item.codigo));
        enviados++;
      } else if (r.status === 401) {
        await mostrarEntrar('Entre de novo para enviar o que está guardado.');
        break;
      } else if (r.status === 400 || r.status === 409 || r.status === 415) {
        const f = fila();
        const achado = f.find((x) => x.codigo === item.codigo);
        if (achado) achado.erro = (r.corpo && r.corpo.erro) || 'Recusado pelo servidor';
        gravarLocal(CHAVE_FILA, f);
      } else {
        break; // servidor com problema: tenta de novo depois
      }
    }
  } finally {
    enviando = false;
    atualizarAvisos();
  }
  if (enviados) {
    mensagem(enviados + ' lançamento(s) enviado(s) para aprovação.', 'ok');
    carregarCadastro();
  }
  if (!$('tela-meus').hidden) desenharMeus();
}

// ---------------- Meus lançamentos ----------------

const TEXTO_SITUACAO = {
  guardado: 'Guardado no celular, falta enviar',
  erro: 'Não foi aceito: abra para corrigir',
  outro: 'De outra pessoa',
  pendente: 'Esperando aprovação',
  aprovado: 'Aprovado',
  recusado: 'Recusado',
};

function textoCurto(l) {
  const linhas = descreverLancamento(l);
  const pega = (r) => (linhas.find((x) => x[0] === r) || [])[1] || '';
  return pega('Dia') + ' - ' + pega('Talhões') + ' - ' + pega('Produtos');
}

function itemLista(l, situacao, detalhe, acoes) {
  const li = document.createElement('li');
  li.className = 'lancamento lancamento--' + situacao;
  const s = document.createElement('strong');
  s.className = 'lancamento__situacao';
  s.textContent = TEXTO_SITUACAO[situacao];
  const p = document.createElement('p');
  p.className = 'lancamento__texto';
  try { p.textContent = textoCurto(l); } catch (e) { p.textContent = 'Lançamento ' + (l.data || ''); }
  li.append(s, p);
  if (detalhe) {
    const d = document.createElement('p');
    d.className = 'lancamento__detalhe';
    d.textContent = detalhe;
    li.appendChild(d);
  }
  for (const [texto, classe, acao] of acoes || []) {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'botao ' + classe;
    b.textContent = texto;
    b.addEventListener('click', () => acao(b));
    li.appendChild(b);
  }
  return li;
}

function preencherRascunhoDeLancamento(item) {
  const e = estadoVazio();
  e.data = item.data || hoje();
  e.area = item.areaOutro ? OUTRO : (item.areaId ? String(item.areaId) : '');
  e.areaOutro = item.areaOutro || '';
  e.talhoes = Array.isArray(item.talhaoIds) ? item.talhaoIds.slice() : [];
  e.talhaoOutroMarcado = Boolean(item.talhaoOutro);
  e.talhaoOutro = item.talhaoOutro || '';
  e.operacao = item.operacaoOutro ? OUTRO : (item.operacaoId ? String(item.operacaoId) : '');
  e.operacaoOutro = item.operacaoOutro || '';
  e.aplicadores = Array.isArray(item.aplicadorIds) ? item.aplicadorIds.slice() : [];
  e.aplicadorOutroMarcado = Boolean(item.aplicadorOutro);
  e.aplicadorOutro = item.aplicadorOutro || '';
  e.pessoas = Array.isArray(item.trabalhadorIds) && item.trabalhadorIds.length
    ? item.trabalhadorIds.slice()
    : [usuario.id];
  e.pessoaOutroMarcado = Boolean(item.trabalhadorOutro);
  e.pessoaOutro = item.trabalhadorOutro || '';
  e.produtos = (item.itens || []).map((i) => ({
    insumo: i.insumoId ? String(i.insumoId) : OUTRO,
    nome: i.produtoOutro || '',
    qtd: String(i.quantidade).replace('.', ','),
    unidade: i.unidade,
  }));
  e.tanques = item.tanques == null ? '' : String(item.tanques).replace('.', ',');
  e.choveu = item.horasAteChuva == null ? 'nao' : 'sim';
  e.horas = item.horasAteChuva == null ? '' : String(item.horasAteChuva).replace('.', ',');
  e.observacao = item.observacao || '';
  return e;
}

// Se já tem uma anotação começada no formulário, o primeiro toque só avisa;
// o segundo (em até 4 s) troca. Devolve true quando é para parar.
function esperarSegundoToque(chave, botao) {
  if (!botao) return false;
  const guardado = lerLocal(CHAVE_RASCUNHO, null);
  const meu = guardado && usuario && guardado.usuarioId === usuario.id;
  if (!meu || !rascunhoTemConteudo(guardado)) return false;
  if (confirmandoTroca === chave) {
    confirmandoTroca = null;
    return false;
  }
  confirmandoTroca = chave;
  const textoOriginal = botao.textContent;
  botao.textContent = 'Toque de novo: troca o que você começou a anotar';
  setTimeout(() => {
    if (confirmandoTroca === chave) {
      confirmandoTroca = null;
      botao.textContent = textoOriginal;
    }
  }, 4000);
  return true;
}

// Coloca de volta no formulário um lançamento que não foi aceito.
async function abrirParaCorrigir(item, botao) {
  if (esperarSegundoToque('corrigir-' + item.codigo, botao)) return;
  await carregarCadastro(); // a lista pode ter mudado (era isso o erro)
  gravarLocal(CHAVE_RASCUNHO, preencherRascunhoDeLancamento(item));
  gravarLocal(CHAVE_FILA, fila().filter((x) => x.codigo !== item.codigo));
  atualizarAvisos();
  montarFormulario(false);
  mostrarTela('tela-nova');
  mensagem('Corrija o que o servidor apontou e confira de novo: ' + (item.erro || ''), 'erro');
}

// Copia um lançamento recusado para um novo rascunho (mantém o histórico).
async function copiarRecusadoParaNovo(l, botao) {
  if (esperarSegundoToque('copiar-' + l.codigo, botao)) return;
  await carregarCadastro();
  gravarLocal(CHAVE_RASCUNHO, preencherRascunhoDeLancamento(l));
  montarFormulario(false);
  mostrarTela('tela-nova');
  const motivo = l.motivoRecusa ? ' Motivo: ' + l.motivoRecusa : '';
  mensagem('Copiado para corrigir e enviar de novo.' + motivo, 'ok');
}

function descartar(item, botao) {
  if (confirmandoDescarte !== item.codigo) {
    confirmandoDescarte = item.codigo;
    botao.textContent = 'Toque de novo para jogar fora';
    setTimeout(() => {
      if (confirmandoDescarte === item.codigo) {
        confirmandoDescarte = null;
        botao.textContent = 'Descartar';
      }
    }, 4000);
    return;
  }
  confirmandoDescarte = null;
  gravarLocal(CHAVE_FILA, fila().filter((x) => x.codigo !== item.codigo));
  atualizarAvisos();
  desenharMeus();
}

function atualizarDicaChuva() {
  const dica = $('dica-chuva');
  if (!dica) return;
  if (!estado || estado.choveu !== 'sim') {
    dica.hidden = true;
    dica.textContent = '';
    return;
  }
  const h = numero($('horas-chuva').value);
  if (h !== null && !Number.isNaN(h) && h >= 0 && h < 3) {
    dica.textContent = 'Choveu logo depois (menos de 3 horas): o administrador será avisado que pode precisar reaplicar.';
    dica.hidden = false;
  } else {
    dica.hidden = true;
    dica.textContent = '';
  }
}

const FILTROS_MEUS = [
  ['todos', 'Todos'],
  ['celular', 'No celular'],
  ['pendente', 'Esperando'],
  ['aprovado', 'Aprovados'],
  ['recusado', 'Recusados'],
];

function aplicarFiltroMeus() {
  const caixa = $('lista-meus');
  if (!caixa) return;
  for (const b of document.querySelectorAll('#filtros-meus [data-filtro-meus]')) {
    b.setAttribute('aria-pressed', b.dataset.filtroMeus === filtroMeus ? 'true' : 'false');
  }
  const antigo = caixa.querySelector('.lancamento--filtro-vazio');
  if (antigo) antigo.remove();
  let visiveis = 0;
  for (const li of caixa.children) {
    if (filtroMeus === 'todos') {
      li.hidden = false;
    } else if (filtroMeus === 'celular') {
      li.hidden = !['guardado', 'erro', 'outro'].some((s) => li.classList.contains('lancamento--' + s));
    } else {
      li.hidden = !li.classList.contains('lancamento--' + filtroMeus);
    }
    if (!li.hidden) visiveis++;
  }
  if (!visiveis && caixa.children.length) {
    const li = document.createElement('li');
    li.className = 'lancamento lancamento--filtro-vazio';
    const rotulo = (FILTROS_MEUS.find(([v]) => v === filtroMeus) || [null, ''])[1];
    li.textContent = 'Nada em "' + rotulo + '" agora. Toque em "Todos" para ver tudo.';
    caixa.appendChild(li);
  }
}

function desenharFiltrosMeus(total) {
  const barra = $('filtros-meus');
  if (!barra) return;
  if (total < 2) {
    barra.hidden = true;
    barra.replaceChildren();
    return;
  }
  if (!barra.children.length) {
    for (const [valor, rotulo] of FILTROS_MEUS) {
      const b = document.createElement('button');
      b.type = 'button';
      b.className = 'filtro-chip';
      b.dataset.filtroMeus = valor;
      b.textContent = rotulo;
      b.setAttribute('aria-pressed', valor === filtroMeus ? 'true' : 'false');
      b.addEventListener('click', () => {
        filtroMeus = valor;
        aplicarFiltroMeus();
      });
      barra.appendChild(b);
    }
  }
  barra.hidden = false;
  aplicarFiltroMeus();
}

let desenhandoMeus = 0;
async function desenharMeus() {
  const vez = ++desenhandoMeus;
  const caixa = $('lista-meus');
  const itens = [];
  for (const item of fila()) {
    if (usuario && item.usuarioId != null && item.usuarioId !== usuario.id) {
      itens.push(itemLista(item, 'outro', 'Guardado por outra pessoa neste celular. Ela precisa entrar para enviar.'));
    } else if (item.erro) {
      itens.push(itemLista(item, 'erro', item.erro, [
        ['Abrir para corrigir', 'botao--principal', (b) => abrirParaCorrigir(item, b)],
        ['Descartar', 'botao--perigo', (b) => descartar(item, b)],
      ]));
    } else {
      itens.push(itemLista(item, 'guardado'));
    }
  }
  try {
    const r = await api('GET', 'api/lancamentos/meus');
    if (r.status === 200 && Array.isArray(r.corpo)) {
      for (const l of r.corpo) {
        const acoes = l.situacao === 'recusado'
          ? [['Corrigir e enviar de novo', 'botao--secundario', (b) => copiarRecusadoParaNovo(l, b)]]
          : null;
        itens.push(itemLista(l, l.situacao,
          l.situacao === 'recusado' ? 'Motivo: ' + (l.motivoRecusa || '') : null,
          acoes));
      }
    }
  } catch (e) { /* sem sinal: mostra só o guardado */ }
  if (vez !== desenhandoMeus) return; // outra chamada mais nova já desenhou
  caixa.replaceChildren(...itens);
  desenharFiltrosMeus(itens.length);
  if (!itens.length) {
    const li = document.createElement('li');
    li.className = 'lancamento';
    li.textContent = 'Nada anotado ainda.';
    caixa.appendChild(li);
  }
}

// ---------------- Ajuda ----------------

function desenharFaqAjuda(listaFaq) {
  const caixa = $('ajuda-faq');
  if (!caixa) return;
  caixa.replaceChildren();
  const itens = Array.isArray(listaFaq) ? listaFaq : [];
  if (!itens.length) {
    const p = document.createElement('p');
    p.className = 'ajuda-bloco__dica';
    p.textContent = 'As perguntas rápidas aparecem assim que o celular pegar sinal pela primeira vez.';
    caixa.appendChild(p);
    return;
  }
  for (const item of itens) {
    const det = document.createElement('details');
    det.className = 'ajuda-faq__item';
    const sum = document.createElement('summary');
    sum.className = 'ajuda-faq__pergunta';
    sum.textContent = item.pergunta;
    const resp = document.createElement('p');
    resp.className = 'ajuda-faq__resposta';
    resp.textContent = item.resposta;
    det.append(sum, resp);
    caixa.appendChild(det);
  }
}

function adicionarBalaoAjuda(papel, texto) {
  const caixa = $('ajuda-conversa');
  if (!caixa) return;
  const balao = document.createElement('div');
  balao.className = 'ajuda-msg ajuda-msg--' + (papel === 'user' ? 'eu' : 'ia');
  const rotulo = document.createElement('strong');
  rotulo.className = 'ajuda-msg__rotulo';
  rotulo.textContent = papel === 'user' ? 'Você' : 'Ajudante';
  const corpo = document.createElement('p');
  corpo.className = 'ajuda-msg__texto';
  corpo.textContent = texto;
  balao.append(rotulo, corpo);
  caixa.appendChild(balao);
}

async function carregarAjuda() {
  desenharFaqAjuda(lerLocal(CHAVE_FAQ, []));
  if (!navigator.onLine) {
    $('ajuda-status').textContent = 'Sem sinal agora. Use as perguntas rápidas acima — o ajudante volta quando o sinal voltar.';
    return;
  }
  try {
    const r = await api('GET', 'api/ajuda/info');
    if (r.status === 200 && r.corpo) {
      if (Array.isArray(r.corpo.faq)) {
        gravarLocal(CHAVE_FAQ, r.corpo.faq);
        desenharFaqAjuda(r.corpo.faq);
      }
      $('ajuda-status').textContent = r.corpo.ativo
        ? 'Ajudante pronto. Pergunte só sobre o uso do app (nunca envie PIN ou senha).'
        : 'O ajudante com IA ainda não está ativado. Use as perguntas rápidas acima ou fale com o administrador.';
    }
  } catch (e) {
    $('ajuda-status').textContent = 'Sem conexão com o servidor agora. Use as perguntas rápidas acima.';
  }
}

async function enviarPerguntaAjuda(evento) {
  evento.preventDefault();
  if (perguntandoAjuda) return;
  const campo = $('ajuda-pergunta');
  const pergunta = campo.value.trim();
  if (!pergunta) {
    campo.focus();
    return;
  }
  if (!navigator.onLine) {
    adicionarBalaoAjuda('assistant', 'Sem sinal agora. Use as perguntas rápidas acima ou tente quando o sinal voltar.');
    return;
  }
  perguntandoAjuda = true;
  $('ajuda-enviar').disabled = true;
  adicionarBalaoAjuda('user', pergunta);
  campo.value = '';
  try {
    const r = await api('POST', 'api/ajuda', {
      pergunta: pergunta,
      historico: historicoAjuda.slice(-4),
    });
    if (r.status === 401) {
      await mostrarEntrar('Sua sessão venceu. Entre de novo para usar o ajudante.');
      return;
    }
    if (r.status !== 200 || !r.corpo) {
      adicionarBalaoAjuda('assistant', (r.corpo && r.corpo.erro) || 'Não consegui responder agora. Veja as perguntas rápidas acima.');
      return;
    }
    const resposta = String(r.corpo.resposta || '');
    adicionarBalaoAjuda('assistant', resposta);
    if (r.corpo.usouIa) {
      historicoAjuda.push({ papel: 'user', texto: pergunta });
      historicoAjuda.push({ papel: 'assistant', texto: resposta });
      if (historicoAjuda.length > 4) historicoAjuda = historicoAjuda.slice(-4);
    }
  } catch (e) {
    adicionarBalaoAjuda('assistant', 'Sem conexão agora. Use as perguntas rápidas acima.');
  } finally {
    perguntandoAjuda = false;
    $('ajuda-enviar').disabled = false;
  }
}

// ---------------- Início ----------------

async function iniciarLogado(u) {
  usuario = u;
  $('nome-usuario').textContent = u.nome;
  $('nome-usuario').hidden = false;
  await carregarCadastro();
  montarFormulario(false);
  const inicial = location.hash === '#meus'
    ? 'tela-meus'
    : (location.hash === '#ajuda' ? 'tela-ajuda' : 'tela-nova');
  history.replaceState({ tela: inicial }, '', '#' + inicial.replace('tela-', ''));
  mostrarTela(inicial, true);
  atualizarAvisos();
  enviarFila();
}

async function iniciar() {
  $('form-pin').addEventListener('submit', entrar);
  $('mostrar-pin').addEventListener('click', () => {
    definirVisibilidadeSegredo('pin', 'mostrar-pin', $('pin').type === 'password');
    $('pin').focus();
  });
  $('trocar-pessoa').addEventListener('click', () => {
    definirVisibilidadeSegredo('pin', 'mostrar-pin', false);
    mostrarEntrar();
  });
  $('tentar-de-novo').addEventListener('click', () => { mensagem(''); iniciar2(); });
  $('area').addEventListener('change', trocarArea);
  $('marcar-area').addEventListener('click', alternarMarcarArea);
  $('operacao').addEventListener('change', () => {
    if (!estado) return;
    estado.operacao = $('operacao').value;
    $('campo-operacao-outro').hidden = estado.operacao !== OUTRO;
    if (estado.operacao === OUTRO) $('operacao-outro').focus();
    salvarRascunho();
  });
  ligarCampo('data', 'data', 'change');
  $('data').addEventListener('change', atualizarAtalhosData);
  $('data-hoje').addEventListener('click', () => escolherDataRapida(hoje()));
  $('data-ontem').addEventListener('click', () => escolherDataRapida(ontem()));
  ligarCampo('area-outro', 'areaOutro');
  ligarCampo('talhao-outro', 'talhaoOutro');
  ligarCampo('operacao-outro', 'operacaoOutro');
  ligarCampo('aplicador-outro', 'aplicadorOutro');
  ligarCampo('pessoa-outro', 'pessoaOutro');
  ligarCampo('tanques', 'tanques');
  ligarCampo('horas-chuva', 'horas');
  $('horas-chuva').addEventListener('input', atualizarDicaChuva);
  ligarCampo('observacao', 'observacao');
  $('choveu').addEventListener('change', () => {
    if (!estado) return;
    estado.choveu = $('choveu').value;
    $('campo-horas').hidden = estado.choveu !== 'sim';
    atualizarDicaChuva();
    salvarRascunho();
  });
  $('form-aplicacao').addEventListener('submit', conferir);
  $('mais-produto').addEventListener('click', adicionarProduto);
  $('confirmar-envio').addEventListener('click', confirmarEnvio);
  $('voltar-corrigir').addEventListener('click', voltarCorrigir);
  $('limpar-rascunho').addEventListener('click', limparRascunho);
  $('enviar-agora').addEventListener('click', enviarFila);
  $('form-ajuda').addEventListener('submit', enviarPerguntaAjuda);
  $('ajuda-limpar').addEventListener('click', () => {
    historicoAjuda = [];
    $('ajuda-conversa').replaceChildren();
  });
  $('sair').addEventListener('click', sair);
  for (const b of document.querySelectorAll('[data-tela]')) {
    b.addEventListener('click', () => { mensagem(''); mostrarTela(b.dataset.tela); });
  }
  window.addEventListener('popstate', aoVoltar);
  window.addEventListener('online', () => {
    servidorSemResposta = false;
    atualizarAvisos();
    enviarFila();
  });
  window.addEventListener('offline', atualizarAvisos);
  setInterval(enviarFila, 30000);
  atualizarAvisos();
  await iniciar2();
}

async function iniciar2() {
  try {
    const r = await api('GET', 'api/eu');
    if (r.status === 200) {
      gravarLocal(CHAVE_USUARIO, r.corpo);
      await iniciarLogado(r.corpo);
    } else {
      mostrarEntrar();
    }
  } catch (e) {
    // Sem sinal: se já entrou antes neste celular, deixa anotar.
    const salvo = lerLocal(CHAVE_USUARIO, null);
    if (salvo && cadastro) {
      await iniciarLogado(salvo);
    } else {
      mostrarEntrar();
    }
  }
}

iniciar();
''';
