## Não lançado

### Adicionado

- **Aba Preço (30/12/2026):** em **Relatórios**, só no painel. A secretária escreve o preço por litro ou por quilo de cada produto, e a tela mostra quanto cada talhão gastou em reais, no total e por hectare, na safra e na área escolhidas. É opcional e temporária: nada mais no sistema usa esses preços. Produto sem preço fica fora da soma, e a tela diz quais faltam. Precisa de `banco/preco_insumo.sql`, que só acrescenta. Guia em `docs/preco/LEIA-ME.md`.

- **Receita no celular e talhões de áreas diferentes (30/12/2026):** precisa de `banco/receita_celular.sql`, que só acrescenta: o site antigo continua abrindo o banco.
  - **Receita de cada produto:** o funcionário escreve quanto vai a cada 1.000 ou 100 litros de água e o total de calda, e o celular diz quanto produto dá. **Quanto gastou no total** se preenche com essa conta, até ele escrever outro número. Tudo é opcional.
  - **Na aprovação** (computador e celular), o total de calda e a receita já vêm escritos, e a tela diz quanto a receita pedia e quanto foi gasto. A dose pedida sai da receita, a não ser que o administrador escreva outra.
  - **Talhões de áreas diferentes** na mesma anotação do celular e na mesma **Nova aplicação**: trocar de área não desmarca mais os talhões. Na colheita continua um por vez, e área fora da lista vai sozinha.
  - **Nova aplicação:** a dose também pode ser em litros a cada 100 litros de calda (`L/100L`).

- **Cadastro e perfil da equipe (30/12/2026):** guia em `docs/equipe/LEIA-ME.md`. Precisa de `banco/equipe_perfil.sql`, que só acrescenta: quem já está cadastrado continua valendo, e o site antigo continua abrindo o banco. O salário precisa também do `banco/folha.sql`, rodado de novo.
  - **Equipe toda:** dá para marcar várias pessoas e dar o celular a todas de uma vez, cada uma com o seu PIN. **Acrescentar pessoa** e **Mudar** têm as mesmas opções: sem sobrenome, preço da diária, recebe só CLT, usa o celular, não trabalha no campo e observação. Só o nome é obrigatório.
  - **Nomes:** nome igual avisa enquanto a pessoa digita e não salva. Nome com menos de 5 letras pede o sobrenome ou a caixa **Sem sobrenome**, e a pessoa fica com a etiqueta. Nome parecido só avisa.
  - **Perfil:** o nome da pessoa abre os dias que ela foi, os que faltou e os atestados, com a foto do papel, por mês e no ano. Dia de serviço aprovado conta sozinho. Para diarista, mostra quantas diárias são.
  - **Dias e faltas:** a chamada de um dia, com todo mundo.
  - **Salário bruto e líquido** de quem é fixo, com o ganho por dia, no perfil. Só o dono vê, com a senha de novo, como na Folha.
  - **Recebe só CLT:** a pessoa não ganha pelos alqueires, e o que ela colhe continua contando para o talhão.
  - Quem não trabalha no campo não aparece na lista do celular do funcionário.
  - Um valor pela metade num campo que a tela escondeu não trava mais o botão de salvar, em nenhum formulário.

- **Publicar pelo navegador (30/12/2026):** o `deploy/pela_aws.sh` publica de qualquer computador, pelo CloudShell da AWS, sem o Dart, o `.env` nem a chave SSH. Pede só a senha do administrador do banco e fecha sozinho a entrada que abriu no servidor. Guia em `docs/deploy/LEIA-ME.md`.

