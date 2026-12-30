import 'package:caderno_fazenda/painel_web/ativos_painel.dart';
import 'package:caderno_fazenda/painel_web/logo.dart';

/// Tela de aprovações do administrador (`/aprovacoes`).
///
/// Só a estrutura: o visual está em `estilo_campo.dart` (e a entrada, em
/// `assets/entrada.css`) e o comportamento em `script_aprovacoes.dart`. Os
/// `id` são usados pelo script; as `class`, quase só pelo estilo.
///
/// [estilo] e [script] são os endereços dos arquivos desta tela.
String paginaAprovacoes({required String estilo, required String script}) =>
    '''<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Aprovações do campo | SystemAgro</title>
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

<nav class="abas" id="menu-admin" hidden aria-label="Telas">
  <button type="button" id="aba-fila" data-aba="tela-fila">Aprovações</button>
  <button type="button" id="aba-cadastros" data-aba="tela-cadastros">Cadastros</button>
  <button type="button" id="aba-ajuda" data-aba="tela-ajuda">Ajuda</button>
</nav>

<main class="porta__quadro" id="conteudo">
<section class="tela" id="tela-abrindo">
  <p class="porta__marca">${logoSystemAgro(classe: 'porta__sinal')} SystemAgro</p>
  <p>Abrindo…</p>
</section>

<section class="tela" id="tela-entrar" hidden>
  <p class="porta__marca">${logoSystemAgro(classe: 'porta__sinal')} SystemAgro</p>
  <nav class="porta__quem" aria-label="Quem vai entrar">
    <a href="./">Funcionário</a>
    <a href="aprovacoes" aria-current="page">Administrador</a>
  </nav>
  <h1 class="porta__titulo">Entrar como administrador</h1>
  <p class="mensagem" id="mensagem" role="status" hidden></p>
  <form class="porta__formulario" id="form-entrar">
    <label for="admin">Seu nome</label>
    <select id="admin" required></select>
    <label for="senha">Senha</label>
    <div class="com-botao">
      <input id="senha" type="password" autocomplete="current-password" required>
      <button type="button" class="botao" id="mostrar-senha" aria-controls="senha" aria-pressed="false">Mostrar</button>
    </div>
    <button type="submit" class="porta__botao">Entrar</button>
  </form>
</section>

<section class="tela" id="tela-fila" hidden>
  <h1 class="tela__titulo">Aprovações do campo</h1>
  <div class="barra-fila">
    <label class="campo-form">
      <span class="campo-form__rotulo">Mostrar</span>
      <select class="campo-form__entrada" id="filtro">
        <option value="pendente">Pendentes</option>
        <option value="aprovado">Aprovados</option>
        <option value="recusado">Recusados</option>
        <option value="todos">Todos</option>
      </select>
    </label>
    <label class="campo-form">
      <span class="campo-form__rotulo">Procurar</span>
      <input class="campo-form__entrada" id="busca-fila" type="search" placeholder="Nome, área, talhão ou produto">
    </label>
    <button type="button" class="botao" id="atualizar">Atualizar</button>
  </div>
  <div class="filtros" id="filtros-categoria" role="group" aria-label="Tipo de serviço" hidden></div>
  <p class="recado recado--atencao" id="alertas" hidden></p>
  <p class="dica" id="resumo-fila"></p>
  <div id="lista"></div>
</section>

<section class="tela" id="tela-cadastros" hidden>
  <h1 class="tela__titulo">Cadastros</h1>
  <p class="dica">O que você cadastra aqui aparece na hora no celular dos funcionários.</p>
  <div class="cadastros">
    <section class="cadastro">
      <h2>Áreas</h2>
      <form id="form-cad-area">
        <label class="campo-form">
          <span class="campo-form__rotulo">Nome da área</span>
          <input class="campo-form__entrada" id="cad-area-nome" type="text" maxlength="100" placeholder="Ex.: Sede" required>
        </label>
        <button type="submit" class="botao">Cadastrar área</button>
      </form>
      <details class="abrir">
        <summary id="qtd-cad-areas"></summary>
        <ul id="lista-cad-areas"></ul>
      </details>
    </section>

    <section class="cadastro">
      <h2>Talhões</h2>
      <form id="form-cad-talhao">
        <label class="campo-form">
          <span class="campo-form__rotulo">Área</span>
          <select class="campo-form__entrada" id="cad-talhao-area" required></select>
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">Nome do talhão</span>
          <input class="campo-form__entrada" id="cad-talhao-nome" type="text" maxlength="100" placeholder="Ex.: Encosta 1" required>
        </label>
        <div class="par-campos">
          <label class="campo-form">
            <span class="campo-form__rotulo">Hectares</span>
            <input class="campo-form__entrada" id="cad-talhao-hectares" type="text" inputmode="decimal" placeholder="Ex.: 4,2" required>
          </label>
          <label class="campo-form">
            <span class="campo-form__rotulo">Quantas plantas (pés, opcional)</span>
            <input class="campo-form__entrada" id="cad-talhao-plantas" type="text" inputmode="numeric" placeholder="Ex.: 8400">
          </label>
        </div>
        <button type="submit" class="botao">Cadastrar talhão</button>
      </form>
      <details class="abrir">
        <summary id="qtd-cad-talhoes"></summary>
        <ul id="lista-cad-talhoes"></ul>
      </details>
    </section>

    <section class="cadastro">
      <h2>Serviços</h2>
      <form id="form-cad-operacao">
        <label class="campo-form">
          <span class="campo-form__rotulo">Nome do serviço</span>
          <input class="campo-form__entrada" id="cad-operacao-nome" type="text" maxlength="100" placeholder="Ex.: Desbrota" required>
        </label>
        <div class="par-campos par-campos--largos">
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
          <label class="campo-form">
            <span class="campo-form__rotulo">Equipamento</span>
            <select class="campo-form__entrada" id="cad-operacao-equipamento">
              <option value="obrigatorio">Obrigatório</option>
              <option value="opcional">Opcional</option>
              <option value="nao">Não usa</option>
            </select>
          </label>
          <label class="campo-form">
            <span class="campo-form__rotulo">Medida da produção</span>
            <select class="campo-form__entrada" id="cad-operacao-unidade"></select>
          </label>
        </div>
        <button type="submit" class="botao">Cadastrar serviço</button>
      </form>
      <details class="abrir">
        <summary id="qtd-cad-operacoes"></summary>
        <ul id="lista-cad-operacoes"></ul>
      </details>
    </section>

    <section class="cadastro">
      <h2>Equipamentos</h2>
      <form id="form-cad-aplicador">
        <div class="par-campos">
          <label class="campo-form">
            <span class="campo-form__rotulo">Tipo</span>
            <select class="campo-form__entrada" id="cad-aplicador-tipo" required>
              <option value="drone">Drone</option>
              <option value="trator">Trator</option>
              <option value="bomba costal">Bomba costal</option>
            </select>
          </label>
          <label class="campo-form">
            <span class="campo-form__rotulo">Modelo</span>
            <input class="campo-form__entrada" id="cad-aplicador-modelo" type="text" maxlength="100" placeholder="Ex.: Jacto PJH" required>
          </label>
          <label class="campo-form">
            <span class="campo-form__rotulo">Litros (opcional)</span>
            <input class="campo-form__entrada" id="cad-aplicador-litros" type="text" inputmode="decimal" placeholder="Ex.: 20">
          </label>
          <label class="campo-form">
            <span class="campo-form__rotulo">Quilos (opcional)</span>
            <input class="campo-form__entrada" id="cad-aplicador-kg" type="text" inputmode="decimal" placeholder="Ex.: 20">
          </label>
        </div>
        <button type="submit" class="botao">Cadastrar equipamento</button>
      </form>
      <details class="abrir">
        <summary id="qtd-cad-aplicadores"></summary>
        <ul id="lista-cad-aplicadores"></ul>
      </details>
    </section>

    <section class="cadastro">
      <h2>Produtos</h2>
      <form id="form-cad-insumo">
        <label class="campo-form">
          <span class="campo-form__rotulo">Nome do produto</span>
          <input class="campo-form__entrada" id="cad-insumo-nome" type="text" maxlength="150" placeholder="Ex.: Priori Xtra" required>
        </label>
        <div class="par-campos">
          <label class="campo-form">
            <span class="campo-form__rotulo">Tipo</span>
            <input class="campo-form__entrada" id="cad-insumo-tipo" type="text" maxlength="80" list="tipos-insumo" placeholder="Ex.: Fungicida" required>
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
        </div>
        <button type="submit" class="botao">Cadastrar produto</button>
      </form>
      <details class="abrir">
        <summary id="qtd-cad-insumos"></summary>
        <ul id="lista-cad-insumos"></ul>
      </details>
    </section>

    <section class="cadastro">
      <h2>Funcionários com acesso ao celular</h2>
      <form id="form-cad-trabalhador">
        <label class="campo-form">
          <span class="campo-form__rotulo">Nome</span>
          <input class="campo-form__entrada" id="cad-trab-nome" type="text" maxlength="80" placeholder="Como aparece na lista de entrar" required>
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">PIN (6 números)</span>
          <input class="campo-form__entrada" id="cad-trab-pin" type="text" inputmode="numeric" pattern="[0-9]{6}" minlength="6" maxlength="6" required>
        </label>
        <button type="submit" class="botao">Cadastrar funcionário</button>
      </form>
      <details class="abrir">
        <summary id="qtd-cad-trabalhadores"></summary>
        <ul id="lista-cad-trabalhadores"></ul>
      </details>
      <h3>Trocar o PIN de quem esqueceu ou travou</h3>
      <form id="form-trocar-pin">
        <label class="campo-form">
          <span class="campo-form__rotulo">Funcionário</span>
          <select class="campo-form__entrada" id="trocar-pin-usuario" required></select>
        </label>
        <label class="campo-form">
          <span class="campo-form__rotulo">PIN novo (6 números)</span>
          <input class="campo-form__entrada" id="trocar-pin-novo" type="text" inputmode="numeric" pattern="[0-9]{6}" minlength="6" maxlength="6" required>
        </label>
        <button type="submit" class="botao">Trocar PIN</button>
      </form>
    </section>
  </div>
</section>

<section class="tela tela--estreita" id="tela-ajuda" hidden>
  <h1 class="tela__titulo">Ajuda</h1>
  <div id="admin-ajuda-faq"></div>
  <h2 class="tela__parte">Não achou a resposta?</h2>
  <p class="dica" id="admin-ajuda-status"></p>
  <div class="conversa" id="admin-ajuda-conversa" aria-live="polite"></div>
  <form id="form-admin-ajuda">
    <label class="campo-form">
      <span class="campo-form__rotulo">Sua dúvida</span>
      <textarea class="campo-form__entrada" id="admin-ajuda-pergunta" maxlength="500" rows="3" placeholder="Ex.: como resolvo um item em amarelo?"></textarea>
    </label>
    <div class="lado-a-lado">
      <button type="submit" class="botao botao--principal" id="admin-ajuda-enviar">Perguntar</button>
      <button type="button" class="botao" id="admin-ajuda-limpar" hidden>Limpar conversa</button>
    </div>
  </form>
</section>

<template id="modelo-cartao">
  <article class="cartao">
    <header class="cartao__topo">
      <h2 class="cartao__titulo"></h2>
      <p class="cartao__quando"></p>
    </header>
    <dl class="dados cartao__dados"></dl>
    <div class="fotos"></div>
    <p class="recado recado--atencao cartao__recado-fotos" hidden></p>
    <form class="cartao__decisao" hidden>
      <fieldset class="grupo">
        <legend class="grupo__titulo">Talhões</legend>
        <div class="cartao__talhoes"></div>
        <details class="abrir cartao__outras-areas" hidden>
          <summary>Talhões de outra área</summary>
        </details>
        <div class="cartao__outro-talhao"></div>
      </fieldset>
      <fieldset class="grupo">
        <legend class="grupo__titulo">Serviço</legend>
        <select class="campo-form__entrada cartao__operacao" aria-label="Serviço"></select>
        <div class="cartao__outro-operacao"></div>
      </fieldset>
      <fieldset class="grupo cartao__grupo-pessoas" hidden>
        <legend class="grupo__titulo cartao__titulo-pessoas">Quem trabalhou</legend>
        <p class="recado recado--atencao cartao__aviso-producao" hidden></p>
        <div class="cartao__medida" hidden>
          <label class="campo-form">
            <span class="campo-form__rotulo">Os números são</span>
            <select class="campo-form__entrada cartao__em">
              <option value="alqueires">Alqueires</option>
              <option value="quilos">Quilos da balança</option>
            </select>
          </label>
          <p class="cartao__alqueire"></p>
        </div>
        <table class="tabela">
          <thead>
            <tr>
              <th>Pessoa</th>
              <th class="cartao__col-qtd">Quantidade</th>
            </tr>
          </thead>
          <tbody class="cartao__pessoas"></tbody>
          <tfoot class="cartao__pessoas-rodape"></tfoot>
        </table>
      </fieldset>
      <fieldset class="grupo cartao__grupo-equipamentos">
        <legend class="grupo__titulo">Equipamentos</legend>
        <div class="cartao__aplicadores"></div>
        <div class="cartao__outro-aplicador"></div>
      </fieldset>
      <fieldset class="grupo cartao__grupo-produtos">
        <legend class="grupo__titulo">Produtos e doses</legend>
        <div class="cartao__produtos"></div>
      </fieldset>
      <fieldset class="grupo cartao__divisao" hidden>
        <legend class="grupo__titulo">Quanto cada equipamento fez</legend>
        <div class="cartao__partes"></div>
        <p class="cartao__soma" role="status"></p>
        <label class="marcar">
          <input type="checkbox" class="cartao__sem-divisao">
          <span class="cartao__so-calda">Não sei quanto cada um fez. Vou pôr uma calda só.</span>
          <span class="cartao__sem-calda" hidden>Não sei quanto cada um fez.</span>
        </label>
      </fieldset>
      <div class="cartao__fim">
        <div class="campo-form cartao__bloco-calda">
          <label>
            <span class="campo-form__rotulo">Total de calda, água mais produto (L)</span>
            <input class="campo-form__entrada campo-form__entrada--curta cartao__calda" type="text" inputmode="decimal" placeholder="Ex.: 600" required>
          </label>
          <p class="cartao__por-ha" role="status"></p>
        </div>
        <p class="cartao__pela-receita" role="status" hidden></p>
        <p class="recado recado--atencao cartao__fora-do-comum" hidden></p>
        <button type="submit" class="botao botao--principal cartao__aprovar">Aprovar aplicação</button>
        <details class="abrir cartao__recusa">
          <summary>Recusar</summary>
          <label class="campo-form">
            <span class="campo-form__rotulo">Motivo (o funcionário vê no celular)</span>
            <input class="campo-form__entrada cartao__motivo" type="text" maxlength="255">
          </label>
          <div class="filtros motivos-rapidos" role="group" aria-label="Motivos mais comuns"></div>
          <button type="button" class="botao botao--perigo cartao__recusar">Recusar anotação</button>
        </details>
      </div>
    </form>
  </article>
</template>
</main>
</body>
</html>
''';
