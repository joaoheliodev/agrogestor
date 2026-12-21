(function () {
  var btn = document.getElementById('btn-menu-mobile');
  var menu = document.getElementById('menu-mobile-painel');
  var backdrop = document.getElementById('menu-mobile-backdrop');

  if (!btn || !menu) {
    return;
  }

  var iconOpen = btn.querySelector('[data-icon="open"]');
  var iconClose = btn.querySelector('[data-icon="close"]');

  function setMenuOpen(open) {
    btn.setAttribute('aria-expanded', open ? 'true' : 'false');
    btn.setAttribute('aria-label', open ? 'Fechar menu de navegação' : 'Abrir menu de navegação');
    menu.hidden = !open;
    if (backdrop) {
      backdrop.hidden = !open;
    }
    if (iconOpen && iconClose) {
      iconOpen.style.display = open ? 'none' : 'block';
      iconClose.style.display = open ? 'block' : 'none';
    }
  }

  btn.addEventListener('click', function () {
    setMenuOpen(menu.hidden);
  });

  if (backdrop) {
    backdrop.addEventListener('click', function () {
      setMenuOpen(false);
    });
  }

  menu.querySelectorAll('a').forEach(function (link) {
    link.addEventListener('click', function () {
      setMenuOpen(false);
    });
  });

  document.addEventListener('keydown', function (event) {
    if (event.key === 'Escape' && !menu.hidden) {
      setMenuOpen(false);
      btn.focus();
    }
  });

  var mq = window.matchMedia('(min-width: 66rem)');
  function onBreakpointChange(e) {
    if (e.matches && !menu.hidden) {
      setMenuOpen(false);
    }
  }
  if (mq.addEventListener) {
    mq.addEventListener('change', onBreakpointChange);
  } else if (mq.addListener) {
    mq.addListener(onBreakpointChange);
  }
})();

// Área -> Talhão no formulário de aplicação (regra da fazenda): escolhe a área
// e só os talhões dela aparecem; trocar de área desmarca os talhões da área
// anterior. Embaixo, o resumo dos talhões marcados e o total em hectares.
// Sem JavaScript, todos os talhões aparecem agrupados por área.
(function () {
  var filtroArea = document.getElementById('filtro_area_aplicar');
  var resumo = document.getElementById('resumo_talhoes_aplicar');
  var grupos = document.querySelectorAll('[data-area-group]');
  var checkboxes = document.querySelectorAll('input[name="talhao_ids"][data-talhao-ha]');

  if (!filtroArea && !checkboxes.length) {
    return;
  }

  function atualizarResumoTalhoes() {
    if (!resumo) {
      return;
    }
    var marcados = [];
    var totalHa = 0;
    checkboxes.forEach(function (c) {
      if (c.checked) {
        marcados.push(c.getAttribute('data-talhao-nome') || c.value);
        totalHa += Number(c.getAttribute('data-talhao-ha') || '0');
      }
    });
    if (!marcados.length) {
      resumo.hidden = true;
      resumo.textContent = '';
      return;
    }
    resumo.hidden = false;
    resumo.textContent = marcados.length + ' talhão(ões) marcado(s): ' +
      marcados.join(', ') + ' · Total: ' +
      totalHa.toLocaleString('pt-BR', { maximumFractionDigits: 2 }) + ' ha';
  }

  function atualizarFiltroArea() {
    if (!filtroArea) {
      return;
    }
    var selecionada = filtroArea.value;
    grupos.forEach(function (g) {
      var mostra = selecionada !== '' && g.getAttribute('data-area-group') === selecionada;
      g.hidden = !mostra;
      if (!mostra) {
        g.querySelectorAll('input[type=checkbox]').forEach(function (c) { c.checked = false; });
      }
    });
    atualizarResumoTalhoes();
  }

  if (filtroArea) {
    if (grupos.length === 1 && filtroArea.value === '') {
      filtroArea.value = grupos[0].getAttribute('data-area-group');
    }
    filtroArea.addEventListener('change', atualizarFiltroArea);
  }
  checkboxes.forEach(function (c) {
    c.addEventListener('change', atualizarResumoTalhoes);
  });
  atualizarFiltroArea();
})();

