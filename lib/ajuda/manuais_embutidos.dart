// GERADO POR `dart run tool/exportar_ajuda.dart` — NÃO EDITE À MÃO.
//
// Estes dois manuais são deliberadamente separados:
// - [manualTrabalhador]: vem só de `8 Ajuda do trabalhador/` no Obsidian.
// - [manualAdministrador]: vem só de `9 Ajuda do administrador/` no Obsidian.
library;

/// Manual compilado do trabalhador rural (celular `/`).
const String manualTrabalhador = r'''
# Ajuda - Índice do trabalhador

---

# Ajuda - Colheita do café

Para anotar quanto cada pessoa colheu no dia. Serve para `Colheita manual`, `Colheita com derriçadeira`, `Repasse` e `Varrição`. Uma pessoa só pode anotar a turma inteira.

## Passo a passo
1. No menu de baixo, toque em **"Anotar"** e escolha o dia (**"Hoje"**, **"Ontem"** ou a data no calendário).
2. Em **"O que você fez?"**, toque no serviço da colheita (ex.: `Colheita manual`).
3. Em **"Onde?"**, escolha a área e **um talhão só**.
4. Em **"Como você mediu?"**, toque em **"Alqueires"** ou em **"Quilos da balança"**. O celular lembra a sua escolha no dia seguinte.
5. Em **"Quem colheu e quanto?"**, toque no nome da pessoa e escreva quanto ela colheu. Meio alqueire se escreve `0,5`.
6. Toque em **"Conferir antes de enviar"**, confira nome por nome e toque em **"Está certo, enviar"**.

## Alqueires ou quilos da balança?
- **"Alqueires":** quando você contou os alqueires (ex.: `3` ou `3,5`).
- **"Quilos da balança":** quando você pesou. Escreva o número que a balança mostrou (ex.: `116`). Não precisa fazer conta: o sistema passa para alqueires com o peso do alqueire daquele talhão.
- Se o celular disser que o talhão **"ainda está sem o peso do alqueire"**, anote os quilos do mesmo jeito. A conta fica para o escritório.

## Por que um talhão por vez?
Porque o alqueire de um talhão pode pesar mais que o do outro. Se a turma colheu em dois talhões no mesmo dia, envie o primeiro e toque em **"Lançar o mesmo serviço em outro talhão"**: o dia e as pessoas continuam, e você escreve só os números do outro talhão.

## Muita gente na lista
- Com mais de 12 nomes aparece **"Buscar pessoa"**: escreva um pedaço do nome. Quem você já anotou continua anotado, mesmo quando some da vista. O **"Total da turma"**, embaixo, conta todo mundo.
- Chegou gente nova e o nome não está na lista: toque em **"Outra pessoa, fora da lista"**, escreva o nome e quanto colheu. Escreva o nome sempre do mesmo jeito.
- Na colheita, **"Você"** não vem marcado. Se você também colheu, toque no seu nome e escreva quanto.
- Não sabe quanto a pessoa colheu? Deixe em branco e avise o administrador, porque ela só recebe pelo que está anotado.

## Quanto cada um vai receber?
O celular mostra só quanto cada um colheu. O valor e o pagamento são com o administrador.

---

# Ajuda - Conferir e enviar

Depois de preencher a tela **"Anotar serviço"**, toque em **"Conferir antes de enviar"**.

## Nada foi enviado ainda
Na tela **"Confira antes de enviar"**, o aplicativo mostra:
- os **avisos**, quando algum número parece errado (ex.: muito acima do resto da turma ou maior que o total de plantas do talhão). Eles não travam o envio;
- o **resumo**: serviço, dia, área, talhão, quem trabalhou, equipamento e produto quando houver, observação, quantas fotos vão junto e o que foi marcado como **Outro**;
- a tabela **"Quem trabalhou"** com **"Quanto fez"** cada pessoa e o **"Total da turma"** (quando o serviço conta produção).

- **Se encontrou algum erro:** toque em **"Voltar e corrigir"**. Você volta para o formulário sem perder nada.
- **Se está tudo certo:** toque em **"Está certo, enviar"**.

Toque duplo no botão está protegido: mesmo se tocar duas vezes sem querer, o aplicativo não envia duplicado.

## Depois de enviar
- Se você fez o mesmo serviço em outro talhão, toque em **"Lançar o mesmo serviço em outro talhão"** (copia serviço, dia e pessoas, e zera talhão e quantidades). As fotos não vão junto: se precisar, tire outra.
- O recado verde no alto da tela diz o que aconteceu: **"Enviado para o administrador conferir."** ou **"Guardado no celular. Vai sozinho quando tiver sinal."**
- Na aba **"Meus"** ele fica como **"Esperando aprovação"**.
- Se tem foto, ela vai depois da anotação, sozinha. O administrador já pode conferir enquanto ela não chega.
- Ele **ainda não muda o estoque** até o administrador conferir e **aprovar**.
- Se você usou algum **Outro** ou **"Outra pessoa"**, o administrador resolve (cadastra ou escolhe o certo) antes de aprovar.
- Se algo estiver errado, o administrador pode **corrigir** ou **recusar** com um motivo — e você vê tudo na aba **Meus**.

---

# Ajuda - Dúvidas rápidas na roça e palavras da fazenda

Guia rápido para ligar o jeito de falar na roça com os nomes do app **SystemAgro** (tela **"Anotar serviço"**).

---

## Palavras da roça → termo no app

| Como se fala na roça | Como aparece no SystemAgro |
| --- | --- |
| remédio, veneno, defensivo, foliar, adubo | **Produto** |
| bomba, costal, trator, pulverizador, drone | **Equipamento** |
| pé de café, pés, plantas | `plantas` |
| muda | `mudas` |
| cova | `covas` |
| carreira, rua | `linhas` |
| café colhido, medida, balança | `alqueires` ou **"Quilos da balança"** |
| diarista, turma, empreita | pessoas da equipe / **"Outra pessoa"** |
| não tem sinal, caiu a internet | fila guardada no celular + **"Enviar agora"** |
| menu de baixo | 3 botões: **"Anotar"**, **"Meus"** e **"Ajuda"** |
| trocar de pessoa no celular | botão **"Sair"**, no alto da tela |

---

## Respostas curtas para perguntas do dia a dia

**"Onde anoto o veneno / remédio / adubo?"**
Em **"Anotar serviço"**, toque em um serviço da parte `Aplicação` (ex.: `Pulverização`, `Adubação`, `Formicida`). O campo **Produto** aparece só nesses serviços.

**"Usei a bomba costal / trator / drone. Onde marco?"**
Em **Equipamento**. Quando for opcional, ele fica fechado em **"Usou equipamento? (opcional)"** — é só tocar para abrir e marcar.

**"Fiz 12 carreiras / ruas de roçada. Coloco onde?"**
Em `Tratos culturais` → `Roçada`, marque um talhão só e digite `12` no campo de `linhas` da pessoa.

**"Colhi tantos alqueires / quilos. Coloco onde?"**
Em `Colheita`, marque um talhão só. Em **"Como você mediu?"**, escolha **"Alqueires"** ou **"Quilos da balança"**, toque no nome da pessoa e escreva o número. Se você só contou em pano, lata ou balaio, pergunte ao administrador quanto isso dá em alqueires.

**"Arranquei / desbrotei tantos pés de café. Coloco onde?"**
Em `Tratos culturais` → `Desbrota`, marque um talhão só e digite o número em `plantas`.

**"Plantei mudas / fiz covas. Qual unidade?"**
Para plantio, a unidade é `mudas` (e `covas` quando o serviço pedir covas).

**"A turma de diarista / empreita trabalhou sem celular. Como anoto?"**
Marque quem já está na lista da equipe (mesmo sem celular). Se não estiver na lista, use **"Outra pessoa"** — dá para colocar várias, uma para cada pessoa. Se você não trabalhou junto, desmarque **"Você"**.

**"Caiu a internet / estou sem sinal. Perdi o lançamento?"**
Não. Fica guardado na fila do celular. Quando o sinal voltar, sobe sozinho ou no botão **"Enviar agora"**. **Nunca apague os dados do navegador enquanto houver lançamento guardado.**

**"O que tem no menu de baixo?"**
Os 3 botões: **"Anotar"** (anotar serviço), **"Meus"** (ver e corrigir lançamentos) e **"Ajuda"** (tirar dúvidas). O **"Sair"**, para trocar de pessoa no celular, fica no alto da tela.

---

## Dose, mistura, receita ou produto para praga/doença

Se perguntarem:
- qual remédio/veneno usar;
- qual dose colocar;
- como misturar calda ou receita;
- o que aplicar para praga ou doença.

Não é possível indicar produto, dose, mistura ou receita para a lavoura pelo aplicativo. Antes de aplicar, confirme sempre com o agrônomo ou com o administrador da fazenda.

---

# Ajuda - Entrar e PIN

## Como entrar no aplicativo
1. Na tela de boas-vindas, toque em **"Iniciar"**.
2. Na tela **"Quem é você?"**, toque no seu nome.
3. Digite seu **PIN (6 números)**. Para conferir o que digitou, toque em **"Mostrar"**.
4. Toque em **"Entrar"**.

Se abrir a tela do administrador, toque em **"Funcionário"**, no alto.

## Toquei no nome errado
Toque no botão **Não sou eu** para voltar à lista de nomes e escolher o seu.

## Esqueci meu PIN ou apareceu bloqueio
- **No celular onde você já entrou** (mesmo navegador, sem limpar os dados), o bloqueio da conta não vale. Errar o PIN 5 vezes ali bloqueia só aquele celular: **15 minutos**, depois **30 minutos**, **1 hora** e assim por diante, sem travar de vez. A mensagem é: "Acesso bloqueado neste aparelho por errar o PIN 5 vezes. Tente de novo depois das HH:MM."
- **Em outro celular, em outro navegador, depois de limpar os dados do navegador ou depois que o administrador troca o PIN**, valem as regras da conta: 5 erros bloqueiam por **15 minutos**, o tempo dobra a cada bloqueio seguido e, no **5º bloqueio**, trava até o administrador trocar o PIN.
- Trocar o PIN faz o celular deixar de ser conhecido: você entra uma vez com o PIN novo e ele volta a ser conhecido.
- Se você esqueceu o PIN, fale com o administrador para cadastrar um novo (ele nunca precisa saber seu PIN antigo, e você não deve mandar PIN para ninguém por mensagem).

## Duas pessoas usando o mesmo celular
Quando terminar de anotar e conferir na aba **"Meus"**, toque em **"Sair"**, no alto da tela, ao lado do seu nome. Assim a próxima pessoa entra com o próprio nome e PIN.

## Aparelho conhecido
Depois que você entra uma vez no celular, o **SystemAgro** reconhece aquele aparelho como conhecido (no mesmo navegador, sem limpar os dados). Assim, se outra pessoa ficar errando seu PIN fora dali, você continua conseguindo entrar no seu próprio celular.

## Meu nome não aparece na lista
Toque em **Tentar de novo** se a internet estiver voltando. Se continuar sem aparecer, peça para o administrador cadastrar você na fazenda.

---

# Ajuda - Lançar serviço e produção

O app se chama **SystemAgro**. No celular, o título da tela principal é **"Anotar serviço"**.

Você usa essa tela para anotar serviços do café (desbrota, poda, colheita, roçada, plantio, pulverização, adubação e outros) e, quando o serviço pede, a produção de cada pessoa.

O menu de baixo tem 3 botões: **"Anotar"**, **"Meus"** e **"Ajuda"**. O **"Sair"** fica no alto da tela.

---

## Passo 1 — "O que você fez?"

1. Os serviços aparecem separados por categoria:
   - `Colheita`
   - `Tratos culturais`
   - `Aplicação`
   - `Plantio`
   - `Pós-colheita`
   - `Manutenção`
   - `Outros`
2. Toque no serviço que você fez (ex.: desbrota, poda, roçada, colheita, pulverização). A lista fecha e fica só o serviço escolhido. Para mudar, toque em **"Trocar"**.
3. Se não achar o serviço na lista, toque em **"Outro serviço"** e escreva o nome do serviço.

---

## Passo 2 — Onde

1. Escolha a área da fazenda.
2. Marque um ou mais talhões daquela área.
3. Trabalhou em mais de uma área? Marque os talhões da primeira e depois escolha a outra: os que você já marcou continuam valendo, e aparecem escritos embaixo da lista. Na colheita é um talhão por vez.

---

## Passo 3 — Quem trabalhou e quanto cada um fez

1. A lista mostra toda a equipe, incluindo quem não tem celular (diarista ou empreita).
2. **"Você"** já vem marcado (menos na colheita). Se você só lançou para a turma e não trabalhou no serviço, pode desmarcar **"Você"**.
3. Marque todas as pessoas que trabalharam junto.

### Várias "Outra pessoa"

- Se trabalhou gente fora da lista (ex.: diaristas), toque em **"Outra pessoa, fora da lista"**.
- Dá para acrescentar **mais de uma pessoa** fora da lista.
- Cada uma tem seu campo de nome e sua quantidade (opcional).

---

## Regra da quantidade (muito importante!)

A caixa de quantidade **só aparece** nos serviços que contam produção:

| Serviço | Categoria | Unidade de produção |
| --- | --- | --- |
| Pulverização | `Aplicação` | sem medida (usa produto) |
| Adubação | `Aplicação` | sem medida (usa produto) |
| Formicida | `Aplicação` | sem medida (usa produto) |
| Desbrota | `Tratos culturais` | `plantas` |
| Poda | `Tratos culturais` | `plantas` |
| Capina manual | `Tratos culturais` | `linhas` |
| Roçada | `Tratos culturais` | `linhas` |
| Plantio e replantio | `Plantio` | `mudas` |
| Arruação | `Colheita` | `linhas` |
| Colheita manual | `Colheita` | `alqueires` |
| Colheita com derriçadeira | `Colheita` | `alqueires` |
| Repasse | `Colheita` | `alqueires` |
| Varrição | `Colheita` | `alqueires` |
| Terreiro | `Pós-colheita` | `horas` |

- **NÃO é obrigatória:** se você não souber o número, pode deixar em branco e enviar mesmo assim.
- **Serviço de aplicação de insumo** (`Pulverização`, `Adubação`, `Formicida`) **não mostra** caixa de quantidade de produção.

### Com 2 ou mais talhões marcados

- Na colheita só dá para marcar um talhão por vez, porque cada talhão tem o seu peso de alqueire.
- Se você marcar **2 ou mais talhões**, as caixas de quantidade somem.
- Aparece o aviso: **"Para anotar quanto cada um fez, marque um talhão só."**
- **Nada é apagado:** se você desmarcar o talhão a mais e ficar com 1 talhão só, os números que você já digitou voltam.

### Total da turma

- O total soma **só quem tem número** preenchido.
- Se ninguém tiver número preenchido, o app **não mostra total**.

---

## Produtos e equipamentos

- Produtos e equipamentos **só aparecem quando aquele serviço pede**.
- Quando o equipamento é opcional, ele aparece fechado em **"Usou equipamento? (opcional)"**. Toque nele só se quiser informar.
- Campos de **chuva** e **tanques** só aparecem em serviço com produto.

---

## Conferir antes de enviar

Na tela de conferência você vê:

- Os **avisos**, que não travam o envio (por exemplo: número muito acima do resto da turma ou maior que as plantas do talhão). Confira com atenção; se estiver certo, pode enviar.
- O **resumo** com serviço, dia, área e talhão.
- A tabela **"Quem trabalhou"**, com a quantidade de cada um e o total da turma, se houver.

---

## Depois de enviar

- Se você fez o mesmo serviço em outro talhão, toque no botão **"Lançar o mesmo serviço em outro talhão"**.
- Ele copia o **serviço**, o **dia** e as **pessoas**.
- E zera o **talhão** e as **quantidades** para você preencher o próximo rapidinho.

---

## Errou a quantidade?

- **Antes de enviar:** toque em **"Voltar e corrigir"** e mude o número.
- **Depois de enviado (se for recusado):** vá em **"Meus"** → toque em **"Corrigir e enviar de novo"**, ajuste o número e envie outra vez.

---

## Aparelho conhecido

- No celular onde você já entrou (mesmo navegador, sem limpar os dados), o bloqueio da conta não vale. Errar o PIN 5 vezes ali bloqueia só aquele celular: 15 minutos, depois 30 minutos, 1 hora e assim por diante, sem travar de vez. A mensagem é: "Acesso bloqueado neste aparelho por errar o PIN 5 vezes. Tente de novo depois das HH:MM."
- Em outro celular, em outro navegador, depois de limpar os dados do navegador ou depois que o administrador troca o PIN, valem as regras da conta: 5 erros bloqueiam por 15 minutos, o tempo dobra a cada bloqueio seguido e, no 5º bloqueio, trava até o administrador trocar o PIN.
- Trocar o PIN faz o celular deixar de ser conhecido: você entra uma vez com o PIN novo e ele volta a ser conhecido.

---

# Ajuda - Meus lançamentos e recusados

Toque em **"Meus"** no menu de baixo para abrir **"Meus lançamentos"** e acompanhar tudo o que você anotou.

## Filtros
No alto da lista há os botões **"Todos"**, **"No celular"**, **"Esperando"**, **"Aprovados"** e **"Recusados"**. Eles aparecem quando há dois lançamentos ou mais.

## O que significa cada situação
- **"No celular, falta enviar":** ainda não saiu do celular porque estava sem sinal. Vai sozinho quando o sinal voltar ou no botão **"Enviar agora"**.
- **"Esperando aprovação":** já foi enviado e espera a conferência do administrador.
- **"Aprovado":** o administrador conferiu e o serviço ou a aplicação entrou no sistema.
- **"Recusado":** o administrador não aprovou e escreveu o motivo (ex.: medida errada, talhão faltando, produto trocado).
- **"Não foi aceito":** o sistema não aceitou o que foi enviado. Leia o motivo, corrija e envie de novo.

## Como corrigir um lançamento recusado
1. Abra a aba **Meus**.
2. Encontre o lançamento marcado como **Recusado** e leia o motivo.
3. Toque em **Corrigir e enviar de novo**.
4. O formulário abre já preenchido com o que você tinha mandado. Ajuste só o que precisa corrigir.
5. Toque em **Conferir antes de enviar** e depois em **Está certo, enviar**.

O lançamento antigo recusado continua no histórico só para registro, e o corrigido vai como um novo pedido pendente para aprovação. As fotos ficam no antigo: se o administrador precisar delas, tire de novo.

Se a situação é **"Não foi aceito"**, toque em **"Abrir para corrigir"**: nesse caso as fotos continuam na anotação.

## As fotos em "Meus"
Quando todas as fotos chegaram, aparece quantas são ao lado de **"Esperando aprovação"**. Se ainda faltam, a linha diz quantas faltam mandar.

---

# Ajuda - Perguntas frequentes

Respostas curtas para as dúvidas mais comuns na roça.

1. **Posso colocar duas áreas no mesmo lançamento?**
   Sim, menos na colheita. Marque os talhões da primeira área, escolha a outra em **"Área da fazenda"** e marque os dela. Se quiser anotar quanto cada pessoa fez em cada talhão, faça um lançamento para cada um.
2. **Por que meus talhões sumiram quando troquei a área?**
   Porque a lista mostra só os talhões da área escolhida. Os que você marcou antes continuam marcados: eles aparecem escritos embaixo da lista. Só saem se você escolher **"Outra área (não está na lista)"**.
3. **E se o talhão, produto, equipamento, serviço ou pessoa não estiver na lista?**
   Escolha **"Outro"** (ou **"Outra pessoa, fora da lista"** para pessoas, e **"Outro serviço"** para serviço) e escreva o nome. O administrador resolve antes de aprovar.
4. **Duas pessoas trabalharam juntas. Cada uma precisa lançar?**
   Não. Basta uma pessoa lançar e marcar todos em **"Quem trabalhou"**. **"Você"** já vem marcado para facilitar (menos na colheita), mas pode ser desmarcado se você só anotou para a turma e não trabalhou no serviço.
5. **No campo de produto, coloco a dose por hectare ou o total gasto?**
   Coloque **quanto gastou no total** (na aplicação inteira) e confira a **Medida** (`L`, `mL`, `kg` ou `g`). O app calcula a dose por hectare sozinho.
6. **Apareceu aviso de dose muito alta. Travou o envio?**
   Não travou. É só para você conferir a vírgula, a medida (`mL` vs `L`, `g` vs `kg`) e se marcou todos os talhões. Se estiver certo mesmo, pode enviar.
7. **Sem internet, perco o que anotei?**
   Não. Fica guardado na fila do celular e envia sozinho quando o sinal voltar (ou em **"Enviar agora"**). Não limpe os dados do navegador enquanto faltar enviar.
8. **Enviei com erro. E agora?**
   Se ainda não foi aprovado, avise o administrador — ele pode corrigir ou recusar. Se for recusado, vá em **"Meus"** e toque em **"Corrigir e enviar de novo"**.
9. **Choveu depois que apliquei. Onde anoto?**
   Em **"Mais detalhes (opcional)"** *(aparece em serviços com produto)* -> **Choveu depois de aplicar?** = **Sim** -> informe **Quantas horas depois choveu?**.
10. **Toquei duas vezes em "Está certo, enviar". Vai duplicar?**
    Não. O botão tem proteção contra toque duplo e cada lançamento tem um código único.
11. **Errei o PIN e bloqueou. O que faço?**
    No celular onde você já entrou (mesmo navegador, sem limpar os dados), errar o PIN 5 vezes bloqueia só aquele celular (15 min, 30 min, 1 h e assim por diante, sem travar de vez). Em outro celular, navegador limpo ou depois de trocar o PIN, valem as regras da conta: 5 erros bloqueiam por 15 min, o tempo dobra a cada bloqueio seguido e no 5º bloqueio trava até o administrador trocar o PIN.
12. **Posso perguntar ao ajudante qual produto ou dose devo usar na lavoura?**
    Não. O ajudante só explica como usar o aplicativo. Para saber qual é a receita ou a dose, fale com o agrônomo ou com o administrador. Para saber onde escrever a receita, veja a parte **Receita: quanto produto vai na água**.
13. **Como lançar desbrota da turma?**
    Em **"Anotar serviço"**, toque em `Desbrota`, na parte `Tratos culturais`. Escolha a área e marque **um talhão só**. Marque quem trabalhou (pode desmarcar **"Você"** se não trabalhou) e anote as `plantas` de cada um.
14. **Posso deixar a quantidade em branco?**
    Sim. A quantidade **não é obrigatória**. Se não souber o número, pode deixar em branco e enviar. O total da turma soma só quem tem número (se ninguém tiver, não mostra total).
15. **Marquei 2 talhões na desbrota e as caixas de quantidade sumiram. E agora?**
    É normal. Aparece o aviso **"Para anotar quanto cada um fez, marque um talhão só."** O que você já digitou não foi apagado: se desmarcar o talhão a mais e ficar com 1 só, os números voltam.
16. **Errei a quantidade de uma pessoa. Como corrijo?**
    Antes de enviar, toque em **"Voltar e corrigir"** e mude o número. Depois de enviado, se for recusado, vá em **"Meus"** → **"Corrigir e enviar de novo"**.
17. **Fiz o mesmo serviço em dois talhões. Preciso digitar tudo de novo?**
    Na colheita, faça um lançamento para cada talhão. Nos outros serviços, se não precisar anotar produção separada por talhão, marque os dois no mesmo lançamento, mesmo que sejam de áreas diferentes (as caixas de quantidade ficam escondidas). Se precisar anotar quanto cada um fez por talhão, envie o primeiro talhão e depois toque em **"Lançar o mesmo serviço em outro talhão"** — ele copia o serviço, o dia e as pessoas, e zera talhão e quantidades.
18. **Trabalharam várias pessoas sem celular (diaristas ou empreita). Como anoto todas?**
    Se estiverem na lista da equipe, é só marcar. Para quem não está na lista, use **"Outra pessoa, fora da lista"** — dá para acrescentar várias pessoas fora da lista, cada uma com nome e quantidade opcional.
19. **Como anoto a colheita da turma?**
    Em **"Anotar serviço"**, toque no serviço da colheita, escolha a área e **um talhão só**. Em **"Como você mediu?"**, toque em **"Alqueires"** ou **"Quilos da balança"**. Depois toque no nome de cada pessoa e escreva quanto ela colheu.
20. **Pesei na balança. Preciso passar para alqueires?**
    Não. Toque em **"Quilos da balança"** e escreva o peso. O sistema faz a conta com o peso do alqueire daquele talhão.
21. **Posso mandar uma foto junto com a anotação?**
    Sim, até três. No fim da tela **"Anotar serviço"**, toque em **"Tirar foto"**. Serve para mostrar a praga, o rótulo do produto ou o que quebrou.
22. **A foto não foi. Perdi a anotação?**
    Não. A anotação vai na frente. A foto fica no celular e vai sozinha quando o sinal melhorar, ou em **"Enviar agora"**.
23. **Usei dois equipamentos no mesmo serviço. Como anoto?**
    Marque os dois em **"Qual equipamento?"**. Se souber quantos hectares cada um fez, escreva em **"Observação"**.

---

# Ajuda - Preencher aplicação

Em **"Anotar"**, no menu de baixo, você preenche a tela **"Anotar serviço"** logo depois do trabalho. O rascunho fica salvo sozinho no celular: se fechar a página ou a bateria acabar, ao voltar aparece o aviso *"Continuando o que você começou a anotar"*. Para apagar o rascunho e recomeçar, toque em **"Começar do zero"**.

Os campos se ajustam ao serviço escolhido.

## Passo a passo
1. **Dia:** use os atalhos **"Hoje"** ou **"Ontem"**, ou escolha a data no calendário.
2. **"O que você fez?":** toque no serviço (eles aparecem separados por categoria: `Colheita`, `Tratos culturais`, `Aplicação`, `Plantio`, `Pós-colheita`, `Manutenção` e `Outros`). Para mudar, toque em **"Trocar"**. Se não estiver na lista, escolha **"Outro serviço"** e escreva qual foi (e, se quiser, a medida da produção).
3. **"Onde?":** escolha a **"Área da fazenda"** e responda **"Quais talhões?"**.
4. **"Quem trabalhou?":** marque todos que trabalharam no serviço. **"Você"** já vem marcado (menos na colheita), mas pode ser desmarcado se você só lançou para a turma. Para quem não estiver na lista, use **"Outra pessoa, fora da lista"** (pode incluir várias pessoas). Em serviços que contam produção e com 1 talhão marcado, aparece o campo de quantidade de cada pessoa (opcional).
5. **"Qual produto e quanto gastou?"** *(só aparece em serviços que usam produto, ou opcionalmente em "Outro serviço")*: escreva o **Total de calda, água mais produto (L)**, se o produto vai na água, escolha o **Produto**, informe **Quanto gastou no total** e a **Medida** (`L`, `mL`, `kg` ou `g`). Se você tem a receita, o celular faz a conta: veja a parte **Receita: quanto produto vai na água**. Para incluir outro produto, toque em **"Mais um produto"**. Para remover um produto adicionado sem querer, toque em **"Tirar este produto"**.
6. **"Qual equipamento?"** *(só aparece quando o serviço pede; quando for opcional, fica fechado em "Usou equipamento? (opcional)")*: marque um ou mais equipamentos (trator, drone, bomba costal...). Se usou equipamento fora da lista, marque **"Outro"** e escreva (ex.: *bomba emprestada do vizinho*).
7. **Mais detalhes (opcional):** em serviços com produto, informe **Quantas bombas ou tanques** e se **Choveu depois de aplicar?** (e quantas horas depois). Em qualquer serviço, há o campo **Observação** para o administrador.
8. **Foto (se quiser):** veja abaixo como tirar.
9. Toque em **"Conferir antes de enviar"**.

## Tirar foto
Serve para mostrar a praga, o rótulo do produto ou o que quebrou. Não é obrigatório.
1. No fim da tela **"Anotar serviço"**, toque em **"Tirar foto"**.
2. Tire a foto. Ela aparece pequena na tela.
3. Para tirar mais, toque em **"Tirar outra foto"**. Cabem três em cada anotação.
4. Se a foto não ficou boa, toque em **"Apagar esta foto"** e tire de novo.

A anotação vai na frente e a foto vai depois, sozinha, quando o sinal deixar. Se o celular estiver cheio e não guardar a foto, a tela avisa: pode mandar a anotação sem ela.

## Dica do botão Voltar
No celular, apertar o botão Voltar volta de tela dentro do aplicativo em vez de fechar o site.

---

# Ajuda - Produtos, medidas e avisos

Os campos de **produto**, **bombas/tanques** e **chuva** só aparecem nos serviços que usam produto (como `Pulverização`, `Adubação` e `Formicida`), ou opcionalmente em **"Outro serviço"**.

## Informe o TOTAL gasto, não a dose por hectare
No campo **Quanto gastou no total**, coloque tudo o que foi gasto na aplicação inteira dos talhões marcados.
- Exemplo: se usou **1,5 litro** no total, digite `1,5` e escolha a **Medida** `L`.
- O próprio sistema faz a conta e mostra quanto isso dá por hectare nos talhões marcados.
- Medidas disponíveis: **L** (litro), **mL** (mililitro), **kg** (quilo) e **g** (grama).
- Atenção à vírgula: `1,5` L é diferente de `15` L, e `300` mL é diferente de `300` L.

## Receita: quanto produto vai na água
Cada produto tem a receita dele, e ela é opcional. O celular faz a conta:
1. Em **Total de calda, água mais produto (L)**, some todos os tanques.
2. No produto, em **Receita (se tiver)**, escreva a quantidade e a **Medida**. Em **"A cada"**, escolha **"1.000 litros de água"** ou **"100 litros de água"**.
3. A tela diz quanto dá. Exemplo: 5 litros a cada 1.000 litros, em 2.000 L de calda, dá 10 L.
4. **Quanto gastou no total** se preenche sozinho com essa conta. Se gastou diferente, escreva o que gastou de verdade: vale o que você escrever.
- Se não souber o total de calda, escreva **Quantas bombas ou tanques**: quando o equipamento tem a capacidade cadastrada, o celular usa os tanques cheios na conta.
- Adubo que não vai na água não tem receita nem calda: deixe os dois em branco.

## Vários produtos na mesma aplicação
Se misturou mais de um produto na mesma aplicação:
1. Preencha o primeiro produto normalmente.
2. Toque em **"Mais um produto"**.
3. Preencha o próximo produto e a medida dele.
4. Se adicionou uma linha por engano, toque em **Tirar este produto**.

## O que significam os avisos de valor fora do comum
O aplicativo avisa quando um número parece ter um zero a mais ou vírgula errada:
- **Mais de 50 L ou kg por hectare** (ou **mais de 1.000 kg por hectare** no caso de adubo e corretivo sólidos): confira se você digitou o **total certo**, a **medida certa** (`mL` em vez de `L`, `g` em vez de `kg`) e se marcou **todos os talhões** onde aplicou.
- **Data com mais de um mês atrás:** confira se o dia e o mês estão certos.
- **Calda acima de 1.000 L/ha**, **dose 10 vezes a prevista** ou **dose menor que 1 mL ou 1 g por hectare**: o administrador também verá o aviso na aprovação.

Os avisos **não bloqueiam** o envio — eles só pedem para você conferir com atenção antes de tocar em **Está certo, enviar**.

## Bombas/tanques e chuva
- Em **Quantas bombas ou tanques**, anote quantos tanques/bombas cheios foram gastos (ex.: `2`). Esse campo é opcional, mas ajuda o administrador a conferir a calda.
- Em **Choveu depois de aplicar?**, se escolher **Sim**, diga **Quantas horas depois choveu?** (ex.: `2,5`). Se choveu em menos de 3 horas, aparece um aviso lembrando que pode ter impacto no serviço.

## Importante: dúvidas de receita ou dose
O ajudante do app **não recomenda produto nem dose**. Se já lhe passaram a receita, escreva em **Receita (se tiver)**, e o celular calcula quanto produto dá. Para saber quanto aplicar ou se precisa reaplicar depois da chuva, confirme com o **agrônomo** ou o **administrador**.

---

# Ajuda - Sem sinal e fila

O **SystemAgro** foi feito para funcionar na roça mesmo quando a internet cai.

## Como saber se está com internet
- **Com sinal** não aparece nada: é só anotar e enviar.
- **Sem sinal** aparece o aviso amarelo **"Sem sinal. O que você anotar fica guardado no celular."**

## Enviei sem sinal — perdi o lançamento?
**Não.** Tudo o que você confirma em **Está certo, enviar** sem internet fica guardado numa fila dentro do próprio celular.
- Um aviso amarelo no alto da tela mostra quantas anotações estão guardadas no celular, e o número aparece também em **"Meus"**.
- Quando o sinal voltar, o aplicativo envia **sozinho**.
- Se quiser forçar o envio assim que o sinal voltar, toque no botão **Enviar agora**.
- Cada lançamento tem um código próprio no celular: mesmo se o sinal cair bem no meio do envio, **não grava duas vezes**.

## E as fotos?
- A anotação sempre vai primeiro. As fotos vão depois, uma por vez.
- Com sinal fraco a foto pode demorar. Aparece um aviso no alto dizendo quantas faltam mandar, e em **"Meus"** também. Não precisa ficar esperando: elas vão sozinhas.
- Se parou no meio, o aplicativo tenta de novo depois de alguns minutos, quando o sinal volta ou quando você toca em **"Enviar agora"**.
- Pode anotar outro serviço enquanto a foto não foi: a anotação nova passa na frente.
- Se você tocar em **"Sair"** com foto faltando, ela fica guardada e vai quando você entrar de novo naquele celular.

## Fechei a página ou acabou a bateria no meio da anotação
O que você estava digitando fica salvo como rascunho no celular. Ao abrir de novo, o aplicativo continua de onde você parou.

## Servidor fora do ar
Se aparecer erro temporário do servidor, o aplicativo também mantém o lançamento guardado na fila do celular e envia sozinho quando voltar (ele não marca como recusado).

## Cuidado importante
Enquanto houver aviso de anotação ou de foto guardada no celular, **não apague os dados/cache do navegador** do celular, senão o que ainda não subiu pode se perder. Espere enviar com sinal.

---

# Ajuda - Área, talhões e Outro

## Uma área ou mais
- Primeiro você escolhe a **Área da fazenda**.
- Só aparecem os **talhões daquela área**.
- **Trabalhei em duas áreas:** marque os talhões da primeira e depois escolha a outra. Os que você já marcou continuam valendo, e a tela escreve embaixo da lista quais são e de que área.
- Para marcar todos os talhões da área escolhida de uma vez, toque em **Marcar todos**. Na colheita é um talhão por vez.
- **Área que não está na lista** vai num lançamento só dela: ao escolher essa opção, os talhões marcados antes são desmarcados, e a tela avisa.

## Vários equipamentos e várias pessoas
Um mesmo lançamento pode ter:
- **mais de uma pessoa** (em **"Quem trabalhou?"**). **"Você"** já vem marcado para facilitar (menos na colheita), mas pode desmarcar **"Você"** se você apenas registrou para a turma e não trabalhou no serviço;
- **mais de um equipamento** (em **"Qual equipamento?"**, quando o serviço usar equipamento). Se você sabe quantos hectares cada um fez, escreva em **"Observação"**: o administrador precisa disso para aprovar.

Não precisa criar um lançamento repetido para cada colega que ajudou no mesmo serviço.

## O que é a opção "Outro" / "Outra pessoa" e quando usar
Quando algo ainda não estiver cadastrado na lista do celular:
- **O que você fez? (serviço)** -> toque em **"Outro serviço"** e escreva *Qual serviço?* (e, se quiser, escolha a *Medida da produção (opcional)*).
- **Área da fazenda** -> escolha **"Outra área (não está na lista)"** e escreva *Nome da área*.
- **Talhão** -> escolha **Outro** e escreva *Nome do talhão*.
- **Quem trabalhou** -> toque em **"Outra pessoa, fora da lista"** para adicionar uma ou mais pessoas fora da lista, cada uma com nome e quantidade (opcional).
- **Produto** *(quando o serviço usa produto)* -> escolha **Outro** e escreva *Nome do produto*.
- **Equipamento** *(quando o serviço usa equipamento)* -> escolha **Outro** e escreva *Nome do equipamento*.

### O que acontece quando uso "Outro" ou "Outra pessoa"?
- O lançamento é enviado normalmente, marcado como fora do cadastro.
- Antes de aprovar, o administrador resolve cada item fora do cadastro (cadastra o novo item ou escolhe o item certo da lista).
- No caso de **"Outra pessoa"**, o administrador precisa **cadastrar a pessoa na equipe** ou escolher quem já está cadastrado antes de finalizar a aprovação.
''';

