# Admin Ajuda - Índice do administrador

Esta pasta guarda **todo e somente** o contexto que o agente de IA do **administrador** (tela `/aprovacoes` e Painel do escritório) pode ler. Ela é **totalmente separada** da pasta `8 Ajuda do trabalhador/` (Ajuda - Índice do trabalhador).

- **Trabalhador rural** (`/` no celular) -> recebe **apenas** `8 Ajuda do trabalhador/`.
- **Administrador / escritório** (`/aprovacoes` e painel local) -> recebe **apenas** `9 Ajuda do administrador/` (e pode consultar um resumo do uso do celular quando precisar orientar alguém).

## Instrução do sistema (base do prompt para a DeepSeek — perfil administrador)
> Mantenha este bloco + o texto consolidado desta pasta **idênticos** no início de cada chamada à API de admin para aproveitar o cache automático de contexto da DeepSeek.

```text
Você é o ajudante do administrador (escritório) do sistema Caderno de Campo (SystemAgro), cobrindo a tela de aprovações (/aprovacoes) e o Painel do escritório (bin/painel.dart).

Como responder:
- Fale em português claro, objetivo e direto.
- Use os nomes exatos das abas, campos e botões do manual abaixo.
- Responda SOMENTE com base nas notas do manual abaixo. Se algo não estiver no manual, diga que não tem certeza.

Regras de segurança:
- Nunca peça senhas, PINs reais, chaves de API, dados do .env, CPF ou salários.
- Nunca recomende produto, dose ou receita agronômica (isso é papel do agrônomo).
- Nunca sugira expor o painel do escritório (bin/painel.dart) na internet — ele não tem login e roda apenas em 127.0.0.1.
```

## O que fica FORA desta base
Mesmo sendo para o administrador, **nunca** coloque aqui nem envie para a DeepSeek:
- senhas, tokens, chaves de API, `.env`, chaves `.pem` ou PINs reais;
- salários, CPFs ou dados reais de Folha de pagamento;
- extratos, valores reais ou dados pessoais de Despesas e cheques e Notas fiscais e compras;
- IPs, credenciais ou detalhes sensíveis de Fazenda - Colocar no ar (AWS).

## Atualização SystemAgro (20/12/2026)

antigravity em 2026-12-20:
As notas anteriores acima retratam a primeira versão (focada em aplicação de insumo e painel local). Hoje o **SystemAgro** também cobre serviços do café, controle de equipe/produção, todas as novas abas do painel e o **modo online seguro com login**.

### Novas notas da rede de ajuda
- Admin Ajuda - Serviços do café, equipe e produção — tipos de serviço (`categoria`, `"usa produto?"`, `equipamento`, `unidade de produção`, `ativo`), `"Quantas plantas (pés)"`, seção `"Pessoas da equipe (com e sem celular)"`, aprovações de serviços (placa verde, tabela de produção, `"Outra pessoa"`, motivos rápidos) e aba `Serviços` (`"Salvar cópia (CSV)"`, `"Imprimir"`).
- Admin Ajuda - SystemAgro online e todas as abas do painel — dois modos de rodar, tela `"Quem vai usar?"`, app instalável (PWA/APK), cookie `campo_aparelho`, mapa rápido de todas as abas (`Início`, `Serviços`, `Correções`, `Despesas`, `Parâmetros`, `Equipe`, `Folha`, `Compras e Notas`, `Ajuda`), menu `"Mais"` e selo `Sem AWS` / `AWS online`.

### Correção importante: modo online com login vs modo local sem login
- **Modo online (`--dominio` / `SYSTEMAGRO_DOMINIO`, atrás do Caddy com HTTPS):** possui login obrigatório de administrador (sessão de 12 h, cookie seguro), tela `"Quem vai usar?"` (`"Sou do campo"` → `/campo/` e `"Sou administrador"` → `/entrar`) e proteção por cookie de aparelho conhecido (`campo_aparelho`).
- **Modo local (`bin/painel.dart` em `127.0.0.1:8080`):** continua **sem login** e **nunca** deve ser exposto na internet sem `--dominio`.
- **Segurança:** nunca envie ou peça senhas, PINs reais, chaves, `.env`, IPs reais, CPFs ou salários/valores da aba `Folha` para o ajudante de IA.