// Calculadora ao vivo de calda, viagens e produto gasto na aba Nova Aplicação.
(function () {
  var previa = document.getElementById('previa_calculo_aplicar');
  var campoUnidade = document.getElementById('unidade');
  var campoTaxa = document.getElementById('taxa');
  var campoPrevista = document.getElementById('dose_prevista');
  var campoRealizada = document.getElementById('dose_realizada');
  var checkboxesTalhao = document.querySelectorAll('input[name="talhao_ids"][data-talhao-ha]');
  var checkboxesAp = document.querySelectorAll('input[name="aplicador_ids"]');

  if (!previa || !campoUnidade || !campoTaxa || !campoPrevista) {
    return;
  }

  // Lê o número do mesmo jeito que o servidor (lerNumero, em
  // lib/cli/leitura.dart): "2,8" e "2.8" são 2,8; "1.500" é mil e quinhentos;
  // "1.500,5" é mil e quinhentos e meio. Assim a prévia bate com o que grava.
  var PADRAO_MILHAR = /^[1-9]\d{0,2}(\.\d{3})+(,\d+)?$/;
  var PADRAO_NUMERO = /^\d+([.,]\d+)?$/;
  function lerNumeroBr(texto) {
    var t = String(texto || '').trim();
    if (PADRAO_MILHAR.test(t)) {
      t = t.replace(/\./g, '');
    } else if (!PADRAO_NUMERO.test(t)) {
      return null;
    }
    var n = Number(t.replace(',', '.'));
    return isFinite(n) && n > 0 ? n : null;
  }

  // Capacidade comum a todos os equipamentos marcados, ou null se algum não
  // tem a capacidade cadastrada ou se são diferentes.
  function capacidadeComum(atributo) {
    var caps = [];
    checkboxesAp.forEach(function (c) {
      if (!c.checked) return;
      var v = Number(c.getAttribute(atributo) || 'NaN');
      caps.push(isFinite(v) && v > 0 ? v : null);
    });
    if (!caps.length) return null;
    for (var i = 0; i < caps.length; i++) {
      if (caps[i] === null || caps[i] !== caps[0]) return null;
    }
    return caps[0];
  }

  function textoViagens(quantidade, capacidade, sigla) {
    var viagens = Math.ceil(quantidade / capacidade);
    return 'Estimativa: ' + viagens + (viagens === 1 ? ' viagem' : ' viagens') +
      ' (cabem ' + fmt(capacidade, 1) + ' ' + sigla + ')';
  }

  function fmt(n, casas) {
    return Number(n).toLocaleString('pt-BR', { maximumFractionDigits: casas == null ? 2 : casas });
  }

  function calcularPrevia() {
    var totalHa = 0;
    checkboxesTalhao.forEach(function (c) {
      if (c.checked) totalHa += Number(c.getAttribute('data-talhao-ha') || '0');
    });
    var taxa = lerNumeroBr(campoTaxa.value);
    var doseReal = campoRealizada ? lerNumeroBr(campoRealizada.value) : null;
    var dosePrev = lerNumeroBr(campoPrevista.value);
    var dose = doseReal != null ? doseReal : dosePrev;
    var unidade = campoUnidade.value;
    var solido = unidade === 'g/ha' || unidade === 'kg/ha';

    // Sólido não usa a calda: basta a área. Líquido precisa da calda por ha.
    if (!(totalHa > 0) || (!solido && taxa == null)) {
      previa.hidden = true;
      previa.textContent = '';
      return;
    }

    var caldaTotal = totalHa * taxa;
    var partes = ['Área: ' + fmt(totalHa, 2) + ' ha'];

    if (solido) {
      // Como o servidor: produto sólido não vai em calda; as viagens contam
      // os quilos da dose prevista pela capacidade em kg.
      if (dosePrev != null) {
        var massaPrevista = (unidade === 'g/ha' ? dosePrev / 1000 : dosePrev) * totalHa;
        var capKg = capacidadeComum('data-capacidade-kg');
        if (capKg) partes.push(textoViagens(massaPrevista, capKg, 'kg'));
      }
    } else {
      partes.push('Calda total: ' + fmt(caldaTotal, 1) + ' L');
      var capL = capacidadeComum('data-capacidade-l');
      if (capL) partes.push(textoViagens(caldaTotal, capL, 'L'));
    }

    if (dose != null) {
      var totalProduto = 0;
      var sigla = 'L';
      if (unidade === 'mL/ha') {
        totalProduto = (dose / 1000) * totalHa;
        sigla = 'L';
      } else if (unidade === 'L/ha') {
        totalProduto = dose * totalHa;
        sigla = 'L';
      } else if (unidade === 'L/1000L') {
        totalProduto = (dose * caldaTotal) / 1000;
        sigla = 'L';
      } else if (unidade === 'g/ha') {
        totalProduto = (dose / 1000) * totalHa;
        sigla = 'kg';
      } else if (unidade === 'kg/ha') {
        totalProduto = dose * totalHa;
        sigla = 'kg';
      }
      var origemDose = doseReal != null ? 'aplicada' : 'prevista';
      partes.push('Vai sair do galpão (' + origemDose + '): ' + fmt(totalProduto, 3) + ' ' + sigla);
    }

    previa.hidden = false;
    previa.textContent = partes.join(' · ');
  }

  [campoUnidade, campoTaxa, campoPrevista, campoRealizada].forEach(function (el) {
    if (!el) return;
    el.addEventListener('input', calcularPrevia);
    el.addEventListener('change', calcularPrevia);
  });
  checkboxesTalhao.forEach(function (c) { c.addEventListener('change', calcularPrevia); });
  checkboxesAp.forEach(function (c) { c.addEventListener('change', calcularPrevia); });
  var filtroArea = document.getElementById('filtro_area_aplicar');
  if (filtroArea) filtroArea.addEventListener('change', calcularPrevia);
  calcularPrevia();
})();

