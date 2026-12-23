# Admin Ajuda - Índice do administrador

- O **funcionário**, no celular, recebe **apenas** `8 Ajuda do trabalhador/`.
- O **administrador**, no painel e na tela "Aprovações do campo", recebe **apenas** `9 Ajuda do administrador/`.

---

# Admin Ajuda - Cadastros e PINs

Os cadastros ficam em dois lugares e valem para os dois: no painel, em **"Cadastros"** (áreas, talhões, produtos, equipamentos e serviços) e **"Equipe"** (pessoas e PINs); no celular do administrador, em **"Cadastros"**, na tela de aprovações do campo (`/campo/aprovacoes`). O que você cadastra aparece na hora no celular dos funcionários e na fila de aprovações.

## O que dá para cadastrar
1. **"Áreas":** nome da área (ex.: *Sede*, *Bela Vista*).
2. **"Talhões":** ficam dentro de uma área (regra: **a área contém os talhões**), com o tamanho em hectares e, se souber, quantas plantas.
3. **"Serviços":** ex.: *Pulverização*, *Adubação*, *Desbrota*.
4. **"Equipamentos":** tipo (`Drone`, `Trator` ou `Bomba costal`), modelo e, se quiser, quantos litros e quilos leva.
5. **"Produtos":** nome, tipo (ex.: *Fungicida*, *Herbicida*, *Inseticida*, *Fertilizante*, *Adjuvante*, *Biológico*) e marca opcional. Não dá para cadastrar dois produtos com o mesmo nome e o mesmo tipo.
6. **Funcionários com acesso ao celular:** nome e **PIN de 6 números**. No painel fica em **"Equipe"**, na parte **"Usam o celular"**; na tela do campo, em **"Funcionários com acesso ao celular"**. É ali também que se troca o PIN de quem esqueceu ou travou.

## Bloqueios e troca de PIN
- **No aparelho onde a pessoa já entrou** (mesmo navegador, sem limpar os dados), o bloqueio da conta não vale: 5 erros bloqueiam só aquele aparelho (15 min, 30 min, 1 h e assim por diante, sem travar de vez).
- **Em outro aparelho, navegador limpo ou depois de trocar o PIN**, 5 erros seguidos bloqueiam a conta (15 min -> 30 min -> 1 h -> 2 h) e, no **5º bloqueio**, o trabalhador trava até você trocar o PIN.
- **Administrador nunca trava de vez:** o bloqueio dele para em **1 hora**. O limite de **20 PINs errados por endereço de internet** continua valendo.
- **Trocar o PIN faz o celular deixar de ser conhecido:** a pessoa entra uma vez com o PIN novo e ele volta a ser conhecido.
- No **3º bloqueio**, a tela de aprovações do campo mostra um aviso.
- Trocar o PIN ou tocar em **"Desativar"** (ex.: celular perdido ou saída da fazenda) tira a pessoa de todos os aparelhos na hora.
- **Segurança:** nunca anote PINs de verdade em planilhas públicas, WhatsApp em grupo ou notas compartilhadas.

---

# Admin Ajuda - Entrar e fila de aprovações

## Como entrar
1. Abra o SystemAgro e toque em **"Iniciar"**.
2. Na tela **"Entrar como administrador"**, escolha **"Seu nome"** e digite a **"Senha"**. Se abrir a tela do funcionário, toque em **"Administrador"**, no alto.
3. Toque em **"Entrar"**. Abre a tela **"Hoje na fazenda"**, com o menu do lado esquerdo.

As aprovações ficam em dois lugares:
- no painel, em **"Aprovações"**, no menu (o número ao lado mostra quantas esperam);
- na tela **"Aprovações do campo"** (`/campo/aprovacoes`), feita para o celular do administrador, com as partes **"Aprovações"**, **"Cadastros"** e **"Ajuda"** e o botão **"Sair"** no alto.

## Como filtrar e buscar na fila
- **No painel:** as partes **"Para conferir"**, **"Aprovadas"**, **"Recusadas"** e **"Todas"**. As que esperam aparecem da mais antiga para a mais nova, 20 por página.
- **Na tela "Aprovações do campo":** em **"Mostrar"**, escolha `Pendentes`, `Aprovados`, `Recusados` ou `Todos`; toque numa categoria de serviço para ver só ela; em **"Procurar"**, escreva nome, área, talhão ou produto (não precisa de acento); **"Atualizar"** busca o que chegou agora.