---

# Admin Ajuda - Cadastros e PINs

Na aba **Cadastros do trabalhador** (dentro de `/aprovacoes`), tudo o que você cadastra passa a aparecer imediatamente no celular do trabalhador e na fila de aprovações.

## Os 6 blocos de cadastro
1. **Áreas da fazenda:** nome da área (ex.: *Sede*, *Bela Vista*).
2. **Talhões:** ficam vinculados a uma área específica (respeitando a regra: **a área contém os talhões**).
3. **Equipamentos (aplicadores):** tipo (`Drone`, `Trator` ou `Bomba costal`), modelo/identificação e capacidades opcionais em litros (`L`) e quilos (`kg`).
4. **Trabalhos (operações):** ex.: *Pulverização*, *Adubação*.
5. **Produtos (insumos):** nome, tipo (ex.: *Fungicida*, *Herbicida*, *Inseticida*, *Fertilizante*, *Adjuvante*, *Biológico*) e marca opcional. **Regra:** não permite cadastrar dois insumos com o mesmo nome e o mesmo tipo.
6. **Trabalhadores do celular:** cadastro de novos trabalhadores com **PIN de 6 números** e troca de PIN de quem esqueceu ou ficou travado.

## Bloqueios e troca de PIN
- **5 erros seguidos de PIN** bloqueiam o usuário (15 min -> 30 min -> 1 h -> 2 h).
- No **3º bloqueio**, a tela de aprovações exibe um aviso.
- No **5º bloqueio**, o usuário fica travado até você **trocar o PIN** na aba **Cadastros do trabalhador** (ou via `bin/campo.dart --mysql --usuarios`).
- Trocar o PIN ou desativar um usuário (ex.: celular perdido ou saída da fazenda) **derruba todas as sessões abertas** dele na hora.
- **Segurança:** nunca anote PINs de verdade em planilhas públicas, WhatsApp em grupo ou notas compartilhadas.

---

# Admin Ajuda - Entrar e fila de aprovações

## Como entrar
1. Abra a rota **`/aprovacoes`** do servidor do campo.
2. Na tela **Entrar como administrador**, escolha seu nome em **Administrador**.
3. Digite sua **Senha** (há o botão **Mostrar** ao lado para conferir).
4. Toque em **Entrar**.

No topo há o menu com duas abas:
- **Fila de aprovações**
- **Cadastros do trabalhador**

E no canto superior direito, o botão **Sair**.

## Como filtrar e buscar na fila
- **Mostrar lançamentos:** alterne entre `Pendentes`, `Aprovados`, `Recusados` e `Todos`.
- **Buscar na fila:** filtre por nome, área, talhão ou produto (ignora acentos).
- **Atualizar fila:** recarrega os lançamentos mais recentes vindos do campo.

## Alertas de bloqueio de trabalhador
Se algum trabalhador errar o PIN várias vezes, a tela de aprovações mostra um aviso (a partir do **3º bloqueio** seguido). No **5º bloqueio**, o usuário fica travado até você trocar o PIN dele em Admin Ajuda - Cadastros e PINs.

## Lembrete importante
Um lançamento **Pendente** ou **Recusado** **não entra** no estoque, no desperdício nem no BI. Só a aprovação grava a aplicação nas tabelas principais do sistema.

---

# Admin Ajuda - Painel do escritório

O **Painel do escritório** (`bin/painel.dart`) é um site que roda **apenas no computador do escritório**, no endereço `http://127.0.0.1:8080/`.

> **Regra de segurança obrigatória:** o painel **não tem login**, portanto **nunca** deve ser colocado na internet. Só a tela de campo (`bin/campo.dart`: `/` e `/aprovacoes`) vai para o servidor público com HTTPS.

## Diferença entre `/aprovacoes` e o Painel do escritório
- **`/aprovacoes` (`bin/campo.dart`):** acesso com senha de administrador, feito para aprovar/recusar lançamentos do celular e manter os cadastros do campo de qualquer lugar com internet.
- **Painel do escritório (`bin/painel.dart`):** acesso local completo no computador do escritório, com estoque, safra, desperdício, histórico, notas fiscais e também uma aba de aprovações.

