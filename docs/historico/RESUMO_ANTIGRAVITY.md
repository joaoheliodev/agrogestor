# Resumo das Alterações — Branch `nao-mexer-antigravity`

> Branch criada a partir da `main` (`62d8988`). Nenhum commit foi feito na `main`, e nenhum arquivo do escopo de notas fiscais (`Nf 2026`, importação de NF-e XML ou telas financeiras de compras/gastos) foi alterado, para evitar conflitos com o branch `nao-mexer`.

---

## 1. O que mudou

### 1.1 Lógica de negócio, validações e consistência
- **Validação numérica (`lib/logica/calculos_calda.dart`, `lib/logica/calculo_desperdicio.dart`, `lib/logica/totais_desperdicio.dart`):** bloqueio de `NaN` e `Infinity` (`!valor.isFinite`) em todas as funções de calda, doses, conversão de unidades, desvio, desperdício, fator de compra e totalização por unidade.
- **Precisão em ponto flutuante (`lib/logica/alertas_operacionais.dart`, `lib/logica/calculo_desperdicio.dart`, `lib/logica/totais_desperdicio.dart`):** `avaliarCapacidade` passou a usar o mesmo arredondamento em 9 casas decimais de `viagensNecessarias` (evitando divergência em casos como `0.1 + 0.2` vs `0.3`); criada `quantidadeDesperdicadaNaArea(areaHa, dosePrevista, doseRealizada)`.
- **Novos cálculos puros para consultas rurais (`lib/logica/safra_cafe.dart`, `lib/logica/calculo_estoque.dart`):**
  - Ciclo da safra cafeeira de julho a junho (`safraDeCafe`, `periodoDaSafra`, ex.: `2025/2026`, `2026/2027`).
  - Normalização de entradas no galpão (`normalizarEntradaEstoque`: `L`, `mL`, `kg`, `g`, `ton`) e cálculo de saldo físico (`calcularSaldoEstoque`, `SituacaoEstoque` e sugestão de reposição com fator `0.95`).
- **Atomicidade nas edições e restrições (`lib/services/manutencao_service.dart`, `lib/services/talhao_service.dart`, `lib/models/aplicacao_insumo.dart`, `lib/repositories/memoria/repositorios_memoria.dart`):**
  - `corrigirArea`, `corrigirInsumo`, `corrigirAplicador`, `corrigirOperacao`, `corrigirAplicacao` e `TalhaoService.corrigir` agora revertem alterações em memória caso `repo.salvar(...)` lance `PersistenciaException`.
  - `AplicacaoInsumo.limparDoseRealizada()` adicionada para permitir rollback limpo de dose realizada antes nula.
  - `OperacaoRepositoryMemoria` passou a validar unicidade de `descricao` (equivalente à constraint `uk_operacao_nome` do MySQL).
- **Retorno enriquecido de avaliação (`lib/services/resultado_aplicacao.dart`, `lib/services/aplicacao_service.dart`):** adicionados `quantidadeRealizada` e `quantidadeDesperdicada` opcionais em `AvaliacaoInsumo`.

### 1.2 Camada de banco AWS RDS configurável e resiliente (modo offline)
- **Configuração externa fora do Git (`lib/repositories/configuracao_banco.dart`, `.env.example`, `.gitignore`):**
  - Mantida retrocompatibilidade integral com `ConfiguracaoBanco.doAmbiente`.
  - Adicionados `lerArquivoEnv` e `ConfiguracaoBanco.carregar()`, que lê automaticamente `DB_CONFIG_FILE`, `.env.local` ou `.env` e mescla com `Platform.environment` (dando prioridade às variáveis exportadas no sistema).
  - Suporte opcional a `DB_SSL_CA` (padrão `global-bundle.pem`), `DB_SSL_ENABLED` (padrão `true`) e `DB_TIMEOUT_SECONDS` (padrão `8`, limite `1..120`), com mascaramento de senha em `toString()`.
  - `.gitignore` atualizado para ignorar `.env.*` (mantendo `!.env.example`) e `*.config.local`. Nenhuma credencial foi gravada no código.
- **Conexão MySQL e fallback offline amigável (`lib/repositories/mysql/conexao_mysql.dart`, `lib/repositories/inicializador_banco.dart`, `lib/repositories/repositorios.dart`):**
  - Verificação prévia da existência do certificado `global-bundle.pem` com mensagem legível caso falte.
  - `inicializarRepositorios(...)`: ao rodar com `--mysql`, se o banco AWS estiver offline/desconectado ou o `.env` ainda não tiver sido preenchido, o app **não trava nem fecha** (a menos que `--exigir-mysql` seja informado): ele abre em modo local temporário com aviso claro em português (`diagnosticarErroBanco`).