## Aviso de PIN bloqueado
Se alguém errar o PIN várias vezes, a tela **"Aprovações do campo"** mostra um aviso (a partir do **3º bloqueio** seguido). No **5º bloqueio**, a pessoa fica travada até você trocar o PIN dela em **"Equipe"** (no painel) ou em **"Cadastros"** (na tela do campo).

## Lembrete importante
Um lançamento que ainda não foi aprovado, ou que foi recusado, **não entra** no estoque, no desperdício nem no histórico. Só a aprovação grava a aplicação ou o serviço.

---

# Admin Ajuda - Painel do escritório

O painel é o sistema completo do administrador. O menu fica do lado esquerdo; no celular e em tela pequena, ele abre pelo botão **"Menu"**, no alto.

Ele funciona de dois jeitos:
- **Pela internet, com login:** é o endereço do site da fazenda. A primeira tela dá as boas-vindas e tem o botão **"Iniciar"**; depois vem o login (**"Funcionário"** ou **"Administrador"**). O login do administrador dura 12 horas. Dá para instalar como aplicativo.
- **Só no computador do escritório, sem login:** quem senta naquele computador usa tudo. Esse jeito nunca deve ser aberto para a internet.

## O que há no menu
- Sem grupo: **"Início"** e **"Aprovações"**.
- **"Campo"**: "Nova aplicação", "Serviços" e "Histórico".
- **"Galpão"**: "Estoque" e "Compras e notas".
- **"Relatórios"**: "Talhão e safra" e "Desperdício".
- **"Dinheiro"**: "Despesas" e "Folha" (a folha só aparece para o dono, pela internet).
- **"Ajustes"**: "Cadastros", "Equipe", "Correções", "Parâmetros" e "Cópia dos dados".
- No fim: **"Ajuda"** e, no pé do menu, o seu nome e o botão **"Sair"**.

## Aprovar pelo painel ou pelo celular
- **Pelo painel**, em **"Aprovações"**: cada lançamento já vem pronto para aprovar, e o formulário fica fechado em **"Corrigir antes de aprovar"** até você precisar dele.
- **Pelo celular do administrador**, na tela **"Aprovações do campo"** (`/campo/aprovacoes`): a mesma fila, com busca e filtro por categoria, e os cadastros do campo.

## Resumo das principais telas
- **"Nova aplicação":** escolha a área e só os talhões dela aparecem; **"Marcar todos desta área"**; a conta da aplicação aparece enquanto você digita (`1.000` é lido como mil; produto sólido não tem calda). Se der erro, o que você digitou continua na tela.
- **"Aprovações":** a fila do celular, da mais antiga para a mais nova. Em serviço sem produto não há dose nem calda, e o botão é **"Aprovar serviço"**. Se um valor estiver fora do comum, a tela pede para marcar **"Conferi"** antes de aprovar.
- **"Estoque":** saldo, quanto está planejado e quanto comprar de cada produto. **"Anotar entrada"** soma o que chegou ao galpão.
- **"Talhão e safra":** quanto de produto foi para cada talhão em cada safra.
- **"Desperdício":** a diferença entre o que foi pedido e o que foi aplicado.
- **"Histórico":** as aplicações registradas, com o motivo de cada alerta, e as últimas alterações feitas no sistema.
- **"Compras e notas":** compras, notas fiscais (XML da NF-e), preços e gastos.
- As telas de consulta têm o botão **"Imprimir"**, que sai limpo para o galpão ou para o agrônomo.

Veja o mapa completo de todas as abas e o guia de serviços do café, equipe e produção.

## No computador do escritório, sem login
Qualquer pessoa sentada naquele computador consegue usar tudo (inclusive trocar PIN). Deixe o computador protegido com a senha dele.

---

# Admin Ajuda - Recusar e motivos rápidos

Use a recusa quando não for seguro apenas corrigir o lançamento e for melhor o funcionário revisar e reenviar pelo celular.

