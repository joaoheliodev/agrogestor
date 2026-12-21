# Admin Ajuda - Índice do administrador

- **Trabalhador rural** (`/` no celular) -> recebe **apenas** `8 Ajuda do trabalhador/`.
- **Administrador / escritório** (`/aprovacoes` e painel do escritório `bin/painel.dart`, local ou online com `--dominio`) -> recebe **apenas** `9 Ajuda do administrador/`.

---

# Admin Ajuda - Cadastros e PINs

Na aba **Cadastros do trabalhador** (em `/campo/aprovacoes` no site, ou na aba **Aprovações** do painel; `/aprovacoes` sozinho só existe quando o servidor do celular roda à parte), tudo o que você cadastra passa a aparecer imediatamente no celular do trabalhador e na fila de aprovações.

## Os 6 blocos de cadastro
1. **Áreas da fazenda:** nome da área (ex.: *Sede*, *Bela Vista*).
2. **Talhões:** ficam vinculados a uma área específica (respeitando a regra: **a área contém os talhões**).
3. **Equipamentos (aplicadores):** tipo (`Drone`, `Trator` ou `Bomba costal`), modelo/identificação e capacidades opcionais em litros (`L`) e quilos (`kg`).
4. **Trabalhos (operações):** ex.: *Pulverização*, *Adubação*.
5. **Produtos (insumos):** nome, tipo (ex.: *Fungicida*, *Herbicida*, *Inseticida*, *Fertilizante*, *Adjuvante*, *Biológico*) e marca opcional. **Regra:** não permite cadastrar dois insumos com o mesmo nome e o mesmo tipo.
6. **Trabalhadores do celular:** cadastro de novos trabalhadores com **PIN de 6 números** e troca de PIN de quem esqueceu ou ficou travado.

## Bloqueios e troca de PIN
- **No aparelho onde a pessoa já entrou** (mesmo navegador, sem limpar os dados), o bloqueio da conta não vale: 5 erros bloqueiam só aquele aparelho (15 min, 30 min, 1 h e assim por diante, sem travar de vez).
- **Em outro aparelho, navegador limpo ou depois de trocar o PIN**, 5 erros seguidos bloqueiam a conta (15 min -> 30 min -> 1 h -> 2 h) e, no **5º bloqueio**, o trabalhador trava até você trocar o PIN.
- **Administrador nunca trava de vez:** o bloqueio dele para em **1 hora**. O limite de **20 PINs errados por endereço de internet** continua valendo.
- **Trocar o PIN faz o celular deixar de ser conhecido:** a pessoa entra uma vez com o PIN novo e ele volta a ser conhecido.
- No **3º bloqueio**, a tela de aprovações exibe um aviso.
- Trocar o PIN ou desativar um usuário (ex.: celular perdido ou saída da fazenda) **derruba todas as sessões abertas** dele na hora.
- **Segurança:** nunca anote PINs de verdade em planilhas públicas, WhatsApp em grupo ou notas compartilhadas.

---

# Admin Ajuda - Entrar e fila de aprovações

## Como entrar
1. No site, abra **`/campo/aprovacoes`** (ou entre pela aba **Aprovações** do painel). O endereço `/aprovacoes` sozinho só existe quando o servidor do celular roda à parte.
2. Na tela **Entrar como administrador**, escolha seu nome em **Administrador**.
3. Digite sua **Senha** (há o botão **Mostrar** ao lado para conferir).
4. Toque em **Entrar**.

No topo há o menu com **três abas**:
- **Fila de aprovações**
- **Cadastros do trabalhador**
- **Ajuda**

E no canto superior direito, o botão **Sair**.

## Como filtrar e buscar na fila
- **Mostrar lançamentos:** alterne entre `Pendentes`, `Aprovados`, `Recusados` e `Todos`.
- **Categoria:** filtre por `Todas categorias` ou por uma categoria de serviço específica.
- **Buscar na fila:** filtre por nome, área, talhão ou produto (ignora acentos).
- **Atualizar fila:** recarrega os lançamentos mais recentes vindos do campo.