// Motivos rápidos de recusa na aba Aprovações do painel desktop.
(function () {
  var chips = document.querySelectorAll('[data-motivo-rapido][data-alvo-motivo]');
  if (!chips.length) {
    return;
  }
  chips.forEach(function (chip) {
    chip.addEventListener('click', function () {
      var alvoId = chip.getAttribute('data-alvo-motivo');
      var campo = alvoId ? document.getElementById(alvoId) : null;
      if (!campo) return;
      campo.value = chip.getAttribute('data-motivo-rapido') || '';
      campo.focus();
    });
  });
})();

// Botão "Marcar todos desta área" nos grupos de talhões da Nova Aplicação.
(function () {
  var grupos = document.querySelectorAll('.cc-area-group[data-area-group]');
  grupos.forEach(function (grupo) {
    var caixas = grupo.querySelectorAll('input[name="talhao_ids"]');
    if (caixas.length < 2) {
      return;
    }
    var barra = document.createElement('div');
    barra.className = 'cc-area-group__actions';
    var botao = document.createElement('button');
    botao.type = 'button';
    botao.className = 'cds--btn cds--btn--ghost cc-btn-sm cc-marcar-area-btn';

    function atualizarTexto() {
      var todos = Array.prototype.every.call(caixas, function (c) { return c.checked; });
      botao.textContent = todos ? 'Desmarcar todos' : 'Marcar todos desta área';
    }

    botao.addEventListener('click', function () {
      var todos = Array.prototype.every.call(caixas, function (c) { return c.checked; });
      var novo = !todos;
      caixas.forEach(function (c) {
        c.checked = novo;
      });
      if (caixas[0]) {
        caixas[0].dispatchEvent(new Event('change', { bubbles: true }));
      }
      atualizarTexto();
    });

    caixas.forEach(function (c) {
      c.addEventListener('change', atualizarTexto);
    });
    atualizarTexto();
    barra.appendChild(botao);
    var grid = grupo.querySelector('.cc-check-grid');
    if (grid) {
      grupo.insertBefore(barra, grid);
    } else {
      grupo.appendChild(barra);
    }
  });
})();