## Como recusar
1. No fim do lançamento, toque em **"Recusar"**. Abre o campo do motivo, que é obrigatório: o funcionário lê esse texto em **"Meus"**, no celular.
2. Para ganhar tempo, toque em um dos motivos prontos (**"Quantidade errada"**, **"Talhão errado"**, lançamento repetido, faltou o produto ou **"Faltou alguém"**).
3. Ajuste o texto se precisar explicar melhor e toque em **"Recusar anotação"**.

## O que acontece depois
- O lançamento sai da fila e fica guardado nos recusados.
- Ele **não** baixa estoque e **não** entra nas contas do sistema.
- No celular, o funcionário vê o motivo e pode tocar em **"Corrigir e enviar de novo"**, o que cria um lançamento novo para você conferir.

---

# Admin Ajuda - Resolver Outros e aprovar

Em **"Aprovações"**, cada lançamento mostra o que o funcionário enviou pelo celular. Você pode **corrigir** talhões, serviço, equipamentos, produtos e quantidades antes de aprovar (no painel, em **"Corrigir antes de aprovar"**). O que veio do celular fica guardado para histórico.

## 1. Resolver itens "fora do cadastro" (Outro)
Quando o funcionário escolheu **Outro** no celular, o lançamento chega com um aviso em amarelo dizendo o que veio **fora do cadastro**.

**Na tela "Aprovações do campo"**, para cada item em amarelo há duas opções:
- **"Cadastrar e usar":** cria o item no cadastro na hora e já escolhe ele no lançamento.
- **"Já escolhi o certo na lista acima":** escolha o item que já existia e marque essa caixa.

**No painel**, escolha o item certo nas listas. Se ele ainda não existe, cadastre antes em **"Cadastros"**.

**Pessoa fora da equipe:** nas duas telas dá para cadastrar na hora (**"Cadastrar na equipe"** no celular, **`Cadastrar "<nome>" na equipe`** no painel) ou escolher alguém que já está na lista.

Não dá para aprovar enquanto sobrar item ou pessoa sem resolver.

## 2. Conferir campos obrigatórios
- **"Serviço":** obrigatório. Sem ele a aprovação não passa.
- **Calda por hectare (L/ha):** obrigatória **somente em serviços que usam produto** (aplicações). Serviços sem produto não pedem calda nem mexem no estoque. Quando o funcionário informou quantas bombas/tanques usou e os equipamentos têm a mesma capacidade em litros cadastrada, a tela já sugere o valor.
- **Quantidade e dose:** em serviços com produto, o funcionário envia o **total gasto** (`L`, `mL`, `kg` ou `g`), e o sistema divide pela área dos talhões selecionados para calcular a dose por hectare.
- **Vários equipamentos e pessoas:** a aprovação grava o serviço com a equipe (e a produção individual, quando houver) e, se o serviço usar produto, cria **uma** aplicação (para baixar o estoque uma única vez).

## 3. Aprovar (e "Aprovar mesmo assim")
- Toque em **"Aprovar aplicação"** (com produto) ou **"Aprovar serviço"** (sem produto).
- Se houver **valor fora do comum** (calda acima de 1.000 L/ha, dose 10 vezes a prevista, talhão acima de 500 ha ou aplicação igual no mesmo dia), aparece um aviso e o botão muda para **"Aprovar mesmo assim"**. Só confirme depois de checar se o número está certo de verdade. *(No painel, marque a caixa **"Conferi"**, que aparece junto com o aviso, e aprove de novo.)*
- **Trava contra aprovação dupla:** duplo clique ou duas abas abertas não criam duas aplicações. Se ocorrer erro ao gravar, o lançamento volta para a fila.

---

# Admin Ajuda - Serviços do café, equipe e produção

Passo a passo para configurar tipos de serviço, plantas por talhão, pessoas da equipe, aprovar serviços vindos do campo e acompanhar a produção na tela **"Serviços"** do **SystemAgro**.

## 1. Serviços (em "Cadastros")

No painel, abra **"Cadastros"** e a parte **"Serviços"**. Ela define como cada serviço do café aparece no celular e na aprovação.

### O que preencher em "Novo serviço"
- **"Nome do serviço"**.
- **"Categoria":** agrupa os serviços no celular e nos filtros.
- **"Usa produto e baixa do estoque":** marque se o serviço gasta produto do galpão (vira aplicação).
- **"Equipamento":** obrigatório, opcional ou não usa.
- **"Conta a produção em (opcional)":** a medida do que a equipe fez (ex.: `plantas`, `mudas`, `covas`, `sacas`). Sem ela, o celular não pede quantidade.

