// Gera os ícones do app instalável (PWA e APK) a partir do desenho abaixo.
// Rodar da raiz do repositório: node tool/gerar_icones.mjs
// (precisa de Node 18+ e Playwright). O ícone "mascara" deixa a folha dentro
// da área segura que o Android recorta em círculo ou gota.
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
const svg = (escala) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
<rect width="512" height="512" fill="#161616"/>
<g transform="translate(256 256) scale(${escala}) translate(-256 -256)">
<rect x="96" y="112" width="320" height="22" rx="11" fill="#0f62fe"/>
<path d="M150 380c0-118 84-200 236-200-17 135-101 218-236 200z" fill="#42be65"/>
<path d="M150 380L318 212" stroke="#161616" stroke-width="26" stroke-linecap="round"/>
</g></svg>`;
const b = await chromium.launch();
const p = await b.newPage({ viewport: { width: 512, height: 512 }, deviceScaleFactor: 1 });
for (const [nome, escala, tam] of [['icone-512.png', 1, 512], ['icone-192.png', 1, 192], ['icone-mascara-512.png', 0.72, 512], ['icone-apple-180.png', 0.86, 180]]) {
  await p.setViewportSize({ width: tam, height: tam });
  await p.setContent(`<html><body style="margin:0">${svg(escala).replace('width="512" height="512"', `width="${tam}" height="${tam}"`)}</body></html>`);
  await p.screenshot({ path: 'lib/painel_web/assets/icones/' + nome, clip: { x: 0, y: 0, width: tam, height: tam } });
}
await b.close();
