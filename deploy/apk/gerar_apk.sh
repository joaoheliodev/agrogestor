#!/usr/bin/env bash
# Gera o APK do SystemAgro para Android a partir do site online (Trusted
# Web Activity, com o Bubblewrap do Google). O APK abre o mesmo site, em
# tela cheia e com o ícone do app: o que mudar no servidor já aparece no
# APK, sem gerar outro.
#
# Rodar no PC (Arch Linux), da raiz do repositório, DEPOIS que o site
# estiver no ar com HTTPS:
#
#   bash deploy/apk/gerar_apk.sh fazenda.duckdns.org
#
# Para trocar o ícone ou o endereço do app nos celulares, publique antes e
# gere outro com um número maior; ele instala por cima do antigo:
#
#   APK_VERSAO=1.2.0 APK_CODIGO=3 bash deploy/apk/gerar_apk.sh fazenda.com.br
#
# Precisa de: Java 17 (sudo pacman -S --needed jdk17-openjdk), Node e npm
# (sudo pacman -S --needed nodejs npm), curl, unzip e openssl.
#
# Tudo fica em ~/systemagro-apk, FORA do repositório: o Android SDK, a chave
# que assina o APK e a senha dela (gerada aqui, nunca mostrada). GUARDE UMA
# CÓPIA da chave e da senha (pendrive, nuvem pessoal): sem elas não dá para
# atualizar o app nos celulares; teria que desinstalar e instalar de novo.
#
# Opcionais: APK_PACOTE (padrão br.com.systemagro.app), APK_VERSAO (1.0.0),
# APK_CODIGO (1; aumente a cada APK novo), SYSTEMAGRO_APK (outra pasta).
set -euo pipefail

DOMINIO="${1:-}"
PACOTE="${APK_PACOTE:-br.com.systemagro.app}"
VERSAO="${APK_VERSAO:-1.0.0}"
CODIGO="${APK_CODIGO:-1}"
PASTA="${SYSTEMAGRO_APK:-${AGROGESTOR_APK:-$HOME/systemagro-apk}}"
SDK="$PASTA/android-sdk"
CHAVE="$PASTA/systemagro.keystore"
ARQ_SENHA="$PASTA/senha-da-chave.txt"
PROJETO="$PASTA/projeto"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
# Versões que andam juntas: o Bubblewrap 1.28.1 usa as build-tools 36.1.0 e
# as ferramentas de linha de comando 6609375 do Android.
BUBBLEWRAP=1.28.1
BUILD_TOOLS=36.1.0
ZIP_SDK=commandlinetools-linux-6609375_latest.zip

parar() { echo "ERRO: $*" >&2; exit 1; }
passo() { echo; echo "==> $*"; }
# Nenhum comando para o script calado: diz a linha em que parou.
trap 'echo "ERRO: parei na linha $LINENO, antes do fim." >&2' ERR

[[ "$DOMINIO" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ ]] ||
  parar "informe o endereço do site, sem https:// (ex.: fazenda.duckdns.org)."
[[ "$PACOTE" =~ ^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$ ]] ||
  parar "APK_PACOTE inválido: $PACOTE"
[[ "$CODIGO" =~ ^[0-9]+$ ]] || parar "APK_CODIGO precisa ser um número."

for programa in java keytool node npx curl unzip openssl; do
  command -v "$programa" >/dev/null ||
    parar "falta o programa '$programa'. No Arch: sudo pacman -S --needed jdk17-openjdk nodejs npm curl unzip openssl"
done

JDK=/usr/lib/jvm/java-17-openjdk
[[ -x "$JDK/bin/java" ]] || JDK="$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")"
grep -q 'version "17' <<<"$("$JDK/bin/java" -version 2>&1)" ||
  parar "o Bubblewrap precisa do Java 17 ($JDK não é). No Arch: sudo pacman -S --needed jdk17-openjdk"
# O keytool do mesmo Java que assina: o Java padrão do PC pode ser outro.
KEYTOOL="$JDK/bin/keytool"

passo "Conferindo o site https://$DOMINIO"
curl -fsS "https://$DOMINIO/manifest.webmanifest" >/dev/null ||
  parar "o site não respondeu. O servidor precisa estar no ar com HTTPS antes do APK."
# O APK copia os ícones do site, não os desta pasta. Se são diferentes, falta
# publicar (ou dar git pull), e o app sairia com o ícone antigo.
for icone in icone-512.png icone-mascara-512.png; do
  if ! curl -fsS "https://$DOMINIO/icones/$icone" 2>/dev/null |
    cmp -s - "$REPO/lib/painel_web/assets/icones/$icone"; then
    parar "o ícone do site não é o desta versão ($icone). Dê git pull, publique com o deploy/publicar.sh e rode de novo; senão o app sai com o ícone antigo."
  fi