Regra obrigatória
Serviço que usa produto precisa de equipamento **obrigatório**.

### Tirar um serviço do celular sem apagar o histórico
1. Em **"Cadastros"**, parte **"Serviços"**, ache o serviço na lista.
2. Toque em **"Desativar"**. Para voltar, abra os serviços desativados, embaixo da lista, e toque em **"Reativar"**.
3. O serviço some do celular, mas **todo o histórico antigo** continua na tela **"Serviços"**.

---

## 2. Plantas do talhão (em "Cadastros" e "Correções")

1. Para um talhão novo, abra **"Cadastros"**, parte **"Talhões"**. Para um que já existe, toque em **"Corrigir"** na linha dele.
2. Preencha **"Quantas plantas (pés, opcional)"**.
3. Salve.

Com esse número, a tela **"Serviços"** mostra quanto do talhão já foi feito, em **"Por talhão"**.

---

## 3. Pessoas da equipe (em "Equipe")

A tela **"Equipe"** tem quatro partes:
- **"Usam o celular":** quem entra no aplicativo, com PIN. É ali que se cadastra trabalhador, troca o PIN e desativa.
- **"Equipe toda":** todo mundo que pode aparecer num serviço, com ou sem celular. Para quem não usa o celular, preencha **"Acrescentar pessoa"** com nome e vínculo (fixo, diarista ou empreita).
- **"Administradores":** quem entra no painel. Só o dono cria administrador e troca a senha deles.
- **"Minha senha":** para trocar a sua.

**"Desativar"** tira a pessoa das listas e mantém o que ela já fez. Os desativados ficam embaixo da lista, com **"Reativar"**.

Regra de segurança
**Zero salário** nesta tela. Não registre salário, diária em reais, CPF ou outros dados pessoais aqui.

---

## 4. Aprovar serviços

### Na tela "Aprovações do campo" (`/campo/aprovacoes`)
1. Cada lançamento começa com o serviço, os talhões, o dia e quem enviou.
2. Use as categorias e **"Procurar"** para achar um lançamento.
3. Serviço sem produto não mostra produto, dose nem calda. Confira serviço, talhão e equipe e toque em **"Aprovar serviço"**.
4. Em serviço que conta produção, a tabela traz a quantidade de cada pessoa. Corrija se precisar; a quantidade é **opcional**. O total da turma muda enquanto você digita.
5. **Pessoa fora da equipe:** toque em **"Cadastrar na equipe"** ou escolha **"É alguém da lista"**. Não dá para aprovar enquanto sobrar pessoa sem resolver.
6. **Recusar:** toque em **"Recusar"**, escolha um dos motivos prontos, ajuste o texto e toque em **"Recusar anotação"**.

### No painel, em "Aprovações"
- A mesma fila, com o formulário fechado em **"Corrigir antes de aprovar"**.
- Para pessoa fora da equipe, há o botão **`Cadastrar "<nome>" na equipe`** ou a lista de pessoas.
- Se um valor da aplicação estiver fora do comum, marque **"Conferi"** e aprove de novo.
- A busca e o filtro por categoria ficam só na tela **"Aprovações do campo"**.

---

## 5. Tela "Serviços" no painel

Mostra o andamento, as pessoas e os serviços já aprovados.

### Escolher o período
- Os atalhos **"Esta semana"**, **"Este mês"** e **"Esta safra"**.
- Para o resto, abra **"Outro período, serviço, talhão ou pessoa"**.

### O que aparece
- **"Por talhão":** quanto foi feito em cada talhão, e a parte do talhão que já foi feita quando ele tem o número de plantas e o serviço é contado em `plantas`, `mudas` ou `covas`.
- **"Por pessoa":** quanto cada um fez e em quantos dias, e quantos serviços ficaram sem quantidade.
- **"Por semana":** o que foi feito semana a semana.
- **"Todos os serviços do período":** a lista, do mais novo para o mais antigo. Quando o serviço usou produto, há um link para a aplicação.
- **"Baixar planilha"** leva os números para o Excel ou o Google Planilhas, e **"Imprimir"** sai pronto para o papel.

---