- **Contagem do galpão, vários equipamentos, fotos do celular e painel do computador (30/12/2026):** precisa de `banco/contagem_equipamentos_fotos.sql`, que só acrescenta: o site antigo continua abrindo o banco.
  - **Contagem do galpão:** em **Estoque**, **Contar** acerta o saldo com o que tem de verdade. O que faltou aparece em **Desperdício** e some sozinho quando chega a anotação que o explica. Dá para desfazer. Guia em `docs/estoque/LEIA-ME.md`.
  - **Vários equipamentos na mesma aplicação:** cada um tem os hectares que fez e a calda dele, na **Nova aplicação** e nas **Aprovações** (no computador e no celular). As viagens e o desperdício contam a parte de cada um. Quem não sabe a divisão marca isso e põe uma calda só.
  - **Fotos no celular:** até três por anotação, se a pessoa quiser. A anotação vai primeiro e nunca espera a foto; sem sinal, a foto fica no celular e vai depois. O administrador vê as fotos antes de aprovar. Não vão na Cópia dos dados.
  - **Painel aberto no computador:** com o banco ligado, pede a senha do administrador, como o site.
  - **Mandar para o sistema:** os gastos e as notas que ficaram guardados no computador quando o banco caiu aparecem no **Início** e vão com um botão, sem repetir o que já está lá.
  - Sem o banco, as telas do computador dizem isso numa frase simples. No celular, quantidade pequena demais para a área avisa antes de enviar.
  - A capacidade do equipamento e a dose recusada saem com vírgula: "12,5 L", e não "12.5 L".

- **Arquivo da balança da colheita (29/12/2026):** guia em `docs/colheita/balanca.md`. Precisa de `banco/balanca.sql`, que só acrescenta: o site antigo continua abrindo o banco.
  - **Colheita > Balança** lê o arquivo que a balança exporta. A tela mostra o que tem nele, a secretária diz quem é cada um e qual é cada talhão, e a colheita do período entra de uma vez. Nos arquivos seguintes, quem já foi dito vem certo.
  - Os alqueires saem de cada pesagem, com o peso do alqueire daquela hora. Mudar **Peso e valor** só muda o valor em reais.
  - A mesma pesagem não entra duas vezes, e a colheita que já estava anotada à mão ou pelo celular pergunta antes de somar.
  - Quando pagam com um peso de alqueire diferente do que a balança escreveu, a secretária marca as pesagens e escreve o peso certo. A tela mostra os dois.
  - Pesagem no nome errado se corrige com o motivo, e o arquivo inteiro pode ser desfeito. Quem já recebeu não muda sem desfazer o acerto.
  - O aviso de que falta o valor do alqueire abre **Peso e valor** no dia em que falta, e não mais no de hoje, também no acerto.

- **Recados que ainda saíam técnicos (29/12/2026):** o que a terceira rodada dos testes de abuso achou, em `docs/durabilidade/testes_de_abuso.md`.
  - Nome que o banco acha igual a outro ("Mª" e "Ma", letra invisível copiada do WhatsApp) volta dizendo qual já existe, e não com "Erro de persistência". Na folha, aparece como repetido na prévia.
  - Gasto com funcionário que não existe e pedido inválido em Compras são recusados com uma frase.
  - Texto enorme colado num campo não volta mais inteiro no endereço da página.

- **Medida e dose na Nova aplicação (24/12/2026):** precisa de `banco/dose_precisa.sql`, que não muda nenhuma dose: o site antigo continua abrindo o banco.
  - A medida (mL, L, g ou kg) não vem mais escolhida: antes vinha em mL, e quem escrevia 0,4 pensando em litros gravava 0,4 mL.
  - A dose é guardada com seis casas, e não três: vai até 0,001 mL ou 0,001 g por hectare. A dose que sai do total anotado no celular também fica mais exata.
  - Dose menor que 1 mL ou 1 g por hectare pergunta antes de gravar, em vez de ser recusada.
  - Na tela pequena, o campo que falta preencher não fica mais atrás da barra do topo.

