#!/usr/bin/env bash
# Publica o SystemAgro sem o PC de casa: roda no CloudShell da AWS, que abre
# no navegador de qualquer computador. Faz tudo: compila, muda o banco,
# publica e confere. No CloudShell, cole esta linha:
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/joaoheliodev/agrogestor/main/deploy/pela_aws.sh)
#
# Não precisa da chave systemagro.pem, nem do Dart, nem de pasta nenhuma:
# - a versão é a que está na main do GitHub, e o Dart é baixado na hora;
# - quem entra no servidor é o EC2 Instance Connect, com uma chave que vale 1
#   minuto e é feita e apagada aqui;
# - a porta 22 abre só para este CloudShell, e fecha no fim, mesmo se parar no
#   meio. As outras regras da AWS não mudam.
#
# A única pergunta é a senha do administrador do banco. Ela não aparece na
# tela e não fica gravada. Pode rodar de novo: o banco só ganha o que falta.
set -uo pipefail

REPOSITORIO="${REPOSITORIO:-https://github.com/joaoheliodev/agrogestor.git}"
RAMO="${RAMO:-main}"
REGIAO="${REGIAO:-us-east-2}"
EC2_NOME="${EC2_NOME:-systemagro}"
SITES="${SITES:-agrogestorog.com.br,www.agrogestorog.com.br}"
DART=3.13.7
DART_SHA256=eb99aed266efbcb615c6ae21c12f52cfe935b9f208bccc5fea7f64c21e867229
# O que esta versão muda no banco, na ordem. Só entra script que acrescenta,
# pode rodar de novo e não atrapalha o site que está no ar. O da folha é sempre
# o último: ele passa para o banco da folha, e o que viesse depois cairia lá.
BANCO=(
  banco/balanca.sql
  banco/contagem_equipamentos_fotos.sql
  banco/calda_total.sql
  banco/receita_celular.sql
  banco/preco_insumo.sql
  banco/equipe_perfil.sql
  banco/folha.sql
)
MARCA="publicar pela AWS (sai sozinha)"
export AWS_PAGER=""

SITE="https://${SITES%%,*}"
situacao="Nada foi mudado. O site continua como estava."
titulo() { printf '\n========== %s ==========\n' "$*"; }
parar() {
  printf '\nPAROU: %s\n%s\n' "$*" "$situacao"
  echo "Mande uma foto desta tela para o Claude."
  exit 1
}
na_aws() { aws --region "$REGIAO" "$@"; }

GRUPO=""
LA=""
MESA="$(mktemp -d)" || parar "sem espaço para trabalhar."
tirar_regras() {
  local regras
  regras="$(na_aws ec2 describe-security-group-rules \
    --filters "Name=group-id,Values=$GRUPO" \
    --query "SecurityGroupRules[?!IsEgress && Description=='$MARCA'].SecurityGroupRuleId" \
    --output text)" || return 1
  [[ -z "$regras" || "$regras" == None ]] && return 0
  # Sem aspas de propósito: podem ser várias, separadas por espaço.
  # shellcheck disable=SC2086
  na_aws ec2 revoke-security-group-ingress --group-id "$GRUPO" \
    --security-group-rule-ids $regras >/dev/null
}
arrumar() {
  local saida=$?
  trap - EXIT
  [[ -z "$LA" ]] || ssh servidor "rm -rf '$LA'" >/dev/null 2>&1
  ssh -O exit servidor >/dev/null 2>&1
  if [[ -n "$GRUPO" ]] && ! tirar_regras; then
    printf '\nATENÇÃO: não consegui fechar a porta 22 que abri para este computador.\n'
    echo "Mande uma foto desta tela para o Claude."
  fi
  rm -rf "$MESA"
  exit "$saida"
}
trap arrumar EXIT
trap 'exit 130' INT TERM HUP

# --- Parte 1: nada muda aqui ------------------------------------------------

titulo "Parte 1 de 4: preparando (uns 5 minutos)"
for programa in aws git ssh scp curl unzip; do
  command -v "$programa" >/dev/null ||
    parar "falta o programa $programa. Rode pelo CloudShell, no site da AWS."
done
na_aws sts get-caller-identity >/dev/null 2>&1 ||
  parar "a AWS não reconheceu você. Rode pelo CloudShell, no site da AWS."

ligadas="$(na_aws ec2 describe-instances \
  --filters Name=instance-state-name,Values=running \
  --query "Reservations[].Instances[].[InstanceId,PublicIpAddress,Placement.AvailabilityZone,join(',',SecurityGroups[].GroupId),Tags[?Key=='Name']|[0].Value]" \
  --output text)" || parar "não consegui olhar o servidor na AWS."
maquina="$(awk -F'\t' -v nome="$EC2_NOME" 'tolower($5) == tolower(nome)' <<<"$ligadas")"
(($(grep -c . <<<"$maquina") == 1)) ||
  parar "esperava um servidor ligado com o nome $EC2_NOME em $REGIAO."