# Admin Ajuda - SystemAgro online e todas as abas do painel

Os dois jeitos de usar o **SystemAgro**, o mapa de todas as telas do painel e os cuidados de segurança do administrador.

## 1. Os dois jeitos de usar

### Pela internet, com login
- É o endereço do site da fazenda. A primeira tela diz **"Bem-vindo ao sistema AgroGestor"** e tem o botão **"Iniciar"**.
- Depois vem o login. No computador abre o do administrador; no celular, o do funcionário. No alto dá para trocar entre **"Funcionário"** e **"Administrador"**.
- O login do administrador dura **12 horas**. O funcionário fica logado no celular dele.
- Dá para instalar como aplicativo no celular ou no computador (botão **"Instalar neste aparelho"**).
- **Aparelho conhecido:** depois que você entra uma vez, alguém errando a sua senha em outro lugar não trava você no seu aparelho. O bloqueio do administrador para em **1 hora**, e continua valendo o limite de **20 erros por endereço de internet**.

### Só no computador do escritório, sem login
- Quem senta naquele computador usa tudo. Proteja o computador com senha.
- Esse jeito **nunca** deve ser aberto para a internet.

---

## 2. O menu
- Fica do lado esquerdo e mostra todas as telas. A tela aberta aparece marcada.
- No celular e em tela pequena, ele abre pelo botão **"Menu"**, no alto, e fecha em **"Fechar"** ou tocando fora.
- O número ao lado de **"Aprovações"** é quantas anotações do celular esperam a sua conferência.
- No pé do menu ficam o seu nome e o botão **"Sair"**.

---

## 3. Mapa de todas as telas

| Tela | Para que serve |
|---|---|
| `Início` | Abre em **"Hoje na fazenda"**: anotações para conferir, serviços da semana, o que falta no galpão, últimas aplicações e, quando já passou de um mês, o lembrete de guardar uma cópia dos dados. |
| `Aprovações` | O que veio do celular: aprovar, corrigir antes de aprovar ou recusar com motivo. |
| `Nova aplicação` | Anotar uma aplicação pelo escritório, com a conta de área, calda e produto aparecendo enquanto você digita. |
| `Serviços` | O que já foi aprovado, por talhão, por pessoa e por semana, com **"Baixar planilha"** e **"Imprimir"**. |
| `Histórico` | As aplicações, com o motivo de cada alerta, e as últimas alterações feitas no sistema. |
| `Estoque` | Saldo do galpão, planejado, quanto comprar e **"Anotar entrada"**. |
| `Compras e notas` | Compras, notas fiscais (XML da NF-e), gastos e preços por período. **"Trazer nota"** lê o XML. |
| `Talhão e safra` | Quanto de produto foi para cada talhão em cada safra. |
| `Desperdício` | A diferença entre o que foi pedido e o que foi aplicado, por produto, talhão e equipamento. |
| `Despesas` | Contas do mês, cheques esperando cair, o que vence nos próximos 7 dias e o resumo do ano. Traz e leva a planilha (arquivos .csv). |
| `Folha` | **Só pela internet e só para o dono.** Pede a senha de novo ao abrir e fecha sozinha depois de **10 minutos** parada. **Nunca escreva salário para o ajudante.** |
| `Cadastros` | Áreas, talhões, produtos, equipamentos e serviços. |
| `Equipe` | Quem usa o celular (PIN, desativar, reativar), a equipe toda, administradores e **"Minha senha"**. |
| `Correções` | Corrigir um registro vendo o antes e o depois, ou excluir o que não está em uso. |
| `Parâmetros` | Quanto a dose pode passar do pedido, chuva que obriga a reaplicar e fator de compra. Vale na hora. |
| `Cópia dos dados` | **"Baixar cópia"**: um arquivo com tudo o que está no sistema, para guardar fora dele. Uma por mês basta. |
| `Ajuda` | Perguntas comuns e o ajudante. |

---

## 4. Cuidados
- **Nunca** escreva para o ajudante: senha, PIN, CPF, salário ou chave de acesso.
- Ao trocar a senha ou desativar alguém em **"Equipe"**, a pessoa sai de todos os aparelhos na hora.
- Guarde a cópia dos dados fora do computador da fazenda (Google Drive, pendrive ou os dois). A folha, as senhas e os PINs não vão nela.
