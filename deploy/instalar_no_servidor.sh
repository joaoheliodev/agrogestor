#!/usr/bin/env bash
# Instala ou atualiza o SystemAgro na EC2 (Ubuntu 24.04). Quem chama é o
# deploy/publicar.sh, com a pasta do pacote em /tmp/systemagro:
#
#   sudo bash /tmp/systemagro/instalar_no_servidor.sh fazenda.duckdns.org
#
# Vários endereços vão separados por vírgula; o primeiro é o principal e
# todos abrem o site (por exemplo o domínio novo e o antigo, enquanto os
# celulares mudam). Os que começam com www. não abrem o site: mandam para o
# mesmo endereço sem o www.
#
#   ... instalar_no_servidor.sh agrogestorog.com.br,www.agrogestorog.com.br,systemagro.duckdns.org
#
# Depois dos endereços, o publicar.sh manda o destino do SSH dele
# (ubuntu@...), só para os comandos que aparecem no fim: com o proxy da
# Cloudflare ligado, o SSH não passa pelo endereço do site. Por último vêm os
# endereços que é para tirar (o TIRAR_ENDERECO do publicar.sh).
#
# Pode rodar de novo quantas vezes precisar: não apaga o .env nem os logs.
set -euo pipefail

PEDIDOS="${1:-}"
DESTINO_SSH="${2:-ubuntu@IP-ELASTICO}"
TIRAR="${3:-}"
ORIGEM="$(cd "$(dirname "$0")" && pwd)"
PASTA=/opt/systemagro
ENV="$PASTA/.env"

parar() { echo "ERRO: $*" >&2; exit 1; }
passo() { echo; echo "==> $*"; }

[[ "$(id -u)" == 0 ]] || parar "rode com sudo."
SITES=()
WWW=()
IFS=',' read -r -a _pedidos <<<"$PEDIDOS"
for d in "${_pedidos[@]}"; do
  d="${d//[[:space:]]/}"
  d="${d,,}"
  if [[ -z "$d" ]]; then
    continue
  fi
  [[ "$d" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ ]] ||
    parar "endereço inválido: $d"
  if [[ "$d" == www.* ]]; then
    WWW+=("$d")
  elif [[ " ${SITES[*]} " != *" $d "* ]]; then
    SITES+=("$d")
  fi
