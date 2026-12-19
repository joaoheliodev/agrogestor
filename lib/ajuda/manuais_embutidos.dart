// GERADO POR `dart run tool/exportar_ajuda.dart` — NÃO EDITE À MÃO.
//
// Estes dois manuais são deliberadamente separados:
// - [manualTrabalhador]: vem só de `8 Ajuda do trabalhador/` no Obsidian.
// - [manualAdministrador]: vem só de `9 Ajuda do administrador/` no Obsidian.
library;

/// Manual compilado do trabalhador rural (celular `/`).
const String manualTrabalhador = r'''
# Ajuda - Índice do trabalhador

Esta pasta guarda **todo e somente** o contexto que o agente de IA do [[Registro pelo celular]] pode ler para ajudar os trabalhadores da fazenda. É uma rede de notas ligadas com `[[...]]` e escrita em linguagem simples, sem detalhes de servidor, banco, AWS, folha ou despesas.

## Mapa da rede de ajuda
- [[Ajuda - Entrar e PIN]] — como entrar, mostrar o PIN, trocar de pessoa, bloqueio por erro e sair
- [[Ajuda - Preencher aplicação]] — passo a passo da tela **Nova aplicação**, atalhos de data e rascunho
- [[Ajuda - Área, talhões e Outro]] — regra de uma área por lançamento, vários equipamentos/pessoas e uso do **Outro**
- [[Ajuda - Produtos, medidas e avisos]] — quantidade total (não dose/ha), medidas, tanques, aviso de dose e chuva
- [[Ajuda - Conferir e enviar]] — tela **Confira antes de enviar**, voltar para corrigir e aprovação do administrador
- [[Ajuda - Sem sinal e fila]] — usar sem internet, selo de sinal, fila no celular e **Enviar agora**
- [[Ajuda - Meus lançamentos e recusados]] — acompanhar situação, filtros e **Corrigir e enviar de novo**
- [[Ajuda - Perguntas frequentes]] — respostas curtas para as dúvidas mais comuns (serve também de FAQ offline)


## O que fica FORA desta base
Nunca coloque nesta pasta (e nunca exporte para o agente do trabalhador):
- conteúdo da tela `/aprovacoes`, troca de PIN, cadastros ou do [[Painel do escritório]] (isso fica separado em `9 Ajuda do administrador/` — [[Admin Ajuda - Índice do administrador]]);
- senhas, tokens, chaves de API, `.env` ou PINs reais;
- notas de `Folha de pagamento`, `Despesas e cheques`, `Notas fiscais e compras`;
- notas técnicas de `Colocar no ar (AWS)` ou `Banco de dados`.

## Ligações
- Decisão: [[2026-12-19 Agente de ajuda com DeepSeek]]
- Origem técnica: [[Registro pelo celular]] · [[Regras da fazenda]] · [[Fazenda - Glossário]]

---

# Ajuda - Conferir e enviar

Depois de preencher a tela **Nova aplicação**, toque em **Conferir antes de enviar**.

## Nada foi enviado ainda
Na tela **Confira antes de enviar**, o aplicativo mostra um resumo por extenso de tudo que você preencheu (data, área, talhões, trabalho, equipamentos, quem aplicou, produtos e avisos, incluindo o que vai como **Outro**).

- **Se encontrou algum erro:** toque em **Voltar e corrigir**. Você volta para o formulário sem perder nada.
- **Se está tudo certo:** toque em **Está certo, enviar**.

Toque duplo no botão está protegido: mesmo se tocar duas vezes sem querer, o aplicativo não envia duplicado.

## O que acontece depois de enviar
- O lançamento chega para o administrador com situação **Pendente**.
- Ele **ainda não muda o estoque** até o administrador conferir e **aprovar**.
- Se você usou algum **Outro**, o administrador resolve (cadastra na hora ou escolhe o certo) antes de aprovar.
- Se algo estiver errado, o administrador pode **corrigir** ou **recusar** com um motivo — e você vê tudo em [[Ajuda - Meus lançamentos e recusados]].

## Ligações
- [[Ajuda - Índice do trabalhador]]
- [[Ajuda - Preencher aplicação]]
- [[Ajuda - Sem sinal e fila]]
- [[Ajuda - Meus lançamentos e recusados]]

---

# Ajuda - Entrar e PIN

## Como entrar no aplicativo
1. Na tela **Quem é você?**, toque no seu nome.
2. Digite seu **PIN (6 números)**.
3. Se quiser conferir os números digitados, toque no botão **Mostrar** ao lado do campo.
4. Toque em **Entrar**.

## Toquei no nome errado
Toque no botão **Não sou eu** para voltar à lista de nomes e escolher o seu.

## Esqueci meu PIN ou apareceu bloqueio
- Depois de **5 PINs errados seguidos**, o acesso é bloqueado por segurança.
- Cada novo bloqueio seguido dobra o tempo de espera: **15 minutos**, depois **30 minutos**, **1 hora** e **2 horas**.
- No **5º bloqueio**, o usuário fica travado e só volta depois que o **administrador trocar o PIN**.
- Se você esqueceu o PIN, fale com o administrador para cadastrar um novo (ele nunca precisa saber seu PIN antigo, e você não deve mandar PIN para ninguém por mensagem).

## Duas pessoas usando o mesmo celular
Quando terminar de anotar e conferir em [[Ajuda - Meus lançamentos e recusados]], toque em **Sair** no menu de baixo (`Nova` · `Meus` · `Sair`). Assim a próxima pessoa entra com o próprio nome e PIN.

## Meu nome não aparece na lista
Toque em **Tentar de novo** se a internet estiver voltando. Se continuar sem aparecer, peça para o administrador cadastrar você na fazenda.

## Ligações
- [[Ajuda - Índice do trabalhador]]
- [[Ajuda - Preencher aplicação]]
- [[Ajuda - Sem sinal e fila]]
- [[Ajuda - Perguntas frequentes]]

---

# Ajuda - Meus lançamentos e recusados

Toque na aba **Meus** no menu de baixo (`Nova` · `Meus` · `Sair`) para abrir **Meus lançamentos** e acompanhar tudo o que você anotou.

## Filtros
No topo da lista há botões de filtro para encontrar rápido o que está guardado no celular, **pendente**, **aprovado** ou **recusado**.

## O que significa cada situação
- **Guardado no celular (na fila):** ainda não chegou ao servidor porque estava sem sinal. Envia sozinho quando o sinal voltar ou no botão **Enviar agora**. Veja [[Ajuda - Sem sinal e fila]].
- **Pendente:** já chegou ao servidor e espera a conferência do administrador.
- **Aprovado:** o administrador conferiu e registrou a aplicação de verdade no sistema.
- **Recusado:** o administrador não aprovou e escreveu o motivo da recusa (ex.: medida errada, talhão faltando, produto trocado).

## Como corrigir um lançamento recusado
1. Abra a aba **Meus**.
2. Encontre o lançamento marcado como **Recusado** e leia o motivo.
3. Toque em **Corrigir e enviar de novo**.
4. O formulário abre já preenchido com o que você tinha mandado. Ajuste só o que precisa corrigir.
5. Toque em **Conferir antes de enviar** e depois em **Está certo, enviar**.

O lançamento antigo recusado continua no histórico só para registro, e o corrigido vai como um novo pedido pendente para aprovação.

## Ligações
- [[Ajuda - Índice do trabalhador]]
- [[Ajuda - Conferir e enviar]]
- [[Ajuda - Sem sinal e fila]]
- [[Ajuda - Perguntas frequentes]]

---

# Ajuda - Perguntas frequentes

Respostas curtas para as dúvidas mais comuns na roça. Esta nota também serve de base para um **FAQ fixo dentro do app**, funcionando até sem sinal.

1. **Posso colocar duas áreas no mesmo lançamento?**
   Não. Um lançamento é de uma área só. Para duas áreas, faça dois lançamentos separados. Veja [[Ajuda - Área, talhões e Outro]].
2. **Por que meus talhões sumiram quando troquei a área?**
   Porque cada área só mostra os talhões dela. Trocar a área desmarca os anteriores para evitar erro.
3. **E se o talhão, produto, equipamento, trabalho ou pessoa não estiver na lista?**
   Escolha **Outro** na lista e escreva o nome no campo de texto. O administrador resolve na aprovação.
4. **Duas pessoas aplicaram juntas. Cada uma precisa lançar?**
   Não. Basta uma pessoa lançar e marcar todos em **4. Quem aplicou**. Quem está enviando já conta.
5. **No campo de produto, coloco a dose por hectare ou o total gasto?**
   Coloque **quanto gastou no total** (na aplicação inteira) e confira a **Medida** (`L`, `mL`, `kg` ou `g`). O app calcula a dose por hectare sozinho. Veja [[Ajuda - Produtos, medidas e avisos]].
6. **Apareceu aviso de dose muito alta. Travou o envio?**
   Não travou. É só para você conferir a vírgula, a medida (`mL` vs `L`, `g` vs `kg`) e se marcou todos os talhões. Se estiver certo mesmo, pode enviar.
7. **Sem internet, perco o que anotei?**
   Não. Fica guardado na fila do celular e envia sozinho quando o sinal voltar (ou em **Enviar agora**). Não limpe os dados do navegador enquanto faltar enviar. Veja [[Ajuda - Sem sinal e fila]].
8. **Enviei com erro. E agora?**
   Se ainda não foi aprovado, avise o administrador — ele pode corrigir ou recusar. Se for recusado, vá em **Meus** e toque em **Corrigir e enviar de novo**.
9. **Choveu depois que apliquei. Onde anoto?**
   Em **6. Mais detalhes (opcional)** -> **Choveu depois de aplicar?** = **Sim** -> informe **Quantas horas depois choveu?**.
10. **Toquei duas vezes em "Está certo, enviar". Vai duplicar?**
    Não. O botão tem proteção contra toque duplo e cada lançamento tem um código único.
11. **Errei o PIN e bloqueou. O que faço?**
    Espere o tempo indicado (15 min no 1º bloqueio, dobrando a cada bloqueio seguido). Se travar após o 5º bloqueio ou se você esqueceu o PIN, peça para o administrador trocar seu PIN. Veja [[Ajuda - Entrar e PIN]].
12. **Posso perguntar ao ajudante qual produto ou dose devo usar na lavoura?**
    Não. O ajudante só explica como usar o aplicativo. Para receita, dose ou dúvida técnica da lavoura, fale com o agrônomo ou com o administrador.

## Ligações
- [[Ajuda - Índice do trabalhador]]
- [[Ajuda - Entrar e PIN]]
- [[Ajuda - Preencher aplicação]]
- [[Ajuda - Área, talhões e Outro]]
- [[Ajuda - Produtos, medidas e avisos]]
- [[Ajuda - Conferir e enviar]]
- [[Ajuda - Sem sinal e fila]]
- [[Ajuda - Meus lançamentos e recusados]]

---

# Ajuda - Preencher aplicação

Na aba **Nova** (menu de baixo), você preenche a tela **Nova aplicação** logo depois do serviço. O rascunho fica salvo sozinho no celular: se fechar a página ou a bateria acabar, ao voltar aparece o aviso *"Continuando o que você começou a anotar"*. Para apagar o rascunho e recomeçar, toque em **Começar do zero**.

## Passo a passo
1. **Dia da aplicação:** use os atalhos **Hoje** ou **Ontem**, ou escolha a data no calendário.
2. **1. Onde aplicou:** escolha a **Área da fazenda** e marque um ou mais **Talhões desta área**. Detalhes em [[Ajuda - Área, talhões e Outro]].
3. **2. Trabalho feito:** escolha o **Trabalho** (ex.: pulverização, adubação). Se não estiver na lista, escolha **Outro** e escreva qual foi.
4. **3. Equipamentos (aplicadores) usados:** marque um ou mais equipamentos (trator, drone, bomba costal...). Se usou equipamento fora da lista, marque **Outro** e escreva (ex.: *bomba emprestada do vizinho*).
5. **4. Quem aplicou:** marque todos que trabalharam nessa aplicação. Se alguém não estiver na lista, marque **Outro** e escreva o nome (ex.: *Zé da diária*).
6. **5. Produto e quanto gastou:** escolha o **Produto**, informe **Quanto gastou no total** e a **Medida** (`L`, `mL`, `kg` ou `g`). Para incluir outro produto, toque em **+ Mais um produto**. Para remover um produto adicionado sem querer, toque em **Tirar este produto**. Detalhes em [[Ajuda - Produtos, medidas e avisos]].
7. **6. Mais detalhes (opcional):** informe **Quantas bombas ou tanques**, se **Choveu depois de aplicar?** (e quantas horas depois) e alguma **Observação** para o administrador.
8. Toque em **Conferir antes de enviar**. Veja [[Ajuda - Conferir e enviar]].

## Dica do botão Voltar
No celular, apertar o botão Voltar volta de tela dentro do aplicativo em vez de fechar o site.

## Ligações
- [[Ajuda - Índice do trabalhador]]
- [[Ajuda - Área, talhões e Outro]]
- [[Ajuda - Produtos, medidas e avisos]]
- [[Ajuda - Conferir e enviar]]
- [[Ajuda - Sem sinal e fila]]

---

# Ajuda - Produtos, medidas e avisos

## Informe o TOTAL gasto, não a dose por hectare
No campo **Quanto gastou no total**, coloque tudo o que foi gasto na aplicação inteira dos talhões marcados.
- Exemplo: se usou **1,5 litro** no total, digite `1,5` e escolha a **Medida** `L`.
- O próprio sistema faz a conta e mostra quanto isso dá por hectare nos talhões marcados.
- Medidas disponíveis: **L** (litro), **mL** (mililitro), **kg** (quilo) e **g** (grama).
- Atenção à vírgula: `1,5` L é diferente de `15` L, e `300` mL é diferente de `300` L.

## Vários produtos na mesma aplicação
Se misturou mais de um produto na mesma aplicação:
1. Preencha o primeiro produto normalmente.
2. Toque em **+ Mais um produto**.
3. Preencha o próximo produto e a medida dele.
4. Se adicionou uma linha por engano, toque em **Tirar este produto**.

## O que significam os avisos de valor fora do comum
O aplicativo avisa quando um número parece ter um zero a mais ou vírgula errada:
- **Mais de 50 L ou kg por hectare** (ou **mais de 1.000 kg por hectare** no caso de adubo e corretivo sólidos): confira se você digitou o **total certo**, a **medida certa** (`mL` em vez de `L`, `g` em vez de `kg`) e se marcou **todos os talhões** onde aplicou.
- **Data com mais de um mês atrás:** confira se o dia e o mês estão certos.
- **Calda acima de 1.000 L/ha** ou **dose 10 vezes a prevista**: o administrador também verá o aviso na aprovação.

Os avisos **não bloqueiam** o envio — eles só pedem para você conferir com atenção antes de tocar em **Está certo, enviar**.

## Bombas/tanques e chuva
- Em **Quantas bombas ou tanques**, anote quantos tanques/bombas cheios foram gastos (ex.: `2`). Esse campo é opcional, mas ajuda o administrador a conferir a calda.
- Em **Choveu depois de aplicar?**, se escolher **Sim**, diga **Quantas horas depois choveu?** (ex.: `2,5`). Se choveu em menos de 3 horas, aparece um aviso lembrando que pode ter impacto no serviço.

## Importante: dúvidas de receita ou dose
O ajudante do app **não recomenda produto nem dose**. Para saber quanto aplicar ou se precisa reaplicar depois da chuva, confirme com o **agrônomo** ou o **administrador**.

## Ligações
- [[Ajuda - Índice do trabalhador]]
- [[Ajuda - Preencher aplicação]]
- [[Ajuda - Conferir e enviar]]
- [[Ajuda - Perguntas frequentes]]

---

# Ajuda - Sem sinal e fila

O Caderno de Campo foi feito para funcionar na roça mesmo quando a internet cai.

## Como saber se está com internet
No canto de cima da tela existe um selo de sinal:
- **Com sinal:** o celular consegue enviar direto para o servidor.
- **Sem sinal:** aparece a faixa *"Sem sinal. O que você anotar fica guardado no celular."*

## Enviei sem sinal — perdi o lançamento?
**Não.** Tudo o que você confirma em **Está certo, enviar** sem internet fica guardado numa fila dentro do próprio celular.
- Aparece uma faixa no topo mostrando: **`X guardado(s) no celular, falta enviar`**.
- Quando o sinal voltar, o aplicativo envia **sozinho**.
- Se quiser forçar o envio assim que o sinal voltar, toque no botão **Enviar agora**.
- Cada lançamento tem um código próprio no celular: mesmo se o sinal cair bem no meio do envio, **não grava duas vezes**.

## Fechei a página ou acabou a bateria no meio da anotação
O que você estava digitando fica salvo como rascunho no celular. Ao abrir de novo, o aplicativo continua de onde você parou.

## Servidor fora do ar
Se aparecer erro temporário do servidor, o aplicativo também mantém o lançamento guardado na fila do celular e envia sozinho quando voltar (ele não marca como recusado).

## Cuidado importante
Enquanto houver aviso de **`guardado(s) no celular, falta enviar`**, **não apague os dados/cache do navegador** do celular, senão os lançamentos que ainda não subiram podem se perder. Espere enviar com sinal.

## Ligações
- [[Ajuda - Índice do trabalhador]]
- [[Ajuda - Conferir e enviar]]
- [[Ajuda - Meus lançamentos e recusados]]
- [[Ajuda - Perguntas frequentes]]

---

# Ajuda - Área, talhões e Outro

## Uma área por lançamento
- Primeiro você escolhe a **Área da fazenda**.
- Só aparecem os **talhões daquela área**.
- Se você trocar a área, os talhões marcados antes são desmarcados para evitar erro.
- Para marcar todos os talhões da área escolhida de uma vez, toque em **Marcar todos**.
- **Trabalhei em duas áreas diferentes:** faça **dois lançamentos separados**, um para cada área.

## Vários equipamentos e várias pessoas
Uma mesma aplicação pode ter:
- **mais de um equipamento** (em **3. Equipamentos (aplicadores) usados**);
- **mais de uma pessoa** (em **4. Quem aplicou**). Quem está enviando pelo celular já conta como parte do serviço.

Não precisa criar um lançamento repetido para cada colega que ajudou na mesma aplicação.

## O que é a opção "Outro" e quando usar
Toda lista do celular tem a opção **Outro** com um campo de texto para escrever:
- **Área da fazenda** -> escreva o *Nome da área*.
- **Talhão** -> escreva o *Nome do talhão*.
- **Trabalho feito** -> escreva *Qual trabalho?*.
- **Equipamento (aplicador)** -> escreva *Qual equipamento?*.
- **Quem aplicou** -> escreva *Nome de quem mais aplicou*.
- **Produto** -> escreva o *Nome do produto*.

### O que acontece quando uso "Outro"?
- O lançamento é enviado normalmente, marcado como fora do cadastro.
- O administrador confere na hora de aprovar: ele cadastra o item novo ou escolhe o item certo antes de aprovar.
- No caso de **nome de pessoa** sem cadastro, o nome fica registrado na observação da aplicação.

## Ligações
- [[Ajuda - Índice do trabalhador]]
- [[Ajuda - Preencher aplicação]]
- [[Ajuda - Conferir e enviar]]
- [[Regras da fazenda]]
''';

/// Manual compilado do administrador (`/aprovacoes` e painel do escritório).
const String manualAdministrador = r'''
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
''';
