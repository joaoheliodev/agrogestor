/// Tela do trabalhador no celular (`/`).
///
/// Só a estrutura: o visual está em `estilo_campo.dart` e o comportamento em
/// `script_celular.dart`. Os `id` são usados pelo script; as `class` só pelo
/// estilo, então dá para trocar classes e estilo sem quebrar nada.
///
/// Regras da fazenda que a tela segue:
/// - a Área contém os Talhões: escolhe a área e só os talhões dela aparecem;
/// - uma aplicação pode ter mais de um equipamento e mais de uma pessoa;
/// - toda lista tem "Outro" com campo de texto, para o que ainda não foi
///   cadastrado. O administrador vê marcado e resolve na aprovação.
const paginaCelular = r'''<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Anotar serviço — SystemAgro</title>
<link rel="stylesheet" href="campo.css">
<script src="celular.js" defer></script>
</head>
<body class="campo">

<header class="topo">
  <div class="topo__barra">
    <div class="topo__marca">
      <span class="topo__sistema">SystemAgro</span>
      <h1 class="topo__titulo">Anotar serviço</h1>
    </div>
    <div class="topo__direita">
      <span class="topo__sinal topo__sinal--online" id="status-sinal">Com sinal</span>
      <p class="topo__usuario" id="nome-usuario" hidden></p>
    </div>
  </div>
  <div class="aviso aviso--fila" id="aviso-fila" hidden>
    <span class="aviso__texto"><strong id="qtd-fila">0</strong> guardado(s) no celular, falta enviar</span>
    <button type="button" class="botao botao--secundario aviso__acao" id="enviar-agora">Enviar agora</button>
  </div>
  <div class="aviso aviso--offline" id="aviso-offline" hidden>
    <span class="aviso__texto">Sem sinal. O que você anotar fica guardado no celular.</span>
  </div>
</header>

<main class="conteudo">
<p class="mensagem" id="mensagem" role="status" aria-live="polite" hidden></p>

<!-- 1. Entrar -->
<section class="tela" id="tela-entrar" hidden>
  <div class="tela__cabecalho">
    <h2 class="tela__titulo">Quem é você?</h2>
    <p class="tela__subtitulo">Toque no seu nome para entrar com o PIN.</p>
  </div>
  <div class="lista-botoes" id="lista-pessoas"></div>
  <button type="button" class="botao botao--secundario" id="tentar-de-novo" hidden>Tentar de novo</button>
  <form class="formulario painel-bloco" id="form-pin" hidden>
    <p class="formulario__ajuda">Olá, <strong id="pessoa-escolhida"></strong>. Digite seu PIN.</p>
    <label class="campo-form">
      <span class="campo-form__rotulo">PIN (6 números)</span>
      <span class="entrada-com-botao">
        <input class="campo-form__entrada campo-form__entrada--mono" id="pin" type="password" inputmode="numeric" pattern="[0-9]*" autocomplete="current-password" maxlength="6" required>
        <button type="button" class="botao botao--secundario botao--revelar" id="mostrar-pin" aria-controls="pin" aria-pressed="false">Mostrar</button>
      </span>
    </label>
    <button type="submit" class="botao botao--principal" id="botao-entrar">Entrar</button>
    <button type="button" class="botao botao--secundario" id="trocar-pessoa">Não sou eu</button>
  </form>
</section>

<!-- 2. Nova anotação -->
<section class="tela" id="tela-nova" hidden>
  <div class="tela__cabecalho">
    <h2 class="tela__titulo">Anotar serviço</h2>
    <p class="tela__subtitulo">Escolha o que você fez primeiro. Os campos abaixo se ajustam ao serviço.</p>
  </div>
  <div class="pos-envio" id="pos-envio" hidden>
    <p class="pos-envio__texto" id="pos-envio-texto"></p>
    <button type="button" class="botao botao--secundario" id="lancar-outro-talhao">Lançar o mesmo serviço em outro talhão</button>
  </div>
  <p class="aviso-rascunho" id="aviso-rascunho" hidden>
    Continuando o que você começou a anotar.
    <button type="button" class="botao botao--secundario botao--compacto" id="limpar-rascunho">Começar do zero</button>
  </p>
  <form class="formulario" id="form-aplicacao" novalidate>
    <p class="progresso-form" id="progresso-form" aria-live="polite"></p>
    <div class="placa-talhao" id="placa-formulario" aria-live="polite">
      <span class="placa-talhao__etiqueta">Placa do serviço</span>
      <strong class="placa-talhao__titulo" id="placa-form-servico">Anotar serviço</strong>
      <span class="placa-talhao__local" id="placa-form-local">Escolha o serviço e o talhão</span>
    </div>
    <div class="painel-bloco">
      <div class="campo-form" id="bloco-data">
        <label class="campo-form__rotulo" for="data">Dia do serviço</label>
        <input class="campo-form__entrada campo-form__entrada--mono" id="data" type="date" required>
        <div class="atalhos-data">
          <button type="button" class="botao botao--secundario botao--compacto" id="data-hoje">Hoje</button>
          <button type="button" class="botao botao--secundario botao--compacto" id="data-ontem">Ontem</button>
        </div>
      </div>
    </div>

    <fieldset class="grupo" id="bloco-trabalho">
      <legend class="grupo__titulo" data-titulo-base="O que você fez?">1. O que você fez?</legend>
      <div class="servicos-categorias" id="lista-servicos"></div>
      <label class="campo-form campo-operacao-lista">
        <span class="campo-form__rotulo">Ou escolha na lista</span>
        <select class="campo-form__entrada" id="operacao"></select>
      </label>
      <div class="campo-outro campo-outro--bloco" id="campo-operacao-outro" hidden>
        <label class="campo-form">
          <span class="campo-form__rotulo">Qual serviço?</span>
          <input class="campo-form__entrada" id="operacao-outro" type="text" maxlength="120" placeholder="Escreva o serviço feito">
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">Medida da produção (opcional)</span>
          <select class="campo-form__entrada" id="unidade-producao-outro"></select>
        </label>
      </div>
    </fieldset>

    <fieldset class="grupo" id="bloco-onde">
      <legend class="grupo__titulo" data-titulo-base="Onde">2. Onde</legend>
      <label class="campo-form">
        <span class="campo-form__rotulo">Área da fazenda</span>
        <select class="campo-form__entrada" id="area"></select>
      </label>
      <label class="campo-form campo-outro" id="campo-area-outro" hidden>
        <span class="campo-form__rotulo">Nome da área</span>
        <input class="campo-form__entrada" id="area-outro" type="text" maxlength="120" placeholder="Escreva o nome da área">
      </label>
      <div class="talhoes-cabecalho" id="cabecalho-talhoes" hidden>
        <span class="campo-form__rotulo">Talhões desta área (marque um ou mais)</span>
        <button type="button" class="botao botao--secundario botao--compacto" id="marcar-area" hidden>Marcar todos</button>
      </div>
      <div class="lista-marcar" id="lista-talhoes"></div>
      <label class="campo-form campo-outro" id="campo-talhao-outro" hidden>
        <span class="campo-form__rotulo">Nome do talhão</span>
        <input class="campo-form__entrada" id="talhao-outro" type="text" maxlength="120" placeholder="Escreva o nome do talhão">
      </label>
      <p class="resumo-selecao" id="resumo-talhoes" hidden></p>
    </fieldset>

    <fieldset class="grupo" id="bloco-pessoas">
      <legend class="grupo__titulo" id="titulo-pessoas" data-titulo-base="Quem trabalhou">3. Quem trabalhou</legend>
      <span class="campo-form__rotulo" id="dica-pessoas">Marque todos que trabalharam</span>
      <p class="aviso-multi-talhao" id="aviso-multi-talhao" hidden>Para anotar quanto cada um fez, marque um talhão só.</p>
      <div class="lista-marcar" id="lista-pessoas-aplicaram"></div>
      <div class="lista-outras-pessoas" id="lista-outras-pessoas"></div>
      <button type="button" class="botao botao--secundario" id="mais-outra-pessoa">+ Outra pessoa (não está na lista)</button>
      <label class="campo-form campo-outro" id="campo-pessoa-outro" hidden>
        <span class="campo-form__rotulo">Nome de quem mais trabalhou</span>
        <input class="campo-form__entrada" id="pessoa-outro" type="text" maxlength="120" placeholder="Ex.: Fulano da diária">
      </label>
      <p class="total-turma" id="total-turma" hidden aria-live="polite"></p>
    </fieldset>

    <fieldset class="grupo" id="bloco-produtos" hidden>
      <legend class="grupo__titulo" data-titulo-base="Produto e quanto gastou">Produto e quanto gastou</legend>
      <p class="campo-form__dica" id="dica-produtos-opcional" hidden>Opcional para "Outro serviço": preencha só se usou produto.</p>
      <div id="lista-produtos"></div>
      <button type="button" class="botao botao--secundario" id="mais-produto">+ Mais um produto</button>
    </fieldset>

    <fieldset class="grupo" id="bloco-equipamentos" hidden>
      <legend class="grupo__titulo" data-titulo-base="Equipamentos usados">Equipamentos usados</legend>
      <div id="conteudo-equipamentos">
        <span class="campo-form__rotulo">Marque um ou mais</span>
        <div class="lista-marcar" id="lista-aplicadores"></div>
        <label class="campo-form campo-outro" id="campo-aplicador-outro" hidden>
          <span class="campo-form__rotulo">Qual equipamento?</span>
          <input class="campo-form__entrada" id="aplicador-outro" type="text" maxlength="120" placeholder="Ex.: bomba emprestada do vizinho">
        </label>
      </div>
      <details class="equip-opcional" id="detalhes-equipamentos" hidden>
        <summary class="equip-opcional__resumo" id="resumo-equipamentos">Usou equipamento? (opcional)</summary>
        <div class="equip-opcional__corpo" id="conteudo-equipamentos-opcional"></div>
      </details>
    </fieldset>

    <fieldset class="grupo" id="bloco-detalhes">
      <legend class="grupo__titulo" data-titulo-base="Mais detalhes (opcional)">Mais detalhes (opcional)</legend>
      <label class="campo-form" id="bloco-tanques">
        <span class="campo-form__rotulo">Quantas bombas ou tanques</span>
        <input class="campo-form__entrada campo-form__entrada--mono" id="tanques" type="text" inputmode="decimal" placeholder="Ex.: 2">
      </label>

      <label class="campo-form" id="bloco-choveu">
        <span class="campo-form__rotulo">Choveu depois de aplicar?</span>
        <select class="campo-form__entrada" id="choveu">
          <option value="nao">Não</option>
          <option value="sim">Sim</option>
        </select>
      </label>

      <label class="campo-form" id="campo-horas" hidden>
        <span class="campo-form__rotulo">Quantas horas depois choveu?</span>
        <input class="campo-form__entrada campo-form__entrada--mono" id="horas-chuva" type="text" inputmode="decimal" placeholder="Ex.: 2,5">
      </label>
      <p class="aviso-chuva" id="dica-chuva" hidden></p>

      <label class="campo-form">
        <span class="campo-form__rotulo">Observação</span>
        <textarea class="campo-form__entrada" id="observacao" maxlength="255" rows="2" placeholder="Algo importante para o administrador"></textarea>
      </label>
    </fieldset>

    <button type="submit" class="botao botao--principal">Conferir antes de enviar</button>
  </form>
</section>

<!-- 3. Conferir -->
<section class="tela" id="tela-conferir" hidden>
  <div class="tela__cabecalho">
    <h2 class="tela__titulo">Confira antes de enviar</h2>
    <p class="tela__subtitulo">Se algo estiver errado, toque em "Voltar e corrigir". Nada foi enviado ainda.</p>
  </div>
  <ul class="lista-avisos" id="avisos-conferir" hidden></ul>
  <div class="placa-talhao" id="placa-conferir">
    <span class="placa-talhao__etiqueta">Conferência do lançamento</span>
    <strong class="placa-talhao__titulo" id="placa-conferir-servico"></strong>
    <span class="placa-talhao__local" id="placa-conferir-local"></span>
  </div>
  <div class="painel-bloco bloco-producao-conferir" id="bloco-producao-conferir" hidden>
    <h3 class="ajuda-bloco__titulo">Produção da turma</h3>
    <div class="tabela-scroll">
      <table class="tabela tabela--compacta" id="tabela-conferir-producao">
        <thead>
          <tr>
            <th>Pessoa</th>
            <th>Quantidade</th>
          </tr>
        </thead>
        <tbody id="corpo-conferir-producao"></tbody>
        <tfoot id="rodape-conferir-producao"></tfoot>
      </table>
    </div>
  </div>
  <dl class="painel-bloco resumo-conferir" id="resumo-conferir"></dl>
  <div class="botoes-conferir">
    <button type="button" class="botao botao--principal" id="confirmar-envio">Está certo, enviar</button>
    <button type="button" class="botao botao--secundario" id="voltar-corrigir">Voltar e corrigir</button>
  </div>
</section>

<!-- 4. Meus lançamentos -->
<section class="tela" id="tela-meus" hidden>
  <div class="tela__cabecalho">
    <h2 class="tela__titulo">Meus lançamentos</h2>
    <p class="tela__subtitulo">Acompanhe o que já foi enviado e o que ainda está no celular.</p>
  </div>
  <div class="filtros-meus" id="filtros-meus" role="group" hidden aria-label="Filtrar meus lançamentos"></div>
  <ul class="lista-lancamentos" id="lista-meus"></ul>
</section>

<!-- 5. Ajuda do trabalhador -->
<section class="tela" id="tela-ajuda" hidden>
  <div class="tela__cabecalho">
    <h2 class="tela__titulo">Ajuda</h2>
    <p class="tela__subtitulo">Tire dúvidas rápidas sobre como anotar no celular. Funciona até sem sinal nas perguntas abaixo.</p>
  </div>
  <div class="painel-bloco ajuda-bloco">
    <h3 class="ajuda-bloco__titulo">Perguntas rápidas</h3>
    <div class="ajuda-faq" id="ajuda-faq"></div>
  </div>
  <div class="painel-bloco ajuda-bloco">
    <h3 class="ajuda-bloco__titulo">Perguntar ao ajudante</h3>
    <p class="ajuda-bloco__dica" id="ajuda-status">Quando houver sinal, escreva sua dúvida sobre o uso do app. Para dose ou produto, fale com o agrônomo ou administrador.</p>
    <div class="ajuda-conversa" id="ajuda-conversa" aria-live="polite"></div>
    <form class="formulario ajuda-form" id="form-ajuda">
      <label class="campo-form">
        <span class="campo-form__rotulo">Sua dúvida</span>
        <textarea class="campo-form__entrada" id="ajuda-pergunta" maxlength="500" rows="2" placeholder="Ex.: Como anoto dois produtos na mesma aplicação?"></textarea>
      </label>
      <div class="ajuda-acoes">
        <button type="submit" class="botao botao--principal" id="ajuda-enviar">Perguntar</button>
        <button type="button" class="botao botao--secundario" id="ajuda-limpar">Limpar conversa</button>
      </div>
    </form>
  </div>
</section>

<template id="modelo-produto">
  <div class="produto">
    <label class="campo-form">
      <span class="campo-form__rotulo">Produto</span>
      <select class="campo-form__entrada produto__insumo"></select>
    </label>
    <label class="campo-form produto__outro campo-outro" hidden>
      <span class="campo-form__rotulo">Nome do produto</span>
      <input class="campo-form__entrada produto__nome-outro" type="text" maxlength="80" placeholder="Escreva o nome do produto">
    </label>
    <div class="produto__quantidade">
      <label class="campo-form">
        <span class="campo-form__rotulo">Quanto gastou no total</span>
        <input class="campo-form__entrada campo-form__entrada--mono produto__qtd" type="text" inputmode="decimal" placeholder="Ex.: 1,5">
      </label>
      <label class="campo-form">
        <span class="campo-form__rotulo">Medida</span>
        <select class="campo-form__entrada produto__unidade"></select>
      </label>
    </div>
    <p class="produto__dica-dose" hidden></p>
    <button type="button" class="botao botao--perigo produto__remover">Tirar este produto</button>
  </div>
</template>
</main>

<nav class="menu-baixo" id="menu" hidden aria-label="Navegação do trabalhador">
  <button type="button" class="botao botao--menu" data-tela="tela-nova"><svg class="icone-tabler" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 5l0 14"/><path d="M5 12l14 0"/></svg><span class="botao--menu__rotulo">Nova</span></button>
  <button type="button" class="botao botao--menu" data-tela="tela-meus"><svg class="icone-tabler" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 6l11 0"/><path d="M9 12l11 0"/><path d="M9 18l11 0"/><path d="M5 6l0 .01"/><path d="M5 12l0 .01"/><path d="M5 18l0 .01"/></svg><span class="botao--menu__rotulo">Meus</span></button>
  <button type="button" class="botao botao--menu" data-tela="tela-ajuda"><svg class="icone-tabler" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 12m-9 0a9 9 0 1 0 18 0a9 9 0 1 0 -18 0"/><path d="M12 17l0 .01"/><path d="M12 13.5a1.5 1.5 0 0 1 1 -1.5a2.6 2.6 0 1 0 -3 -4"/></svg><span class="botao--menu__rotulo">Ajuda</span></button>
  <button type="button" class="botao botao--menu" id="sair"><svg class="icone-tabler" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14 8v-2a2 2 0 0 0 -2 -2h-7a2 2 0 0 0 -2 2v12a2 2 0 0 0 2 2h7a2 2 0 0 0 2 -2v-2"/><path d="M9 12h12l-3 -3"/><path d="M18 15l3 -3"/></svg><span class="botao--menu__rotulo">Sair</span></button>
</nav>
</body>
</html>
''';