done

mkdir -p "$PASTA"
chmod 700 "$PASTA"

if [[ ! -x "$SDK/tools/bin/sdkmanager" ]]; then
  passo "Baixando as ferramentas do Android (uma vez só)"
  curl -fL --progress-bar -o "$PASTA/$ZIP_SDK" "https://dl.google.com/android/repository/$ZIP_SDK"
  mkdir -p "$SDK"
  unzip -q -o "$PASTA/$ZIP_SDK" -d "$SDK"
  rm -f "$PASTA/$ZIP_SDK"
fi
export JAVA_HOME="$JDK"
passo "Aceitando as licenças do Android SDK e instalando as build-tools"
yes | "$SDK/tools/bin/sdkmanager" --sdk_root="$SDK" --licenses >/dev/null || true
"$SDK/tools/bin/sdkmanager" --sdk_root="$SDK" "build-tools;$BUILD_TOOLS" "platform-tools" >/dev/null

mkdir -p "$HOME/.bubblewrap"
if [[ ! -f "$HOME/.bubblewrap/config.json" ]]; then
  printf '{"jdkPath":"%s","androidSdkPath":"%s"}\n' "$JDK" "$SDK" >"$HOME/.bubblewrap/config.json"
else
  echo "Aviso: usando o ~/.bubblewrap/config.json que já existia."
fi

if [[ ! -f "$ARQ_SENHA" ]]; then
  (umask 077 && openssl rand -hex 24 >"$ARQ_SENHA")
fi
BUBBLEWRAP_KEYSTORE_PASSWORD="$(cat "$ARQ_SENHA")"
BUBBLEWRAP_KEY_PASSWORD="$BUBBLEWRAP_KEYSTORE_PASSWORD"
export BUBBLEWRAP_KEYSTORE_PASSWORD BUBBLEWRAP_KEY_PASSWORD

if [[ ! -f "$CHAVE" ]]; then
  passo "Criando a chave que assina o APK (guarde cópia de $CHAVE e $ARQ_SENHA)"
  "$KEYTOOL" -genkeypair -keystore "$CHAVE" -alias systemagro -keyalg RSA \
    -keysize 2048 -validity 10000 -dname "CN=SystemAgro, O=Fazenda, C=BR" \
    -storepass:env BUBBLEWRAP_KEYSTORE_PASSWORD \
    -keypass:env BUBBLEWRAP_KEY_PASSWORD >/dev/null
  chmod 600 "$CHAVE"
fi

passo "Montando o projeto Android em $PROJETO"
mkdir -p "$PROJETO"
sed -e "s#__DOMINIO__#$DOMINIO#g" -e "s#__PACOTE__#$PACOTE#g" \
  -e "s#__VERSAO__#$VERSAO#g" -e "s#__CODIGO__#$CODIGO#g" \
  -e "s#__CHAVE__#$CHAVE#g" \
  "$REPO/deploy/apk/twa-manifest.modelo.json" >"$PROJETO/twa-manifest.json"
cd "$PROJETO"
npx --yes "@bubblewrap/cli@$BUBBLEWRAP" update --skipVersionUpgrade

passo "Gerando e assinando o APK (a primeira vez demora: baixa o Gradle)"
npx --yes "@bubblewrap/cli@$BUBBLEWRAP" build --skipPwaValidation

APK="$PASTA/SystemAgro-$VERSAO.apk"
cp "$PROJETO/app-release-signed.apk" "$APK"

echo
echo "PRONTO: $APK"

# O keytool escreve os erros na saída normal. Por isso ela é guardada inteira
# antes de procurar a impressão da chave: um erro aqui aparece.
if ! dados_da_chave="$("$KEYTOOL" -list -v -keystore "$CHAVE" -alias systemagro \
  -storepass:env BUBBLEWRAP_KEYSTORE_PASSWORD 2>&1)"; then
  head -n 3 <<<"$dados_da_chave" >&2
  parar "o APK está pronto (acima), mas não consegui ler a impressão da chave. Se ele só atualiza o app, o APK_SHA256 que já está no servidor continua valendo."
fi
IMPRESSAO="$(awk '/SHA256:/{print $2; exit}' <<<"$dados_da_chave")"

cat <<FIM

Agora, no .env do servidor (/opt/systemagro/.env), ponha estas duas linhas
e reinicie (sudo systemctl restart systemagro):

APK_PACOTE=$PACOTE
APK_SHA256=$IMPRESSAO

Confira depois em https://$DOMINIO/.well-known/assetlinks.json. Sem isso o
APK funciona, mas abre com a barra de endereço do navegador em cima.

Para instalar: mande o arquivo $APK pelo WhatsApp ou cabo e, no celular,
permita "instalar apps desta fonte" quando o Android perguntar.
FIM
