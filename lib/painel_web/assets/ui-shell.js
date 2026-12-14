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
