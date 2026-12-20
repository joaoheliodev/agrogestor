# Entrega `gemini/telas-web` — Telas web do painel (AgroGestor)

Data: 19/12/2026  
Branch: `gemini/telas-web` (criado a partir de `main` em `5f8bde5`)  
`main`: **não alterada** (aguarda revisão e junção pelo Claude)

## O que foi feito

### Parte 1 — Despesas e cheques (`bdd645a`)
- **`lib/despesas/modelos_despesas.dart`**: método `ContaDespesa.copiar`.
- **`lib/despesas/despesas_service.dart`**: camada de regras centralizada para despesas e cheques, com:
  - fila `_umPorVez` para serializar gravações simultâneas entre dois administradores e recarga do estado antes de aplicar cada mudança;
  - `assinaturaDoCheque` e `lerDataDespesa`;
  - avisos `ValorForaDoComumException` antes de gravar situações fora do comum (número de cheque repetido, valor diferente do extrato, data sem ano);
  - prévia e confirmação de importação de CSV.
- **`lib/painel_web/acoes/leitor_upload_csv.dart`**: leitor multipart em Dart puro (sem biblioteca externa), limite de 2 MB, aceita apenas `.csv`, recusa bytes nulos/binários e decodifica UTF-8 com fallback Latin-1.
- **`lib/painel_web/acoes/acoes_despesas.dart`**: ações POST, tokens temporários de prévia CSV e confirmação `"Conferi, pode salvar"`, exportação dos 3 arquivos CSV e registro em `_repos.auditoria.registrar` (com parâmetro opcional `String? por`, padrão `'painel do escritório'`).
- **`lib/painel_web/telas/tela_despesas.dart`**: nova aba **Despesas** (`/?aba=despesas`) com:
  - cartões de resumo no topo (cheques aguardando, contas atrasadas e vencendo nos próximos 7 dias);
  - lista de cheques aguardando desconto com botão inline **Dar baixa** (data padrão: hoje);
  - despesas do mês (seletor de mês, padrão atual), contas atrasadas/vencendo em 7 dias e comparativo mês a mês;
  - formulários para lançar conta do mês, lançar pagamento ou cheque (campos de número e quem recebeu exibidos só para cheque via `ui-shell.js` com `[data-so-cheque]`) e cadastrar/alternar `emUso` de contas;
  - envio de CSV do Google Planilhas com prévia antes/depois e confirmação + links de download para cópia em CSV;
  - lista de `ProblemaDespesa` (Conferir erros).
- **Testes**: `test/despesas/despesas_service_test.dart` e `test/painel_web/telas_web_test.dart`.

### Parte 2 — Corrigir e excluir registros (`a49cab3`)
- **`lib/painel_web/acoes/acoes_correcoes.dart`** e **`lib/painel_web/telas/tela_correcoes.dart`**: nova aba dedicada **Correções** (`/?aba=correcoes`) cobrindo os 6 tipos de registro (`area`, `talhao`, `insumo`, `aplicador`, `operacao`, `aplicacao`) delegando às regras de `ManutencaoService` e `TalhaoService`.
  - **Corrigir**: formulário preenchido com valores atuais + etapa intermediária de prévia (`Antes | Depois`) antes de **Confirmar**. Pede `"Conferi, pode salvar"` para área acima de 500 ha ou dose acima de 10x a prevista, e aplica `MotivoReaplicacao.chuva` quando abaixo do limite de chuva.
  - **Excluir**: consulta `apenasConferir: true` antes de exibir o botão; quando em uso, mostra o motivo e bloqueia a exclusão; quando livre, exibe tela de confirmação com **Não, voltar** em destaque e **Excluir** em vermelho (`cds--btn--danger`).
  - Auditoria em toda correção e exclusão com parâmetro opcional `String? por`.
- Correção aplicada na Parte 3 (`f4f3d0d`): no formulário de edição de `insumo`, o campo de tipo de produto colidia com o hidden `name="tipo" value="insumo"`; renomeado para `name="tipo_insumo"`.

