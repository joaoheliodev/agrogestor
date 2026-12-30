/// Comportamento da tela do celular: login, seleção do serviço, formulário
/// condicional, produção opcional por pessoa, conferência, fila sem sinal e
/// envio quando houver sinal.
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
const CHAVE_MEDIDA = 'campo.medida-da-colheita';
const OUTRO = '__outro__';
const LIMITE_QTD = 9999999;
const LIMITE_PRODUCAO = 1000000;
const MAX_PESSOAS = 200;
const MAX_FOTOS = 3;
const MAX_LADO_FOTO = 1600;
const QUALIDADE_FOTO = 0.8;
const TAMANHO_MAX_FOTO = 3 * 1024 * 1024;
const BANCO_FOTOS = 'campo-fotos';
const LOJA_FOTOS = 'fotos';
const RASCUNHO_FOTOS = '__rascunho__';
const MUITAS_PESSOAS = 12; // com mais nomes que isto a lista ganha uma busca
const TEMPO_LIMITE_MS = 20000;

const CATEGORIAS_PADRAO = [
  'Colheita',
  'Tratos culturais',
  'Aplicação',
  'Plantio',
  'Pós-colheita',
  'Manutenção',
  'Outros',
];

const UNIDADES_PRODUCAO_PADRAO = [
  'plantas',
  'mudas',
  'covas',
  'alqueires',
  'medidas',
  'latas',
  'litros',
  'sacas',
  'metros',
  'linhas',
  'hectares',
  'horas',
  'diárias',
];

// Serviço contado em alqueires é colheita: cada talhão tem o seu peso de
// alqueire, e a balança pode marcar quilos.
const UNIDADE_COLHEITA = 'alqueires';

// "Quantas plantas?", mas "Quantos litros?".
const UNIDADES_MASCULINAS = ['litros', 'metros', 'hectares', 'alqueires', 'quilos'];

const $ = (id) => document.getElementById(id);
let cadastro = lerLocal(CHAVE_CADASTRO, null);
let usuario = null;
let pessoaEscolhida = null;
let enviando = false;
let enviarDeNovo = false;
let entrando = false;
let estado = null;
let pronto = null; // lançamento conferido, esperando "Está certo, enviar"
let ultimoEnviado = null; // usado por "Lançar o mesmo serviço em outro talhão"
let confirmandoDescarte = null;
let confirmandoTroca = null;
let filtroMeus = 'todos';
let historicoAjuda = [];
let perguntandoAjuda = false;
let ultimaTelaAntesAjuda = 'tela-nova';
// O celular pode dizer que tem rede (Wi-Fi da sede, 4G fraco) e mesmo assim
// o pedido não chegar ao servidor. Isto guarda se o último pedido falhou.
let servidorSemResposta = false;
let bancoFotosPromessa = null;
let fotosRascunho = [];
let fotosPendentesEnvio = 0;
let processandoFoto = false;
let movendoFotos = Promise.resolve();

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

// ---------------- Fotos no celular (IndexedDB) ----------------

function abrirBancoFotos() {
  if (!window.indexedDB) return Promise.resolve(null);
  if (bancoFotosPromessa) return bancoFotosPromessa;
  bancoFotosPromessa = new Promise((resolve) => {
    try {
      const pedido = indexedDB.open(BANCO_FOTOS, 1);
      pedido.onupgradeneeded = () => {
        const db = pedido.result;
        if (!db.objectStoreNames.contains(LOJA_FOTOS)) {
          const loja = db.createObjectStore(LOJA_FOTOS, { keyPath: 'codigo' });
          loja.createIndex('porLancamento', 'lancamentoCodigo', { unique: false });
          loja.createIndex('porUsuario', 'usuarioId', { unique: false });
        }
      };
      pedido.onsuccess = () => resolve(pedido.result);
      pedido.onerror = () => resolve(null);
      pedido.onblocked = () => resolve(null);
    } catch (e) {
      resolve(null);
    }
  });
  return bancoFotosPromessa;
}

async function listarFotosDoUsuarioNoBanco(usuarioId) {
  if (usuarioId == null) return [];
  try {
    const db = await abrirBancoFotos();
    if (!db) return [];
    return await new Promise((resolve) => {
      try {
        const tx = db.transaction(LOJA_FOTOS, 'readonly');
        const idx = tx.objectStore(LOJA_FOTOS).index('porUsuario');
        const req = idx.getAll(usuarioId);
        req.onsuccess = () => resolve(Array.isArray(req.result) ? req.result : []);
        req.onerror = () => resolve([]);
      } catch (e) {
        resolve([]);
      }
    });
  } catch (e) {
    return [];
  }
}

async function salvarFotoNoBanco(registro) {
  const db = await abrirBancoFotos();
  if (!db) return false;
  return new Promise((resolve) => {
    try {
      const tx = db.transaction(LOJA_FOTOS, 'readwrite');
      tx.objectStore(LOJA_FOTOS).put(registro);
      tx.oncomplete = () => resolve(true);
      tx.onerror = () => resolve(false);
      tx.onabort = () => resolve(false);
    } catch (e) {
      resolve(false);
    }
  });
}

async function apagarFotoNoBanco(codigo) {
  try {
    const db = await abrirBancoFotos();
    if (!db) return;
    await new Promise((resolve) => {
      try {
        const tx = db.transaction(LOJA_FOTOS, 'readwrite');
        tx.objectStore(LOJA_FOTOS).delete(codigo);
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      } catch (e) {
        resolve();
      }
    });
  } catch (e) { /* erro de foto nunca trava a anotação */ }
}

async function apagarFotosDoLancamento(usuarioId, lancamentoCodigo) {
  const todas = await listarFotosDoUsuarioNoBanco(usuarioId);
  for (const f of todas) {
    if (f.lancamentoCodigo === lancamentoCodigo) {
      await apagarFotoNoBanco(f.codigo);
    }
  }
}

async function moverFotosEntreLancamentos(usuarioId, deCodigo, paraCodigo) {
  try {
    const db = await abrirBancoFotos();
    if (!db) return;
    const todas = await listarFotosDoUsuarioNoBanco(usuarioId);
    const mover = todas.filter((f) => f.lancamentoCodigo === deCodigo);
    if (!mover.length) return;
    if (paraCodigo === RASCUNHO_FOTOS) {
      for (const f of todas) {
        if (f.lancamentoCodigo === RASCUNHO_FOTOS) await apagarFotoNoBanco(f.codigo);
      }
    }
    await new Promise((resolve) => {
      try {
        const tx = db.transaction(LOJA_FOTOS, 'readwrite');
        const loja = tx.objectStore(LOJA_FOTOS);
        for (const f of mover) {
          f.lancamentoCodigo = paraCodigo;
          f.erro = null;
          loja.put(f);
        }
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      } catch (e) {
        resolve();
      }
    });
  } catch (e) { /* erro de foto nunca trava a anotação */ }
}

async function marcarErroFotoNoBanco(codigo, textoErro) {
  try {
    const db = await abrirBancoFotos();
    if (!db) return;
    await new Promise((resolve) => {
      try {
        const tx = db.transaction(LOJA_FOTOS, 'readwrite');
        const loja = tx.objectStore(LOJA_FOTOS);
        const req = loja.get(codigo);
        req.onsuccess = () => {
          if (req.result) {
            req.result.erro = textoErro;
            loja.put(req.result);
          }
        };
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      } catch (e) {
        resolve();
      }
    });
  } catch (e) { /* ignora */ }
}

function bytesParaDataUrl(buffer, tipo) {
  const bytes = new Uint8Array(buffer);
  const bloco = 0x8000;
  let binario = '';
  for (let i = 0; i < bytes.length; i += bloco) {
    binario += String.fromCharCode.apply(null, bytes.subarray(i, i + bloco));
  }
  return 'data:' + (tipo || 'image/jpeg') + ';base64,' + btoa(binario);
}

function erroFoto(texto) {
  const el = $('erro-foto');
  if (!el) return;
  el.textContent = texto || '';
  el.hidden = !texto;
}

function desenharFotosRascunho() {
  const botao = $('tirar-foto');
  const grade = $('lista-fotos');
  if (!botao || !grade) return;
  grade.replaceChildren();
  fotosRascunho.forEach((f, idx) => {
    const item = document.createElement('div');
    item.className = 'foto-miniatura';
    const img = document.createElement('img');
    img.className = 'foto-miniatura__img';
    img.src = f.previewUrl;
    img.alt = 'Foto ' + (idx + 1);
    const rem = document.createElement('button');
    rem.type = 'button';
    rem.className = 'botao botao--perigo foto-miniatura__remover';
    rem.textContent = 'Apagar esta foto';
    rem.addEventListener('click', async () => {
      await apagarFotoNoBanco(f.codigo);
      fotosRascunho = fotosRascunho.filter((x) => x.codigo !== f.codigo);
      erroFoto('');
      desenharFotosRascunho();
    });
    item.append(img, rem);
    grade.appendChild(item);
  });
  botao.hidden = fotosRascunho.length >= MAX_FOTOS;
  botao.textContent = fotosRascunho.length === 0 ? 'Tirar foto' : 'Tirar outra foto';
}

async function carregarFotosRascunho() {
  if (!usuario) {
    fotosRascunho = [];
    desenharFotosRascunho();
    return;
  }
  await movendoFotos;
  const todas = await listarFotosDoUsuarioNoBanco(usuario.id);
  const doRascunho = todas
    .filter((f) => f.lancamentoCodigo === RASCUNHO_FOTOS)
    .sort((a, b) => String(a.criadaEm || '').localeCompare(String(b.criadaEm || '')));
  fotosRascunho = doRascunho.map((f) => ({
    codigo: f.codigo,
    tipo: f.tipo || 'image/jpeg',
    previewUrl: bytesParaDataUrl(f.dados, f.tipo || 'image/jpeg'),
  }));
  desenharFotosRascunho();
}

async function atualizarContagemFotosPendentes() {
  if (!usuario) {
    fotosPendentesEnvio = 0;
    return;
  }
  const naFila = new Set(fila().map((x) => x.codigo));
  const todas = await listarFotosDoUsuarioNoBanco(usuario.id);
  fotosPendentesEnvio = todas.filter(
    (f) => f.lancamentoCodigo !== RASCUNHO_FOTOS && !f.erro && !naFila.has(f.lancamentoCodigo),
  ).length;
}

function dataUrlParaArrayBuffer(dataUrl) {
  const partes = String(dataUrl || '').split(',');
  if (partes.length < 2) throw new Error('falha ao converter foto');
  const binario = atob(partes[1]);
  const bytes = new Uint8Array(binario.length);
  for (let i = 0; i < binario.length; i++) bytes[i] = binario.charCodeAt(i);
  return bytes.buffer;
}

async function abrirImagemParaCanvas(arquivo) {
  if (typeof createImageBitmap === 'function') {
    try {
      return await createImageBitmap(arquivo, { imageOrientation: 'from-image' });
    } catch (e) { /* tenta fallback com FileReader + Image */ }
  }
  const dataUrl = await new Promise((resolve, reject) => {
    const leitor = new FileReader();
    leitor.onload = () => resolve(String(leitor.result || ''));
    leitor.onerror = () => reject(new Error('leitura falhou'));
    leitor.readAsDataURL(arquivo);
  });
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error('imagem inválida'));
    img.src = dataUrl;
  });
}

async function desenharRedimensionado(origem, maxLado, qualidade) {
  const origW = origem.width || origem.naturalWidth || 0;
  const origH = origem.height || origem.naturalHeight || 0;
  if (!(origW > 0) || !(origH > 0)) throw new Error('dimensão inválida');
  const maior = Math.max(origW, origH);
  const escala = maior > maxLado ? maxLado / maior : 1;
  const w = Math.max(1, Math.round(origW * escala));
  const h = Math.max(1, Math.round(origH * escala));
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('canvas indisponível');
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(0, 0, w, h);
  ctx.drawImage(origem, 0, 0, w, h);
  if (typeof canvas.toBlob === 'function') {
    const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', qualidade));
    if (blob) return blob.arrayBuffer();
  }
  return dataUrlParaArrayBuffer(canvas.toDataURL('image/jpeg', qualidade));
}

async function prepararImagemFoto(arquivo) {
  const origem = await abrirImagemParaCanvas(arquivo);
  try {
    let dados = await desenharRedimensionado(origem, MAX_LADO_FOTO, QUALIDADE_FOTO);
    if (dados.byteLength > TAMANHO_MAX_FOTO) {
      dados = await desenharRedimensionado(origem, 1280, 0.6);
    }
    if (!dados.byteLength || dados.byteLength > TAMANHO_MAX_FOTO) {
      throw new Error('foto grande demais');
    }
    return { dados: dados, tipo: 'image/jpeg' };
  } finally {
    if (origem && typeof origem.close === 'function') origem.close();
  }
}

