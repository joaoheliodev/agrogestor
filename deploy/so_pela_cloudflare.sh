#!/usr/bin/env bash
# Deixa o site abrir só pela Cloudflare: fecha as portas 80 e 443 da EC2 para
# o resto da internet, para ninguém contornar o proxy pelo IP do servidor.
#
# Só depois que nenhum celular usar mais o app do endereço antigo: o do
# DuckDNS vai direto no servidor e para de abrir. Rodar no PC, da raiz do
# repositório, com a AWS CLI:
#
#   aws login
#   bash deploy/so_pela_cloudflare.sh conferir agrogestorog.com.br   # só olha
#   bash deploy/so_pela_cloudflare.sh fechar agrogestorog.com.br
#   bash deploy/so_pela_cloudflare.sh abrir agrogestorog.com.br      # desfaz
#
# Mexe só nas regras das portas 80 e 443 do grupo de segurança da EC2 de nome
# "systemagro" (outro nome: EC2_NOME=...; outra região: REGIAO=...). O SSH e o
# banco não mudam. O "fechar" libera a Cloudflare antes de fechar o resto e, se
# o site parar de abrir, volta sozinho. Se um dia a Cloudflare trocar de
# faixas, rode o "fechar" de novo.
set -euo pipefail

ACAO="${1:-}"
DOMINIO="${2:-}"
REGIAO="${REGIAO:-us-east-2}"
EC2_NOME="${EC2_NOME:-systemagro}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
export AWS_PAGER=""

parar() { echo "ERRO: $*" >&2; exit 1; }
passo() { echo; echo "==> $*"; }
na_aws() { aws --region "$REGIAO" "$@"; }

[[ "$ACAO" == conferir || "$ACAO" == fechar || "$ACAO" == abrir ]] ||
  parar "uso: bash deploy/so_pela_cloudflare.sh conferir|fechar|abrir agrogestorog.com.br"
[[ "$DOMINIO" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ && "$DOMINIO" != www.* ]] ||
  parar "informe o endereço do site, sem https:// e sem www (ex.: agrogestorog.com.br)."
command -v aws >/dev/null || parar "falta a AWS CLI (o comando aws)."
na_aws sts get-caller-identity >/dev/null 2>&1 || parar "faça primeiro: aws login"

# --- O que existe hoje ------------------------------------------------------

ligadas="$(na_aws ec2 describe-instances \
  --filters Name=instance-state-name,Values=running \
  --query "Reservations[].Instances[].[InstanceId,PublicIpAddress,join(',',SecurityGroups[].GroupId),Tags[?Key=='Name']|[0].Value]" \
  --output text)"
achadas="$(awk -F'\t' -v nome="$EC2_NOME" 'tolower($4) == tolower(nome)' <<<"$ligadas")"
(($(grep -c . <<<"$achadas" || true) == 1)) ||
  parar "esperava uma EC2 ligada com o nome $EC2_NOME em $REGIAO. As ligadas são:
