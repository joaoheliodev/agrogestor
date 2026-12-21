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
const OUTRO = '__outro__';
const LIMITE_QTD = 9999999;
const LIMITE_PRODUCAO = 1000000;
const MAX_PESSOAS = 60;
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

// Ícones SVG Tabler Icons (licença MIT), definidos localmente.
const ICONES_CATEGORIA = {
  'Colheita': [
    'M7 10h10l-1 10h-8z',
    'M9 10a3 3 0 1 1 6 0',
    'M5 10h14',
  ],
  'Tratos culturais': [
    'M5 21c.5 -4.5 2.5 -8 7 -10',
    'M9 18c6.218 0 10.5 -3.288 11 -12v-2h-4.014c-9 0 -11.986 4 -12 9c0 1 0 3 2 5h3z',
  ],
  'Aplicação': [
    'M12 3l5 6a7 7 0 1 1 -10 0z',
    'M9 15a3 3 0 0 0 3 3',
  ],
  'Plantio': [
    'M12 10a6 6 0 0 0 -6 -6h-3v2a6 6 0 0 0 6 6h3',
    'M12 14a6 6 0 0 1 6 -6h3v1a6 6 0 0 1 -6 6h-3',
    'M12 20l0 -10',
  ],
  'Pós-colheita': [
    'M12 3l8 4.5l0 9l-8 4.5l-8 -4.5l0 -9z',
    'M12 12l8 -4.5',
    'M12 12l0 9',
    'M12 12l-8 -4.5',
  ],
  'Manutenção': [
    'M7 10h3v-3l-3.5 -3.5a6 6 0 0 1 8 8l6 6a2 2 0 0 1 -3 3l-6 -6a6 6 0 0 1 -8 -8l3.5 3.5',
  ],
  'Outros': [
    'M12 5l0 14',
    'M5 12l14 0',
  ],
};

const $ = (id) => document.getElementById(id);
let cadastro = lerLocal(CHAVE_CADASTRO, null);
let usuario = null;
let pessoaEscolhida = null;
let enviando = false;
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

// ---------------- Tela e utilidades ----------------

function criarIconeSvg(paths, tamanho) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('class', 'icone-tabler');
  svg.setAttribute('width', String(tamanho || 22));
  svg.setAttribute('height', String(tamanho || 22));
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('fill', 'none');
  svg.setAttribute('stroke', 'currentColor');
  svg.setAttribute('stroke-width', '2');
  svg.setAttribute('stroke-linecap', 'round');
  svg.setAttribute('stroke-linejoin', 'round');
  svg.setAttribute('aria-hidden', 'true');
  for (const d of (paths || ICONES_CATEGORIA['Outros'])) {
    const p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    p.setAttribute('d', d);
    svg.appendChild(p);
  }
  return svg;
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