/// Manual compilado do administrador (`/aprovacoes` e painel do escritório).
const String manualAdministrador = r'''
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
6. **Funcionários com acesso ao celular:** nome e **PIN de 6 números**. No painel fica em **"Equipe"**, na parte **"Usam o celular"**; na tela do campo, em **"Funcionários com acesso ao celular"**. É ali também que se troca o PIN de quem esqueceu ou travou. Para dar o celular a várias pessoas que já estão na equipe, marque todas em **"Equipe toda"** e toque em **"Dar acesso ao celular"**.

## Bloqueios e troca de PIN
- **No aparelho onde a pessoa já entrou** (mesmo navegador, sem limpar os dados), o bloqueio da conta não vale: 5 erros bloqueiam só aquele aparelho (15 min, 30 min, 1 h e assim por diante, sem travar de vez).
- **Em outro aparelho, navegador limpo ou depois de trocar o PIN**, 5 erros seguidos bloqueiam a conta (15 min -> 30 min -> 1 h -> 2 h) e, no **5º bloqueio**, o trabalhador trava até você trocar o PIN.
- **Administrador nunca trava de vez:** o bloqueio dele para em **1 hora**. O limite de **20 PINs errados por endereço de internet** continua valendo.
- **Trocar o PIN faz o celular deixar de ser conhecido:** a pessoa entra uma vez com o PIN novo e ele volta a ser conhecido.
- No **3º bloqueio**, a tela de aprovações do campo mostra um aviso.
- Trocar o PIN ou tocar em **"Desativar"** (ex.: celular perdido ou saída da fazenda) tira a pessoa de todos os aparelhos na hora.
- **Segurança:** nunca anote PINs de verdade em planilhas públicas, WhatsApp em grupo ou notas compartilhadas.

---

# Admin Ajuda - Colheita do café

A tela **"Colheita"**, no menu, cuida da colheita inteira: quanto cada pessoa colheu, quanto isso vale e o que já foi pago. Ela tem seis partes: **"Lançar"**, **"Balança"**, **"Acerto"**, **"Colhido"**, **"Recibos"** e **"Peso e valor"**.

## 1. Antes de começar a colheita
1. **Peso e valor do alqueire:** em **"Colheita"**, parte **"Peso e valor"**, escreva quanto pesa (em quilos) e quanto vale 1 alqueire de cada talhão. Cada talhão tem o seu. Se o valor for igual em todos, escreva em **"Mesmo valor em todos"** e toque em **"Repetir em todos"**.
2. **A turma que chegou:** em **"Equipe"**, parte **"Temporários"**, escreva os nomes, um em cada linha, confira o dia em que chegaram e toque em **"Cadastrar todos"**. Pode colar uma lista pronta.
3. **Chave Pix de quem recebe por Pix:** em **"Equipe"**, na linha da pessoa, toque em **"Mudar"** e preencha **"Chave Pix (se tiver)"**. Também dá para escrever na hora do acerto.
4. **Nome da fazenda no recibo:** em **"Parâmetros"**, preencha **"Nome da fazenda"**. Sem ele, o recibo vem com uma linha para escrever à mão.

Dá para lançar a colheita sem o peso e o valor. As contas saem quando você preencher.

## 2. Lançar o que cada um colheu

### Pelo escritório
1. Em **"Colheita"**, parte **"Lançar"**, escolha o dia e o talhão.
2. Em **"Os números são"**, marque **"Alqueires"** ou **"Quilos da balança"**. Em quilos, o sistema passa para alqueires com o peso do alqueire do talhão.
3. Escreva quanto cada pessoa colheu e deixe em branco quem não colheu. A tecla Enter passa para a próxima pessoa.
4. Confira a soma em **"Total"** e toque em **"Salvar colheita"**.

Outro talhão no mesmo dia é outro lançamento. Para arrumar um número ou excluir, toque em **"Corrigir"** na linha do lançamento, que aparece em **"Lançar"** (o dia escolhido) e em **"Colhido"** (todos).

### Pelo celular
O funcionário anota a colheita no celular e você confere em **"Aprovações"**. Quanto cada um colheu já vem escrito: compare com o papel, arrume se precisar e toque em **"Aprovar colheita"**.
- **Nome que não está na equipe:** se for **"Pessoa nova"**, ela entra em Temporários quando você aprovar. Se já tem cadastro com outro nome, escolha o nome certo na lista. Para deixar de fora, escolha **"Tirar da lista"**.
- Dia, talhão ou medida errados: abra **"Corrigir o dia, o talhão ou a medida"** antes de aprovar.
- Só depois de aprovada a colheita entra nas contas e no acerto.

### Com o arquivo da balança
A parte **"Balança"** lê o arquivo que a balança exporta e lança tudo de uma vez: quem colheu, em qual talhão, em que dia e quantos alqueires.
1. Tire o arquivo da balança, em CSV. Não abra e salve no Excel, porque isso estraga as horas e os pesos.
2. Em **"Colheita"**, parte **"Balança"**, escolha o arquivo e toque em **"Conferir o arquivo"**. A tela mostra o que tem nele, e nada foi guardado ainda.
3. Em **"Quem é cada um"**, escolha na lista a pessoa de cada nome da balança. Os nomes parecidos vêm primeiro. Para quem não está na equipe, escolha **"Cadastrar pessoa nova"** e confira o nome.
4. Em **"Qual é cada talhão"**, faça o mesmo com os talhões. A balança corta os nomes compridos.
5. Confira o **"Total"** e o **"Serviço"** e toque em **"Guardar na colheita"**. Se faltar alguma resposta, a tela diz qual é, e o que você já respondeu continua lá.

Você só responde uma vez: nos próximos arquivos, quem o sistema já conhece vem certo. Pode mandar um arquivo que repete dias, porque a pesagem que já está guardada não entra de novo. Não traga arquivo de colheita que já foi paga por fora: ela apareceria para pagar outra vez.

Os alqueires saem de cada pesagem, com o peso do alqueire que estava na balança naquela hora. Se pagaram com outro peso, corrija depois de guardar (veja logo abaixo). O valor do alqueire continua sendo o de **"Peso e valor"**.

O que a tela pode perguntar:
- **"Já tinha colheita anotada"**: alguém já anotou, à mão ou pelo celular, a colheita da mesma pessoa no mesmo dia e talhão. Escolha **"São as mesmas, não somar"**, para não pagar duas vezes, ou **"São outras, somar"**. Dá para responder um por um.
- **"Fora do comum"**: dia muito antigo, peso do alqueire estranho ou alguém com alqueires demais. Confira e, se for isso mesmo, marque **"Conferi, está certo"**.
- **Linhas que não deram para ler:** a tela diz qual é a linha e o motivo. Para guardar o resto, marque **"Guardar sem essas linhas"**.
- **Ainda não sei quem é:** escolha **"Deixar de fora por enquanto"**. Quando souber, mande o mesmo arquivo de novo: só entra o que faltou.
- **Dois talhões que ficam com o mesmo nome na balança** (como 7 (sete) Cima e 7 (sete) Baixo): a tela pergunta em todo arquivo qual é. Se o arquivo tiver pesagens dos dois, guarde em um e depois corrija as outras.

### Corrigir o que veio da balança
1. Em **"Balança"**, na lista **"Arquivos guardados"**, toque nos dias do arquivo. O **"Corrigir"** de um lançamento da balança leva para o mesmo lugar.
2. Em **"Pesagens"**, escolha o dia, o talhão ou a pessoa, toque em **"Mostrar"** e marque as pesagens erradas.
3. Em **"Corrigir"**, escolha a **"Pessoa certa"** ou o **"Talhão certo"**. Se a pesagem não vale, escolha **"Tirar da colheita"** em **"Entra na colheita?"**. Se o alqueire foi pago com outro peso, escreva em **"Peso certo de 1 alqueire (kg)"**: os alqueires e o valor das pesagens marcadas são refeitos, e o peso que veio da balança continua aparecendo ao lado.
4. Escreva o **"Motivo"** e toque em **"Salvar correção"**. Se a balança vai repetir o mesmo engano, marque antes **"Já vir com essa pessoa e esse talhão nos próximos arquivos"**. O peso não se repete: ele vale só para as pesagens marcadas.

Se trouxe o arquivo errado, abra ele e toque em **"Desfazer este arquivo"**: tudo o que veio dele sai da colheita, e dá para mandar de novo. Quando alguém já recebeu por ele, desfaça antes o acerto, em **"Recibos"**.

## 3. O valor ou o peso mudou no meio da colheita
Em **"Peso e valor"**, escreva o número novo e, em **"Vale a partir de"**, o dia em que passou a valer. O que foi colhido antes desse dia continua com o peso e o valor antigos, e o que já foi pago não muda.

## 4. Fazer o acerto (pagar)
A mesma pessoa pode ter vários acertos na colheita. O dia que já foi pago não aparece de novo. Vale para quem é fixo na fazenda e para quem veio só para a colheita: todos recebem pelos alqueires que colheram, menos quem está marcado como **"Recebe só CLT"** em **"Equipe"**. Esse não aparece no acerto, mas o que colheu conta em **"Colhido"**.
1. Em **"Colheita"**, parte **"Acerto"**, toque em **"Fazer acerto"** na linha da pessoa.
2. Em **"Dias que vai pagar"**, deixe marcados só os dias deste pagamento. Eles não precisam ser seguidos.
3. A **"Conta do acerto"** mostra quanto a pessoa colheu e quanto pagar, já com o desconto do adiantamento.
4. Em **"Como vai pagar"**, escolha **Pix** (com a chave da pessoa), **Cheque** (com número e banco), **Dinheiro** ou **Transferência**.
5. Toque em **"Fechar acerto"**. Abre o recibo dos dias escolhidos: toque em **"Imprimir recibo"** para a pessoa assinar.

O sistema só anota o pagamento: o dinheiro quem entrega é você. O valor entra sozinho nos gastos da fazenda, então não lance de novo.

### A turma toda de uma vez
1. Em **"Acerto"**, toque em **"Acertar a turma toda"**.
2. Em **"Pagar os dias de"** e **"até"**, escolha os dias e toque em **"Mostrar"**.
3. Escolha o **"Dia do pagamento"** e, em **"Como vai pagar"**, um jeito só para todos. Se uma parte recebe por Pix e outra em cheque, faça uma vez para cada parte.
4. Em **"Quem vai receber"**, todos já vêm marcados: desmarque quem não vai receber agora. No Pix, escreva a chave de quem ainda não tem. No cheque, escreva o número da folha de cada pessoa. A tecla Enter passa para a próxima.
5. Confira a **"Conta do acerto"** e toque em **"Fechar acerto da turma"**.
6. A tela mostra **"Quanto pagar a cada pessoa"** e os recibos, um para cada uma. Imprima todos de uma vez no botão de cima.

Cada pessoa recebe tudo o que colheu nesses dias, já sem o adiantamento. Para pagar só alguns dias, ou descontar só uma parte do adiantamento, faça o acerto dessa pessoa sozinha.

## 5. Dar adiantamento
Em **"Acerto"**, escolha a pessoa em **"Dar adiantamento"** e toque em **"Continuar"**. Escreva o valor, escolha como vai pagar e toque em **"Salvar adiantamento"**. No próximo acerto o valor já vem para descontar, e você pode descontar só uma parte.

## 6. Errei um acerto ou um adiantamento
Em **"Colheita"**, parte **"Recibos"**, toque em **"Desfazer"** na linha dele. Os dias voltam para o acerto e o valor sai dos gastos. O recibo continua na lista como **"Desfeito"**. Se o papel já foi assinado, rasgue.

Se errou a turma toda, use **"Saiu errado? Desfazer todos"**, na tela que abre depois de fechar.

Para corrigir a colheita de um dia que já foi pago, desfaça primeiro o acerto.

## 7. A turma foi embora
1. Veja em **"Equipe"**, parte **"Temporários"**, a coluna **"Falta pagar"**, já com o adiantamento descontado. Toque no valor para fazer o acerto.
2. Marque quem foi embora, confira o **"Dia da saída"** e toque em **"Dar a saída"**. A pessoa sai das listas e o que ela fez continua guardado.
3. Se alguém sair sem receber, continua aparecendo em **"Acerto"**.
4. Quem voltar no ano que vem: abra a lista dos que já saíram e toque em **"Voltou"**.

## 8. Quanto a fazenda colheu
Em **"Colhido"**, escolha **"Esta semana"**, **"Este mês"** ou a colheita do ano. Mostra os alqueires, o valor e o que falta acertar, **"Por talhão"** e **"Por pessoa"**. **"Baixar planilha"** leva os números para o Excel ou o Google Planilhas.

## 9. Avisos
- **"Falta o valor"** ou **"A soma ainda não está completa"**: algum talhão está sem o peso ou o valor do alqueire. Preencha em **"Peso e valor"**.
- **"Conferi"**: aparece quando um número está fora do comum (alguém com alqueires demais num dia, peso ou valor do alqueire muito diferente). Confira e, se estiver certo, marque a caixa e salve de novo.
- **"Não entrou nos gastos"**, em **"Recibos"**: toque em **"Lançar nos gastos"**.
- **"Escolha o arquivo de novo"**, em **"Balança"**: a conferência ficou aberta por mais de uma hora, ou o arquivo já foi guardado. Se foi guardado, ele está na lista logo abaixo.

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

# Admin Ajuda - Equipe, faltas, atestados e salário

A tela **"Equipe"**, no menu, guarda o cadastro de cada pessoa, os dias que ela foi e os que faltou, os atestados e, para o dono, o salário de quem é fixo.

## 1. Cadastrar uma pessoa
1. Em **"Equipe"**, parte **"Equipe toda"**, vá em **"Acrescentar pessoa"**.
2. Escreva o **"Nome"** e escolha o **"Vínculo"** (fixo, diarista, empreita ou temporário). O resto só preenche quem quiser.
3. Toque em **"Acrescentar pessoa"**.

O que mais dá para marcar ou escrever:
- **"Sem sobrenome":** para quem só tem o primeiro nome ou o apelido. A pessoa fica com a etiqueta **"Sem sobrenome"** na lista. Nome com menos de 5 letras só salva com o sobrenome ou com essa caixa marcada.
- **"Preço da diária (se quiser)":** aparece para diarista.
- **"Recebe só CLT":** aparece para fixo. A pessoa recebe só o salário: não ganha por dia nem pelos alqueires que colher. O que ela colhe continua contando para o talhão.
- **"Usa o celular":** pede um PIN de 6 números, e a pessoa já entra no aplicativo com o nome e o PIN.
- **"Não trabalha no campo":** a pessoa some da lista do celular de quem anota. Use para escritório, cozinha e quem mais não vai para a lavoura.
- **"Chave Pix (se tiver)"** e **"Observação (se quiser)"**. A observação aparece no perfil da pessoa.

### Nome igual ou parecido
- **"Já existe"**: o nome é igual a um da lista, mesmo com acento ou letra maiúscula diferente. O sistema não salva dois iguais: escreva o sobrenome ou o apelido.
- **"já tem cadastro e está desativado"**: se é a mesma pessoa que voltou, abra os desativados, embaixo da lista, e toque em **"Reativar"**.
- **"Nome parecido na lista"**: é só um aviso, e dá para salvar. Confira se não é a mesma pessoa.

## 2. Mudar o cadastro de quem já está na lista
Em **"Equipe toda"**, toque em **"Mudar"** na linha da pessoa. Aparece tudo o que existe no cadastro, para marcar, desmarcar ou escrever. Quem foi cadastrado antes e tem nome curto aparece com a etiqueta **"Falta o sobrenome"**: toque em **"Mudar"** e escreva o sobrenome ou marque **"Sem sobrenome"**.

- Se alguém mudou o mesmo cadastro enquanto a sua tela estava aberta, nada é salvo e a tela avisa. Abra de novo e veja como está.
- Quando marcar **"Recebe só CLT"** em quem já colheu e ainda não recebeu, a tela pergunta o que fazer com esses dias: continuam pagos por alqueire, ou também ficam só no salário.

## 3. Dar o celular para várias pessoas de uma vez
1. Em **"Equipe toda"**, marque a caixa ao lado de cada pessoa, ou toque em **"Marcar todos"**. Embaixo aparece quem está marcado.
2. Toque em **"Dar acesso ao celular"**.
3. Escreva um PIN de 6 números para cada pessoa e toque em **"Dar acesso"**.

Com as pessoas marcadas também dá para tocar em **"Não são do campo"** ou **"São do campo"**. Para trocar o PIN de quem já usa o celular, vá em **"Usam o celular"**. Para tirar o celular de alguém, toque em **"Mudar"** e desmarque **"Usa o celular"**: a pessoa sai de todos os aparelhos.

## 4. O perfil da pessoa
Toque no nome da pessoa em **"Equipe toda"**. O perfil mostra os dias que ela foi, os que faltou e os que teve atestado, no mês e no ano. Para diarista com o preço da diária, mostra também quantas diárias são e quanto dá.

No calendário, toque nos dias e depois em **"Foi"**, **"Faltou"** ou **"Tirar a marca"**.
- Dia de serviço ou de colheita aprovado já conta sozinho como **"Foi"**, e não dá para marcar falta nele.
- Dia de colheita paga por alqueire não entra na conta das diárias nem do ganho por dia, porque já é pago pela colheita.

### Guardar um atestado
1. No perfil, em **"Guardar atestado"**, escolha o **"Primeiro dia"** e, se forem vários, o **"Último dia"**.
2. Junte a **"Foto do papel (se quiser)"**: foto ou PDF. Não precisa escrever a doença.
3. Toque em **"Guardar atestado"**. Os dias ficam como **"Atestado"** no calendário e não contam como falta.

Para ver o papel, toque em **"Ver o papel"**. Para apagar, toque em **"Tirar"** e em **"Tirar este atestado"**.

## 5. Marcar o dia de todo mundo
1. Em **"Equipe"**, parte **"Dias e faltas"**, escolha o dia. Quem está num serviço aprovado já aparece como **"Foi"**.
2. Marque **"Faltou"** em quem faltou.
3. Toque em **"Marcar que o resto foi"** e em **"Salvar o dia"**.

Quem tem atestado no dia não é marcado junto com o resto.

## 6. Salário bruto e líquido (só o dono, pelo site)
Fica no perfil de quem é **fixo**, na parte **"Salário bruto e líquido"**. Só o dono vê, e a tela pede a senha de novo, como na **"Folha"**. Ela fecha sozinha depois de **10 minutos** parada.

1. No perfil, abra **"Salário bruto e líquido"**, escreva a sua senha e toque em **"Abrir o salário"**.
2. Preencha só o que souber: **"Salário bruto por mês"**, **"Salário líquido por mês"** e **"Ganho por dia que foi"**, para quem ganha bônus por dia.
3. Em **"Vale a partir de"**, escolha o mês e toque em **"Salvar o salário"**. O que valia antes desse mês fica guardado.

A tela soma o salário com o ganho por dia dos dias que a pessoa foi. As faltas não são descontadas: o líquido é o que você escreveu. Quem **"Recebe só CLT"** não tem ganho por dia.

Isto é só uma anotação: o sistema não paga ninguém nem calcula INSS. Nunca escreva salário para o ajudante, nem na **"Observação"** da pessoa.

---

# Admin Ajuda - Estoque e contagem do galpão

A tela **"Estoque"** fica no menu, em **"Galpão"**. Ela mostra o **"Saldo"** de cada produto pela conta do sistema: o que entrou, menos o que foi aplicado. Quando você conta o que tem de verdade, a conta passa a partir da contagem.

## 1. Anotar o que chegou
1. Em **"Anotar entrada no galpão"**, escolha o **"Produto que chegou"**, a **"Quantidade"** e a **"Medida"**.
2. Toque em **"Anotar entrada"**.

## 2. Contar o que tem no galpão
1. Na linha do produto, toque em **"Contar"**.
2. Em **"Quanto tem"**, escreva quanto você achou no galpão e escolha a **"Medida"**. Se acabou, escreva 0.
3. Confira o **"Dia da contagem"**. Em **"Nesse dia, você contou"**, marque **"Antes do serviço"** ou **"Depois do serviço"**.
4. Leia o recado que aparece embaixo: ele diz se a conta bateu, quanto falta ou quanto tem a mais, e como vai ficar o saldo. Nada mudou ainda.
5. Toque em **"Guardar a contagem"**.

**Antes ou depois do serviço?** Só faz diferença se teve aplicação no mesmo dia. Se você contou antes, o que foi aplicado naquele dia ainda vai sair do saldo. Se contou depois, já tinha saído.

## 3. A conta não bateu
- **Faltou produto:** guarde a contagem. O que faltou aparece em **"Desperdício"**, na parte **"Faltou na contagem do galpão"**. Pode ser dose maior que a anotada, produto que vazou ou serviço que ninguém anotou.
- **Tem a mais:** quase sempre é produto que chegou e ninguém anotou. Anote a entrada antes de guardar a contagem.
- **Chegou uma anotação atrasada do celular:** não precisa contar de novo. O sistema refaz a conta sozinho, e a falta que ela explica some.
- **Apareceu a caixa "Conferi, pode guardar":** a diferença é grande demais ou o dia já passou faz tempo. Confira a vírgula e a medida. Se estiver certo, marque a caixa e guarde.

## 4. Desfazer uma contagem
As últimas contagens do produto ficam embaixo do formulário. Toque em **"Desfazer"** e depois em **"Desfazer a contagem"**: o saldo volta a ser contado como se ela não existisse.

- **Contei errado:** desfaça e conte de novo.
- **Esqueci de contar num dia e já contei depois:** para pôr a contagem do dia anterior, desfaça antes a mais nova.
- **Anotei só depois uma entrada do mesmo dia, e o produto já estava lá quando contei:** o sistema entende que ele chegou depois da contagem, e soma. Desfaça a contagem e conte de novo.

---

# Admin Ajuda - Gastos, cheques e banco

A tela **"Gastos"** fica no menu, em **"Dinheiro"** (ou direto no menu, para quem não vê a folha). Ela guarda tudo o que a fazenda gasta: o que foi, de quem é, como foi pago e a foto do recibo. Tem sete partes: **"Lançar gasto"**, **"Para resolver"**, **"Extrato"**, **"Cheques"**, **"Banco"**, **"Funcionários"** e **"Tipos e fixos"**.

O sistema só anota. Ele não paga conta, não faz Pix e não entra no banco.

## 1. Lançar um gasto
1. Em **"Lançar gasto"**, escreva em **"O que foi"** o que foi comprado ou pago e escolha o **"Tipo de gasto"**. Se o tipo não existe, escolha **"Criar um tipo novo"**.
2. Escreva o **"Valor"** e o **"Dia"**.
3. Em **"Como pagou"**, escolha a forma. Se ainda não pagou, escolha **"Ainda não pagou"** e escreva o dia em que vence.
4. Em **"Foto do recibo (se tiver)"**, junte a foto ou o PDF. Pelo celular dá para tirar a foto na hora.
5. Se o gasto foi com um funcionário (remédio, uniforme, passagem), abra **"É de algum funcionário?"** e marque o nome. Se for de mais de um, o valor é dividido em partes iguais.
6. Toque em **"Salvar gasto"**.

- **Ninguém sabe o que foi:** marque **"Não sei o que foi"** e salve assim mesmo. Fica em **"Para resolver"** e aparece no extrato como não identificado até alguém explicar.
- **É de outro mês** (a luz de novembro paga em dezembro): escreva em **"De qual mês é"**, dentro de **"Mais detalhes"**.
- **Pagou a conta que estava esperando:** abra o gasto e diga como pagou.
- **Corrigir, juntar a foto ou apagar:** toque no gasto, em **"Últimos lançados"** ou no **"Extrato"**. Lá estão **"Corrigir este gasto"**, **"Guardar foto"** e **"Apagar este gasto"**.

## 2. Cheque
- **Lançar:** em **"Como pagou"**, escolha **"Cheque"** e escreva o número, o banco e quem recebeu. Não precisa saber o dia em que vai cair.
- **Um cheque que pagou duas coisas:** lance os dois gastos com o mesmo número. O sistema pergunta se é a mesma folha: confira, marque **"Conferi"** e salve.
- **Quando cair na conta:** em **"Cheques"**, na linha dele, escolha o dia e toque em **"Caiu"**. Se você traz o extrato em **"Banco"**, isso é feito sozinho.
- **Marcou o cheque errado:** abra **"Cheques que já caíram"** e toque em **"Desfazer"**.
- **Quanto ainda dá para gastar:** em **"Cheques"**, o sistema tira do dinheiro do banco os cheques que ainda vão cair e mostra a **"Sobra de verdade"**. Para acertar a conta, escreva em **"Quanto tem no banco hoje"** e toque em **"Salvar saldo"**.
- **Cheque parado:** depois de 60 dias sem ninguém descontar, ele aparece em **"Para resolver"**.

## 3. Gasto que vem todo mês
1. Em **"Tipos e fixos"**, parte **"Um gasto que vem todo mês"**, escolha o tipo e escreva **"Quanto é por mês"**.
2. Se tiver dia certo, escreva em **"Vence no dia (se tiver)"**. Para a conta que nunca vem igual, como a energia, escreva quanto pode mudar em **"Pode variar até"**.
3. Toque em **"Salvar gasto fixo"**.

Todo mês o sistema confere. Se veio diferente do combinado, ou se o mês passou e ninguém lançou, aparece um aviso em **"Para resolver"**. Escolha o que aconteceu:
- **"Mudou de vez"**: o valor novo passa a ser o normal.
- **"Foi só neste mês"** ou **"Não teve neste mês"**: escreva por quê. A dona da fazenda vê a explicação no extrato.
- **"Lançar agora"**: abre o lançamento já preenchido.
- **"Acabou, não vem mais"**: sai da lista do que vem todo mês.

## 4. Conferir com o banco
1. No site do banco, pelo computador, abra o extrato da conta e baixe o arquivo em **OFX** (às vezes o nome é "Money 2000"). O extrato em PDF não serve.
2. Em **"Banco"**, escolha o arquivo e toque em **"Conferir o extrato"**. O sistema mostra o que vai mudar antes de guardar.
3. Toque em **"Guardar extrato"**. Os cheques que caíram ficam marcados sozinhos.
4. O que saiu da conta e ninguém lançou aparece em **"Saiu do banco e ninguém lançou"**. Toque em **"Resolver"** e diga o que foi: um gasto que já está lançado, um gasto novo ou uma coisa que não é gasto (dinheiro que foi para a poupança).

Pode trazer o mesmo período de novo: nada fica em dobro. Se trouxe o arquivo errado, abra **"Extratos que você já trouxe"** e toque em **"Desfazer este extrato"**. Os gastos lançados continuam.

## 5. Para resolver
Junta num lugar só tudo o que espera uma resposta: gasto sem explicação, dinheiro que saiu do banco e ninguém lançou, gasto fixo diferente, conta para pagar e cheque parado. O número ao lado do nome diz quantos são, e o **"Início"** também avisa. Resolva um por um: cada resposta tira a linha da lista.

## 6. Extrato e PDF para a dona da fazenda
- Em **"Extrato"**, escolha **"Este mês"**, **"Mês passado"**, **"Este ano"** ou abra **"Outro período, tipo, funcionário ou pagamento"** para filtrar. A lista mostra gasto por gasto e a soma.
- **"PDF para a dona da fazenda"**: começa com poucas frases simples e as cores verde (tudo certo), amarelo (olhar) e vermelho (resolver). Depois vêm os gráficos e a lista. O que ninguém explicou aparece escrito.
- **"PDF desta lista"**: o extrato detalhado, só com o que você filtrou.
- **"Planilha"**: leva a lista para o Excel ou o Google Planilhas.

Antes de fazer o PDF da dona, passe por **"Para resolver"**: o que estiver lá vai aparecer no PDF como pendente.

## 7. Quanto foi gasto com cada funcionário
Em **"Funcionários"** aparecem o total e a **"Média por mês"** de cada pessoa, além do salário, que não entra aqui. O que foi pago pela colheita aparece à parte. Toque no nome para ver gasto por gasto, ou abra **"Escolher um funcionário ou outro período"**.

## 8. Dúvidas comuns
- **O pagamento da colheita** entra sozinho nos gastos: não lance de novo. Para desfazer, vá em **"Colheita"**, parte **"Recibos"**.
- **"Conferi"** aparece quando parece engano: um gasto igual já lançado, um número de cheque repetido, um valor muito acima do costume ou uma data longe. Confira e, se estiver certo, marque a caixa e salve de novo.
- **Quem lançou, mudou ou apagou:** no **"Histórico"**, abra **"Últimas alterações registradas no sistema"**.
- **Quem ainda anota no Google Planilhas:** em **"Tipos e fixos"**, abra **"Planilha de despesas"**. O sistema mostra o que vai mudar antes de trazer.

---

# Admin Ajuda - Painel do escritório

O painel é o sistema completo do administrador. O menu fica do lado esquerdo; no celular e em tela pequena, ele abre pelo botão **"Menu"**, no alto.

Ele funciona de dois jeitos:
- **Pela internet, com login:** é o endereço do site da fazenda. A primeira tela dá as boas-vindas e tem o botão **"Iniciar"**; depois vem o login (**"Funcionário"** ou **"Administrador"**). O login do administrador dura 12 horas. Dá para instalar como aplicativo.
- **Só no computador do escritório:** pede a mesma senha do administrador. Esse jeito nunca deve ser aberto para a internet.

## O que há no menu
Os nomes com uma setinha são grupos. Clique no grupo para ver as telas que estão dentro dele, e clique de novo para fechar. O grupo da tela em que você está já vem aberto.
- Sempre à vista: **"Início"**, **"Aprovações"** e **"Ajuda"**.
- **"Campo"**: "Nova aplicação", "Serviços", "Colheita" e "Histórico".
- **"Galpão"**: "Estoque" e "Compras e notas".
- **"Relatórios"**: "Talhão e safra", "Preço" e "Desperdício".
- **"Dinheiro"**: "Gastos" e "Folha" (a folha só aparece para o dono, pela internet). Para quem não vê a folha, **"Gastos"** fica direto no menu, sem grupo.
- **"Ajustes"**: "Cadastros", "Equipe", "Correções", "Parâmetros" e "Cópia dos dados".
- No pé do menu: o seu nome e o botão **"Sair"**.

## Aprovar pelo painel ou pelo celular
- **Pelo painel**, em **"Aprovações"**: cada lançamento já vem pronto para aprovar, e o formulário fica fechado em **"Corrigir antes de aprovar"** até você precisar dele.
- **Pelo celular do administrador**, na tela **"Aprovações do campo"** (`/campo/aprovacoes`): a mesma fila, com busca e filtro por categoria, e os cadastros do campo.

## Resumo das principais telas
- **"Nova aplicação":** escolha a área e só os talhões dela aparecem; se aplicou em mais de uma área, marque os talhões desta e depois escolha a outra; **"Marcar todos desta área"**; a **"Medida da dose"** (mL, L, g ou kg por hectare, ou litros a cada 1.000 ou 100 litros de calda) não vem escolhida: escolha a que está no pedido do agrônomo; a conta da aplicação aparece enquanto você digita (`1.000` é lido como mil). Produto líquido pede o **total de calda**, em litros, somando a água e o produto, e a tela mostra quanto dá por hectare; produto em quilos não tem calda. Usou mais de um equipamento? Marque todos e diga quanto cada um fez. Se der erro, o que você digitou continua na tela.
- **"Aprovações":** a fila do celular, da mais antiga para a mais nova. As fotos que o funcionário tirou aparecem junto. Em serviço sem produto não há dose nem calda, e o botão é **"Aprovar serviço"**. Se o funcionário escreveu a receita, a tela diz quanto produto ela pedia e quanto foi gasto. Se um valor estiver fora do comum, a tela pede para marcar **"Conferi"** antes de aprovar.
- **"Colheita":** quanto cada pessoa colheu, o arquivo da balança, o peso e o valor do alqueire de cada talhão, o acerto e os recibos.
- **"Estoque":** saldo, quanto está planejado e quanto comprar de cada produto. **"Anotar entrada"** soma o que chegou ao galpão, e **"Contar"** acerta o saldo com o que tem de verdade. Veja o guia de estoque e contagem do galpão.
- **"Talhão e safra":** quanto de produto foi para cada talhão em cada safra.
- **"Preço":** quanto cada talhão gastou de produto, em reais. Em **"Preço dos produtos"**, escreva quanto custa 1 litro ou 1 quilo de cada um e clique em **"Salvar preços"**. É opcional: escreva só os que quiser. O produto sem preço fica fora da soma, e a tela diz quais faltam. Cada produto tem um preço só, que vale também para as aplicações antigas. Para tirar um preço, apague o número e salve. Um preço muito alto pede para conferir a vírgula. Os funcionários não veem esta tela no celular.
- **"Desperdício":** a diferença entre o que foi pedido e o que foi aplicado, e o que faltou na contagem do galpão.
- **"Histórico":** as aplicações registradas, com o total de calda e o motivo de cada alerta, e as últimas alterações feitas no sistema, com quem fez. **"Ver as mais antigas"** volta no tempo.
- **"Compras e notas":** compras, notas fiscais (XML da NF-e), preços e gastos.
- **"Gastos":** cada gasto da fazenda com a foto do recibo, os cheques, a conferência com o banco, o que vem todo mês, quanto foi com cada funcionário e o PDF para a dona da fazenda.
- As telas de consulta têm o botão **"Imprimir"**, que sai limpo para o galpão ou para o agrônomo.

Veja o mapa completo de todas as abas e o guia de serviços do café, equipe e produção.

## No computador do escritório
Quem entrou com a senha do administrador usa tudo, inclusive troca PIN. Antes de sair de perto, toque em **"Sair"**, no pé do menu.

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

Não dá para aprovar enquanto sobrar item ou pessoa sem resolver. Na colheita a pessoa nova já vem respondida e entra em Temporários quando você aprovar.

## 2. Conferir campos obrigatórios
- **"Serviço":** obrigatório. Sem ele a aprovação não passa.
- **Total de calda, água mais produto (L):** obrigatório **somente em serviços que usam produto na água**. Produto em `kg` ou `g` sem receita não pede calda. Escreva quantos litros foram ao todo, somando a água e o produto. Não precisa fazer conta: a tela divide pela área dos talhões marcados e mostra quanto dá por hectare. Serviços sem produto não pedem calda nem mexem no estoque. O total que o funcionário escreveu no celular já vem preenchido. Se ele só disse quantas bombas/tanques usou, e os equipamentos têm a mesma capacidade em litros cadastrada, a tela sugere o total.
- **Receita:** é quanto do produto vai a cada 1.000 ou 100 litros de calda. Vem do celular, uma para cada produto, e dá para escrever ou corrigir na aprovação (no painel, em **"Corrigir antes de aprovar"**). A tela diz quanto a receita pedia e quanto foi gasto, e a dose pedida sai dela. Se você escrever a dose pedida por hectare, vale a sua. Produto em quilos com receita vai na água, e por isso pede o total de calda.
- **Quantidade e dose:** em serviços com produto, o funcionário envia o **total gasto** (`L`, `mL`, `kg` ou `g`), e o sistema divide pela área dos talhões selecionados para calcular a dose por hectare.
- **Vários equipamentos:** com mais de um marcado, em serviço com produto, aparece **"Quanto cada equipamento fez"**. Escreva quantos hectares cada um fez e quantos litros de calda ele gastou. Os hectares têm que somar a área dos talhões marcados, e a tela mostra quanto dá por hectare em cada um. Se ninguém sabe, marque **"Não sei quanto cada um fez. Vou pôr uma calda só."**, e a tela **"Desperdício"** conta tudo no primeiro equipamento.
- **Talhões de mais de uma área:** o funcionário pode mandar numa anotação só. A conta usa a soma de todos os talhões marcados.
- **Várias pessoas:** a aprovação grava o serviço com a equipe (e a produção de cada um, quando houver). O estoque baixa uma vez só.
- **Trocar o equipamento depois de aprovar:** a tela **"Correções"** não muda o equipamento nem a divisão. Exclua a aplicação e anote de novo.
- **Arrumar o total de calda depois de aprovar:** em **"Correções"**, abra a aplicação e mude o total. A dose do produto não muda junto. Se cada equipamento tem a sua calda, exclua a aplicação e anote de novo.

## 3. Ver as fotos
O funcionário pode mandar até três fotos com a anotação (a praga, o rótulo, o que quebrou). Elas aparecem no próprio lançamento: toque para abrir grande.

Se faltar chegar alguma, o lançamento avisa. A foto ainda está no celular da pessoa, esperando sinal. Dá para aprovar sem esperar: quando chegar, ela aparece na linha do lançamento, em **"Aprovadas"**.

## 4. Aprovar (e "Aprovar mesmo assim")
- Toque em **"Aprovar aplicação"** (com produto), **"Aprovar serviço"** (sem produto) ou **"Aprovar colheita"**.
- Se houver **valor fora do comum** (calda acima de 1.000 L/ha, total de calda menor que o produto gasto, dose 10 vezes a prevista, dose menor que 1 mL ou 1 g por hectare, talhão acima de 500 ha ou aplicação igual no mesmo dia), aparece um aviso e o botão muda para **"Aprovar mesmo assim"**. Só confirme depois de checar se o número está certo de verdade. *(No painel, marque a caixa **"Conferi"**, que aparece junto com o aviso, e aprove de novo.)*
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
- **"Conta a produção em (opcional)":** a medida do que a equipe fez (ex.: `plantas`, `mudas`, `covas`, `sacas`). Sem ela, o celular não pede quantidade. Serviço contado em `alqueires` é colheita e vai para a tela **"Colheita"**.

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

A tela **"Equipe"** tem seis partes:
- **"Usam o celular":** quem entra no aplicativo, com PIN. É ali que se cadastra trabalhador, troca o PIN e desativa.
- **"Equipe toda":** todo mundo da fazenda, com ou sem celular. **"Acrescentar pessoa"** cadastra, **"Mudar"** abre o cadastro e o nome da pessoa abre o perfil, com os dias, as faltas e os atestados.
- **"Dias e faltas":** quem foi e quem faltou em cada dia.
- **"Temporários":** quem veio só para a colheita. Cadastra a turma inteira de uma vez, mostra o que falta acertar e dá a saída.
- **"Administradores":** quem entra no painel. Só o dono cria administrador e troca a senha deles.
- **"Minha senha":** para trocar a sua.

**"Desativar"** tira a pessoa das listas e mantém o que ela já fez. Os desativados ficam embaixo da lista, com **"Reativar"**.

Regra de segurança
Salário só no lugar dele: na parte **"Salário bruto e líquido"** do perfil de quem é fixo, que só o dono abre, com a senha de novo. Não escreva salário nem documento na **"Observação"**. A **"Chave Pix"**, usada para pagar a colheita, pode ser o CPF da pessoa.

O passo a passo do cadastro, das faltas, dos atestados e do salário fica no capítulo **Equipe, faltas, atestados e salário**.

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

### Só no computador do escritório
- Pede a senha do administrador, a mesma do site.
- A **"Folha"** e o cuidado com os outros administradores ficam só no site.
- Se aparecer **"Sem ligação com o banco de dados"**, não anote nada ali: o que for anotado some quando o programa fechar. Use o site pelo celular, ou espere a internet voltar e abra o programa de novo.
- Esse jeito **nunca** deve ser aberto para a internet.

### "Ficou coisa guardada só neste computador"
Este aviso aparece no **"Início"** do computador do escritório quando o banco de dados caiu e gastos ou notas de compra ficaram guardados só ali. Para mandar:
1. Toque em **"Conferir e mandar"**. Aparece a lista do que ainda não está no sistema.
2. Em **"É o mesmo gasto ou são dois?"**, já há um parecido no sistema. Marque só o que for outro gasto.
3. Toque em **"Mandar para o sistema"**.
4. O que está em **"Confira à mão"** não vai por ali. Se o certo for o do computador, arrume na tela **"Gastos"**.
5. Quando não faltar nada, toque em **"Guardar os arquivos"**. O aviso some e nada é apagado.

Mandar duas vezes não repete gasto nem nota. A folha de pagamento não vai por ali: mande pela tela **"Folha"**, no site.

---

## 2. O menu
- Fica do lado esquerdo. **"Início"**, **"Aprovações"** e **"Ajuda"** estão sempre à vista. As outras telas ficam dentro dos grupos **"Campo"**, **"Galpão"**, **"Relatórios"**, **"Dinheiro"** e **"Ajustes"**.
- Clique no nome do grupo para ver as telas dele, e clique de novo para fechar. O grupo da tela em que você está já vem aberto, com a tela marcada.
- No celular e em tela pequena, ele abre pelo botão **"Menu"**, no alto, e fecha em **"Fechar"** ou tocando fora.
- O número ao lado de **"Aprovações"** é quantas anotações do celular esperam a sua conferência.
- No pé do menu ficam o seu nome e o botão **"Sair"**.

---

## 3. Mapa de todas as telas

| Tela | Para que serve |
|---|---|
| `Início` | Abre em **"Hoje na fazenda"**: anotações para conferir, o que falta resolver nos gastos, serviços da semana, o que falta no galpão, últimas aplicações e, quando já passou de um mês, o lembrete de guardar uma cópia dos dados. |
| `Aprovações` | O que veio do celular: aprovar, corrigir antes de aprovar ou recusar com motivo. |
| `Nova aplicação` | Anotar uma aplicação pelo escritório, com um ou mais equipamentos e a conta de área, calda e produto aparecendo enquanto você digita. |
| `Serviços` | O que já foi aprovado, por talhão, por pessoa e por semana, com **"Baixar planilha"** e **"Imprimir"**. |
| `Colheita` | Quanto cada pessoa colheu, o arquivo da balança, o peso e o valor do alqueire de cada talhão, o acerto por dias e os recibos. |
| `Histórico` | As aplicações, com o motivo de cada alerta, e as últimas alterações feitas no sistema. |
| `Estoque` | Saldo do galpão, planejado, quanto comprar, **"Anotar entrada"** e **"Contar"**, para acertar o saldo com o que tem de verdade. |
| `Compras e notas` | Compras, notas fiscais (XML da NF-e), gastos e preços por período. **"Trazer nota"** lê o XML. |
| `Talhão e safra` | Quanto de produto foi para cada talhão em cada safra. |
| `Preço` | Quanto cada talhão gastou de produto, em reais, no total e por hectare. Você escreve o preço por litro ou por quilo. É opcional e só aparece no painel. |
| `Desperdício` | A diferença entre o que foi pedido e o que foi aplicado, por produto, talhão e equipamento, e o que faltou na contagem do galpão. |
| `Gastos` | Lançar cada gasto com a foto do recibo, o que falta resolver, o extrato com o PDF para a dona da fazenda, os cheques, a conferência com o banco, os gastos de cada funcionário e o que vem todo mês. |
| `Folha` | **Só pela internet e só para o dono.** Pede a senha de novo ao abrir e fecha sozinha depois de **10 minutos** parada. **Nunca escreva salário para o ajudante.** |
| `Cadastros` | Áreas, talhões, produtos, equipamentos e serviços. |
| `Equipe` | O cadastro e o perfil de cada pessoa (dias, faltas, atestados e, para o dono, o salário), quem usa o celular, a chamada do dia, os temporários da colheita, administradores e **"Minha senha"**. |
| `Correções` | Corrigir um registro vendo o antes e o depois, ou excluir o que não está em uso. |
| `Parâmetros` | O nome da fazenda, que sai no recibo da colheita, quanto a dose pode passar do pedido, chuva que obriga a reaplicar e fator de compra. Vale na hora. |
| `Cópia dos dados` | **"Baixar cópia"**: um arquivo com tudo o que está no sistema, para guardar fora dele. Uma por mês basta. |
| `Ajuda` | Perguntas comuns e o ajudante. |

---

## 4. Cuidados
- **Nunca** escreva para o ajudante: senha, PIN, CPF, chave Pix, salário ou chave de acesso.
- Ao trocar a senha ou desativar alguém em **"Equipe"**, a pessoa sai de todos os aparelhos na hora.
- Guarde a cópia dos dados fora do computador da fazenda (Google Drive, pendrive ou os dois). A folha, os salários, as senhas, os PINs e as fotos (dos recibos, dos atestados e do celular) não vão nela: guarde os papéis. As chaves Pix da equipe vão: guarde onde só você abre.
''';