- **Gastos, cheques e extrato da fazenda (24/12/2026):** guia em `docs/despesas/LEIA-ME.md`. Precisa de `banco/gastos.sql`, que não apaga nada: o site antigo continua abrindo o banco.
  - A tela **Despesas** virou **Gastos**, em sete partes: Lançar gasto, Para resolver, Extrato, Cheques, Banco, Funcionários e Tipos e fixos. Cada gasto é uma linha, com o que foi, o dia, como pagou, de quem é e a foto do recibo.
  - **Gasto que vem todo mês** tem valor combinado, com a data em que passou a valer. O mês que veio diferente, ou que ninguém lançou, avisa em Para resolver e no Início até alguém explicar.
  - **Cheque** é lançado sem o dia de cair. A tela mostra quanto do saldo do banco já está comprometido com cheques em aberto, e avisa quando um está parado há mais de 60 dias.
  - **Conferir com o banco:** a secretária traz o extrato em OFX. O que bate se liga sozinho, o cheque que caiu ganha a data, e o que saiu da conta sem ninguém lançar fica para resolver.
  - **Funcionários:** quanto cada um custou além do salário, com a média por mês e o que foi pago pela colheita à parte.
  - Dois PDFs: o **da dona da fazenda**, com poucas frases, sinais em verde, amarelo e vermelho e gráficos; e o **da lista filtrada**, gasto por gasto. Pagamento que ninguém identificou aparece com a explicação ou como pendente.
  - **Histórico** diz o que mudou em palavras simples e deixa ver as mudanças mais antigas.
  - Duas pessoas no mesmo gasto, pagamento ou gasto fixo: quem ficou com a tela aberta desde antes é avisado e vê como está agora, em vez de desfazer o que a outra mudou.
  - O log de acesso do servidor não guarda mais o recado das telas, que podia ter nome de funcionário e valor (`deploy/Caddyfile`). Vale para o site todo.
  - A leitura dos gastos fica na memória do servidor e só é refeita quando o banco muda: com dez anos de dados, as telas passaram de 3 segundos para menos de meio segundo.
  - Manual da secretária e quatro perguntas prontas na Ajuda.

- **Colheita do café (24/12/2026):** guia em `docs/colheita/LEIA-ME.md`. Precisa de `banco/colheita.sql`, que só acrescenta: o site antigo continua abrindo o banco.
  - Tela **Colheita** no painel (`/?aba=colheita`): lançar o que cada pessoa colheu num talhão e dia, em alqueires ou em quilos da balança; peso e valor do alqueire por talhão, guardados por data; acerto por dias escolhidos, com vários acertos por pessoa; adiantamento; recibo para imprimir; e o colhido por talhão e por pessoa, com planilha.
  - **Acertar a turma toda** fecha de uma vez o acerto de quem está marcado, nos dias escolhidos: entram todos, ou nenhum. Cada pessoa fica com o seu recibo, e todos saem em uma impressão só. O nome da fazenda, em **Parâmetros**, sai impresso no recibo.
  - O pagamento diz como foi feito (Pix com a chave da pessoa, cheque com número e banco, dinheiro ou transferência) e vira um gasto do tipo Colheita sozinho. Desfazer tira dos gastos.
  - **Equipe > Temporários**: cadastra a turma inteira de uma vez, dá a saída, e mostra quem ainda tem para receber. A pessoa da equipe ganhou chave Pix.
  - No celular, a colheita pede um talhão por vez, "Como você mediu?" e quanto cada um colheu, com busca de nome. O administrador aprova no painel ou no celular, e o nome novo entra na equipe como temporário.
  - Os serviços da colheita contam em `alqueires`, e não mais em `medidas`.