## Alertas de bloqueio de trabalhador
Se algum trabalhador errar o PIN várias vezes, a tela de aprovações mostra um aviso (a partir do **3º bloqueio** seguido). No **5º bloqueio**, o usuário fica travado até você trocar o PIN dele na aba **Cadastros do trabalhador**.

## Lembrete importante
Um lançamento **Pendente** ou **Recusado** **não entra** no estoque, no desperdício nem no BI. Só a aprovação grava a aplicação nas tabelas principais do sistema.

---

# Admin Ajuda - Painel do escritório

O **Painel do escritório** (`bin/painel.dart`) pode rodar em **dois modos**:
- **Modo online (`--dominio` / `SYSTEMAGRO_DOMINIO`, atrás do Caddy com HTTPS):** exige login de administrador (sessão de 12 h, cookie seguro), mostra a tela `"Quem vai usar?"` (`"Sou do campo"` → `/campo/` e `"Sou administrador"` → `/entrar`), tem app instalável (PWA/APK) e proteção por cookie de aparelho conhecido (`campo_aparelho`).
- **Modo local (`bin/painel.dart` em `http://127.0.0.1:8080/`):** roda **apenas no computador do escritório**, **não tem login** e **nunca** deve ser exposto na internet sem `--dominio`.

## Diferença entre `/aprovacoes` e o Painel do escritório
- **`/aprovacoes` (`bin/campo.dart`):** acesso com senha de administrador, feito para aprovar/recusar lançamentos do celular (com placa verde, filtro por categoria, busca sem acento, soma da turma ao vivo, botão `"Cadastrar na equipe"` e motivos rápidos) e manter os cadastros do campo de qualquer lugar.
- **Painel do escritório (`bin/painel.dart`):** acesso completo (local ou online com `--dominio`) com `Início`, `Nova Aplicação`, `Serviços`, `Aprovações`, `Estoque`, `Talhão e Safra`, `Desperdício`, `Histórico`, `Cadastros`, `Correções`, `Despesas`, `Parâmetros`, `Equipe`, `Folha` (só online e só o dono), `Compras e Notas` (`/compras/`) e `Ajuda`.

## Resumo das principais abas
- **Nova Aplicação:** escolhe a área e só os talhões dela aparecem; botão **Marcar todos desta área**; calculadora ao vivo (lê `1.000` como mil; produto sólido não tem calda) e rascunho preservado após erro.
- **Aprovações:** fila de lançamentos do celular com selo de pendentes no menu, placa verde no topo de cada cartão, total da turma ao vivo, botão rápido **`Cadastrar "<nome>" na equipe`** para resolver `"Outra pessoa"` e motivos rápidos de recusa. Em serviços sem produto, esconde produtos/calda e mostra o botão `"Aprovar serviço"`. Para aprovar aplicação com valor fora do comum pelo painel, marque **Conferi** antes de aprovar.
- **Estoque:** saldo do galpão, filtro e botão **+ Entrada**.
- **Talhão e Safra:** acompanhamento por talhão e ano agrícola.
- **Desperdício:** diferença entre o gasto real e o previsto.
- **Histórico:** aplicações registradas, com explicação simples dos alertas.
- **Cadastros:** listas completas do sistema, tipos de serviço, plantas por talhão e troca de PIN do trabalhador.
- **Compras e Notas** (`/compras/`): consulta de notas fiscais (XML de NF-e) e compras.
- **`/campo/`:** abre a tela do celular.
- Também tem impressão limpa para o galpão e para o agrônomo.

Veja o mapa completo de todas as abas e o guia de serviços do café, equipe e produção.

## Observação de uso (modo local)
No computador, o modo local recusa pedidos vindos de outros sites ou de endereço diferente de `127.0.0.1`/`localhost`, mas qualquer pessoa sentada naquele computador consegue usar tudo (inclusive trocar PIN). Deixe o computador protegido com senha do sistema operacional.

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