function mostrarTela(id, semHistorico) {
  if (!TELAS.includes(id)) id = 'tela-nova';
  if (id !== 'tela-ajuda' && id !== 'tela-entrar') {
    ultimaTelaAntesAjuda = id;
  }
  for (const t of document.querySelectorAll('.tela')) t.hidden = t.id !== id;
  $('menu').hidden = id === 'tela-entrar';
  for (const b of document.querySelectorAll('[data-tela]')) {
    const ativo = b.dataset.tela === id;
    b.classList.toggle('botao--ativo', ativo);
    b.setAttribute('aria-current', ativo ? 'page' : 'false');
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
  $('nome-usuario').hidden = true;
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
    b.className = 'botao botao--grande';
    b.textContent = p.nome;
    b.addEventListener('click', () => escolherPessoa(p));
    listaEl.appendChild(b);
  }
  if (!listaEl.children.length) {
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

function deveMostrarQuantidadePessoa() {
  const p = perfilServicoAtual();
  return p.contaProducao && !temMaisDeUmTalhao();
}

function usaDetalhesProduto() {
  const p = perfilServicoAtual();
  return p.usaInsumo === true || p.ehOutro;
}

// ---------------- Rascunho (o que está sendo anotado) ----------------

function pessoasPadrao() {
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
    quantidades: {},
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

function atualizarProgressoFormulario() {
  const el = $('progresso-form');
  if (!el || !estado) return;
  const perfil = perfilServicoAtual();
  const trabalhoOk = estado.operacao === OUTRO
    ? Boolean(estado.operacaoOutro.trim())
    : Boolean(estado.operacao);
  const ondeOk = estado.area === OUTRO
    ? Boolean(estado.areaOutro.trim() && estado.talhaoOutro.trim())
    : Boolean(estado.area && (estado.talhoes.length > 0 || (estado.talhaoOutroMarcado && estado.talhaoOutro.trim())));
  const pessoasOk = temAlgumaPessoa();
  const equipOk = estado.aplicadores.length > 0 ||
    (estado.aplicadorOutroMarcado && Boolean(estado.aplicadorOutro.trim()));
  const produtosOk = estado.produtos.length > 0 && estado.produtos.every((p) => {
    const temNome = p.insumo === OUTRO ? Boolean(p.nome.trim()) : Boolean(p.insumo);
    const q = numero(p.qtd);
    return temNome && q !== null && !Number.isNaN(q) && q > 0;
  });

  const etapas = [
    ['bloco-trabalho', trabalhoOk],
    ['bloco-onde', ondeOk],
    ['bloco-pessoas', pessoasOk],
  ];
  if (perfil.usaInsumo === true) {
    etapas.push(['bloco-produtos', produtosOk]);
  }
  if (perfil.equipamento === 'obrigatorio') {
    etapas.push(['bloco-equipamentos', equipOk]);
  }

  // Limpa marca verde em blocos que deixaram de ser obrigatórios
  for (const id of ['bloco-produtos', 'bloco-equipamentos']) {
    const b = $(id);
    if (b && !etapas.some(([eid]) => eid === id)) b.classList.remove('grupo--pronto');
  }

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
    const tals = talhoesValidosMarcados().map((id) => nomeDe('talhoes', Number(id))).filter(Boolean);
    if (estado.talhaoOutroMarcado && estado.talhaoOutro.trim()) tals.push(estado.talhaoOutro.trim());
    if (tals.length) partesLocal.push(tals.join(', '));
  }
  const textoLocal = partesLocal.length ? partesLocal.join(' · ') : 'Escolha o serviço e o talhão';
  if (titulo.textContent !== servico) titulo.textContent = servico;
  if (local.textContent !== textoLocal) local.textContent = textoLocal;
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

  // Títulos do bloco de pessoas
  const tituloP = $('titulo-pessoas');
  const dicaP = $('dica-pessoas');
  if (perfil.contaProducao) {
    tituloP.dataset.tituloBase = 'Quem trabalhou e quanto cada um fez';
    dicaP.textContent = 'Marque quem trabalhou. A quantidade de cada um é opcional.';
  } else if (perfil.usaInsumo === true) {
    tituloP.dataset.tituloBase = 'Quem aplicou';
    dicaP.textContent = 'Marque todos que trabalharam nesta aplicação.';
  } else {
    tituloP.dataset.tituloBase = 'Quem trabalhou';
    dicaP.textContent = 'Marque todos que trabalharam neste serviço.';
  }

  // Renumera dinamicamente os grupos visíveis para não pular números.
  let passoVisivel = 0;
  for (const fs of document.querySelectorAll('#form-aplicacao > fieldset.grupo')) {
    if (fs.hidden) continue;
    const legenda = fs.querySelector(':scope > legend.grupo__titulo');
    if (!legenda) continue;
    passoVisivel++;
    const base = legenda.dataset.tituloBase || legenda.textContent.replace(/^\d+\.\s*/, '');
    legenda.dataset.tituloBase = base;
    legenda.textContent = passoVisivel + '. ' + base;
  }

  // Aviso de vários talhões
  const multi = perfil.contaProducao && temMaisDeUmTalhao();
  $('aviso-multi-talhao').hidden = !multi;

  // Campo de operação Outro
  $('campo-operacao-outro').hidden = estado.operacao !== OUTRO;
  $('unidade-producao-outro').value = estado.unidadeProducaoOutro || '';

  // Sincroniza destaque nos cartões de serviço e select
  $('operacao').value = estado.operacao;
  for (const b of document.querySelectorAll('.servico-cartao')) {
    const ativo = b.dataset.operacao === String(estado.operacao);
    b.classList.toggle('servico-cartao--ativo', ativo);
    b.setAttribute('aria-pressed', ativo ? 'true' : 'false');
  }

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
  aplicarVisibilidadePerfil();
  atualizarProgressoFormulario();
}

function descreverAplicador(a) {
  const extras = [];
  if (a.capacidadeLitros != null) extras.push(formatarNumero(a.capacidadeLitros, 1) + ' L');
  if (a.capacidadeKg != null) extras.push(formatarNumero(a.capacidadeKg, 1) + ' kg');
  return a.nome + (extras.length ? ' (máx. ' + extras.join(' / ') + ')' : '');
}

// ---------------- Operações (cartões por categoria + select oculto/sincronizado) ----------------

function montarUnidadesProducaoOutro() {
  const sel = $('unidade-producao-outro');
  sel.replaceChildren();
  opcao(sel, '', 'Não conta produção');
  const unidades = lista('unidadesProducao').length ? lista('unidadesProducao') : UNIDADES_PRODUCAO_PADRAO;
  for (const u of unidades) opcao(sel, u, u);
  sel.value = estado.unidadeProducaoOutro || '';
}

function selecionarOperacao(valor, focarOutro) {
  if (!estado) return;
  estado.operacao = String(valor || '');
  $('operacao').value = estado.operacao;
  if (estado.operacao === OUTRO && focarOutro) {
    $('campo-operacao-outro').hidden = false;
    $('operacao-outro').focus();
  }
  aplicarVisibilidadePerfil();
  salvarRascunho();
}

function montarOperacoes() {
  const select = $('operacao');
  select.replaceChildren();
  const ops = lista('operacoes');
  opcao(select, '', 'Escolha o serviço');
  for (const o of ops) opcao(select, String(o.id), o.nome);
  opcao(select, OUTRO, 'Outro serviço (não está na lista)');
  if (estado.operacao && estado.operacao !== OUTRO && !acharPorId('operacoes', estado.operacao)) {
    estado.operacao = '';
  }
  select.value = estado.operacao;
  $('operacao-outro').value = estado.operacaoOutro;

  const container = $('lista-servicos');
  container.replaceChildren();
  const categoriasOrdem = lista('categoriasServico').length ? lista('categoriasServico') : CATEGORIAS_PADRAO;
  const grupos = new Map();
  for (const c of categoriasOrdem) grupos.set(c, []);
  for (const o of ops) {
    const cat = o.categoria || 'Aplicação';
    if (!grupos.has(cat)) grupos.set(cat, []);
    grupos.get(cat).push(o);
  }

  for (const [cat, itens] of grupos.entries()) {
    const ehOutros = cat === 'Outros';
    if (!itens.length && !ehOutros) continue;
    const grupoEl = document.createElement('div');
    grupoEl.className = 'servico-grupo';
    const titulo = document.createElement('p');
    titulo.className = 'servico-grupo__titulo';
    titulo.textContent = cat;
    const grade = document.createElement('div');
    grade.className = 'servico-grade';
    for (const o of itens) {
      grade.appendChild(criarCartaoServico(String(o.id), o.nome, cat, o.unidadeProducao));
    }
    if (ehOutros) {
      grade.appendChild(criarCartaoServico(OUTRO, 'Outro serviço', 'Outros', null, true));
    }
    grupoEl.append(titulo, grade);
    container.appendChild(grupoEl);
  }

  if (!grupos.has('Outros')) {
    const grupoEl = document.createElement('div');
    grupoEl.className = 'servico-grupo';
    const grade = document.createElement('div');
    grade.className = 'servico-grade';
    grade.appendChild(criarCartaoServico(OUTRO, 'Outro serviço', 'Outros', null, true));
    grupoEl.appendChild(grade);
    container.appendChild(grupoEl);
  }
}

function criarCartaoServico(valor, nome, categoria, unidadeProducao, ehOutro) {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = 'servico-cartao' + (ehOutro ? ' servico-cartao--outro' : '');
  b.dataset.operacao = valor;
  const ativo = String(estado.operacao) === valor;
  if (ativo) b.classList.add('servico-cartao--ativo');
  b.setAttribute('aria-pressed', ativo ? 'true' : 'false');
  b.appendChild(criarIconeSvg(ICONES_CATEGORIA[categoria] || ICONES_CATEGORIA['Outros'], 22));
  const spanNome = document.createElement('span');
  spanNome.textContent = nome;
  b.appendChild(spanNome);
  if (unidadeProducao) {
    const meta = document.createElement('span');
    meta.className = 'servico-cartao__meta';
    meta.textContent = 'Conta ' + unidadeProducao;
    b.appendChild(meta);
  }
  b.addEventListener('click', () => selecionarOperacao(valor, ehOutro));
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
    const detalhe = t.plantas
      ? formatarNumero(t.hectares, 2) + ' ha · ' + formatarNumero(t.plantas, 0) + ' plantas'
      : formatarNumero(t.hectares, 2) + ' ha';
    caixa.appendChild(caixaDeMarcar('talhao', t.id,
      t.nome + ' (' + detalhe + ')',
      estado.talhoes.includes(t.id),
      (marcado) => {
        estado.talhoes = estado.talhoes.filter((x) => x !== t.id);
        if (marcado) estado.talhoes.push(t.id);
        atualizarBotaoMarcarArea();
        atualizarResumoTalhoes();
        aplicarVisibilidadePerfil();
        salvarRascunho();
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
        aplicarVisibilidadePerfil();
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
    }, true));
  $('campo-aplicador-outro').hidden = !estado.aplicadorOutroMarcado;
  $('aplicador-outro').value = estado.aplicadorOutro;
}

// ---------------- Pessoas e quantidade opcional ----------------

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
  if (!pessoas.length) avisoVazio(caixa, 'Nenhuma pessoa na equipe ainda. Use "+ Outra pessoa".');

  const perfil = perfilServicoAtual();
  const mostrarQtd = deveMostrarQuantidadePessoa();
  const unidade = perfil.unidadeProducao || '';

  for (const p of pessoas) {
    const ehVoce = Boolean(p.euMesmo || (!usandoPessoasEquipe() && usuario && p.id === usuario.id));
    const marcado = estado.pessoas.includes(p.id);
    const linha = document.createElement('div');
    linha.className = 'pessoa-linha' + (marcado ? ' pessoa-linha--marcada' : '');
    linha.dataset.pessoaId = String(p.id);

    const rotulo = ehVoce ? p.nome + ' (você)' : p.nome + (p.vinculo && p.vinculo !== 'fixo' ? ' (' + p.vinculo + ')' : '');
    const checkLabel = caixaDeMarcar('pessoas', p.id, rotulo, marcado, (m) => {
      estado.pessoas = estado.pessoas.filter((x) => x !== p.id);
      if (m) estado.pessoas.push(p.id);
      linha.classList.toggle('pessoa-linha--marcada', m);
      const boxQtd = linha.querySelector('.pessoa-qtd');
      if (boxQtd) boxQtd.hidden = !(m && deveMostrarQuantidadePessoa());
      atualizarTotalTurma();
      salvarRascunho();
    });
    linha.appendChild(checkLabel);

    const boxQtd = document.createElement('label');
    boxQtd.className = 'pessoa-qtd';
    boxQtd.hidden = !(marcado && mostrarQtd);
    const rotQtd = document.createElement('span');
    rotQtd.className = 'pessoa-qtd__rotulo';
    rotQtd.textContent = 'Quantas ' + (unidade || 'unidades') + '? (se souber)';
    const inputQtd = document.createElement('input');
    inputQtd.type = 'text';
    inputQtd.inputMode = 'decimal';
    inputQtd.className = 'pessoa-qtd__entrada';
    inputQtd.placeholder = 'Opcional';
    inputQtd.value = estado.quantidades[String(p.id)] || '';
    inputQtd.addEventListener('input', () => {
      estado.quantidades[String(p.id)] = inputQtd.value;
      atualizarTotalTurma();
      salvarRascunho();
    });
    const med = document.createElement('span');
    med.className = 'pessoa-qtd__medida';
    med.textContent = unidade;
    boxQtd.append(rotQtd, inputQtd, med);
    linha.appendChild(boxQtd);

    caixa.appendChild(linha);
  }

  // Esconde campo legado de pessoa única
  $('campo-pessoa-outro').hidden = true;
  desenharOutrasPessoas();
  atualizarTotalTurma();
}

function desenharOutrasPessoas() {
  const caixa = $('lista-outras-pessoas');
  caixa.replaceChildren();
  const perfil = perfilServicoAtual();
  const mostrarQtd = deveMostrarQuantidadePessoa();
  const unidade = perfil.unidadeProducao || '';
  const outras = estado.outrasPessoas || [];

  outras.forEach((op, idx) => {
    const card = document.createElement('div');
    card.className = 'outra-pessoa';
    const topo = document.createElement('div');
    topo.className = 'outra-pessoa__cabecalho';
    const tit = document.createElement('span');
    tit.className = 'outra-pessoa__titulo';
    tit.textContent = 'Outra pessoa ' + (idx + 1);
    const rem = document.createElement('button');
    rem.type = 'button';
    rem.className = 'botao botao--perigo outra-pessoa__remover';
    rem.textContent = 'Remover';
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
    rotQtd.textContent = 'Quantas ' + (unidade || 'unidades') + '? (se souber)';
    const inQtd = document.createElement('input');
    inQtd.type = 'text';
    inQtd.inputMode = 'decimal';
    inQtd.className = 'pessoa-qtd__entrada outra-pessoa__qtd';
    inQtd.placeholder = 'Opcional';
    inQtd.value = op.qtd || '';
    inQtd.addEventListener('input', () => {
      op.qtd = inQtd.value;
      atualizarTotalTurma();
      salvarRascunho();
    });
    const med = document.createElement('span');
    med.className = 'pessoa-qtd__medida';
    med.textContent = unidade;
    boxQtd.append(rotQtd, inQtd, med);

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
  const unidade = perfil.unidadeProducao || '';

  for (const linha of document.querySelectorAll('#lista-pessoas-aplicaram .pessoa-linha')) {
    const id = linha.dataset.pessoaId;
    const marcado = estado.pessoas.some((x) => String(x) === id);
    const boxQtd = linha.querySelector('.pessoa-qtd');
    if (!boxQtd) continue;
    boxQtd.hidden = !(marcado && mostrarQtd);
    const rot = boxQtd.querySelector('.pessoa-qtd__rotulo');
    if (rot) rot.textContent = 'Quantas ' + (unidade || 'unidades') + '? (se souber)';
    const med = boxQtd.querySelector('.pessoa-qtd__medida');
    if (med) med.textContent = unidade;
  }

  for (const boxQtd of document.querySelectorAll('#lista-outras-pessoas .outra-pessoa__qtd-box')) {
    boxQtd.hidden = !mostrarQtd;
    const rot = boxQtd.querySelector('.pessoa-qtd__rotulo');
    if (rot) rot.textContent = 'Quantas ' + (unidade || 'unidades') + '? (se souber)';
    const med = boxQtd.querySelector('.pessoa-qtd__medida');
    if (med) med.textContent = unidade;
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
  let temAlgum = false;
  for (const id of pessoasValidasMarcadas()) {
    const n = numero(estado.quantidades[String(id)]);
    if (n !== null && !Number.isNaN(n) && n > 0) {
      soma += n;
      temAlgum = true;
    }
  }
  for (const op of (estado.outrasPessoas || [])) {
    const n = numero(op.qtd);
    if (n !== null && !Number.isNaN(n) && n > 0) {
      soma += n;
      temAlgum = true;
    }
  }
  if (!temAlgum) {
    el.hidden = true;
    el.textContent = '';
    return;
  }
  el.textContent = 'Total da turma: ' + formatarNumero(soma, 2) + ' ' + perfil.unidadeProducao;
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
  const incluirQtd = perfil.contaProducao && !multiTalhao;

  if (usandoPessoasEquipe()) {
    const pessoasPayload = [];
    const vistosPessoa = new Set();
    for (const id of pessoasValidasMarcadas()) {
      if (vistosPessoa.has(id)) continue;
      vistosPessoa.add(id);
      const item = { pessoaId: Number(id) };
      if (incluirQtd) {
        const q = validarQtdProducao(e.quantidades[String(id)], nomeDe('pessoas', id));
        if (q !== null) item.quantidade = q;
      }
      pessoasPayload.push(item);
    }
    for (const op of (e.outrasPessoas || [])) {
      const nome = String(op.nome || '').trim();
      const qtdTxt = String(op.qtd || '').trim();
      if (!nome && !qtdTxt) continue;
      if (!nome) throw new ErroFormulario('Escreva o nome de "Outra pessoa" (ou remova a linha).', 'bloco-pessoas');
      if (nome.length > 80) throw new ErroFormulario('Nome de "Outra pessoa" com até 80 letras.', 'bloco-pessoas');
      const item = { nomeOutro: nome };
      if (incluirQtd) {
        const q = validarQtdProducao(qtdTxt, nome);
        if (q !== null) item.quantidade = q;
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

// Avisos que não impedem o envio, só pedem atenção.
function avisosDoLancamento(d) {
  const avisos = [];
  const dias = (new Date(hoje()) - new Date(d.data)) / 86400000;
  if (dias > 30) avisos.push('O dia do serviço é de mais de um mês atrás. Está certo?');

  // Produção: > 3x mediana da turma ou > talhao.plantas
  const unidade = unidadeDeLancamento(d);
  if (unidade && Array.isArray(d.pessoas) && d.pessoas.length) {
    const comNumero = d.pessoas
      .map((p) => ({
        nome: p.pessoaId ? nomeDe('pessoas', p.pessoaId) : (p.nomeOutro || 'Outra pessoa'),
        qtd: p.quantidade,
      }))
      .filter((x) => typeof x.qtd === 'number' && x.qtd > 0);
    if (comNumero.length === 2) {
      const [a, b] = comNumero[0].qtd <= comNumero[1].qtd
        ? [comNumero[0], comNumero[1]]
        : [comNumero[1], comNumero[0]];
      if (a.qtd > 0 && b.qtd > 3 * a.qtd) {
        avisos.push(
          b.nome + ' está com ' + formatarNumero(b.qtd, 2) + ' ' + unidade +
          ', mais de 3x o valor de ' + a.nome + ' (' + formatarNumero(a.qtd, 2) + ' ' + unidade + '). Confira o número.',
        );
      }
    } else if (comNumero.length >= 3) {
      const med = mediana(comNumero.map((x) => x.qtd));
      for (const x of comNumero) {
        if (med > 0 && x.qtd > 3 * med) {
          avisos.push(
            x.nome + ' está com ' + formatarNumero(x.qtd, 2) + ' ' + unidade +
            ', mais de 3x a mediana da turma (' + formatarNumero(med, 2) + ' ' + unidade + '). Confira o número.',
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
  if (d.totalProducao != null) return Number(d.totalProducao);
  if (!Array.isArray(d.pessoas)) return null;
  let soma = 0;
  let tem = false;
  for (const p of d.pessoas) {
    if (typeof p.quantidade === 'number' && p.quantidade > 0) {
      soma += p.quantidade;
      tem = true;
    }
  }
  return tem ? soma : null;
}

function descreverLancamento(d) {
  const linhas = [];
  linhas.push(['Dia', (d.data || '').split('-').reverse().join('/')]);
  linhas.push(['Área', d.areaId ? nomeDe('areas', d.areaId) : (d.areaOutro || '') + ' (outra)']);
  const talhoes = (d.talhaoIds || []).map((id) => nomeDe('talhoes', id));
  if (d.talhaoOutro) talhoes.push(d.talhaoOutro + ' (outro)');
  linhas.push(['Talhões', talhoes.join(', ')]);
  linhas.push(['Serviço', d.operacaoId ? nomeDe('operacoes', d.operacaoId) : (d.operacaoOutro || '') + ' (outro)']);
  const equip = (d.aplicadorIds || []).map((id) => nomeDe('aplicadores', id));
  if (d.aplicadorOutro) equip.push(d.aplicadorOutro + ' (outro)');
  if (equip.length) linhas.push(['Equipamentos', equip.join(' + ')]);
  if (Array.isArray(d.pessoas) && d.pessoas.length) {
    const nomes = d.pessoas.map(nomePessoaLancamento);
    linhas.push(['Quem trabalhou', nomes.join(', ')]);
    const unidade = unidadeDeLancamento(d);
    const total = totalDeLancamento(d);
    if (unidade && total != null) {
      linhas.push(['Total', formatarNumero(total, 2) + ' ' + unidade]);
    }
  } else {
    const pessoas = (d.trabalhadorIds || []).map((id) =>
      (usuario && id === usuario.id) ? usuario.nome : nomeDe('trabalhadores', id));
    if (d.trabalhadorOutro) pessoas.push(d.trabalhadorOutro);
    if (pessoas.length) linhas.push(['Quem aplicou', pessoas.join(', ')]);
  }
  if (Array.isArray(d.itens) && d.itens.length) {
    linhas.push(['Produtos', d.itens.map((i) => nomeProduto(i) + ': ' +
      formatarNumero(i.quantidade, 3) + ' ' + i.unidade).join('; ')]);
  }
  if (d.tanques != null) linhas.push(['Tanques', formatarNumero(d.tanques, 2)]);
  if (d.horasAteChuva != null) {
    linhas.push(['Chuva', 'Choveu ' + formatarNumero(d.horasAteChuva, 1) + ' h depois']);
  } else if (Array.isArray(d.itens) && d.itens.length) {
    linhas.push(['Chuva', 'Não choveu']);
  }
  if (d.observacao) linhas.push(['Observação', d.observacao]);
  return linhas;
}

function renderizarTabelaProducaoConferir(d) {
  const bloco = $('bloco-producao-conferir');
  const tbody = $('corpo-conferir-producao');
  const tfoot = $('rodape-conferir-producao');
  tbody.replaceChildren();
  tfoot.replaceChildren();
  const unidade = unidadeDeLancamento(d);
  if (!unidade || !Array.isArray(d.pessoas) || !d.pessoas.length) {
    bloco.hidden = true;
    return;
  }
  let soma = 0;
  let temAlgum = false;
  for (const p of d.pessoas) {
    const tr = document.createElement('tr');
    const tdNome = document.createElement('td');
    tdNome.textContent = nomePessoaLancamento(p);
    const tdQtd = document.createElement('td');
    if (typeof p.quantidade === 'number' && p.quantidade > 0) {
      tdQtd.textContent = formatarNumero(p.quantidade, 2) + ' ' + unidade;
      soma += p.quantidade;
      temAlgum = true;
    } else {
      tdQtd.textContent = 'não informado';
    }
    tr.append(tdNome, tdQtd);
    tbody.appendChild(tr);
  }
  if (temAlgum) {
    const trTot = document.createElement('tr');
    const th = document.createElement('th');
    th.textContent = 'Total da turma';
    const td = document.createElement('td');
    td.textContent = formatarNumero(soma, 2) + ' ' + unidade;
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
  pronto = d;
  renderizarTabelaProducaoConferir(d);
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
  ultimoEnviado = d;
  localStorage.removeItem(CHAVE_RASCUNHO);
  montarFormulario(true, true);
  const servNome = d.operacaoId ? nomeDe('operacoes', d.operacaoId) : (d.operacaoOutro || 'Serviço');
  $('pos-envio-texto').textContent = navigator.onLine
    ? servNome + ' anotado!'
    : servNome + ' guardado no celular. Vai sozinho quando tiver sinal.';
  $('pos-envio').hidden = false;
  history.replaceState({ tela: 'tela-nova' }, '', '#nova');
  mostrarTela('tela-nova', true);
  mensagem(navigator.onLine ? 'Anotado! Enviando...' : 'Anotado e guardado no celular. Vai sozinho quando tiver sinal.', 'ok');
  atualizarAvisos();
  enviarFila();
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
  gravarLocal(CHAVE_RASCUNHO, e);
  $('pos-envio').hidden = true;
  mensagem('Serviço e pessoas copiados. Escolha o novo talhão.', 'ok');
  montarFormulario(false, true);
  $('bloco-onde').scrollIntoView({ block: 'center' });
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
        // Mantém itens antigos (trabalhadorIds/trabalhadorOutro) intactos!
        const { guardadoEm, erro, usuarioId, ...dados } = item;
        r = await api('POST', 'api/lancamentos', dados);
      } catch (e) {
        break; // sem sinal ou demorou demais: tenta de novo depois
      }
      if (r.status === 200) {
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
  const dia = (l.data || '').split('-').reverse().join('/');
  const servico = l.operacaoId ? nomeDe('operacoes', l.operacaoId) : (l.operacaoOutro || 'Serviço');
  const talhoes = (l.talhaoIds || []).map((id) => nomeDe('talhoes', id));
  if (l.talhaoOutro) talhoes.push(l.talhaoOutro);
  const partes = [dia, servico, talhoes.join(', ')].filter(Boolean);
  const unidade = unidadeDeLancamento(l);
  const total = totalDeLancamento(l);
  if (unidade && total != null) {
    partes.push('Total: ' + formatarNumero(total, 2) + ' ' + unidade);
  } else if (Array.isArray(l.itens) && l.itens.length) {
    partes.push(l.itens.map((i) => nomeProduto(i) + ': ' + formatarNumero(i.quantidade, 3) + ' ' + i.unidade).join('; '));
  }
  return partes.join(' - ');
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
  e.unidadeProducaoOutro = item.unidadeProducaoOutro || item.unidadeProducao || '';
  e.aplicadores = Array.isArray(item.aplicadorIds) ? item.aplicadorIds.slice() : [];
  e.aplicadorOutroMarcado = Boolean(item.aplicadorOutro);
  e.aplicadorOutro = item.aplicadorOutro || '';
  e.quantidades = {};
  e.outrasPessoas = [];
  if (Array.isArray(item.pessoas) && item.pessoas.length) {
    e.pessoas = [];
    for (const p of item.pessoas) {
      const qTxt = p.quantidade == null ? '' : String(p.quantidade).replace('.', ',');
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
  gravarLocal(CHAVE_RASCUNHO, preencherRascunhoDeLancamento(item));
  gravarLocal(CHAVE_FILA, fila().filter((x) => x.codigo !== item.codigo));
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
  if (vez !== desenhandoMeus) return;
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
      contextoTela: contextoTelaAtual(),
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
    selecionarOperacao($('operacao').value, $('operacao').value === OUTRO);
  });
  $('unidade-producao-outro').addEventListener('change', () => {
    if (!estado) return;
    estado.unidadeProducaoOutro = $('unidade-producao-outro').value;
    aplicarVisibilidadePerfil();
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
  $('mais-outra-pessoa').addEventListener('click', adicionarOutraPessoa);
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
