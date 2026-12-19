/// Comportamento da tela de aprovações: login do administrador, fila,
/// correção, aprovar e recusar.
///
/// Todo texto que veio de fora entra na página por `textContent`, nunca por
/// `innerHTML`.
const scriptAprovacoes = r'''
'use strict';

const $ = (id) => document.getElementById(id);
let cadastro = null;
let pessoas = [];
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
}

// Aceita "1,5", "1.5" e "1.000,5". Null se vazio, NaN se não é número.
function numero(texto) {
  let t = String(texto ?? '').trim().replace(/\s/g, '');
  if (t === '') return null;
  if (t.includes(',') && t.includes('.')) t = t.replace(/\./g, '').replace(',', '.');
  else t = t.replace(',', '.');
  if (!/^[0-9]*\.?[0-9]+$|^[0-9]+\.$/.test(t)) return NaN;
  return Number(t);
}

function formatar(n, casas) {
  if (n === null || n === undefined) return '';
  return Number(n).toLocaleString('pt-BR', { maximumFractionDigits: casas ?? 3 });
}

function nomeDe(lista, id) {
  const achado = (lista || []).find((x) => x.id === id);
  return achado ? achado.nome : '#' + id;
}

// ---------------- Entrar ----------------

async function mostrarEntrar() {
  mostrarTela('tela-entrar');
  $('nome-usuario').hidden = true;
  $('sair').hidden = true;
  $('menu-admin').hidden = true;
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
    mensagem('Nenhum administrador cadastrado. Crie com: dart run bin/campo.dart --novo-usuario', 'erro');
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

// ---------------- Fila ----------------

function criarEstadoVazioFila(titulo, descricao) {
  const bloco = document.createElement('div');
  bloco.className = 'painel-bloco fila-vazia';
  const t = document.createElement('p');
  t.className = 'fila-vazia__titulo';
  t.textContent = titulo;
  const d = document.createElement('p');
  d.className = 'fila-vazia__texto';
  d.textContent = descricao;
  bloco.append(t, d);
  return bloco;
}

// Sem acento e sem maiúscula: "talhao" acha "Talhão".
function semAcento(texto) {
  return String(texto || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
}

// Só o que o lançamento diz (título, situação e dados). A parte de decidir
// tem a lista de todos os talhões e produtos para marcar e faria qualquer
// busca achar todos os cartões.
function textoDeBusca(cartao) {
  if (!cartao.dataset.busca) {
    const partes = ['.cartao__titulo', '.cartao__situacao', '.etiqueta--outro', '.cartao__dados']
      .map((sel) => { const el = cartao.querySelector(sel); return el ? el.textContent : ''; });
    cartao.dataset.busca = semAcento(partes.join(' '));
  }
  return cartao.dataset.busca;
}

function aplicarBuscaFila() {
  const termo = semAcento(($('busca-fila') ? $('busca-fila').value : '').trim());
  const cartoes = Array.from($('lista').querySelectorAll('.cartao'));
  const antigoVazio = $('lista').querySelector('.fila-vazia--busca');
  if (antigoVazio) antigoVazio.remove();

  if (!cartoes.length) return;
  let visiveis = 0;
  for (const c of cartoes) {
    const combina = !termo || textoDeBusca(c).includes(termo);
    c.hidden = !combina;
    if (combina) visiveis++;
  }
  if (!termo) {
    $('resumo-fila').textContent = cartoes.length + ' lançamento(s)';
  } else {
    $('resumo-fila').textContent = visiveis + ' de ' + cartoes.length + ' lançamento(s)';
  }
  if (visiveis === 0 && termo) {
    const aviso = criarEstadoVazioFila(
      'Nenhum lançamento combina com a busca',
      'Tente limpar a busca ou procurar por outro nome, área, talhão ou produto.',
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
  const lista = $('lista');
  lista.replaceChildren();
  $('resumo-fila').textContent = r.corpo.length + ' lançamento(s)';
  if (!r.corpo.length) {
    const pendente = $('filtro').value === 'pendente';
    lista.appendChild(criarEstadoVazioFila(
      pendente ? 'Tudo em dia! Nenhum lançamento pendente agora.' : 'Nenhum lançamento encontrado neste filtro.',
      pendente ? 'Quando os trabalhadores enviarem aplicações pelo celular, elas aparecem aqui.' : 'Escolha outra situação acima para consultar o histórico.',
    ));
    return;
  }
  for (const l of r.corpo) lista.appendChild(cartao(l));
  aplicarBuscaFila();
}

async function mostrarAlertas() {
  const r = await api('GET', 'api/admin/alertas');
  const alertas = r.status === 200 ? r.corpo : [];
  const caixa = $('alertas');
  caixa.hidden = !alertas.length;
  caixa.textContent = alertas.map((u) => u.travado
    ? u.nome + ': travado por PIN errado. Dê um PIN novo em Cadastros > Trabalhadores.'
    : u.nome + ': ' + u.bloqueios + ' bloqueios seguidos por PIN errado (alguém pode estar tentando adivinhar).'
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

function lista(nome) {
  return (cadastro && Array.isArray(cadastro[nome])) ? cadastro[nome] : [];
}

function nomeTalhaoComArea(id) {
  const t = lista('talhoes').find((x) => x.id === id);
  if (!t) return '#' + id;
  return t.area ? t.area + ' / ' + t.nome : t.nome;
}

function nomePessoa(id) {
  const p = (pessoas || []).find((x) => x.id === id);
  return p ? p.nome : '#' + id;
}

function cartao(l) {
  const no = $('modelo-cartao').content.firstElementChild.cloneNode(true);
  no.classList.add('cartao--' + l.situacao);
  no.querySelector('.cartao__titulo').textContent =
    '#' + l.id + ' - ' + l.data.split('-').reverse().join('/') + ' - ' + (l.autor || '');
  const etiqueta = no.querySelector('.cartao__situacao');
  etiqueta.textContent = l.situacao;
  if (l.situacao === 'pendente' && (l.foraDoCadastro || []).length) {
    const tag = document.createElement('span');
    tag.className = 'etiqueta etiqueta--outro';
    tag.textContent = l.foraDoCadastro.length + ' fora do cadastro';
    etiqueta.after(tag);
  }

  const dl = no.querySelector('.cartao__dados');
  const area = l.areaId ? nomeDe(cadastro.areas, l.areaId) : l.areaOutro;
  dado(dl, 'Área', area, Boolean(l.areaOutro));
  const talhoes = l.talhaoIds.map(nomeTalhaoComArea);
  if (l.talhaoIds.length) talhoes[talhoes.length - 1] += ' (' + formatar(l.sugestao.areaTotalHa, 2) + ' ha)';
  if (l.talhaoOutro) talhoes.push('"' + l.talhaoOutro + '"');
  dado(dl, 'Talhões', talhoes.join(', '), Boolean(l.talhaoOutro));
  dado(dl, 'Trabalho', l.operacaoId ? nomeDe(cadastro.operacoes, l.operacaoId) : '"' + l.operacaoOutro + '"', Boolean(l.operacaoOutro));
  const equip = (l.aplicadorIds || []).map((id) => nomeDe(cadastro.aplicadores, id));
  if (l.aplicadorOutro) equip.push('"' + l.aplicadorOutro + '"');
  dado(dl, equip.length > 1 ? 'Equipamentos' : 'Equipamento', equip.join(' + '), Boolean(l.aplicadorOutro));
  const quem = (l.trabalhadorIds || []).map(nomePessoa);
  if (l.trabalhadorOutro) quem.push(l.trabalhadorOutro + ' (sem cadastro)');
  dado(dl, 'Quem aplicou', quem.join(', '));
  dado(dl, 'Produtos', l.itens.map((i) =>
    (i.insumoId ? nomeDe(cadastro.insumos, i.insumoId) : '"' + i.produtoOutro + '"') +
    ': ' + formatar(i.quantidade) + ' ' + i.unidade).join('; '),
    l.itens.some((i) => !i.insumoId));
  dado(dl, 'Tanques', l.tanques === null ? null : formatar(l.tanques));
  dado(dl, 'Chuva', l.horasAteChuva === null ? 'não choveu' : formatar(l.horasAteChuva) + ' h depois');
  dado(dl, 'Observação', l.observacao);
  dado(dl, 'Enviado em', new Date(l.enviadoEm).toLocaleString('pt-BR'));
  dado(dl, 'Motivo da recusa', l.motivoRecusa);
  dado(dl, 'Aplicação criada', l.aplicacaoId ? '#' + l.aplicacaoId : null);

  if (l.situacao === 'pendente') montarDecisao(no, l);
  return no;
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
  i.className = 'campo-form__entrada' + (decimal ? ' campo-form__entrada--mono' : '');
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

// Caixa amarela para o que veio como "Outro": o administrador cadastra na
// hora (já marca o item novo) ou confirma que corrigiu na lista acima.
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
  botao.className = 'botao botao--secundario botao--compacto';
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
  let r = await api('POST', 'api/admin/cadastros/' + endpoint, dados);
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

function montarDecisao(no, l) {
  const form = no.querySelector('.cartao__decisao');
  form.hidden = false;
  const resolvidos = {};
  const confirmarCadastro = {};

  // Talhões, agrupados por área (a área contém os talhões).
  const talhoes = no.querySelector('.cartao__talhoes');
  const grupos = new Map();
  for (const a of lista('areas')) grupos.set(a.id, { nome: a.nome, itens: [] });
  for (const t of lista('talhoes')) {
    if (!grupos.has(t.areaId)) grupos.set(t.areaId, { nome: t.area || 'Sem área', itens: [] });
    grupos.get(t.areaId).itens.push(t);
  }
  const blocosArea = new Map();
  for (const [areaId, g] of grupos.entries()) {
    const bloco = document.createElement('div');
    bloco.className = 'grupo-area';
    const titulo = document.createElement('p');
    titulo.className = 'grupo-area__titulo';
    titulo.textContent = 'Área: ' + g.nome + (areaId === l.areaId ? ' (escolhida no celular)' : '');
    const grade = document.createElement('div');
    grade.className = 'grupo-area__lista';
    for (const t of g.itens) {
      marcarItem(grade, t.id, t.nome + ' (' + formatar(t.hectares, 2) + ' ha)', l.talhaoIds.includes(t.id));
    }
    bloco.append(titulo, grade);
    blocosArea.set(areaId, grade);
    // Mostra primeiro a área escolhida no celular.
    if (areaId === l.areaId) talhoes.prepend(bloco); else talhoes.appendChild(bloco);
  }
  if (l.talhaoOutro || l.areaOutro) {
    const veio = (l.areaOutro ? 'área "' + l.areaOutro + '", ' : '') + 'talhão "' + (l.talhaoOutro || '') + '"';
    caixaResolver(no.querySelector('.cartao__outro-talhao'), resolvidos, 'talhao',
      'Veio do celular, fora do cadastro: ' + veio,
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
        let grade = blocosArea.get(t.areaId);
        if (!grade) {
          const bloco = document.createElement('div');
          bloco.className = 'grupo-area';
          const titulo = document.createElement('p');
          titulo.className = 'grupo-area__titulo';
          titulo.textContent = 'Área: ' + t.area;
          grade = document.createElement('div');
          grade.className = 'grupo-area__lista';
          bloco.append(titulo, grade);
          talhoes.prepend(bloco);
          blocosArea.set(t.areaId, grade);
        }
        marcarItem(grade, t.id, t.nome + ' (' + formatar(t.hectares, 2) + ' ha) - novo', true);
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
  if (l.operacaoOutro) {
    caixaResolver(no.querySelector('.cartao__outro-operacao'), resolvidos, 'operacao',
      'Veio do celular, fora do cadastro: trabalho "' + l.operacaoOutro + '"',
      (linha) => {
        const nome = campoTexto('Nome do trabalho', l.operacaoOutro);
        linha.append(nome.rotulo);
        return { nome: nome.entrada };
      },
      async (c) => {
        const o = await cadastrarRapido('operacao', { nome: c.nome.value.trim() });
        if (!o) return null;
        const opt = document.createElement('option');
        opt.value = String(o.id);
        opt.textContent = o.nome;
        op.appendChild(opt);
        op.value = String(o.id);
        return 'Trabalho "' + o.nome + '" cadastrado e escolhido.';
      });
  }

  // Equipamentos (aplicadores).
  const aplicadores = no.querySelector('.cartao__aplicadores');
  for (const a of lista('aplicadores')) {
    marcarItem(aplicadores, a.id, a.nome, (l.aplicadorIds || []).includes(a.id));
  }
  if (l.aplicadorOutro) {
    caixaResolver(no.querySelector('.cartao__outro-aplicador'), resolvidos, 'aplicador',
      'Veio do celular, fora do cadastro: equipamento "' + l.aplicadorOutro + '"',
      (linha) => {
        const tipo = campoSelect('Tipo', [['bomba costal', 'Bomba costal'], ['trator', 'Trator'], ['drone', 'Drone']]);
        const modelo = campoTexto('Modelo ou identificação', l.aplicadorOutro);
        linha.append(tipo.rotulo, modelo.rotulo);
        return { tipo: tipo.entrada, modelo: modelo.entrada };
      },
      async (c) => {
        const a = await cadastrarRapido('aplicador', { tipo: c.tipo.value, modelo: c.modelo.value.trim() });
        if (!a) return null;
        marcarItem(aplicadores, a.id, a.nome + ' - novo', true);
        form.dispatchEvent(new Event('change'));
        return 'Equipamento "' + a.nome + '" cadastrado e marcado.';
      });
  }

  // Produtos.
  const corpo = no.querySelector('.cartao__produtos');
  l.itens.forEach((item, i) => {
    const tr = document.createElement('tr');
    tr.className = 'linha-produto';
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
    celProduto.appendChild(select);
    if (!item.insumoId && item.produtoOutro) {
      caixaResolver(celProduto, resolvidos, 'produto' + i,
        'Fora do cadastro: "' + item.produtoOutro + '"',
        (linha) => {
          const nome = campoTexto('Nome', item.produtoOutro);
          const tipo = campoTexto('Tipo (ex.: Fungicida)', '');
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
    for (const u of cadastro.unidades) {
      const o = document.createElement('option');
      o.value = u;
      o.textContent = u;
      o.selected = u === item.unidade;
      unidade.appendChild(o);
    }
    const dose = document.createElement('span');
    dose.className = 'linha-produto__dose';
    const d = l.sugestao.doses[i];
    dose.textContent = textoDose(d);
    const prevista = entrada('linha-produto__prevista', '');
    prevista.placeholder = 'igual à aplicada';
    for (const campo of [celProduto, qtd, unidade, dose, prevista]) {
      const td = document.createElement('td');
      td.appendChild(campo);
      tr.appendChild(td);
    }
    corpo.appendChild(tr);
  });

  no.querySelector('.cartao__taxa').value =
    l.sugestao.taxaSugerida ? formatar(l.sugestao.taxaSugerida, 1) : '';

  const reconferir = async () => {
    no.dataset.confirmar = '';
    no.querySelector('.cartao__fora-do-comum').hidden = true;
    no.querySelector('.cartao__aprovar').textContent = 'Aprovar lançamento';
    let correcao;
    try { correcao = lerCorrecao(no, l, null); } catch (e) { return; }
    const r = await api('POST', 'api/admin/lancamentos/' + l.id + '/conferir', { correcao: correcao });
    if (r.status !== 200) return;
    const linhas = no.querySelectorAll('.linha-produto');
    r.corpo.doses.forEach((d, i) => {
      if (linhas[i]) linhas[i].querySelector('.linha-produto__dose').textContent = textoDose(d);
    });
    const campoTaxa = no.querySelector('.cartao__taxa');
    if (!campoTaxa.value.trim() && r.corpo.taxaSugerida) {
      campoTaxa.value = formatar(r.corpo.taxaSugerida, 1);
    }
  };
  form.addEventListener('change', reconferir);
  form.addEventListener('submit', (e) => { e.preventDefault(); aprovar(no, l, resolvidos); });
  const campoMotivo = no.querySelector('.cartao__motivo');
  for (const chip of no.querySelectorAll('[data-motivo-rapido]')) {
    chip.addEventListener('click', () => {
      campoMotivo.value = chip.getAttribute('data-motivo-rapido') || '';
      campoMotivo.focus();
    });
  }
  no.querySelector('.cartao__recusar').addEventListener('click', () => recusar(no, l));
}

function textoDose(d) {
  return d && d.dosePorHa != null ? formatar(d.dosePorHa) + ' ' + d.unidade : 'marque os talhões';
}

function entrada(classe, valor) {
  const i = document.createElement('input');
  i.type = 'text';
  i.inputMode = 'decimal';
  i.className = 'campo-form__entrada ' + classe;
  i.value = valor;
  return i;
}

// Monta a correção com tudo o que está na tela. Com [resolvidos], também
// exige que cada "Outro" tenha sido resolvido.
function lerCorrecao(no, l, resolvidos) {
  if (resolvidos) {
    const faltando = Object.keys(resolvidos).filter((k) => !resolvidos[k]);
    if (faltando.length) {
      throw new Error('Resolva os itens em amarelo (fora do cadastro): cadastre ou marque "Já escolhi o certo".');
    }
  }
  const talhaoIds = Array.from(no.querySelectorAll('.cartao__talhoes input:checked'), (c) => Number(c.value));
  if (!talhaoIds.length) throw new Error('Marque pelo menos um talhão.');
  const operacaoId = Number(no.querySelector('.cartao__operacao').value);
  if (!operacaoId) throw new Error('Escolha o trabalho.');
  const aplicadorIds = Array.from(no.querySelectorAll('.cartao__aplicadores input:checked'), (c) => Number(c.value));
  if (!aplicadorIds.length) throw new Error('Marque pelo menos um equipamento.');
  const itens = [];
  for (const tr of no.querySelectorAll('.linha-produto')) {
    const insumo = tr.querySelector('.linha-produto__insumo').value;
    const qtd = numero(tr.querySelector('.linha-produto__qtd').value);
    if (!insumo) throw new Error('Escolha no cadastro todos os produtos antes de aprovar.');
    if (!(qtd > 0)) throw new Error('A quantidade gasta precisa ser maior que zero.');
    itens.push({ insumoId: Number(insumo), quantidade: qtd, unidade: tr.querySelector('.linha-produto__unidade').value });
  }
  const ids = itens.map((i) => i.insumoId);
  if (new Set(ids).size !== ids.length) throw new Error('O mesmo produto aparece duas vezes: some as quantidades numa linha.');
  return { talhaoIds: talhaoIds, operacaoId: operacaoId, aplicadorIds: aplicadorIds, itens: itens };
}

async function aprovar(no, l, resolvidos) {
  const botao = no.querySelector('.cartao__aprovar');
  if (botao.disabled) return; // duplo clique
  let correcao;
  try { correcao = lerCorrecao(no, l, resolvidos); } catch (e) {
    mensagem(e.message, 'erro');
    return;
  }
  const taxa = numero(no.querySelector('.cartao__taxa').value);
  if (!(taxa > 0)) {
    mensagem('Informe a calda por hectare (L/ha), maior que zero.', 'erro');
    return;
  }
  const dosesPrevistas = {};
  no.querySelectorAll('.linha-produto').forEach((tr, i) => {
    const v = numero(tr.querySelector('.linha-produto__prevista').value);
    if (v !== null) dosesPrevistas[String(correcao.itens[i].insumoId)] = v;
  });
  const confirmado = no.dataset.confirmar === 'sim';
  botao.disabled = true;
  let r;
  try {
    r = await api('POST', 'api/admin/lancamentos/' + l.id + '/aprovar', {
      taxa: taxa, dosesPrevistas: dosesPrevistas, correcao: correcao, confirmado: confirmado,
    });
  } catch (e) {
    mensagem('Sem conexão com o servidor. Confira e tente de novo.', 'erro');
    botao.disabled = false;
    return;
  }
  botao.disabled = false;
  if (r.status === 409 && r.corpo && r.corpo.confirmar) {
    // Valor fora do comum: pergunta antes de gravar.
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
  mensagem('Lançamento #' + l.id + ' aprovado. Virou a aplicação #' + r.corpo.aplicacaoId + '.', 'ok');
  carregarFila();
}

async function recusar(no, l) {
  const botao = no.querySelector('.cartao__recusar');
  if (botao.disabled) return;
  const motivo = no.querySelector('.cartao__motivo').value.trim();
  if (!motivo) {
    mensagem('Escreva o motivo para recusar (o trabalhador vai ver).', 'erro');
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

function preencherListaCadastro(idLista, idQtd, itens, textoItem, vazio) {
  $(idQtd).textContent = String(itens.length);
  const ul = $(idLista);
  ul.replaceChildren();
  if (!itens.length) {
    const li = document.createElement('li');
    li.className = 'item-cadastro item-cadastro--vazio';
    li.textContent = vazio;
    ul.appendChild(li);
    return;
  }
  for (const item of itens) {
    const li = document.createElement('li');
    li.className = 'item-cadastro';
    li.textContent = textoItem(item);
    ul.appendChild(li);
  }
}

function desenharCadastrosAdmin() {
  if (!cadastro) return;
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
    'Nenhuma área cadastrada.',
  );
  preencherListaCadastro(
    'lista-cad-talhoes',
    'qtd-cad-talhoes',
    cadastro.talhoes || [],
    (t) => (t.area ? t.area + ' / ' : '') + t.nome + ' — ' + formatar(t.hectares, 2) + ' ha',
    'Nenhum talhão cadastrado.',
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
    'Nenhum equipamento cadastrado.',
  );
  preencherListaCadastro(
    'lista-cad-operacoes',
    'qtd-cad-operacoes',
    cadastro.operacoes || [],
    (o) => o.nome,
    'Nenhum trabalho cadastrado.',
  );
  preencherListaCadastro(
    'lista-cad-insumos',
    'qtd-cad-insumos',
    cadastro.insumos || [],
    (i) => i.nome + ' · ' + i.tipo + (i.marca ? ' (' + i.marca + ')' : ''),
    'Nenhum produto cadastrado.',
  );
  const trabalhadores = (pessoas || []).filter((p) => p.papel === 'trabalhador');
  preencherListaCadastro(
    'lista-cad-trabalhadores',
    'qtd-cad-trabalhadores',
    trabalhadores,
    (p) => p.nome,
    'Nenhum trabalhador cadastrado.',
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
  mostrarTela(idTela);
  for (const b of document.querySelectorAll('.aba-admin')) {
    b.classList.toggle('aba-admin--ativa', b.dataset.aba === idTela);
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

function adicionarBalaoAdmin(papel, texto) {
  const caixa = $('admin-ajuda-conversa');
  if (!caixa) return;
  const balao = document.createElement('div');
  balao.className = 'ajuda-msg ajuda-msg--' + (papel === 'user' ? 'eu' : 'ia');
  const rotulo = document.createElement('strong');
  rotulo.className = 'ajuda-msg__rotulo';
  rotulo.textContent = papel === 'user' ? 'Você' : 'Ajudante (Admin)';
  const corpo = document.createElement('p');
  corpo.className = 'ajuda-msg__texto';
  corpo.textContent = texto;
  balao.append(rotulo, corpo);
  caixa.appendChild(balao);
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
        ? 'Ajudante (DeepSeek) pronto — usa somente o manual do administrador. Nunca envie senhas, PINs reais ou salários.'
        : 'O ajudante com IA ainda não está ativado (falta DEEPSEEK_API_KEY no .env). Use as perguntas rápidas acima.';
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
    const r = await api('POST', 'api/admin/ajuda', {
      pergunta: pergunta,
      historico: historicoAjudaAdmin.slice(-4),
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
  $('nome-usuario').hidden = false;
  $('sair').hidden = false;
  $('menu-admin').hidden = false;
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
  });
  for (const b of document.querySelectorAll('.aba-admin')) {
    b.addEventListener('click', () => alternarAbaAdmin(b.dataset.aba));
  }

  $('form-cad-area').addEventListener('submit', (e) => {
    e.preventDefault();
    enviarCadastro(
      'area',
      { nome: $('cad-area-nome').value.trim() },
      e.target,
      (d) => 'Área "' + d.nome + '" cadastrada!',
    );
  });
  $('form-cad-talhao').addEventListener('submit', (e) => {
    e.preventDefault();
    enviarCadastro(
      'talhao',
      {
        areaId: Number($('cad-talhao-area').value),
        nome: $('cad-talhao-nome').value.trim(),
        hectares: numero($('cad-talhao-hectares').value),
      },
      e.target,
      (d) => 'Talhão "' + d.nome + '" cadastrado em ' + d.area + '!',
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
      (d) => 'Equipamento "' + d.nome + '" cadastrado!',
    );
  });
  $('form-cad-operacao').addEventListener('submit', (e) => {
    e.preventDefault();
    enviarCadastro(
      'operacao',
      { nome: $('cad-operacao-nome').value.trim() },
      e.target,
      (d) => 'Trabalho "' + d.nome + '" cadastrado!',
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
      (d) => 'Produto "' + d.nome + '" cadastrado!',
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
      (d) => 'PIN de ' + d.nome + ' trocado. Avise o trabalhador.',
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
      (d) => 'Trabalhador "' + d.nome + '" cadastrado para acesso no celular!',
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
