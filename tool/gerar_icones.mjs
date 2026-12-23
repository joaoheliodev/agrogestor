// Gera os ícones do app instalado (PWA e APK) a partir de
// lib/painel_web/assets/logo.svg.
// Rodar da raiz do repositório: node tool/gerar_icones.mjs
// (precisa de Node 18+ e Playwright).
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');

const contorno = readFileSync('lib/painel_web/assets/logo.svg', 'utf8').match(/ d="([^"]+)"/)[1];
const LARGURA = 324.8;
const ALTURA = 284.4;

// `ocupa`: quanto do ícone a logo toma na largura. `centro`: a altura da logo
// que fica no meio do ícone.
const icones = [
  { nome: 'icone-512.png', lado: 512, ocupa: 0.76, centro: ALTURA / 2, canto: 0.2 },
  { nome: 'icone-192.png', lado: 192, ocupa: 0.76, centro: ALTURA / 2, canto: 0.2 },
  { nome: 'icone-apple-180.png', lado: 180, ocupa: 0.74, centro: ALTURA / 2, canto: 0 },
  // O Android recorta este em círculo ou gota: a logo inteira fica dentro do
  // círculo de 80% da largura, com o peso do triângulo no meio.
  { nome: 'icone-mascara-512.png', lado: 512, ocupa: 0.64, centro: ALTURA * 0.66, canto: 0 },
];

const navegador = await chromium.launch();
const pagina = await navegador.newPage({ deviceScaleFactor: 1 });
for (const { nome, lado, ocupa, centro, canto } of icones) {
  const escala = (lado * ocupa) / LARGURA;
  await pagina.setViewportSize({ width: lado, height: lado });
  await pagina.setContent(`<body style="margin:0"><svg xmlns="http://www.w3.org/2000/svg" width="${lado}" height="${lado}" style="display:block">
<rect width="${lado}" height="${lado}" rx="${lado * canto}" fill="#f5f4ef"/>
<path transform="translate(${(lado - LARGURA * escala) / 2} ${lado / 2 - centro * escala}) scale(${escala})" fill="#1a3a2b" d="${contorno}"/>
</svg></body>`);
  await pagina.screenshot({ path: `lib/painel_web/assets/icones/${nome}`, omitBackground: true });
}
await navegador.close();