- **Bateria de testes e correções (24/12/2026):**
  - Dose menor que 0,5 mL ou 0,5 g por hectare era gravada como zero, e a tela inicial, o Histórico e os alertas não abriam mais. Agora é recusada antes de gravar. Se uma já ficou como zero no banco, as telas abrem de novo.
  - Números que não cabem no banco (hectares, plantas, tanques, quantidades, parâmetros, galpão) voltam com uma frase, e não com "Erro de persistência". O mesmo para o nome que só muda no acento e para o dia que não existe (30/02).
  - Compras: "Trocar tudo" com uma planilha vazia não apaga mais o que havia; a mesma nota escolhida duas vezes, ou gravada por duas pessoas, entra uma vez só; um arquivo ruim não atrapalha os outros.
  - Correções: quando duas pessoas corrigem o mesmo registro, a segunda é avisada, em vez de desfazer a primeira.
  - Folha: o que não cabe no banco aparece na conferência, com a linha do arquivo, antes de gravar.

- **Menu do lado esquerdo, tela inicial, logo e anos de uso (23/12/2026):**
  - O menu saiu do alto e foi para o lado esquerdo, separado por assunto; no celular e na tela estreita ele abre pelo botão **Menu**.
  - Tela inicial em `/` com "Bem-vindo ao sistema AgroGestor" e o botão **Iniciar**, que abre o login. Os dois logins (`/campo/` e `/entrar`) têm a troca **Funcionário / Administrador**. O nome AgroGestor aparece só ali.
  - A logo da fazenda (o "A" em listras) no menu, nos logins, na aba do navegador, no papel impresso, no app instalado e no APK. O desenho está em `assets/logo.svg`; os ícones saem dele com `tool/gerar_icones.mjs`.
  - Visual próprio nas telas do computador e do celular (`painel.css`, `entrada.css`, `estilo_campo.dart`): saíram o Carbon e a IBM Plex, os cartões iguais com faixa colorida, os rótulos em caixa-alta, os números de enfeite, os textos que repetiam o título e as palavras de informática. Vermelho só para erro, atraso e falta; amarelo só para o que está esperando.
  - **Cópia dos dados** (`/?aba=copia`): baixa um `.zip` com um CSV por tabela, sem senha, PIN nem folha. `tool/voltar_copia.dart` põe a cópia num banco novo e vazio, e `tool/copia_de_seguranca.dart` passou a gerar o mesmo arquivo. Precisa de `banco/anos_de_uso.sql` (tabela `copia_dados`).
  - Listas em páginas (Aprovações, Histórico, Serviços, Correções, Compras), somas feitas pelo banco e tudo medido com dez anos de dados: `docs/durabilidade/LEIA-ME.md`.
  - "Estoque baixo" compara com os últimos 12 meses, e produto parado há mais de dois anos vira "Sem uso".
  - Servidor: limite de tempo para conexão parada no Caddy, certificado do RDS atualizado a cada publicação e reinício às 3h30 quando uma atualização de segurança precisar.

- **Rodada 4 (21/12/2026):**
  - Rastro no log de segurança dos ataques que escapavam: `login_ok` com `aparelho_conhecido` (cookie `campo_aparelho`) no celular e no `/entrar`, e `login_falhou` com `motivo: formato_invalido` quando o usuário não é número ou o PIN do trabalhador tem algo além de dígitos (o texto digitado nunca vai para o log). No Iosephus viram as regras 32 e 33.
  - Log de acesso do Caddy em JSON (`/var/log/caddy/acesso.log`, rotação de 10 MiB) e coleta no CloudWatch (`/systemagro/caddy/acesso`). O instalador confere o Caddyfile novo com `caddy validate` antes de trocar: com erro, o Caddy fica com o anterior e o site continua no ar.
  - Ajudante com IA conferido com as telas reais: exemplos novos de serviços, produção e aparelho bloqueado, e `test/ajuda/rotulos_dos_manuais_test.dart`, que avisa quando um rótulo citado nos manuais some das telas.
  - Um texto só para as plantas do talhão: "Quantas plantas (pés, opcional)".