// Rascunho automático da Nova Aplicação (restaura se a página voltar com erro=).
(function () {
  var form = document.querySelector('form[action="/acao/aplicar"]');
  if (!form || typeof sessionStorage === 'undefined') {
    return;
  }
  var CHAVE = 'painel.aplicar.rascunho';
  var params = new URLSearchParams(window.location.search);
  var temErro = Boolean(params.get('erro'));

  function salvar() {
    var dados = { campos: {}, checks: {}, filtroArea: '' };
    var filtroArea = document.getElementById('filtro_area_aplicar');
    if (filtroArea) dados.filtroArea = filtroArea.value;
    form.querySelectorAll('input[name], select[name], textarea[name]').forEach(function (el) {
      if (el.type === 'checkbox') {
        if (!dados.checks[el.name]) dados.checks[el.name] = [];
        if (el.checked) dados.checks[el.name].push(el.value);
      } else {
        dados.campos[el.name] = el.value;
      }
    });
    try { sessionStorage.setItem(CHAVE, JSON.stringify(dados)); } catch (e) {}
  }

  function restaurar() {
    var bruto = null;
    try { bruto = sessionStorage.getItem(CHAVE); } catch (e) {}
    if (!bruto) return;
    var dados = null;
    try { dados = JSON.parse(bruto); } catch (e) { return; }
    if (!dados) return;

    var filtroArea = document.getElementById('filtro_area_aplicar');
    if (filtroArea && dados.filtroArea) {
      filtroArea.value = dados.filtroArea;
      filtroArea.dispatchEvent(new Event('change'));
    }
    if (dados.campos) {
      Object.keys(dados.campos).forEach(function (nome) {
        var el = form.querySelector('[name="' + nome + '"]:not([type="checkbox"])');
        if (el && dados.campos[nome] != null) el.value = dados.campos[nome];
      });
    }
    if (dados.checks) {
      Object.keys(dados.checks).forEach(function (nome) {
        var vals = Array.isArray(dados.checks[nome]) ? dados.checks[nome] : [];
        form.querySelectorAll('input[type="checkbox"][name="' + nome + '"]').forEach(function (el) {
          el.checked = vals.indexOf(el.value) !== -1;
        });
      });
    }
    var primeiroCheck = form.querySelector('input[name="talhao_ids"]');
    if (primeiroCheck) primeiroCheck.dispatchEvent(new Event('change'));
    var taxa = document.getElementById('taxa');
    if (taxa) taxa.dispatchEvent(new Event('input'));
  }

  if (temErro) {
    restaurar();
  } else {
    try { sessionStorage.removeItem(CHAVE); } catch (e) {}
  }

  form.addEventListener('input', salvar);
  form.addEventListener('change', salvar);
  form.addEventListener('submit', salvar);
})();