done
((${#SITES[@]} > 0)) || parar "informe pelo menos um endereço do site (sem www.)."
DOMINIO="${SITES[0]}"
LISTA_SITES="$(IFS=,; echo "${SITES[*]}")"

# Um endereço que abre o site hoje não sai por esquecimento: o app instalado
# abre um endereço só, e os celulares com o antigo parariam na hora.
if [[ -f "$ENV" ]]; then
  IFS=',' read -r -a _atuais <<<"$(sed -n 's/^SYSTEMAGRO_DOMINIO=//p' "$ENV" | tail -n 1)"
  esquecidos=()
  for d in "${_atuais[@]}"; do
    d="${d//[[:space:]]/}"
    d="${d,,}"
    if [[ -n "$d" && " ${SITES[*]} ${TIRAR//,/ } " != *" $d "* ]]; then
      esquecidos+=("$d")
    fi
  done
  if ((${#esquecidos[@]} > 0)); then
    lista="$(IFS=,; echo "${esquecidos[*]}")"
    parar "${esquecidos[*]} abre o site hoje e não veio na lista. O app instalado com esse endereço pararia de abrir. Nada foi trocado: o site continua como estava.
  Para manter, publique com: $PEDIDOS,$lista
  Para tirar mesmo, ponha na frente do comando: TIRAR_ENDERECO=$lista"
  fi
fi

# Antes de mexer em qualquer coisa: o programa abre neste Linux? Um Dart
# compilado para um glibc mais novo (o do pacman, no Arch) gera programas
# que o Ubuntu não consegue abrir.
for programa in painel campo testar_conexao; do
  saida_ldd="$(ldd "$ORIGEM/$programa" 2>&1 || true)"
  if grep -q 'not found' <<<"$saida_ldd"; then
    grep 'not found' <<<"$saida_ldd" >&2 || true
    parar "o $programa não abre neste servidor (foi compilado para um Linux mais novo). Compile com o Dart oficial do Google: veja \"Dart oficial\" em docs/deploy/LEIA-ME.md. Nada foi instalado."
  fi
done

# Certificado do RDS: com os anos a AWS acrescenta autoridades novas ao
# arquivo, então ele é baixado de novo a cada publicação. Só vai para o lugar
# do antigo depois de abrir o banco; sem internet, fica o que já está lá.
CERTIFICADO="$PASTA/global-bundle.pem"
CERTIFICADO_NOVO="$ORIGEM/global-bundle.pem"
baixar_certificado() {
  if curl -fsSL --max-time 60 -o "$CERTIFICADO_NOVO" \
    https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem &&
    openssl x509 -in "$CERTIFICADO_NOVO" -noout 2>/dev/null; then
    chmod 644 "$CERTIFICADO_NOVO"
    return 0
  fi
  rm -f "$CERTIFICADO_NOVO"
  return 1
}

# Atualização: confere o banco com o programa NOVO antes de parar o que está
# no ar. Se o banco estiver atrasado (falta rodar um script do banco/, como o
# anos_de_uso.sql), para aqui e o site continua na versão antiga.
if [[ -f "$ENV" ]] && id systemagro >/dev/null 2>&1; then
  passo "Conferindo o banco com a versão nova (o site continua no ar)"
  com_certificado=()
  if baixar_certificado; then
    com_certificado=(env "DB_SSL_CA=$CERTIFICADO_NOVO")
  else
    echo "Aviso: não consegui baixar o certificado do RDS; continua o que já está no servidor."
  fi
  (cd "$PASTA" && sudo -u systemagro "${com_certificado[@]}" "$ORIGEM/testar_conexao") ||
    parar "o banco ainda não está pronto para esta versão (veja a mensagem acima). Nada foi trocado: o site continua na versão antiga."
fi

if ! command -v caddy >/dev/null; then
  passo "Instalando o Caddy (HTTPS)"
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq caddy curl openssl >/dev/null
fi

passo "Programa e telas em $PASTA"
id systemagro >/dev/null 2>&1 ||
  useradd --system --home "$PASTA" --shell /usr/sbin/nologin systemagro
install -d -o systemagro -g systemagro -m 755 "$PASTA" "$PASTA/logs"
systemctl stop systemagro 2>/dev/null || true
install -m 755 "$ORIGEM/painel" "$ORIGEM/campo" "$ORIGEM/testar_conexao" "$PASTA/"
rm -rf "$PASTA/assets"
cp -r "$ORIGEM/assets" "$PASTA/assets"
chmod -R a+rX "$PASTA/assets"
install -m 644 "$ORIGEM/amazon-cloudwatch-agent.json" "$PASTA/"
if [[ ! -s "$CERTIFICADO_NOVO" && ! -s "$CERTIFICADO" ]]; then
  baixar_certificado ||
    parar "não consegui baixar o certificado do RDS. Confira a internet do servidor e publique de novo."
fi
if [[ -s "$CERTIFICADO_NOVO" ]]; then
  install -m 644 "$CERTIFICADO_NOVO" "$CERTIFICADO"
fi

passo "Configuração (.env)"
if [[ ! -f "$ENV" ]]; then
  [[ -f /tmp/systemagro.env ]] ||
    parar "o servidor ainda não tem $ENV. Rode o publicar.sh com ENV_SERVIDOR=caminho/do/.env"
  install -m 600 -o systemagro -g systemagro /tmp/systemagro.env "$ENV"
fi
# Conserta o que uma versão antiga deste script fazia com um .env salvo sem
# quebra de linha no fim: a linha nova grudava na última
# (APK_SHA256=SYSTEMAGRO_DOMINIO=...) e o programa subia sem o domínio.
sed -i -E 's/^([A-Z_0-9]+=)((SYSTEMAGRO_DOMINIO|DB_SSL_ENABLED|DB_SSL_CA|APP_ENV|CAMPO_CHAVE_SESSAO)=)/\1\n\2/' "$ENV"
definir() {
  local chave="$1" valor="$2"
  if grep -q "^$chave=" "$ENV"; then
    sed -i "s#^$chave=.*#$chave=$valor#" "$ENV"
  else
    # .env sem quebra de linha no fim: põe uma antes de acrescentar.
    [[ -z "$(tail -c1 "$ENV")" ]] || echo >>"$ENV"
    printf '%s=%s\n' "$chave" "$valor" >>"$ENV"
  fi
}
definir SYSTEMAGRO_DOMINIO "$LISTA_SITES"
definir DB_SSL_ENABLED true
definir DB_SSL_CA "$CERTIFICADO"
definir APP_ENV producao
grep -Eq '^CAMPO_CHAVE_SESSAO=.{16,}' "$ENV" ||
  definir CAMPO_CHAVE_SESSAO "$(openssl rand -hex 32)"
# A senha de administrador do banco não fica no servidor.
sed -i '/^DB_ADMIN_/d' "$ENV"
grep -qxF "SYSTEMAGRO_DOMINIO=$LISTA_SITES" "$ENV" ||
  parar "não consegui gravar SYSTEMAGRO_DOMINIO=$LISTA_SITES no $ENV."
chown systemagro:systemagro "$ENV"
chmod 600 "$ENV"

passo "Conferindo a conexão com o banco"
(cd "$PASTA" && sudo -u systemagro ./testar_conexao) ||
  parar "a conexão com o RDS falhou (veja a mensagem acima). Nada foi ligado."

passo "Serviço do systemd"
if [[ -f /etc/systemd/system/agrogestor-campo.service ]]; then
  # Versão antiga (só o celular, porta 8090): o novo serviço faz tudo.
  systemctl disable --now agrogestor-campo 2>/dev/null || true
  rm -f /etc/systemd/system/agrogestor-campo.service
fi
install -m 644 "$ORIGEM/systemagro.service" /etc/systemd/system/systemagro.service
systemctl daemon-reload
systemctl enable systemagro >/dev/null 2>&1
systemctl restart systemagro

passo "Caddy com: ${SITES[*]}${WWW[*]:+ (e ${WWW[*]} mandando para o endereço sem www)}"
if id caddy >/dev/null 2>&1; then
  install -d -o caddy -g caddy -m 755 /var/log/caddy
else
  install -d -m 755 /var/log/caddy
fi
# Confere o Caddyfile novo antes de trocar: com um erro nele, o Caddy não
# volta e o site inteiro sai do ar. O Caddy do Ubuntu 24.04 é o 2.6.2.
# Faixas da Cloudflare: a lista atual do site dela; sem internet ou com
# resposta estranha, a que veio no pacote. Só entra linha com cara de faixa
# de IP, para nada estranho ir parar no Caddyfile.
faixas_validas() { grep -E '^[0-9a-fA-F:.]+/[0-9]{1,3}$' || true; }
FAIXAS="$( {
  curl -fsS --max-time 10 https://www.cloudflare.com/ips-v4 && echo
  curl -fsS --max-time 10 https://www.cloudflare.com/ips-v6 && echo
} 2>/dev/null | tr -d '\r' | faixas_validas || true)"
if (($(wc -l <<<"$FAIXAS") < 10)); then
  echo "Aviso: não consegui baixar as faixas da Cloudflare; usando as do pacote."
  FAIXAS="$(faixas_validas <"$ORIGEM/cloudflare-faixas.txt")"
fi
FAIXAS="$(tr '\n' ' ' <<<"$FAIXAS" | sed 's/ *$//')"
[[ -n "$FAIXAS" ]] || parar "sem as faixas de IP da Cloudflare (cloudflare-faixas.txt)."
ENDERECOS_CADDY="$(printf '%s, ' "${SITES[@]}")"
sed -e "s/SEU-NOME.duckdns.org/${ENDERECOS_CADDY%, }/" \
  -e "s|FAIXAS_DA_CLOUDFLARE|$FAIXAS|" "$ORIGEM/Caddyfile" >/etc/caddy/Caddyfile.novo
for w in "${WWW[@]}"; do
  alvo="${w#www.}"
  if [[ " ${SITES[*]} " != *" $alvo "* ]]; then
    alvo="$DOMINIO"
  fi
  printf '\n%s {\n\tredir https://%s{uri} permanent\n}\n' "$w" "$alvo" >>/etc/caddy/Caddyfile.novo
done
if ! caddy validate --config /etc/caddy/Caddyfile.novo --adapter caddyfile >/tmp/caddy-validate.log 2>&1; then
  tail -n 5 /tmp/caddy-validate.log >&2
  rm -f /etc/caddy/Caddyfile.novo /tmp/caddy-validate.log
  parar "o Caddyfile novo tem erro (veja acima). O Caddy continua com o anterior e o site no ar."
fi
rm -f /tmp/caddy-validate.log
mv /etc/caddy/Caddyfile.novo /etc/caddy/Caddyfile
systemctl reload caddy 2>/dev/null || systemctl restart caddy

# O cadeado de cada endereço. Um endereço novo só ganha certificado depois
# que o DNS dele aponta para cá; o Caddy continua tentando sozinho, e os
# outros endereços não param por causa dele.
https_abre() {
  curl -fsS --max-time 5 --resolve "$1:443:127.0.0.1" "https://$1/offline" \
    >/dev/null 2>&1
}
conferir_https() {
  local d ip falta=("$@") resta
  for _ in $(seq 1 "${TENTATIVAS_HTTPS:-10}"); do
    resta=()
    for d in "${falta[@]}"; do
      if ! https_abre "$d"; then
        resta+=("$d")
      fi
    done
    falta=("${resta[@]}")
    if ((${#falta[@]} == 0)); then
      break
    fi
    sleep 3
  done
  for d in "$@"; do
    if [[ " ${falta[*]} " != *" $d "* ]]; then
      echo "    https://$d/ com cadeado: OK"
      continue
    fi
    ip="$(getent ahostsv4 "$d" | awk 'NR == 1 { print $1 }' || true)"
    if [[ -z "$ip" ]]; then
      echo "    https://$d/ ainda não: o DNS dele não chegou aqui (a troca pode levar horas)."
    else
      echo "    https://$d/ ainda não: o DNS responde com $ip, falta o certificado."
    fi
  done
  if ((${#falta[@]} > 0)); then
    echo "    O Caddy continua tentando sozinho; não precisa publicar de novo."
    echo "    Para ver o motivo: journalctl -u caddy -n 50"
  fi
}

# O Ubuntu já instala sozinho as atualizações de segurança, mas a do kernel
# só vale depois de reiniciar. Ligado aqui: às 3h30 de Brasília, e só no dia
# em que precisar. O site volta sozinho em cerca de um minuto.
passo "Atualizações de segurança sozinhas (reinício às 3h30, só quando precisa)"
dpkg -s unattended-upgrades >/dev/null 2>&1 ||
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq unattended-upgrades >/dev/null ||
  echo "Aviso: não consegui instalar o unattended-upgrades; tente de novo na próxima publicação."
cat >/etc/apt/apt.conf.d/52systemagro <<FIM
// Feito pelo deploy/instalar_no_servidor.sh do SystemAgro.
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
Unattended-Upgrade::Automatic-Reboot "true";
Unattended-Upgrade::Automatic-Reboot-WithUsers "true";
Unattended-Upgrade::Automatic-Reboot-Time "$(date -d 'TZ="America/Sao_Paulo" 03:30' +%H:%M)";
FIM

passo "Esperando o SystemAgro responder"
for _ in $(seq 1 30); do
  if curl -fsS -H "Host: $DOMINIO" http://127.0.0.1:8080/offline >/dev/null 2>&1; then
    echo "OK: o SystemAgro está no ar. Conferindo o cadeado de cada endereço..."
    conferir_https "${SITES[@]}" "${WWW[@]}"
    # </dev/null: a lista pergunta um número e não pode ficar esperando.
    if ! (cd "$PASTA" && sudo -u systemagro ./campo --mysql --usuarios </dev/null 2>/dev/null |
      grep -qi administrador); then
      echo
      echo "Falta o primeiro administrador. Rode, do PC:"
      echo "  ssh -t -i ~/systemagro.pem $DESTINO_SSH 'cd $PASTA && sudo -u systemagro ./campo --mysql --novo-usuario'"
    fi
    if ! grep -Eq '^SYSTEMAGRO_DONO=.+' "$ENV"; then
      echo
      echo "Aviso: falta SYSTEMAGRO_DONO no .env (o nome do seu administrador)."
      echo "Sem ele, ninguém cria administradores pelo site e a folha fica fechada."
      echo "  ssh -t -i ~/systemagro.pem $DESTINO_SSH \\"
      echo "    \"echo 'SYSTEMAGRO_DONO=Seu Nome' | sudo tee -a $ENV >/dev/null && sudo systemctl restart systemagro\""
    fi
    exit 0
  fi
  sleep 1
done
journalctl -u systemagro -n 30 --no-pager || true
parar "o SystemAgro não respondeu em 30 segundos (log acima)."
