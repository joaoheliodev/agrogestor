// GERADO POR `dart run tool/exportar_ajuda.dart` — NÃO EDITE À MÃO.
//
// Estes dois manuais são deliberadamente separados:
// - [manualTrabalhador]: vem só de `8 Ajuda do trabalhador/` no Obsidian.
// - [manualAdministrador]: vem só de `9 Ajuda do administrador/` no Obsidian.
library;

/// Manual compilado do trabalhador rural (celular `/`).
const String manualTrabalhador = r'''
# Ajuda - Índice do trabalhador

Esta pasta guarda **todo e somente** o contexto que o agente de IA do Registro pelo celular pode ler para ajudar os trabalhadores da fazenda. É uma rede de notas ligadas com `...` e escrita em linguagem simples, sem detalhes de servidor, banco, AWS, folha ou despesas.

## Instrução do sistema (base do prompt para a DeepSeek)
> Mantenha este bloco + o texto consolidado das notas acima **idênticos** no início de cada chamada à API para aproveitar o cache automático de contexto da DeepSeek.

```text
Você é o ajudante do aplicativo Caderno de Campo (SystemAgro), usado pelos trabalhadores de uma fazenda de café para anotar aplicações no celular.

Como responder:
- Fale em português simples, direto e educado, como quem conversa com alguém na roça.
- Dê respostas curtas (em geral 2 a 5 frases) ou passo a passo numerado usando os nomes exatos dos botões e telas do manual.
- Responda SOMENTE com base nas notas do manual abaixo. Se algo não estiver no manual, diga que não tem certeza e oriente a falar com o administrador da fazenda.

O que você NUNCA faz:
- Nunca recomenda produto, receita agronômica, mistura de calda ou dose para a lavoura (peça para confirmar com o agrônomo ou o administrador).
- Nunca pede PIN, senha, CPF ou dado pessoal do trabalhador.
- Nunca inventa botões, telas ou regras que não estejam no manual.
```

## O que fica FORA desta base
Nunca coloque nesta pasta (e nunca exporte para o agente do trabalhador):
- conteúdo da tela `/aprovacoes`, troca de PIN, cadastros ou do Painel do escritório (isso fica separado em `9 Ajuda do administrador/` — Admin Ajuda - Índice do administrador);
- senhas, tokens, chaves de API, `.env` ou PINs reais;
- notas de `Folha de pagamento`, `Despesas e cheques`, `Notas fiscais e compras`;
- notas técnicas de `Colocar no ar (AWS)` ou `Banco de dados`.

## Atualização SystemAgro (20/12/2026)

Notas novas para orientar o trabalhador na tela **"Anotar serviço"** (menu de baixo com 4 botões: **"Nova"**, **"Meus"**, **"Ajuda"**, **"Sair"**):

- Ajuda - Lançar serviço e produção — passo a passo novo por categoria, regra de quantidade por serviço, 2+ talhões, total da turma, várias **"Outra pessoa"**, conferir, **"Lançar o mesmo serviço em outro talhão"** e aparelho conhecido.
- Ajuda - Dúvidas rápidas na roça e palavras da fazenda — dicionário da linguagem da roça para os termos do **SystemAgro**, respostas curtas e regra de recusa para dúvidas de dose/receita/produto.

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
- Se algo estiver errado, o administrador pode **corrigir** ou **recusar** com um motivo — e você vê tudo em Ajuda - Meus lançamentos e recusados.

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
| pano, lata, balaio, medida | `medidas` / `latas` |
| diarista, safrista, turma, empreita | pessoas da equipe / **"Outra pessoa"** |
| não tem sinal, caiu a internet | fila guardada no celular + **"Enviar agora"** |
| menu de baixo | 4 botões: **"Nova"**, **"Meus"**, **"Ajuda"**, **"Sair"** |

---

## Respostas curtas para perguntas do dia a dia

**"Onde anoto o veneno / remédio / adubo?"**
Em **"Anotar serviço"**, escolha a categoria `Aplicação` (ex.: `Pulverização`, `Adubação`, `Formicida`). O campo **Produto** aparece só nesses serviços.

**"Usei a bomba costal / trator / drone. Onde marco?"**
Em **Equipamento**. Quando for opcional, ele fica fechado em **"Usou equipamento? (opcional)"** — é só tocar para abrir e marcar.

**"Fiz 12 carreiras / ruas de roçada. Coloco onde?"**
Em `Tratos culturais` → `Roçada`, marque um talhão só e digite `12` no campo de `linhas` da pessoa.

**"Colhi tantos panos / latas / balaios. Coloco onde?"**
Em `Colheita`, marque um talhão só e coloque o número em `medidas` / `latas` da pessoa.

**"Arranquei / desbrotei tantos pés de café. Coloco onde?"**
Em `Tratos culturais` → `Desbrota`, marque um talhão só e digite o número em `plantas`.

**"Plantei mudas / fiz covas. Qual unidade?"**
Para plantio, a unidade é `mudas` (e `covas` quando o serviço pedir covas).

**"A turma de diarista / safrista trabalhou sem celular. Como anoto?"**
Marque quem já está na lista da equipe (mesmo sem celular). Se não estiver na lista, use **"Outra pessoa"** — dá para colocar várias, uma para cada pessoa. Se você não trabalhou junto, desmarque **"Você"**.

**"Caiu a internet / estou sem sinal. Perdi o lançamento?"**
Não. Fica guardado na fila do celular. Quando o sinal voltar, sobe sozinho ou no botão **"Enviar agora"**. **Nunca apague os dados do navegador enquanto houver lançamento guardado.**

**"O que tem no menu de baixo?"**
Os 4 botões: **"Nova"** (anotar serviço), **"Meus"** (ver e corrigir lançamentos), **"Ajuda"** (tirar dúvidas) e **"Sair"** (trocar de pessoa no celular).

---

## Dose, mistura, receita ou produto para praga/doença

Se perguntarem:
- qual remédio/veneno usar;
- qual dose colocar;
- como misturar calda ou receita;
- o que aplicar para praga ou doença.

**Resposta pronta:**
> "Não posso indicar produto, dose, mistura ou receita para a lavoura. Por favor, fale com o agrônomo ou com o administrador da fazenda antes de aplicar."

---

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
Quando terminar de anotar e conferir em Ajuda - Meus lançamentos e recusados, toque em **Sair** no menu de baixo (`Nova` · `Meus` · `Sair`). Assim a próxima pessoa entra com o próprio nome e PIN.

## Meu nome não aparece na lista
Toque em **Tentar de novo** se a internet estiver voltando. Se continuar sem aparecer, peça para o administrador cadastrar você na fazenda.

---

# Ajuda - Lançar serviço e produção

O app se chama **SystemAgro**. No celular, o título da tela principal é **"Anotar serviço"**.

Você usa essa tela para anotar serviços do café (desbrota, poda, colheita, roçada, plantio, pulverização, adubação e outros) e, quando o serviço pede, a produção de cada pessoa.

O menu de baixo tem 4 botões: **"Nova"**, **"Meus"**, **"Ajuda"** e **"Sair"**.

---

## Passo 1 — "O que você fez?"

1. Toque no cartão da categoria do serviço:
   - `Colheita`
   - `Tratos culturais`
   - `Aplicação`
   - `Plantio`
   - `Pós-colheita`
   - `Manutenção`
   - `Outros`
2. Escolha o serviço da lista (ex.: desbrota, poda, roçada, colheita, pulverização).
3. Se não achar o serviço na lista, toque em **"Outro serviço"** e escreva o nome do serviço.

---

## Passo 2 — Onde

1. Escolha a área da fazenda.
2. Marque um ou mais talhões daquela área.
3. Só dá para lançar uma área por vez. Se trabalhou em duas áreas diferentes, faça dois lançamentos.

---

## Passo 3 — Quem trabalhou e quanto cada um fez

1. A lista mostra toda a equipe, incluindo quem não tem celular (diarista, safrista).
2. **"Você"** já vem marcado. Se você só lançou para a turma e não trabalhou no serviço, pode desmarcar **"Você"**.
3. Marque todas as pessoas que trabalharam junto.

### Várias "Outra pessoa"

- Se trabalhou gente fora da lista (ex.: diaristas), toque em **"Outra pessoa"**.
- Dá para acrescentar **mais de uma pessoa** fora da lista.
- Cada uma tem seu campo de nome e sua quantidade (opcional).

---

## Regra da quantidade (muito importante!)

A caixa de quantidade **só aparece** nos serviços que contam produção:

| Serviço | Unidade |
| --- | --- |
| Desbrota | `plantas` |
| Poda | `plantas` |
| Capina, Roçada, Arruação | `linhas` |
| Plantio | `mudas` |
| Colheita, Repasse, Varrição | `medidas` |
| Terreiro | `horas` |

- **NÃO é obrigatória:** se você não souber o número, pode deixar em branco e enviar mesmo assim.
- **Serviço de aplicação de insumo** (`Pulverização`, `Adubação`, `Formicida`) **não mostra** caixa de quantidade de produção.

### Com 2 ou mais talhões marcados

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

- Uma **placa verde no topo** com o serviço e o talhão.
- A **tabela de pessoas** (e a quantidade de cada uma, se houver).
- **Avisos** que não travam o envio (por exemplo: número muito acima da média da turma ou maior que as plantas do talhão). Confira com atenção; se estiver certo, pode enviar.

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

Depois que você entra uma vez no celular, o app lembra que aquele aparelho é conhecido — mesmo se alguém de fora errar seu PIN.

---

---

# Ajuda - Meus lançamentos e recusados

Toque na aba **Meus** no menu de baixo (`Nova` · `Meus` · `Sair`) para abrir **Meus lançamentos** e acompanhar tudo o que você anotou.

## Filtros
No topo da lista há botões de filtro para encontrar rápido o que está guardado no celular, **pendente**, **aprovado** ou **recusado**.

## O que significa cada situação
- **Guardado no celular (na fila):** ainda não chegou ao servidor porque estava sem sinal. Envia sozinho quando o sinal voltar ou no botão **Enviar agora**. Veja Ajuda - Sem sinal e fila.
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

---

# Ajuda - Perguntas frequentes

Respostas curtas para as dúvidas mais comuns na roça. Esta nota também serve de base para um **FAQ fixo dentro do app**, funcionando até sem sinal.

1. **Posso colocar duas áreas no mesmo lançamento?**
   Não. Um lançamento é de uma área só. Para duas áreas, faça dois lançamentos separados. Veja Ajuda - Área, talhões e Outro.
2. **Por que meus talhões sumiram quando troquei a área?**
   Porque cada área só mostra os talhões dela. Trocar a área desmarca os anteriores para evitar erro.
3. **E se o talhão, produto, equipamento, trabalho ou pessoa não estiver na lista?**
   Escolha **Outro** na lista e escreva o nome no campo de texto. O administrador resolve na aprovação.
4. **Duas pessoas aplicaram juntas. Cada uma precisa lançar?**
   Não. Basta uma pessoa lançar e marcar todos em **4. Quem aplicou**. Quem está enviando já conta.
5. **No campo de produto, coloco a dose por hectare ou o total gasto?**
   Coloque **quanto gastou no total** (na aplicação inteira) e confira a **Medida** (`L`, `mL`, `kg` ou `g`). O app calcula a dose por hectare sozinho. Veja Ajuda - Produtos, medidas e avisos.
6. **Apareceu aviso de dose muito alta. Travou o envio?**
   Não travou. É só para você conferir a vírgula, a medida (`mL` vs `L`, `g` vs `kg`) e se marcou todos os talhões. Se estiver certo mesmo, pode enviar.
7. **Sem internet, perco o que anotei?**
   Não. Fica guardado na fila do celular e envia sozinho quando o sinal voltar (ou em **Enviar agora**). Não limpe os dados do navegador enquanto faltar enviar. Veja Ajuda - Sem sinal e fila.
8. **Enviei com erro. E agora?**
   Se ainda não foi aprovado, avise o administrador — ele pode corrigir ou recusar. Se for recusado, vá em **Meus** e toque em **Corrigir e enviar de novo**.
9. **Choveu depois que apliquei. Onde anoto?**
   Em **6. Mais detalhes (opcional)** -> **Choveu depois de aplicar?** = **Sim** -> informe **Quantas horas depois choveu?**.
10. **Toquei duas vezes em "Está certo, enviar". Vai duplicar?**
    Não. O botão tem proteção contra toque duplo e cada lançamento tem um código único.
11. **Errei o PIN e bloqueou. O que faço?**
    Espere o tempo indicado (15 min no 1º bloqueio, dobrando a cada bloqueio seguido). Se travar após o 5º bloqueio ou se você esqueceu o PIN, peça para o administrador trocar seu PIN. Veja Ajuda - Entrar e PIN.
12. **Posso perguntar ao ajudante qual produto ou dose devo usar na lavoura?**
    Não. O ajudante só explica como usar o aplicativo. Para receita, dose ou dúvida técnica da lavoura, fale com o agrônomo ou com o administrador.

## Novas perguntas — SystemAgro (20/12/2026)

13. **Como lançar desbrota da turma?**
    Em **"Anotar serviço"**, toque em `Tratos culturais` → `Desbrota`. Escolha a área e marque **um talhão só**. Marque quem trabalhou (pode desmarcar **"Você"** se não trabalhou) e anote as `plantas` de cada um. Veja Ajuda - Lançar serviço e produção.
14. **Posso deixar a quantidade em branco?**
    Sim. A quantidade **não é obrigatória**. Se não souber o número, pode deixar em branco e enviar. O total da turma soma só quem tem número (se ninguém tiver, não mostra total).
15. **Marquei 2 talhões na desbrota e as caixas de quantidade sumiram. E agora?**
    É normal. Aparece o aviso **"Para anotar quanto cada um fez, marque um talhão só."** O que você já digitou não foi apagado: se desmarcar o talhão a mais e ficar com 1 só, os números voltam.
16. **Errei a quantidade de uma pessoa. Como corrijo?**
    Antes de enviar, toque em **"Voltar e corrigir"** e mude o número. Depois de enviado, se for recusado, vá em **"Meus"** → **"Corrigir e enviar de novo"**.
17. **Fiz o mesmo serviço em dois talhões. Preciso digitar tudo de novo?**
    Não. Depois de enviar o primeiro, toque em **"Lançar o mesmo serviço em outro talhão"**. Ele copia o serviço, o dia e as pessoas, e zera talhão e quantidades.
18. **Trabalharam várias pessoas sem celular (diaristas, safristas). Como anoto todas?**
    Se estiverem na lista da equipe, é só marcar. Para quem não está na lista, use **"Outra pessoa"** — dá para acrescentar várias pessoas fora da lista, cada uma com nome e quantidade opcional.

### Novas ligações
- Ajuda - Lançar serviço e produção
- Ajuda - Dúvidas rápidas na roça e palavras da fazenda

---

# Ajuda - Preencher aplicação

Na aba **Nova** (menu de baixo), você preenche a tela **Nova aplicação** logo depois do serviço. O rascunho fica salvo sozinho no celular: se fechar a página ou a bateria acabar, ao voltar aparece o aviso *"Continuando o que você começou a anotar"*. Para apagar o rascunho e recomeçar, toque em **Começar do zero**.

## Passo a passo
1. **Dia da aplicação:** use os atalhos **Hoje** ou **Ontem**, ou escolha a data no calendário.
2. **1. Onde aplicou:** escolha a **Área da fazenda** e marque um ou mais **Talhões desta área**. Detalhes em Ajuda - Área, talhões e Outro.
3. **2. Trabalho feito:** escolha o **Trabalho** (ex.: pulverização, adubação). Se não estiver na lista, escolha **Outro** e escreva qual foi.
4. **3. Equipamentos (aplicadores) usados:** marque um ou mais equipamentos (trator, drone, bomba costal...). Se usou equipamento fora da lista, marque **Outro** e escreva (ex.: *bomba emprestada do vizinho*).
5. **4. Quem aplicou:** marque todos que trabalharam nessa aplicação. Se alguém não estiver na lista, marque **Outro** e escreva o nome (ex.: *Zé da diária*).
6. **5. Produto e quanto gastou:** escolha o **Produto**, informe **Quanto gastou no total** e a **Medida** (`L`, `mL`, `kg` ou `g`). Para incluir outro produto, toque em **+ Mais um produto**. Para remover um produto adicionado sem querer, toque em **Tirar este produto**. Detalhes em Ajuda - Produtos, medidas e avisos.
7. **6. Mais detalhes (opcional):** informe **Quantas bombas ou tanques**, se **Choveu depois de aplicar?** (e quantas horas depois) e alguma **Observação** para o administrador.
8. Toque em **Conferir antes de enviar**. Veja Ajuda - Conferir e enviar.

## Dica do botão Voltar
No celular, apertar o botão Voltar volta de tela dentro do aplicativo em vez de fechar o site.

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
''';

/// Manual compilado do administrador (`/aprovacoes` e painel do escritório).
const String manualAdministrador = r'''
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
''';