## Abas do Painel do escritório
- **Nova Aplicação:** escolhe a área e só os talhões dela aparecem; botão **Marcar todos desta área**; calculadora ao vivo (lê `1.000` como mil; produto sólido não tem calda) e rascunho preservado após erro.
- **Aprovações:** fila de lançamentos do celular com selo de pendentes no menu. Para aprovar valor fora do comum pelo painel, marque **Conferi** antes de aprovar.
- **Estoque:** saldo do galpão, filtro e botão **+ Entrada**.
- **Talhão e Safra:** acompanhamento por talhão e ano agrícola.
- **Desperdício:** diferença entre o gasto real e o previsto.
- **Histórico:** aplicações registradas, com explicação simples dos alertas.
- **Cadastros:** listas completas do sistema e troca de PIN do trabalhador.
- **Compras e Notas** (`/compras/`): consulta de notas fiscais (XML de NF-e) e compras.
- **`/campo/`:** abre a tela do celular localmente para testes no computador.
- Também tem impressão limpa para o galpão e para o agrônomo.

## Observação de uso
No computador, o painel recusa pedidos vindos de outros sites ou de endereço diferente de `127.0.0.1`/`localhost`, mas qualquer pessoa sentada naquele computador consegue usar tudo (inclusive trocar PIN). Deixe o computador protegido com senha do sistema operacional.

## Atualização SystemAgro (20/12/2026)

antigravity em 2026-12-20:
O texto acima descreve apenas o uso inicial do `bin/painel.dart` no computador local. Agora o **SystemAgro** também roda **online com login e HTTPS** e ganhou novas abas para serviços do café, equipe, correções, despesas, parâmetros e folha.

- **Online com login (`--dominio` / `SYSTEMAGRO_DOMINIO`, atrás do Caddy com HTTPS):** exibe `"Quem vai usar?"` (`"Sou do campo"` → `/campo/` e `"Sou administrador"` → `/entrar`), usa sessão de 12 h, cookie seguro, app instalável (PWA/APK) e cookie de aparelho conhecido (`campo_aparelho`).
- **Local sem login (`bin/painel.dart` em `127.0.0.1:8080`):** permanece sem login e **nunca** deve ser exposto na internet sem `--dominio`.
- **Guia completo de todas as abas** (`Início`, `Nova Aplicação`, `Serviços`, `Aprovações`, `Estoque`, `Talhão e Safra`, `Desperdício`, `Histórico`, `Cadastros`, `Correções`, `Despesas`, `Parâmetros`, `Equipe`, `Folha`, `Compras e Notas` e `Ajuda`, além do menu `"Mais"` e do selo `Sem AWS` / `AWS online`): veja Admin Ajuda - SystemAgro online e todas as abas do painel.
- **Serviços do café, equipe e produção:** veja Admin Ajuda - Serviços do café, equipe e produção.

---

# Admin Ajuda - Recusar e motivos rápidos

Use a recusa quando não for seguro apenas corrigir o lançamento e for melhor o trabalhador revisar e reenviar pelo celular.

## Como recusar
1. No cartão do lançamento pendente, preencha o campo **Motivo para recusar** (é obrigatório: o trabalhador lê esse texto na aba **Meus** do celular).
2. Se quiser ganhar tempo, toque em um dos **motivos rápidos**:
   - **Quantidade errada** (`Quantidade errada, confira`)
   - **Talhão errado**
   - **Lançamento repetido**
   - **Faltou informar produto**
3. Ajuste o texto se precisar explicar melhor e toque em **Recusar lançamento**.

## O que acontece depois
- O lançamento sai da fila de `Pendentes` e fica registrado como `Recusado`.
- Ele **não** baixa estoque e **não** entra nas contas do sistema.
- No celular, o trabalhador vê o motivo e pode tocar em **Corrigir e enviar de novo**, o que cria um novo pedido `Pendente`.

---

# Admin Ajuda - Resolver Outros e aprovar

Na aba **Fila de aprovações**, cada lançamento pendente mostra o que o trabalhador enviou pelo celular. Você pode **corrigir** talhões, trabalho, equipamentos, produtos e quantidades antes de aprovar — o que veio originalmente do celular fica guardado para histórico.