- **Suporte somente-leitura para consultas sem mexer em NF-e (`lib/repositories/mysql/leitor_consulta_mysql.dart`, `lib/repositories/memoria/estoque_auditoria_memoria.dart`):**
  - Lê apenas quantidades físicas da tabela `item_compra` (sem preços/NF-e) e eventos de `historico_alteracoes`, com equivalente em memória (`EstoqueMemoria` e `AuditoriaMemoria`) quando offline.

### 1.3 Consultas consolidadas e melhoria das telas para usuário rural
- **Serviço de consultas (`lib/services/consulta_fazenda_service.dart` — `ConsultaFazendaService`):**
  - **Estoque no galpão:** entradas físicas, aplicado, reservado em aplicações pendentes, desperdício acumulado, saldo atual/projetado e sugestão de reposição.
  - **Consumo por talhão e safra:** rateia aplicações multi-talhão exatamente por `talhao.hectares * dose`, fechando o total da fazenda sem duplicar áreas.
  - **Desperdício detalhado:** totais por unidade, ranking por insumo (com contagens de atenção e crítico), por talhão, por equipamento (`drone`, `trator`, `bomba costal`) e reaplicações por imprevisto.
  - **Histórico e auditoria:** filtro por safra, talhão, insumo, período e apenas alertas, do mais recente ao mais antigo, mais trilha de auditoria.
- **CLI rural aprimorada (`lib/cli/menu_painel_rural.dart`, `lib/cli/menu_caderno.dart`):**
  - Banner explícito na abertura quando o banco AWS está offline.
  - Opção **`10`**: registro rápido em **3 passos simples** para campo (seleciona automaticamente operação/equipamento quando só há um).
  - Opção **`11`**: **Painel da Fazenda** com as **4 abas informativas** (`Estoque`, `Consumo por talhão e safra`, `Desperdício detalhado`, `Histórico e auditoria`) e lançamento interativo de entrada no galpão.
  - Opções `7..10` adicionadas em **Consultas** e linha `Safra:` exibida nos detalhes da aplicação, preservando integralmente toda a numeração e o fluxo anteriores (`1..9` e `1..6`).
- **Painel Web Rural sem dependências externas (`lib/painel_web/servidor_painel.dart`, `lib/painel_web/paginas_painel.dart`, `bin/painel.dart`, `bin/caderno.dart --web`):**
  - Servidor HTTP local em `dart:io` (sem alterar `pubspec.yaml`), com alto contraste, texto grande, botões grandes (`>= 54px`), aviso de banco AWS offline/online, botão de 1 clique para carregar dados de exemplo, lançamento rápido em 3 passos, atualização de dose realizada no histórico e abas navegáveis (**Nova Aplicação**, **Estoque (Galpão)**, **Talhão e Safra**, **Desperdício**, **Histórico**, **Cadastros**).

### 1.4 Testes automatizados adicionados
- [`test/logica/safra_e_estoque_test.dart`](test/logica/safra_e_estoque_test.dart): safra cafeeira, conversão/saldo de estoque, regressão de `NaN`/`Infinity` e precisão de ponto flutuante.
- [`test/repositories/inicializador_banco_test.dart`](test/repositories/inicializador_banco_test.dart): parser de `.env`, precedência de variáveis de ambiente, mascaramento de senha, diagnósticos AWS em português e fallback offline.
- [`test/services/consulta_fazenda_service_test.dart`](test/services/consulta_fazenda_service_test.dart): rateio por talhão/safra, estoque/reposição, desperdício detalhado, histórico/auditoria, unicidade de operação e rollback atômico em falhas de persistência.
- [`test/cli/menu_painel_rural_test.dart`](test/cli/menu_painel_rural_test.dart): aviso AWS offline na CLI, registro rápido em 3 passos e navegação nas 4 abas do painel.
- [`test/painel_web/servidor_painel_test.dart`](test/painel_web/servidor_painel_test.dart): servidor HTTP local, carregamento de exemplos, registro de aplicação multi-talhão, entrada no galpão, lançamento posterior de dose aplicada e renderização das abas.

---

## 2. Arquivos compartilhados tocados

Todas as modificações em arquivos existentes foram **pequenas e aditivas** (nenhum arquivo foi movido ou renomeado, e `pubspec.yaml` / `pubspec.lock` não foram tocados):

