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