## 1. Resolver itens "fora do cadastro" (Outro)
Quando o trabalhador escolheu **Outro** no celular, o cartão chega com a etiqueta **`fora do cadastro`** e caixas em amarelo.
Para cada item amarelo, você tem duas opções:
- **Cadastrar e usar:** cria o item no cadastro na hora e já seleciona ele no lançamento.
- **Já escolhi o certo na lista acima:** selecione o item que já existia no cadastro e confirme essa marcação.

O servidor **não aprova** enquanto sobrar algum item amarelo (**Outro**) sem resolver — com exceção de nome de pessoa sem cadastro, que vai automaticamente para a observação da aplicação.

## 2. Conferir campos obrigatórios
- **Trabalho confirmado:** obrigatório. O servidor bloqueia a aprovação se não estiver escolhido.
- **Calda por hectare (L/ha):** obrigatória. Quando o trabalhador informou quantas bombas/tanques usou e os equipamentos têm a mesma capacidade em litros cadastrada, a tela já sugere o valor.
- **Quantidade e dose:** o trabalhador envia o **total gasto** (`L`, `mL`, `kg` ou `g`). O sistema divide pela área dos talhões selecionados para calcular a dose por hectare.
- **Vários equipamentos e pessoas:** a aprovação cria **uma** aplicação (para baixar o estoque uma única vez). O primeiro equipamento fica como principal; os demais equipamentos e as pessoas vão registrados na observação.

## 3. Aprovar (e "Aprovar mesmo assim")
- Toque em **Aprovar lançamento**.
- Se houver **valor fora do comum** (calda acima de 1.000 L/ha, dose 10 vezes a prevista, talhão acima de 500 ha ou aplicação igual no mesmo dia), aparece um aviso e o botão muda para **Aprovar mesmo assim**. Só confirme depois de checar se o número está certo de verdade. *(Na aba Aprovações do Admin Ajuda - Painel do escritório, marque **Conferi** antes de aprovar.)*
- **Trava contra aprovação dupla:** duplo clique ou duas abas abertas não criam duas aplicações. Se ocorrer erro ao gravar, o lançamento volta para `Pendente`.

---

# Admin Ajuda - Serviços do café, equipe e produção

Passo a passo para configurar tipos de serviço, plantas por talhão, pessoas da equipe, aprovar serviços vindos do campo e acompanhar a produção na aba `Serviços` do **SystemAgro**.

## 1. Tipos de serviço (aba `Cadastros`)

Na aba `Cadastros`, o bloco de tipos de serviço define como cada operação do café aparece no celular e na aprovação.

### Campos disponíveis
- `categoria` — agrupa o serviço para facilitar filtros e relatórios.
- `"usa produto?"` — marca se o serviço envolve insumo (gera aplicação e baixa estoque).
- `equipamento` — escolha entre `obrigatório`, `opcional` ou `não usa`.
- `unidade de produção` (opcional) — medida usada para contar o que a equipe fez (ex.: `plantas`, `mudas`, `covas`, `sacas`, etc.).
- `ativo` — define se o serviço está disponível para novos lançamentos.

Regra obrigatória
Todo serviço marcado com `"usa produto?"` **exige** `equipamento` como `obrigatório`.

### Como desativar um tipo de serviço sem apagar o histórico
1. Abra a aba `Cadastros` e localize o tipo de serviço desejado.
2. Altere o campo `ativo` para desativado (inativo) e salve.
3. O serviço deixa de aparecer para novos lançamentos no celular, mas **todo o histórico antigo** e os relatórios da aba `Serviços` continuam preservados.

---

## 2. Plantas do talhão (abas `Cadastros` e `Correções`)

1. Abra a aba `Cadastros` (ao criar ou editar um talhão) ou a aba `Correções` (para ajustar um talhão já existente).
2. Preencha o campo opcional `"Quantas plantas (pés)"`.
3. Salve a alteração.

Esse número é usado automaticamente para calcular a **porcentagem de andamento (`%`)** na aba `Serviços` quando a visão está em **Por talhão**.

---

## 3. Pessoas da equipe (aba `Equipe`)

Na aba `Equipe`, use a seção `"Pessoas da equipe (com e sem celular)"` para cadastrar todo mundo que trabalha nos serviços — inclusive quem não tem acesso ao app no celular.