### Parte 3 — Parâmetros da fazenda + persistência MySQL (`f4f3d0d`)
- **`banco/parametros.sql`**: tabela de linha única `parametros_fazenda` (`id_parametros = 1`) com `CREATE TABLE IF NOT EXISTS` e restrições `CHECK`.
- **`lib/repositories/mysql/conferencia_esquema.dart`**: adicionada `PecaDoBanco('parametros_fazenda', 'parametros.sql', 'parâmetros da fazenda')` (`obrigatoria: true`) para aviso em `bin/testar_conexao.dart`.
- **`lib/services/parametros_repository.dart`** e **`lib/services/parametros_repository_mysql.dart`**: implementações em memória e MySQL.
- **`lib/painel_web/acoes/acoes_parametros.dart`** e **`lib/painel_web/telas/tela_parametros.dart`**: nova aba **Parâmetros** (`/?aba=parametros`) com tolerância de sobredose (%), limite de chuva (horas) e fator de compra, explicações em português simples e auditoria com `String? por`.
- **`lib/painel_web/servidor_painel.dart`**: `parametros` agora vem de `_parametros` mutável, carregado em `iniciar()` (com fallback + log em `logs/erros.log` se um banco antigo ainda não tiver a tabela) e atualizado sem reiniciar para o `AprovacaoService` do celular e para `AcoesCorrecoes`.
- **Testes**: `test/services/parametros_repository_test.dart`, casos de `insumo`/`aplicador`/`operacao`/`aplicacao`/Parâmetros em `test/painel_web/telas_web_test.dart` e teste MySQL de `parametros_fazenda` em `test/repositories/modulos_mysql_test.dart`.

### Correção encontrada ao rodar a bateria do celular (`5b26059`)
- **`lib/campo/web/estilo_campo.dart`**: no PR #1 (`e808298`), o 4º botão (**Ajuda**) entrou na barra inferior `<nav class="menu-baixo">`, mas `.menu-baixo` mantinha `grid-template-columns: repeat(3, 1fr);`. Isso quebrava **Sair** para uma segunda linha (128 px) e cobria o botão `#form-aplicacao button[type=submit]` na tela do celular. Trocado para `grid-auto-flow: column; grid-auto-columns: 1fr;`, mantendo os 4 botões em uma única linha.

### Parte 4 — Painel no celular e Playwright (`76726ab`)
- **`lib/painel_web/assets/caderno-carbon.css`**: regras responsivas em `@media (max-width: 48rem)` para telas de 360 px: grades em coluna única, `min-width: 0`, `overflow-wrap: anywhere`, altura mínima de 44 px para botões/inputs/selects/summaries/links, rolagem horizontal apenas dentro de `.cc-table-scroll` (a página nunca rola para o lado), truncamento seguro do título no cabeçalho e adaptação de `.cc-inline-baixa` e `.cc-help-actions`. Visual desktop e impressão preservados.
- **`test/navegador/painel_no_navegador.mjs`**: mantidos os 16 cenários originais, adicionados 3 cenários desktop (Despesas, Correções, Parâmetros) e 1 rodada mobile `360×740` percorrendo todas as 12 rotas (`/compras/` + 11 abas) conferindo `document.documentElement.scrollWidth <= window.innerWidth`, menu mobile, altura >= 44 px dos botões e zero erros JS/dialogs.

### Ganchos pequenos nos arquivos compartilhados
- `lib/painel_web/cabecalho_carbon.dart`: 3 itens de menu (Despesas, Correções, Parâmetros).
- `lib/painel_web/paginas_painel.dart`: 3 `case` delegando para `tela_despesas`, `tela_correcoes` e `tela_parametros`.
- `lib/painel_web/servidor_painel.dart`: injeção opcional de `despesas`/`parametrosRepo`, carregamento de `_parametros`, rotas `GET /exportar/despesas/`, `POST /acao/despesas/importar-previa` e `case` das novas ações POST passando por `_tratarRequisicao` (CSRF preservado sem tocar em `protecao_pedidos.dart`).
- `lib/painel_web/assets/ui-shell.js`: alternância de `[data-so-cheque]` conforme a forma de pagamento selecionada.