- **Serviços do café e visual "placa de talhão" (Rodada 3):**
  - Identidade visual "placa de talhão" com fonte local **Atkinson Hyperlegible Next** (400/700, `latin`/`latin-ext`, OFL), tokens OKLCH `--sa-*` com fallback hex, ícones Tabler SVG locais, nome **SystemAgro** nas três interfaces e selo do cabeçalho em uma linha (`Sem AWS` / `AWS online`).
  - Página inicial **"Hoje na Fazenda"** (`/?aba=inicio`) com as 5 seções: pendentes para aprovar, estoque baixo, últimas aplicações, serviços da semana por talhão e atalhos (`Nova aplicação`, `Serviços`, `Despesas`).
  - Banco e regras: `banco/servicos_campo.sql` idempotente (sem `SUPER`/`DEFINER`), `banco/systemagro.sql` atualizado (27 tabelas, 14 operações padrão, 14 triggers), `UsoEquipamento`, `categoriasDeServico`, `unidadesDeProducao`, `Talhao.plantas`, `PessoaEquipe`, `Servico`, `ConsultaServicos` e quantidade por pessoa opcional (0..N pessoas, só quando conta produção e com 1 talhão).
  - Segurança e desempenho: timeout de 15 s com descarte e reconexão em `ConexaoMysql`, fila do administrador em lote sem N+1, `tentarServirAtivoCarbon` no `ServidorCampo` após conferência de origem, CSP `form-action 'self'`, `X-Content-Type-Options: nosniff` e `X-Frame-Options: DENY` em `/api/ajuda`, e eventos `folha_importada` (sem valores/nomes) e `sessoes_encerradas` em `logs/seguranca.log`.
  - Telas do celular e aprovações: fluxo "O que você fez?" primeiro, produção opcional por pessoa com aviso de 2+ talhões preservando valores digitados, total da turma ao vivo, múltiplas "Outra pessoa", avisos não bloqueantes, `"Lançar o mesmo serviço em outro talhão"`, aba `Meus` com `"Corrigir e enviar de novo"`, aprovação de serviços sem produto, cadastro rápido na equipe, filtro por categoria e motivos rápidos.
  - Aba **Serviços** no painel (`/?aba=servicos`) com filtros, resumo por pessoa/talhão (com barra de progresso em `plantas`/`mudas`/`covas`), semana, lista de aprovados e exportação CSV segura (`;`, BOM, formato BR e proteção contra CSV injection); cadastros de tipos de serviço, pessoas da equipe (sem salário) e plantas do talhão.
  - **Agente de ajuda (DeepSeek):** exportador `tool/exportar_ajuda.dart` sem wikilinks `[[`/`]]`, prompts de texto puro com glossário rural e exemplos few-shot alinhados aos rótulos reais, sanitizador `limparRespostaAjuda` (remove `<think>`, Markdown/tabelas aninhadas, tachado e HTML comum) e manuais reexportados separados entre trabalhador e administrador.
  - `ManutencaoService` passa a bloquear exclusão de talhão ou operação usados em serviços aprovados, e `tool/limpar_dados.dart` inclui as 5 novas tabelas de serviços e equipe na ordem segura de FKs.

- Notas fiscais e compras (`lib/notas/`, `lib/cli/menu_notas.dart`): a planilha "Nf 2026"
  dentro do Caderno. Leitura de NF-e XML portada do Apps Script (tonelada agora vira kg),
  leitura e escrita do CSV da planilha, conferência de erros, consultas de gastos e
  ligação das compras de insumo ao cadastro. Opção 10 do menu, `bin/notas.dart`, painel
  no navegador em `bin/painel.dart` e tabela `nota_fiscal_item`
  (`banco/notas_fiscais.sql`). Guia em `docs/notas_fiscais/LEIA-ME.md`.
- POO: `Entidade` (base com id), `Aplicacao`, `AplicacaoInsumo`, `UnidadeDose` e a
  função `criarAplicador`.
