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
    caixas[0].form.addEventListener('change', rotulo);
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
    const aberto = () => menu.classList.contains('cc-menu--aberto');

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
      if (aberto()) ($('[aria-current="page"]', menu) || $('a', menu)).focus();
    });
    $('#btn-fechar-menu').addEventListener('click', fecharEVoltar);
    fundo.addEventListener('click', fecharEVoltar);
    menu.addEventListener('click', (e) => {
      if (e.target.closest('a')) mostrar(false);
    });
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') fecharEVoltar();
    });
    matchMedia('(min-width: 64rem)').addEventListener('change', (e) => {
      if (e.matches) mostrar(false);
    });

    // Em tela baixa o menu rola: a tela atual aparece sem precisar procurar.
    const atual = $('[aria-current="page"]', menu);
    const rolagem = $('.cc-menu__rolagem', menu);
    if (atual && atual.offsetTop + atual.offsetHeight > rolagem.clientHeight) {
      rolagem.scrollTop = atual.offsetTop - rolagem.clientHeight / 2;
    }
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
      && !['hidden', 'password', 'file', 'submit', 'button'].includes(c.type));
    const qual = (form) => [
      form.getAttribute('action'),
      ...$$('input[type="hidden"]:not([data-total-visto])', form)
        .map((c) => `${c.name}=${c.value}`),
    ].join('|');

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
        const dentro = form.closest('details') || $('details', form);
        if (dentro) dentro.open = true;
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
    botoes.forEach((botao) => botao.addEventListener('click', () => {
      soAlerta = botao.dataset.filtroEstoque === 'alerta';
      botoes.forEach((b) => b.setAttribute('aria-pressed', String(b === botao)));
      filtrar();
    }));
  });

  $$('[data-marcar-todos]').forEach((lista) => {
    const caixas = $$('input[type="checkbox"]:not(:disabled)', lista);
    if (caixas.length > 1) lista.before(botaoMarcarTodos(caixas, 'Marcar todos'));

    // Quem está marcado, contando quem a busca escondeu.
    const resumo = $('[data-marcados]', lista.closest('form'));
    if (!resumo) return;
    const dizer = () => {
      const nomes = caixas.filter((c) => c.checked).map((c) => c.labels[0].textContent.trim());
      resumo.hidden = nomes.length === 0;
      resumo.textContent = `${resumo.dataset.marcados} ${nomes.length > 8 ? contar(nomes.length, 'pessoa', 'pessoas') : nomes.join(', ')}.`;
    };
    resumo.closest('form').addEventListener('change', dizer);
    dizer();
  });

  $$('[data-imprimir-pagina]').forEach((botao) => {
    botao.addEventListener('click', () => print());
  });

  // -------------------------------------------------------- Nova aplicação

  // Área -> talhão: escolhe a área e só os talhões dela aparecem; trocar de
  // área desmarca os da anterior.
  (function () {
    const filtro = $('[data-filtra-talhoes]');
    if (!filtro) return;
    const resumo = $('#resumo_talhoes_aplicar');
    const grupos = $$('[data-area-group]');

    function resumir() {
      const marcados = $$('input[name="talhao_ids"]:checked');
      resumo.hidden = marcados.length === 0;
      const ha = marcados.reduce((soma, c) => soma + Number(c.dataset.talhaoHa), 0);
      const nomes = marcados.map((c) => c.dataset.talhaoNome.split(' / ').pop());
      resumo.textContent = `${contar(marcados.length, 'talhão', 'talhões')}, ${numero(ha)} ha: ${nomes.join(', ')}`;
    }

    function filtrar() {
      for (const grupo of grupos) {
        grupo.hidden = grupo.dataset.areaGroup !== filtro.value;
        if (grupo.hidden) $$('input', grupo).forEach((c) => { c.checked = false; });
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
      const cabe = capacidade(atributo);
      if (!cabe) return null;
      return ['Viagens', `${Math.ceil(quantidade / cabe)} de ${numero(cabe, 1)} ${medida}`];
    }

    function calcular() {
      const positivo = (nome) => lerNumeroBr(form.elements[nome].value) || null;
      const ha = $$('input[name="talhao_ids"]:checked', form)
        .reduce((soma, c) => soma + Number(c.dataset.talhaoHa), 0);
      const porHa = positivo('taxa');
      const pedida = positivo('dose_prevista');
      const aplicada = positivo('dose_realizada');
      const dose = aplicada ?? pedida;
      const unidade = form.elements.unidade.value;
      const solido = unidade === 'g/ha' || unidade === 'kg/ha';
      const linhas = [];

      // Produto sólido não vai em calda: basta a área. O líquido precisa da
      // calda por hectare.
      if (ha > 0 && (solido || porHa)) {
        const calda = ha * (porHa || 0);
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
          total += q && valor ? Math.floor((q * valor + 50) / 100) : 0;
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

  // Só aparecem os campos da forma de pagamento escolhida.
  $$('[data-formas]').forEach((grupo) => {
    const { form } = $('input', grupo);
    const partes = $$('[data-so-forma]', form);
    const atualizar = () => {
      const escolhida = $('input:checked', grupo)?.value;
      partes.forEach((parte) => {
        parte.hidden = parte.dataset.soForma !== escolhida;
        $$('[data-obrigatorio]', parte).forEach((c) => { c.required = !parte.hidden; });
      });
    };
    form.addEventListener('change', atualizar);
    atualizar();
  });

  // Acerto: a conta dos dias marcados, já sem o adiantamento.
  (function () {
    const form = $('form[data-acerto]');
    if (!form) return;
    const dias = $$('input[name="dias"]', form);
    const desconto = $('#ac_desconto');
    const pagamento = $('[data-se-tem-que-pagar]', form);
    // O desconto acompanha os dias até a secretária escrever outro.
    let escreveu = desconto !== null && desconto.value !== desconto.defaultValue;

    function calcular() {
      const marcados = dias.filter((c) => c.checked);
      const soma = (campo) => marcados.reduce((t, c) => t + Number(c.dataset[campo]), 0);
      const colheita = soma('valor');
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
      const pagar = Math.max(0, colheita - menos);
      $('[data-total-visto]', form).value = colheita;
      preencherConta($('[data-conta]', form), $('[data-conta-vazia]', form), marcados.length ? [
        ['Dias', String(marcados.length)],
        ['Alqueires', numero(soma('alqueires') / 100)],
        ...(menos ? [['Colheita', reais(colheita)], ['Adiantamento', reais(-menos)]] : []),
        ['Vai pagar', reais(pagar)],
      ] : []);
      // Quando o adiantamento cobre tudo, não há forma de pagamento a escolher.
      pagamento.hidden = pagamento.disabled = marcados.length > 0 && pagar === 0;
    }

    if (desconto) desconto.addEventListener('input', () => { escreveu = true; });
    form.addEventListener('input', calcular);
    form.addEventListener('change', calcular);
    calcular();
  }());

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

  // -------------------------------------------------------- Despesas

  // O número do cheque e quem recebeu só aparecem quando a forma é cheque.
  (function () {
    const forma = $('#lp_forma');
    if (!forma) return;
    const campos = $$('[data-so-cheque]', forma.form);
    const atualizar = () => campos.forEach((c) => { c.hidden = forma.value !== 'Cheque'; });
    forma.form.addEventListener('change', atualizar);
    atualizar();
  }());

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
