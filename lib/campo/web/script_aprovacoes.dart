/// Comportamento da tela de aprovações: login do administrador, fila com
/// filtro por categoria e busca sem acento, tabela de produção editável,
/// resolução de "Outra pessoa", aprovação de serviços com ou sem produto e
/// cadastros rápidos.
///
/// Todo texto que veio de fora entra na página por `textContent`, nunca por
/// `innerHTML`.
const scriptAprovacoes = r'''
'use strict';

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

// O serviço contado nesta medida é colheita de café: tem peso e valor por
// talhão, e pode vir em quilos da balança.
const UNIDADE_COLHEITA = 'alqueires';

const MOTIVOS_PRODUTO = [
  ['Quantidade errada, confira', 'Quantidade errada'],
  ['Talhão errado', 'Talhão errado'],
  ['Lançamento repetido', 'Lançamento repetido'],
  ['Faltou informar produto', 'Faltou informar produto'],
];

const MOTIVOS_SERVICO = [
  ['Quantidade errada', 'Quantidade errada'],
  ['Talhão errado', 'Talhão errado'],
  ['Faltou alguém', 'Faltou alguém'],
  ['Lançamento repetido', 'Lançamento repetido'],
];

const $ = (id) => document.getElementById(id);
let cadastro = null;
let pessoas = [];
let filtroCategoria = 'todas';
let abaAtual = 'tela-fila';
let historicoAjudaAdmin = [];
let perguntandoAjudaAdmin = false;

function mensagem(texto, tipo) {
  const m = $('mensagem');
  m.textContent = texto;
  m.className = 'mensagem' + (tipo ? ' mensagem--' + tipo : '');
  m.hidden = !texto;
  if (texto) window.scrollTo(0, 0);
}

async function api(metodo, caminho, dados) {
  const opcoes = { method: metodo, credentials: 'same-origin', headers: {} };
  if (dados !== undefined) {
    opcoes.headers['Content-Type'] = 'application/json';
    opcoes.body = JSON.stringify(dados);
  }
  const r = await fetch(caminho, opcoes);
  let corpo = null;
  try { corpo = await r.json(); } catch (e) { corpo = null; }
  return { status: r.status, corpo: corpo };
}

function mostrarTela(id) {
  for (const t of document.querySelectorAll('.tela')) t.hidden = t.id !== id;
  const naPorta = id === 'tela-entrar';
  document.body.className = naPorta ? 'porta' : 'campo campo--largo';
  $('conteudo').className = naPorta ? 'porta__quadro' : 'conteudo';
  $('topo').hidden = naPorta;
  $('menu-admin').hidden = naPorta;
  // A mensagem aparece embaixo do título da tela aberta.
  $(id).querySelector('h1').after($('mensagem'));
}

// "1 lançamento" ou "3 lançamentos".
function contar(n, um, varios) {
  return formatar(n, 0) + ' ' + (n === 1 ? um : varios);
}

// Aceita "1,5", "1.5", "1.200" (milhar brasileiro) e "1.200,5".
// Null se vazio, NaN se não é número.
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

function formatar(n, casas) {
  if (n === null || n === undefined) return '';
  return Number(n).toLocaleString('pt-BR', { maximumFractionDigits: casas ?? 3 });
}

function nomeDe(arr, id) {
  const achado = (arr || []).find((x) => x.id === id);
  return achado ? achado.nome : '#' + id;
}

function semAcento(texto) {
  return String(texto || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
}

function lista(nome) {
  return (cadastro && Array.isArray(cadastro[nome])) ? cadastro[nome] : [];
}

function perfilEfetivo(l, operacaoIdOverride) {
  const opId = operacaoIdOverride !== undefined ? operacaoIdOverride : l.operacaoId;
  if (opId) {
    const op = lista('operacoes').find((o) => String(o.id) === String(opId));
    if (op) {
      const usaInsumo = typeof op.usaInsumo === 'boolean' ? op.usaInsumo : true;
      return {
        categoria: op.categoria || 'Aplicação',
        usaInsumo: usaInsumo,
        equipamento: op.equipamento || (usaInsumo ? 'obrigatorio' : 'nao'),
        unidadeProducao: op.unidadeProducao || null,
      };
    }
  }
  if (l.perfil) {
    return {
      categoria: l.perfil.categoria || 'Aplicação',
      usaInsumo: typeof l.perfil.usaInsumo === 'boolean' ? l.perfil.usaInsumo : true,
      equipamento: l.perfil.equipamento || 'obrigatorio',
      unidadeProducao: l.perfil.unidadeProducao || l.unidadeProducao || null,
    };
  }
  const temItens = Array.isArray(l.itens) && l.itens.length > 0;
  return {
    categoria: 'Outros',
    usaInsumo: temItens,
    equipamento: temItens ? 'obrigatorio' : 'opcional',
    unidadeProducao: l.unidadeProducao || null,
  };
}

// ---------------- Entrar ----------------

async function mostrarEntrar() {
  mostrarTela('tela-entrar');
  const r = await api('GET', 'api/pessoas');
  pessoas = r.corpo || [];
  const admins = pessoas.filter((p) => p.papel === 'administrador');
  const select = $('admin');
  select.replaceChildren();
  for (const p of admins) {
    const o = document.createElement('option');
    o.value = String(p.id);
    o.textContent = p.nome;
    select.appendChild(o);
  }
  if (!admins.length) {
    mensagem('Ainda não há administrador cadastrado. Quem instalou o sistema cria o primeiro.', 'erro');
  }
}

function definirVisibilidadeSenha(mostrar) {
  const campo = $('senha');
  const botao = $('mostrar-senha');
  if (!campo || !botao) return;
  campo.type = mostrar ? 'text' : 'password';
  botao.textContent = mostrar ? 'Esconder' : 'Mostrar';
  botao.setAttribute('aria-pressed', mostrar ? 'true' : 'false');
}

async function entrar(evento) {
  evento.preventDefault();
  const r = await api('POST', 'api/entrar', {
    usuarioId: Number($('admin').value),
    segredo: $('senha').value,
  });
  $('senha').value = '';
  definirVisibilidadeSenha(false);
  if (r.status !== 200) {
    mensagem((r.corpo && r.corpo.erro) || 'Não deu para entrar.', 'erro');
    return;
  }
  if (r.corpo.papel !== 'administrador') {
    await api('POST', 'api/sair', {});
    mensagem('Esta tela é só para administrador.', 'erro');
    return;
  }
  mensagem('');
  await iniciarLogado(r.corpo);
}

async function sair() {
  definirVisibilidadeSenha(false);
  await api('POST', 'api/sair', {});
  mostrarEntrar();
}

// ---------------- Fila e filtros ----------------

function criarEstadoVazioFila(titulo, descricao) {
  const bloco = document.createElement('div');
  bloco.className = 'fila-vazia';
  const t = document.createElement('strong');
  t.textContent = titulo;
  const d = document.createElement('p');
  d.textContent = descricao;
  bloco.append(t, d);
  return bloco;
}

function textoDeBusca(cartaoEl) {
  if (!cartaoEl.dataset.busca) {
    const partes = [
      '.cartao__titulo',
      '.cartao__quando',
      '.etiqueta--outro',
      '.cartao__dados',
    ].map((sel) => {
      const el = cartaoEl.querySelector(sel);
      return el ? el.textContent : '';
    });
    partes.push(cartaoEl.dataset.nomes || '');
    cartaoEl.dataset.busca = semAcento(partes.join(' '));
  }
  return cartaoEl.dataset.busca;
}

function desenharFiltrosCategoria(cartoes) {
  const barra = $('filtros-categoria');
  if (!barra) return;
  const catsPresentes = new Set();
  for (const c of cartoes) {
    if (c.dataset.categoria) catsPresentes.add(c.dataset.categoria);
  }
  if (catsPresentes.size < 2 && filtroCategoria === 'todas') {
    barra.hidden = true;
    barra.replaceChildren();
    return;
  }
  const ordem = lista('categoriasServico').length ? lista('categoriasServico') : CATEGORIAS_PADRAO;
  const opcoes = ['todas'];
  for (const c of ordem) {
    if (catsPresentes.has(c)) opcoes.push(c);
  }
  for (const c of catsPresentes) {
    if (!opcoes.includes(c)) opcoes.push(c);
  }
  barra.replaceChildren();
  for (const cat of opcoes) {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'filtro-chip';
    b.dataset.categoriaFiltro = cat;
    b.textContent = cat === 'todas' ? 'Todas' : cat;
    b.setAttribute('aria-pressed', cat === filtroCategoria ? 'true' : 'false');
    b.addEventListener('click', () => {
      filtroCategoria = cat;
      aplicarBuscaFila();
    });
    barra.appendChild(b);
  }
  barra.hidden = false;
}

function aplicarBuscaFila() {
  const termo = semAcento(($('busca-fila') ? $('busca-fila').value : '').trim());
  const cartoes = Array.from($('lista').querySelectorAll('.cartao'));
  const antigoVazio = $('lista').querySelector('.fila-vazia--busca');
  if (antigoVazio) antigoVazio.remove();

  for (const b of document.querySelectorAll('#filtros-categoria [data-categoria-filtro]')) {
    b.setAttribute('aria-pressed', b.dataset.categoriaFiltro === filtroCategoria ? 'true' : 'false');
  }

  if (!cartoes.length) return;
  let visiveis = 0;
  for (const c of cartoes) {
    const catOk = filtroCategoria === 'todas' || c.dataset.categoria === filtroCategoria;
    const termoOk = !termo || textoDeBusca(c).includes(termo);
    const combina = catOk && termoOk;
    c.hidden = !combina;
    if (combina) visiveis++;
  }
  if (!termo && filtroCategoria === 'todas') {
    $('resumo-fila').textContent = contar(cartoes.length, 'lançamento', 'lançamentos');
  } else {
    $('resumo-fila').textContent = visiveis + ' de ' + contar(cartoes.length, 'lançamento', 'lançamentos');
  }
  if (visiveis === 0 && (termo || filtroCategoria !== 'todas')) {
    const aviso = criarEstadoVazioFila(
      'Nada encontrado.',
      'Apague a busca ou escolha "Todas" para ver a fila inteira.',
    );
    aviso.classList.add('fila-vazia--busca');
    $('lista').appendChild(aviso);
  }
}

async function carregarFila() {
  const r = await api('GET', 'api/admin/lancamentos?situacao=' + $('filtro').value);
  if (r.status === 401 || r.status === 403) {
    mostrarEntrar();
    return;
  }
  if (r.status !== 200) {
    mensagem((r.corpo && r.corpo.erro) || 'Erro ao carregar a fila.', 'erro');
    return;
  }
  mostrarAlertas();
  const listaEl = $('lista');
  listaEl.replaceChildren();
  $('resumo-fila').textContent = '';
  if (!r.corpo.length) {
    desenharFiltrosCategoria([]);
    const pendente = $('filtro').value === 'pendente';
    listaEl.appendChild(criarEstadoVazioFila(
      pendente ? 'Nada para aprovar.' : 'Nada encontrado.',
      pendente ? 'O que os funcionários enviarem pelo celular aparece aqui.' : 'Escolha outra situação em "Mostrar".',
    ));
    return;
  }
  const cartoes = r.corpo.map((l) => cartao(l));
  listaEl.append(...cartoes);
  desenharFiltrosCategoria(cartoes);
  aplicarBuscaFila();
}

async function mostrarAlertas() {
  const r = await api('GET', 'api/admin/alertas');
  const alertas = r.status === 200 ? r.corpo : [];
  const caixa = $('alertas');
  caixa.hidden = !alertas.length;
  caixa.textContent = alertas.map((u) => u.travado
    ? u.nome + ' travou de tanto errar o PIN. Dê um PIN novo em Cadastros.'
    : u.nome + ' errou o PIN muitas vezes seguidas. Alguém pode estar tentando adivinhar.'
  ).join(' ');
}

function dado(dl, rotulo, valor, foraDoCadastro) {
  if (valor === null || valor === undefined || valor === '') return;
  const dt = document.createElement('dt');
  dt.textContent = rotulo;
  const dd = document.createElement('dd');
  dd.textContent = valor;
  if (foraDoCadastro) {
    const tag = document.createElement('span');
    tag.className = 'etiqueta etiqueta--outro';
    tag.textContent = 'fora do cadastro';
    dd.append(' ', tag);
  }
  dl.append(dt, dd);
}

function nomeTalhaoComArea(id) {
  const t = lista('talhoes').find((x) => x.id === id);
  if (!t) return '#' + id;
  return t.area ? t.area + ' / ' + t.nome : t.nome;
}

function nomeUsuarioCampo(id) {
  const p = (pessoas || []).find((x) => x.id === id);
  return p ? p.nome : '#' + id;
}

function nomePessoaEquipe(id) {
  const p = lista('pessoas').find((x) => x.id === id);
  return p ? p.nome : '#' + id;
}

function cartao(l) {
  const no = $('modelo-cartao').content.firstElementChild.cloneNode(true);
  const perfil = perfilEfetivo(l);
  no.classList.add('cartao--' + l.situacao);
  no.dataset.categoria = perfil.categoria || 'Outros';

  const servicoNome = l.operacaoId
    ? nomeDe(lista('operacoes'), l.operacaoId)
    : (l.operacaoOutro || 'Serviço');
  const talhoesCurtos = (l.talhaoIds || []).map((id) => nomeDe(lista('talhoes'), id));
  if (l.talhaoOutro) talhoesCurtos.push(l.talhaoOutro);
  const dia = l.data.split('-').reverse().join('/');
  no.querySelector('.cartao__titulo').textContent =
    servicoNome + (talhoesCurtos.length ? ' em ' + talhoesCurtos.join(', ') : '');
  no.querySelector('.cartao__quando').textContent = [
    dia,
    l.autor ? 'enviado por ' + l.autor : '',
    l.situacao === 'pendente' ? '' : l.situacao,
    '#' + l.id,
  ].filter(Boolean).join(', ');

  const dl = no.querySelector('.cartao__dados');
  const areas = new Set((l.talhaoIds || []).map((id) => (lista('talhoes').find((t) => t.id === id) || {}).area).filter(Boolean));
  if (l.areaId) areas.add(nomeDe(lista('areas'), l.areaId));
  if (l.areaOutro) areas.add(l.areaOutro);
  dado(dl, areas.size > 1 ? 'Áreas' : 'Área', Array.from(areas).join(' e '), Boolean(l.areaOutro));
  const daArea = (l.talhaoIds || []).every((id) => (lista('talhoes').find((t) => t.id === id) || {}).areaId === l.areaId);
  const talhoes = (l.talhaoIds || []).map(daArea ? (id) => nomeDe(lista('talhoes'), id) : nomeTalhaoComArea);
  if ((l.talhaoIds || []).length && l.sugestao && l.sugestao.areaTotalHa > 0) {
    talhoes[talhoes.length - 1] += ' (' + formatar(l.sugestao.areaTotalHa, 2) + ' ha)';
  }
  if (l.talhaoOutro) talhoes.push('"' + l.talhaoOutro + '"');
  dado(dl, 'Talhões', talhoes.join(', '), Boolean(l.talhaoOutro));
  if (l.operacaoOutro) dado(dl, 'Serviço', '"' + l.operacaoOutro + '"', true);

  const equip = (l.aplicadorIds || []).map((id) => nomeDe(lista('aplicadores'), id));
  if (l.aplicadorOutro) equip.push('"' + l.aplicadorOutro + '"');
  if (equip.length) {
    dado(dl, equip.length > 1 ? 'Equipamentos' : 'Equipamento', equip.join(' + '), Boolean(l.aplicadorOutro));
  }

  if (Array.isArray(l.pessoas) && l.pessoas.length) {
    const unidade = l.totalKg != null ? 'kg' : (l.unidadeProducao || perfil.unidadeProducao);
    const nome = (pe) => (pe.pessoaId ? (pe.nome || nomePessoaEquipe(pe.pessoaId)) : ('"' + pe.nomeOutro + '"'));
    if (l.situacao === 'pendente' && perfil.unidadeProducao === UNIDADE_COLHEITA) {
      // Quem colheu e quanto já está na tabela de aprovar, logo abaixo.
      no.dataset.nomes = l.pessoas.map(nome).join(' ');
    } else {
      const quem = l.pessoas.map((pe) => {
        const quanto = pe.pesoKg ?? pe.quantidade;
        return quanto != null && unidade
          ? nome(pe) + ' (' + formatar(quanto, 2) + ' ' + unidade + ')'
          : nome(pe);
      });
      dado(dl, 'Equipe', quem.join(', '), l.pessoas.some((pe) => !pe.pessoaId));
      const total = l.totalKg ?? l.totalProducao;
      if (total != null && unidade) {
        dado(dl, 'Total da turma', formatar(total, 2) + ' ' + unidade);
      }
    }
  } else {
    const quem = (l.trabalhadorIds || []).map(nomeUsuarioCampo);
    if (l.trabalhadorOutro) quem.push(l.trabalhadorOutro + ' (sem cadastro)');
    dado(dl, 'Quem aplicou', quem.join(', '));
  }

  if (Array.isArray(l.itens) && l.itens.length) {
    dado(dl, 'Produtos', l.itens.map((i) =>
      (i.insumoId ? nomeDe(lista('insumos'), i.insumoId) : '"' + i.produtoOutro + '"') +
      ': ' + formatar(i.quantidade) + ' ' + i.unidade +
      (i.receita ? ' (receita: ' + formatar(i.receita) + ' ' + textoDaMedida(i.receitaMedida) + ')' : '')).join('; '),
      l.itens.some((i) => !i.insumoId));
  }
  dado(dl, 'Total de calda', l.caldaTotal == null ? null : formatar(l.caldaTotal, 2) + ' L');
  dado(dl, 'Tanques', l.tanques === null ? null : formatar(l.tanques));
  if (Array.isArray(l.itens) && l.itens.length) {
    dado(dl, 'Chuva', l.horasAteChuva === null ? 'não choveu' : formatar(l.horasAteChuva) + ' h depois');
  } else if (l.horasAteChuva != null) {
    dado(dl, 'Chuva', formatar(l.horasAteChuva) + ' h depois');
  }
  dado(dl, 'Observação', l.observacao);
  dado(dl, 'Enviado em', new Date(l.enviadoEm).toLocaleString('pt-BR', { dateStyle: 'short', timeStyle: 'short' }));
  dado(dl, 'Motivo da recusa', l.motivoRecusa);
  dado(dl, 'Aplicação criada', l.aplicacaoId ? '#' + l.aplicacaoId : null);
  dado(dl, 'Serviço criado', l.servicoId ? '#' + l.servicoId : null);

  mostrarFotos(no, l.fotos);
  if (l.situacao === 'pendente') montarDecisao(no, l);
  return no;
}

function mostrarFotos(no, fotos) {
  no.querySelector('.fotos').replaceChildren(...fotos.ids.map((id, i) => {
    const link = document.createElement('a');
    link.href = 'api/admin/fotos/' + id;
    link.target = '_blank';
    link.rel = 'noopener';
    const imagem = document.createElement('img');
    imagem.loading = 'lazy';
    imagem.alt = 'Foto ' + (i + 1);
    imagem.src = link.href;
    link.appendChild(imagem);
    return link;
  }));
  const recado = no.querySelector('.cartao__recado-fotos');
  recado.textContent = fotos.recado;
  recado.hidden = !fotos.recado;
}

function marcarItem(pai, valor, texto, marcado) {
  const rotulo = document.createElement('label');
  rotulo.className = 'marcar';
  const c = document.createElement('input');
  c.type = 'checkbox';
  c.value = String(valor);
  c.checked = marcado;
  const s = document.createElement('span');
  s.textContent = texto;
  rotulo.append(c, s);
  pai.appendChild(rotulo);
  return c;
}

function campoTexto(rotulo, valor, decimal) {
  const l = document.createElement('label');
  l.className = 'campo-form';
  const s = document.createElement('span');
  s.className = 'campo-form__rotulo';
  s.textContent = rotulo;
  const i = document.createElement('input');
  i.type = 'text';
  i.className = 'campo-form__entrada';
  if (decimal) i.inputMode = 'decimal';
  i.value = valor || '';
  l.append(s, i);
  return { rotulo: l, entrada: i };
}

function campoSelect(rotulo, itens, valor) {
  const l = document.createElement('label');
  l.className = 'campo-form';
  const s = document.createElement('span');
  s.className = 'campo-form__rotulo';
  s.textContent = rotulo;
  const sel = document.createElement('select');
  sel.className = 'campo-form__entrada';
  for (const [v, t] of itens) {
    const o = document.createElement('option');
    o.value = v;
    o.textContent = t;
    sel.appendChild(o);
  }
  if (valor !== undefined) sel.value = valor;
  l.append(s, sel);
  return { rotulo: l, entrada: sel };
}

// Caixa amarela para o que veio como "Outro" (talhão, trabalho, equipamento, produto).
function caixaResolver(pai, estado, chave, titulo, montarCampos, cadastrar) {
  const caixa = document.createElement('div');
  caixa.className = 'resolver-outro';
  const t = document.createElement('p');
  t.className = 'resolver-outro__titulo';
  t.textContent = titulo;
  const linha = document.createElement('div');
  linha.className = 'resolver-outro__linha';
  const campos = montarCampos(linha);
  const botao = document.createElement('button');
  botao.type = 'button';
  botao.className = 'botao';
  botao.textContent = 'Cadastrar e usar';
  linha.appendChild(botao);
  const jaCorrigi = document.createElement('label');
  jaCorrigi.className = 'marcar';
  const c = document.createElement('input');
  c.type = 'checkbox';
  const s = document.createElement('span');
  s.textContent = 'Já escolhi o certo na lista acima';
  jaCorrigi.append(c, s);
  const resolver = (texto) => {
    estado[chave] = true;
    caixa.classList.add('resolver-outro--ok');
    t.textContent = texto;
    linha.hidden = true;
    jaCorrigi.hidden = true;
  };
  c.addEventListener('change', () => {
    estado[chave] = c.checked;
    caixa.classList.toggle('resolver-outro--ok', c.checked);
  });
  botao.addEventListener('click', async () => {
    if (botao.disabled) return;
    botao.disabled = true;
    try {
      const feito = await cadastrar(campos);
      if (feito) resolver(feito);
    } finally {
      botao.disabled = false;
    }
  });
  estado[chave] = false;
  caixa.append(t, linha, jaCorrigi);
  pai.appendChild(caixa);
}

async function cadastrarRapido(endpoint, dados) {
  const r = await api('POST', 'api/admin/cadastros/' + endpoint, dados);
  if (r.status === 409 && r.corpo && r.corpo.confirmar) {
    mensagem(r.corpo.erro + ' Toque em "Cadastrar e usar" de novo para gravar assim mesmo.', 'erro');
    if (dados.confirmado) return null;
    return { repetir: true };
  }
  if (r.status !== 200) {
    mensagem((r.corpo && r.corpo.erro) || 'Não deu para cadastrar.', 'erro');
    return null;
  }
  mensagem('');
  await carregarCadastroBase();
  return r.corpo;
}

function renderizarMotivosRapidos(no, l, perfil) {
  const container = no.querySelector('.motivos-rapidos');
  container.replaceChildren();
  const motivos = perfil.usaInsumo ? MOTIVOS_PRODUTO : MOTIVOS_SERVICO;
  const campoMotivo = no.querySelector('.cartao__motivo');
  for (const [valor, rotulo] of motivos) {
    const chip = document.createElement('button');
    chip.type = 'button';
    chip.className = 'filtro-chip';
    chip.setAttribute('data-motivo-rapido', valor);
    chip.textContent = rotulo;
    chip.addEventListener('click', () => {
      campoMotivo.value = valor;
      campoMotivo.focus();
    });
    container.appendChild(chip);
  }
}

// "1 alqueire deste talhão: 34 kg, R$ 32,00", com o que já se sabe.
function textoDoAlqueire(alqueire) {
  const sabe = [];
  if (alqueire && alqueire.pesoKg != null) sabe.push(formatar(alqueire.pesoKg, 2) + ' kg');
  if (alqueire && alqueire.valor != null) sabe.push(reais(alqueire.valor));
  return sabe.length ? '1 alqueire deste talhão: ' + sabe.join(', ') : '';
}

function reais(valor) {
  return valor.toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' });
}

// A mesma conta do servidor, em centésimos inteiros: quantos alqueires dá
// cada número e quanto valem. Null enquanto falta o peso ou o valor.
const centesimos = (n) => Math.round(n * 100);

function emAlqueires(quanto, emQuilos, alqueire) {
  if (!emQuilos) return quanto;
  if (!alqueire || alqueire.pesoKg == null) return null;
  const peso = centesimos(alqueire.pesoKg);
  return Math.max(1, Math.floor((centesimos(quanto) * 200 + peso) / (2 * peso))) / 100;
}

function valorDosAlqueires(alqueires, alqueire) {
  if (alqueires === null || !alqueire || alqueire.valor == null) return null;
  return Math.floor((centesimos(alqueires) * centesimos(alqueire.valor) + 50) / 100) / 100;
}

function recebeSoClt(pe) {
  const id = String(pe.pessoaId || pe.quemE || '');
  return lista('pessoas').some((p) => p.soClt && String(p.id) === id);
}

// Quem é o nome que veio escrito à mão numa colheita. Já vem respondido,
// menos quando alguém da equipe tem o mesmo primeiro nome: pode ser a mesma
// pessoa.
function palpiteDeQuemE(nome) {
  const primeiro = (texto) => semAcento(texto).trim().split(/\s+/)[0];
  const igual = lista('pessoas').find((p) => semAcento(p.nome).trim() === semAcento(nome).trim());
  if (igual) return String(igual.id);
  return lista('pessoas').some((p) => primeiro(p.nome) === primeiro(nome)) ? '' : 'nova';
}

function montarDecisao(no, l) {
  const form = no.querySelector('.cartao__decisao');
  form.hidden = false;
  const resolvidos = {};
  const confirmarCadastro = {};

  // Estado editável das pessoas (formato novo)
  const pessoasEdit = Array.isArray(l.pessoas)
    ? l.pessoas.map((pe) => ({
      pessoaId: pe.pessoaId || null,
      nome: pe.nome || (pe.pessoaId ? nomePessoaEquipe(pe.pessoaId) : ''),
      nomeOutro: pe.nomeOutro || null,
      quemE: pe.nomeOutro ? palpiteDeQuemE(pe.nomeOutro) : '',
      quantidade: formatar(pe.pesoKg ?? pe.quantidade, 2),
      resolvido: Boolean(pe.pessoaId),
    }))
    : [];

  const botaoAprovar = no.querySelector('.cartao__aprovar');
  const grupoPessoas = no.querySelector('.cartao__grupo-pessoas');
  const grupoEquip = no.querySelector('.cartao__grupo-equipamentos');
  const grupoProd = no.querySelector('.cartao__grupo-produtos');
  const blocoCalda = no.querySelector('.cartao__bloco-calda');
  const campoCaldaTotal = no.querySelector('.cartao__calda');
  const porHa = no.querySelector('.cartao__por-ha');

  const unidadeEscolhida = () => {
    const opSelVal = no.querySelector('.cartao__operacao').value || null;
    const perfil = perfilEfetivo(l, opSelVal);
    return opSelVal ? perfil.unidadeProducao : (perfil.unidadeProducao || l.unidadeProducao);
  };
  const naColheita = () => unidadeEscolhida() === UNIDADE_COLHEITA;

  // Colheita: a medida dos números e o alqueire do talhão marcado.
  const campoEm = no.querySelector('.cartao__em');
  campoEm.value = l.totalKg != null ? 'quilos' : 'alqueires';
  const emQuilos = () => naColheita() && campoEm.value === 'quilos';
  let alqueire = l.sugestao ? l.sugestao.alqueire : null;
  const talhaoUnico = () => {
    const marcados = no.querySelectorAll('.cartao__talhoes input:checked');
    return marcados.length === 1 ? Number(marcados[0].value) : null;
  };
  let talhaoDoAlqueire = null;

  const atualizarEstadoBotaoAprovar = () => {
    // Na colheita o próprio campo "Escolha quem é" avisa ao tocar em aprovar.
    const pessoasPendentes = !naColheita() && pessoasEdit.some((p) => !p.pessoaId);
    botaoAprovar.disabled = pessoasPendentes;
    if (pessoasPendentes) {
      botaoAprovar.title = 'Cadastre ou escolha todas as pessoas marcadas em amarelo antes de aprovar.';
    } else {
      botaoAprovar.title = '';
    }
  };

  const atualizarTotalPessoas = () => {
    const unidade = unidadeEscolhida();
    const tfoot = no.querySelector('.cartao__pessoas-rodape');
    tfoot.replaceChildren();
    if (!unidade) return;
    const quantosDe = (turma) => turma
      .map((pe) => numero(pe.quantidade))
      .filter((q) => q !== null && !Number.isNaN(q) && q > 0);
    const turma = pessoasEdit.filter((pe) => !(naColheita() && pe.quemE === 'tirar'));
    const quantos = quantosDe(turma);
    if (!quantos.length) return;
    const somar = (numeros) => numeros.reduce((t, n) => t + centesimos(n), 0) / 100;
    const tr = document.createElement('tr');
    const th = document.createElement('th');
    th.textContent = 'Total da turma';
    const tdQtd = document.createElement('td');
    tdQtd.textContent = formatar(somar(quantos), 2) + ' ' + (emQuilos() ? 'kg' : unidade);
    if (naColheita()) {
      const alqueiresDe = (quais) => quais.map((q) => emAlqueires(q, emQuilos(), alqueire)).filter((q) => q !== null);
      const alqueires = alqueiresDe(quantos);
      // Quem recebe só CLT conta nos alqueires, e não no dinheiro.
      const valores = alqueiresDe(quantosDe(turma.filter((pe) => !recebeSoClt(pe))))
        .map((q) => valorDosAlqueires(q, alqueire)).filter((v) => v !== null);
      const mais = [];
      if (emQuilos() && alqueires.length) mais.push(formatar(somar(alqueires), 2) + ' alqueires');
      if (valores.length) mais.push(reais(somar(valores)));
      for (const texto of mais) {
        const s = document.createElement('small');
        s.textContent = texto;
        tdQtd.appendChild(s);
      }
    }
    tr.append(th, tdQtd);
    tfoot.appendChild(tr);
  };

  // O peso e o valor do alqueire, e o que falta para a conta sair.
  const mostrarAlqueire = () => {
    const bloco = no.querySelector('.cartao__medida');
    bloco.hidden = !naColheita();
    const texto = textoDoAlqueire(alqueire);
    const falta = [];
    if (talhaoUnico() !== null) {
      if (emQuilos() && (!alqueire || alqueire.pesoKg == null)) falta.push('peso');
      if (!alqueire || alqueire.valor == null) falta.push('valor');
    }
    no.querySelector('.cartao__alqueire').textContent = [
      texto ? texto + '.' : '',
      falta.length
        ? 'Falta o ' + falta.join(' e o ') + ' do alqueire deste talhão. Pode aprovar assim: a conta sai ' +
          'quando preencher no painel, em Colheita, Peso e valor.'
        : '',
    ].filter(Boolean).join(' ');
  };

  // Colheita: de quem é o nome que veio escrito à mão. Pessoa nova entra na
  // equipe como temporário ao aprovar.
  const selectQuemE = (pe) => {
    const sel = document.createElement('select');
    sel.className = 'campo-form__entrada';
    sel.setAttribute('aria-label', 'Quem é ' + pe.nomeOutro);
    sel.required = true;
    const opcoes = [['', 'Escolha quem é'], ['nova', 'Pessoa nova'], ['tirar', 'Tirar da lista']]
      .concat(lista('pessoas').map((p) => [String(p.id), 'É ' + p.nome]));
    for (const [v, t] of opcoes) {
      const o = document.createElement('option');
      o.value = v;
      o.textContent = t;
      sel.appendChild(o);
    }
    sel.value = pe.quemE;
    sel.addEventListener('change', () => {
      pe.quemE = sel.value;
      atualizarTotalPessoas();
    });
    return sel;
  };

  const renderizarPessoas = () => {
    const unidade = emQuilos() ? 'quilos' : unidadeEscolhida();
    const contaProducao = Boolean(unidade);
    const colheita = naColheita();
    mostrarAlqueire();
    const temOutroPessoa = pessoasEdit.some((pe) => !pe.pessoaId);
    if (!pessoasEdit.length) {
      grupoPessoas.hidden = true;
      atualizarEstadoBotaoAprovar();
      return;
    }
    if (!contaProducao && !temOutroPessoa) {
      // Sem produção e sem "Outra pessoa" pendente: já está resumido no card
      grupoPessoas.hidden = true;
      atualizarEstadoBotaoAprovar();
      return;
    }
    grupoPessoas.hidden = false;
    no.querySelector('.cartao__titulo-pessoas').textContent = colheita
      ? 'Quem colheu e quanto'
      : contaProducao
        ? 'Quem trabalhou e quanto fez'
        : 'Quem trabalhou';
    const colunaQtd = no.querySelector('.cartao__col-qtd');
    colunaQtd.hidden = !contaProducao;
    if (contaProducao) colunaQtd.textContent = unidade[0].toUpperCase() + unidade.slice(1);

    const aviso = no.querySelector('.cartao__aviso-producao');
    if (temOutroPessoa) {
      aviso.textContent = colheita
        ? 'Tem gente fora da equipe. Pessoa nova entra como temporário quando você aprovar. ' +
          'Se já tem cadastro com outro nome, escolha o nome certo.'
        : 'Tem gente fora da equipe. Cadastre ou escolha alguém da lista para poder aprovar.';
      aviso.hidden = false;
    } else {
      aviso.hidden = true;
      aviso.textContent = '';
    }

    const tbody = no.querySelector('.cartao__pessoas');
    tbody.replaceChildren();
    pessoasEdit.forEach((pe) => {
      const tr = document.createElement('tr');
      const eraOutro = Boolean(pe.nomeOutro);
      if (!pe.pessoaId) tr.className = 'linha-pessoa-producao--outro';
      else if (eraOutro) tr.className = 'linha-pessoa-producao--resolvido';

      const tdNome = document.createElement('td');
      const nomeSpan = document.createElement('strong');
      nomeSpan.textContent = pe.pessoaId
        ? (pe.nome || nomePessoaEquipe(pe.pessoaId))
        : (pe.nomeOutro || 'Outra pessoa');
      tdNome.appendChild(nomeSpan);

      // Quem não está na equipe ganha uma linha embaixo, para resolver.
      let linhaDeAcoes = null;
      if (eraOutro && !pe.pessoaId && colheita) {
        tdNome.appendChild(selectQuemE(pe));
      } else if (eraOutro && !pe.pessoaId) {
        const tag = document.createElement('span');
        tag.className = 'etiqueta etiqueta--outro';
        tag.textContent = 'fora da equipe';
        tdNome.append(' ', tag);

        const acoes = document.createElement('div');
        acoes.className = 'pessoa-outro-acoes';

        // Opção 1: escolher existente
        const selExist = document.createElement('select');
        selExist.className = 'campo-form__entrada pessoa-outro-select';
        selExist.setAttribute('aria-label', 'Escolher alguém da equipe');
        const oVazio = document.createElement('option');
        oVazio.value = '';
        oVazio.textContent = 'É alguém da lista';
        selExist.appendChild(oVazio);
        for (const pCad of lista('pessoas')) {
          const o = document.createElement('option');
          o.value = String(pCad.id);
          o.textContent = pCad.nome + (pCad.vinculo ? ' (' + pCad.vinculo + ')' : '');
          selExist.appendChild(o);
        }
        selExist.addEventListener('change', () => {
          if (!selExist.value) return;
          const idEsc = Number(selExist.value);
          pe.pessoaId = idEsc;
          pe.nome = nomePessoaEquipe(idEsc);
          pe.resolvido = true;
          renderizarPessoas();
        });

        // Opção 2: cadastrar na equipe (1 toque)
        const selVinc = document.createElement('select');
        selVinc.className = 'campo-form__entrada pessoa-outro-vinculo';
        selVinc.setAttribute('aria-label', 'Vínculo');
        for (const [v, t] of [['diarista', 'Diarista'], ['fixo', 'Fixo'], ['empreita', 'Empreita']]) {
          const o = document.createElement('option');
          o.value = v;
          o.textContent = t;
          selVinc.appendChild(o);
        }
        const btnCad = document.createElement('button');
        btnCad.type = 'button';
        btnCad.className = 'botao pessoa-outro-cadastrar';
        btnCad.textContent = 'Cadastrar na equipe';
        btnCad.addEventListener('click', async () => {
          if (btnCad.disabled) return;
          btnCad.disabled = true;
          try {
            const novo = await cadastrarRapido('pessoa', {
              nome: pe.nomeOutro,
              vinculo: selVinc.value,
            });
            if (!novo) return;
            pe.pessoaId = novo.id;
            pe.nome = novo.nome;
            pe.resolvido = true;
            // Atualiza todos os selects de pessoas existentes abertos na fila
            // sem perder a seleção atual de outros cartões.
            const rotuloNovo = novo.nome + (novo.vinculo ? ' (' + novo.vinculo + ')' : '');
            for (const sel of document.querySelectorAll('select.pessoa-outro-select')) {
              const jaTem = Array.from(sel.options).some((o) => o.value === String(novo.id));
              if (!jaTem) {
                const opt = document.createElement('option');
                opt.value = String(novo.id);
                opt.textContent = rotuloNovo;
                sel.appendChild(opt);
              }
            }
            renderizarPessoas();
            mensagem(novo.nome + ' foi para a equipe.', 'ok');
          } finally {
            btnCad.disabled = false;
          }
        });

        acoes.append(selVinc, btnCad, selExist);
        linhaDeAcoes = document.createElement('tr');
        linhaDeAcoes.className = 'linha-pessoa-producao--outro';
        const tdAcoes = document.createElement('td');
        tdAcoes.colSpan = contaProducao ? 2 : 1;
        tdAcoes.appendChild(acoes);
        linhaDeAcoes.appendChild(tdAcoes);
      } else if (eraOutro && pe.pessoaId) {
        const tag = document.createElement('span');
        tag.className = 'etiqueta';
        tag.textContent = 'na equipe';
        tdNome.append(' ', tag);
      }

      tr.appendChild(tdNome);

      if (contaProducao) {
        const tdQtd = document.createElement('td');
        const inQtd = entrada('linha-pessoa__qtd', pe.quantidade);
        inQtd.placeholder = 'opcional';
        inQtd.setAttribute('aria-label', 'Quantidade de ' + (pe.nome || pe.nomeOutro || 'pessoa'));
        const conversao = document.createElement('small');
        const converter = () => {
          const q = emQuilos() ? numero(pe.quantidade) : null;
          const alq = q > 0 ? emAlqueires(q, true, alqueire) : null;
          conversao.textContent = alq === null ? '' : formatar(alq, 2) + ' alq.';
        };
        converter();
        inQtd.addEventListener('input', () => {
          pe.quantidade = inQtd.value;
          converter();
          atualizarTotalPessoas();
        });
        tdQtd.append(inQtd, conversao);
        tr.append(tdQtd);
      }

      tbody.appendChild(tr);
      if (linhaDeAcoes) tbody.appendChild(linhaDeAcoes);
    });

    atualizarTotalPessoas();
    atualizarEstadoBotaoAprovar();
  };

  const aplicarPerfilNoCartao = () => {
    const opSelVal = no.querySelector('.cartao__operacao').value || null;
    const perfil = perfilEfetivo(l, opSelVal);
    no.dataset.categoria = perfil.categoria || 'Outros';
    const usaProd = perfil.usaInsumo === true;
    grupoProd.hidden = !usaProd;
    grupoEquip.hidden = perfil.equipamento === 'nao';
    atualizarDivisao();
    botaoAprovar.textContent = textoDeAprovar();
    renderizarMotivosRapidos(no, l, perfil);
    renderizarPessoas();
  };

  // Com mais de um equipamento marcado, cada um diz quanto fez e a calda dele,
  // no lugar da calda única. A pessoa escreve o total de litros, e a tela diz
  // quanto dá por hectare. Igual ao painel (ui-shell.js).
  const blocoDivisao = no.querySelector('.cartao__divisao');
  const semDivisao = no.querySelector('.cartao__sem-divisao');
  const partes = [];
  const marcarEquipamento = (a, texto, marcado) => {
    const linha = document.createElement('div');
    linha.className = 'linha-parte';
    linha.dataset.id = a.id;
    const nome = document.createElement('p');
    nome.className = 'linha-parte__nome';
    nome.textContent = a.nome;
    const fez = entrada('linha-parte__fez', '');
    const calda = entrada('linha-parte__calda', '');
    calda.placeholder = a.tipo === 'drone' ? 'Ex.: 70' : 'Ex.: 600';
    const campoCalda = comRotulo('Calda (L)', calda);
    const porHaDele = document.createElement('p');
    porHaDele.className = 'linha-parte__por-ha';
    linha.append(nome, comRotulo('Fez (ha)', fez), campoCalda, porHaDele);
    no.querySelector('.cartao__partes').appendChild(linha);
    const marca = marcarItem(no.querySelector('.cartao__aplicadores'), a.id, texto, marcado);
    partes.push({ marca, linha, fez, calda, campoCalda, porHaDele, posto: null });
  };
  const atualizarDivisao = () => {
    const usaProd = perfilEfetivo(l, no.querySelector('.cartao__operacao').value || null).usaInsumo === true;
    const marcadas = partes.filter((p) => p.marca.checked);
    const varios = usaProd && marcadas.length > 1;
    const dividindo = varios && !semDivisao.checked;
    blocoDivisao.hidden = !varios;
    // O sólido só vai em calda quando tem receita.
    const produtos = Array.from(no.querySelectorAll('.linha-produto'), (p) => ({
      nome: p.querySelector('.linha-produto__insumo').selectedOptions[0].textContent,
      gasto: numero(p.querySelector('.linha-produto__qtd').value),
      unidade: p.querySelector('.linha-produto__unidade').value,
      receita: numero(p.querySelector('.linha-produto__receita').value),
      medida: p.querySelector('.linha-produto__receita-medida').value,
    }));
    const semCalda = produtos.length > 0
      && produtos.every((p) => (p.unidade === 'kg' || p.unidade === 'g') && !(p.receita > 0));
    blocoCalda.hidden = !usaProd || dividindo || semCalda;
    campoCaldaTotal.required = !blocoCalda.hidden;
    no.querySelector('.cartao__so-calda').hidden = semCalda;
    no.querySelector('.cartao__sem-calda').hidden = !semCalda;
    for (const p of partes) {
      p.linha.hidden = !dividindo || !p.marca.checked;
      p.campoCalda.hidden = semCalda;
      p.fez.required = !p.linha.hidden;
      p.calda.required = !p.linha.hidden && !semCalda;
    }
    const area = Array.from(no.querySelectorAll('.cartao__talhoes input:checked'), (c) =>
      (lista('talhoes').find((t) => String(t.id) === c.value) || {}).hectares || 0)
      .reduce((s, ha) => s + ha, 0);
    const total = numero(campoCaldaTotal.value);
    if (!(total > 0)) porHa.textContent = '';
    else if (!area) porHa.textContent = 'Marque os talhões para ver quanto dá por hectare.';
    else porHa.textContent = 'Dá ' + formatar(total / area, 2) + ' L/ha nos ' + formatar(area, 2) + ' ha marcados.';

    const litros = dividindo
      ? marcadas.reduce((s, p) => s + (numero(p.calda.value) || 0), 0)
      : total;
    const daReceita = no.querySelector('.cartao__pela-receita');
    daReceita.textContent = usaProd && litros > 0 ? pelaReceita(produtos, litros) : '';
    daReceita.hidden = !daReceita.textContent;

    const soma = no.querySelector('.cartao__soma');
    soma.hidden = !dividindo;
    if (!dividindo) return;

    const somar = (quais) => quais.reduce((s, p) => s + (numero(p.fez.value) || 0), 0);
    // Quando só falta um, ele fez o resto da área. O campo em que a pessoa
    // está escrevendo fica quieto.
    const faltam = marcadas.filter((p) => !p.fez.value.trim() || p.fez.value === p.posto);
    const dito = somar(marcadas.filter((p) => !faltam.includes(p)));
    const resto = faltam.length === 1 && dito && area - dito >= 0.01 ? formatar(area - dito, 2) : '';
    for (const p of faltam) {
      if (p.fez === document.activeElement) continue;
      p.fez.value = resto;
      p.posto = resto;
    }
    for (const p of partes) {
      const dele = numero(p.calda.value) / numero(p.fez.value);
      p.porHaDele.textContent = !semCalda && dele > 0 && Number.isFinite(dele)
        ? 'Dá ' + formatar(dele, 2) + ' L/ha' : '';
    }
    const feitos = somar(marcadas);
    const falta = area - feitos;
    if (!area) soma.textContent = 'Marque os talhões para conferir a soma.';
    else if (!feitos) soma.textContent = 'Os talhões marcados têm ' + formatar(area, 2) + ' ha.';
    else if (falta > 0.1001) soma.textContent = 'Somam ' + formatar(feitos, 2) + ' ha. ' + (falta < 2 ? 'Falta ' : 'Faltam ') + formatar(falta, 2) + ' ha da área dos talhões marcados.';
    else if (falta < -0.1001) soma.textContent = 'Somam ' + formatar(feitos, 2) + ' ha: ' + formatar(-falta, 2) + ' ha a mais que a área dos talhões marcados.';
    else soma.textContent = 'Somam ' + formatar(feitos, 2) + ' ha, a área toda dos talhões marcados.';
  };
  form.addEventListener('input', (e) => {
    for (const p of partes) if (p.fez === e.target) p.posto = null;
    atualizarDivisao();
  });
  form.addEventListener('change', atualizarDivisao);
  blocoDivisao.addEventListener('focusout', atualizarDivisao);

  const textoDeAprovar = () => {
    if (naColheita()) return 'Aprovar colheita';
    const perfil = perfilEfetivo(l, no.querySelector('.cartao__operacao').value || null);
    return perfil.usaInsumo === true ? 'Aprovar aplicação' : 'Aprovar serviço';
  };

  // Talhões, agrupados por área.
  const talhoes = no.querySelector('.cartao__talhoes');
  const grupos = new Map();
  for (const a of lista('areas')) grupos.set(a.id, { nome: a.nome, itens: [] });
  for (const t of lista('talhoes')) {
    if (!grupos.has(t.areaId)) grupos.set(t.areaId, { nome: t.area || 'Sem área', itens: [] });
    grupos.get(t.areaId).itens.push(t);
  }
  const blocosArea = new Map();
  // À vista ficam só as áreas anotadas; as outras abrem quando a pessoa errou.
  const outrasAreas = no.querySelector('.cartao__outras-areas');
  const novaArea = (areaId, nome) => {
    const bloco = document.createElement('div');
    const titulo = document.createElement('p');
    titulo.className = 'cartao__area';
    titulo.textContent = nome;
    const grade = document.createElement('div');
    grade.className = 'cartao__marcar';
    bloco.append(titulo, grade);
    blocosArea.set(areaId, grade);
    return bloco;
  };
  for (const [areaId, g] of grupos.entries()) {
    if (!g.itens.length) continue;
    const bloco = novaArea(areaId, g.nome);
    for (const t of g.itens) {
      marcarItem(blocosArea.get(areaId), t.id, t.nome + ' (' + formatar(t.hectares, 2) + ' ha)', (l.talhaoIds || []).includes(t.id));
    }
    if (areaId === l.areaId || g.itens.some((t) => (l.talhaoIds || []).includes(t.id))) {
      talhoes.appendChild(bloco);
    } else {
      outrasAreas.appendChild(bloco);
      outrasAreas.hidden = false;
    }
  }
  if (l.talhaoOutro || l.areaOutro) {
    const veio = (l.areaOutro ? 'área "' + l.areaOutro + '", ' : '') + 'talhão "' + (l.talhaoOutro || '') + '"';
    caixaResolver(no.querySelector('.cartao__outro-talhao'), resolvidos, 'talhao',
      'Fora do cadastro: ' + veio,
      (linha) => {
        const opcoesArea = lista('areas').map((a) => [String(a.id), a.nome]);
        if (l.areaOutro) opcoesArea.unshift(['nova', 'Área nova: ' + l.areaOutro]);
        const area = campoSelect('Área', opcoesArea, l.areaId ? String(l.areaId) : (opcoesArea[0] || [''])[0]);
        const nome = campoTexto('Nome do talhão', l.talhaoOutro || '');
        const ha = campoTexto('Hectares', '', true);
        linha.append(area.rotulo, nome.rotulo, ha.rotulo);
        return { area: area.entrada, nome: nome.entrada, ha: ha.entrada };
      },
      async (c) => {
        let areaId = Number(c.area.value);
        if (c.area.value === 'nova') {
          const a = await cadastrarRapido('area', { nome: l.areaOutro });
          if (!a) return null;
          areaId = a.id;
          c.area.replaceChildren();
          const o = document.createElement('option');
          o.value = String(a.id);
          o.textContent = a.nome;
          c.area.appendChild(o);
        }
        const dados = { areaId: areaId, nome: c.nome.value.trim(), hectares: numero(c.ha.value) };
        if (confirmarCadastro.talhao) dados.confirmado = true;
        const t = await cadastrarRapido('talhao', dados);
        if (t && t.repetir) { confirmarCadastro.talhao = true; return null; }
        if (!t) return null;
        if (!blocosArea.has(t.areaId)) talhoes.prepend(novaArea(t.areaId, t.area));
        const grade = blocosArea.get(t.areaId);
        const fechada = grade.closest('details');
        if (fechada) fechada.open = true;
        marcarItem(grade, t.id, t.nome + ' (' + formatar(t.hectares, 2) + ' ha), novo', true);
        form.dispatchEvent(new Event('change'));
        return 'Talhão "' + t.nome + '" cadastrado em ' + t.area + ' e marcado.';
      });
  }

  // Trabalho (operação).
  const op = no.querySelector('.cartao__operacao');
  const vazio = document.createElement('option');
  vazio.value = '';
  vazio.textContent = l.operacaoOutro ? 'Escolha (veio: "' + l.operacaoOutro + '")' : 'Escolha';
  op.appendChild(vazio);
  for (const o of lista('operacoes')) {
    const opt = document.createElement('option');
    opt.value = String(o.id);
    opt.textContent = o.nome;
    op.appendChild(opt);
  }
  op.value = l.operacaoId ? String(l.operacaoId) : '';
  op.addEventListener('change', aplicarPerfilNoCartao);

  if (l.operacaoOutro) {
    caixaResolver(no.querySelector('.cartao__outro-operacao'), resolvidos, 'operacao',
      'Fora do cadastro: serviço "' + l.operacaoOutro + '"',
      (linha) => {
        const nome = campoTexto('Nome do serviço', l.operacaoOutro);
        linha.append(nome.rotulo);
        return { nome: nome.entrada };
      },
      async (c) => {
        const temItens = Array.isArray(l.itens) && l.itens.length > 0;
        const payloadOp = {
          nome: c.nome.value.trim(),
          categoria: temItens ? 'Aplicação' : 'Outros',
          usaInsumo: temItens,
          equipamento: temItens ? 'obrigatorio' : 'opcional',
          unidadeProducao: l.unidadeProducao || null,
        };
        const o = await cadastrarRapido('operacao', payloadOp);
        if (!o) return null;
        const opt = document.createElement('option');
        opt.value = String(o.id);
        opt.textContent = o.nome;
        op.appendChild(opt);
        op.value = String(o.id);
        aplicarPerfilNoCartao();
        return 'Serviço "' + o.nome + '" cadastrado e escolhido.';
      });
  }

  // Equipamentos (aplicadores).
  const aplicadores = no.querySelector('.cartao__aplicadores');
  aplicadores.classList.add('cartao__marcar');
  for (const a of lista('aplicadores')) {
    marcarEquipamento(a, a.nome, (l.aplicadorIds || []).includes(a.id));
  }
  if (l.aplicadorOutro) {
    caixaResolver(no.querySelector('.cartao__outro-aplicador'), resolvidos, 'aplicador',
      'Fora do cadastro: equipamento "' + l.aplicadorOutro + '"',
      (linha) => {
        const tipo = campoSelect('Tipo', [['bomba costal', 'Bomba costal'], ['trator', 'Trator'], ['drone', 'Drone']]);
        const modelo = campoTexto('Modelo', l.aplicadorOutro);
        linha.append(tipo.rotulo, modelo.rotulo);
        return { tipo: tipo.entrada, modelo: modelo.entrada };
      },
      async (c) => {
        const a = await cadastrarRapido('aplicador', { tipo: c.tipo.value, modelo: c.modelo.value.trim() });
        if (!a) return null;
        marcarEquipamento(a, a.nome + ', novo', true);
        form.dispatchEvent(new Event('change'));
        return 'Equipamento "' + a.nome + '" cadastrado e marcado.';
      });
  }

  // Produtos.
  const corpo = no.querySelector('.cartao__produtos');
  (l.itens || []).forEach((item, i) => {
    const linhaDoItem = document.createElement('div');
    linhaDoItem.className = 'linha-produto';
    const select = document.createElement('select');
    select.className = 'campo-form__entrada linha-produto__insumo';
    const vazioP = document.createElement('option');
    vazioP.value = '';
    vazioP.textContent = item.produtoOutro ? 'Escolha (veio: "' + item.produtoOutro + '")' : 'Escolha';
    select.appendChild(vazioP);
    for (const ins of lista('insumos')) {
      const o = document.createElement('option');
      o.value = String(ins.id);
      o.textContent = ins.nome;
      o.selected = ins.id === item.insumoId;
      select.appendChild(o);
    }
    const celProduto = document.createElement('div');
    celProduto.className = 'linha-produto__campo linha-produto__campo--nome';
    celProduto.appendChild(comRotulo('Produto', select));
    const foraDoCadastro = document.createElement('div');
    foraDoCadastro.className = 'linha-produto__fora';
    if (!item.insumoId && item.produtoOutro) {
      caixaResolver(foraDoCadastro, resolvidos, 'produto' + i,
        'Fora do cadastro: "' + item.produtoOutro + '"',
        (linha) => {
          const nome = campoTexto('Nome', item.produtoOutro);
          const tipo = campoTexto('Tipo', '');
          tipo.entrada.placeholder = 'Ex.: Fungicida';
          linha.append(nome.rotulo, tipo.rotulo);
          return { nome: nome.entrada, tipo: tipo.entrada };
        },
        async (c) => {
          const p = await cadastrarRapido('insumo', { nome: c.nome.value.trim(), tipo: c.tipo.value.trim() });
          if (!p) return null;
          for (const sel of document.querySelectorAll('.linha-produto__insumo')) {
            const o = document.createElement('option');
            o.value = String(p.id);
            o.textContent = p.nome;
            sel.appendChild(o);
          }
          select.value = String(p.id);
          form.dispatchEvent(new Event('change'));
          return 'Produto "' + p.nome + '" cadastrado e escolhido.';
        });
    }
    const qtd = entrada('linha-produto__qtd', formatar(item.quantidade));
    const unidade = document.createElement('select');
    unidade.className = 'campo-form__entrada linha-produto__unidade';
    for (const u of (cadastro.unidades || ['L', 'mL', 'kg', 'g'])) {
      const o = document.createElement('option');
      o.value = u;
      o.textContent = u;
      o.selected = u === item.unidade;
      unidade.appendChild(o);
    }
    const dose = document.createElement('span');
    dose.className = 'linha-produto__dose';
    const d = l.sugestao && l.sugestao.doses ? l.sugestao.doses[i] : null;
    dose.textContent = textoDose(d);
    const prevista = entrada('linha-produto__prevista', '');
    prevista.placeholder = item.receita == null ? 'igual' : 'Pela receita';
    const receita = entrada('linha-produto__receita', item.receita == null ? '' : formatar(item.receita));
    receita.placeholder = 'Ex.: 5';
    const medida = document.createElement('select');
    medida.className = 'campo-form__entrada linha-produto__receita-medida';
    for (const agua of ['1000L', '100L']) {
      for (const u of ['L', 'mL', 'kg', 'g']) {
        const o = document.createElement('option');
        o.value = u + '/' + agua;
        o.textContent = textoDaMedida(o.value);
        o.selected = o.value === (item.receitaMedida || item.unidade + '/1000L');
        medida.appendChild(o);
      }
    }
    const campoMedida = comRotulo('Medida da receita', medida);
    campoMedida.classList.add('linha-produto__campo--receita');
    linhaDoItem.append(celProduto, comRotulo('Gasto', qtd), comRotulo('Medida', unidade),
      comRotulo('Dose', dose), comRotulo('Pedida por ha', prevista), comRotulo('Receita', receita), campoMedida, foraDoCadastro);
    corpo.appendChild(linhaDoItem);
  });

  campoCaldaTotal.value = (l.sugestao && l.sugestao.caldaSugerida) ? formatar(l.sugestao.caldaSugerida) : '';
  talhaoDoAlqueire = talhaoUnico();
  aplicarPerfilNoCartao();

  // Na colheita vale um talhão só: marcar outro desmarca o que estava.
  no.querySelector('.cartao__talhoes').addEventListener('change', (e) => {
    if (!naColheita() || !e.target.checked) return;
    for (const c of no.querySelectorAll('.cartao__talhoes input:checked')) c.checked = c === e.target;
  });
  campoEm.addEventListener('change', renderizarPessoas);

  // Outro talhão tem outro peso e outro valor.
  const buscarAlqueire = async () => {
    const id = talhaoUnico();
    if (id === talhaoDoAlqueire) return;
    talhaoDoAlqueire = id;
    alqueire = null;
    if (id !== null) {
      const r = await api('POST', 'api/admin/lancamentos/' + l.id + '/conferir', { correcao: { talhaoIds: [id] } });
      if (id !== talhaoDoAlqueire) return;
      if (r.status === 200) alqueire = r.corpo.alqueire;
    }
    renderizarPessoas();
  };

  const reconferir = async () => {
    no.dataset.confirmar = '';
    no.querySelector('.cartao__fora-do-comum').hidden = true;
    const opSelVal = no.querySelector('.cartao__operacao').value || null;
    const perfil = perfilEfetivo(l, opSelVal);
    botaoAprovar.textContent = textoDeAprovar();
    if (naColheita()) await buscarAlqueire();
    if (!perfil.usaInsumo) return;
    let correcao;
    try { correcao = lerCorrecao(no, l, null, pessoasEdit, perfil); } catch (e) { return; }
    const r = await api('POST', 'api/admin/lancamentos/' + l.id + '/conferir', { correcao: correcao });
    if (r.status !== 200) return;
    const linhas = no.querySelectorAll('.linha-produto');
    r.corpo.doses.forEach((d, i) => {
      if (linhas[i]) linhas[i].querySelector('.linha-produto__dose').textContent = textoDose(d);
    });
    if (!campoCaldaTotal.value.trim() && r.corpo.caldaSugerida) {
      campoCaldaTotal.value = formatar(r.corpo.caldaSugerida);
      atualizarDivisao();
    }
  };
  form.addEventListener('change', reconferir);
  form.addEventListener('submit', (e) => {
    e.preventDefault();
    aprovar(no, l, resolvidos, pessoasEdit);
  });
  no.querySelector('.cartao__recusar').addEventListener('click', () => recusar(no, l));
}

// Um campo da linha do produto, com o nome dele em cima.
// 'mL/100L' como se lê: 'mL a cada 100 L'.
function textoDaMedida(medida) {
  const [unidade, agua] = medida.split('/');
  return unidade + ' a cada ' + formatar(parseInt(agua, 10)) + ' L';
}

// Quanto produto a receita manda para tantos litros de calda, e quanto foi.
// Igual ao painel (ui-shell.js).
function pelaReceita(produtos, litros) {
  const miudo = (u) => u === 'mL' || u === 'g';
  const partes = produtos.filter((p) => p.receita > 0).map((p) => {
    const [unidade, agua] = p.medida.split('/');
    const certo = p.receita * (miudo(unidade) ? 0.001 : 1) * litros / parseInt(agua, 10);
    const medida = unidade === 'L' || unidade === 'mL' ? 'L' : 'kg';
    return formatar(certo) + ' ' + medida + ' de ' + p.nome
      + (p.gasto > 0 ? ' (gastou ' + formatar(p.gasto * (miudo(p.unidade) ? 0.001 : 1)) + ')' : '');
  });
  return partes.length ? 'Pela receita, ' + formatar(litros, 2) + ' L de calda levam ' + partes.join(' e ') + '.' : '';
}

function comRotulo(rotulo, campo) {
  const l = document.createElement('label');
  l.className = 'linha-produto__campo';
  const s = document.createElement('span');
  s.textContent = rotulo;
  l.append(s, campo);
  return l;
}

// Igual a escreverDose (lib/logica/normalizacao_dose.dart): a dose pequena
// ganha casas, para 0,4 mL não aparecer como 0.
function escreverDose(n) {
  return n > 0 && n < 0.1
    ? n.toLocaleString('pt-BR', { maximumSignificantDigits: 3 })
    : formatar(n);
}

function textoDose(d) {
  return d && d.dosePorHa != null ? escreverDose(d.dosePorHa) + ' ' + d.unidade : 'marque os talhões';
}

function entrada(classe, valor) {
  const i = document.createElement('input');
  i.type = 'text';
  i.inputMode = 'decimal';
  i.className = 'campo-form__entrada ' + classe;
  i.value = valor;
  return i;
}

function lerCorrecao(no, l, resolvidos, pessoasEdit, perfil) {
  if (resolvidos) {
    const faltando = Object.keys(resolvidos).filter((k) => !resolvidos[k]);
    if (faltando.length) {
      throw new Error('Resolva o que está em amarelo: cadastre ou marque "Já escolhi o certo na lista acima".');
    }
  }
  const colheita = perfil.unidadeProducao === UNIDADE_COLHEITA;
  if (pessoasEdit && pessoasEdit.some((pe) => !pe.pessoaId && !(colheita && pe.quemE))) {
    throw new Error(colheita
      ? 'Escolha quem é cada pessoa que veio de fora da equipe.'
      : 'Resolva as pessoas em amarelo: cadastre na equipe ou escolha alguém da lista.');
  }
  const talhaoIds = Array.from(no.querySelectorAll('.cartao__talhoes input:checked'), (c) => Number(c.value));
  if (!talhaoIds.length) throw new Error('Marque pelo menos um talhão.');
  const operacaoId = Number(no.querySelector('.cartao__operacao').value);
  if (!operacaoId) throw new Error('Escolha o serviço.');

  const aplicadorIds = perfil.equipamento === 'nao'
    ? []
    : Array.from(no.querySelectorAll('.cartao__aplicadores input:checked'), (c) => Number(c.value));
  if ((perfil.usaInsumo || perfil.equipamento === 'obrigatorio') && !aplicadorIds.length) {
    throw new Error('Marque pelo menos um equipamento.');
  }

  const itens = [];
  if (perfil.usaInsumo) {
    for (const tr of no.querySelectorAll('.linha-produto')) {
      const insumo = tr.querySelector('.linha-produto__insumo').value;
      const qtd = numero(tr.querySelector('.linha-produto__qtd').value);
      if (!insumo) throw new Error('Escolha no cadastro todos os produtos antes de aprovar.');
      if (!(qtd > 0)) throw new Error('A quantidade gasta precisa ser maior que zero.');
      const item = { insumoId: Number(insumo), quantidade: qtd, unidade: tr.querySelector('.linha-produto__unidade').value };
      const receita = numero(tr.querySelector('.linha-produto__receita').value);
      if (receita !== null) {
        if (!(receita > 0)) throw new Error('A receita precisa ser um número maior que zero, ou ficar em branco.');
        item.receita = receita;
        item.receitaMedida = tr.querySelector('.linha-produto__receita-medida').value;
      }
      itens.push(item);
    }
    const ids = itens.map((i) => i.insumoId);
    if (new Set(ids).size !== ids.length) throw new Error('O mesmo produto aparece duas vezes: some as quantidades numa linha.');
  }

  const correcao = {
    talhaoIds: talhaoIds,
    operacaoId: operacaoId,
    aplicadorIds: aplicadorIds,
    itens: itens,
  };

  if (Array.isArray(pessoasEdit) && pessoasEdit.length) {
    const contaProducao = Boolean(perfil.unidadeProducao);
    const emQuilos = colheita && no.querySelector('.cartao__em').value === 'quilos';
    const listaPessoas = [];
    for (const pe of pessoasEdit) {
      const deFora = colheita && !pe.pessoaId;
      if (deFora && pe.quemE === 'tirar') continue;
      const item = deFora && pe.quemE === 'nova'
        ? { nomeOutro: pe.nomeOutro }
        : { pessoaId: Number(pe.pessoaId || pe.quemE) };
      if (contaProducao) {
        const q = numero(pe.quantidade);
        // Na colheita, zero é o mesmo que deixar em branco: não colheu.
        if (q !== null && !(colheita && q === 0)) {
          if (Number.isNaN(q) || !(q > 0)) {
            throw new Error('Quantidade inválida para ' + (pe.nome || pe.nomeOutro || 'pessoa') + '. Use número maior que zero ou deixe em branco.');
          }
          if (talhaoIds.length > 1) {
            throw new Error('Para anotar quanto cada um fez, marque um talhão só.');
          }
          item[emQuilos ? 'pesoKg' : 'quantidade'] = q;
        }
      }
      listaPessoas.push(item);
    }
    correcao.pessoas = listaPessoas;
  }

  return correcao;
}

// Quanto cada equipamento fez, ou uma lista vazia quando vale a calda única.
function lerDivisao(no) {
  if (no.querySelector('.cartao__divisao').hidden || no.querySelector('.cartao__sem-divisao').checked) return [];
  return Array.from(no.querySelectorAll('.linha-parte:not([hidden])'), (linha) => {
    const hectares = numero(linha.querySelector('.linha-parte__fez').value);
    const campoCalda = linha.querySelector('.linha-parte__calda');
    const litros = campoCalda.required ? numero(campoCalda.value) : null;
    if (!(hectares > 0)) throw new Error('Escreva quantos hectares cada equipamento fez.');
    if (campoCalda.required && !(litros > 0)) throw new Error('Escreva quantos litros de calda cada equipamento usou.');
    return { aplicadorId: Number(linha.dataset.id), hectares: hectares, litros: litros };
  });
}

async function aprovar(no, l, resolvidos, pessoasEdit) {
  const botao = no.querySelector('.cartao__aprovar');
  if (botao.disabled) return;
  const opSelVal = no.querySelector('.cartao__operacao').value || null;
  const perfil = perfilEfetivo(l, opSelVal);
  let correcao;
  try {
    correcao = lerCorrecao(no, l, resolvidos, pessoasEdit, perfil);
    if (perfil.usaInsumo) correcao.divisao = lerDivisao(no);
  } catch (e) {
    mensagem(e.message, 'erro');
    return;
  }

  const payload = {
    correcao: correcao,
    confirmado: no.dataset.confirmar === 'sim',
  };

  if (perfil.usaInsumo) {
    const campoCalda = no.querySelector('.cartao__calda');
    if (campoCalda.required) {
      const litros = numero(campoCalda.value);
      if (!(litros > 0)) {
        mensagem('Escreva o total de calda em litros, maior que zero.', 'erro');
        return;
      }
      payload.caldaTotal = litros;
    }
    const dosesPrevistas = {};
    no.querySelectorAll('.linha-produto').forEach((tr, i) => {
      const v = numero(tr.querySelector('.linha-produto__prevista').value);
      if (v !== null) dosesPrevistas[String(correcao.itens[i].insumoId)] = v;
    });
    payload.dosesPrevistas = dosesPrevistas;
  }

  botao.disabled = true;
  let r;
  try {
    r = await api('POST', 'api/admin/lancamentos/' + l.id + '/aprovar', payload);
  } catch (e) {
    mensagem('Sem conexão com o servidor. Confira e tente de novo.', 'erro');
    botao.disabled = false;
    return;
  }
  botao.disabled = false;
  if (r.status === 409 && r.corpo && r.corpo.confirmar) {
    const aviso = no.querySelector('.cartao__fora-do-comum');
    aviso.textContent = r.corpo.erro + '. Se está certo mesmo, toque em "Aprovar mesmo assim".';
    aviso.hidden = false;
    no.dataset.confirmar = 'sim';
    botao.textContent = 'Aprovar mesmo assim';
    aviso.scrollIntoView({ block: 'center' });
    return;
  }
  if (r.status !== 200) {
    mensagem((r.corpo && r.corpo.erro) || 'Não deu para aprovar.', 'erro');
    if (r.status === 401) mostrarEntrar();
    else if (r.status === 400 && /já foi/.test((r.corpo && r.corpo.erro) || '')) carregarFila();
    return;
  }
  const virou = r.corpo.aplicacaoId != null
    ? 'virou a aplicação #' + r.corpo.aplicacaoId
    : perfil.unidadeProducao === UNIDADE_COLHEITA
      ? 'já está na Colheita'
      : 'virou o serviço #' + r.corpo.servicoId;
  mensagem('Lançamento #' + l.id + ' aprovado: ' + virou + '.', 'ok');
  // Quem entrou agora na equipe já aparece na lista dos outros cartões.
  if ((correcao.pessoas || []).some((p) => p.nomeOutro)) await carregarCadastroBase();
  carregarFila();
}

async function recusar(no, l) {
  const botao = no.querySelector('.cartao__recusar');
  if (botao.disabled) return;
  const motivo = no.querySelector('.cartao__motivo').value.trim();
  if (!motivo) {
    mensagem('Escreva o motivo para recusar. O funcionário vai ver.', 'erro');
    no.querySelector('.cartao__motivo').focus();
    return;
  }
  botao.disabled = true;
  let r;
  try {
    r = await api('POST', 'api/admin/lancamentos/' + l.id + '/recusar', { motivo: motivo });
  } catch (e) {
    mensagem('Sem conexão com o servidor. Confira e tente de novo.', 'erro');
    return;
  } finally {
    botao.disabled = false;
  }
  if (r.status !== 200) {
    mensagem((r.corpo && r.corpo.erro) || 'Não deu para recusar.', 'erro');
    return;
  }
  mensagem('Lançamento #' + l.id + ' recusado.', 'ok');
  carregarFila();
}

// ---------------- Cadastros do sistema ----------------

async function carregarCadastroBase() {
  const [rc, rp] = await Promise.all([
    api('GET', 'api/cadastro'),
    api('GET', 'api/pessoas'),
  ]);
  if (rc.status === 200) cadastro = rc.corpo;
  if (rp.status === 200) pessoas = rp.corpo || [];
}

function preencherListaCadastro(idLista, idQtd, itens, textoItem, um, varios) {
  $(idQtd).textContent = itens.length
    ? 'Ver ' + contar(itens.length, um, varios)
    : 'Nada cadastrado ainda';
  const ul = $(idLista);
  ul.replaceChildren();
  for (const item of itens) {
    const li = document.createElement('li');
    li.textContent = textoItem(item);
    ul.appendChild(li);
  }
}

function preencherOpcoesOperacaoCadastro() {
  const selCat = $('cad-operacao-categoria');
  if (selCat && !selCat.options.length) {
    const cats = lista('categoriasServico').length ? lista('categoriasServico') : CATEGORIAS_PADRAO;
    for (const c of cats) {
      const o = document.createElement('option');
      o.value = c;
      o.textContent = c;
      if (c === 'Aplicação') o.selected = true;
      selCat.appendChild(o);
    }
  }
  const selUni = $('cad-operacao-unidade');
  if (selUni && !selUni.options.length) {
    const oVazio = document.createElement('option');
    oVazio.value = '';
    oVazio.textContent = 'Não conta produção';
    selUni.appendChild(oVazio);
    const unis = lista('unidadesProducao').length ? lista('unidadesProducao') : UNIDADES_PRODUCAO_PADRAO;
    for (const u of unis) {
      const o = document.createElement('option');
      o.value = u;
      o.textContent = u;
      selUni.appendChild(o);
    }
  }
}

function desenharCadastrosAdmin() {
  if (!cadastro) return;
  preencherOpcoesOperacaoCadastro();
  const areas = cadastro.areas || [];
  const selectArea = $('cad-talhao-area');
  const selecionadaAntes = selectArea.value;
  selectArea.replaceChildren();
  if (!areas.length) {
    const o = document.createElement('option');
    o.value = '';
    o.textContent = 'Cadastre uma área primeiro';
    selectArea.appendChild(o);
  } else {
    for (const a of areas) {
      const o = document.createElement('option');
      o.value = String(a.id);
      o.textContent = a.nome;
      if (String(a.id) === selecionadaAntes) o.selected = true;
      selectArea.appendChild(o);
    }
  }

  preencherListaCadastro(
    'lista-cad-areas',
    'qtd-cad-areas',
    areas,
    (a) => a.nome,
    'área', 'áreas',
  );
  preencherListaCadastro(
    'lista-cad-talhoes',
    'qtd-cad-talhoes',
    cadastro.talhoes || [],
    (t) => {
      const plantasTxt = t.plantas ? ', ' + formatar(t.plantas, 0) + ' plantas' : '';
      return t.nome + (t.area ? ' (' + t.area + ')' : '') + ': ' + formatar(t.hectares, 2) + ' ha' + plantasTxt;
    },
    'talhão', 'talhões',
  );
  preencherListaCadastro(
    'lista-cad-aplicadores',
    'qtd-cad-aplicadores',
    cadastro.aplicadores || [],
    (a) => {
      const caps = [];
      if (a.capacidadeLitros != null) caps.push(formatar(a.capacidadeLitros, 1) + ' L');
      if (a.capacidadeKg != null) caps.push(formatar(a.capacidadeKg, 1) + ' kg');
      return a.nome + (caps.length ? ' (máx. ' + caps.join(' / ') + ')' : '');
    },
    'equipamento', 'equipamentos',
  );
  preencherListaCadastro(
    'lista-cad-operacoes',
    'qtd-cad-operacoes',
    cadastro.operacoes || [],
    (o) => {
      const detalhes = [o.categoria || 'Aplicação'];
      detalhes.push(o.usaInsumo === false ? 'sem produto' : 'usa produto');
      if (o.unidadeProducao) detalhes.push('conta ' + o.unidadeProducao);
      return o.nome + ' (' + detalhes.join(', ') + ')';
    },
    'serviço', 'serviços',
  );
  preencherListaCadastro(
    'lista-cad-insumos',
    'qtd-cad-insumos',
    cadastro.insumos || [],
    (i) => i.nome + ' (' + [i.tipo, i.marca].filter(Boolean).join(', ') + ')',
    'produto', 'produtos',
  );
  const trabalhadores = (pessoas || []).filter((p) => p.papel === 'trabalhador');
  preencherListaCadastro(
    'lista-cad-trabalhadores',
    'qtd-cad-trabalhadores',
    trabalhadores,
    (p) => p.nome,
    'funcionário', 'funcionários',
  );
  const selPin = $('trocar-pin-usuario');
  const antes = selPin.value;
  selPin.replaceChildren();
  for (const p of trabalhadores) {
    const o = document.createElement('option');
    o.value = String(p.id);
    o.textContent = p.nome;
    selPin.appendChild(o);
  }
  if (antes) selPin.value = antes;
}

const confirmarNoProximo = {};

async function enviarCadastro(endpoint, payload, form, textoOk) {
  const botao = form.querySelector('button[type=submit]');
  if (botao && botao.disabled) return;
  if (confirmarNoProximo[endpoint]) payload.confirmado = true;
  if (botao) botao.disabled = true;
  let r;
  try {
    r = await api('POST', 'api/admin/cadastros/' + endpoint, payload);
  } catch (e) {
    mensagem('Sem conexão com o servidor. Tente de novo.', 'erro');
    return;
  } finally {
    if (botao) botao.disabled = false;
  }
  if (r.status === 401 || r.status === 403) {
    mostrarEntrar();
    return;
  }
  if (r.status === 409 && r.corpo && r.corpo.confirmar) {
    confirmarNoProximo[endpoint] = true;
    mensagem(r.corpo.erro + '. Se está certo, toque em cadastrar de novo.', 'erro');
    return;
  }
  confirmarNoProximo[endpoint] = false;
  if (r.status !== 200) {
    mensagem((r.corpo && r.corpo.erro) || 'Não deu para cadastrar.', 'erro');
    return;
  }
  form.reset();
  await carregarCadastroBase();
  desenharCadastrosAdmin();
  mensagem(textoOk(r.corpo), 'ok');
}

async function alternarAbaAdmin(idTela) {
  if (idTela !== 'tela-ajuda') abaAtual = idTela;
  mostrarTela(idTela);
  for (const b of document.querySelectorAll('[data-aba]')) {
    if (b.dataset.aba === idTela) b.setAttribute('aria-current', 'page');
    else b.removeAttribute('aria-current');
  }
  if (idTela === 'tela-fila') {
    await carregarCadastroBase();
    await carregarFila();
  } else if (idTela === 'tela-cadastros') {
    await carregarCadastroBase();
    desenharCadastrosAdmin();
  } else if (idTela === 'tela-ajuda') {
    await carregarAjudaAdmin();
  }
}

// ---------------- Ajuda do administrador ----------------

function desenharFaqAdmin(listaFaq) {
  const caixa = $('admin-ajuda-faq');
  if (!caixa) return;
  caixa.replaceChildren();
  for (const item of (Array.isArray(listaFaq) ? listaFaq : [])) {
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

function adicionarBalaoAdmin(papel, texto) {
  const caixa = $('admin-ajuda-conversa');
  if (!caixa) return;
  const fala = document.createElement('div');
  fala.className = 'conversa__fala' + (papel === 'user' ? ' conversa__fala--minha' : '');
  const quem = document.createElement('strong');
  quem.textContent = papel === 'user' ? 'Você' : 'Ajudante';
  const corpo = document.createElement('p');
  corpo.textContent = texto;
  fala.append(quem, corpo);
  caixa.appendChild(fala);
  $('admin-ajuda-limpar').hidden = false;
}

async function carregarAjudaAdmin() {
  try {
    const r = await api('GET', 'api/admin/ajuda/info');
    if (r.status === 401 || r.status === 403) {
      mostrarEntrar();
      return;
    }
    if (r.status === 200 && r.corpo) {
      desenharFaqAdmin(r.corpo.faq);
      $('admin-ajuda-status').textContent = r.corpo.ativo
        ? 'Escreva a dúvida sobre o uso do sistema. Nunca escreva senha, PIN ou salário.'
        : 'Escreva a dúvida para procurar nas perguntas acima.';
    }
  } catch (e) {
    $('admin-ajuda-status').textContent = 'Não foi possível carregar a ajuda agora.';
  }
}

async function enviarPerguntaAdmin(evento) {
  evento.preventDefault();
  if (perguntandoAjudaAdmin) return;
  const campo = $('admin-ajuda-pergunta');
  const pergunta = campo.value.trim();
  if (!pergunta) {
    campo.focus();
    return;
  }
  perguntandoAjudaAdmin = true;
  $('admin-ajuda-enviar').disabled = true;
  adicionarBalaoAdmin('user', pergunta);
  campo.value = '';
  try {
    const contextoTela = abaAtual === 'tela-cadastros' ? 'cadastros_campo' : 'fila_aprovacoes';
    const r = await api('POST', 'api/admin/ajuda', {
      pergunta: pergunta,
      historico: historicoAjudaAdmin.slice(-4),
      contextoTela: contextoTela,
    });
    if (r.status === 401 || r.status === 403) {
      mostrarEntrar();
      return;
    }
    if (r.status !== 200 || !r.corpo) {
      adicionarBalaoAdmin('assistant', (r.corpo && r.corpo.erro) || 'Não consegui responder agora.');
      return;
    }
    const resposta = String(r.corpo.resposta || '');
    adicionarBalaoAdmin('assistant', resposta);
    if (r.corpo.usouIa) {
      historicoAjudaAdmin.push({ papel: 'user', texto: pergunta });
      historicoAjudaAdmin.push({ papel: 'assistant', texto: resposta });
      if (historicoAjudaAdmin.length > 4) historicoAjudaAdmin = historicoAjudaAdmin.slice(-4);
    }
  } catch (e) {
    adicionarBalaoAdmin('assistant', 'Sem conexão agora. Tente de novo em instantes.');
  } finally {
    perguntandoAjudaAdmin = false;
    $('admin-ajuda-enviar').disabled = false;
  }
}

// ---------------- Início ----------------

async function iniciarLogado(usuario) {
  $('nome-usuario').textContent = usuario.nome;
  await carregarCadastroBase();
  desenharCadastrosAdmin();
  await alternarAbaAdmin('tela-fila');
}

async function iniciar() {
  $('form-entrar').addEventListener('submit', entrar);
  $('mostrar-senha').addEventListener('click', () => {
    definirVisibilidadeSenha($('senha').type === 'password');
    $('senha').focus();
  });
  $('filtro').addEventListener('change', carregarFila);
  $('busca-fila').addEventListener('input', aplicarBuscaFila);
  $('atualizar').addEventListener('click', async () => {
    await carregarCadastroBase();
    await carregarFila();
  });
  $('sair').addEventListener('click', sair);
  $('form-admin-ajuda').addEventListener('submit', enviarPerguntaAdmin);
  $('admin-ajuda-limpar').addEventListener('click', () => {
    historicoAjudaAdmin = [];
    $('admin-ajuda-conversa').replaceChildren();
    $('admin-ajuda-limpar').hidden = true;
  });
  for (const b of document.querySelectorAll('[data-aba]')) {
    b.addEventListener('click', () => {
      mensagem('');
      alternarAbaAdmin(b.dataset.aba);
    });
  }

  $('form-cad-area').addEventListener('submit', (e) => {
    e.preventDefault();
    enviarCadastro(
      'area',
      { nome: $('cad-area-nome').value.trim() },
      e.target,
      (d) => 'Área "' + d.nome + '" cadastrada.',
    );
  });
  $('form-cad-talhao').addEventListener('submit', (e) => {
    e.preventDefault();
    const plantasTxt = $('cad-talhao-plantas').value.trim();
    const payload = {
      areaId: Number($('cad-talhao-area').value),
      nome: $('cad-talhao-nome').value.trim(),
      hectares: numero($('cad-talhao-hectares').value),
    };
    if (plantasTxt) {
      const plantasNum = numero(plantasTxt);
      if (
        plantasNum === null ||
        Number.isNaN(plantasNum) ||
        !Number.isFinite(plantasNum) ||
        plantasNum <= 0 ||
        !Number.isInteger(plantasNum) ||
        plantasNum > 10000000
      ) {
        mensagem('Quantidade de plantas inválida. Use só números inteiros.', 'erro');
        return;
      }
      payload.plantas = plantasNum;
    }
    enviarCadastro(
      'talhao',
      payload,
      e.target,
      (d) => 'Talhão "' + d.nome + '" cadastrado em ' + d.area + '.',
    );
  });
  $('form-cad-aplicador').addEventListener('submit', (e) => {
    e.preventDefault();
    enviarCadastro(
      'aplicador',
      {
        tipo: $('cad-aplicador-tipo').value,
        modelo: $('cad-aplicador-modelo').value.trim(),
        capacidadeLitros: numero($('cad-aplicador-litros').value),
        capacidadeKg: numero($('cad-aplicador-kg').value),
      },
      e.target,
      (d) => 'Equipamento "' + d.nome + '" cadastrado.',
    );
  });
  $('cad-operacao-usa-insumo').addEventListener('change', () => {
    if ($('cad-operacao-usa-insumo').value === 'sim') {
      $('cad-operacao-equipamento').value = 'obrigatorio';
    }
  });
  $('form-cad-operacao').addEventListener('submit', (e) => {
    e.preventDefault();
    const usaInsumo = $('cad-operacao-usa-insumo').value === 'sim';
    const equipamento = usaInsumo ? 'obrigatorio' : $('cad-operacao-equipamento').value;
    const unidade = $('cad-operacao-unidade').value || null;
    enviarCadastro(
      'operacao',
      {
        nome: $('cad-operacao-nome').value.trim(),
        categoria: $('cad-operacao-categoria').value || 'Aplicação',
        usaInsumo: usaInsumo,
        equipamento: equipamento,
        unidadeProducao: unidade,
      },
      e.target,
      (d) => 'Serviço "' + d.nome + '" cadastrado.',
    );
  });
  $('form-cad-insumo').addEventListener('submit', (e) => {
    e.preventDefault();
    enviarCadastro(
      'insumo',
      {
        nome: $('cad-insumo-nome').value.trim(),
        tipo: $('cad-insumo-tipo').value.trim(),
        marca: $('cad-insumo-marca').value.trim() || null,
      },
      e.target,
      (d) => 'Produto "' + d.nome + '" cadastrado.',
    );
  });
  $('form-trocar-pin').addEventListener('submit', (e) => {
    e.preventDefault();
    const pin = $('trocar-pin-novo').value.trim();
    if (!/^[0-9]{6}$/.test(pin)) {
      mensagem('O PIN precisa ter 6 números.', 'erro');
      return;
    }
    enviarCadastro(
      'trocar-pin',
      { usuarioId: Number($('trocar-pin-usuario').value), pin: pin },
      e.target,
      (d) => 'PIN de ' + d.nome + ' trocado. Avise o funcionário.',
    );
  });
  $('form-cad-trabalhador').addEventListener('submit', (e) => {
    e.preventDefault();
    if (!/^[0-9]{6}$/.test($('cad-trab-pin').value.trim())) {
      mensagem('O PIN precisa ter 6 números.', 'erro');
      return;
    }
    enviarCadastro(
      'trabalhador',
      {
        nome: $('cad-trab-nome').value.trim(),
        pin: $('cad-trab-pin').value.trim(),
      },
      e.target,
      (d) => d.nome + ' já pode entrar pelo celular.',
    );
  });

  const r = await api('GET', 'api/eu');
  if (r.status === 200 && r.corpo.papel === 'administrador') {
    await iniciarLogado(r.corpo);
  } else {
    mostrarEntrar();
  }
}

iniciar();
''';