async function aoEscolherFoto(evento) {
  const input = evento.target;
  const arquivo = input.files && input.files[0];
  input.value = '';
  if (!arquivo || !usuario || processandoFoto) return;
  if (fotosRascunho.length >= MAX_FOTOS) return;
  processandoFoto = true;
  erroFoto('');
  try {
    await movendoFotos;
    const pronta = await prepararImagemFoto(arquivo);
    const registro = {
      codigo: codigoNovo(),
      lancamentoCodigo: RASCUNHO_FOTOS,
      usuarioId: usuario.id,
      tipo: pronta.tipo,
      dados: pronta.dados,
      criadaEm: new Date().toISOString(),
      erro: null,
    };
    const salvou = await salvarFotoNoBanco(registro);
    if (!salvou) {
      erroFoto('Não deu para guardar esta foto no celular. A anotação continua salva.');
      return;
    }
    fotosRascunho.push({
      codigo: registro.codigo,
      tipo: registro.tipo,
      previewUrl: bytesParaDataUrl(registro.dados, registro.tipo),
    });
    desenharFotosRascunho();
    if (fotosRascunho.length === 1 && navigator.storage && typeof navigator.storage.persist === 'function') {
      try { navigator.storage.persist().catch(() => {}); } catch (e) { /* ignora */ }
    }
  } catch (e) {
    erroFoto('Não deu para usar esta foto. Tire outra.');
  } finally {
    processandoFoto = false;
  }
}

