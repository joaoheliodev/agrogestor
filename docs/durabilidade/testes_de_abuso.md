# Testes de abuso: o que acontece quando o usuário faz de tudo

Feito em 12/12/2026. São **396 testes novos**: 327 em `test/robustez/` (14
deles contra o MySQL, com `-t mysql`; 19 marcam problemas) e 69 do registro
pelo celular (7 marcam problemas), que ficam com o PR 34 porque usam o
código dele. Testei valores absurdos,
negativos, zero, enormes, vazios, só espaços, emoji, acentos, datas
impossíveis, arquivos cortados e maliciosos, JSON torto, envio repetido,
duplo clique e PIN chutado.

**Todos corrigidos (12/12/2026, aprovado pelo joao: "Corrige todos").**
P1 a P19 no PR 36; C1 a C7 no PR 34. Os testes que antes eram pulados com
`skip: 'PROBLEMA Pn'` agora rodam e vigiam a correção.

## Como cada um foi corrigido

| # | Correção |
|---|---|
| P1 | No terminal, "1.500" e "1.500,50" valem mil e quinhentos (como na planilha). "2.8" continua 2,8. Número enorme é recusado. |
| P2 | Terminal e planilha aceitam ano de 1900 a 2100. A aplicação só é gravada de 2000 até um ano à frente de hoje (regra firme, sem "gravar mesmo assim"). |
| P3 | `lerIds` recusa 0 e negativos. |
| P4 | Ano de 2 dígitos acima de 50 vira 19xx ("01/01/99" = 1999). |
| P5 | `reais(NaN)` mostra "R$ —" em vez de quebrar. |
| P6 / P9 | Limites do banco conferidos antes de gravar, com frase: observação 255 letras, nome de área/talhão/operação 100, produto 150, tipo 80, marca e modelo 100, chuva até 9.999 h. |
| P7 / P8 / P12 | Acima de calda 1.000 L/ha, dose realizada 10× a prevista ou talhão de 500 ha, o terminal avisa e pergunta "Gravar mesmo assim?" (padrão: não). Limites em `lib/logica/limites_de_bom_senso.dart`. |
| P10 | Aplicação igual no mesmo dia (mesma operação, talhões e produtos) pede confirmação antes de gravar de novo. |
| P13 | Valor negativo na planilha de notas entra na lista de linhas com problema. |
| P14 | Aspa sem par: o arquivo é relido tratando a aspa como letra, e a linha é avisada. As compras de baixo não somem. |
| P15 | "NaN"/"Infinity" no XML viram 0; se o total ficar negativo, a linha vai sem valor e com aviso "confira na nota". |
| P16 | Folha com funcionário repetido no mês (ou guias repetidas) é barrada antes de gravar, com a lista de quem repetiu. Nada é gravado pela metade. |
| P18 | Cheque "123" e "000123" são o mesmo número na conferência. |
| P19 | Pagamento com data mais de 365 dias à frente aparece na conferência. |

No painel web, um valor "fora do comum" aparece como mensagem de erro (sem
o botão de "gravar mesmo assim"): quem quiser gravar mesmo assim usa o
terminal. O registro pelo celular (PR 34) chama o mesmo serviço ao aprovar.

## O que aguentou bem

- Nome com `'); DROP TABLE`, barra invertida, aspas, `%`, `:id`, emoji e
  caractere nulo: grava e volta igual no MySQL. Sem injeção de SQL.
- XML com "bomba de entidades" e com tentativa de ler arquivo do computador
  (XXE): recusado ou lido sem efeito.
- Planilha: cabeçalho fora de ordem, com outra caixa, colunas a mais ou a
  menos, CRLF, BOM, vírgula/aspas/quebra de linha dentro do produto, 10 mil
  linhas em menos de 1 segundo, ida e volta (salvar e trazer) sem perder nada.
- Taxa, dose, hectares e horas de chuva zero, negativos, NaN e infinitos:
  todos recusados com frase. Talhão, produto e operação que não existem:
  recusados, nada gravado pela metade.
- Despesas: três pagamentos que em ponto flutuante não somam exato, mil
  pagamentos de 0,10, conta de valor zero, vence hoje × venceu ontem, nome da
  conta com outra caixa e sem acento. Dias entre datas não erram com horário
  de verão nem na virada do ano.