| Arquivo | Tipo de alteração |
| --- | --- |
| `.env.example` | Documentação das variáveis `DB_*`, TLS, timeout e `.env` |
| `.gitignore` | Inclusão de `.env.*`, `!.env.example`, `*.config.local` |
| `bin/caderno.dart` | Uso de `inicializarRepositorios` (fallback offline) e flags `--web` / `--porta=` / `--exigir-mysql` |
| `bin/main.dart` | Uso de `ConfiguracaoBanco.carregar()` com abertura tolerante quando AWS offline |
| `bin/testar_conexao.dart` | Uso de `ConfiguracaoBanco.carregar()` e `diagnosticarErroBanco()` |
| `tool/aplicar_sql.dart` | Uso de `ConfiguracaoBanco.carregar()` e mensagem amigável em falhas |
| `lib/cli/menu_caderno.dart` | Banner offline, linha `Safra:`, auditoria local, opções `10` e `11` no menu principal e `7..10` em consultas |
| `lib/models/aplicacao_insumo.dart` | Método aditivo `limparDoseRealizada()` |
| `lib/logica/alertas_operacionais.dart` | Arredondamento consistente em `avaliarCapacidade` |
| `lib/logica/calculo_desperdicio.dart` | Validação `!isFinite` + função aditiva `quantidadeDesperdicadaNaArea` |
| `lib/logica/calculos_calda.dart` | Validação `!isFinite` nas funções existentes |
| `lib/logica/totais_desperdicio.dart` | Validação de `DoseNaArea` e precisão no excesso |
| `lib/repositories/configuracao_banco.dart` | `ConfiguracaoBanco.carregar`, `lerArquivoEnv`, opções TLS/timeout e `toString()` seguro |
| `lib/repositories/repositorios.dart` | Campos aditivos opcionais (`avisoOffline`, `entradasEstoque`, `auditoria`, `leitorConsultaMysql`) |
| `lib/repositories/memoria/repositorios_memoria.dart` | Validação `UNIQUE` em `OperacaoRepositoryMemoria` |
| `lib/repositories/mysql/conexao_mysql.dart` | Checagem prévia do certificado TLS, timeout configurável e `testar()` |
| `lib/services/aplicacao_service.dart` | Preenchimento opcional de `quantidadeRealizada` e `quantidadeDesperdicada` |
| `lib/services/resultado_aplicacao.dart` | Campos opcionais `quantidadeRealizada` e `quantidadeDesperdicada` em `AvaliacaoInsumo` |
| `lib/services/manutencao_service.dart` | Rollback atômico em `corrigir*` se `salvar` falhar |
| `lib/services/talhao_service.dart` | Rollback atômico em `corrigir` se `salvar` falhar |

---

## 3. O que falta configurar amanhã (Credenciais AWS RDS)

1. Copie o modelo `.env.example` para `.env` na raiz do projeto (arquivo ignorado pelo Git):
   - Windows PowerShell: `Copy-Item .env.example .env`
   - Linux/macOS: `cp .env.example .env`
2. Preencha no `.env` os dados do RDS quando o banco voltar ao ar:
   - `DB_HOST` (endpoint da instância AWS RDS)
   - `DB_PORT` (`3306`)
   - `DB_NAME` (`caderno_fazenda`)
   - `DB_USER` (usuário da aplicação, ex.: `agrogestor_app`)
   - `DB_PASSWORD` (senha do usuário)
3. Garanta que o certificado TLS `global-bundle.pem` da AWS está na raiz do projeto (ou aponte o caminho em `DB_SSL_CA` no `.env`).
4. Confirme que o Security Group do RDS na AWS libera a porta `3306` para o IP da máquina que vai rodar o sistema.
5. Caso o schema no banco ainda não tenha recebido a migração de reaplicação, confira `banco/alter_aplicacao_reaplicacao.sql`.
6. Valide a conexão antes de abrir o app:
   ```powershell
   dart run bin/testar_conexao.dart
   ```

---

## 4. Como rodar o app e os testes

### Menu no terminal (CLI)
```powershell
# Modo em memória (dados somem ao sair)
dart run bin/caderno.dart

# Tentando conectar no MySQL da AWS (abre local temporário com aviso se AWS estiver offline)
dart run bin/caderno.dart --mysql

# Falhar imediatamente se a AWS estiver offline
dart run bin/caderno.dart --mysql --exigir-mysql
```

### Painel Web Rural (botões grandes e 4 abas no navegador)
```powershell
# Em memória (http://127.0.0.1:8080/)
dart run bin/painel.dart

# Com MySQL da AWS (ou fallback offline com aviso claro)
dart run bin/painel.dart --mysql

# Alternativa direto pelo binário principal (porta opcional)
dart run bin/caderno.dart --web --porta=8080
dart run bin/caderno.dart --web --mysql
```

### Demonstração e diagnóstico de conexão
```powershell
dart run bin/main.dart
dart run bin/testar_conexao.dart
```

### Formatação, análise estática e testes automatizados
```powershell
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
```