// Filtro instantâneo e atalho "+ Entrada" na aba Estoque.
(function () {
  var tabela = document.getElementById('tabela_estoque');
  var campoBusca = document.getElementById('filtro_texto_estoque');
  var chips = document.querySelectorAll('[data-filtro-estoque]');
  var semResultado = document.getElementById('estoque_sem_resultado');
  var botoesEntrada = document.querySelectorAll('[data-preencher-estoque-id]');

  if (tabela && (campoBusca || chips.length)) {
    var modo = 'todos';
    var linhas = tabela.querySelectorAll('tbody tr[data-estoque-nome]');

    // "biologico" acha "Biológico".
    function semAcento(texto) {
      return String(texto || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
    }

    function filtrar() {
      var termo = semAcento(campoBusca ? campoBusca.value.trim() : '');
      var visiveis = 0;
      linhas.forEach(function (tr) {
        var nome = semAcento(tr.getAttribute('data-estoque-nome'));
        var alerta = tr.getAttribute('data-estoque-alerta') === '1';
        var okTexto = !termo || nome.indexOf(termo) !== -1;
        var okModo = modo === 'todos' || (modo === 'alerta' ? alerta : !alerta);
        var mostra = okTexto && okModo;
        tr.hidden = !mostra;
        if (mostra) visiveis++;
      });
      if (semResultado) {
        semResultado.hidden = visiveis > 0;
      }
    }

    if (campoBusca) {
      campoBusca.addEventListener('input', filtrar);
    }
    chips.forEach(function (chip) {
      chip.addEventListener('click', function () {
        modo = chip.getAttribute('data-filtro-estoque') || 'todos';
        chips.forEach(function (c) {
          c.setAttribute('aria-pressed', c === chip ? 'true' : 'false');
        });
        filtrar();
      });
    });
  }

  botoesEntrada.forEach(function (btn) {
    btn.addEventListener('click', function () {
      var insumoId = btn.getAttribute('data-preencher-estoque-id');
      var unidade = btn.getAttribute('data-preencher-estoque-un');
      var selInsumo = document.getElementById('est_insumo');
      var selUn = document.getElementById('est_un');
      var campoQtd = document.getElementById('est_qtd');
      var secao = document.getElementById('secao_entrada_galpao');
      if (selInsumo && insumoId) selInsumo.value = insumoId;
      if (selUn && unidade) selUn.value = unidade;
      if (secao && secao.scrollIntoView) {
        secao.scrollIntoView({ behavior: 'smooth', block: 'center' });
      }
      if (campoQtd) {
        setTimeout(function () { campoQtd.focus(); }, 150);
      }
    });
  });
})();

// Impressão limpa para levar ao galpão ou ao agrônomo.
(function () {
  document.querySelectorAll('[data-imprimir-pagina]').forEach(function (btn) {
    btn.addEventListener('click', function () {
      window.print();
    });
  });
})();

// Aba Despesas: mostra "Nº do cheque" e "Quem recebeu" só quando a forma é Cheque.
(function () {
  var forma = document.getElementById('lp_forma');
  var form = document.getElementById('form_lancar_pagamento');
  if (!forma || !form) {
    return;
  }
  var camposCheque = form.querySelectorAll('[data-so-cheque]');
  function atualizar() {
    var ehCheque = forma.value === 'Cheque';
    camposCheque.forEach(function (el) {
      el.hidden = !ehCheque;
    });
  }
  forma.addEventListener('change', atualizar);
  atualizar();
})();

// Aviso no cadastro de tipo de serviço: serviço que usa produto exige
// equipamento obrigatório (o servidor também confere).
(function () {
  var usaInsumo = document.getElementById('c_op_usa_insumo');
  var equipamento = document.getElementById('c_op_equipamento');
  var aviso = document.getElementById('c_op_aviso_equip');
  if (!usaInsumo || !equipamento || !aviso) {
    return;
  }
  function atualizarAviso() {
    var invalido = usaInsumo.checked && equipamento.value !== 'obrigatorio';
    aviso.hidden = !invalido;
  }
  usaInsumo.addEventListener('change', atualizarAviso);
  equipamento.addEventListener('change', atualizarAviso);
  atualizarAviso();
})();

// Aba Ajuda do Administrador (usa somente o perfil administrador via POST /api/ajuda).
(function () {
  var form = document.getElementById('form-painel-ajuda');
  var campo = document.getElementById('painel-ajuda-pergunta');
  var conversa = document.getElementById('painel-ajuda-conversa');
  var btnEnviar = document.getElementById('painel-ajuda-enviar');
  var btnLimpar = document.getElementById('painel-ajuda-limpar');
  if (!form || !campo || !conversa || !btnEnviar) {
    return;
  }

  var historico = [];
  var enviando = false;

  function adicionarMensagem(papel, texto) {
    var box = document.createElement('div');
    box.className = 'cc-help-msg cc-help-msg--' + (papel === 'user' ? 'user' : 'assistant');
    var role = document.createElement('strong');
    role.className = 'cc-help-msg__role';
    role.textContent = papel === 'user' ? 'Você' : 'Ajudante (Admin)';
    var p = document.createElement('p');
    p.className = 'cc-help-msg__text';
    p.textContent = texto;
    box.appendChild(role);
    box.appendChild(p);
    conversa.appendChild(box);
  }

  if (btnLimpar) {
    btnLimpar.addEventListener('click', function () {
      historico = [];
      conversa.replaceChildren();
    });
  }

  form.addEventListener('submit', async function (evento) {
    evento.preventDefault();
    if (enviando) return;
    var pergunta = campo.value.trim();
    if (!pergunta) {
      campo.focus();
      return;
    }
    enviando = true;
    btnEnviar.disabled = true;
    adicionarMensagem('user', pergunta);
    campo.value = '';
    try {
      var resp = await fetch('/api/ajuda', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        credentials: 'same-origin',
        body: JSON.stringify({
          pergunta: pergunta,
          historico: historico.slice(-4),
        }),
      });
      var corpo = null;
      try { corpo = await resp.json(); } catch (e) { corpo = null; }
      if (!resp.ok || !corpo) {
        adicionarMensagem(
          'assistant',
          (corpo && corpo.erro) || 'Não consegui responder agora. Consulte as perguntas rápidas ao lado.',
        );
        return;
      }
      var resposta = String(corpo.resposta || '');
      adicionarMensagem('assistant', resposta);
      if (corpo.usouIa) {
        historico.push({ papel: 'user', texto: pergunta });
        historico.push({ papel: 'assistant', texto: resposta });
        if (historico.length > 4) historico = historico.slice(-4);
      }
    } catch (e) {
      adicionarMensagem('assistant', 'Sem conexão com o servidor local. Consulte as perguntas rápidas ao lado.');
    } finally {
      enviando = false;
      btnEnviar.disabled = false;
    }
  });
})();