### O que preencher
1. **Nome** da pessoa.
2. **Vínculo:** escolha entre `fixo`, `diarista` ou `empreita`.
3. **Status:** `ativo` ou `inativo` (desative quem saiu para manter o histórico sem aparecer em novos lançamentos).
4. **Ligação com login do celular** (quando houver): vincule a pessoa ao trabalhador que já possui usuário/PIN no app.

Regra de segurança
**Zero salário** neste cadastro. Não registre salário, diária em reais, CPF ou outros dados pessoais aqui.

---

## 4. Aprovações de serviços (`/aprovacoes` e aba `Aprovações` do painel)

Tanto na tela `/aprovacoes` quanto na aba `Aprovações` do painel, os lançamentos de serviço seguem este fluxo:

1. **Identificação rápida:** cada cartão mostra uma **placa verde no topo** com o nome do **serviço** e do **talhão**.
2. **Filtros:** use o **filtro rápido por categoria de serviço** junto da **busca sem acento** para encontrar lançamentos rapidamente.
3. **Serviço sem produto:**
   - A tela **esconde** automaticamente produtos, doses e calda por hectare.
   - Confira serviço, talhão e equipe e aprove com **um botão só**.
4. **Tabela de produção** (aparece apenas em serviços que contam produção):
   - Edite a quantidade feita por cada pessoa, se precisar.
   - A quantidade é **opcional** (pode deixar em branco quando alguém ajudou sem medição individual).
   - O sistema mostra a **soma do total em tempo real** conforme você digita.
5. **Resolver `"Outra pessoa"`:**
   - Se o trabalhador marcou `"Outra pessoa"` no celular, clique em `"Cadastrar na equipe"` (**um toque**) para criar o registro na hora, **ou** escolha uma pessoa já cadastrada na lista **antes** de aprovar.
6. **Recusar um serviço com motivos rápidos:**
   - Quando precisar devolver o lançamento para o trabalhador corrigir, toque em um dos motivos rápidos de serviço:
     - `"Quantidade errada"`
     - `"Talhão errado"`
     - `"Faltou alguém"`
     - `"Lançamento repetido"`
   - Ajuste o texto se necessário e confirme a recusa.

---

## 5. Aba `Serviços` no painel

Use a aba `Serviços` para acompanhar andamento, pessoas e histórico de serviços já aprovados.

### Filtros disponíveis
- **Período:** padrão `"Esta semana"`, com opções `"Este mês"` e `"Safra"`.
- **Filtros combináveis:** serviço, categoria, talhão e pessoa.

### Visões
- **Por pessoa:** mostra a produção somada, **dias trabalhados** e **lançamentos sem quantidade**.
- **Por talhão:** exibe **barra de andamento (`%`)** quando o talhão tem `plantas` preenchido e a medida do serviço é `plantas`, `mudas` ou `covas`.
- **Por semana:** agrupa os serviços e quantidades semana a semana.

### Lista de serviços aprovados, exportação e impressão
- Abaixo das visões fica a **lista de serviços aprovados**.
- Quando o serviço **usou produto**, há um **link direto para a aplicação** correspondente (para conferir doses, calda e baixa de estoque).
- Use `"Salvar cópia (CSV)"` para exportar a planilha (separador `;` e números no padrão brasileiro) ou `"Imprimir"` para gerar uma versão pronta para impressão.

---

# Admin Ajuda - SystemAgro online e todas as abas do painel

Guia direto dos **dois modos de funcionamento** do **SystemAgro**, do **mapa completo de todas as abas do painel** e das regras de segurança para o administrador.

## 1. Dois modos de rodar o SystemAgro

### Modo online (com login e HTTPS)
- Iniciado com `--dominio` / `SYSTEMAGRO_DOMINIO`, atrás do **Caddy com HTTPS**.
- Ao abrir o endereço, aparece a tela `"Quem vai usar?"`:
  - `"Sou do campo"` → leva para `/campo/` (registro pelo celular).
  - `"Sou administrador"` → leva para `/entrar` (login com senha do administrador).