## Decisões tomadas
1. **Aba dedicada `Correções`**: separou manutenção e exclusão dos cadastros rápidos do dia a dia, deixando uma ação por tela e espaço claro para a prévia `Antes | Depois`.
2. **Fila `_umPorVez` + recarga antes de gravar no `DespesasService`**: evita que dois administradores trabalhando ao mesmo tempo sobrescrevam a mudança um do outro.
3. **Parâmetro `String? por` nas 3 classes de ação** (`AcoesDespesas`, `AcoesCorrecoes`, `AcoesParametros`): pronto para o Claude conectar o nome do administrador autenticado ao juntar na `main`.
4. **Sem mexer em `bin/painel.dart`**: o quadro compartilhado marcava `bin/painel.dart` como exclusivo do Claude; `ServidorPainel` passou a escolher automaticamente a implementação MySQL quando `statusBanco.conexao != null` e memória quando `null` (mantendo parâmetros opcionais no construtor para testes).

## O que ficou de fora e por quê
- **Parar de regravar a tabela inteira em `DespesasRepositoryMysql.gravar`**: mantida a implementação transacional existente porque `pagamento_despesa` não possui chave natural única e a importação de CSV permite substituição completa do conjunto. A proteção contra concorrência entre dois administradores ficou resolvida pela fila `_umPorVez` e recarga antes de cada mudança no `DespesasService`.

## Diferenças entre o prompt e o código / quadro
- **Localização do quadro no Obsidian**: foi encontrado na raiz do cofre e movido para `Projetos/Fazenda/6 Colocar no ar/Fazenda - Quadro Claude e Gemini.md`, conforme `AGENTS.md`.
- **`bin/painel.dart`**: o prompt sugeria passar `despesas` ali, mas o quadro listava o arquivo como exclusivo do Claude. Optou-se por não editar `bin/painel.dart` e fazer a escolha automática dentro de `ServidorPainel`.
- **Colisão de campo `tipo` em `insumo`**: corrigido para `tipo_insumo` em `tela_correcoes.dart` e `acoes_correcoes.dart`.
- **Regressão pré-existente em `lib/campo/web/estilo_campo.dart`**: corrigida no commit `5b26059` para que os 65 cenários de `usuario_perdido.mjs` voltassem a passar.

## Organização do Obsidian
- Movido `Fazenda - Quadro Claude e Gemini.md` da raiz do cofre para `Projetos/Fazenda/6 Colocar no ar/`.
- Atualizados `Prompts/Prompts.md` e `Projetos/Fazenda/Fazenda.md` para ligar os 3 prompts desconexos (`log de segurança`, `documentação do Iosephus`, `telas web para o Gemini`), `[[Fazenda - Quadro Claude e Gemini]]` e `[[Iosephus - Ligação com o AgroGestor]]`.
- Conferência geral do cofre: 77 notas, 0 duplicatas e 0 órfãs reais (único wikilink pendente fora de modelos/código: `Fazenda - Plano para o AgroGestor online`, sinalizado ao Claude em `Recados`).

## Resultados dos testes
- `dart format --output=none --set-exit-if-changed .`: **226 arquivos, 0 alterados**.
- `dart analyze --fatal-infos`: **No issues found!**.
- `dart test -r compact`: **1.378 passaram, 0 falharam, 36 pulados (MySQL)**.
- `dart test -t mysql` (MySQL 8.4 com TLS real em Docker temporário na Parte 3, com os 8 scripts SQL incluindo `banco/parametros.sql`): **36 passaram, 0 falharam** (container e certificado temporário removidos após o teste; nenhum arquivo SQL/MySQL mudou na Parte 4).
- Playwright `test/navegador/painel_no_navegador.mjs`: **20 passaram, 0 falharam** (16 cenários anteriores + 3 novos desktop + varredura `360×740` em 12 rotas).
- Playwright `test/navegador/usuario_perdido.mjs`: **65 passaram, 0 falharam** (após o fix `5b26059` em `.menu-baixo`).

## Commits em `origin/gemini/telas-web`
- `bdd645a` — `feat(despesas): aba web de despesas e cheques com DespesasService, fila e CSV`
- `a49cab3` — `feat(correcoes): aba web para corrigir com prévia e excluir registros livres`
- `f4f3d0d` — `feat(parametros): aba web e persistência MySQL de parâmetros da fazenda`
- `5b26059` — `fix(campo): mantém os 4 botões do menu inferior do celular em uma linha`
- `76726ab` — `feat(painel): responsividade 360px e testes Playwright das telas novas`
- Commit deste documento: ver histórico de `gemini/telas-web`.