O servidor **não aprova** enquanto sobrar algum item amarelo (**Outro**) ou alguma **"Outra pessoa"** sem resolver. Para **"Outra pessoa"** (nome de pessoa sem cadastro), tanto em `/aprovacoes` (**"Cadastrar na equipe"**) quanto na aba `Aprovações` do painel (**`Cadastrar "<nome>" na equipe`**), você pode cadastrar a pessoa na hora ou escolher alguém já cadastrado na lista — o botão de aprovar fica travado até todas as pessoas pendentes serem resolvidas.

## 2. Conferir campos obrigatórios
- **Trabalho confirmado:** obrigatório. O servidor bloqueia a aprovação se não estiver escolhido.
- **Calda por hectare (L/ha):** obrigatória **somente em serviços que usam produto** (aplicações). Serviços sem produto não pedem calda nem baixam estoque. Quando o trabalhador informou quantas bombas/tanques usou e os equipamentos têm a mesma capacidade em litros cadastrada, a tela já sugere o valor.
- **Quantidade e dose:** em serviços com produto, o trabalhador envia o **total gasto** (`L`, `mL`, `kg` ou `g`), e o sistema divide pela área dos talhões selecionados para calcular a dose por hectare.
- **Vários equipamentos e pessoas:** a aprovação grava o serviço com a equipe (e a produção individual, quando houver) e, se o serviço usar produto, cria **uma** aplicação (para baixar o estoque uma única vez).

## 3. Aprovar (e "Aprovar mesmo assim")
- Toque em **Aprovar lançamento**.
- Se houver **valor fora do comum** (calda acima de 1.000 L/ha, dose 10 vezes a prevista, talhão acima de 500 ha ou aplicação igual no mesmo dia), aparece um aviso e o botão muda para **Aprovar mesmo assim**. Só confirme depois de checar se o número está certo de verdade. *(Na aba Aprovações do painel do escritório, marque **Conferi** antes de aprovar.)*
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
2. Preencha o campo opcional `"Quantas plantas (pés, opcional)"`.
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

### Na tela `/aprovacoes`
1. **Identificação rápida:** cada cartão mostra uma **placa verde no topo** com o nome do **serviço** e do **talhão**.
2. **Filtros:** use o **filtro rápido por categoria de serviço** junto da **busca sem acento** para encontrar lançamentos rapidamente.
3. **Serviço sem produto:** a tela **esconde** automaticamente produtos, doses e calda por hectare. Confira serviço, talhão e equipe e aprove com **um botão só**.
4. **Tabela de produção** (aparece apenas em serviços que contam produção): edite a quantidade feita por cada pessoa, se precisar. A quantidade é **opcional**. O sistema mostra a **soma do total em tempo real** conforme você digita.
5. **Resolver `"Outra pessoa"`:** se o trabalhador marcou `"Outra pessoa"` no celular, clique em `"Cadastrar na equipe"` (**um toque**) para criar o registro na hora, **ou** escolha uma pessoa já cadastrada na lista **antes** de aprovar. O botão de aprovar fica travado enquanto houver pessoa pendente.
6. **Recusar um serviço com motivos rápidos:** toque em um dos motivos rápidos de serviço (`"Quantidade errada"`, `"Talhão errado"`, `"Faltou alguém"`, `"Lançamento repetido"`), ajuste o texto se necessário e confirme a recusa.

### Na aba `Aprovações` do painel (`bin/painel.dart`)
- Também exibe a **placa verde no topo** de cada cartão, a **tabela de produção editável** com **soma do total da turma em tempo real** (em serviços com medida), o botão rápido **`Cadastrar "<nome>" na equipe`** (ou seletor de pessoa já cadastrada) para resolver `"Outra pessoa"` e os **motivos rápidos de recusa**.
- Em serviço sem produto, esconde produtos/calda e mostra o botão `"Aprovar serviço"`.
- Para aprovar aplicação com alerta de valor fora do comum, marque **Conferi** antes de aprovar.
- **Diferença em relação a `/aprovacoes`:** o **filtro rápido por categoria** e a **busca sem acento** na fila ficam disponíveis apenas na tela `/aprovacoes`.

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
- **Selo curto de status:** no **modo local** (sem login), exibe em uma linha o estado do ambiente (ex.: `Sem AWS`). No **modo online** (com `--dominio` e administrador logado), esse selo fica oculto no cabeçalho porque o banco é sempre o da AWS (sem ele o servidor nem abre).