// Total de produção ao vivo nos cartões da aba Aprovações.
(function () {
  var tabelas = document.querySelectorAll('table[data-total-producao-unidade]');
  if (!tabelas.length) return;

  function lerNumeroBr(texto) {
    var limpo = String(texto || '').trim().replace(/\s+/g, '');
    if (!limpo) return null;
    if (limpo.indexOf(',') !== -1) {
      limpo = limpo.replace(/\./g, '').replace(',', '.');
    } else if (/^\d{1,3}(\.\d{3})+$/.test(limpo)) {
      limpo = limpo.replace(/\./g, '');
    }
    var n = Number(limpo);
    return Number.isFinite(n) && n >= 0 ? n : null;
  }

  function atualizarTabela(tabela) {
    var unidade = tabela.getAttribute('data-total-producao-unidade') || '';
    var saida = tabela.querySelector('[data-total-producao-saida]');
    if (!saida) return;
    var inputs = tabela.querySelectorAll('input[name^="pessoa_qtd_"]');
    var soma = 0;
    var algum = false;
    inputs.forEach(function (inp) {
      var v = lerNumeroBr(inp.value);
      if (v !== null) {
        soma += v;
        algum = true;
      }
    });
    saida.textContent = algum
      ? soma.toLocaleString('pt-BR', { maximumFractionDigits: 2 }) + ' ' + unidade
      : '—';
  }

  tabelas.forEach(function (tabela) {
    atualizarTabela(tabela);
    tabela.addEventListener('input', function (ev) {
      if (ev.target && /^pessoa_qtd_/.test(ev.target.name || '')) {
        atualizarTabela(tabela);
      }
    });
  });
})();
