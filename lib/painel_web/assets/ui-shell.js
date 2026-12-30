// O que as telas do painel fazem no navegador. Cada bloco procura o que
// precisa na página e, se não achar, não faz nada. Sem JavaScript as telas
// continuam funcionando: o servidor confere e calcula tudo de novo.
(function () {
  'use strict';

  const $ = (seletor, em = document) => em.querySelector(seletor);
  const $$ = (seletor, em = document) => [...em.querySelectorAll(seletor)];
  const numero = (n, casas = 2) => n.toLocaleString('pt-BR', { maximumFractionDigits: casas });
  const contar = (n, um, varios) => `${n} ${n === 1 ? um : varios}`;

  // Lê o número do mesmo jeito que o servidor (lerNumero, em
  // lib/cli/leitura.dart): "2,8" e "2.8" são 2,8; "1.500" é mil e quinhentos;
  // "1.500,5" é mil e quinhentos e meio. Assim a conta da tela bate com a que
  // é gravada.
  function lerNumeroBr(texto) {
    let t = String(texto || '').trim();
    if (/^[1-9]\d{0,2}(\.\d{3})+(,\d+)?$/.test(t)) {
      t = t.replace(/\./g, '');
    } else if (!/^\d+([.,]\d+)?$/.test(t)) {
      return null;
    }
    return Number(t.replace(',', '.'));
  }

  // Contas de dinheiro, alqueires e quilos em centésimos inteiros, como no
  // servidor (lib/colheita/contas_colheita.dart).
  const centesimos = (n) => Math.round(n * 100);
  const lerCentesimos = (texto) => {
    const lido = lerNumeroBr(texto);
    return lido === null ? null : centesimos(lido);
  };
  const reais = (centavos) => (centavos / 100)
    .toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' });

  // As linhas da conta ao lado do formulário: [rótulo, valor]. Sem nenhuma, a
  // conta some e fica a frase que diz o que falta preencher.
  function preencherConta(conta, vazia, linhas) {
    conta.replaceChildren(...linhas.map(([rotulo, valor]) => {
      const linha = document.createElement('div');
      const dt = document.createElement('dt');
      const dd = document.createElement('dd');
      dt.textContent = rotulo;
      dd.textContent = valor;
      linha.append(dt, dd);
      return linha;
    }));
    conta.hidden = linhas.length === 0;
    vazia.hidden = linhas.length > 0;
  }

  // Avisa quando alguma das [caixas] muda. A que fica fora do formulário dela
  // (form="...") muda sem o formulário saber.
  function aoMudar(caixas, fazer) {
    const { form } = caixas[0];
    form.addEventListener('change', fazer);
    caixas.filter((c) => !form.contains(c))
      .forEach((c) => c.addEventListener('change', fazer));
  }

  // Um toque para marcar, ou desmarcar, a lista inteira. O que a busca
  // escondeu fica como está.
  function botaoMarcarTodos(caixas, texto) {
    const aVista = () => caixas.filter((c) => !c.closest('tr[hidden]'));
    const todos = () => aVista().every((c) => c.checked);
    const botao = document.createElement('button');
    botao.type = 'button';
    botao.className = 'cc-btn cc-btn--texto cc-btn-sm';
    const rotulo = () => {
      botao.textContent = todos() ? 'Desmarcar todos' : texto;
    };
    botao.addEventListener('click', () => {
      const marcar = !todos();
      aVista().forEach((c) => { c.checked = marcar; });
      caixas[0].dispatchEvent(new Event('change', { bubbles: true }));
    });
    aoMudar(caixas, rotulo);
    rotulo();
    return botao;
  }

  // "biologico" acha "Biológico".
  const semAcento = (texto) => String(texto || '')
    .normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim();

  // -------------------------------------------------------------- menu

  // No computador o menu fica sempre à vista, à esquerda. Em tela estreita é
  // uma gaveta: o botão abre; Fechar, o fundo escuro, Esc ou um link fecham.
  (function () {
    const botao = $('#btn-menu');
    const menu = $('#menu-painel');
    if (!botao || !menu) return;
    const fundo = $('#menu-fundo');
    const conteudo = $('#main-content');
    const rolagem = $('.cc-menu__rolagem', menu);
    const atual = $('[aria-current="page"]', menu);
    const grupoAtual = atual && atual.closest('details');
    const aberto = () => menu.classList.contains('cc-menu--aberto');

    // Rola só o menu, e só o que falta para [parte] aparecer inteira.
    function porAVista(parte, behavior = 'instant') {
      const dela = parte.getBoundingClientRect();
      const doMenu = rolagem.getBoundingClientRect();
      const falta = Math.min(dela.bottom - doMenu.bottom, dela.top - doMenu.top);
      if (falta > 0) rolagem.scrollBy({ top: falta, behavior });
    }

    function mostrar(sim) {
      menu.classList.toggle('cc-menu--aberto', sim);
      botao.setAttribute('aria-expanded', String(sim));
      fundo.hidden = !sim;
      // Com a gaveta aberta, o Tab não passeia pela tela que está atrás dela.
      conteudo.inert = sim;
      document.documentElement.classList.toggle('cc-sem-rolagem', sim);
    }

    function fecharEVoltar() {
      if (!aberto()) return;
      mostrar(false);
      botao.focus();
    }

    botao.addEventListener('click', () => {
      mostrar(!aberto());
      if (!aberto()) return;
      // A gaveta abre mostrando onde a pessoa está, mesmo que da outra vez ela
      // tenha fechado o grupo.
      if (grupoAtual) grupoAtual.open = true;
      (atual || $('a', menu)).focus();
    });
    $('#btn-fechar-menu').addEventListener('click', fecharEVoltar);
    fundo.addEventListener('click', fecharEVoltar);
    menu.addEventListener('click', (e) => {
      if (e.target.closest('a')) mostrar(false);
    });

    // Muita gente dá dois cliques por costume, e só o primeiro vale. O segundo
    // fecharia o grupo que acabou de abrir, ou cairia no que foi parar embaixo
    // do dedo: o menu anda, a gaveta fecha, a tela troca. Por isso a página já
    // começa contando com o clique que a abriu.
    let primeiro = { timeStamp: -Infinity };
    function ehOSegundo(e) {
      if (!primeiro) return false;
      // O mouse conta os cliques. Nem todo celular conta, e aí valem o tempo e
      // o lugar.
      if (e.detail !== 1 || e.pointerType === 'mouse') return e.detail > 1;
      return e.timeStamp - primeiro.timeStamp < 400
        && Math.hypot(e.clientX - primeiro.clientX, e.clientY - primeiro.clientY) < 24;
    }
    document.addEventListener('click', (e) => {
      if (ehOSegundo(e)) {
        e.preventDefault();
        e.stopImmediatePropagation();
      } else {
        primeiro = e.target.closest('#menu-painel, #btn-menu, #menu-fundo') ? e : null;
      }
    }, true);
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') fecharEVoltar();
    });
    matchMedia('(min-width: 64rem)').addEventListener('change', (e) => {
      if (e.matches) mostrar(false);
    });

    // Em tela baixa o menu rola: a tela atual, e o que tem no grupo que acabou
    // de abrir, aparecem sem precisar procurar.
    const parado = matchMedia('(prefers-reduced-motion: reduce)').matches;
    $$('details', menu).forEach((grupo) => grupo.addEventListener('toggle', () => {
      if (grupo.open) porAVista(grupo, parado ? 'instant' : 'smooth');
    }));
    if (atual) porAVista(grupoAtual || atual);
  }());

  // -------------------------------------------------------- formulários

  // Um campo com erro dentro de uma parte fechada: abre a parte, senão o
  // botão parece não fazer nada.
  document.addEventListener('invalid', (e) => {
    for (let d = e.target.closest('details'); d; d = d.parentElement.closest('details')) {
      d.open = true;
    }
  }, true);

  // Clique duplo não envia duas vezes.
  document.addEventListener('submit', (e) => {
    const form = e.target;
    if (e.defaultPrevented || form.method !== 'post') return;
    const botoes = $$('button[type="submit"]', form);
    const espera = form.dataset.baixar;
    const textos = botoes.map((b) => b.textContent);
    const soltar = () => botoes.forEach((b, i) => {
      b.disabled = false;
      b.textContent = textos[i];
    });
    setTimeout(() => {
      botoes.forEach((b) => {
        b.disabled = true;
        if (espera) b.textContent = espera;
      });
    });
    // Baixar um arquivo não troca de página: o botão volta sozinho.
    setTimeout(soltar, 10000);
    addEventListener('pageshow', soltar, { once: true });
  });

  // Rascunho: quando o servidor recusa o que foi enviado (?erro=), a tela
  // volta com o que a pessoa tinha digitado. Senha, PIN e arquivo nunca
  // ficam guardados.
  (function () {
    const CHAVE = 'painel.rascunho';
    const forms = $$('form[data-rascunho]');
    const campos = (form) => [...form.elements].filter((c) => c.name
      && !('foraDoRascunho' in c.dataset)
      && !['hidden', 'password', 'file', 'submit', 'button'].includes(c.type));
    const qual = (form) => [
      form.getAttribute('action'),
      ...$$('input[type="hidden"]:not([data-fora-do-rascunho])', form)
        .map((c) => `${c.name}=${c.value}`),
    ].join('|');
    const mudou = (c) => {
      if (c.type === 'checkbox' || c.type === 'radio') return c.checked !== c.defaultChecked;
      if (c.tagName !== 'SELECT') return c.value !== c.defaultValue;
      return c.value !== ($('option[selected]', c) || c.options[0])?.value;
    };

    let guardado = null;
    try {
      guardado = JSON.parse(sessionStorage.getItem(CHAVE));
      sessionStorage.removeItem(CHAVE);
    } catch (e) { /* sem armazenamento: segue sem rascunho */ }

    if (guardado && new URLSearchParams(location.search).get('erro')) {
      const form = forms.find((f) => qual(f) === guardado.form);
      if (form) {
        const filtro = $('[data-filtra-talhoes]', form);
        if (filtro && guardado.filtro) {
          filtro.value = guardado.filtro;
          filtro.dispatchEvent(new Event('change', { bubbles: true }));
        }
        for (const campo of campos(form)) {
          const valores = guardado.valores[campo.name] || [];
          if (campo.type === 'checkbox' || campo.type === 'radio') {
            campo.checked = campo.name !== 'confirmado' && valores.includes(campo.value);
          } else if (valores.length) {
            campo.value = valores[0];
          }
        }
        // Abre onde o formulário está e o que a pessoa preencheu dentro dele.
        const abrir = $$('details', form).filter((d) => campos(form)
          .some((c) => d.contains(c) && mudou(c)));
        [form.closest('details'), ...abrir].forEach((d) => { if (d) d.open = true; });
        form.closest('.cc-ficha')?.classList.add('cc-ficha--antes');
        form.dispatchEvent(new Event('change', { bubbles: true }));
      }
    }

    forms.forEach((form) => form.addEventListener('submit', () => {
      const valores = {};
      for (const campo of campos(form)) {
        const marcavel = campo.type === 'checkbox' || campo.type === 'radio';
        if (!marcavel || campo.checked) (valores[campo.name] ||= []).push(campo.value);
      }
      const filtro = $('[data-filtra-talhoes]', form);
      try {
        sessionStorage.setItem(CHAVE, JSON.stringify({
          form: qual(form), valores, filtro: filtro ? filtro.value : '',
        }));
      } catch (e) { /* idem */ }
    }));
  }());

  // -------------------------------------------------------- listas

  // Busca que esconde as linhas da tabela que não têm o texto. No Estoque ela
  // soma com os botões "Todos" e "Faltando ou acabando".
  $$('[data-filtra]').forEach((busca) => {
    const id = busca.dataset.filtra;
    const linhas = $$(`#${id} tbody tr[data-busca]`);
    const semResultado = $(`[data-sem-resultado="${id}"]`);
    const botoes = $$('[data-filtro-estoque]');
    let soAlerta = false;

    function filtrar() {
      const termo = semAcento(busca.value);
      let visiveis = 0;
      for (const linha of linhas) {
        const mostra = semAcento(linha.dataset.busca).includes(termo)
          && (!soAlerta || linha.dataset.alerta === '1');
        linha.hidden = !mostra;
        if (mostra) visiveis += 1;
      }
      semResultado.hidden = visiveis > 0;
    }

    busca.addEventListener('input', filtrar);
    // Enter na busca não salva o formulário em volta dela.
    busca.addEventListener('keydown', (e) => {
      if (e.key === 'Enter' && busca.form?.method === 'post') e.preventDefault();
    });
    botoes.forEach((botao) => botao.addEventListener('click', () => {
      soAlerta = botao.dataset.filtroEstoque === 'alerta';
      botoes.forEach((b) => b.setAttribute('aria-pressed', String(b === botao)));
      filtrar();
    }));
  });

  $$('[data-marcar-todos]').forEach((lista) => {
    const caixas = $$('input[type="checkbox"]:not(:disabled)', lista);
    if (!caixas.length) return;
    if (caixas.length > 1) lista.before(botaoMarcarTodos(caixas, 'Marcar todos'));

    // Quem está marcado, contando quem a busca escondeu.
    const { form } = caixas[0];
    const resumo = $('[data-marcados]', form);
    if (!resumo) return;
    const dizer = () => {
      const nomes = caixas.filter((c) => c.checked).map((c) => c.labels[0].textContent.trim());
      resumo.hidden = nomes.length === 0;
      resumo.textContent = `${resumo.dataset.marcados} ${nomes.length > 8 ? contar(nomes.length, 'pessoa', 'pessoas') : nomes.join(', ')}.`;
      // Os botões que valem para quem está marcado só aparecem com alguém.
      if ('soComMarcados' in form.dataset) form.hidden = nomes.length === 0;
    };
    aoMudar(caixas, dizer);
    // Ao voltar para a tela, o navegador marca de novo quem estava marcado.
    addEventListener('pageshow', dizer);
    dizer();
  });

  $$('[data-imprimir-pagina]').forEach((botao) => {
    botao.addEventListener('click', () => print());
  });

  // Partes que só valem para o que foi escolhido, como a chave Pix para quem
  // paga em Pix: data-so-se="forma=Pix|Cheque". O que está escondido não é
  // obrigatório.
  new Set($$('[data-so-se]').map((parte) => parte.closest('form'))).forEach((form) => {
    const partes = $$('[data-so-se]', form).map((parte) => {
      const [campo, valores] = parte.dataset.soSe.split('=');
      return { parte, campo, valores: valores.split('|') };
    });
    const atualizar = () => {
      const dados = new FormData(form);
      for (const { parte, campo, valores } of partes) {
        const escolhidos = dados.has(campo) ? dados.getAll(campo) : [''];
        parte.hidden = !escolhidos.some((v) => valores.includes(v));
      }
      $$('[data-obrigatorio]', form).forEach((c) => { c.required = !c.closest('[hidden]'); });
      // Um valor pela metade no que está escondido, como um PIN de 2 números,
      // travaria o Salvar sem dizer por quê. Só de leitura, não é conferido.
      $$('[data-so-se] input', form).forEach((c) => { c.readOnly = Boolean(c.closest('[hidden]')); });
    };
    form.addEventListener('change', atualizar);
    atualizar();
  });

  // -------------------------------------- vários equipamentos na aplicação

  const hectaresMarcados = (form) => $$('input[name="talhao_ids"]:checked', form)
    .reduce((soma, c) => soma + Number(c.dataset.talhaoHa), 0);

  // Com mais de um equipamento marcado, cada um diz quanto fez e a calda dele,
  // no lugar da calda única: os litros que gastou, e a coluna do lado diz quanto
  // dá por hectare. A conta da Nova aplicação lê daqui os litros e as viagens de
  // todos juntos.
  const divisaoDe = new Map();

  // Os produtos escritos no formulário: um só na Nova aplicação, uma lista na
  // aprovação.
  const produtosDe = (form) => (form.elements.unidade
    ? [{ quanto: form.elements.dose_prevista, medida: form.elements.unidade.value }]
    : $$('[name^="item_un_"]', form).map((c) => ({
      quanto: form.elements[c.name.replace('un', 'qtd')],
      medida: c.value,
      nome: form.elements[c.name.replace('un', 'insumo')].selectedOptions[0].textContent,
      receita: lerNumeroBr(form.elements[c.name.replace('un', 'receita')].value),
      medidaDaReceita: form.elements[c.name.replace('un', 'receita_medida')].value,
    })));

  // Produto todo sólido não vai em calda, a não ser que tenha receita.
  const quilosEm = {
    'g/ha': 0.001, 'kg/ha': 1, g: 0.001, kg: 1,
  };
  const semCalda = (form) => {
    const produtos = produtosDe(form);
    return produtos.length > 0 && produtos.every((p) => p.medida in quilosEm && !p.receita);
  };

  $$('[data-divisao]').forEach((bloco) => {
    const form = bloco.closest('form');
    const tabela = $('[data-divisao-tabela]', bloco);
    const naoSabe = form.elements.sem_divisao;
    const linhas = $$('[data-equipamento]', bloco).map((linha) => {
      const [fez, calda] = $$('input', linha);
      const marca = $(`input[name="aplicador_ids"][value="${linha.dataset.equipamento}"]`, form);
      return {
        linha, fez, calda, marca, viagens: $('[data-viagens]', linha), porHa: $('[data-por-ha]', linha),
      };
    });
    // O que a tela escreveu sozinha em cada "Fez", até a pessoa mexer nele.
    const escritos = new Map();

    function quilosPorHa(ha) {
      const quilos = produtosDe(form).reduce((soma, p) => soma
        + (lerNumeroBr(p.quanto.value) || 0) * quilosEm[p.medida], 0);
      return form.elements.unidade ? quilos : quilos / ha;
    }

    // Quando só falta um, ele fez o resto da área. O campo em que a pessoa está
    // escrevendo fica quieto.
    function porOResto(marcadas, ha) {
      const falta = ({ fez }) => !fez.value.trim() || fez.value === escritos.get(fez);
      const faltam = marcadas.filter(falta);
      const dito = marcadas.filter((l) => !faltam.includes(l))
        .reduce((soma, l) => soma + (lerNumeroBr(l.fez.value) || 0), 0);
      const resto = faltam.length === 1 && dito && ha - dito >= 0.01 ? numero(ha - dito) : '';
      for (const { fez } of faltam) {
        if (fez === document.activeElement) continue;
        fez.value = resto;
        escritos.set(fez, resto);
      }
    }

    function dizerASoma(marcadas, ha) {
      const soma = marcadas.reduce((s, l) => s + (lerNumeroBr(l.fez.value) || 0), 0);
      const falta = ha - soma;
      let frase = `Somam ${numero(soma)} ha, a área toda dos talhões marcados.`;
      if (!ha) frase = 'Marque os talhões para conferir a soma.';
      else if (!soma) frase = `Os talhões marcados têm ${numero(ha)} ha.`;
      else if (falta > 0.1001) frase = `Somam ${numero(soma)} ha. ${falta < 2 ? 'Falta' : 'Faltam'} ${numero(falta)} ha da área dos talhões marcados.`;
      else if (falta < -0.1001) frase = `Somam ${numero(soma)} ha: ${numero(-falta)} ha a mais que a área dos talhões marcados.`;
      const lugar = $('[data-soma-da-divisao]', bloco);
      lugar.textContent = frase;
      lugar.classList.toggle('cc-ruim', ha > 0 && Math.abs(falta) > 0.1001
        && marcadas.every((l) => l.fez.value.trim()));
    }

    function atualizar() {
      const ha = hectaresMarcados(form);
      const marcadas = linhas.filter((l) => l.marca?.checked);
      const dividindo = marcadas.length > 1 && !naoSabe.checked;
      const solido = semCalda(form);
      const quilos = solido ? quilosPorHa(ha) : null;
      bloco.hidden = marcadas.length < 2;
      tabela.hidden = !dividindo;
      $$('[data-so-calda]', bloco).forEach((c) => { c.hidden = solido; });
      $$('[data-sem-calda]', bloco).forEach((c) => { c.hidden = !solido; });
      for (const l of linhas) {
        const vale = dividindo && marcadas.includes(l);
        l.linha.hidden = !vale;
        l.fez.disabled = !vale;
        l.calda.disabled = !vale || solido;
      }
      divisaoDe.set(form, null);
      if (!dividindo) return;

      porOResto(marcadas, ha);
      dizerASoma(marcadas, ha);
      let litros = 0;
      let viagens = 0;
      for (const l of marcadas) {
        const fez = lerNumeroBr(l.fez.value);
        const calda = lerNumeroBr(l.calda.value);
        const cabe = Number(l.marca.dataset[solido ? 'capacidadeKg' : 'capacidadeL']);
        const vezes = Math.ceil((solido ? fez * quilos : calda) / cabe) || null;
        l.viagens.textContent = vezes ?? '';
        l.porHa.textContent = fez && calda ? numero(calda / fez) : '';
        viagens = viagens !== null && vezes ? viagens + vezes : null;
        litros = litros !== null && fez && calda ? litros + calda : null;
      }
      divisaoDe.set(form, { litros, viagens });
    }

    form.addEventListener('input', (e) => {
      escritos.delete(e.target);
      atualizar();
    });
    form.addEventListener('change', atualizar);
    bloco.addEventListener('focusout', atualizar);
    atualizar();
  });

  // A pessoa escreve o total de calda, e a tela diz quanto dá por hectare nos
  // talhões marcados. O campo some quando cada equipamento diz a sua calda e
  // quando o produto não vai em calda.
  $$('[data-calda-unica]').forEach((unica) => {
    const campo = $('input', unica);
    const lugar = $('[data-calda-por-ha]', unica);
    const { form } = campo;
    const dizer = () => {
      unica.hidden = Boolean(divisaoDe.get(form)) || semCalda(form);
      campo.disabled = unica.hidden;
      const litros = lerNumeroBr(campo.value);
      const ha = hectaresMarcados(form);
      if (!litros) lugar.textContent = '';
      else if (!ha) lugar.textContent = 'Marque os talhões para ver quanto dá por hectare.';
      else lugar.textContent = `Dá ${numero(litros / ha)} L/ha nos ${numero(ha)} ha marcados.`;
    };
    form.addEventListener('input', dizer);
    form.addEventListener('change', dizer);
    dizer();
  });

  // Quanto produto a receita manda para a calda escrita, e quanto foi. Igual ao
  // celular (script_aprovacoes.dart).
  $$('[data-pela-receita]').forEach((lugar) => {
    const form = lugar.closest('form');
    const emBase = (quanto, medida) => quanto * (medida === 'mL' || medida === 'g' ? 0.001 : 1);
    const dizer = () => {
      const divisao = divisaoDe.get(form);
      const litros = divisao ? divisao.litros : lerNumeroBr(form.elements.calda_total.value);
      const partes = produtosDe(form).filter((p) => p.receita).map((p) => {
        const [unidade, agua] = p.medidaDaReceita.split('/');
        const certo = emBase(p.receita, unidade) * litros / parseInt(agua, 10);
        const gasto = emBase(lerNumeroBr(p.quanto.value) || 0, p.medida);
        const medida = unidade === 'L' || unidade === 'mL' ? 'L' : 'kg';
        return `${numero(certo, 3)} ${medida} de ${p.nome}${gasto ? ` (gastou ${numero(gasto, 3)})` : ''}`;
      });
      lugar.hidden = !litros || !partes.length;
      lugar.textContent = lugar.hidden ? '' : `Pela receita, ${numero(litros)} L de calda levam ${partes.join(' e ')}.`;
    };
    form.addEventListener('input', dizer);
    form.addEventListener('change', dizer);
    form.addEventListener('focusout', dizer);
    dizer();
  });

  // -------------------------------------------------------- Nova aplicação

  // Área -> talhão: escolhe a área e só os talhões dela aparecem. Os marcados
  // na anterior continuam valendo: a aplicação pode pegar mais de uma área.
  (function () {
    const filtro = $('[data-filtra-talhoes]');
    if (!filtro) return;
    const resumo = $('#resumo_talhoes_aplicar');
    const grupos = $$('[data-area-group]');

    function resumir() {
      const marcados = $$('input[name="talhao_ids"]:checked');
      resumo.hidden = marcados.length === 0;
      const ha = marcados.reduce((soma, c) => soma + Number(c.dataset.talhaoHa), 0);
      const areas = new Map();
      for (const c of marcados) {
        const [area, nome] = c.dataset.talhaoNome.split(' / ');
        areas.set(area, (areas.get(area) || []).concat(nome));
      }
      const nomes = [...areas].map(([area, dela]) => (areas.size > 1 ? `${area}: ` : '') + dela.join(', '));
      resumo.textContent = `${contar(marcados.length, 'talhão', 'talhões')}, ${numero(ha)} ha${areas.size > 1 ? '. ' : ': '}${nomes.join('; ')}`;
    }

    function filtrar() {
      for (const grupo of grupos) {
        grupo.hidden = grupo.dataset.areaGroup !== filtro.value;
      }
      resumir();
    }

    for (const grupo of grupos) {
      // O nome da área já está no campo de cima.
      $('legend', grupo).classList.add('cc-so-leitor');
      const caixas = $$('input[name="talhao_ids"]', grupo);
      if (caixas.length > 1) {
        $('legend', grupo).after(botaoMarcarTodos(caixas, 'Marcar todos desta área'));
      }
    }

    if (grupos.length === 1) filtro.value = grupos[0].dataset.areaGroup;
    filtro.addEventListener('change', filtrar);
    filtro.form.addEventListener('change', resumir);
    filtrar();
  }());

  // A conta ao vivo da calda, das viagens e do produto que sai do galpão.
  (function () {
    const conta = $('#previa_calculo_aplicar');
    if (!conta) return;
    const form = conta.closest('form');
    const vazia = $('#previa_vazia');

    // Capacidade comum a todos os equipamentos marcados, ou null se algum não
    // tem a capacidade cadastrada ou se são diferentes.
    function capacidade(atributo) {
      const caps = $$('input[name="aplicador_ids"]:checked', form)
        .map((c) => Number(c.dataset[atributo]) || null);
      return caps.length && caps.every((c) => c === caps[0]) ? caps[0] : null;
    }

    function viagens(quantidade, atributo, medida) {
      const divisao = divisaoDe.get(form);
      if (divisao) return divisao.viagens && ['Viagens', `${divisao.viagens}, somando todos`];
      const cabe = capacidade(atributo);
      if (!cabe) return null;
      return ['Viagens', `${Math.ceil(quantidade / cabe)} de ${numero(cabe, 1)} ${medida}`];
    }

    function calcular() {
      const positivo = (nome) => lerNumeroBr(form.elements[nome].value) || null;
      const ha = hectaresMarcados(form);
      const divisao = divisaoDe.get(form);
      const calda = divisao ? divisao.litros : positivo('calda_total');
      const pedida = positivo('dose_prevista');
      const aplicada = positivo('dose_realizada');
      const dose = aplicada ?? pedida;
      const unidade = form.elements.unidade.value;
      const solido = semCalda(form);
      const linhas = [];

      // Produto sólido não vai em calda: basta a área. O líquido precisa do
      // total. Sem a medida não dá para saber qual dos dois é.
      if (ha > 0 && unidade && (solido || calda)) {
        linhas.push(['Área', `${numero(ha)} ha`]);
        if (solido) {
          if (pedida) {
            const quilos = (unidade === 'g/ha' ? pedida / 1000 : pedida) * ha;
            linhas.push(viagens(quilos, 'capacidadeKg', 'kg'));
          }
        } else {
          linhas.push(['Calda', `${numero(calda, 1)} L`], viagens(calda, 'capacidadeL', 'L'));
        }
        if (dose) {
          const total = {
            'mL/ha': (dose / 1000) * ha,
            'L/ha': dose * ha,
            'L/1000L': (dose * calda) / 1000,
            'L/100L': (dose * calda) / 100,
            'g/ha': (dose / 1000) * ha,
            'kg/ha': dose * ha,
          }[unidade];
          linhas.push([
            aplicada ? 'Saiu do galpão' : 'Vai sair do galpão',
            `${numero(total, 3)} ${solido ? 'kg' : 'L'}`,
          ]);
        }
      }

      preencherConta(conta, vazia, linhas.filter(Boolean));
    }

    form.addEventListener('input', calcular);
    form.addEventListener('change', calcular);
    form.addEventListener('focusout', calcular);
    calcular();
  }());

  // -------------------------------------------------------- Colheita

  // Lançar e aprovar a que veio do celular: a soma enquanto a secretária
  // digita e, em quilos, quantos alqueires dá cada linha.
  $$('form[data-colheita]').forEach((form) => {
    const dia = form.elements.data;
    const talhao = $('[data-talhao-colheita]', form);
    const campos = $$('[data-quanto]', form);
    const pagos = $$('[data-ja-pago]', form);
    const busca = $('input[type="search"]', form);
    const medida = $('[data-medida-do-dia]', form);
    const falta = $('[data-falta-medida]', form);

    // Peso e valor em vigor no dia, de "dia:peso:valor" do mais novo para o
    // mais antigo.
    function medidaDoDia() {
      let peso = null;
      let valor = null;
      const escolhido = talhao.selectedOptions[0];
      for (const texto of (escolhido?.dataset.medidas || '').split(' ')) {
        const [desde, p, v] = texto.split(':');
        if (!desde || desde > dia.value) continue;
        if (p) peso ??= centesimos(Number(p));
        if (v) valor ??= centesimos(Number(v));
      }
      return { peso, valor };
    }

    function calcular() {
      const emQuilos = form.elements.em.value === 'quilos';
      const { peso, valor } = medidaDoDia();
      let pessoas = pagos.length;
      let quilos = 0;
      let alqueires = 0;
      let total = 0;
      for (const c of pagos) {
        quilos += Number(c.dataset.quilos);
        alqueires += Number(c.dataset.alqueires);
        total += Number(c.dataset.valor);
      }
      for (const campo of campos) {
        const quanto = lerCentesimos(campo.value);
        campo.setCustomValidity(quanto === null && campo.value.trim()
          ? 'Escreva só o número, como 3,5.' : '');
        let q = quanto;
        if (quanto) {
          pessoas += 1;
          if (emQuilos) {
            quilos += quanto;
            q = peso && Math.max(1, Math.floor((quanto * 200 + peso) / (2 * peso)));
          }
          alqueires += q || 0;
          // Quem recebe só CLT conta na colheita e não ganha por ela.
          const vale = 'soClt' in campo.dataset ? 0 : valor;
          total += q && vale ? Math.floor((q * vale + 50) / 100) : 0;
        }
        const conversao = campo.nextElementSibling;
        conversao.hidden = !(emQuilos && q);
        conversao.textContent = conversao.hidden ? '' : `${numero(q / 100)} alq.`;
      }
      preencherConta($('[data-conta]', form), $('[data-conta-vazia]', form), pessoas ? [
        ['Pessoas', String(pessoas)],
        ...(emQuilos ? [['Quilos', numero(quilos / 100)]] : []),
        ...(alqueires ? [['Alqueires', numero(alqueires / 100)]] : []),
        ...(total ? [['Valor', reais(total)]] : []),
      ] : []);

      $('[data-titulo-medida]', form).textContent = emQuilos ? 'Quilos' : 'Alqueires';
      const sabe = [peso && `${numero(peso / 100)} kg`, valor && reais(valor)].filter(Boolean);
      medida.hidden = sabe.length === 0;
      medida.textContent = `1 alqueire deste talhão: ${sabe.join(', ')}`;
      const naoSabe = [emQuilos && !peso && 'peso', !valor && 'valor'].filter(Boolean);
      falta.hidden = !talhao.value || naoSabe.length === 0;
      $('[data-o-que-falta]', falta).textContent = naoSabe.join(' e o ');
    }

    form.addEventListener('input', calcular);
    form.addEventListener('change', calcular);
    calcular();

    // Enter anda na lista em vez de salvar pela metade. No fim de uma busca,
    // volta para procurar o próximo nome.
    form.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter' || !e.target.matches('input:not([type="checkbox"])')) return;
      e.preventDefault();
      const naTela = campos.filter((c) => !c.closest('tr').hidden);
      const proximo = naTela[naTela.indexOf(e.target) + 1];
      if (proximo) {
        proximo.focus();
        proximo.select();
      } else if (busca && busca.value && e.target !== busca) {
        busca.value = '';
        busca.dispatchEvent(new Event('input', { bubbles: true }));
        busca.focus();
      } else if (e.target !== busca) {
        $('button[type="submit"]', form).focus();
      }
    });

    // Sair sem querer perderia a lista inteira.
    if (!('avisaAoSair' in form.dataset)) return;
    let salvando = false;
    form.addEventListener('submit', () => { salvando = true; });
    addEventListener('beforeunload', (e) => {
      if (!salvando && campos.some((c) => c.value !== c.defaultValue)) e.preventDefault();
    });
  });

  // Peso e valor: escrever uma vez o valor que é o mesmo em todos os talhões.
  (function () {
    const caixa = $('[data-mesmo-valor]');
    if (!caixa) return;
    const campo = $('input', caixa);
    const valores = $$('input[name^="valor_"]', campo.form);
    caixa.hidden = valores.length < 2;
    const repetir = () => {
      if (campo.value.trim()) valores.forEach((c) => { c.value = campo.value.trim(); });
      else campo.focus();
    };
    $('button', caixa).addEventListener('click', repetir);
    campo.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter') return;
      e.preventDefault();
      repetir();
    });
  }());

  // A conta do acerto, em centésimos: quantos dias ou pessoas ([rotulo]), quanto
  // colheram e quanto falta pagar sem o adiantamento.
  function contaDoAcerto(form, rotulo, marcados, colheita, menos) {
    const alqueires = marcados.reduce((t, c) => t + Number(c.dataset.alqueires), 0);
    const pagar = Math.max(0, colheita - menos);
    preencherConta($('[data-conta]', form), $('[data-conta-vazia]', form), marcados.length ? [
      [rotulo, String(marcados.length)],
      ['Alqueires', numero(alqueires / 100)],
      ...(menos ? [['Colheita', reais(colheita)], ['Adiantamento', reais(-menos)]] : []),
      ['Vai pagar', reais(pagar)],
    ] : []);
    // Quando o adiantamento cobre tudo, não há forma de pagamento a escolher.
    const pagamento = $('[data-se-tem-que-pagar]', form);
    pagamento.hidden = pagamento.disabled = marcados.length > 0 && pagar === 0;
  }

  // Acerto: a conta dos dias marcados, já sem o adiantamento.
  (function () {
    const form = $('form[data-acerto]');
    if (!form) return;
    const dias = $$('input[name="dias"]', form);
    const desconto = $('#ac_desconto');
    // O desconto acompanha os dias até a secretária escrever outro.
    let escreveu = desconto !== null && desconto.value !== desconto.defaultValue;

    function calcular() {
      const marcados = dias.filter((c) => c.checked);
      const colheita = marcados.reduce((t, c) => t + Number(c.dataset.valor), 0);
      let menos = 0;
      if (desconto) {
        const saldo = Number(desconto.dataset.saldo);
        if (!escreveu) desconto.value = reais(Math.min(saldo, colheita)).replace(/[^\d.,]/g, '');
        menos = lerCentesimos(desconto.value) || 0;
        desconto.setCustomValidity(
          (menos > saldo && 'É maior que o adiantamento que falta descontar.')
          || (menos > colheita && 'É maior que a colheita dos dias marcados.') || '',
        );
      }
      $('[data-total-visto]', form).value = colheita;
      contaDoAcerto(form, 'Dias', marcados, colheita, menos);
    }

    if (desconto) desconto.addEventListener('input', () => { escreveu = true; });
    form.addEventListener('input', calcular);
    form.addEventListener('change', calcular);
    calcular();
  }());

  // Acertar a turma toda: a soma de quem está marcado.
  (function () {
    const form = $('form[data-turma]');
    if (!form) return;
    const pessoas = $$('input[name="pessoa_id"]', form);
    const fechar = $('button[type="submit"]', form);
    const dias = $$('[data-periodo-da-turma] input[type="date"]');

    function calcular() {
      const marcadas = pessoas.filter((c) => c.checked);
      const soma = (campo) => marcadas.reduce((t, c) => t + Number(c.dataset[campo]), 0);
      contaDoAcerto(form, 'Pessoas', marcadas, soma('colheita'), soma('desconto'));
      // Quem não vai receber não precisa da chave Pix nem do cheque.
      pessoas.forEach((c) => $$('[data-obrigatorio]', c.closest('tr'))
        .forEach((campo) => { campo.disabled = !c.checked; }));
    }

    // Com outros dias escolhidos em cima, a lista ainda é a de antes.
    function conferirDias() {
      const mudou = dias.some((c) => c.value !== c.defaultValue);
      $('[data-mudou-os-dias]', form).hidden = !mudou;
      fechar.disabled = mudou;
    }

    // Enter anda na lista: fechar o acerto de todo mundo, só no botão.
    form.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter' || !e.target.matches('input')) return;
      e.preventDefault();
      const campos = $$('tbody [data-obrigatorio]', form)
        .filter((c) => !c.disabled && !c.closest('[hidden]'));
      const vez = campos.indexOf(e.target);
      if (vez >= 0) (campos[vez + 1] || fechar).focus();
    });

    form.addEventListener('change', calcular);
    dias.forEach((c) => c.addEventListener('input', conferirDias));
    calcular();
    conferirDias();
  }());

  // -------------------------------------------------------- Equipe

  // Nome repetido, curto ou parecido com outro da lista: avisa enquanto a
  // pessoa cadastra. O servidor confere de novo (lib/equipe/nome_da_pessoa.dart).
  $$('form[data-nomes]').forEach((form) => {
    const { nome: campo, sem_sobrenome: semSobrenome } = form.elements;
    const aviso = $('[data-aviso-do-nome]', form);
    // Cada nome e se ele ainda está ativo.
    const outros = Object.entries(JSON.parse(form.dataset.nomes));
    const umEspacoSo = (texto) => texto.trim().replace(/\s+/g, ' ');
    const palavras = (texto) => semAcento(texto).split(/[^a-z0-9]+/)
      .filter((p) => p && !['de', 'da', 'do', 'das', 'dos', 'e'].includes(p));

    // O que impede de salvar.
    function problema() {
      const nome = umEspacoSo(campo.value);
      if (!nome) return '';
      const igual = outros.find(([outro]) => semAcento(outro) === semAcento(nome));
      if (igual) {
        return igual[1]
          ? `Já existe "${igual[0]}". Se é outra pessoa, escreva o sobrenome ou o apelido.`
          : `"${igual[0]}" já tem cadastro e está desativado. Se é a mesma pessoa, toque em Reativar na lista.`;
      }
      return [...semAcento(nome)].length < 5 && !semSobrenome.checked
        ? `"${nome}" tem menos de 5 letras. Escreva o sobrenome ou marque "Sem sobrenome".` : '';
    }

    // O que não impede, mas convém conferir.
    function duvida() {
      const [primeira, ...resto] = palavras(campo.value);
      if (!primeira) return '';
      const parecidos = outros.filter(([outro, ativo]) => {
        const [aDele, ...oResto] = palavras(outro);
        return ativo && aDele === primeira
          && (!resto.length || !oResto.length || resto.join(' ') === oResto.join(' '));
      }).map(([outro]) => outro);
      if (parecidos.length) {
        const mais = parecidos.length > 3 ? ` e mais ${parecidos.length - 3}` : '';
        return `Nome parecido na lista: ${parecidos.slice(0, 3).join(', ')}${mais}. Confira se não é a mesma pessoa.`;
      }
      return resto.length || semSobrenome.checked ? '' : 'É só o primeiro nome? Marque "Sem sobrenome".';
    }

    function mostrar(texto) {
      aviso.hidden = !texto;
      aviso.textContent = texto;
    }

    // No meio da palavra ainda não há o que avisar: só troca ou tira o aviso
    // que já está na tela.
    campo.addEventListener('input', () => {
      campo.setCustomValidity(problema());
      if (!aviso.hidden) mostrar(problema() || duvida());
    });
    // O aviso empurra o que está embaixo dele. Se a pessoa saiu do nome já
    // apertando o Salvar, espera ela soltar: senão o clique cai fora do botão.
    let apertado = false;
    let esperando = false;
    const avisar = () => {
      esperando = apertado;
      if (!apertado) mostrar(problema() || duvida());
    };
    addEventListener('pointerdown', () => { apertado = true; });
    ['pointerup', 'pointercancel'].forEach((tipo) => addEventListener(tipo, () => setTimeout(() => {
      apertado = false;
      if (esperando) avisar();
    })));
    [campo, semSobrenome].forEach((c) => c.addEventListener('change', () => {
      campo.setCustomValidity(problema());
      setTimeout(avisar);
    }));
    campo.setCustomValidity(problema());
    mostrar(problema());
  });

  // Enter num dia do calendário não escolhe sozinho entre "Foi" e "Faltou".
  $('#form-calendario')?.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && e.target.type === 'checkbox') e.preventDefault();
  });

  // Dias e faltas: depois de marcar quem faltou, um toque diz que o resto foi.
  // Quem tem atestado e quem a busca escondeu ficam como estão.
  $$('table[data-chamada]').forEach((tabela) => {
    const form = tabela.closest('form');
    const linhas = $$('tbody tr:not([data-atestado])', tabela)
      .map((linha) => ({
        linha,
        foi: $('input[value="foi"]', linha),
        semMarca: $('input[value=""]', linha),
      }))
      .filter(({ foi }) => foi);
    if (linhas.length) {
      const botao = document.createElement('button');
      botao.type = 'button';
      botao.className = 'cc-btn cc-btn--texto cc-btn-sm';
      botao.textContent = 'Marcar que o resto foi';
      const atualizar = () => {
        botao.disabled = !linhas.some(({ semMarca }) => semMarca.checked);
      };
      botao.addEventListener('click', () => {
        linhas.filter(({ linha, semMarca }) => !linha.hidden && semMarca.checked)
          .forEach(({ foi }) => { foi.checked = true; });
        atualizar();
      });
      form.addEventListener('change', atualizar);
      atualizar();
      tabela.before(botao);
    }

    // Sair sem querer perderia a chamada inteira.
    let salvando = false;
    form.addEventListener('submit', () => { salvando = true; });
    addEventListener('beforeunload', (e) => {
      const mudou = $$('input[type="radio"]', form).some((c) => c.checked !== c.defaultChecked);
      if (!salvando && mudou) e.preventDefault();
    });
  });

  // -------------------------------------------------------- Aprovações

  // Um motivo pronto para recusar vai para o campo do motivo.
  $$('[data-motivo-rapido]').forEach((botao) => {
    botao.addEventListener('click', () => {
      const campo = document.getElementById(botao.dataset.alvoMotivo);
      campo.value = botao.dataset.motivoRapido;
      campo.focus();
    });
  });

  // A soma da turma muda enquanto se corrige a quantidade de alguém.
  $$('table[data-total-producao-unidade]').forEach((tabela) => {
    const saida = $('[data-total-producao-saida]', tabela);
    tabela.addEventListener('input', () => {
      const valores = $$('input[name^="pessoa_qtd_"]', tabela)
        .map((c) => lerNumeroBr(c.value)).filter((v) => v !== null);
      const soma = valores.reduce((a, b) => a + b, 0);
      saida.textContent = valores.length
        ? `${numero(soma)} ${tabela.dataset.totalProducaoUnidade}` : '';
    });
  });

  // -------------------------------------------------------- Estoque

  // "Anotar entrada" na linha do produto preenche o formulário.
  $$('[data-preencher-estoque-id]').forEach((botao) => {
    botao.addEventListener('click', () => {
      $('#est_insumo').value = botao.dataset.preencherEstoqueId;
      $('#est_un').value = botao.dataset.preencherEstoqueUn;
      const quantidade = $('#est_qtd');
      quantidade.focus({ preventScroll: true });
      quantidade.scrollIntoView({ block: 'center' });
    });
  });

  // Quanto falta ou sobra aparece enquanto a pessoa conta. Sem internet, ela
  // só fica sabendo depois de guardar.
  $$('form[data-contagem]').forEach((form) => {
    const caixas = $$('[data-previa]', form);
    let espera = null;
    let vez = 0;
    const mostrar = async () => {
      const minha = ++vez;
      const escreveu = form.elements.quantidade.value.trim() !== '';
      const previa = escreveu
        ? await fetch(`/estoque/contagem?${new URLSearchParams(new FormData(form))}`)
          .then((r) => (r.ok ? r.json() : null)).catch(() => null)
        : null;
      if (minha !== vez) return; // já escreveu outra coisa
      caixas.forEach((caixa) => {
        caixa.hidden = caixa.dataset.previa !== previa?.tom;
        if (caixa.hidden) return;
        $('.cc-aviso__titulo', caixa).textContent = previa.titulo;
        $('.cc-aviso__detalhe', caixa).textContent = previa.texto;
      });
    };
    form.addEventListener('input', () => {
      clearTimeout(espera);
      espera = setTimeout(mostrar, 350);
    });
    mostrar();
  });

  // -------------------------------------------------------- Gastos

  // O tipo de um gasto fixo já diz o que ele é: dispensa a descrição e mostra
  // quanto costuma ser, para ver na hora se veio diferente.
  $$('form[data-gasto]').forEach((form) => {
    const { conta, descricao, nao_sei: naoSei } = form.elements;
    const combinado = $('[data-mostra-combinado]', form);
    const atualizar = () => {
      const tipo = conta.selectedOptions?.[0]?.dataset || {};
      descricao.required = !naoSei.checked && !('fixo' in tipo);
      if (!combinado) return;
      combinado.hidden = !tipo.combinado;
      combinado.textContent = tipo.combinado ? `O combinado é ${tipo.combinado} por mês.` : '';
    };
    form.addEventListener('change', atualizar);
    atualizar();
  });

  // A foto do celular tem vários megas: diminui antes de mandar. Se o
  // navegador não conseguir, vai como está e o servidor confere.
  $$('input[data-fotos]').forEach((campo) => {
    const LADO = 1600;
    const MAIOR_SEM_MEXER = 400 * 1024;
    const LIMITE = 20 * 1024 * 1024;
    const { form } = campo;
    const recado = $('[data-fotos-escolhidas]', campo.parentElement);
    const recadoNormal = recado.textContent;
    let preparando = null;

    async function diminuir(foto) {
      const serveAssim = /^image\/(jpeg|png|webp)$/.test(foto.type)
        && foto.size <= MAIOR_SEM_MEXER;
      if (!foto.type.startsWith('image/') || serveAssim) return foto;
      const imagem = await createImageBitmap(foto, { imageOrientation: 'from-image' });
      const escala = Math.min(1, LADO / Math.max(imagem.width, imagem.height));
      const tela = document.createElement('canvas');
      tela.width = Math.round(imagem.width * escala);
      tela.height = Math.round(imagem.height * escala);
      const pincel = tela.getContext('2d');
      pincel.fillStyle = '#ffffff';
      pincel.fillRect(0, 0, tela.width, tela.height);
      pincel.drawImage(imagem, 0, 0, tela.width, tela.height);
      imagem.close();
      const menor = await new Promise((pronto) => {
        tela.toBlob(pronto, 'image/jpeg', 0.8);
      });
      const nome = `${foto.name.replace(/\.\w+$/, '')}.jpg`;
      return menor ? new File([menor], nome, { type: 'image/jpeg' }) : foto;
    }

    async function preparar(escolhidas) {
      const prontas = new DataTransfer();
      // Uma de cada vez, para caber na memória do celular.
      for (const foto of escolhidas) {
        prontas.items.add(await diminuir(foto).catch(() => foto));
      }
      return prontas.files;
    }

    campo.addEventListener('change', () => {
      const escolhidas = [...campo.files];
      campo.setCustomValidity('');
      recado.textContent = escolhidas.length ? 'Preparando...' : recadoNormal;
      const vez = preparar(escolhidas).then((prontas) => {
        // Trocou as fotos enquanto estas eram preparadas.
        if (preparando !== vez) return;
        preparando = null;
        campo.files = prontas;
        const total = [...prontas].reduce((soma, f) => soma + f.size, 0);
        campo.setCustomValidity(total > LIMITE
          ? 'As fotos juntas são grandes demais. Mande uma de cada vez.' : '');
        recado.textContent = prontas.length
          ? `${contar(prontas.length, 'arquivo escolhido', 'arquivos escolhidos')}: ${[...prontas].map((f) => f.name).join(', ')}`
          : recadoNormal;
      });
      preparando = vez;
    });

    // Quem salva antes de a foto ficar pronta espera por ela.
    form.addEventListener('submit', (e) => {
      if (!preparando) return;
      e.preventDefault();
      preparando.then(() => form.requestSubmit(e.submitter));
    });
  });

  // -------------------------------------------------------- Cadastros

  // Serviço que usa produto exige equipamento (o servidor também confere).
  (function () {
    const usaProduto = $('#c_op_usa_insumo');
    if (!usaProduto) return;
    const equipamento = $('#c_op_equipamento');
    const aviso = $('#c_op_aviso_equip');
    const atualizar = () => {
      aviso.hidden = !usaProduto.checked || equipamento.value === 'obrigatorio';
    };
    usaProduto.form.addEventListener('change', atualizar);
    atualizar();
  }());

  // -------------------------------------------------------- Ajuda

  (function () {
    const form = $('#form-painel-ajuda');
    if (!form) return;
    const campo = $('#painel-ajuda-pergunta');
    const conversa = $('#painel-ajuda-conversa');
    const enviar = $('#painel-ajuda-enviar');
    let historico = [];

    function mensagem(quem, texto) {
      const caixa = document.createElement('div');
      caixa.className = `cc-help-msg${quem === 'Você' ? ' cc-help-msg--user' : ''}`;
      const nome = document.createElement('strong');
      nome.className = 'cc-help-msg__role';
      nome.textContent = quem;
      const p = document.createElement('p');
      p.className = 'cc-help-msg__text';
      p.textContent = texto;
      caixa.append(nome, p);
      conversa.append(caixa);
    }

    $('#painel-ajuda-limpar').addEventListener('click', () => {
      historico = [];
      conversa.replaceChildren();
    });

    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      const pergunta = campo.value.trim();
      if (enviar.disabled || !pergunta) {
        campo.focus();
        return;
      }
      enviar.disabled = true;
      mensagem('Você', pergunta);
      campo.value = '';
      try {
        const resposta = await fetch('/api/ajuda', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ pergunta, historico }),
        });
        const corpo = await resposta.json().catch(() => null);
        if (!resposta.ok || !corpo) {
          mensagem('Ajudante', (corpo && corpo.erro)
            || 'Não consegui responder agora. Veja se a resposta está nas perguntas comuns.');
          return;
        }
        mensagem('Ajudante', corpo.resposta);
        if (corpo.usouIa) {
          historico = [
            ...historico,
            { papel: 'user', texto: pergunta },
            { papel: 'assistant', texto: corpo.resposta },
          ].slice(-4);
        }
      } catch (erro) {
        mensagem('Ajudante', 'Sem internet agora. Veja se a resposta está nas perguntas comuns.');
      } finally {
        enviar.disabled = false;
      }
    });
  }());
}());