async function enviarFotoApi(codigo, dados, tipo) {
  const controle = typeof AbortController === 'function' ? new AbortController() : null;
  const relogio = controle ? setTimeout(() => controle.abort(), TEMPO_LIMITE_MS) : null;
  const opcoes = {
    method: 'POST',
    credentials: 'same-origin',
    headers: { 'Content-Type': tipo || 'image/jpeg' },
    body: dados,
  };
  if (controle) opcoes.signal = controle.signal;
  try {
    let r;
    try {
      r = await fetch('api/lancamentos/foto?codigo=' + encodeURIComponent(codigo), opcoes);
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

function textoFaltaMandarFotos(n) {
  return n === 1
    ? 'Falta mandar 1 foto. Vai sozinha quando tiver sinal.'
    : 'Faltam mandar ' + n + ' fotos. Vão sozinhas quando tiver sinal.';
}

// ---------------- Tela e utilidades ----------------

// "1 anotação" ou "3 anotações".
function contar(n, um, varios) {
  return formatarNumero(n, 0) + ' ' + (n === 1 ? um : varios);
}

// "a", "a e b" ou "a, b e c".
function juntar(partes) {
  if (partes.length < 2) return partes.join('');
  return partes.slice(0, -1).join(', ') + ' e ' + partes[partes.length - 1];
}

function perguntaDaMedida(unidade) {
  const quantas = UNIDADES_MASCULINAS.includes(unidade) ? 'Quantos' : 'Quantas';
  return quantas + ' ' + (unidade || 'unidades') + '?';
}

// "3,5 alqueires", "1 alqueire" ou "62 kg".
function comUnidade(n, unidade) {
  const sigla = unidade === 'quilos' ? 'kg' : (n === 1 ? unidade.replace(/s$/, '') : unidade);
  return formatarNumero(n, 2) + ' ' + sigla;
}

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

// Fora do login, a tela troca a porta de entrada (o mapa do cafezal) pelo
// topo com o nome de quem entrou e o menu de baixo.
function vestirTela(id) {
  const naPorta = id === 'tela-entrar';
  document.body.className = naPorta ? 'porta' : 'campo';
  $('conteudo').className = naPorta ? 'porta__quadro' : 'conteudo';
  $('topo').hidden = naPorta;
  $('menu').hidden = naPorta;
  // A mensagem aparece embaixo do título da tela aberta.
  $(id).querySelector('h1').after($('mensagem'));
}

function mostrarTela(id, semHistorico) {
  if (!TELAS.includes(id)) id = 'tela-nova';
  if (id !== 'tela-ajuda' && id !== 'tela-entrar') {
    ultimaTelaAntesAjuda = id;
  }
  for (const t of document.querySelectorAll('.tela')) t.hidden = t.id !== id;
  vestirTela(id);
  for (const b of document.querySelectorAll('[data-tela]')) {
    const ativo = b.dataset.tela === id ||
      (id === 'tela-conferir' && b.dataset.tela === 'tela-nova');
    if (ativo) b.setAttribute('aria-current', 'page');
    else b.removeAttribute('aria-current');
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

// Sem rede, ou com rede mas sem o servidor responder enquanto há o que enviar.
function semSinal() {
  return !navigator.onLine ||
    (servidorSemResposta && minhaFila().some((x) => !x.erro));
}

// O sinal só aparece na tela quando falta.
function atualizarAvisos() {
  const guardados = minhaFila();
  const paraEnviar = guardados.filter((x) => !x.erro).length;
  const sem = semSinal();
  const temAlgoPendente = guardados.length > 0 || fotosPendentesEnvio > 0;
  $('aviso-fila').hidden = !temAlgoPendente;
  $('aviso-offline').hidden = !sem || temAlgoPendente;
  if (paraEnviar > 0) {
    const quantas = contar(paraEnviar, 'anotação guardada', 'anotações guardadas') + ' no celular';
    $('texto-fila').textContent = sem
      ? 'Sem sinal. ' + quantas + (paraEnviar === 1
        ? ': vai sozinha quando o sinal voltar.'
        : ': vão sozinhas quando o sinal voltar.')
      : quantas + ', falta enviar.';
  } else if (guardados.length) {
    $('texto-fila').textContent = contar(guardados.length,
      'anotação não foi aceita', 'anotações não foram aceitas') + '. Abra "Meus" para corrigir.';
  } else if (fotosPendentesEnvio > 0) {
    $('texto-fila').textContent = textoFaltaMandarFotos(fotosPendentesEnvio);
  }
  $('enviar-agora').hidden = (!paraEnviar && fotosPendentesEnvio === 0) || !navigator.onLine;
  $('conta-meus').textContent = String(guardados.length);
  $('conta-meus').hidden = guardados.length === 0;
}

function marcarRespostaDoServidor(respondeu) {
  if (servidorSemResposta === !respondeu) return;
  servidorSemResposta = !respondeu;
  if (usuario) atualizarAvisos();
}

function destacar(idBloco, textoErro) {
  for (const e of document.querySelectorAll('.com-erro')) e.classList.remove('com-erro');
  for (const e of document.querySelectorAll('.erro-bloco')) e.remove();
  const bloco = idBloco && $(idBloco);
  if (bloco) {
    if (bloco.hidden) return;
    bloco.classList.add('com-erro');
    if (textoErro) {
      const aviso = document.createElement('p');
      aviso.className = 'erro-bloco';
      aviso.setAttribute('role', 'alert');
      aviso.textContent = textoErro;
      const legenda = bloco.querySelector(':scope > legend');
      if (legenda && legenda.nextSibling) {
        bloco.insertBefore(aviso, legenda.nextSibling);
      } else {
        bloco.prepend(aviso);
      }
    }
    const det = bloco.querySelector('details');
    if (det && !det.hidden) det.open = true;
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
  $('aviso-fila').hidden = true;
  $('aviso-offline').hidden = true;
  $('titulo-entrar').textContent = 'Quem é você?';
  const listaEl = $('lista-pessoas');
  listaEl.replaceChildren();
  listaEl.hidden = false;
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
    b.className = 'nomes__pessoa';
    b.textContent = p.nome;
    b.addEventListener('click', () => escolherPessoa(p));
    listaEl.appendChild(b);
  }
  if (!listaEl.children.length) {
    mensagem('Ainda não há funcionário cadastrado. Peça ao administrador.', 'erro');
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
  $('titulo-entrar').textContent = 'Olá, ' + p.nome;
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
    mensagem('Ainda há anotação guardada no celular. Envie antes de sair.', 'erro');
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

function usandoPessoasEquipe() {
  return lista('pessoas').length > 0;
}

function nomePessoaLancamento(p) {
  if (p.nome) return p.nome;
  if (p.nomeOutro) return p.nomeOutro + ' (outra)';
  if (p.pessoaId != null) {
    const achada = acharPorId('pessoas', p.pessoaId);
    if (achada) return achada.nome;
    return 'Pessoa #' + p.pessoaId;
  }
  return 'Pessoa';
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
  $('data-hoje').setAttribute('aria-pressed', v === hoje() ? 'true' : 'false');
  $('data-ontem').setAttribute('aria-pressed', v === ontem() ? 'true' : 'false');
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

// Aceita "1,5", "1.5", "1.200" (milhar brasileiro), "1.200,5" e " 2 ".
// Devolve null se vazio e NaN se não for número.
function numero(texto) {
  let t = String(texto ?? '').trim().replace(/\s/g, '');
  if (t === '') return null;
  if (t.includes(',') && t.includes('.')) {
    t = t.replace(/\./g, '').replace(',', '.');
  } else if (/^\d{1,3}(\.\d{3})+$/.test(t)) {
    t = t.replace(/\./g, '');
  } else {
    t = t.replace(',', '.');
  }
  if (!/^[0-9]*\.?[0-9]+$|^[0-9]+\.$/.test(t)) return NaN;
  return Number(t);
}

function semAcento(texto) {
  return String(texto || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
}

// ---------------- Perfil do serviço selecionado ----------------

function perfilServicoAtual() {
  if (!estado || !estado.operacao) {
    return {
      vazio: true,
      ehOutro: false,
      usaInsumo: false,
      equipamento: 'nao',
      unidadeProducao: null,
      contaProducao: false,
      colheita: false,
      nome: '',
      categoria: '',
    };
  }
  if (estado.operacao === OUTRO) {
    const unidade = (estado.unidadeProducaoOutro || '').trim() || null;
    return {
      vazio: false,
      ehOutro: true,
      usaInsumo: null, // opcional
      equipamento: 'opcional',
      unidadeProducao: unidade,
      contaProducao: Boolean(unidade),
      colheita: unidade === UNIDADE_COLHEITA,
      nome: estado.operacaoOutro.trim() || 'Outro serviço',
      categoria: 'Outros',
    };
  }
  const op = acharPorId('operacoes', estado.operacao);
  if (!op) {
    return {
      vazio: true,
      ehOutro: false,
      usaInsumo: false,
      equipamento: 'nao',
      unidadeProducao: null,
      contaProducao: false,
      colheita: false,
      nome: '',
      categoria: '',
    };
  }
  const usaInsumo = typeof op.usaInsumo === 'boolean' ? op.usaInsumo : true;
  const equipamento = op.equipamento || (usaInsumo ? 'obrigatorio' : 'nao');
  const unidade = op.unidadeProducao || null;
  return {
    vazio: false,
    ehOutro: false,
    usaInsumo: usaInsumo,
    equipamento: equipamento,
    unidadeProducao: unidade,
    contaProducao: Boolean(unidade),
    colheita: unidade === UNIDADE_COLHEITA,
    nome: op.nome,
    categoria: op.categoria || 'Aplicação',
  };
}

function talhoesValidosMarcados() {
  if (!estado) return [];
  if (estado.area === OUTRO) return [];
  const daArea = new Set(talhoesDaArea().map((t) => t.id));
  return (estado.talhoes || []).filter((id) => daArea.has(id));
}

function temMaisDeUmTalhao() {
  if (!estado) return false;
  if (estado.area === OUTRO) return false;
  const ids = talhoesValidosMarcados();
  return ids.length > 1 || (ids.length >= 1 && Boolean(estado.talhaoOutroMarcado));
}

function emQuilos() {
  return perfilServicoAtual().colheita && estado.medida === 'quilos';
}

// Em que os números estão sendo escritos: a medida do serviço ou, na colheita
// pesada na balança, quilos.
function unidadeDigitada() {
  return emQuilos() ? 'quilos' : (perfilServicoAtual().unidadeProducao || '');
}

// Quanto pesa hoje 1 alqueire do talhão, ou null se o escritório ainda não
// preencheu.
function kgPorAlqueire(talhaoId) {
  const t = acharPorId('talhoes', talhaoId);
  return t && t.kgPorAlqueire > 0 ? t.kgPorAlqueire : null;
}

// "perto de 12,65 alqueires": a conta certa quem faz é o servidor, com o peso
// do dia da colheita.
function pertoDeAlqueires(kg, talhaoIds) {
  const peso = (talhaoIds || []).length === 1 ? kgPorAlqueire(talhaoIds[0]) : null;
  return peso ? 'perto de ' + comUnidade(Math.round(kg / peso * 100) / 100, UNIDADE_COLHEITA) : '';
}

function deveMostrarQuantidadePessoa() {
  const p = perfilServicoAtual();
  return p.contaProducao && !temMaisDeUmTalhao();
}

function usaDetalhesProduto() {
  const p = perfilServicoAtual();
  return p.usaInsumo === true || p.ehOutro;
}

// ---------------- Rascunho (o que está sendo anotado) ----------------

// Quem anota o serviço quase sempre trabalhou nele. A colheita é diferente:
// uma pessoa anota a turma inteira, e o que está marcado vira pagamento.
function pessoasPadrao(naColheita) {
  if (naColheita) return [];
  if (usandoPessoasEquipe()) {
    return lista('pessoas').filter((p) => p.euMesmo).map((p) => p.id);
  }
  return usuario ? [usuario.id] : [];
}

function estadoVazio() {
  return {
    usuarioId: usuario ? usuario.id : null,
    data: hoje(),
    area: '', areaOutro: '',
    talhoes: [], talhaoOutroMarcado: false, talhaoOutro: '',
    operacao: '', operacaoOutro: '', unidadeProducaoOutro: '',
    aplicadores: [], aplicadorOutroMarcado: false, aplicadorOutro: '',
    pessoas: pessoasPadrao(),
    pessoasIniciadas: true,
    pessoasEscolhidas: false, // true quando alguém mexeu na lista de pessoas
    quantidades: {},
    medida: lerLocal(CHAVE_MEDIDA, UNIDADE_COLHEITA),
    outrasPessoas: [],
    // Campos antigos mantidos apenas para migração de rascunho/fila legada
    pessoaOutroMarcado: false, pessoaOutro: '',
    produtos: [{ insumo: '', nome: '', qtd: '', unidade: '' }],
    tanques: '', choveu: 'nao', horas: '', observacao: '',
  };
}

function migrarRascunho(e) {
  if (!e.quantidades || typeof e.quantidades !== 'object') e.quantidades = {};
  if (!Array.isArray(e.outrasPessoas)) {
    e.outrasPessoas = [];
    if (e.pessoaOutroMarcado && String(e.pessoaOutro || '').trim()) {
      e.outrasPessoas.push({ nome: String(e.pessoaOutro).trim(), qtd: '' });
    }
  }
  if (!Array.isArray(e.pessoas)) e.pessoas = [];
  if (!Array.isArray(e.talhoes)) e.talhoes = [];
  if (!Array.isArray(e.aplicadores)) e.aplicadores = [];
  if (!Array.isArray(e.produtos) || !e.produtos.length) {
    e.produtos = [{ insumo: '', nome: '', qtd: '', unidade: '' }];
  }
  if (typeof e.unidadeProducaoOutro !== 'string') e.unidadeProducaoOutro = '';
  if (e.medida !== 'quilos') e.medida = UNIDADE_COLHEITA;
  if (!e.pessoasIniciadas && !e.pessoas.length && !e.outrasPessoas.length) {
    e.pessoas = pessoasPadrao();
    e.pessoasIniciadas = true;
  }
  return e;
}

function pessoasValidasMarcadas() {
  const validos = usandoPessoasEquipe()
    ? new Set(lista('pessoas').map((x) => x.id))
    : new Set(lista('trabalhadores').map((x) => x.id).concat(usuario ? [usuario.id] : []));
  return (estado.pessoas || []).filter((id) => validos.has(id));
}

function temAlgumaPessoa() {
  if (pessoasValidasMarcadas().length > 0) return true;
  if ((estado.outrasPessoas || []).some((o) => String(o.nome || '').trim().length > 0)) return true;
  return Boolean(estado.pessoaOutroMarcado && String(estado.pessoaOutro || '').trim());
}

// Diz pelo nome o que ainda falta, junto do botão de conferir.
function atualizarProgressoFormulario() {
  const el = $('progresso-form');
  if (!el || !estado) return;
  const perfil = perfilServicoAtual();
  const temOutroTalhao = estado.talhaoOutroMarcado && Boolean(estado.talhaoOutro.trim());
  const areaOk = estado.area === OUTRO
    ? Boolean(estado.areaOutro.trim())
    : Boolean(estado.area);
  const talhaoOk = estado.area === OUTRO
    ? Boolean(estado.talhaoOutro.trim())
    : talhoesValidosMarcados().length > 0 || temOutroTalhao;
  const partes = [
    ['o que você fez', estado.operacao === OUTRO
      ? Boolean(estado.operacaoOutro.trim())
      : Boolean(estado.operacao)],
    [areaOk ? 'o talhão' : 'onde foi', areaOk && talhaoOk],
    [perfil.colheita ? 'quem colheu' : 'quem trabalhou', temAlgumaPessoa()],
  ];
  if (perfil.usaInsumo === true) {
    partes.push(['o produto e quanto gastou', estado.produtos.length > 0 && estado.produtos.every((p) => {
      const temNome = p.insumo === OUTRO ? Boolean(p.nome.trim()) : Boolean(p.insumo);
      const q = numero(p.qtd);
      return temNome && q !== null && !Number.isNaN(q) && q > 0;
    })]);
  }
  if (perfil.equipamento === 'obrigatorio') {
    partes.push(['o equipamento', estado.aplicadores.length > 0 ||
      (estado.aplicadorOutroMarcado && Boolean(estado.aplicadorOutro.trim()))]);
  }
  const faltam = partes.filter(([, ok]) => !ok).map(([nome]) => nome);
  const texto = faltam.length ? 'Falta dizer ' + juntar(faltam) + '.' : '';
  if (el.textContent !== texto) el.textContent = texto;
  el.hidden = !texto;
}

function salvarRascunho() {
  if (estado) gravarLocal(CHAVE_RASCUNHO, estado);
  atualizarProgressoFormulario();
}

function rascunhoTemConteudo(e) {
  if (!e) return false;
  return Boolean(
    e.area ||
    (e.talhoes && e.talhoes.length) ||
    e.operacao ||
    e.operacaoOutro ||
    (e.aplicadores && e.aplicadores.length) ||
    (e.produtos && e.produtos.some((p) => p.insumo || p.qtd)) ||
    (e.outrasPessoas && e.outrasPessoas.some((o) => o.nome || o.qtd)) ||
    (e.quantidades && Object.values(e.quantidades).some((v) => String(v || '').trim())) ||
    e.tanques ||
    e.observacao,
  );
}

function aplicarVisibilidadePerfil() {
  const perfil = perfilServicoAtual();

  // Produtos
  const blocoProdutos = $('bloco-produtos');
  const dicaProdOpc = $('dica-produtos-opcional');
  if (perfil.usaInsumo === true) {
    blocoProdutos.hidden = false;
    dicaProdOpc.hidden = true;
  } else if (perfil.ehOutro) {
    blocoProdutos.hidden = false;
    dicaProdOpc.hidden = false;
  } else {
    blocoProdutos.hidden = true;
    dicaProdOpc.hidden = true;
  }

  // Equipamentos (move o mesmo nó #conteudo-equipamentos para evitar IDs duplicados)
  const blocoEquip = $('bloco-equipamentos');
  const conteudoEquip = $('conteudo-equipamentos');
  const detEquip = $('detalhes-equipamentos');
  const corpoOpc = $('conteudo-equipamentos-opcional');
  if (perfil.equipamento === 'obrigatorio') {
    blocoEquip.hidden = false;
    detEquip.hidden = true;
    if (conteudoEquip.parentElement !== blocoEquip) {
      blocoEquip.insertBefore(conteudoEquip, detEquip);
    }
  } else if (perfil.equipamento === 'opcional') {
    blocoEquip.hidden = false;
    detEquip.hidden = false;
    if (conteudoEquip.parentElement !== corpoOpc) {
      corpoOpc.appendChild(conteudoEquip);
    }
    const jaMarcou = (estado.aplicadores && estado.aplicadores.length > 0) || estado.aplicadorOutroMarcado;
    if (jaMarcou) detEquip.open = true;
  } else {
    blocoEquip.hidden = true;
  }

  // Tanques e chuva só em serviço com produto (ou Outro serviço)
  const mostrarProdutoDetalhes = usaDetalhesProduto();
  $('bloco-tanques').hidden = !mostrarProdutoDetalhes;
  $('bloco-choveu').hidden = !mostrarProdutoDetalhes;
  if (!mostrarProdutoDetalhes) {
    $('campo-horas').hidden = true;
    $('dica-chuva').hidden = true;
  } else {
    $('campo-horas').hidden = estado.choveu !== 'sim';
    atualizarDicaChuva();
  }

  $('bloco-medida').hidden = !perfil.colheita;
  if (perfil.colheita) {
    $('titulo-pessoas').textContent = 'Quem colheu e quanto?';
    $('dica-pessoas').textContent = 'Toque no nome e escreva quanto a pessoa colheu. Se não souber, deixe em branco.';
    mostrarMedida();
  } else if (perfil.contaProducao) {
    $('titulo-pessoas').textContent = 'Quem trabalhou e quanto cada um fez?';
    $('dica-pessoas').textContent = 'Marque quem trabalhou. A quantidade é opcional.';
  } else {
    $('titulo-pessoas').textContent = perfil.usaInsumo === true ? 'Quem aplicou?' : 'Quem trabalhou?';
    $('dica-pessoas').textContent = 'Marque todos.';
  }

  // Aviso de vários talhões
  const multi = perfil.contaProducao && temMaisDeUmTalhao();
  $('aviso-multi-talhao').hidden = !multi;

  // Campo de operação Outro
  $('campo-operacao-outro').hidden = estado.operacao !== OUTRO;
  $('unidade-producao-outro').value = estado.unidadeProducaoOutro || '';

  mostrarServicoEscolhido();

  // Atualiza caixas de quantidade e total sem perder valores digitados
  atualizarSecaoPessoas();
}

function montarFormulario(novo, manterPosEnvio) {
  if (!cadastro) {
    mensagem('Abra esta tela uma vez com sinal para baixar as listas.', 'erro');
    cadastro = {
      areas: [],
      talhoes: [],
      operacoes: [],
      pessoas: [],
      aplicadores: [],
      insumos: [],
      trabalhadores: [],
      unidades: ['L', 'mL', 'kg', 'g'],
      unidadesProducao: UNIDADES_PRODUCAO_PADRAO,
      categoriasServico: CATEGORIAS_PADRAO,
    };
  }
  const guardado = novo ? null : lerLocal(CHAVE_RASCUNHO, null);
  const temGuardadoDoUsuario = guardado && guardado.usuarioId === usuario.id;
  estado = temGuardadoDoUsuario
    ? migrarRascunho(Object.assign(estadoVazio(), guardado))
    : estadoVazio();
  if (!manterPosEnvio && $('pos-envio')) {
    $('pos-envio').hidden = true;
  }
  $('aviso-rascunho').hidden = !rascunhoTemConteudo(temGuardadoDoUsuario ? guardado : null);
  for (const e of document.querySelectorAll('.com-erro')) e.classList.remove('com-erro');

  $('data').value = estado.data;
  $('data').max = hoje();
  $('data').min = '2000-01-01';
  atualizarAtalhosData();
  montarUnidadesProducaoOutro();
  montarOperacoes();
  montarAreas();
  montarMarcarAplicadores();
  montarPessoas();
  desenharProdutos();
  $('tanques').value = estado.tanques;
  $('choveu').value = estado.choveu === 'sim' ? 'sim' : 'nao';
  $('horas-chuva').value = estado.horas;
  $('observacao').value = estado.observacao;
  erroFoto('');
  aplicarVisibilidadePerfil();
  atualizarProgressoFormulario();
  carregarFotosRascunho();
}

function descreverAplicador(a) {
  const extras = [];
  if (a.capacidadeLitros != null) extras.push(formatarNumero(a.capacidadeLitros, 1) + ' L');
  if (a.capacidadeKg != null) extras.push(formatarNumero(a.capacidadeKg, 1) + ' kg');
  return a.nome + (extras.length ? ' (máx. ' + extras.join(' / ') + ')' : '');
}

// ---------------- Serviço ----------------

function montarUnidadesProducaoOutro() {
  const sel = $('unidade-producao-outro');
  sel.replaceChildren();
  opcao(sel, '', 'Não conta produção');
  const unidades = lista('unidadesProducao').length ? lista('unidadesProducao') : UNIDADES_PRODUCAO_PADRAO;
  for (const u of unidades) opcao(sel, u, u);
  sel.value = estado.unidadeProducaoOutro || '';
}

// O serviço mudou: refaz o que depende de ele ser colheita ou não.
function aoTrocarDeServico() {
  const naColheita = perfilServicoAtual().colheita;
  if (!estado.pessoasEscolhidas) estado.pessoas = pessoasPadrao(naColheita);
  if (naColheita && temMaisDeUmTalhao()) {
    estado.talhoes = [];
    estado.talhaoOutroMarcado = false;
  }
  desenharTalhoes();
  montarPessoas();
  aplicarVisibilidadePerfil();
  salvarRascunho();
}

// Na colheita, a escolha entre alqueires e quilos fica guardada: quem usa a
// balança usa todo dia.
function escolherMedida(medida) {
  if (!estado) return;
  estado.medida = medida;
  gravarLocal(CHAVE_MEDIDA, medida);
  aplicarVisibilidadePerfil();
  salvarRascunho();
}

function mostrarMedida() {
  $('medida-alqueires').setAttribute('aria-pressed', emQuilos() ? 'false' : 'true');
  $('medida-quilos').setAttribute('aria-pressed', emQuilos() ? 'true' : 'false');
  const el = $('peso-do-alqueire');
  const talhao = acharPorId('talhoes', talhoesValidosMarcados()[0]);
  el.hidden = !emQuilos() || !talhao;
  if (el.hidden) return;
  const peso = kgPorAlqueire(talhao.id);
  el.textContent = peso
    ? 'No talhão ' + talhao.nome + ', 1 alqueire pesa ' + formatarNumero(peso, 2) + ' kg.'
    : 'O talhão ' + talhao.nome + ' ainda está sem o peso do alqueire. Pode anotar os quilos: a conta fica para o escritório.';
}

function selecionarOperacao(valor) {
  if (!estado) return;
  estado.operacao = String(valor || '');
  aoTrocarDeServico();
  // A lista some e a página encolhe: volta para a pergunta, para a resposta
  // e a pergunta seguinte ficarem à vista.
  $('bloco-trabalho').scrollIntoView({ block: 'start' });
  if (estado.operacao === OUTRO) $('operacao-outro').focus({ preventScroll: true });
}

// Depois de escolher, a lista dá lugar ao serviço escolhido e ao "Trocar".
function mostrarServicoEscolhido() {
  const escolheu = Boolean(estado.operacao);
  $('servico-escolhido').hidden = !escolheu;
  $('lista-servicos').hidden = escolheu;
  $('servico-escolhido-nome').textContent = estado.operacao === OUTRO
    ? 'Outro serviço'
    : (escolheu ? nomeDe('operacoes', estado.operacao) : '');
}

function trocarServico() {
  if (!estado) return;
  estado.operacao = '';
  aoTrocarDeServico();
  $('bloco-trabalho').scrollIntoView({ block: 'start' });
}

function montarOperacoes() {
  const ops = lista('operacoes');
  if (estado.operacao && estado.operacao !== OUTRO && !acharPorId('operacoes', estado.operacao)) {
    estado.operacao = '';
  }
  $('operacao-outro').value = estado.operacaoOutro;

  const container = $('lista-servicos');
  container.replaceChildren();
  const categoriasOrdem = lista('categoriasServico').length ? lista('categoriasServico') : CATEGORIAS_PADRAO;
  const grupos = new Map();
  for (const c of categoriasOrdem) grupos.set(c, []);
  if (!grupos.has('Outros')) grupos.set('Outros', []);
  for (const o of ops) {
    const cat = o.categoria || 'Aplicação';
    if (!grupos.has(cat)) grupos.set(cat, []);
    grupos.get(cat).push(o);
  }

  for (const [cat, itens] of grupos.entries()) {
    const ehOutros = cat === 'Outros';
    if (!itens.length && !ehOutros) continue;
    const titulo = document.createElement('p');
    titulo.className = 'servicos__categoria';
    titulo.textContent = cat;
    const grade = document.createElement('div');
    grade.className = 'servicos';
    for (const o of itens) grade.appendChild(botaoDoServico(String(o.id), o.nome));
    if (ehOutros) grade.appendChild(botaoDoServico(OUTRO, 'Outro serviço'));
    container.append(titulo, grade);
  }
}

function botaoDoServico(valor, nome) {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = 'botao servico-cartao';
  b.dataset.operacao = valor;
  b.textContent = nome;
  b.addEventListener('click', () => selecionarOperacao(valor));
  return b;
}

// ---------------- Área e talhões ----------------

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
  const daArea = new Set(talhoesDaArea().map((t) => t.id));
  estado.talhoes = estado.talhoes.filter((id) => daArea.has(id));
  if (nova === OUTRO) estado.talhaoOutroMarcado = true;
  desenharTalhoes();
  aplicarVisibilidadePerfil();
  salvarRascunho();
}

function desenharTalhoes() {
  const caixa = $('lista-talhoes');
  caixa.replaceChildren();
  const areaOutra = estado.area === OUTRO;
  $('campo-area-outro').hidden = !areaOutra;
  $('cabecalho-talhoes').hidden = !estado.area;
  if (!estado.area) {
    avisoVazio(caixa, 'Escolha a área para ver os talhões dela.');
    $('campo-talhao-outro').hidden = true;
    $('marcar-area').hidden = true;
    atualizarResumoTalhoes();
    return;
  }
  const visiveis = talhoesDaArea();
  // Na colheita é um talhão por vez: o peso do alqueire muda de um para outro.
  const umPorVez = perfilServicoAtual().colheita;
  $('titulo-talhoes').textContent = umPorVez ? 'Qual talhão?' : 'Quais talhões?';
  if (areaOutra) {
    avisoVazio(caixa, 'Área fora da lista: escreva o nome do talhão abaixo.');
  } else if (!visiveis.length) {
    avisoVazio(caixa, 'Esta área ainda não tem talhão na lista. Use "Outro talhão".');
  }
  for (const t of visiveis) {
    const detalhe = t.plantas
      ? formatarNumero(t.hectares, 2) + ' ha, ' + formatarNumero(t.plantas, 0) + ' plantas'
      : formatarNumero(t.hectares, 2) + ' ha';
    caixa.appendChild(caixaDeMarcar('talhao', t.id,
      t.nome + ' (' + detalhe + ')',
      estado.talhoes.includes(t.id),
      (marcado) => {
        estado.talhoes = umPorVez ? [] : estado.talhoes.filter((x) => x !== t.id);
        if (marcado) estado.talhoes.push(t.id);
        if (umPorVez) {
          estado.talhaoOutroMarcado = false;
          $('campo-talhao-outro').hidden = true;
        }
        atualizarBotaoMarcarArea();
        atualizarResumoTalhoes();
        aplicarVisibilidadePerfil();
        salvarRascunho();
      }, { umPorVez: umPorVez }));
  }
  if (areaOutra) {
    estado.talhaoOutroMarcado = true;
    $('campo-talhao-outro').hidden = false;
  } else {
    caixa.appendChild(caixaDeMarcar('talhao-outro', OUTRO, 'Outro talhão (não está na lista)',
      estado.talhaoOutroMarcado, (marcado) => {
        if (umPorVez) estado.talhoes = [];
        estado.talhaoOutroMarcado = marcado;
        $('campo-talhao-outro').hidden = !marcado;
        atualizarResumoTalhoes();
        aplicarVisibilidadePerfil();
        salvarRascunho();
        if (marcado) $('talhao-outro').focus();
      }, { umPorVez: umPorVez }));
    $('campo-talhao-outro').hidden = !estado.talhaoOutroMarcado;
  }
  $('talhao-outro').value = estado.talhaoOutro;
  atualizarBotaoMarcarArea();
  atualizarResumoTalhoes();
}

// Com umPorVez, marcar uma opção desmarca as outras do mesmo grupo.
function caixaDeMarcar(nome, valor, texto, marcado, aoMudar, { umPorVez = false } = {}) {
  const l = document.createElement('label');
  l.className = 'marcar';
  const c = document.createElement('input');
  c.type = umPorVez ? 'radio' : 'checkbox';
  c.name = umPorVez ? 'talhao-da-colheita' : nome;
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
  if (visiveis.length < 2 || perfilServicoAtual().colheita) { botao.hidden = true; return; }
  const todos = visiveis.every((t) => estado.talhoes.includes(t.id));
  botao.textContent = todos ? 'Desmarcar todos' : 'Marcar todos';
  botao.hidden = false;
}

function alternarMarcarArea() {
  const visiveis = talhoesDaArea();
  const todos = visiveis.every((t) => estado.talhoes.includes(t.id));
  estado.talhoes = todos ? [] : visiveis.map((t) => t.id);
  desenharTalhoes();
  aplicarVisibilidadePerfil();
  salvarRascunho();
}

// ---------------- Equipamentos ----------------

function montarMarcarAplicadores() {
  const caixa = $('lista-aplicadores');
  caixa.replaceChildren();
  const itens = lista('aplicadores');
  const validos = new Set(itens.map((i) => i.id));
  estado.aplicadores = (estado.aplicadores || []).filter((id) => validos.has(id));
  if (!itens.length) avisoVazio(caixa, 'Nada na lista ainda. Use "Outro".');
  for (const i of itens) {
    caixa.appendChild(caixaDeMarcar('aplicadores', i.id, descreverAplicador(i),
      estado.aplicadores.includes(i.id), (marcado) => {
        estado.aplicadores = estado.aplicadores.filter((x) => x !== i.id);
        if (marcado) estado.aplicadores.push(i.id);
        salvarRascunho();
      }));
  }
  caixa.appendChild(caixaDeMarcar('aplicadores-outro', OUTRO,
    'Outro equipamento (não está na lista)', estado.aplicadorOutroMarcado, (marcado) => {
      estado.aplicadorOutroMarcado = marcado;
      $('campo-aplicador-outro').hidden = !marcado;
      salvarRascunho();
      if (marcado) $('aplicador-outro').focus();
    }));
  $('campo-aplicador-outro').hidden = !estado.aplicadorOutroMarcado;
  $('aplicador-outro').value = estado.aplicadorOutro;
}

// ---------------- Pessoas e quantidade opcional ----------------

// Fixo é o comum. Temporário também fica sem: na colheita seria a lista toda.
const ROTULO_VINCULO = { diarista: ' (diarista)', empreita: ' (empreita)' };

function pessoasDaLista() {
  if (usandoPessoasEquipe()) {
    const arr = lista('pessoas').slice();
    arr.sort((a, b) => (a.euMesmo === b.euMesmo ? a.nome.localeCompare(b.nome) : (a.euMesmo ? -1 : 1)));
    return arr;
  }
  const arr = lista('trabalhadores').slice();
  if (usuario && !arr.some((p) => p.id === usuario.id)) arr.unshift({ id: usuario.id, nome: usuario.nome });
  arr.sort((a, b) => (usuario && a.id === usuario.id ? -1 : usuario && b.id === usuario.id ? 1 : a.nome.localeCompare(b.nome)));
  return arr;
}

function montarPessoas() {
  const caixa = $('lista-pessoas-aplicaram');
  caixa.replaceChildren();
  const pessoas = pessoasDaLista();
  const validos = new Set(pessoas.map((p) => p.id));
  estado.pessoas = (estado.pessoas || []).filter((id) => validos.has(id));
  if (!pessoas.length) avisoVazio(caixa, 'Ainda não há pessoas na lista. Use "Outra pessoa, fora da lista".');

  const mostrarQtd = deveMostrarQuantidadePessoa();

  for (const p of pessoas) {
    const ehVoce = Boolean(p.euMesmo || (!usandoPessoasEquipe() && usuario && p.id === usuario.id));
    const marcado = estado.pessoas.includes(p.id);
    const linha = document.createElement('div');
    linha.className = 'pessoa-linha';
    linha.dataset.pessoaId = String(p.id);
    linha.dataset.busca = semAcento(p.nome);

    const rotulo = ehVoce ? p.nome + ' (você)' : p.nome + (ROTULO_VINCULO[p.vinculo] || '');
    const checkLabel = caixaDeMarcar('pessoas', p.id, rotulo, marcado, (m) => {
      estado.pessoas = estado.pessoas.filter((x) => x !== p.id);
      if (m) estado.pessoas.push(p.id);
      estado.pessoasEscolhidas = true;
      const boxQtd = linha.querySelector('.pessoa-qtd');
      boxQtd.hidden = !(m && deveMostrarQuantidadePessoa());
      // Na colheita se anota muita gente: o cursor já vai para a quantidade.
      if (!boxQtd.hidden && perfilServicoAtual().colheita) boxQtd.querySelector('input').focus();
      atualizarTotalTurma();
      salvarRascunho();
    });
    linha.appendChild(checkLabel);

    const boxQtd = document.createElement('label');
    boxQtd.className = 'pessoa-qtd';
    boxQtd.hidden = !(marcado && mostrarQtd);
    const rotQtd = document.createElement('span');
    rotQtd.className = 'pessoa-qtd__rotulo';
    const inputQtd = document.createElement('input');
    inputQtd.type = 'text';
    inputQtd.inputMode = 'decimal';
    inputQtd.enterKeyHint = 'next';
    inputQtd.className = 'pessoa-qtd__entrada';
    inputQtd.value = estado.quantidades[String(p.id)] || '';
    inputQtd.addEventListener('input', () => {
      estado.quantidades[String(p.id)] = inputQtd.value;
      atualizarTotalTurma();
      salvarRascunho();
    });
    inputQtd.addEventListener('keydown', irParaOProximo);
    boxQtd.append(rotQtd, inputQtd);
    linha.appendChild(boxQtd);

    caixa.appendChild(linha);
  }

  $('campo-buscar-pessoa').hidden = pessoas.length <= MUITAS_PESSOAS;
  $('buscar-pessoa').value = '';
  filtrarPessoas();
  desenharOutrasPessoas();
  atualizarSecaoPessoas();
}

// Esconde quem não tem o texto da busca no nome. Quem já foi marcado e saiu da
// vista continua marcado: o total embaixo conta todo mundo.
function filtrarPessoas() {
  const termo = semAcento($('buscar-pessoa').value.trim());
  const linhas = [...document.querySelectorAll('#lista-pessoas-aplicaram .pessoa-linha')];
  for (const linha of linhas) linha.hidden = !linha.dataset.busca.includes(termo);
  $('ninguem-com-esse-nome').hidden = !linhas.length || linhas.some((l) => !l.hidden);
}

// "Próximo" no teclado do celular: com busca, volta para ela e o nome seguinte
// já pode ser escrito; sem busca, vai para a próxima quantidade à vista.
function irParaOProximo(evento) {
  if (evento.key !== 'Enter') return;
  evento.preventDefault();
  const busca = $('buscar-pessoa');
  if (busca.value) {
    busca.value = '';
    filtrarPessoas();
    busca.focus();
    return;
  }
  const campos = [...document.querySelectorAll('#bloco-pessoas .pessoa-qtd__entrada')]
    .filter((c) => c.offsetParent !== null);
  const proximo = campos[campos.indexOf(evento.target) + 1];
  if (proximo) proximo.focus();
  else evento.target.blur();
}

function desenharOutrasPessoas() {
  const caixa = $('lista-outras-pessoas');
  caixa.replaceChildren();
  const mostrarQtd = deveMostrarQuantidadePessoa();
  const outras = estado.outrasPessoas || [];

  outras.forEach((op, idx) => {
    const card = document.createElement('div');
    card.className = 'outra-pessoa';
    const topo = document.createElement('div');
    topo.className = 'lado-a-lado';
    const tit = document.createElement('span');
    tit.className = 'outra-pessoa__titulo';
    tit.textContent = outras.length > 1 ? 'Outra pessoa (' + (idx + 1) + ')' : 'Outra pessoa';
    const rem = document.createElement('button');
    rem.type = 'button';
    rem.className = 'botao botao--perigo';
    rem.textContent = 'Tirar';
    rem.addEventListener('click', () => {
      estado.outrasPessoas.splice(idx, 1);
      desenharOutrasPessoas();
      atualizarTotalTurma();
      salvarRascunho();
    });
    topo.append(tit, rem);

    const labNome = document.createElement('label');
    labNome.className = 'campo-form';
    const rotNome = document.createElement('span');
    rotNome.className = 'campo-form__rotulo';
    rotNome.textContent = 'Nome';
    const inNome = document.createElement('input');
    inNome.type = 'text';
    inNome.maxLength = 80;
    inNome.className = 'campo-form__entrada outra-pessoa__nome';
    inNome.placeholder = 'Ex.: Beltrano da diária';
    inNome.value = op.nome || '';
    inNome.addEventListener('input', () => {
      op.nome = inNome.value;
      salvarRascunho();
    });
    labNome.append(rotNome, inNome);

    const boxQtd = document.createElement('label');
    boxQtd.className = 'pessoa-qtd outra-pessoa__qtd-box';
    boxQtd.hidden = !mostrarQtd;
    const rotQtd = document.createElement('span');
    rotQtd.className = 'pessoa-qtd__rotulo';
    rotQtd.textContent = perguntaDaMedida(unidadeDigitada());
    const inQtd = document.createElement('input');
    inQtd.type = 'text';
    inQtd.inputMode = 'decimal';
    inQtd.enterKeyHint = 'next';
    inQtd.className = 'pessoa-qtd__entrada outra-pessoa__qtd';
    inQtd.placeholder = 'se souber';
    inQtd.value = op.qtd || '';
    inQtd.addEventListener('input', () => {
      op.qtd = inQtd.value;
      atualizarTotalTurma();
      salvarRascunho();
    });
    inQtd.addEventListener('keydown', irParaOProximo);
    boxQtd.append(rotQtd, inQtd);

    card.append(topo, labNome, boxQtd);
    caixa.appendChild(card);
  });
}

function adicionarOutraPessoa() {
  if (!estado) return;
  if (!Array.isArray(estado.outrasPessoas)) estado.outrasPessoas = [];
  if (pessoasValidasMarcadas().length + estado.outrasPessoas.length >= MAX_PESSOAS) {
    mensagem('No máximo ' + MAX_PESSOAS + ' pessoas por lançamento.', 'erro');
    return;
  }
  estado.outrasPessoas.push({ nome: '', qtd: '' });
  estado.pessoasEscolhidas = true;
  desenharOutrasPessoas();
  salvarRascunho();
  const ultimo = $('lista-outras-pessoas').lastElementChild;
  if (ultimo) {
    const input = ultimo.querySelector('.outra-pessoa__nome');
    if (input) input.focus();
  }
}

function atualizarSecaoPessoas() {
  const perfil = perfilServicoAtual();
  const mostrarQtd = deveMostrarQuantidadePessoa();
  const unidade = unidadeDigitada();
  $('lista-pessoas-aplicaram').classList.toggle('lista-marcar--colheita', perfil.colheita);

  for (const linha of document.querySelectorAll('#lista-pessoas-aplicaram .pessoa-linha')) {
    const id = linha.dataset.pessoaId;
    const marcado = estado.pessoas.some((x) => String(x) === id);
    const boxQtd = linha.querySelector('.pessoa-qtd');
    boxQtd.hidden = !(marcado && mostrarQtd);
    boxQtd.querySelector('.pessoa-qtd__rotulo').textContent = perguntaDaMedida(unidade);
    // Na colheita a pergunta fica escondida e a medida aparece no campo.
    boxQtd.querySelector('.pessoa-qtd__entrada').placeholder = !perfil.colheita
      ? 'se souber'
      : unidade === 'quilos' ? 'kg' : unidade;
  }

  for (const boxQtd of document.querySelectorAll('#lista-outras-pessoas .outra-pessoa__qtd-box')) {
    boxQtd.hidden = !mostrarQtd;
    const rot = boxQtd.querySelector('.pessoa-qtd__rotulo');
    if (rot) rot.textContent = perguntaDaMedida(unidade);
  }

  atualizarTotalTurma();
}

function atualizarTotalTurma() {
  const el = $('total-turma');
  if (!el || !estado) return;
  const perfil = perfilServicoAtual();
  if (!perfil.contaProducao || temMaisDeUmTalhao()) {
    el.hidden = true;
    el.textContent = '';
    return;
  }
  let soma = 0;
  let quantos = 0;
  for (const texto of pessoasValidasMarcadas().map((id) => estado.quantidades[String(id)])
    .concat((estado.outrasPessoas || []).map((op) => op.qtd))) {
    const n = numero(texto);
    if (n !== null && !Number.isNaN(n) && n > 0) {
      soma += n;
      quantos++;
    }
  }
  if (!quantos) {
    el.hidden = true;
    el.textContent = '';
    return;
  }
  const partes = [comUnidade(soma, unidadeDigitada())];
  if (emQuilos()) partes.push(pertoDeAlqueires(soma, talhoesValidosMarcados()));
  if (perfil.colheita) partes.push(contar(quantos, 'pessoa', 'pessoas'));
  el.textContent = 'Total da turma: ' + partes.filter(Boolean).join(', ');
  el.hidden = false;
}

// ---------------- Produtos ----------------

const ROTULO_UNIDADE = {
  L: 'Litros (L)',
  mL: 'Mililitros (mL)',
  kg: 'Quilos (kg)',
  g: 'Gramas (g)',
};

const ALERTA_POR_HA = 50;
const ALERTA_POR_HA_ADUBO_SOLIDO = 1000;
const PALAVRAS_DE_ADUBO = /fertiliz|adubo|corretiv|calcario|gesso|ureia|npk|esterco|composto|potassio|fosfato/;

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
  if (!marcados.length || perfilServicoAtual().colheita) {
    resumo.hidden = true;
    atualizarPreviasDose();
    return;
  }
  const ha = marcados.reduce((s, t) => s + Number(t.hectares || 0), 0);
  resumo.textContent = contar(marcados.length, 'talhão marcado', 'talhões marcados') +
    ', ' + formatarNumero(ha, 2) + ' ha';
  resumo.hidden = false;
  atualizarPreviasDose();
}

function avisoVazio(pai, texto) {
  const p = document.createElement('p');
  p.className = 'vazio';
  p.textContent = texto;
  pai.appendChild(p);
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
    atualizarPreviasDose();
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

// O sistema guarda até [casas] casas depois da vírgula. Um número menor que
// isso viraria zero, e o servidor recusa: avisa já, sem esperar o envio.
function pequenoDemais(valor, casas) {
  return valor > 0 && Math.round(valor * 10 ** casas) === 0;
}

function validarQtdProducao(texto, nomePessoa) {
  const n = numero(texto);
  if (n === null) return null;
  if (Number.isNaN(n)) {
    throw new ErroFormulario('Quantidade de ' + nomePessoa + ': "' + texto + '" não é um número válido.', 'bloco-pessoas');
  }
  if (!(n > 0)) {
    throw new ErroFormulario('Quantidade de ' + nomePessoa + ' precisa ser maior que zero (ou deixe em branco).', 'bloco-pessoas');
  }
  if (n > LIMITE_PRODUCAO) {
    throw new ErroFormulario('Quantidade de ' + nomePessoa + ' grande demais (máximo 1.000.000).', 'bloco-pessoas');
  }
  if (pequenoDemais(n, 2)) {
    throw new ErroFormulario('Quantidade de ' + nomePessoa + ' pequena demais: o menor é 0,01. Confira a vírgula.', 'bloco-pessoas');
  }
  return n;
}

function montarLancamento() {
  const e = estado;
  const perfil = perfilServicoAtual();
  const d = { usuarioId: usuario.id };
  if (!/^\d{4}-\d{2}-\d{2}$/.test(e.data || '')) throw new ErroFormulario('Escolha o dia do serviço.', 'bloco-data');
  if (e.data > hoje()) throw new ErroFormulario('O dia do serviço não pode ser depois de hoje.', 'bloco-data');
  if (e.data < '2000-01-01') throw new ErroFormulario('Confira o ano do dia do serviço.', 'bloco-data');
  d.data = e.data;

  // 1. O que você fez?
  if (!e.operacao) throw new ErroFormulario('Escolha o serviço feito.', 'bloco-trabalho');
  if (e.operacao === OUTRO) {
    d.operacaoOutro = textoOutro(e.operacaoOutro, 'qual foi o serviço', 'bloco-trabalho');
    if (e.unidadeProducaoOutro) d.unidadeProducaoOutro = e.unidadeProducaoOutro;
  } else {
    d.operacaoId = Number(e.operacao);
  }

  // 2. Onde
  if (!e.area) throw new ErroFormulario('Escolha a área onde trabalhou.', 'bloco-onde');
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

  // 3. Pessoas e produção opcional
  const multiTalhao = temMaisDeUmTalhao();
  if (perfil.colheita && multiTalhao) {
    throw new ErroFormulario('Na colheita, escolha um talhão por vez.', 'bloco-onde');
  }
  const incluirQtd = perfil.contaProducao && !multiTalhao;
  const campoQtd = emQuilos() ? 'pesoKg' : 'quantidade';

  if (usandoPessoasEquipe()) {
    const pessoasPayload = [];
    const vistosPessoa = new Set();
    for (const id of pessoasValidasMarcadas()) {
      if (vistosPessoa.has(id)) continue;
      vistosPessoa.add(id);
      const item = { pessoaId: Number(id) };
      if (incluirQtd) {
        const q = validarQtdProducao(e.quantidades[String(id)], nomeDe('pessoas', id));
        if (q !== null) item[campoQtd] = q;
      }
      pessoasPayload.push(item);
    }
    for (const op of (e.outrasPessoas || [])) {
      const nome = String(op.nome || '').trim();
      const qtdTxt = String(op.qtd || '').trim();
      if (!nome && !qtdTxt) continue;
      if (!nome) throw new ErroFormulario('Escreva o nome de "Outra pessoa" (ou toque em "Tirar").', 'bloco-pessoas');
      if (nome.length > 80) throw new ErroFormulario('Nome de "Outra pessoa" com até 80 letras.', 'bloco-pessoas');
      const item = { nomeOutro: nome };
      if (incluirQtd) {
        const q = validarQtdProducao(qtdTxt, nome);
        if (q !== null) item[campoQtd] = q;
      }
      pessoasPayload.push(item);
    }
    if (!pessoasPayload.length) {
      throw new ErroFormulario('Marque pelo menos uma pessoa (ou adicione "Outra pessoa").', 'bloco-pessoas');
    }
    if (pessoasPayload.length > MAX_PESSOAS) {
      throw new ErroFormulario('No máximo ' + MAX_PESSOAS + ' pessoas por lançamento.', 'bloco-pessoas');
    }
    d.pessoas = pessoasPayload;
  } else {
    // Fallback para servidor antigo sem cadastro.pessoas
    const marcados = pessoasValidasMarcadas();
    const outra = (e.outrasPessoas || []).map((o) => String(o.nome || '').trim()).filter(Boolean).join(', ');
    if (!marcados.length && !outra) {
      throw new ErroFormulario('Marque pelo menos uma pessoa.', 'bloco-pessoas');
    }
    d.trabalhadorIds = Array.from(new Set(marcados));
    if (outra) d.trabalhadorOutro = outra.slice(0, 120);
  }

  // 4. Equipamentos
  if (perfil.equipamento === 'nao') {
    d.aplicadorIds = [];
  } else {
    d.aplicadorIds = e.aplicadores.filter((id) => acharPorId('aplicadores', id));
    if (e.aplicadorOutroMarcado) {
      d.aplicadorOutro = textoOutro(e.aplicadorOutro, 'qual equipamento', 'bloco-equipamentos');
    }
    if (perfil.equipamento === 'obrigatorio' && !d.aplicadorIds.length && !d.aplicadorOutro) {
      throw new ErroFormulario('Marque pelo menos um equipamento (ou "Outro equipamento").', 'bloco-equipamentos');
    }
  }

  // 5. Produtos
  d.itens = [];
  if (perfil.usaInsumo === true || perfil.ehOutro) {
    const vistos = new Set();
    const obrigatorio = perfil.usaInsumo === true;
    e.produtos.forEach((p, i) => {
      const temAlgumaCoisa = Boolean(p.insumo || String(p.qtd || '').trim() || String(p.nome || '').trim());
      if (!obrigatorio && !temAlgumaCoisa) return;
      const n = e.produtos.length > 1 ? ' (produto ' + (i + 1) + ')' : '';
      if (!p.insumo) throw new ErroFormulario('Escolha o produto' + n + '.', 'bloco-produtos');
      const qtd = numero(p.qtd);
      if (qtd === null) throw new ErroFormulario('Diga quanto gastou' + n + '.', 'bloco-produtos');
      if (Number.isNaN(qtd)) throw new ErroFormulario('"' + p.qtd + '" não é um número' + n + '. Use só números e vírgula, ex.: 1,5', 'bloco-produtos');
      if (!(qtd > 0)) throw new ErroFormulario('A quantidade gasta precisa ser maior que zero' + n + '.', 'bloco-produtos');
      if (qtd > LIMITE_QTD) throw new ErroFormulario('Quantidade grande demais' + n + '. Confira.', 'bloco-produtos');
      if (pequenoDemais(qtd, 3)) throw new ErroFormulario('Quantidade pequena demais' + n + ': o menor é 0,001. Confira a vírgula e a medida.', 'bloco-produtos');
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
    if (obrigatorio && !d.itens.length) {
      throw new ErroFormulario('Informe pelo menos um produto.', 'bloco-produtos');
    }
  }

  // 6. Detalhes
  if (usaDetalhesProduto()) {
    const tanques = numero(e.tanques);
    if (tanques !== null) {
      if (Number.isNaN(tanques) || !(tanques > 0)) {
        throw new ErroFormulario('Bombas ou tanques: use um número maior que zero, ou deixe em branco.', 'bloco-tanques');
      }
      if (tanques > 999999) throw new ErroFormulario('Número de tanques grande demais. Confira.', 'bloco-tanques');
      if (pequenoDemais(tanques, 2)) throw new ErroFormulario('Número de tanques pequeno demais: o menor é 0,01. Confira a vírgula.', 'bloco-tanques');
      d.tanques = tanques;
    }
    if (e.choveu === 'sim') {
      const horas = numero(e.horas);
      if (horas !== null && (Number.isNaN(horas) || horas < 0 || horas > 9999)) {
        throw new ErroFormulario('Horas até a chuva: use um número, ex.: 2,5', 'campo-horas');
      }
      d.horasAteChuva = horas ?? 0;
    }
  }
  const obs = String(e.observacao || '').trim();
  if (obs) d.observacao = obs.slice(0, 255);
  return d;
}

function mediana(valores) {
  const ord = valores.slice().sort((a, b) => a - b);
  const meio = Math.floor(ord.length / 2);
  if (ord.length % 2 === 1) return ord[meio];
  return (ord[meio - 1] + ord[meio]) / 2;
}

function unidadeDeLancamento(d) {
  if (d.unidadeProducao) return d.unidadeProducao;
  if (d.unidadeProducaoOutro) return d.unidadeProducaoOutro;
  if (d.operacaoId) {
    const op = acharPorId('operacoes', d.operacaoId);
    if (op && op.unidadeProducao) return op.unidadeProducao;
  }
  return null;
}

// Em que estão os números de uma anotação: quilos da balança ou a medida do
// serviço.
function medidaDeLancamento(d) {
  return (d.pessoas || []).some((p) => p.pesoKg != null) ? 'quilos' : unidadeDeLancamento(d);
}

// Quanto a pessoa fez, na medida da anotação, ou null se não foi anotado.
function quantoFez(p) {
  const q = p.pesoKg ?? p.quantidade;
  return typeof q === 'number' && q > 0 ? q : null;
}

// Colheita com um número que quase sempre é engano: a vírgula ou a medida.
function avisosDaColheita(d, comNumero, unidade) {
  const avisos = [];
  const peso = (d.talhaoIds || []).length === 1 ? kgPorAlqueire(d.talhaoIds[0]) : null;
  const limite = cadastro && cadastro.alqueiresPorDia;
  for (const x of comNumero) {
    const alqueires = unidade === 'quilos' ? (peso ? x.qtd / peso : 0) : x.qtd;
    if (limite && alqueires > limite) {
      avisos.push(x.nome + ' está com ' + comUnidade(x.qtd, unidade) + ' num dia só. Confira o número.');
    }
  }
  // Num dia quase todo mundo passa de 1 alqueire.
  const umAlqueire = peso || (cadastro && cadastro.kgPorAlqueireMinimo) || 0;
  if (unidade === 'quilos' && comNumero.length && mediana(comNumero.map((x) => x.qtd)) < umAlqueire) {
    avisos.push('Os números estão em quilos, mas parecem alqueires. Confira em "Como você mediu?".');
  }
  return avisos;
}

// Avisos que não impedem o envio, só pedem atenção.
function avisosDoLancamento(d) {
  const avisos = [];
  const dias = (new Date(hoje()) - new Date(d.data)) / 86400000;
  if (dias > 30) avisos.push('O dia do serviço é de mais de um mês atrás. Está certo?');

  // Produção: > 3x mediana da turma ou > talhao.plantas
  const unidade = medidaDeLancamento(d);
  if (unidade && Array.isArray(d.pessoas) && d.pessoas.length) {
    const comNumero = d.pessoas
      .map((p) => ({
        nome: p.pessoaId ? nomeDe('pessoas', p.pessoaId) : (p.nomeOutro || 'Outra pessoa'),
        qtd: quantoFez(p),
      }))
      .filter((x) => x.qtd !== null);
    if (unidadeDeLancamento(d) === UNIDADE_COLHEITA) {
      avisos.push(...avisosDaColheita(d, comNumero, unidade));
    }
    if (comNumero.length === 2) {
      const [a, b] = comNumero[0].qtd <= comNumero[1].qtd
        ? [comNumero[0], comNumero[1]]
        : [comNumero[1], comNumero[0]];
      if (a.qtd > 0 && b.qtd > 3 * a.qtd) {
        avisos.push(
          b.nome + ' está com ' + comUnidade(b.qtd, unidade) +
          ', mais do que o triplo de ' + a.nome + ' (' + comUnidade(a.qtd, unidade) + '). Confira o número.',
        );
      }
    } else if (comNumero.length >= 3) {
      const med = mediana(comNumero.map((x) => x.qtd));
      for (const x of comNumero) {
        if (med > 0 && x.qtd > 3 * med) {
          avisos.push(
            x.nome + ' está com ' + comUnidade(x.qtd, unidade) +
            ', mais do que o triplo do resto da turma (perto de ' + comUnidade(med, unidade) +
            ' cada um). Confira o número.',
          );
        }
      }
    }
    const umTalhao = Array.isArray(d.talhaoIds) && d.talhaoIds.length === 1 && !d.talhaoOutro;
    if (umTalhao && comNumero.length > 0 && ['plantas', 'mudas', 'covas'].includes(unidade)) {
      const t = acharPorId('talhoes', d.talhaoIds[0]);
      if (t && t.plantas > 0) {
        const soma = comNumero.reduce((s, x) => s + x.qtd, 0);
        const maiores = comNumero.filter((x) => x.qtd > t.plantas);
        if (maiores.length > 0) {
          for (const m of maiores) {
            avisos.push(
              m.nome + ' tem ' + formatarNumero(m.qtd, 2) + ' ' + unidade +
              ', mais do que o total do talhão ' + t.nome + ' (' + formatarNumero(t.plantas, 0) + ' plantas). Confira.',
            );
          }
        } else if (soma > t.plantas) {
          avisos.push(
            'A soma da turma (' + formatarNumero(soma, 2) + ' ' + unidade +
            ') passou do total do talhão ' + t.nome + ' (' + formatarNumero(t.plantas, 0) + ' plantas). Confira.',
          );
        }
      }
    }
  }

  const ha = (d.talhaoIds || []).reduce((s, id) => s + Number((acharPorId('talhoes', id) || {}).hectares || 0), 0);
  if (ha > 0) {
    for (const i of (d.itens || [])) {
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
    .concat((d.pessoas || []).map((p) => p.nomeOutro))
    .concat((d.itens || []).map((i) => i.produtoOutro))
    .filter(Boolean);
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

function totalDeLancamento(d) {
  const partes = (d.pessoas || []).map(quantoFez).filter((q) => q !== null);
  return partes.length ? partes.reduce((s, q) => s + q, 0) : null;
}

// Quem trabalhou fica na tabela quando o serviço conta produção.
function mostraProducao(d) {
  return Boolean(unidadeDeLancamento(d)) && Array.isArray(d.pessoas) && d.pessoas.length > 0;
}

function descreverLancamento(d) {
  const linhas = [];
  linhas.push(['Serviço', d.operacaoId ? nomeDe('operacoes', d.operacaoId) : (d.operacaoOutro || '') + ' (outro)']);
  linhas.push(['Dia', diaEmTexto(d.data)]);
  linhas.push(['Área', d.areaId ? nomeDe('areas', d.areaId) : (d.areaOutro || '') + ' (outra)']);
  const talhoes = (d.talhaoIds || []).map((id) => nomeDe('talhoes', id));
  if (d.talhaoOutro) talhoes.push(d.talhaoOutro + ' (outro)');
  linhas.push([talhoes.length > 1 ? 'Talhões' : 'Talhão', talhoes.join(', ')]);
  const equip = (d.aplicadorIds || []).map((id) => nomeDe('aplicadores', id));
  if (d.aplicadorOutro) equip.push(d.aplicadorOutro + ' (outro)');
  if (equip.length) linhas.push([equip.length > 1 ? 'Equipamentos' : 'Equipamento', juntar(equip)]);
  if (Array.isArray(d.pessoas) && d.pessoas.length) {
    if (!mostraProducao(d)) {
      linhas.push(['Quem trabalhou', d.pessoas.map(nomePessoaLancamento).join(', ')]);
    }
  } else {
    const pessoas = (d.trabalhadorIds || []).map((id) =>
      (usuario && id === usuario.id) ? usuario.nome : nomeDe('trabalhadores', id));
    if (d.trabalhadorOutro) pessoas.push(d.trabalhadorOutro);
    if (pessoas.length) linhas.push(['Quem aplicou', pessoas.join(', ')]);
  }
  if (Array.isArray(d.itens) && d.itens.length) {
    linhas.push([d.itens.length > 1 ? 'Produtos' : 'Produto', d.itens.map((i) => nomeProduto(i) + ', ' +
      formatarNumero(i.quantidade, 3) + ' ' + i.unidade).join('; ')]);
  }
  if (d.tanques != null) linhas.push(['Tanques', formatarNumero(d.tanques, 2)]);
  if (d.horasAteChuva != null) {
    linhas.push(['Chuva', formatarNumero(d.horasAteChuva, 1) + ' h depois']);
  } else if (Array.isArray(d.itens) && d.itens.length) {
    linhas.push(['Chuva', 'não choveu']);
  }
  if (d.observacao) linhas.push(['Observação', d.observacao]);
  if (Array.isArray(d.fotos) && d.fotos.length) linhas.push(['Fotos', String(d.fotos.length)]);
  return linhas;
}

function renderizarTabelaProducaoConferir(d) {
  const bloco = $('bloco-producao-conferir');
  const tbody = $('corpo-conferir-producao');
  const tfoot = $('rodape-conferir-producao');
  tbody.replaceChildren();
  tfoot.replaceChildren();
  if (!mostraProducao(d)) {
    bloco.hidden = true;
    return;
  }
  const unidade = medidaDeLancamento(d);
  const colheita = unidadeDeLancamento(d) === UNIDADE_COLHEITA;
  $('coluna-quem').textContent = colheita ? 'Quem colheu' : 'Quem trabalhou';
  $('coluna-quanto').textContent = colheita ? 'Quanto colheu' : 'Quanto fez';
  for (const p of d.pessoas) {
    const tr = document.createElement('tr');
    const tdNome = document.createElement('td');
    tdNome.textContent = nomePessoaLancamento(p);
    const tdQtd = document.createElement('td');
    tdQtd.className = 'numero';
    const fez = quantoFez(p);
    tdQtd.textContent = fez === null ? 'não informado' : comUnidade(fez, unidade);
    tr.append(tdNome, tdQtd);
    tbody.appendChild(tr);
  }
  const total = totalDeLancamento(d);
  if (total !== null) {
    const trTot = document.createElement('tr');
    const th = document.createElement('th');
    th.textContent = 'Total da turma';
    const td = document.createElement('td');
    td.className = 'numero';
    td.textContent = comUnidade(total, unidade);
    const perto = unidade === 'quilos' ? pertoDeAlqueires(total, d.talhaoIds) : '';
    if (perto) {
      const conta = document.createElement('small');
      conta.textContent = perto;
      td.appendChild(conta);
    }
    trTot.append(th, td);
    tfoot.appendChild(trTot);
  }
  bloco.hidden = false;
}

function conferir(evento) {
  evento.preventDefault();
  let d;
  try { d = montarLancamento(); } catch (e) {
    mensagem(e.message, 'erro');
    destacar(e.bloco, e.message);
    return;
  }
  mensagem('');
  destacar(null);
  d.codigo = codigoNovo();
  if (fotosRascunho.length) {
    d.fotos = fotosRascunho.map((f) => f.codigo);
  }
  pronto = d;
  renderizarTabelaProducaoConferir(d);
  const dl = $('resumo-conferir');
  dl.replaceChildren();
  for (const [rotulo, valor] of descreverLancamento(d)) linhaResumo(dl, rotulo, valor);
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
  if (Array.isArray(d.fotos) && d.fotos.length && usuario) {
    const uid = usuario.id;
    const cod = d.codigo;
    fotosRascunho = [];
    desenharFotosRascunho();
    movendoFotos = movendoFotos.then(() => moverFotosEntreLancamentos(uid, RASCUNHO_FOTOS, cod));
  }
  ultimoEnviado = d;
  localStorage.removeItem(CHAVE_RASCUNHO);
  montarFormulario(true, true);
  $('pos-envio').hidden = false;
  contarDoUltimoEnvio(navigator.onLine);
  history.replaceState({ tela: 'tela-nova' }, '', '#nova');
  mostrarTela('tela-nova', true);
  mensagem('');
  atualizarAvisos();
  enviarFila();
}

// O recado depois de "Está certo, enviar" acompanha o que aconteceu com a
// anotação: enviando, com o administrador, guardada ou não aceita.
function contarDoUltimoEnvio(enviandoAgora) {
  const d = ultimoEnviado;
  if (!d || $('pos-envio').hidden) return;
  const servico = d.operacaoId ? nomeDe('operacoes', d.operacaoId) : (d.operacaoOutro || 'Serviço');
  const talhoes = nomesDosTalhoes(d);
  $('pos-envio-servico').textContent = (talhoes ? servico + ', ' + talhoes : servico) + '.';
  const guardada = fila().find((x) => x.codigo === d.codigo);
  $('pos-envio').className = 'recado ' +
    (guardada && guardada.erro ? 'recado--erro' : 'recado--ok');
  $('pos-envio-texto').textContent = !guardada
    ? 'Enviado para o administrador conferir.'
    : guardada.erro
      ? 'Não foi aceito: ' + guardada.erro + ' Abra "Meus" para corrigir.'
      : enviandoAgora
        ? 'Enviando…'
        : 'Guardado no celular. Vai sozinho quando tiver sinal.';
}

function lancarMesmoServicoOutroTalhao() {
  if (!ultimoEnviado) return;
  const base = ultimoEnviado;
  const e = estadoVazio();
  e.data = base.data || hoje();
  e.area = base.areaOutro ? OUTRO : (base.areaId ? String(base.areaId) : '');
  e.areaOutro = base.areaOutro || '';
  e.talhoes = [];
  e.talhaoOutroMarcado = false;
  e.talhaoOutro = '';
  e.operacao = base.operacaoOutro ? OUTRO : (base.operacaoId ? String(base.operacaoId) : '');
  e.operacaoOutro = base.operacaoOutro || '';
  e.unidadeProducaoOutro = base.unidadeProducaoOutro || '';
  e.aplicadores = Array.isArray(base.aplicadorIds) ? base.aplicadorIds.slice() : [];
  e.aplicadorOutroMarcado = Boolean(base.aplicadorOutro);
  e.aplicadorOutro = base.aplicadorOutro || '';
  if (Array.isArray(base.pessoas) && base.pessoas.length) {
    e.pessoas = base.pessoas.filter((p) => p.pessoaId != null).map((p) => p.pessoaId);
    e.outrasPessoas = base.pessoas
      .filter((p) => p.pessoaId == null && p.nomeOutro)
      .map((p) => ({ nome: p.nomeOutro, qtd: '' }));
  } else {
    e.pessoas = Array.isArray(base.trabalhadorIds) ? base.trabalhadorIds.slice() : pessoasPadrao();
    e.outrasPessoas = base.trabalhadorOutro ? [{ nome: base.trabalhadorOutro, qtd: '' }] : [];
  }
  e.quantidades = {};
  e.pessoasIniciadas = true;
  e.pessoasEscolhidas = true;
  gravarLocal(CHAVE_RASCUNHO, e);
  $('pos-envio').hidden = true;
  montarFormulario(false, true);
  $('aviso-rascunho').hidden = true;
  mensagem('Serviço e pessoas copiados. Escolha o novo talhão.', 'ok');
  $('bloco-onde').scrollIntoView({ block: 'center' });
}

function voltarCorrigir() {
  pronto = null;
  history.back();
  setTimeout(() => { if ($('tela-conferir').hidden === false) mostrarTela('tela-nova'); }, 300);
}

function limparRascunho() {
  localStorage.removeItem(CHAVE_RASCUNHO);
  fotosRascunho = [];
  if (usuario) {
    const uid = usuario.id;
    movendoFotos = movendoFotos.then(() => apagarFotosDoLancamento(uid, RASCUNHO_FOTOS));
  }
  desenharFotosRascunho();
  erroFoto('');
  montarFormulario(true);
  mensagem('');
}

// ---------------- Envio ----------------

async function enviarFila() {
  if (!usuario) return;
  if (enviando) {
    enviarDeNovo = true;
    return;
  }
  enviando = true;
  enviarDeNovo = false;
  const enviados = [];
  let semRede = false;
  let precisaEntrar = false;
  try {
    await movendoFotos;
    for (const item of minhaFila()) {
      if (item.erro) continue;
      let r;
      try {
        // Mantém itens antigos (trabalhadorIds/trabalhadorOutro) intactos!
        const { guardadoEm, erro, usuarioId, ...dados } = item;
        r = await api('POST', 'api/lancamentos', dados);
      } catch (e) {
        semRede = true;
        break; // sem sinal ou demorou demais: tenta de novo depois
      }
      if (r.status === 200) {
        gravarLocal(CHAVE_FILA, fila().filter((x) => x.codigo !== item.codigo));
        enviados.push(item.codigo);
      } else if (r.status === 401) {
        precisaEntrar = true;
        enviarDeNovo = false;
        await mostrarEntrar('Entre de novo para enviar o que está guardado.');
        break;
      } else if (r.status === 400 || r.status === 409 || r.status === 415) {
        const f = fila();
        const achado = f.find((x) => x.codigo === item.codigo);
        if (achado) achado.erro = (r.corpo && r.corpo.erro) || 'Recusado pelo servidor';
        gravarLocal(CHAVE_FILA, f);
      } else {
        semRede = true;
        break; // servidor com problema: tenta de novo depois
      }
    }

    if (!semRede && !precisaEntrar && usuario) {
      const naFila = new Set(fila().map((x) => x.codigo));
      const fotosBanco = await listarFotosDoUsuarioNoBanco(usuario.id);
      const pendentes = fotosBanco
        .filter((f) => f.lancamentoCodigo !== RASCUNHO_FOTOS && !f.erro && !naFila.has(f.lancamentoCodigo))
        .sort((a, b) => String(a.criadaEm || '').localeCompare(String(b.criadaEm || '')));
      for (const foto of pendentes) {
        let r;
        try {
          r = await enviarFotoApi(foto.codigo, foto.dados, foto.tipo);
        } catch (e) {
          break;
        }
        if (r.status === 200) {
          await apagarFotoNoBanco(foto.codigo);
        } else if (r.status === 401) {
          await mostrarEntrar('Entre de novo para enviar o que está guardado.');
          break;
        } else if (r.status === 413 || r.status === 400 || r.status === 404 || r.status === 415) {
          await marcarErroFotoNoBanco(foto.codigo, (r.corpo && r.corpo.erro) || 'Foto recusada.');
        } else {
          break;
        }
      }
    }
    await atualizarContagemFotosPendentes();
  } finally {
    enviando = false;
    atualizarAvisos();
    if (enviarDeNovo && usuario && navigator.onLine) {
      enviarDeNovo = false;
      setTimeout(enviarFila, 0);
    }
  }
  contarDoUltimoEnvio(false);
  if (enviados.length) {
    // O que acabou de ser anotado já tem o próprio recado na tela.
    const outros = enviados.filter((c) => $('pos-envio').hidden || !ultimoEnviado || c !== ultimoEnviado.codigo);
    if (outros.length) {
      mensagem(contar(outros.length, 'anotação enviada', 'anotações enviadas') +
        ' para o administrador conferir.', 'ok');
    }
    carregarCadastro();
  }
  if (!$('tela-meus').hidden) desenharMeus();
}

// ---------------- Meus lançamentos ----------------

const TEXTO_SITUACAO = {
  guardado: 'No celular, falta enviar',
  erro: 'Não foi aceito',
  outro: 'De outra pessoa',
  pendente: 'Esperando aprovação',
  aprovado: 'Aprovado',
  recusado: 'Recusado',
};

function diaEmTexto(data) {
  return (data || '').split('-').reverse().join('/');
}

function nomesDosTalhoes(l) {
  const talhoes = (l.talhaoIds || []).map((id) => nomeDe('talhoes', id));
  if (l.talhaoOutro) talhoes.push(l.talhaoOutro);
  return talhoes.join(', ');
}

// O dia e quanto deu: a segunda linha de cada lançamento.
function resumoDoLancamento(l) {
  const partes = [diaEmTexto(l.data)];
  const unidade = medidaDeLancamento(l);
  const total = totalDeLancamento(l);
  if (unidade && total != null) {
    partes.push(comUnidade(total, unidade));
  } else if (Array.isArray(l.itens) && l.itens.length) {
    partes.push(l.itens.map((i) => nomeProduto(i) + ' ' + formatarNumero(i.quantidade, 3) + ' ' + i.unidade).join(', '));
  }
  return partes.filter(Boolean).join(', ');
}

function itemLista(l, situacao, detalhe, acoes, situacaoExtra) {
  const li = document.createElement('li');
  li.className = 'lancamento lancamento--' + situacao;
  const titulo = document.createElement('strong');
  titulo.className = 'lancamento__titulo';
  const servico = l.operacaoId ? nomeDe('operacoes', l.operacaoId) : (l.operacaoOutro || 'Serviço');
  titulo.textContent = [servico, nomesDosTalhoes(l)].filter(Boolean).join(', ');
  const s = document.createElement('span');
  s.className = 'lancamento__situacao';
  s.textContent = TEXTO_SITUACAO[situacao] + (situacaoExtra || '');
  const p = document.createElement('p');
  p.className = 'lancamento__texto';
  p.textContent = resumoDoLancamento(l);
  li.append(titulo, p, s);
  if (detalhe) {
    const d = document.createElement('p');
    d.className = 'lancamento__detalhe';
    d.textContent = detalhe;
    li.appendChild(d);
  }
  for (const [texto, classe, acao] of acoes || []) {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = ('botao ' + classe).trim();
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
  e.unidadeProducaoOutro = item.unidadeProducaoOutro || item.unidadeProducao || '';
  e.aplicadores = Array.isArray(item.aplicadorIds) ? item.aplicadorIds.slice() : [];
  e.aplicadorOutroMarcado = Boolean(item.aplicadorOutro);
  e.aplicadorOutro = item.aplicadorOutro || '';
  e.quantidades = {};
  e.outrasPessoas = [];
  if (Array.isArray(item.pessoas) && item.pessoas.length) {
    e.pessoas = [];
    if (item.pessoas.some((p) => quantoFez(p) !== null)) {
      e.medida = medidaDeLancamento(item) === 'quilos' ? 'quilos' : UNIDADE_COLHEITA;
    }
    for (const p of item.pessoas) {
      const fez = quantoFez(p);
      const qTxt = fez === null ? '' : String(fez).replace('.', ',');
      if (p.pessoaId != null) {
        e.pessoas.push(p.pessoaId);
        if (qTxt) e.quantidades[String(p.pessoaId)] = qTxt;
      } else if (p.nomeOutro) {
        e.outrasPessoas.push({ nome: p.nomeOutro, qtd: qTxt });
      }
    }
  } else {
    e.pessoas = Array.isArray(item.trabalhadorIds) && item.trabalhadorIds.length
      ? item.trabalhadorIds.slice()
      : pessoasPadrao();
    if (item.trabalhadorOutro) {
      e.outrasPessoas.push({ nome: item.trabalhadorOutro, qtd: '' });
    }
  }
  e.pessoasIniciadas = true;
  e.pessoasEscolhidas = true;
  e.produtos = (Array.isArray(item.itens) && item.itens.length)
    ? item.itens.map((i) => ({
      insumo: i.insumoId ? String(i.insumoId) : OUTRO,
      nome: i.produtoOutro || '',
      qtd: String(i.quantidade).replace('.', ','),
      unidade: i.unidade,
    }))
    : [{ insumo: '', nome: '', qtd: '', unidade: '' }];
  e.tanques = item.tanques == null ? '' : String(item.tanques).replace('.', ',');
  e.choveu = item.horasAteChuva == null ? 'nao' : 'sim';
  e.horas = item.horasAteChuva == null ? '' : String(item.horasAteChuva).replace('.', ',');
  e.observacao = item.observacao || '';
  return e;
}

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

async function abrirParaCorrigir(item, botao) {
  if (esperarSegundoToque('corrigir-' + item.codigo, botao)) return;
  await carregarCadastro();
  if (usuario) {
    await moverFotosEntreLancamentos(usuario.id, item.codigo, RASCUNHO_FOTOS);
  }
  gravarLocal(CHAVE_RASCUNHO, preencherRascunhoDeLancamento(item));
  gravarLocal(CHAVE_FILA, fila().filter((x) => x.codigo !== item.codigo));
  await atualizarContagemFotosPendentes();
  atualizarAvisos();
  montarFormulario(false);
  mostrarTela('tela-nova');
  mensagem('Corrija o que o servidor apontou e confira de novo: ' + (item.erro || ''), 'erro');
}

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
  if (usuario) {
    const uid = usuario.id;
    movendoFotos = movendoFotos.then(() => apagarFotosDoLancamento(uid, item.codigo));
  }
  gravarLocal(CHAVE_FILA, fila().filter((x) => x.codigo !== item.codigo));
  atualizarAvisos();
  desenharMeus();
}

function atualizarDicaChuva() {
  const dica = $('dica-chuva');
  if (!dica) return;
  if (!estado || !usaDetalhesProduto() || estado.choveu !== 'sim') {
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
  await movendoFotos;
  const caixa = $('lista-meus');
  const itens = [];
  const fotosLocais = usuario ? await listarFotosDoUsuarioNoBanco(usuario.id) : [];
  for (const item of fila()) {
    const qtdFotos = Array.isArray(item.fotos) ? item.fotos.length : 0;
    const notaFoto = qtdFotos ? 'Com ' + contar(qtdFotos, 'foto', 'fotos') + '.' : null;
    if (usuario && item.usuarioId != null && item.usuarioId !== usuario.id) {
      itens.push(itemLista(item, 'outro', 'Está guardado neste celular. Quem anotou precisa entrar para enviar.'));
    } else if (item.erro) {
      const textoErro = notaFoto ? item.erro + ' ' + notaFoto : item.erro;
      itens.push(itemLista(item, 'erro', textoErro, [
        ['Abrir para corrigir', '', (b) => abrirParaCorrigir(item, b)],
        ['Descartar', 'botao--perigo', (b) => descartar(item, b)],
      ]));
    } else {
      itens.push(itemLista(item, 'guardado', notaFoto));
    }
  }
  try {
    const r = await api('GET', 'api/lancamentos/meus');
    if (r.status === 200 && Array.isArray(r.corpo)) {
      for (const l of r.corpo) {
        const acoes = l.situacao === 'recusado'
          ? [['Corrigir e enviar de novo', '', (b) => copiarRecusadoParaNovo(l, b)]]
          : null;
        const partesDetalhe = [];
        if (l.situacao === 'recusado') {
          partesDetalhe.push('Motivo: ' + (l.motivoRecusa || ''));
        }
        let situacaoExtra = '';
        if (l.fotos && l.fotos.esperadas > 0) {
          if (l.fotos.faltam === 0) {
            situacaoExtra = ', com ' + contar(l.fotos.esperadas, 'foto', 'fotos');
          } else {
            const doLanc = fotosLocais.filter((f) => f.lancamentoCodigo === l.codigo);
            const pendentesLocal = doLanc.filter((f) => !f.erro).length;
            const comErroLocal = doLanc.filter((f) => f.erro).length;
            if (pendentesLocal > 0) {
              partesDetalhe.push(textoFaltaMandarFotos(pendentesLocal));
            } else if (comErroLocal > 0) {
              partesDetalhe.push(comErroLocal === 1
                ? '1 foto não deu para enviar (grande demais ou inválida).'
                : comErroLocal + ' fotos não deram para enviar (grandes demais ou inválidas).');
            } else {
              partesDetalhe.push(l.fotos.faltam === 1
                ? 'Falta chegar 1 foto.'
                : 'Faltam chegar ' + l.fotos.faltam + ' fotos.');
            }
          }
        }
        itens.push(itemLista(
          l,
          l.situacao,
          partesDetalhe.length ? partesDetalhe.join(' ') : null,
          acoes,
          situacaoExtra,
        ));
      }
    }
  } catch (e) { /* sem sinal: mostra só o guardado */ }
  if (vez !== desenhandoMeus) return;
  caixa.replaceChildren(...itens);
  desenharFiltrosMeus(itens.length);
  if (!itens.length) {
    const li = document.createElement('li');
    li.className = 'lancamento';
    li.textContent = 'Você ainda não anotou nenhum serviço.';
    caixa.appendChild(li);
  }
}

// ---------------- Ajuda ----------------

function contextoTelaAtual() {
  if (ultimaTelaAntesAjuda === 'tela-meus') return 'meus';
  if (ultimaTelaAntesAjuda === 'tela-nova' || ultimaTelaAntesAjuda === 'tela-conferir') {
    const perfil = perfilServicoAtual();
    if (perfil.contaProducao && perfil.nome) {
      const slug = semAcento(perfil.nome).replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '');
      return slug ? slug + '_producao' : 'servico_producao';
    }
    if (perfil.usaInsumo === true) return 'nova_aplicacao';
    if (!perfil.vazio) return 'novo_servico';
    return 'nova_aplicacao';
  }
  return 'ajuda';
}

function desenharFaqAjuda(listaFaq) {
  const caixa = $('ajuda-faq');
  if (!caixa) return;
  caixa.replaceChildren();
  const itens = Array.isArray(listaFaq) ? listaFaq : [];
  if (!itens.length) {
    const p = document.createElement('p');
    p.className = 'dica';
    p.textContent = 'As perguntas aparecem aqui assim que o celular pegar sinal.';
    caixa.appendChild(p);
    return;
  }
  for (const item of itens) {
    const det = document.createElement('details');
    det.className = 'abrir';
    const sum = document.createElement('summary');
    sum.textContent = item.pergunta;
    const resp = document.createElement('p');
    resp.textContent = item.resposta;
    det.append(sum, resp);
    caixa.appendChild(det);
  }
}

function adicionarBalaoAjuda(papel, texto) {
  const caixa = $('ajuda-conversa');
  if (!caixa) return;
  const fala = document.createElement('div');
  fala.className = 'conversa__fala' + (papel === 'user' ? ' conversa__fala--minha' : '');
  const quem = document.createElement('strong');
  quem.textContent = papel === 'user' ? 'Você' : 'Ajudante';
  const corpo = document.createElement('p');
  corpo.textContent = texto;
  fala.append(quem, corpo);
  caixa.appendChild(fala);
  $('ajuda-limpar').hidden = false;
}

async function carregarAjuda() {
  desenharFaqAjuda(lerLocal(CHAVE_FAQ, []));
  if (!navigator.onLine) {
    $('ajuda-status').textContent = 'Sem sinal agora. As perguntas acima abrem assim mesmo.';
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
        ? 'Escreva a dúvida sobre como anotar. Sobre dose ou produto, fale com o agrônomo ou com o administrador. Nunca escreva o seu PIN.'
        : 'Escreva a dúvida para procurar nas perguntas acima, ou fale com o administrador.';
    }
  } catch (e) {
    $('ajuda-status').textContent = 'Sem sinal agora. As perguntas acima abrem assim mesmo.';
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
    adicionarBalaoAjuda('assistant', 'Sem sinal agora. Veja as perguntas acima ou tente quando o sinal voltar.');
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
      contextoTela: contextoTelaAtual(),
    });
    if (r.status === 401) {
      await mostrarEntrar('Sua sessão venceu. Entre de novo para usar o ajudante.');
      return;
    }
    if (r.status !== 200 || !r.corpo) {
      adicionarBalaoAjuda('assistant', (r.corpo && r.corpo.erro) || 'Não consegui responder agora. Veja as perguntas acima.');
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
    adicionarBalaoAjuda('assistant', 'Sem sinal agora. Veja as perguntas acima.');
  } finally {
    perguntandoAjuda = false;
    $('ajuda-enviar').disabled = false;
  }
}

// ---------------- Início ----------------

async function iniciarLogado(u) {
  usuario = u;
  $('nome-usuario').textContent = u.nome;
  await carregarCadastro();
  await atualizarContagemFotosPendentes();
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
  $('trocar-servico').addEventListener('click', trocarServico);
  $('unidade-producao-outro').addEventListener('change', () => {
    if (!estado) return;
    estado.unidadeProducaoOutro = $('unidade-producao-outro').value;
    aoTrocarDeServico();
  });
  $('medida-alqueires').addEventListener('click', () => escolherMedida(UNIDADE_COLHEITA));
  $('medida-quilos').addEventListener('click', () => escolherMedida('quilos'));
  $('buscar-pessoa').addEventListener('input', filtrarPessoas);
  $('buscar-pessoa').addEventListener('keydown', (evento) => {
    if (evento.key !== 'Enter') return;
    evento.preventDefault();
    evento.target.blur(); // fecha o teclado e mostra quem foi achado
  });
  ligarCampo('data', 'data', 'change');
  $('data').addEventListener('change', atualizarAtalhosData);
  $('data-hoje').addEventListener('click', () => escolherDataRapida(hoje()));
  $('data-ontem').addEventListener('click', () => escolherDataRapida(ontem()));
  ligarCampo('area-outro', 'areaOutro');
  ligarCampo('talhao-outro', 'talhaoOutro');
  ligarCampo('operacao-outro', 'operacaoOutro');
  ligarCampo('aplicador-outro', 'aplicadorOutro');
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
  $('mais-outra-pessoa').addEventListener('click', adicionarOutraPessoa);
  $('tirar-foto').addEventListener('click', () => $('entrada-foto').click());
  $('entrada-foto').addEventListener('change', aoEscolherFoto);
  $('lancar-outro-talhao').addEventListener('click', lancarMesmoServicoOutroTalhao);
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
    $('ajuda-limpar').hidden = true;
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
