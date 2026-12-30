# Equipe: cadastro, perfil, faltas, atestados e salário

A tela **Equipe** guarda quem trabalha na fazenda. **Equipe toda** é a lista;
**Mudar** abre o cadastro; o nome da pessoa abre o **perfil**, com os dias que ela
foi e faltou, os atestados e, para o dono, o salário. **Dias e faltas** é a
chamada de um dia, com todo mundo.

## As regras

**Nome**
- O nome é único na equipe, sem contar acento, maiúscula e espaço a mais. Nome
  repetido avisa enquanto a pessoa digita, e o servidor recusa.
- Com menos de 5 letras, só salva com o sobrenome ou com **Sem sobrenome**
  marcado. Quem já estava cadastrado assim continua valendo: a lista mostra
  **Falta o sobrenome**.
- Nome parecido ("José" e "José da Silva") só avisa.

**Celular**
- Quem ganha acesso ganha sempre um PIN novo. Marcando várias pessoas, a tela pede
  o PIN de cada uma (até 30 por vez).
- Desmarcar **Usa o celular** em **Mudar** desliga o login em todos os aparelhos.
- Quem **não trabalha no campo** não vai na lista do celular do funcionário. No
  celular do administrador aparece todo mundo.

**Dias**
- O dia se decide nesta ordem: serviço aprovado, "Foi" marcado à mão, atestado,
  "Faltou" marcado à mão. Nada disso é gravado como total: a conta é refeita em
  toda leitura.
- Dia só de colheita paga por alqueire conta como dia trabalhado, mas não entra na
  diária do diarista nem no ganho por dia do fixo. Ele já é pago na colheita.

**Recebe só CLT**
- Vale só para fixo. O que a pessoa colhe conta em alqueires, com valor zero, e ela
  não aparece no acerto nem no adiantamento.
- Marcar ou desmarcar com colheita ainda não paga pergunta o que fazer com esses
  dias. O que já foi pago não muda.

**Salário**
- Fica no **banco da folha** (`folha_salario`), e não com o cadastro. Só o dono vê,
  só pelo site e com a senha de novo, com a mesma trava da tela Folha.
- Cada salário vale a partir de um mês. Bruto e líquido são o que o dono escreveu:
  o sistema soma o ganho por dia, não desconta falta e não calcula INSS.
- Um salário nunca vai para o endereço da página, para o log nem para o rascunho do
  navegador.

**Dado pessoal:** diária, atestado e salário não aparecem para o funcionário nem
saem em recado de tela (`?ok=` e `?erro=`). A diária e os atestados vão na **Cópia
dos dados**, sem a foto do papel; o salário não vai.

## Onde está cada coisa

| O quê | Onde |
|---|---|
| Nome igual, curto e parecido | `lib/equipe/nome_da_pessoa.dart` (e o aviso ao vivo, em `assets/ui-shell.js`) |
| A situação de cada dia | `lib/equipe/dias_da_pessoa.dart` |
| Marcas e atestados | `lib/equipe/presenca.dart`, `lib/equipe/atestado.dart` |
| Quem entra no celular | `lib/equipe/acesso_ao_celular.dart` |
| Salários | `lib/folha/salarios.dart` |
| Gravar | `lib/painel_web/acoes/acoes_pessoas.dart`, `lib/painel_web/acoes/acoes_perfil.dart` |
| As telas | `lib/painel_web/telas/tela_equipe*.dart` |
| As tabelas | `banco/equipe_perfil.sql` e, para o salário, `banco/folha.sql` |

## Testes

- `dart test test/equipe test/folha test/painel_web/equipe_*_test.dart`: as
  regras, na memória, e o que cada botão grava.
- `dart test -t mysql -j 1 test/equipe test/folha`: as mesmas regras num MySQL de
  teste, com `CADERNO_TESTE_PODE_APAGAR=sim`.
- `test/navegador/equipe.mjs`: cliques e digitação num navegador de verdade, no
  computador e no celular.
