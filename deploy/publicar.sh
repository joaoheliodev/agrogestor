#!/usr/bin/env bash
# Publica o SystemAgro na EC2: compila no PC, copia para o servidor e instala
# (programa, telas, serviço do systemd e Caddy com HTTPS). Serve para a
# primeira instalação e para cada atualização.
#
# Rodar no PC, da raiz do repositório:
#
#   bash deploy/publicar.sh ubuntu@IP-ELASTICO systemagro.duckdns.org [~/.ssh/systemagro.pem]
#
# Vários endereços, separados por vírgula (o primeiro é o principal, todos
# abrem o site, os www. mandam para o endereço sem www):
#
#   bash deploy/publicar.sh ubuntu@IP agrogestorog.com.br,www.agrogestorog.com.br,systemagro.duckdns.org ~/.ssh/systemagro.pem
#
# O primeiro argumento (SSH) é sempre o IP elástico ou o endereço do DuckDNS:
# um domínio com o proxy da Cloudflare ligado não aceita SSH.
#
# Mande sempre a lista inteira. Se um endereço que abre o site hoje faltar, a
# instalação para e nada muda; para tirar um de propósito (só depois que
# nenhum celular usar o app dele), ponha TIRAR_ENDERECO=systemagro.duckdns.org
# na frente do comando.
#
# Precisa do Dart oficial do Google (o do pacman não serve: veja "Dart
# oficial" em docs/deploy/LEIA-ME.md).
#
# Primeira vez: o servidor ainda não tem .env. Diga qual arquivo mandar com
# ENV_SERVIDOR=caminho/do/.env (com DB_HOST, DB_USER=systemagro_app,
# DB_PASSWORD...). O servidor acerta sozinho o resto (domínio, certificado
# do RDS, chave das sessões) e apaga as linhas DB_ADMIN_*: a senha de
# administrador do banco não fica no servidor. Nas atualizações, o .env que
# já está lá não é tocado.
#
# Sem o PC de casa: deploy/pela_aws.sh faz tudo pelo navegador, no CloudShell
# da AWS. Ele chama este script duas vezes, com ETAPA=compilar (só compila) e
# depois ETAPA=mandar (copia e instala o que já está compilado).
set -euo pipefail

DESTINO="${1:-}"
DOMINIO="${2:-}"
CHAVE_SSH="${3:-$HOME/systemagro.pem}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PACOTE="$REPO/build/publicar/systemagro"
ETAPA="${ETAPA:-tudo}"

parar() { echo "ERRO: $*" >&2; exit 1; }
passo() { echo; echo "==> $*"; }

[[ -n "$DESTINO" && -n "$DOMINIO" ]] ||
  parar "uso: bash deploy/publicar.sh ubuntu@IP-ELASTICO fazenda.duckdns.org [chave.pem]"
# Um endereço ou vários separados por vírgula (o primeiro é o principal; os
# www. mandam para o endereço sem www). Quem separa e confere é o instalador.
IFS=',' read -r -a _enderecos <<<"$DOMINIO"
PRINCIPAL=""
for d in "${_enderecos[@]}"; do
  d="${d//[[:space:]]/}"
  d="${d,,}"
  if [[ -z "$d" ]]; then
    continue
  fi
  [[ "$d" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ ]] ||
    parar "endereço inválido: $d (sem https:// e sem barra)."
  if [[ -z "$PRINCIPAL" && "$d" != www.* ]]; then
    PRINCIPAL="$d"
  fi
done
[[ -n "$PRINCIPAL" ]] || parar "informe pelo menos um endereço do site (sem www.)."
TIRAR_ENDERECO="${TIRAR_ENDERECO:-}"
[[ "$TIRAR_ENDERECO" =~ ^[a-z0-9.,-]*$ ]] ||
  parar "TIRAR_ENDERECO inválido: $TIRAR_ENDERECO (sem https://, separados por vírgula)."
[[ -f "$CHAVE_SSH" ]] || parar "não achei a chave SSH $CHAVE_SSH."
[[ "$ETAPA" == tudo || "$ETAPA" == compilar || "$ETAPA" == mandar ]] ||
  parar "ETAPA inválida: $ETAPA (compilar ou mandar)."
command -v dart >/dev/null ||
  parar "falta o Dart oficial do Google (veja \"Dart oficial\" em docs/deploy/LEIA-ME.md)."
# O dart do pacman (Arch) é compilado para o glibc do Arch, mais novo que o do
# Ubuntu do servidor: lá o programa nem abre ("GLIBC_2.xx not found").
if command -v pacman >/dev/null &&
  pacman -Qqo "$(readlink -f "$(command -v dart)")" >/dev/null 2>&1; then
  parar "o Dart do pacman não serve para o servidor (feito para um glibc mais novo). Use o Dart oficial do Google: veja \"Dart oficial\" em docs/deploy/LEIA-ME.md."
fi
if [[ -n "${ENV_SERVIDOR:-}" && ! -f "$ENV_SERVIDOR" ]]; then
  parar "ENV_SERVIDOR aponta para um arquivo que não existe: $ENV_SERVIDOR"
fi

cd "$REPO"
if [[ "$ETAPA" != mandar ]]; then
  passo "Compilando (painel, celular e teste de conexão)"
  dart pub get >/dev/null
  rm -rf "$REPO/build/publicar"
  mkdir -p "$PACOTE"
  dart compile exe bin/painel.dart -o "$PACOTE/painel" >/dev/null
  dart compile exe bin/campo.dart -o "$PACOTE/campo" >/dev/null
  dart compile exe bin/testar_conexao.dart -o "$PACOTE/testar_conexao" >/dev/null
  cp -r lib/painel_web/assets "$PACOTE/assets"
  cp deploy/systemagro.service deploy/Caddyfile deploy/cloudflare-faixas.txt \
    deploy/instalar_no_servidor.sh \
    deploy/amazon-cloudwatch-agent.json "$PACOTE/"
  tar -C "$REPO/build/publicar" -czf "$REPO/build/systemagro.tar.gz" systemagro
fi
if [[ "$ETAPA" == compilar ]]; then
  exit 0
fi
[[ -f "$REPO/build/systemagro.tar.gz" ]] || parar "nada compilado para mandar."

passo "Copiando para $DESTINO"
SSH_OPCOES=(-i "$CHAVE_SSH" -o StrictHostKeyChecking=accept-new)
scp "${SSH_OPCOES[@]}" "$REPO/build/systemagro.tar.gz" "$DESTINO:/tmp/systemagro.tar.gz"
if [[ -n "${ENV_SERVIDOR:-}" ]]; then
  # Vai com permissão só do dono e é apagado do /tmp no fim.
  ssh "${SSH_OPCOES[@]}" "$DESTINO" 'umask 077 && cat > /tmp/systemagro.env' <"$ENV_SERVIDOR"
fi

passo "Instalando no servidor"
ssh "${SSH_OPCOES[@]}" "$DESTINO" \
  "set -e; rm -rf /tmp/systemagro; tar -C /tmp -xzf /tmp/systemagro.tar.gz; \
   sudo bash /tmp/systemagro/instalar_no_servidor.sh '$DOMINIO' '$DESTINO' '$TIRAR_ENDERECO'; \
   rm -rf /tmp/systemagro /tmp/systemagro.tar.gz /tmp/systemagro.env"

echo
echo "Pronto. Endereço principal: https://$PRINCIPAL/"