- Exceções `DadoInvalidoException` e `RegistroNaoEncontradoException`.
- Lógica: `alertas_operacionais.dart` (chuva, capacidade e sobredose),
  `normalizacao_dose.dart` (líquido ou sólido) e `totais_desperdicio.dart`.
- Camada de dados: interfaces de repositório, implementação provisória em memória e
  `ConfiguracaoBanco` (lê as variáveis de ambiente).
- Serviços: `AplicacaoService` (registrar aplicação e resumo de desperdício),
  `TalhaoService` e `ParametrosOperacionais`.
- Demonstração no terminal em `bin/main.dart` (dados em memória).
- `banco/RESERVADO_PARA_SQL.md`: onde o SQL entra e o mapa entre tabelas e classes.
- `docs/fluxograma/fluxo_dados.md`: fluxograma do percurso do dado (PI-022).
- PI-023: repositórios MySQL em `lib/repositories/mysql/` (um por interface), com
  `ConexaoMysql` (conexão com TLS) e funções de apoio. Usam o pacote `mysql_client_plus`.
  `AplicacaoRepositoryMysql` grava a aplicação, os talhões e os insumos numa transação.
- `bin/main.dart --mysql` roda a demonstração no MySQL (sem o argumento, continua em
  memória). `bin/testar_conexao.dart` confere a conexão.
- `dart_test.yaml` com a tag `mysql` e teste de integração do `AreaRepositoryMysql`, que só
  roda com as variáveis `DB_*` exportadas (sem elas é pulado, e o CI segue sem banco).
- Testes das funções de conversão do repositório MySQL (`ajuda_mysql_test.dart`).
- Menu interativo em `bin/caderno.dart` (código em `lib/cli/`): cadastros, registro de
  aplicação, consultas, resumo de desperdício, calculadora com uma opção para cada função de
  `lib/logica`, parâmetros operacionais e dados de exemplo. Roda em memória e, com `--mysql`,
  no banco.
- `Repositorios` (`lib/repositories/repositorios.dart`): monta os seis repositórios, em
  memória ou no MySQL. `garantirDadosExemplo` (`lib/cli/dados_exemplo.dart`): cria os
  cadastros de exemplo sem duplicar.
- Testes do menu em `test/cli/`, com o `TerminalSimulado` (terminal com respostas prontas).
- Testes para tudo o que foi adicionado.
- `test/cli/sessoes_aleatorias_test.dart`: 250 sessões sorteadas no menu (semente fixa) que
  falham se aparecer "Erro inesperado" ou se sobrar um registro apontando para outro que
  foi excluído.
- `viagensNecessarias` (`lib/logica/calculos_calda.dart`): quantas viagens o aplicador faz
  para levar uma quantidade (divisão arredondada para cima).
- `AplicacaoService.calcularCarga`: calcula, sem gravar, o volume de calda, a massa de
  sólidos e as viagens. O menu usa na conferência antes de gravar.
- `ResultadoAplicacao.viagensCalda` e `viagensSolidos`.
- Menu: opções **8 (Corrigir um registro)** e **9 (Excluir um registro)** para área, talhão,
  insumo, aplicador, operação e aplicação (código em `lib/cli/menu_manutencao.dart`).
  Corrigir mostra o que vai mudar e só grava depois da confirmação; excluir recusa o que
  está em uso e pede a confirmação (padrão "não"). A dose realizada de uma aplicação é
  corrigida em mL/ha, L/ha, g/ha ou kg/ha, com aviso quando passa de 10 vezes a prevista.
- `ManutencaoService` (`lib/services/manutencao_service.dart`) e
  `ExclusaoNegadaException`: as regras de corrigir e excluir, iguais na memória e no MySQL.
- `Interacao.editarTexto`, `editarTextoOpcional`, `editarNumero`, `editarNumeroOpcional` e
  `editarData` (Enter mantém o valor atual), e `plural`, `descreverInsumo`,
  `descreverTalhao` e `descreverAplicacao` em `formato.dart`.

