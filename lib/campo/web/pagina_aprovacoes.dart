/// Tela de aprovações do administrador (`/aprovacoes`).
///
/// Só a estrutura: o visual está em `estilo_campo.dart` e o comportamento em
/// `script_aprovacoes.dart`. Os `id` são usados pelo script; as `class` só
/// pelo estilo.
const paginaAprovacoes = r'''<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Aprovações do campo — SystemAgro</title>
<link rel="stylesheet" href="campo.css">
<script src="aprovacoes.js" defer></script>
</head>
<body class="campo campo--admin">

<header class="topo">
  <div class="topo__barra">
    <div class="topo__marca">
      <span class="topo__sistema">SystemAgro · Administração</span>
      <h1 class="topo__titulo">Aprovações e cadastros do campo</h1>
    </div>
    <div class="topo__acoes">
      <p class="topo__usuario" id="nome-usuario" hidden></p>
      <button type="button" class="botao botao--secundario botao--topo" id="sair" hidden>Sair</button>
    </div>
  </div>
</header>

<main class="conteudo">
<p class="mensagem" id="mensagem" role="status" hidden></p>

<nav class="abas-admin" id="menu-admin" hidden aria-label="Seções da administração">
  <button type="button" class="aba-admin aba-admin--ativa" id="aba-fila" data-aba="tela-fila">Fila de aprovações</button>
  <button type="button" class="aba-admin" id="aba-cadastros" data-aba="tela-cadastros">Cadastros do trabalhador</button>
  <button type="button" class="aba-admin" id="aba-ajuda" data-aba="tela-ajuda">Ajuda</button>
</nav>

<section class="tela" id="tela-entrar" hidden>
  <div class="painel-bloco painel-bloco--estreito">
    <div class="tela__cabecalho">
      <h2 class="tela__titulo">Entrar como administrador</h2>
      <p class="tela__subtitulo">Confira, corrija e aprove os lançamentos enviados do campo.</p>
    </div>
    <form class="formulario" id="form-entrar">
      <label class="campo-form">
        <span class="campo-form__rotulo">Administrador</span>
        <select class="campo-form__entrada" id="admin" required></select>
      </label>
      <label class="campo-form">
        <span class="campo-form__rotulo">Senha</span>
        <span class="entrada-com-botao">
          <input class="campo-form__entrada" id="senha" type="password" autocomplete="current-password" required>
          <button type="button" class="botao botao--secundario botao--revelar" id="mostrar-senha" aria-controls="senha" aria-pressed="false">Mostrar</button>
        </span>
      </label>
      <button type="submit" class="botao botao--principal">Entrar</button>
    </form>
  </div>
</section>

<section class="tela" id="tela-fila" hidden>
  <div class="barra barra-fila">
    <label class="campo-form barra-fila__filtro">
      <span class="campo-form__rotulo">Mostrar lançamentos</span>
      <select class="campo-form__entrada" id="filtro">
        <option value="pendente">Pendentes</option>
        <option value="aprovado">Aprovados</option>
        <option value="recusado">Recusados</option>
        <option value="todos">Todos</option>
      </select>
    </label>
    <label class="campo-form barra-fila__busca">
      <span class="campo-form__rotulo">Buscar na fila</span>
      <input class="campo-form__entrada" id="busca-fila" type="search" placeholder="Filtrar por nome, área, talhão ou produto...">
    </label>
    <div class="barra-fila__acoes">
      <button type="button" class="botao botao--secundario" id="atualizar">Atualizar fila</button>
    </div>
  </div>
  <div class="fila-meta">
    <p class="resumo-fila" id="resumo-fila"></p>
  </div>
  <div class="filtros-categoria" id="filtros-categoria" role="group" aria-label="Filtrar por categoria de serviço" hidden></div>
  <p class="aviso aviso--alerta" id="alertas" hidden></p>
  <div class="lista-cartoes" id="lista"></div>
</section>

<section class="tela" id="tela-cadastros" hidden>
  <div class="tela__cabecalho">
    <h2 class="tela__titulo">Cadastros do sistema do trabalhador</h2>
    <p class="tela__subtitulo">Cadastre áreas, talhões, equipamentos, trabalhos, produtos e trabalhadores. Tudo passa a aparecer no celular do trabalhador e na fila de aprovações.</p>
  </div>

  <div class="grade-cadastros">
    <article class="painel-bloco cartao-cadastro">
      <div class="cartao-cadastro__topo">
        <h3 class="cartao__titulo">1. Áreas da fazenda</h3>
        <span class="etiqueta" id="qtd-cad-areas">0</span>
      </div>
      <form class="formulario" id="form-cad-area">
        <label class="campo-form">
          <span class="campo-form__rotulo">Nome da área</span>
          <input class="campo-form__entrada" id="cad-area-nome" type="text" maxlength="100" placeholder="Ex.: Sede, Bela Vista" required>
        </label>
        <button type="submit" class="botao botao--principal">Cadastrar área</button>
      </form>
      <ul class="lista-itens-cadastro" id="lista-cad-areas"></ul>
    </article>

    <article class="painel-bloco cartao-cadastro">
      <div class="cartao-cadastro__topo">
        <h3 class="cartao__titulo">2. Talhões (por área)</h3>
        <span class="etiqueta" id="qtd-cad-talhoes">0</span>
      </div>
      <form class="formulario" id="form-cad-talhao">
        <label class="campo-form">
          <span class="campo-form__rotulo">Área</span>
          <select class="campo-form__entrada" id="cad-talhao-area" required></select>
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">Nome do talhão</span>
          <input class="campo-form__entrada" id="cad-talhao-nome" type="text" maxlength="100" placeholder="Ex.: Encosta 1" required>
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">Tamanho em hectares (ha)</span>
          <input class="campo-form__entrada campo-form__entrada--mono" id="cad-talhao-hectares" type="text" inputmode="decimal" placeholder="Ex.: 4,2" required>
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">Quantas plantas / pés (opcional)</span>
          <input class="campo-form__entrada campo-form__entrada--mono" id="cad-talhao-plantas" type="text" inputmode="numeric" placeholder="Ex.: 8400">
        </label>
        <button type="submit" class="botao botao--principal">Cadastrar talhão</button>
      </form>
      <ul class="lista-itens-cadastro" id="lista-cad-talhoes"></ul>
    </article>

    <article class="painel-bloco cartao-cadastro">
      <div class="cartao-cadastro__topo">
        <h3 class="cartao__titulo">3. Equipamentos (aplicadores)</h3>
        <span class="etiqueta" id="qtd-cad-aplicadores">0</span>
      </div>
      <form class="formulario" id="form-cad-aplicador">
        <label class="campo-form">
          <span class="campo-form__rotulo">Tipo</span>
          <select class="campo-form__entrada" id="cad-aplicador-tipo" required>
            <option value="drone">Drone</option>
            <option value="trator">Trator</option>
            <option value="bomba costal">Bomba costal</option>
          </select>
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">Modelo ou identificação</span>
          <input class="campo-form__entrada" id="cad-aplicador-modelo" type="text" maxlength="100" placeholder="Ex.: Jacto PJH, Valtra A750" required>
        </label>
        <div class="par-campos">
          <label class="campo-form">
            <span class="campo-form__rotulo">Capacidade em litros (L)</span>
            <input class="campo-form__entrada campo-form__entrada--mono" id="cad-aplicador-litros" type="text" inputmode="decimal" placeholder="Ex.: 20">
          </label>
          <label class="campo-form">
            <span class="campo-form__rotulo">Capacidade em quilos (kg)</span>
            <input class="campo-form__entrada campo-form__entrada--mono" id="cad-aplicador-kg" type="text" inputmode="decimal" placeholder="Ex.: 20">
          </label>
        </div>
        <p class="campo-form__dica">As duas capacidades são opcionais: preencha a que souber.</p>
        <button type="submit" class="botao botao--principal">Cadastrar equipamento</button>
      </form>
      <ul class="lista-itens-cadastro" id="lista-cad-aplicadores"></ul>
    </article>

    <article class="painel-bloco cartao-cadastro">
      <div class="cartao-cadastro__topo">
        <h3 class="cartao__titulo">4. Trabalhos (operações)</h3>
        <span class="etiqueta" id="qtd-cad-operacoes">0</span>
      </div>
      <form class="formulario" id="form-cad-operacao">
        <label class="campo-form">
          <span class="campo-form__rotulo">Nome do trabalho</span>
          <input class="campo-form__entrada" id="cad-operacao-nome" type="text" maxlength="100" placeholder="Ex.: Desbrota, Pulverização" required>
        </label>
        <div class="par-campos">
          <label class="campo-form">
            <span class="campo-form__rotulo">Categoria</span>
            <select class="campo-form__entrada" id="cad-operacao-categoria"></select>
          </label>
          <label class="campo-form">
            <span class="campo-form__rotulo">Usa produto?</span>
            <select class="campo-form__entrada" id="cad-operacao-usa-insumo">
              <option value="sim">Sim (aplicação)</option>
              <option value="nao">Não (serviço)</option>
            </select>
          </label>
        </div>
        <div class="par-campos">
          <label class="campo-form">
            <span class="campo-form__rotulo">Equipamento</span>
            <select class="campo-form__entrada" id="cad-operacao-equipamento">
              <option value="obrigatorio">Obrigatório</option>
              <option value="opcional">Opcional</option>
              <option value="nao">Não usa</option>
            </select>
          </label>
          <label class="campo-form">
            <span class="campo-form__rotulo">Medida da produção (opcional)</span>
            <select class="campo-form__entrada" id="cad-operacao-unidade"></select>
          </label>
        </div>
        <button type="submit" class="botao botao--principal">Cadastrar trabalho</button>
      </form>
      <ul class="lista-itens-cadastro" id="lista-cad-operacoes"></ul>
    </article>

    <article class="painel-bloco cartao-cadastro">
      <div class="cartao-cadastro__topo">
        <h3 class="cartao__titulo">5. Produtos (insumos)</h3>
        <span class="etiqueta" id="qtd-cad-insumos">0</span>
      </div>
      <form class="formulario" id="form-cad-insumo">
        <label class="campo-form">
          <span class="campo-form__rotulo">Nome do produto</span>
          <input class="campo-form__entrada" id="cad-insumo-nome" type="text" maxlength="150" placeholder="Ex.: Priori Xtra" required>
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">Tipo</span>
          <input class="campo-form__entrada" id="cad-insumo-tipo" type="text" maxlength="80" list="tipos-insumo" placeholder="Ex.: Fungicida, Herbicida, Fertilizante" required>
          <datalist id="tipos-insumo">
            <option value="Fungicida"></option>
            <option value="Herbicida"></option>
            <option value="Inseticida"></option>
            <option value="Fertilizante"></option>
            <option value="Adjuvante"></option>
            <option value="Biológico"></option>
          </datalist>
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">Marca (opcional)</span>
          <input class="campo-form__entrada" id="cad-insumo-marca" type="text" maxlength="100" placeholder="Ex.: Syngenta">
        </label>
        <button type="submit" class="botao botao--principal">Cadastrar produto</button>
      </form>
      <ul class="lista-itens-cadastro" id="lista-cad-insumos"></ul>
    </article>

    <article class="painel-bloco cartao-cadastro">
      <div class="cartao-cadastro__topo">
        <h3 class="cartao__titulo">6. Trabalhadores do celular</h3>
        <span class="etiqueta" id="qtd-cad-trabalhadores">0</span>
      </div>
      <form class="formulario" id="form-cad-trabalhador">
        <label class="campo-form">
          <span class="campo-form__rotulo">Nome do trabalhador</span>
          <input class="campo-form__entrada" id="cad-trab-nome" type="text" maxlength="80" placeholder="Ex.: João da Roça" required>
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">PIN de acesso (6 números)</span>
          <input class="campo-form__entrada campo-form__entrada--mono" id="cad-trab-pin" type="text" inputmode="numeric" pattern="[0-9]{6}" minlength="6" maxlength="6" placeholder="Ex.: 258014" required>
        </label>
        <button type="submit" class="botao botao--principal">Cadastrar trabalhador</button>
      </form>
      <ul class="lista-itens-cadastro" id="lista-cad-trabalhadores"></ul>
      <form class="formulario" id="form-trocar-pin">
        <p class="formulario__ajuda">Esqueceu o PIN ou ficou travado? Dê um PIN novo (desbloqueia e desconecta os celulares dele).</p>
        <label class="campo-form">
          <span class="campo-form__rotulo">Trabalhador</span>
          <select class="campo-form__entrada" id="trocar-pin-usuario" required></select>
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">PIN novo (6 números)</span>
          <input class="campo-form__entrada campo-form__entrada--mono" id="trocar-pin-novo" type="text" inputmode="numeric" pattern="[0-9]{6}" minlength="6" maxlength="6" required>
        </label>
        <button type="submit" class="botao botao--secundario">Trocar PIN</button>
      </form>
    </article>
  </div>
</section>

<section class="tela" id="tela-ajuda" hidden>
  <div class="tela__cabecalho">
    <h2 class="tela__titulo">Ajuda do administrador</h2>
    <p class="tela__subtitulo">Guia rápido exclusivo da administração (aprovações, cadastros, PINs e painel do escritório).</p>
  </div>
  <div class="painel-bloco ajuda-bloco">
    <h3 class="ajuda-bloco__titulo">Perguntas rápidas</h3>
    <div class="ajuda-faq" id="admin-ajuda-faq"></div>
  </div>
  <div class="painel-bloco ajuda-bloco">
    <h3 class="ajuda-bloco__titulo">Perguntar ao ajudante do administrador</h3>
    <p class="ajuda-bloco__dica" id="admin-ajuda-status">Usa somente o manual da administração. Nunca envie senhas, PINs reais ou salários.</p>
    <div class="ajuda-conversa" id="admin-ajuda-conversa" aria-live="polite"></div>
    <form class="formulario ajuda-form" id="form-admin-ajuda">
      <label class="campo-form">
        <span class="campo-form__rotulo">Sua dúvida</span>
        <textarea class="campo-form__entrada" id="admin-ajuda-pergunta" maxlength="500" rows="2" placeholder="Ex.: Como resolvo um item em amarelo fora do cadastro?"></textarea>
      </label>
      <div class="ajuda-acoes">
        <button type="submit" class="botao botao--principal" id="admin-ajuda-enviar">Perguntar</button>
        <button type="button" class="botao botao--secundario" id="admin-ajuda-limpar">Limpar conversa</button>
      </div>
    </form>
  </div>
</section>

<template id="modelo-cartao">
  <article class="cartao">
    <header class="cartao__topo placa-talhao">
      <div class="cartao__placa-textos">
        <h3 class="cartao__titulo"></h3>
        <span class="cartao__placa-local"></span>
      </div>
      <div class="cartao__topo-tags">
        <span class="etiqueta cartao__situacao"></span>
      </div>
    </header>
    <dl class="cartao__dados"></dl>
    <div class="cartao__atalhos" hidden></div>
    <form class="formulario cartao__decisao" hidden>
      <fieldset class="grupo">
        <legend class="grupo__titulo">Área e talhões confirmados</legend>
        <div class="cartao__talhoes"></div>
        <div class="cartao__outro-talhao"></div>
      </fieldset>
      <fieldset class="grupo">
        <legend class="grupo__titulo">Trabalho confirmado</legend>
        <select class="campo-form__entrada cartao__operacao"></select>
        <div class="cartao__outro-operacao"></div>
      </fieldset>
      <fieldset class="grupo cartao__grupo-pessoas" hidden>
        <legend class="grupo__titulo cartao__titulo-pessoas">Equipe e produção</legend>
        <p class="cartao__aviso-producao" hidden></p>
        <div class="tabela-scroll">
          <table class="tabela tabela--compacta cartao__tabela-pessoas">
            <thead>
              <tr>
                <th>Pessoa</th>
                <th class="cartao__col-qtd">Quantidade</th>
                <th class="cartao__col-med">Medida</th>
              </tr>
            </thead>
            <tbody class="cartao__pessoas"></tbody>
            <tfoot class="cartao__pessoas-rodape"></tfoot>
          </table>
        </div>
      </fieldset>
      <fieldset class="grupo cartao__grupo-equipamentos">
        <legend class="grupo__titulo">Equipamentos confirmados (um ou mais)</legend>
        <div class="cartao__aplicadores"></div>
        <div class="cartao__outro-aplicador"></div>
      </fieldset>
      <fieldset class="grupo cartao__grupo-produtos">
        <legend class="grupo__titulo">Produtos e doses calculadas</legend>
        <div class="tabela-scroll">
          <table class="tabela">
            <thead>
              <tr>
                <th>Produto</th>
                <th>Gasto</th>
                <th>Medida</th>
                <th>Dose aplicada</th>
                <th>Dose pedida (opcional)</th>
              </tr>
            </thead>
            <tbody class="cartao__produtos"></tbody>
          </table>
        </div>
      </fieldset>
      <div class="decisao-grid">
        <div class="decisao-bloco decisao-bloco--aprovar">
          <label class="campo-form cartao__bloco-taxa">
            <span class="campo-form__rotulo">Calda por hectare (L/ha)</span>
            <input class="campo-form__entrada campo-form__entrada--mono cartao__taxa" type="text" inputmode="decimal" required>
          </label>
          <p class="confirmar-fora-do-comum cartao__fora-do-comum" hidden></p>
          <button type="submit" class="botao botao--principal cartao__aprovar">Aprovar lançamento</button>
        </div>
        <div class="decisao-bloco decisao-bloco--recusar">
          <label class="campo-form">
            <span class="campo-form__rotulo">Motivo para recusar</span>
            <input class="campo-form__entrada cartao__motivo" type="text" maxlength="255" placeholder="Explique para o trabalhador ver no celular">
          </label>
          <div class="motivos-rapidos" role="group" aria-label="Motivos rápidos para recusar"></div>
          <button type="button" class="botao botao--perigo cartao__recusar">Recusar lançamento</button>
        </div>
      </div>
    </form>
  </article>
</template>
</main>
</body>
</html>
''';
