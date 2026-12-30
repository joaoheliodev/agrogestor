import 'package:caderno_fazenda/painel_web/ativos_painel.dart';
import 'package:caderno_fazenda/painel_web/logo.dart';

/// Tela do funcionário no celular (`/campo/`).
///
/// Só a estrutura: o visual está em `estilo_campo.dart` (e a entrada, em
/// `assets/entrada.css`) e o comportamento em `script_celular.dart`. Os `id`
/// são usados pelo script; as `class`, quase só pelo estilo.
///
/// Regras da fazenda que a tela segue:
/// - a Área contém os Talhões: escolhe a área e só os talhões dela aparecem;
/// - uma aplicação pode ter mais de um equipamento e mais de uma pessoa;
/// - toda lista tem "Outro" com campo de texto, para o que ainda não foi
///   cadastrado. O administrador vê marcado e resolve na aprovação.
///
/// [estilo] e [script] são os endereços dos arquivos desta tela, e
/// [administrador], o do login do administrador.
String paginaCelular({
  required String estilo,
  required String script,
  required String administrador,
}) =>
    '''<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Anotar serviço | SystemAgro</title>
<link rel="icon" type="image/svg+xml" href="${enderecoDoAtivo('favicon.svg')}">
<link rel="stylesheet" href="${enderecoDoAtivo('entrada.css')}">
<link rel="stylesheet" href="$estilo">
<script src="$script" defer></script>
</head>
<body class="porta">

<header class="topo" id="topo" hidden>
  ${logoSystemAgro(classe: 'topo__logo')}
  <p class="topo__marca">SystemAgro <span class="topo__usuario" id="nome-usuario"></span></p>
  <button type="button" class="topo__sair" id="sair">Sair</button>
</header>

<main class="porta__quadro" id="conteudo">
<p class="recado recado--atencao" id="aviso-offline" role="status" hidden>Sem sinal. O que você anotar fica guardado no celular.</p>
<div class="recado recado--atencao" id="aviso-fila" hidden>
  <p id="texto-fila" role="status"></p>
  <button type="button" class="botao" id="enviar-agora" hidden>Enviar agora</button>
</div>

<section class="tela" id="tela-abrindo">
  <p class="porta__marca">${logoSystemAgro(classe: 'porta__sinal')} SystemAgro</p>
  <p>Abrindo…</p>
</section>

<!-- Entrar -->
<section class="tela" id="tela-entrar" hidden>
  <p class="porta__marca">${logoSystemAgro(classe: 'porta__sinal')} SystemAgro</p>
  <nav class="porta__quem" aria-label="Quem vai entrar">
    <a href="./" aria-current="page">Funcionário</a>
    <a href="$administrador">Administrador</a>
  </nav>
  <h1 class="porta__titulo" id="titulo-entrar">Quem é você?</h1>
  <p class="mensagem" id="mensagem" role="status" aria-live="polite" hidden></p>
  <div class="nomes" id="lista-pessoas"></div>
  <button type="button" class="porta__botao" id="tentar-de-novo" hidden>Tentar de novo</button>
  <form class="porta__formulario" id="form-pin" hidden>
    <label for="pin">Seu PIN (6 números)</label>
    <div class="com-botao">
      <input class="entrada-pin" id="pin" type="password" inputmode="numeric" pattern="[0-9]*" autocomplete="current-password" maxlength="6" required>
      <button type="button" class="botao" id="mostrar-pin" aria-controls="pin" aria-pressed="false">Mostrar</button>
    </div>
    <button type="submit" class="porta__botao" id="botao-entrar">Entrar</button>
    <button type="button" class="porta__botao porta__botao--secundario" id="trocar-pessoa">Não sou eu</button>
    <p class="porta__nota">Esqueceu o PIN? Peça um novo ao administrador.</p>
  </form>
  <div class="porta__instalar">
    <button type="button" class="porta__botao porta__botao--secundario" data-instalar hidden>Instalar neste celular</button>
    <p class="porta__nota" data-dica-iphone hidden>Para instalar no iPhone, toque em Compartilhar e depois em Adicionar à Tela de Início.</p>
  </div>
</section>

<!-- Anotar -->
<section class="tela" id="tela-nova" hidden>
  <h1 class="tela__titulo">Anotar serviço</h1>
  <div class="recado recado--ok" id="pos-envio" role="status" hidden>
    <p><strong id="pos-envio-servico"></strong> <span id="pos-envio-texto"></span></p>
    <button type="button" class="botao" id="lancar-outro-talhao">Lançar o mesmo serviço em outro talhão</button>
  </div>
  <div class="recado" id="aviso-rascunho" hidden>
    <p>Continuando o que você começou a anotar.</p>
    <button type="button" class="botao" id="limpar-rascunho">Começar do zero</button>
  </div>
  <form id="form-aplicacao" novalidate>
    <fieldset class="grupo" id="bloco-data">
      <legend class="grupo__titulo">Dia</legend>
      <div class="dia">
        <button type="button" class="botao" id="data-hoje" aria-pressed="false">Hoje</button>
        <button type="button" class="botao" id="data-ontem" aria-pressed="false">Ontem</button>
        <input class="campo-form__entrada" id="data" type="date" aria-label="Outro dia" required>
      </div>
    </fieldset>

    <fieldset class="grupo" id="bloco-trabalho">
      <legend class="grupo__titulo">O que você fez?</legend>
      <div class="escolhido" id="servico-escolhido" hidden>
        <strong id="servico-escolhido-nome"></strong>
        <button type="button" class="botao" id="trocar-servico">Trocar</button>
      </div>
      <div id="lista-servicos"></div>
      <div class="campo-outro" id="campo-operacao-outro" hidden>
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
      <legend class="grupo__titulo">Onde?</legend>
      <label class="campo-form">
        <span class="campo-form__rotulo">Área da fazenda</span>
        <select class="campo-form__entrada" id="area"></select>
      </label>
      <label class="campo-form" id="campo-area-outro" hidden>
        <span class="campo-form__rotulo">Nome da área</span>
        <input class="campo-form__entrada" id="area-outro" type="text" maxlength="120" placeholder="Escreva o nome da área">
      </label>
      <p class="dica" id="dica-areas" hidden>Foi em mais de uma área? Marque os talhões desta e depois escolha a outra.</p>
      <div class="lado-a-lado" id="cabecalho-talhoes" hidden>
        <p class="campo-form__rotulo" id="titulo-talhoes">Quais talhões?</p>
        <button type="button" class="botao" id="marcar-area" hidden>Marcar todos</button>
      </div>
      <div class="lista-marcar" id="lista-talhoes"></div>
      <label class="campo-form" id="campo-talhao-outro" hidden>
        <span class="campo-form__rotulo">Nome do talhão</span>
        <input class="campo-form__entrada" id="talhao-outro" type="text" maxlength="120" placeholder="Escreva o nome do talhão">
      </label>
      <p class="soma" id="resumo-talhoes" hidden></p>
    </fieldset>

    <fieldset class="grupo" id="bloco-pessoas">
      <legend class="grupo__titulo" id="titulo-pessoas">Quem trabalhou?</legend>
      <div class="medida" id="bloco-medida" role="group" aria-labelledby="titulo-medida" hidden>
        <p class="campo-form__rotulo" id="titulo-medida">Como você mediu?</p>
        <div class="dia">
          <button type="button" class="botao" id="medida-alqueires" aria-pressed="false">Alqueires</button>
          <button type="button" class="botao" id="medida-quilos" aria-pressed="false">Quilos da balança</button>
        </div>
        <p id="peso-do-alqueire" hidden></p>
      </div>
      <p class="dica" id="dica-pessoas"></p>
      <p class="recado" id="aviso-multi-talhao" hidden>Para anotar quanto cada um fez, marque um talhão só.</p>
      <label class="campo-form" id="campo-buscar-pessoa" hidden>
        <span class="campo-form__rotulo">Buscar pessoa</span>
        <input class="campo-form__entrada" id="buscar-pessoa" type="search" autocomplete="off" enterkeyhint="search">
      </label>
      <div class="lista-marcar" id="lista-pessoas-aplicaram"></div>
      <p class="vazio" id="ninguem-com-esse-nome" hidden>Ninguém com esse nome. Se a pessoa é nova, use "Outra pessoa, fora da lista".</p>
      <div id="lista-outras-pessoas"></div>
      <button type="button" class="botao" id="mais-outra-pessoa">Outra pessoa, fora da lista</button>
      <p class="soma" id="total-turma" hidden aria-live="polite"></p>
    </fieldset>

    <fieldset class="grupo" id="bloco-produtos" hidden>
      <legend class="grupo__titulo">Qual produto e quanto gastou?</legend>
      <p class="dica" id="dica-produtos-opcional" hidden>Preencha só se usou produto.</p>
      <label class="campo-form" id="bloco-calda">
        <span class="campo-form__rotulo">Total de calda, água mais produto (L)</span>
        <input class="campo-form__entrada campo-form__entrada--curta" id="calda" type="text" inputmode="decimal" placeholder="Ex.: 2.000">
        <span class="dica">Some todos os tanques. Deixe em branco se o produto não vai na água.</span>
      </label>
      <div id="lista-produtos"></div>
      <button type="button" class="botao" id="mais-produto">Mais um produto</button>
    </fieldset>

    <fieldset class="grupo" id="bloco-equipamentos" hidden>
      <legend class="grupo__titulo">Qual equipamento?</legend>
      <div id="conteudo-equipamentos">
        <p class="dica">Marque um ou mais.</p>
        <div class="lista-marcar" id="lista-aplicadores"></div>
        <label class="campo-form" id="campo-aplicador-outro" hidden>
          <span class="campo-form__rotulo">Nome do equipamento</span>
          <input class="campo-form__entrada" id="aplicador-outro" type="text" maxlength="120" placeholder="Ex.: bomba emprestada do vizinho">
        </label>
      </div>
      <details class="abrir" id="detalhes-equipamentos" hidden>
        <summary>Usou equipamento? (opcional)</summary>
        <div id="conteudo-equipamentos-opcional"></div>
      </details>
    </fieldset>

    <fieldset class="grupo" id="bloco-detalhes">
      <legend class="grupo__titulo">Mais detalhes (opcional)</legend>
      <label class="campo-form" id="bloco-tanques">
        <span class="campo-form__rotulo">Quantas bombas ou tanques</span>
        <input class="campo-form__entrada campo-form__entrada--curta" id="tanques" type="text" inputmode="decimal" placeholder="Ex.: 2">
      </label>

      <label class="campo-form" id="bloco-choveu">
        <span class="campo-form__rotulo">Choveu depois de aplicar?</span>
        <select class="campo-form__entrada campo-form__entrada--curta" id="choveu">
          <option value="nao">Não</option>
          <option value="sim">Sim</option>
        </select>
      </label>

      <label class="campo-form" id="campo-horas" hidden>
        <span class="campo-form__rotulo">Quantas horas depois choveu?</span>
        <input class="campo-form__entrada campo-form__entrada--curta" id="horas-chuva" type="text" inputmode="decimal" placeholder="Ex.: 2,5">
      </label>
      <p class="recado recado--atencao" id="dica-chuva" hidden></p>

      <label class="campo-form">
        <span class="campo-form__rotulo">Observação</span>
        <textarea class="campo-form__entrada" id="observacao" maxlength="255" rows="2" placeholder="Algo importante para o administrador"></textarea>
      </label>
    </fieldset>

    <fieldset class="grupo">
      <legend class="grupo__titulo">Foto (se quiser)</legend>
      <p class="dica">Da praga, do rótulo ou do que quebrou. A anotação vai na frente, e a foto vai quando o sinal deixar.</p>
      <div class="fotos" id="lista-fotos"></div>
      <input id="entrada-foto" type="file" accept="image/*" capture="environment" hidden>
      <button type="button" class="botao" id="tirar-foto">Tirar foto</button>
      <p class="recado recado--erro" id="erro-foto" role="alert" hidden></p>
    </fieldset>

    <div class="fim-do-formulario">
      <p id="progresso-form" aria-live="polite" hidden></p>
      <button type="submit" class="botao botao--principal">Conferir antes de enviar</button>
    </div>
  </form>
</section>

<!-- Conferir -->
<section class="tela" id="tela-conferir" hidden>
  <h1 class="tela__titulo">Confira antes de enviar</h1>
  <ul class="recado recado--atencao" id="avisos-conferir" hidden></ul>
  <dl class="dados" id="resumo-conferir"></dl>
  <div id="bloco-producao-conferir" hidden>
    <table class="tabela">
      <thead>
        <tr><th id="coluna-quem">Quem trabalhou</th><th class="numero" id="coluna-quanto">Quanto fez</th></tr>
      </thead>
      <tbody id="corpo-conferir-producao"></tbody>
      <tfoot id="rodape-conferir-producao"></tfoot>
    </table>
  </div>
  <div class="fim-do-formulario">
    <button type="button" class="botao botao--principal" id="confirmar-envio">Está certo, enviar</button>
    <button type="button" class="botao" id="voltar-corrigir">Voltar e corrigir</button>
  </div>
</section>

<!-- O que a pessoa já anotou -->
<section class="tela" id="tela-meus" hidden>
  <h1 class="tela__titulo">Meus lançamentos</h1>
  <div class="filtros" id="filtros-meus" role="group" hidden aria-label="Mostrar"></div>
  <ul class="lista-lancamentos" id="lista-meus"></ul>
</section>

<!-- Ajuda -->
<section class="tela" id="tela-ajuda" hidden>
  <h1 class="tela__titulo">Ajuda</h1>
  <div id="ajuda-faq"></div>
  <h2 class="tela__parte">Não achou a resposta?</h2>
  <p class="dica" id="ajuda-status"></p>
  <div class="conversa" id="ajuda-conversa" aria-live="polite"></div>
  <form id="form-ajuda">
    <label class="campo-form">
      <span class="campo-form__rotulo">Sua dúvida</span>
      <textarea class="campo-form__entrada" id="ajuda-pergunta" maxlength="500" rows="3" placeholder="Ex.: como anoto dois produtos na mesma aplicação?"></textarea>
    </label>
    <div class="lado-a-lado">
      <button type="submit" class="botao botao--principal" id="ajuda-enviar">Perguntar</button>
      <button type="button" class="botao" id="ajuda-limpar" hidden>Limpar conversa</button>
    </div>
  </form>
</section>

<template id="modelo-produto">
  <div class="produto">
    <label class="campo-form">
      <span class="campo-form__rotulo">Produto</span>
      <select class="campo-form__entrada produto__insumo"></select>
    </label>
    <label class="campo-form produto__outro" hidden>
      <span class="campo-form__rotulo">Nome do produto</span>
      <input class="campo-form__entrada produto__nome-outro" type="text" maxlength="80" placeholder="Escreva o nome do produto">
    </label>
    <div class="produto__receita">
      <label class="campo-form">
        <span class="campo-form__rotulo">Receita (se tiver)</span>
        <input class="campo-form__entrada produto__receita-qtd" type="text" inputmode="decimal" placeholder="Ex.: 5">
      </label>
      <label class="campo-form">
        <span class="campo-form__rotulo">Medida</span>
        <select class="campo-form__entrada produto__receita-unidade"></select>
      </label>
      <label class="campo-form produto__receita-agua-campo">
        <span class="campo-form__rotulo">A cada</span>
        <select class="campo-form__entrada produto__receita-agua">
          <option value="1000">1.000 litros de água</option>
          <option value="100">100 litros de água</option>
        </select>
      </label>
    </div>
    <p class="produto__dica-receita" role="status" hidden></p>
    <div class="produto__quantidade">
      <label class="campo-form">
        <span class="campo-form__rotulo">Quanto gastou no total</span>
        <input class="campo-form__entrada produto__qtd" type="text" inputmode="decimal" placeholder="Ex.: 1,5">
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

<nav class="menu-baixo" id="menu" hidden aria-label="Telas">
  <button type="button" data-tela="tela-nova"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 20h4l10.5 -10.5a2.8 2.8 0 1 0 -4 -4l-10.5 10.5v4"/><path d="M13.5 6.5l4 4"/></svg><span>Anotar</span></button>
  <button type="button" data-tela="tela-meus"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 6l11 0"/><path d="M9 12l11 0"/><path d="M9 18l11 0"/><path d="M5 6l0 .01"/><path d="M5 12l0 .01"/><path d="M5 18l0 .01"/></svg><span>Meus</span><span class="menu-baixo__conta" id="conta-meus" hidden></span></button>
  <button type="button" data-tela="tela-ajuda"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 12m-9 0a9 9 0 1 0 18 0a9 9 0 1 0 -18 0"/><path d="M12 17l0 .01"/><path d="M12 13.5a1.5 1.5 0 0 1 1 -1.5a2.6 2.6 0 1 0 -3 -4"/></svg><span>Ajuda</span></button>
</nav>
</body>
</html>
''';
