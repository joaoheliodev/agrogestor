#!/usr/bin/env bash
# Publica o AgroGestor na EC2: compila no PC, copia para o servidor e instala
# (programa, telas, serviço do systemd e Caddy com HTTPS). Serve para a
# primeira instalação e para cada atualização.
#
# Rodar no PC, da raiz do repositório:
#
#   bash deploy/publicar.sh ubuntu@IP-ELASTICO fazenda.duckdns.org [~/agrogestor.pem]
#
# Primeira vez: o servidor ainda não tem .env. Diga qual arquivo mandar com
# ENV_SERVIDOR=caminho/do/.env (com DB_HOST, DB_USER=agrogestor_app,
# DB_PASSWORD...). O servidor acerta sozinho o resto (domínio, certificado
# do RDS, chave das sessões) e apaga as linhas DB_ADMIN_*: a senha de
# administrador do banco não fica no servidor. Nas atualizações, o .env que
# já está lá não é tocado.
set -euo pipefail

DESTINO="${1:-}"
DOMINIO="${2:-}"
CHAVE_SSH="${3:-$HOME/agrogestor.pem}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PACOTE="$REPO/build/publicar/agrogestor"

parar() { echo "ERRO: $*" >&2; exit 1; }
passo() { echo; echo "==> $*"; }

[[ -n "$DESTINO" && -n "$DOMINIO" ]] ||
  parar "uso: bash deploy/publicar.sh ubuntu@IP-ELASTICO fazenda.duckdns.org [chave.pem]"
[[ "$DOMINIO" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ ]] ||
  parar "endereço inválido: $DOMINIO (sem https:// e sem barra)."
[[ -f "$CHAVE_SSH" ]] || parar "não achei a chave SSH $CHAVE_SSH."
command -v dart >/dev/null || parar "falta o Dart (no Arch: sudo pacman -S dart)."
if [[ -n "${ENV_SERVIDOR:-}" && ! -f "$ENV_SERVIDOR" ]]; then
  parar "ENV_SERVIDOR aponta para um arquivo que não existe: $ENV_SERVIDOR"
fi

cd "$REPO"
passo "Compilando (painel, celular e teste de conexão)"
dart pub get >/dev/null
rm -rf "$REPO/build/publicar"
mkdir -p "$PACOTE"
dart compile exe bin/painel.dart -o "$PACOTE/painel" >/dev/null
dart compile exe bin/campo.dart -o "$PACOTE/campo" >/dev/null
dart compile exe bin/testar_conexao.dart -o "$PACOTE/testar_conexao" >/dev/null
cp -r lib/painel_web/assets "$PACOTE/assets"
cp deploy/agrogestor.service deploy/Caddyfile deploy/instalar_no_servidor.sh \
  deploy/amazon-cloudwatch-agent.json "$PACOTE/"
tar -C "$REPO/build/publicar" -czf "$REPO/build/agrogestor.tar.gz" agrogestor

passo "Copiando para $DESTINO"
SSH_OPCOES=(-i "$CHAVE_SSH" -o StrictHostKeyChecking=accept-new)
scp "${SSH_OPCOES[@]}" "$REPO/build/agrogestor.tar.gz" "$DESTINO:/tmp/agrogestor.tar.gz"
if [[ -n "${ENV_SERVIDOR:-}" ]]; then
  # Vai com permissão só do dono e é apagado do /tmp no fim.
  ssh "${SSH_OPCOES[@]}" "$DESTINO" 'umask 077 && cat > /tmp/agrogestor.env' <"$ENV_SERVIDOR"
fi

passo "Instalando no servidor"
ssh "${SSH_OPCOES[@]}" "$DESTINO" \
  "set -e; rm -rf /tmp/agrogestor; tar -C /tmp -xzf /tmp/agrogestor.tar.gz; \
   sudo bash /tmp/agrogestor/instalar_no_servidor.sh '$DOMINIO'; \
   rm -rf /tmp/agrogestor /tmp/agrogestor.tar.gz /tmp/agrogestor.env"

echo
echo "Pronto. Abra https://$DOMINIO/ no PC e no celular."
