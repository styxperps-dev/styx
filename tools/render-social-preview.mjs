// Render Styx's share image from native HTML, the bundled font and the existing SVG wordmark.
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
const require = createRequire(new URL("../web/package.json", import.meta.url));
const { chromium } = require("playwright");
const font = readFileSync(new URL("../web/src/assets/fonts/archivo-latin-wdth-wght-normal.woff2", import.meta.url)).toString("base64");
const display = readFileSync(new URL("../web/src/assets/fonts/castoro-titling-latin-400-normal.woff2", import.meta.url)).toString("base64");
const brand = readFileSync(new URL("../web/src/components/Wordmark.tsx", import.meta.url), "utf8");
const mark = /export const WORDMARK_PATH = "([^"]+)";/.exec(brand)?.[1];
const size = /export const WORDMARK_SIZE: \[number, number\] = \[(\d+), (\d+)\];/.exec(brand);
const cut = /export const WORDMARK_CUT: \[number, number\] = \[(\d+), (\d+)\];/.exec(brand);
const shift = /export const WORDMARK_SHIFT = (\d+);/.exec(brand)?.[1];
if (!mark || !size || !cut || !shift) throw Error("Styx wordmark not found");
const symbols = ["BTC", "ETH", "SOL", "XRP", "DOGE", "GOLD", "SPX", "TSLA", "NVDA", "AAPL"];
const browser = await chromium.launch();
try {
  const page = await browser.newPage({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 1 });
  // The front page in one picture: ink on mist above the waterline, the coin's colour in the water below it.
  await page.setContent(`<!doctype html><html lang="en"><meta charset="utf-8"><style>
    @font-face{font-family:Archivo;src:url(data:font/woff2;base64,${font});font-weight:100 900;font-stretch:62% 125%}
    @font-face{font-family:Castoro;src:url(data:font/woff2;base64,${display})}
    body{margin:0;width:1200px;height:630px;background:linear-gradient(to bottom,#a7b7af 0,#c4cfc7 230px,#e2e7de 486px);font-family:Archivo;overflow:hidden;position:relative;color:#0a1514}
    .wordmark{position:absolute;left:84px;top:58px;height:56px;color:#0a1514}
    h1{position:absolute;left:80px;top:158px;margin:0;font:400 88px/1.08 Castoro;letter-spacing:.012em}
    em{font-style:normal}
    p{position:absolute;left:84px;top:372px;margin:0;font:400 26px/1.45 Archivo;color:#2a3834}
    .water{position:absolute;left:0;right:0;top:486px;bottom:0;background:linear-gradient(to bottom,#0e1d1b,#0a1514);border-top:2px dashed #f0604d}
    .band{position:absolute;left:84px;right:84px;top:546px;display:flex;justify-content:space-between;font:400 22px/1 Castoro;letter-spacing:.08em;color:#e6cf8f;white-space:nowrap}
  </style><body><svg class="wordmark" viewBox="0 0 ${size[1]} ${size[2]}" role="img" aria-label="Styx" fill="currentColor">
      <defs><clipPath id="a"><rect x="-40" width="${+size[1] + 80}" height="${cut[1]}"/></clipPath><clipPath id="b"><rect x="-40" y="${cut[2]}" width="${+size[1] + 80}" height="${size[2] - cut[2]}"/></clipPath></defs>
      <path fill-rule="evenodd" d="${mark}" clip-path="url(#a)"/><g clip-path="url(#b)"><path fill-rule="evenodd" d="${mark}" transform="translate(${shift} 0)"/></g></svg>
    <h1>Trade 10 markets.<br>Up to <em>1000x</em>.</h1>
    <p>Crypto, stocks, gold and the S&amp;P 500.<br>No opening fee. No funding. Settled in USDC on Elysium.</p>
    <div class="water"></div>
    <div class="band">${symbols.map(symbol => `<span>${symbol}</span>`).join("")}</div>
  </body></html>`);
  await page.evaluate(() => document.fonts.ready);
  const fits = await page.locator("h1, p, .band span").evaluateAll(elements => elements.every(element => {
    const r = element.getBoundingClientRect(); return r.left >= 0 && r.right <= 1200 && r.top >= 0 && r.bottom <= 630;
  }));
  if (!fits) throw Error("Share-image text falls outside the canvas");
  await page.screenshot({ path: fileURLToPath(new URL("../web/public/og.jpg", import.meta.url)), type: "jpeg", quality: 92 });
  console.log("Rendered web/public/og.jpg: ten markets, correct leverage qualifier, no static price quotes.");
} finally { await browser.close(); }