${ligadas:-nenhuma}"
read -r INSTANCIA IP GRUPO _ <<<"$achadas"
# Com mais de um grupo de segurança, vale o que cuida das portas do site.
if [[ "$GRUPO" == *,* ]]; then
  grupos="$GRUPO"
  GRUPO="$(na_aws ec2 describe-security-group-rules --filters "Name=group-id,Values=$grupos" \
    --query "SecurityGroupRules[?!IsEgress && (FromPort==\`80\` || FromPort==\`443\`)].[GroupId]" \
    --output text | sort -u)"
  [[ "$GRUPO" =~ ^sg-[0-9a-z]+$ ]] ||
    parar "a EC2 $INSTANCIA tem os grupos de segurança $grupos, e as portas 80 e 443 precisam estar em um só. Nada foi mudado."
fi

# As faixas atuais do site da Cloudflare; sem internet ou com resposta
# estranha, as do repositório (as mesmas que o instalador usa no Caddy).
faixas_validas() { grep -E '^[0-9a-fA-F:.]+/[0-9]{1,3}$' || true; }
FAIXAS="$( {
  curl -fsS --max-time 10 https://www.cloudflare.com/ips-v4 && echo
  curl -fsS --max-time 10 https://www.cloudflare.com/ips-v6 && echo
} 2>/dev/null | tr -d '\r' | faixas_validas || true)"
if (($(grep -c . <<<"$FAIXAS" || true) < 10)); then
  FAIXAS="$(faixas_validas <"$REPO/deploy/cloudflare-faixas.txt")"
fi
[[ -n "$FAIXAS" ]] || parar "sem as faixas de IP da Cloudflare (deploy/cloudflare-faixas.txt)."

declare -A LIBERADA ABERTA # "porta faixa" da Cloudflare; porta aberta a todos
ler_regras() {
  local lista id protocolo de ate origem nota
  LIBERADA=() ABERTA=() REGRAS_ABERTAS=() REGRAS_VELHAS=() REGRAS_LARGAS=() SSH=()
  lista="$(na_aws ec2 describe-security-group-rules \
    --filters "Name=group-id,Values=$GRUPO" \
    --query "SecurityGroupRules[?!IsEgress].[SecurityGroupRuleId,IpProtocol,FromPort,ToPort,CidrIpv4||CidrIpv6||'outro',Description]" \
    --output text)"
  while IFS=$'\t' read -r id protocolo de ate origem nota; do
    if [[ "$protocolo" == tcp && "$de" == "$ate" && ("$de" == 80 || "$de" == 443) ]]; then
      if [[ "$origem" == 0.0.0.0/0 || "$origem" == ::/0 ]]; then
        ABERTA["$de"]=1
        REGRAS_ABERTAS+=("$id")
      elif grep -qxF -- "$origem" <<<"$FAIXAS"; then
        LIBERADA["$de $origem"]=1
      elif [[ "$nota" == Cloudflare ]]; then
        REGRAS_VELHAS+=("$id")
      fi
    elif [[ "$protocolo" == tcp && "$de" == 22 && "$ate" == 22 ]]; then
      SSH+=("$origem")
    elif [[ "$origem" == 0.0.0.0/0 || "$origem" == ::/0 ]] &&
      [[ "$protocolo" == -1 || ("$protocolo" == tcp && "$de" -le 443 && "$ate" -ge 80) ]]; then
      REGRAS_LARGAS+=("$id")
    fi
  done <<<"$lista"
}

# --- Conferências de fora ---------------------------------------------------

# O endereço abre passando pela Cloudflare? (o www responde com um desvio)
pela_cloudflare() {
  curl -s -o /dev/null -D - --max-time 10 "https://$1/offline" 2>/dev/null | tr -d '\r' |
    awk 'NR == 1 { ok = ($2 == 200 || $2 == 301) }
      tolower($1) == "server:" { cf = (tolower($2) == "cloudflare") }
      END { exit !(ok && cf) }'
}
# Alguém abre o site direto pelo IP, sem a Cloudflare?
direto_pelo_ip() {
  curl -s -o /dev/null --max-time 5 --connect-to "$DOMINIO:443:$IP:443" "https://$DOMINIO/offline"
}
# O certificado do servidor renova pela porta 80, por dentro da Cloudflare. O
# Caddy desvia para o https com 308; o desvio da Cloudflare é 301.
conferir_renovacao() {
  local codigo
  codigo="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 \
    "http://$DOMINIO/.well-known/acme-challenge/conferir" || true)"
  if [[ "$codigo" == 308 ]]; then
    echo "Renovação do certificado: a porta 80 chega no servidor. OK"
  elif [[ "$codigo" == 30* ]]; then
    echo "AVISO: a Cloudflare desvia a porta 80 antes de ela chegar no servidor."
    echo "  O certificado do servidor renova, mas se um dia vencer não volta sozinho."
    echo "  Deixe desligado: SSL/TLS > Edge Certificates > Always Use HTTPS."
  else
    echo "AVISO: a porta 80 não chega no servidor pela Cloudflare (resposta ${codigo:-nenhuma})."
    echo "  Sem ela o certificado do servidor não renova, e o site para quando ele vencer."
  fi
}
conferir() {
  local porta faixa total quantas
  total="$(grep -c . <<<"$FAIXAS")"
  echo "EC2 $INSTANCIA, grupo de segurança $GRUPO"
  for porta in 80 443; do
    quantas=0
    while read -r faixa; do
      if [[ -n "${LIBERADA["$porta $faixa"]:-}" ]]; then
        quantas=$((quantas + 1))
      fi
    done <<<"$FAIXAS"
    echo "Porta $porta: ${ABERTA["$porta"]:+aberta para todo mundo; }Cloudflare com $quantas de $total faixas"
  done
  echo "SSH (22): ${SSH[*]:-fechado}"
  if [[ " ${SSH[*]} " == *" 0.0.0.0/0 "* || " ${SSH[*]} " == *" ::/0 "* ]]; then
    echo "AVISO: o SSH está aberto para todo mundo. No console, troque a origem por Meu IP."
  fi
  if pela_cloudflare "$DOMINIO"; then
    echo "https://$DOMINIO abre pela Cloudflare. OK"
  else
    echo "https://$DOMINIO NÃO abre pela Cloudflare."
  fi
  if direto_pelo_ip; then
    echo "Direto pelo IP do servidor: ainda abre, sem passar pela Cloudflare."
  else
    echo "Direto pelo IP do servidor: fechado. OK"
  fi
  conferir_renovacao
}

# --- Mudanças ---------------------------------------------------------------

liberar() { # porta, faixas IPv4 em JSON, faixas IPv6 em JSON
  na_aws ec2 authorize-security-group-ingress --group-id "$GRUPO" --ip-permissions \
    "[{\"IpProtocol\":\"tcp\",\"FromPort\":$1,\"ToPort\":$1,\"IpRanges\":[$2],\"Ipv6Ranges\":[$3]}]" >/dev/null
}
liberar_cloudflare() {
  local porta faixa v4 v6
  for porta in 80 443; do
    v4="" v6=""
    while read -r faixa; do
      if [[ -n "${LIBERADA["$porta $faixa"]:-}" ]]; then
        continue
      elif [[ "$faixa" == *:* ]]; then
        v6+="${v6:+,}{\"CidrIpv6\":\"$faixa\",\"Description\":\"Cloudflare\"}"
      else
        v4+="${v4:+,}{\"CidrIp\":\"$faixa\",\"Description\":\"Cloudflare\"}"
      fi
    done <<<"$FAIXAS"
    if [[ -n "$v4$v6" ]]; then
      liberar "$porta" "$v4" "$v6"
    fi
  done
}
abrir_para_todos() {
  local porta
  for porta in 80 443; do
    if [[ -z "${ABERTA["$porta"]:-}" ]]; then
      liberar "$porta" '{"CidrIp":"0.0.0.0/0"}' ''
    fi
  done
}

fechar() {
  local resposta fechado=""
  pela_cloudflare "$DOMINIO" ||
    parar "https://$DOMINIO não abre pela Cloudflare. Ligue a nuvem laranja nele e tente de novo. Nada foi mudado."
  # O www pode não existir; se existe, também tem que estar atrás do proxy.
  if direto_ou_cinza "www.$DOMINIO"; then
    parar "www.$DOMINIO existe e não passa pela Cloudflare: ele pararia. Ligue a nuvem laranja nele e tente de novo. Nada foi mudado."
  fi
  ((${#REGRAS_LARGAS[@]} == 0)) ||
    parar "a regra ${REGRAS_LARGAS[*]} abre várias portas para todo mundo, inclusive as do site. Apague essa regra no console e tente de novo. Nada foi mudado."

  if ((${#REGRAS_ABERTAS[@]} > 0)); then
    echo "O site vai abrir só por $DOMINIO. O app antigo, do endereço do DuckDNS, para de abrir."
    read -r -p "Todos os celulares já usam o app novo? Escreva sim para fechar: " resposta || true
    [[ "${resposta,,}" == sim ]] || parar "nada foi mudado."
  fi

  passo "Liberando as faixas da Cloudflare nas portas 80 e 443"
  liberar_cloudflare
  passo "Fechando as portas 80 e 443 para o resto da internet"
  if ((${#REGRAS_ABERTAS[@]} + ${#REGRAS_VELHAS[@]} > 0)); then
    na_aws ec2 revoke-security-group-ingress --group-id "$GRUPO" \
      --security-group-rule-ids "${REGRAS_ABERTAS[@]}" "${REGRAS_VELHAS[@]}" >/dev/null
  fi

  passo "Conferindo de fora (até um minuto)"
  for _ in $(seq 1 8); do
    if ! direto_pelo_ip; then
      fechado=1
      break
    fi
    sleep 3
  done
  ler_regras
  for _ in 1 2 3; do
    if ! pela_cloudflare "$DOMINIO"; then
      abrir_para_todos
      parar "o site parou de abrir pela Cloudflare, então reabri as portas para todo mundo, como antes. Rode o conferir e mande a saída."
    fi
    sleep 1
  done
  conferir
  [[ -n "$fechado" ]] ||
    parar "o site ainda abre direto pelo IP $IP. Espere um minuto e rode o conferir; se continuar, mande a saída."
  echo
  echo "Pronto. O site só abre pela Cloudflare. Para desfazer:"
  echo "  bash deploy/so_pela_cloudflare.sh abrir $DOMINIO"
}
direto_ou_cinza() { # o endereço existe e não passa pela Cloudflare?
  getent ahosts "$1" >/dev/null && ! pela_cloudflare "$1"
}

ler_regras
case "$ACAO" in
  conferir) conferir ;;
  fechar) fechar ;;
  abrir)
    abrir_para_todos
    ler_regras
    conferir
    ;;
esac
