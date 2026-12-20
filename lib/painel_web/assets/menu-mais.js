// Menu "Mais" do topo do painel: as abas que não cabem na barra saem dela e
// aparecem numa lista. Recalcula quando a janela muda de tamanho.
(function () {
  'use strict';
  var barra = document.querySelector('header .cds--header__menu-bar');
  var mais = document.querySelector('.cc-menu-mais');
  if (!barra || !mais) return;
  var botao = mais.querySelector('.cc-menu-mais__botao');
  var lista = mais.querySelector('.cc-menu-mais__lista');
  var itens = Array.prototype.slice.call(barra.children);

  function fechar() {
    lista.hidden = true;
    botao.setAttribute('aria-expanded', 'false');
  }

  function arrumar() {
    itens.forEach(function (li) { li.classList.remove('cc-fora'); });
    lista.textContent = '';
    barra.scrollLeft = 0;
    // Mostra o botão antes de medir, para reservar o lugar dele.
    mais.classList.add('cc-tem-itens');
    if (getComputedStyle(mais).display === 'none') {
      mais.classList.remove('cc-tem-itens');
      fechar();
      return;
    }
    var limite = barra.getBoundingClientRect().right + 1;
    var fora = itens.filter(function (li) {
      return li.getBoundingClientRect().right > limite;
    });
    if (fora.length === 0) {
      mais.classList.remove('cc-tem-itens');
      botao.classList.remove('cc-atual');
      fechar();
      return;
    }
    var atual = false;
    fora.forEach(function (li) {
      li.classList.add('cc-fora');
      var original = li.querySelector('a');
      if (!original) return;
      var link = document.createElement('a');
      link.href = original.getAttribute('href');
      link.textContent = original.firstChild ? original.firstChild.textContent : original.textContent;
      if (original.getAttribute('aria-current') === 'page') {
        link.setAttribute('aria-current', 'page');
        atual = true;
      }
      var item = document.createElement('li');
      item.appendChild(link);
      lista.appendChild(item);
    });
    botao.classList.toggle('cc-atual', atual);
  }

  botao.addEventListener('click', function (e) {
    e.stopPropagation();
    var abrir = lista.hidden;
    lista.hidden = !abrir;
    botao.setAttribute('aria-expanded', abrir ? 'true' : 'false');
    if (abrir) {
      var primeiro = lista.querySelector('a');
      if (primeiro) primeiro.focus();
    }
  });
  document.addEventListener('click', function (e) {
    if (!mais.contains(e.target)) fechar();
  });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape' && !lista.hidden) {
      fechar();
      botao.focus();
    }
  });

  var pedido = 0;
  window.addEventListener('resize', function () {
    cancelAnimationFrame(pedido);
    pedido = requestAnimationFrame(arrumar);
  });
  arrumar();
  if (document.fonts && document.fonts.ready) document.fonts.ready.then(arrumar);
})();