- Folha: trazer o mesmo mês 3 vezes não duplica; mês antigo depois do novo
  fica em ordem; dez/2025 e jan/2026 em anos certos.
- Celular: sessão adulterada, cortada ou de outro usuário; JSON vazio,
  cortado, com tipos errados ou com 5 mil níveis; mesmo envio 10 vezes;
  5 aprovações ao mesmo tempo (cria uma aplicação só); aprovar e recusar
  juntos.

## Problemas encontrados (lista original, antes das correções)

### Prioridade alta (dá número errado sem ninguém perceber)

| # | O que acontece | Melhoria proposta |
|---|---|---|
| P1 | No terminal, quem digita **"1.500"** (mil e quinhentos, do jeito brasileiro) grava **1,5**. Vale para quantidade de entrada no galpão, dose, taxa e hectares. | Ler como na planilha (`4.000` = quatro mil) ou recusar e perguntar "1.500 é mil e quinhentos?". |
| P10 | A mesma aplicação (mesmo dia, talhões e produtos) registrada duas vezes seguidas (duplo Enter, ou duas pessoas) é gravada duas vezes; o estoque desconta em dobro. | Avisar "já existe uma aplicação igual no dia X, gravar mesmo assim?". |
| P13 | Na planilha de notas, um **valor negativo** (devolução, desconto) some **sem aviso**: a linha entra sem valor e o total do ano fica maior que o real. | Avisar na lista de "linhas com problema" (ou aceitar o negativo como devolução). |
| P14 | Uma **aspa sem par** num CSV editado à mão junta todas as linhas seguintes num campo só: as compras dali para baixo somem sem aviso. | Detectar a aspa aberta no fim do arquivo e avisar a linha. |
| P16 | Na folha, o **mesmo funcionário duas vezes no mesmo mês** é apontado na conferência, mas a gravação segue; no MySQL a importação inteira falha com erro técnico. | Barrar antes de gravar, com a lista do que repetiu (como já é feito nas despesas). |
| C1 | **PIN de 4 números:** o bloqueio é sempre de 15 min e zera. Trocando de aparelho, dá para testar ~480 PINs por dia e achar qualquer um em até 3 semanas. E qualquer um pode bloquear o peão errando 5 vezes de propósito. | Bloqueio que dobra a cada vez (15 min, 30, 1 h...), aviso ao administrador depois de 3 bloqueios, e PIN de 6 números. |
| C2 | **Trocar o PIN não derruba a sessão antiga**: um celular roubado continua entrando por até 30 dias. "Sair" só apaga o cookie daquele celular. | Guardar uma "versão" do usuário dentro da sessão; trocar o PIN ou desativar muda a versão e derruba todas. |

### Prioridade média (erro de digitação vira dado estranho ou erro sem explicação)

| # | O que acontece | Melhoria proposta |
|---|---|---|
| P2 / C4 | Datas como **01/01/0026** ou **2099** são aceitas na aplicação e no celular. A aplicação some da safra certa. | Aceitar só de 2000 até o ano que vem; fora disso, perguntar. |
| C3 | No celular, **30/02/2026 vira 02/03/2026** sem aviso. | Conferir se o dia existe, como o terminal já faz. |
| P6 / C5 / C6 / P9 | Nenhum texto ou número tem limite no programa. No MySQL, observação com mais de 255 letras, nome de área com mais de 100, produto do celular com mais de 80, quantidade acima de 9.999.999 e chuva acima de 9.999 h viram **"Erro de persistência"**, sem dizer que é o tamanho. Sem o banco, passam. | Conferir o tamanho antes de gravar, com a frase "use até 255 letras". |
| P7 / P8 / P12 | Valores fora da realidade são gravados sem pergunta: calda de **50.000 L/ha**, dose aplicada **1.000 vezes** a prevista, talhão de **28.000 ha** (vírgula esquecida em 2,8). | Não proibir, mas pedir confirmação acima de um limite (ex.: calda > 1.000 L/ha, dose > 10× a prevista, talhão > 500 ha). |
| P15 | Um XML de nota com o texto "NaN" ou "Infinity" num valor passa para a prévia, e a tela de reais quebra (ver P5). | Tratar esses textos como "número inválido" = 0, com aviso. |