- Reaplicação por imprevisto: `Aplicacao` guarda as horas até a chuva (`horasAteChuva`) e o
  motivo (`MotivoReaplicacao`: chuva, sol/calor, vento, outro). O registro pergunta a lista
  de imprevistos; o detalhe da aplicação mostra os ALERTAS no topo; a lista marca
  `REAPLICAR`; a consulta "Aplicações a reaplicar (imprevistos)" lista e conta por
  imprevisto. Corrigir uma aplicação (opção 8) também muda a chuva e o motivo.
  `AplicacaoService.decisaoDeChuva` e `avisosDeReaplicacao` (`formato.dart`),
  `Interacao.editarOpcaoOpcional`.
- Banco: `aplicacao` ganha as colunas `horas_ate_chuva` e `motivo_reaplicacao` (o
  `ALTER TABLE` está em `banco/RESERVADO_PARA_SQL.md` e precisa rodar antes de usar
  `--mysql` com esta versão). É por elas que o BI conta as reaplicações.
- Banco (PI-012, PI-017, PI-018): os scripts SQL da frente de Modelagem de Dados passam a
  ficar no repositório, em `banco/`: `schema.sql` (11 tabelas), `triggers.sql` (14 triggers
  de auditoria), `alter_aplicacao_reaplicacao.sql`, `seeds/` (base do Diogo) e
  `povoamento/` (dados reais e fictícios de teste, `corrigir_ids.sql` e os scripts para
  desfazer). Também entram `recriar_do_zero/tudo_em_um.sql`, `testes/` (conferência,
  auditoria e usuário local) e `validacao/validar_cadeia.sh`, que roda a cadeia inteira num
  MySQL local descartável e confere os resultados. O `banco/README.md` explica a ordem de
  execução e o porquê de cada script; o detalhe está em `docs/banco/porque_de_cada_script.md`.
- `tool/aplicar_sql.dart`: executa um arquivo `.sql` no MySQL da AWS, comando por comando,
  conectando como administrador (senha pedida no terminal, sem eco). Entende `DELIMITER` e
  recusa `DROP DATABASE` sem `--permitir-drop-database`.

### Alterado

- **Total de calda no lugar da calda por hectare (30/12/2026):** precisa de
  `banco/calda_total.sql`, que só acrescenta. Nas **Aprovações** (computador e
  celular) e na **Nova aplicação**, a pessoa escreve quantos litros foram, água mais
  produto, e a tela mostra quanto dá por hectare nos talhões marcados. Com vários
  equipamentos, cada um tem os seus litros. Total menor que o produto gasto pede para
  conferir. O total fica guardado, aparece no **Histórico** e pode ser arrumado em
  **Correções**. As aplicações antigas ficam sem ele. Produto em quilos não pergunta a
  calda, nem na **Nova aplicação** nem nas **Aprovações**, a não ser que tenha receita.
- `Area`, `Talhao`, `Insumo`, `Operacao` e `Aplicador` passaram a validar os dados no
  construtor e nos setters. Campos obrigatórios agora são `required` e não aceitam
  valor vazio ou inválido.
- `.env.example`: variáveis trocadas de PostgreSQL para MySQL e **sem valores**
  (só os nomes).
- `.gitignore`: passa a ignorar `*.local.sql` (scripts SQL com senha real) e
  `global-bundle.pem` (certificado público da AWS, que cada pessoa baixa).
- `README.md`: reescrito para explicar o código (camadas, papel de cada classe, fluxo
  principal, como rodar e onde o SQL entra). Removidas as menções a `Funcionario`,
  `Maquinario`, estoque mínimo e `bi/dashboard.pbix`, que não existem mais.
- `docs/fluxograma/fluxograma.md`: aviso de que está desatualizado, com links para a
  versão atual.
- `README.md` e `banco/RESERVADO_PARA_SQL.md`: passam a descrever o repositório MySQL,
  como rodar com `--mysql` e o mapa entre as tabelas do banco e as classes.
