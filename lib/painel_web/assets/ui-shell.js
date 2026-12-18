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

  function lerNumeroBr(texto) {
    var t = String(texto || '').trim().replace(/\s/g, '');
    if (!t) return null;
    if (t.indexOf(',') !== -1 && t.indexOf('.') !== -1) {
      t = t.replace(/\./g, '').replace(',', '.');
    } else {
      t = t.replace(',', '.');
    }
    var n = Number(t);
    return isFinite(n) && n > 0 ? n : null;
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

    if (!(totalHa > 0) || taxa == null) {
      previa.hidden = true;
      previa.textContent = '';
      return;
    }

    var caldaTotal = totalHa * taxa;
    var partes = [
      'Área: ' + fmt(totalHa, 2) + ' ha',
      'Calda total: ' + fmt(caldaTotal, 1) + ' L',
    ];

    var capsL = [];
    checkboxesAp.forEach(function (c) {
      if (c.checked) {
        var raw = c.getAttribute('data-capacidade-l');
        var v = raw ? Number(raw) : NaN;
        if (isFinite(v) && v > 0) capsL.push(v);
        else capsL.push(null);
      }
    });
    if (capsL.length && capsL.every(function (v) { return v !== null && v === capsL[0]; })) {
      var viagens = Math.ceil(caldaTotal / capsL[0]);
      partes.push('Estimativa: ' + viagens + (viagens === 1 ? ' tanque/viagem' : ' tanques/viagens') + ' (de ' + fmt(capsL[0], 1) + ' L)');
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

    function filtrar() {
      var termo = campoBusca ? campoBusca.value.trim().toLowerCase() : '';
      var visiveis = 0;
      linhas.forEach(function (tr) {
        var nome = tr.getAttribute('data-estoque-nome') || '';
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