### Prioridade baixa

| # | O que acontece | Melhoria proposta |
|---|---|---|
| P3 | `lerIds` aceita "-1" e "0" (depois vira "não existe"). | Recusar já na leitura. |
| P4 | Na planilha, "01/01/99" vira 2099. | Ano de 2 dígitos acima de 50 = 19xx, ou recusar. |
| P5 | `reais(NaN)` derruba a tela. Hoje nenhuma conta conhecida gera NaN. | Mostrar "—" em vez de quebrar. |
| P18 | Cheque "123" e "000123" não são vistos como o mesmo número. | Comparar sem os zeros da esquerda. |
| P19 | Pagamento com data digitada errada (2062) não é apontado na conferência. | Apontar data mais de 1 ano no futuro. |
| C7 | No celular, quem manda um código já usado por outra pessoa recebe de volta o lançamento dela (id e situação). | Recusar quando o código é de outro usuário. |

## Segunda rodada (24/12/2026)

Site inteiro numa cópia local com MySQL 8: formulários com valores absurdos,
duas pessoas no mesmo registro, banco caindo, virada do ano, cópia e volta dos
dados, cliques em todas as telas e celular sem sinal. O que quebrou, tudo
corrigido e com teste:

| # | O que acontecia | Como ficou |
|---|---|---|
| R1 | Dose menor que 0,5 mL ou 0,5 g por hectare virava zero no banco, e a tela inicial, o Histórico e os alertas não abriam mais. | Recusada antes de gravar. Uma que já esteja como zero no banco é lida como 1 mL ou 1 g, e as telas abrem. |
| R2 | Número pequeno ou grande demais para a coluna (hectares, plantas, tanques, quantidades, parâmetros, galpão) virava "Erro de persistência". | Frase com o menor valor aceito. |
| R3 | Login de funcionário com o mesmo nome, só com o acento diferente: "Erro de persistência". Nome com espaço em dobro virava outro cadastro igual na tela. | Diz qual já existe; os espaços são juntados ao gravar e ao procurar (área, talhão, serviço, pessoa). |
| R4 | No painel, 30/02 era gravado como 02/03 na aplicação. | Recusado. |
| R5 | "Trocar tudo" com uma planilha só com o cabeçalho apagava todas as compras. | Recusado. |
| R6 | A mesma nota (XML) escolhida duas vezes, ou gravada por duas pessoas, contava em dobro. | Entra uma vez; a segunda pessoa é avisada. |
| R7 | Um arquivo ruim derrubava a prévia de todos, e um texto que não cabe barrava a planilha inteira. | O ruim fica de fora, com o motivo. |
| R8 | A correção de um administrador desfazia, sem avisar, a que outro salvou no meio. | Pede para olhar de novo. |
| R9 | Folha: o que não cabe no banco passava pela prévia e dava "tente de novo em alguns minutos". | Aparece na conferência, com a linha. |

## Terceira rodada (28 e 29/12/2026)

A colheita, os gastos, a medida e a dose, e a leitura da balança, na mesma cópia
local com MySQL 8.4. Nenhuma tela caiu e nada errado foi gravado. Sobraram
recados ruins, todos corrigidos e com teste:

| # | O que acontecia | Como ficou |
|---|---|---|
| R10 | Cadastro com um nome que o banco acha igual a outro e a gente não vê ("Mª" e "Ma", letra invisível copiada do WhatsApp): "Erro de persistência". | A letra invisível sai ao gravar, e o recado diz qual nome já existe. |
| R11 | Gasto com funcionário que não existe, em pedido montado à mão: "Erro de persistência". | Pede para escolher um funcionário da lista. |
| R12 | Folha: o mesmo funcionário escrito de dois jeitos ("Strauß" e "Strauss") passava pela prévia e dava erro ao gravar. | Aparece como repetido na prévia. Em meses diferentes, é o mesmo funcionário. |
| R13 | Compras: pedido montado à mão, com texto no lugar de número, virava erro no registro. | Recusado com uma frase. |
| R14 | Texto enorme colado num campo voltava inteiro no endereço do recado, e a página podia não abrir. | Só voltam as primeiras 500 letras. |

O que aguentou na leitura da balança:

- 98 arquivos absurdos (vazio, cortado, de outro programa, números e datas
  impossíveis) e 1.404 respostas absurdas na tela de conferir.
- Duas pessoas guardando, corrigindo, desfazendo e acertando ao mesmo tempo, em
  132 disputas: as contas no banco bateram depois de cada uma.
- O banco caindo, congelando ou perdendo a conexão no meio, 45 vezes: ou o
  arquivo entra inteiro, ou não entra nada.
- 150 mil pesagens em dez anos: todas as telas abrem em menos de meio segundo.
  A cópia dos dados leva 5 segundos e volta igual.
- O site antigo continua funcionando com as tabelas novas no banco.

E nos encontros entre as partes:

- **Acerto da turma enquanto o valor do alqueire muda:** ou paga pelo valor
  conferido, ou avisa que a conta mudou e não salva nada.
- **Desfazer um acerto que já bateu com o extrato do banco:** é recusado, e o
  recado diz para desfazer antes a ligação na aba Banco.
- **Cópia dos dados com gente lançando:** cada cópia sai inteira, sem gasto
  separado do pagamento dele.
- **Virada do ano com telas abertas:** o que foi aberto em 31/12 e enviado em
  01/01 fica no dia certo, e o acerto junta dias dos dois anos.

## Quarta rodada (30/12/2026)

As novidades do fim de dezembro: a contagem do galpão, vários equipamentos na
mesma aplicação, a foto do celular, a senha no painel do computador e os
arquivos que ficam nele quando o banco cai. Nada errado foi gravado. O que
apareceu, tudo corrigido e com teste:

| # | O que acontecia | Como ficou |
|---|---|---|
| R15 | Conferir a contagem de um produto que outra pessoa acabou de tirar do cadastro abria uma página de erro. | O recado diz que o produto não está mais no cadastro. |
| R16 | Pedido grande demais (foto acima de 3 MB) derrubava a conexão, sem resposta. O celular diminui a foto antes, então isso só vem de pedido montado à mão. | Recebe a resposta de que passou do tamanho. |
| R17 | Recado com o nome interno do campo: `Preencha o campo "taxa"`. | Usa o nome que está na tela: "calda por hectare". |
| R18 | Número com ponto na capacidade do equipamento e na dose recusada: "12.5 L". | Com vírgula: "12,5 L". |
| R19 | "Mandar para o sistema" dizia que "os arquivos" foram guardados quando só o das notas tinha saído do lugar. | O recado diz qual saiu. |
| R20 | Palavra enorme, sem espaço, na explicação de um gasto fixo empurrava a tela para o lado. | A palavra quebra a linha. |

O que aguentou:

- **Contagem do galpão:** 480 envios absurdos e três rodadas de 120 movimentos
  feitos por duas pessoas ao mesmo tempo. O saldo da tela ficou igual ao do
  banco depois de cada uma.
- **Vários equipamentos:** 162 envios absurdos no painel, 22 divisões tortas pelo
  celular e 40 disputas de duas pessoas aprovando a mesma anotação. Toda divisão
  fechou com o total.
- **Fotos:** arquivo que não é foto, código de outra pessoa, a mesma foto duas
  vezes ao mesmo tempo e 39 fotos de 3 MB juntas. O programa foi de 20 MB para
  194 MB de memória no pior caso e voltou para 53 MB.
- **Senha no computador:** sem entrar, nenhuma das 117 telas abre e nenhum dos 60
  formulários grava. Funcionário com PIN não entra no painel, e quem erra a senha
  5 vezes espera sem travar os outros.
- **Arquivos guardados:** quatro cliques ao mesmo tempo mandam uma vez só, e o
  arquivo copiado de volta não repete nada. Cortado, trocado ou com número
  impossível, ele fica no lugar e a tela avisa. Com o banco parado ou desligado
  no meio, nada sai do lugar e nada entra pela metade.
- **Todos os formulários do painel:** 17.340 envios com 51 valores absurdos.
  Nenhuma tela caiu, e nenhum recado saiu técnico.

## Como rodar

```
dart test test/robustez                 # os que não precisam de banco
dart test -t mysql test/robustez        # contra o MySQL (ver LEIA-ME.md)
```

O arquivo do celular está em `test/campo/campo_abuso_test.dart` no PR 34.