- `bin/main.dart` passou a usar `Repositorios`, `garantirDadosExemplo` e as funções de
  `lib/cli/formato.dart`, em vez de ter cópias próprias. A saída da demonstração não mudou.
- `README.md`: seção "Usando o menu" e o menu na estrutura, na arquitetura e no roteiro da
  apresentação.
- A capacidade do aplicador passou a valer **por viagem**: uma aplicação maior que ela não é
  mais recusada, é gravada inteira e o resultado informa as viagens necessárias (o drone de
  70 kg aplicando 76 kg faz 2 viagens). O menu mostra a carga e as viagens na conferência e
  no resultado, e não pergunta mais por "outra taxa". A calculadora (opção Capacidade)
  também mostra as viagens. `avaliarCapacidade` e `ResultadoCapacidade` continuam, agora
  com o sentido "cabe numa viagem só?".
- `bin/main.dart`: o exemplo de erro de capacidade virou um exemplo de aplicação com mais de
  uma viagem (só calcula, não grava). A saída da demonstração mudou nessa parte.
- `TalhaoService.corrigir` corrige o nome e/ou os hectares (confere o nome repetido na área
  e não altera nada se algum valor for recusado). `corrigirHectares` continua e usa o novo
  método.
- Menu: a opção "Corrigir os hectares" saiu de Cadastros e passou para a opção 8
  (Talhão). Os números das opções 1 a 7 não mudaram.
- Menu: o talhão cadastrado ou corrigido aparece como `[1] Sede / Chico1 - 2,80 ha` (com
  vírgula e o tamanho em ha), e a lista dos dados de exemplo também. A demonstração
  (`bin/main.dart`) continua mostrando o `obterDados()` do model.
- `ManutencaoService.corrigirAplicacao` passa a exigir as horas até a chuva e o motivo
  (`null` tira o valor), como já era com a observação.
- Interface do menu mais espaçada e interativa, sem cores: títulos em moldura, espaço entre
  os blocos das listas e dos resultados, "Passo 1 de 6" até "Passo 6 de 6" no registro de
  aplicação, `[ok]` nas mensagens de sucesso e `[!]` nos avisos e recusas, e uma tela de
  abertura que explica como usar. Com o teclado ligado, o menu espera um Enter depois de cada
  opção ("Aperte Enter para voltar ao menu...") para o resultado não sumir; `--sem-pausa`
  desliga a espera, e com as respostas vindas de arquivo ou pipe ela não acontece. Uma opção
  inválida só pergunta de novo, sem desenhar o menu outra vez. Os testes que procuravam
  `=== TÍTULO ===` passaram a procurar o título na moldura.
- `README.md` e `banco/RESERVADO_PARA_SQL.md`: o SQL deixa de ser "reservado" (só o
  `roles.sql`, da PI-014, continua pendente) e a estrutura do repositório passa a mostrar
  `banco/` e `tool/`.

### Corrigido

- O aviso de reaplicar por chuva só aparecia na tela do registro; as horas até a chuva não
  eram gravadas, então a consulta e o detalhe da aplicação não avisavam nada. Agora são
  gravadas e o aviso aparece sempre. Chuva abaixo do limite grava o motivo `chuva` sozinho,
  para o BI não perder a reaplicação.
- `avaliarSobredose`: uma dose exatamente na tolerância (por exemplo 0,33 contra 0,3 com
  tolerância de 10%, ou 330 contra 300 mL/ha) saía como "crítico" por causa do
  arredondamento do ponto flutuante (10,000000000000009%). Agora é "atenção", como a regra
  diz ("menor ou igual à tolerância"). Mexe em `lib/logica/alertas_operacionais.dart`.

### Removido

- `CapacidadeExcedidaException` e o teste dela, que deixaram de ser usados.

## 1.0.0

- Initial version.