read -r INSTANCIA IP ZONA grupos _ <<<"$maquina"
# O grupo que já cuida da porta 22 (o servidor pode ter mais de um).
GRUPO="$(na_aws ec2 describe-security-group-rules \
  --filters "Name=group-id,Values=$grupos" \
  --query "SecurityGroupRules[?!IsEgress && FromPort==\`22\`].GroupId" \
  --output text | tr '\t' '\n' | sort -u | head -n 1)"
[[ "$GRUPO" =~ ^sg-[0-9a-z]+$ ]] || GRUPO="${grupos%%,*}"

echo "Baixando a versão nova..."
git clone -q --depth 1 --branch "$RAMO" "$REPOSITORIO" "$MESA/agrogestor" ||
  parar "não consegui baixar o SystemAgro do GitHub."
cd "$MESA/agrogestor" || parar "não consegui abrir a pasta baixada."
echo "Versão $(git log -1 --format='%h, de %cd' --date=format:'%d/%m/%Y')"

echo "Baixando o Dart..."
curl -fsSL -o "$MESA/dart.zip" \
  "https://storage.googleapis.com/dart-archive/channels/stable/release/$DART/sdk/dartsdk-linux-x64-release.zip" ||
  parar "não consegui baixar o Dart."
sha256sum --quiet -c <<<"$DART_SHA256  $MESA/dart.zip" >/dev/null 2>&1 ||
  parar "o Dart veio incompleto."
unzip -q "$MESA/dart.zip" -d "$MESA" || parar "sem espaço para abrir o Dart."
rm -f "$MESA/dart.zip"
export PATH="$MESA/dart-sdk/bin:$PATH" PUB_CACHE="$MESA/pub" DART_SUPPRESS_ANALYTICS=true

ssh-keygen -q -t ed25519 -N '' -C systemagro-pela-aws -f "$MESA/chave" ||
  parar "não consegui fazer a chave."
ETAPA=compilar bash deploy/publicar.sh servidor "$SITES" "$MESA/chave" ||
  parar "a versão nova não compilou."
mkdir "$MESA/banco" && dart compile exe tool/aplicar_sql.dart \
  -o "$MESA/banco/aplicar_sql" >/dev/null &&
  cat "${BANCO[@]}" >"$MESA/banco/atualizar.sql" ||
  parar "não consegui preparar a mudança do banco."

# --- Parte 2: a entrada no servidor, só para este computador ----------------

titulo "Parte 2 de 4: entrando no servidor"
MEU_IP="$(curl -fsS --max-time 15 https://checkip.amazonaws.com | tr -d '[:space:]')"
[[ "$MEU_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] ||
  parar "não descobri o endereço deste computador na internet."
tirar_regras || parar "não consegui olhar as regras do servidor na AWS."
na_aws ec2 authorize-security-group-ingress --group-id "$GRUPO" --ip-permissions \
  "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=$MEU_IP/32,Description='$MARCA'}]" \
  >/dev/null || parar "não consegui abrir a entrada do servidor."

# Uma conexão só, que os próximos comandos reaproveitam: a chave vale 1 minuto.
cat >"$MESA/ssh.conf" <<FIM
Host servidor
  HostName $IP
  User ubuntu
  IdentityFile $MESA/chave
  IdentitiesOnly yes
  UserKnownHostsFile $MESA/conhecidos
  StrictHostKeyChecking accept-new
  LogLevel ERROR
  ConnectTimeout 15
  ServerAliveInterval 30
  ControlMaster auto
  ControlPath $MESA/con
  ControlPersist yes
FIM
ssh() { command ssh -F "$MESA/ssh.conf" "$@"; }
scp() { command scp -F "$MESA/ssh.conf" "$@"; }
export MESA
export -f ssh scp # o deploy/publicar.sh usa as duas
entrou=nao
for _ in 1 2 3; do
  na_aws ec2-instance-connect send-ssh-public-key --instance-id "$INSTANCIA" \
    --availability-zone "$ZONA" --instance-os-user ubuntu \
    --ssh-public-key "file://$MESA/chave.pub" >/dev/null ||
    parar "a AWS não deixou entrar no servidor."
  if ssh -o BatchMode=yes servidor true; then
    entrou=sim
    break
  fi
  sleep 5
done
[[ "$entrou" == sim ]] || parar "o servidor não deixou entrar."
echo "Entrou."

# --- Parte 3: o banco -------------------------------------------------------

titulo "Parte 3 de 4: banco de dados"
LA="$(ssh servidor 'd=$(mktemp -d /tmp/banco.XXXXXX) && chmod 755 "$d" && echo "$d"')" &&
  [[ "$LA" == /tmp/banco.* ]] && scp -q "$MESA/banco/"* "servidor:$LA/" ||
  parar "não consegui mandar a mudança do banco para o servidor."
echo "Digite a senha do administrador do banco e aperte Enter."
echo "Ela não aparece enquanto você digita."
situacao="O site continua funcionando na versão de antes."
mudou=nao
for vez in 1 2 3; do
  # Roda no servidor, que é quem alcança o banco. A senha vai pela conexão
  # cifrada direto para o programa e não é gravada.
  if ssh -t servidor "cd /opt/systemagro && sudo -n -u systemagro '$LA/aplicar_sql' '$LA/atualizar.sql'"; then
    mudou=sim
    break
  elif (($? >= 128)); then
    parar "parou no pedido da senha, ou a conexão com o servidor caiu."
  fi
  if [[ "$vez" != 3 ]]; then
    printf '\nNão deu certo. Se foi a senha, digite de novo.\n'
  fi
done
[[ "$mudou" == sim ]] || parar "o banco não aceitou a mudança."

# --- Parte 4: o site --------------------------------------------------------

titulo "Parte 4 de 4: publicando o site (uns 2 minutos)"
situacao="Veja se o site abre: $SITE"
ETAPA=mandar bash deploy/publicar.sh servidor "$SITES" "$MESA/chave" ||
  parar "a publicação não terminou."
printf '\nPRONTO. O site está na versão nova. Pode fechar esta janela.\n'
# O servidor já confirmou que o programa responde; isto é só a volta por fora.
[[ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 "$SITE/entrar")" == 200 ]] ||
  echo "Daqui não consegui abrir o site. Abra $SITE e veja se a tela de entrar aparece."
exit 0