- **Sessão e segurança:**
  - Login de administrador com senha (sessão de **12 h**) e **cookie seguro**.
  - Funciona como **app instalável (PWA/APK)**.
  - **Cookie de aparelho conhecido (`campo_aparelho`):** impede que alguém tentando da internet trave o acesso do dono. O administrador **nunca trava de vez** (há teto de **1 h** de bloqueio); o limite de **20 erros por endereço** continua valendo.

### Modo local no computador (sem login)
- Iniciado localmente com `bin/painel.dart` em `127.0.0.1:8080`.
- **Não tem login.**
- **Regra obrigatória:** **nunca** exponha o modo local sem `--dominio` na internet. Proteja o computador do escritório com senha do sistema operacional.

---

## 2. Interface e indicador de ambiente
- **Menu `"Mais"`:** no topo da tela em notebooks, agrupa abas extras para manter a navegação limpa.
- **Selo curto de status:** exibe em uma linha se o sistema está em **`Sem AWS`** (local) ou **`AWS online`** (servidor com domínio).

---

## 3. Mapa rápido de todas as abas do painel

| Aba / Rota | Para que serve |
|---|---|
| `Início` (**Hoje na Fazenda**) | Resumo do dia: pendentes para aprovar, estoque baixo, serviços da semana por talhão, últimas aplicações e atalhos rápidos. |
| `Nova Aplicação` | Lança aplicação diretamente pelo escritório, com área/talhões, calculadora ao vivo e rascunho preservado em erro. |
| `Serviços` | Acompanhamento de serviços aprovados por pessoa, por talhão (barra `%`) e por semana, com `"Salvar cópia (CSV)"` e `"Imprimir"`. Veja Admin Ajuda - Serviços do café, equipe e produção. |
| `Aprovações` | Fila de aprovações de aplicações e serviços vindos do celular (placa verde para serviço, filtro por categoria, `"Outra pessoa"`, tabela de produção e motivos rápidos). |
| `Estoque` | Saldo atual do galpão, filtros e botão `+ Entrada`. |
| `Talhão e Safra` | Acompanhamento por talhão e ano agrícola. |
| `Desperdício` | Comparativo entre o gasto real e o previsto. |
| `Histórico` | Aplicações registradas com explicação simples dos alertas. |
| `Cadastros` | Áreas, talhões (incluindo `"Quantas plantas (pés)"`), equipamentos, tipos de serviço (`categoria`, `"usa produto?"`, `equipamento`, `unidade de produção`, `ativo`), produtos e trabalhadores. |
| `Correções` | Edita ou exclui registros com prévia **"antes e depois"**. Trava exclusão de registro que já está em uso e pede **confirmação vermelha** quando a exclusão é livre. Também permite editar `"Quantas plantas (pés)"`. |
| `Despesas` | Cheques aguardando baixa, contas do mês, vencimentos em 7 dias, comparativo anual e importação/exportação **CSV (até 2 MB)**. |
| `Parâmetros` | Ajusta tolerância de sobredose (`%`), limite de chuva (`h`) e fator de compra. **Passam a valer na hora, sem reiniciar o servidor.** |
| `Equipe` | Trabalhadores (desativar/reativar/trocar PIN), seção `"Pessoas da equipe (com e sem celular)"`, **trocar minha senha** e (só o dono) criar, trocar senha ou desativar outros administradores. |
| `Folha` | **Só online e só o dono.** Pede a senha de novo ao abrir e fecha automaticamente após **10 min parada**. **Nunca envie ou peça valores/salários para o ajudante de IA.** |
| `Compras e Notas` (`/compras/`) | Consulta e gestão de notas fiscais (XML de NF-e) e compras. |
| `Ajuda` | Acesso à ajuda do administrador dentro do próprio sistema. |

---

## 4. Auditoria e segurança
- **Nunca** peça, cole ou envie para o ajudante de IA: senhas, PINs reais, tokens, chaves de API, conteúdo de `.env`, IPs reais, CPFs ou salários/valores da aba `Folha`.
- Ao trocar a senha ou desativar um usuário/administrador na aba `Equipe`, as sessões correspondentes deixam de valer imediatamente.
- Recomende sempre o modo online com `--dominio` / `SYSTEMAGRO_DOMINIO` (Caddy + HTTPS) para acesso fora do escritório; jamais oriente expor `127.0.0.1:8080` sem login.