---

## 3. Mapa rápido de todas as abas do painel

| Aba / Rota | Para que serve |
|---|---|
| `Início` (**Hoje na Fazenda**) | Resumo do dia: pendentes para aprovar, estoque baixo, serviços da semana por talhão, últimas aplicações e atalhos rápidos. |
| `Nova Aplicação` | Lança aplicação diretamente pelo escritório, com área/talhões, calculadora ao vivo e rascunho preservado em erro. |
| `Serviços` | Acompanhamento de serviços aprovados por pessoa, por talhão (barra `%`) e por semana, com `"Salvar cópia (CSV)"` e `"Imprimir"`. |
| `Aprovações` | Fila de aprovações de aplicações e serviços vindos do celular (placa verde, tabela de produção editável, soma da turma ao vivo, botão rápido `Cadastrar "<nome>" na equipe` ou seleção de pessoa cadastrada para `"Outra pessoa"`, `"Aprovar serviço"` sem calda quando não usa produto, motivos rápidos de recusa e `"Conferi"` para alertas). Filtro por categoria e busca sem acento ficam na tela `/aprovacoes`. |
| `Estoque` | Saldo atual do galpão, filtros e botão `+ Entrada`. |
| `Talhão e Safra` | Acompanhamento por talhão e ano agrícola. |
| `Desperdício` | Comparativo entre o gasto real e o previsto. |
| `Histórico` | Aplicações registradas com explicação simples dos alertas. |
| `Cadastros` | Áreas, talhões (incluindo `"Quantas plantas (pés, opcional)"`), equipamentos, tipos de serviço (`Descrição`, `Categoria`, `Usa produto (insumo)?`, `Equipamento`, `Medida da produção (opcional)` e `ativo`), produtos e trabalhadores (incluindo **troca de PIN**). |
| `Correções` | Edita ou exclui registros com prévia **"antes e depois"**. Trava exclusão de registro que já está em uso e pede **confirmação vermelha** quando a exclusão é livre. Também permite editar `"Quantas plantas (pés, opcional)"`. |
| `Despesas` | Cheques aguardando baixa, contas do mês, vencimentos em 7 dias, comparativo anual e importação/exportação **CSV (até 2 MB)**. |
| `Parâmetros` | Ajusta tolerância de sobredose (`%`), limite de chuva (`h`) e fator de compra. **Passam a valer na hora, sem reiniciar o servidor.** |
| `Equipe` | Trabalhadores (desativar/reativar; a troca de PIN fica na aba `Cadastros`), seção `"Pessoas da equipe (com e sem celular)"`, **trocar minha senha** e (só o dono) criar, trocar senha ou desativar outros administradores. |
| `Folha` | **Só online e só o dono.** Pede a senha de novo ao abrir e fecha automaticamente após **10 min parada**. **Nunca envie ou peça valores/salários para o ajudante de IA.** |
| `Compras e Notas` (`/compras/`) | Consulta e gestão de notas fiscais (XML de NF-e) e compras. |
| `Ajuda` | Acesso à ajuda do administrador dentro do próprio sistema. |

---

## 4. Auditoria e segurança
- **Nunca** peça, cole ou envie para o ajudante de IA: senhas, PINs reais, tokens, chaves de API, conteúdo de `.env`, IPs reais, CPFs ou salários/valores da aba `Folha`.
- Ao trocar a senha ou desativar um usuário/administrador na aba `Equipe`, as sessões correspondentes deixam de valer imediatamente.
- Recomende sempre o modo online com `--dominio` / `SYSTEMAGRO_DOMINIO` (Caddy + HTTPS) para acesso fora do escritório; jamais oriente expor `127.0.0.1:8080` sem login.
