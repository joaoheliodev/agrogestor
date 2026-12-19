# Admin Ajuda - Índice do administrador

Esta pasta guarda **todo e somente** o contexto que o agente de IA do **administrador** (tela `/aprovacoes` e [[Painel do escritório]]) pode ler. Ela é **totalmente separada** da pasta `8 Ajuda do trabalhador/` ([[Ajuda - Índice do trabalhador]]).

- **Trabalhador rural** (`/` no celular) -> recebe **apenas** `8 Ajuda do trabalhador/`.
- **Administrador / escritório** (`/aprovacoes` e painel local) -> recebe **apenas** `9 Ajuda do administrador/` (e pode consultar um resumo do uso do celular quando precisar orientar alguém).

## Mapa da rede de ajuda do administrador
- [[Admin Ajuda - Entrar e fila de aprovações]] — login de admin, filtros, busca sem acento e atualização da fila
- [[Admin Ajuda - Resolver Outros e aprovar]] — caixas amarelas (**fora do cadastro**), **Trabalho confirmado**, calda/ha, **Aprovar mesmo assim** e trava contra aprovação dupla
- [[Admin Ajuda - Recusar e motivos rápidos]] — como recusar com clareza usando os botões rápidos e o que o trabalhador vê
- [[Admin Ajuda - Cadastros e PINs]] — os 6 cadastros do campo, desbloqueio/troca de PIN e desativação de usuário
- [[Admin Ajuda - Painel do escritório]] — abas do `bin/painel.dart`, diferença entre `/aprovacoes` e o painel local, e regra de nunca expor o painel na internet


## O que fica FORA desta base
Mesmo sendo para o administrador, **nunca** coloque aqui nem envie para a DeepSeek:
- senhas, tokens, chaves de API, `.env`, chaves `.pem` ou PINs reais;
- salários, CPFs ou dados reais de [[Folha de pagamento]];
- extratos, valores reais ou dados pessoais de [[Despesas e cheques]] e [[Notas fiscais e compras]];
- IPs, credenciais ou detalhes sensíveis de [[Fazenda - Colocar no ar (AWS)]].

## Ligações
- Decisão: [[2026-12-19 Agente de ajuda com DeepSeek]]
- Base separada do trabalhador: [[Ajuda - Índice do trabalhador]]
- Sistemas cobertos: [[Registro pelo celular]] · [[Painel do escritório]] · [[Regras da fazenda]]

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

## Ligações
- [[Admin Ajuda - Índice do administrador]]
- [[Admin Ajuda - Entrar e fila de aprovações]]
- [[Regras da fazenda]]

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
Se algum trabalhador errar o PIN várias vezes, a tela de aprovações mostra um aviso (a partir do **3º bloqueio** seguido). No **5º bloqueio**, o usuário fica travado até você trocar o PIN dele em [[Admin Ajuda - Cadastros e PINs]].

## Lembrete importante
Um lançamento **Pendente** ou **Recusado** **não entra** no estoque, no desperdício nem no BI. Só a aprovação grava a aplicação nas tabelas principais do sistema.

## Ligações
- [[Admin Ajuda - Índice do administrador]]
- [[Admin Ajuda - Resolver Outros e aprovar]]
- [[Admin Ajuda - Recusar e motivos rápidos]]
- [[Admin Ajuda - Cadastros e PINs]]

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

## Ligações
- [[Admin Ajuda - Índice do administrador]]
- [[Admin Ajuda - Resolver Outros e aprovar]]
- [[Admin Ajuda - Cadastros e PINs]]
- [[Painel do escritório]]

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

## Ligações
- [[Admin Ajuda - Índice do administrador]]
- [[Admin Ajuda - Entrar e fila de aprovações]]
- [[Admin Ajuda - Resolver Outros e aprovar]]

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
- Se houver **valor fora do comum** (calda acima de 1.000 L/ha, dose 10 vezes a prevista, talhão acima de 500 ha ou aplicação igual no mesmo dia), aparece um aviso e o botão muda para **Aprovar mesmo assim**. Só confirme depois de checar se o número está certo de verdade. *(Na aba Aprovações do [[Admin Ajuda - Painel do escritório]], marque **Conferi** antes de aprovar.)*
- **Trava contra aprovação dupla:** duplo clique ou duas abas abertas não criam duas aplicações. Se ocorrer erro ao gravar, o lançamento volta para `Pendente`.

## Ligações
- [[Admin Ajuda - Índice do administrador]]
- [[Admin Ajuda - Entrar e fila de aprovações]]
- [[Admin Ajuda - Recusar e motivos rápidos]]
- [[Regras da fazenda]]
