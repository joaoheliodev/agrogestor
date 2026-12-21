#!/usr/bin/env bash
# Instala ou atualiza o SystemAgro na EC2 (Ubuntu 24.04). Quem chama é o
# deploy/publicar.sh, com a pasta do pacote em /tmp/systemagro:
#
#   sudo bash /tmp/systemagro/instalar_no_servidor.sh fazenda.duckdns.org
#
# Pode rodar de novo quantas vezes precisar: não apaga o .env nem os logs.
set -euo pipefail

DOMINIO="${1:-}"
ORIGEM="$(cd "$(dirname "$0")" && pwd)"
PASTA=/opt/systemagro
ENV="$PASTA/.env"

parar() { echo "ERRO: $*" >&2; exit 1; }
passo() { echo; echo "==> $*"; }

[[ "$(id -u)" == 0 ]] || parar "rode com sudo."
[[ "$DOMINIO" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ ]] ||
  parar "endereço inválido: $DOMINIO"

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

# Atualização: confere o banco com o programa NOVO antes de parar o que está
# no ar. Se o banco estiver atrasado (falta rodar um script do banco/, como o
# servicos_campo.sql), para aqui e o site continua na versão antiga.
if [[ -f "$ENV" ]] && id systemagro >/dev/null 2>&1; then
  passo "Conferindo o banco com a versão nova (o site continua no ar)"
  (cd "$PASTA" && sudo -u systemagro "$ORIGEM/testar_conexao") ||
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
if [[ ! -f "$PASTA/global-bundle.pem" ]]; then
  curl -fsSL -o "$PASTA/global-bundle.pem" \
    https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem
  chmod 644 "$PASTA/global-bundle.pem"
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
definir SYSTEMAGRO_DOMINIO "$DOMINIO"
definir DB_SSL_ENABLED true
definir DB_SSL_CA "$PASTA/global-bundle.pem"
definir APP_ENV producao
grep -Eq '^CAMPO_CHAVE_SESSAO=.{16,}' "$ENV" ||
  definir CAMPO_CHAVE_SESSAO "$(openssl rand -hex 32)"
# A senha de administrador do banco não fica no servidor.
sed -i '/^DB_ADMIN_/d' "$ENV"
grep -q "^SYSTEMAGRO_DOMINIO=$DOMINIO\$" "$ENV" ||
  parar "não consegui gravar SYSTEMAGRO_DOMINIO=$DOMINIO no $ENV."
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

passo "Caddy com o endereço $DOMINIO"
if id caddy >/dev/null 2>&1; then
  install -d -o caddy -g caddy -m 755 /var/log/caddy
else
  install -d -m 755 /var/log/caddy
fi
# Confere o Caddyfile novo antes de trocar: com um erro nele, o Caddy não
# volta e o site inteiro sai do ar. O Caddy do Ubuntu 24.04 é o 2.6.2.
sed "s/SEU-NOME.duckdns.org/$DOMINIO/" "$ORIGEM/Caddyfile" >/etc/caddy/Caddyfile.novo
if ! caddy validate --config /etc/caddy/Caddyfile.novo --adapter caddyfile >/tmp/caddy-validate.log 2>&1; then
  tail -n 5 /tmp/caddy-validate.log >&2
  rm -f /etc/caddy/Caddyfile.novo /tmp/caddy-validate.log
  parar "o Caddyfile novo tem erro (veja acima). O Caddy continua com o anterior e o site no ar."
fi
rm -f /tmp/caddy-validate.log
mv /etc/caddy/Caddyfile.novo /etc/caddy/Caddyfile
systemctl reload caddy 2>/dev/null || systemctl restart caddy

passo "Esperando o SystemAgro responder"
for _ in $(seq 1 30); do
  if curl -fsS -H "Host: $DOMINIO" http://127.0.0.1:8080/offline >/dev/null 2>&1; then
    echo "OK: o SystemAgro está no ar em https://$DOMINIO/"
    # </dev/null: a lista pergunta um número e não pode ficar esperando.
    if ! (cd "$PASTA" && sudo -u systemagro ./campo --mysql --usuarios </dev/null 2>/dev/null |
      grep -qi administrador); then
      echo
      echo "Falta o primeiro administrador. Rode, do PC:"
      echo "  ssh -t -i ~/systemagro.pem ubuntu@$DOMINIO 'cd $PASTA && sudo -u systemagro ./campo --mysql --novo-usuario'"
    fi
    if ! grep -Eq '^SYSTEMAGRO_DONO=.+' "$ENV"; then
      echo
      echo "Aviso: falta SYSTEMAGRO_DONO no .env (o nome do seu administrador)."
      echo "Sem ele, ninguém cria administradores pelo site e a folha fica fechada."
      echo "  ssh -t -i ~/systemagro.pem ubuntu@$DOMINIO \\"
      echo "    \"echo 'SYSTEMAGRO_DONO=Seu Nome' | sudo tee -a $ENV >/dev/null && sudo systemctl restart systemagro\""
    fi
    exit 0
  fi
  sleep 1
done
journalctl -u systemagro -n 30 --no-pager || true
parar "o SystemAgro não respondeu em 30 segundos (log acima)."
