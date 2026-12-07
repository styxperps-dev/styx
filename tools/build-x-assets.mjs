/**
 * Styx's X (Twitter) profile picture and header, in the site's look: ink on mist above a waterline,
 * the coin's colour in the water below it. Written as PNGs at twice the size X shows them.
 *
 *   node tools/build-x-assets.mjs [out-dir]      default brand/x
 *
 *   styx-avatar.png   800 x 800    X shows 400 x 400, cropped to a circle
 *   styx-banner.png   3000 x 1000  X shows 1500 x 500; the profile picture covers its lower left
 */
import { mkdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { chromium } from "../web/node_modules/playwright/index.mjs";

const ROOT = new URL("..", import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1");
const OUT = process.argv[2] ?? join(ROOT, "brand", "x");
mkdirSync(OUT, { recursive: true });

const brand = readFileSync(join(ROOT, "web/src/components/Wordmark.tsx"), "utf8");
const pick = (re) => re.exec(brand).slice(1);
const [WORD] = pick(/export const WORDMARK_PATH = "([^"]+)"/);
const [MARK] = pick(/export const MARK_PATH = "([^"]+)"/);
const [WW, WH] = pick(/export const WORDMARK_SIZE: \[number, number\] = \[(\d+), (\d+)\]/).map(Number);
const [WC0, WC1] = pick(/export const WORDMARK_CUT: \[number, number\] = \[(\d+), (\d+)\]/).map(Number);
const [WS] = pick(/export const WORDMARK_SHIFT = (\d+)/).map(Number);
const [MC0, MC1] = pick(/export const MARK_CUT: \[number, number\] = \[(\d+), (\d+)\]/).map(Number);
const [MS] = pick(/export const MARK_SHIFT = (\d+)/).map(Number);
const font = (f) => readFileSync(join(ROOT, "web/src/assets/fonts", f)).toString("base64");

const INK = "#0a1514", COIN = "#e6cf8f", EMBER = "#f0604d", BONE = "#a4aea7";
const SKY = "linear-gradient(to bottom, #a7b7af 0%, #c4cfc7 55%, #e2e7de 100%)";
const head = `<style>
@font-face { font-family: Castoro; src: url(data:font/woff2;base64,${font("castoro-titling-latin-400-normal.woff2")}) format("woff2"); }
@font-face { font-family: Archivo; src: url(data:font/woff2;base64,${font("archivo-latin-wdth-wght-normal.woff2")}) format("woff2"); font-weight: 100 900; }
* { margin: 0; box-sizing: border-box; } body { -webkit-font-smoothing: antialiased; position: relative; overflow: hidden; }
</style>`;

/** A drawing cut by the water: above `cut0` as it is, below `cut1` moved `shift` to the side, in its own colour. */
const refracted = (d, w, h, cut0, cut1, shift, above, below, id) => `
<svg viewBox="0 0 ${w} ${h}" xmlns="http://www.w3.org/2000/svg">
  <defs><clipPath id="${id}a"><rect x="-60" width="${w + 120}" height="${cut0}"/></clipPath><clipPath id="${id}b"><rect x="-60" y="${cut1}" width="${w + 120}" height="${h - cut1}"/></clipPath></defs>
  <path fill="${above}" fill-rule="evenodd" d="${d}" clip-path="url(#${id}a)"/>
  <g clip-path="url(#${id}b)"><path fill="${below}" fill-rule="evenodd" d="${d}" transform="translate(${shift} 0)"/></g>
</svg>`;

// The avatar: the coin standing in the water. The waterline is where the mark's own cut is.
const AV = 800, markSize = 560, markTop = (AV - markSize) / 2 + 10, water = markTop + markSize * ((MC0 + MC1) / 2) / 160;
const avatar = `<!doctype html><html><head>${head}<style>
body { width: ${AV}px; height: ${AV}px; background: ${INK}; }
.sky { position: absolute; left: 0; right: 0; top: 0; height: ${water}px; background: ${SKY}; }
.line { position: absolute; left: 0; right: 0; top: ${water}px; border-top: 4px dashed ${EMBER}; }
svg { position: absolute; left: ${(AV - markSize) / 2}px; top: ${markTop}px; width: ${markSize}px; height: ${markSize}px; }
</style></head><body><div class="sky"></div><div class="line"></div>
${refracted(MARK, 160, 160, MC0, MC1, MS, INK, COIN, "m")}
</body></html>`;

// The header: the wordmark and the line, a position crossing, the markets under the water.
const W = 3000, H = 1000, WATER = 640;
let seed = 7; const rand = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
const pts = []; let v = 0.35;
for (let i = 0; i < 70; i++) { const t = i / 69; v = Math.min(0.95, Math.max(0.05, v + (t < 0.45 ? -0.006 : 0.014) + (rand() - 0.5) * 0.07)); pts.push([1020 + 1830 * t, WATER - 40 - v * 330]); }
const trace = pts.map(([x, y], i) => `${i ? "L" : "M"}${x.toFixed(1)} ${y.toFixed(1)}`).join("");
const [ex, ey] = pts[pts.length - 1];
const tickers = ["BTC", "ETH", "SOL", "XRP", "DOGE", "GOLD", "S&amp;P 500", "TSLA", "NVDA", "AAPL"];
const banner = `<!doctype html><html><head>${head}<style>
body { width: ${W}px; height: ${H}px; background: linear-gradient(to bottom, #0e1d1b, ${INK} 60%); }
.sky { position: absolute; left: 0; right: 0; top: 0; height: ${WATER}px; background: radial-gradient(circle at 80% 32%, rgba(255,255,255,.6) 0, rgba(255,255,255,.25) 7%, rgba(255,255,255,0) 22%), ${SKY}; }
.word { position: absolute; left: 160px; top: 150px; height: 170px; width: ${170 * WW / WH}px; }
.copy { position: absolute; left: 164px; top: 380px; font: 400 76px/1.12 Castoro; color: ${INK}; letter-spacing: .012em; }
.copy b { font-weight: 400; }
.scene { position: absolute; inset: 0; }
.tickers { position: absolute; left: 1020px; right: 150px; top: ${WATER + 205}px; display: flex; justify-content: space-between; font: 400 46px/1 Castoro; letter-spacing: .08em; color: ${COIN}; white-space: nowrap; }
.foot { position: absolute; left: 1020px; top: ${WATER + 285}px; font: 500 34px Archivo; color: ${BONE}; }
</style></head><body>
<div class="sky"></div>
<div class="word">${refracted(WORD, WW, WH, WC0, WC1, WS, INK, INK, "w")}</div>
<p class="copy">Cross 10 markets.<br>Up to <b>1000x</b> deep.</p>
<svg class="scene" viewBox="0 0 ${W} ${H}" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <pattern id="rip" width="${W}" height="12" patternUnits="userSpaceOnUse"><rect width="${W}" height="7" fill="#fff"/></pattern>
    <linearGradient id="fade" x1="0" y1="${WATER}" x2="0" y2="${H}" gradientUnits="userSpaceOnUse"><stop stop-color="#fff" stop-opacity=".85"/><stop offset=".8" stop-color="#fff" stop-opacity="0"/></linearGradient>
    <mask id="m1" maskUnits="userSpaceOnUse" x="0" y="${WATER}" width="${W}" height="${H - WATER}"><rect x="0" y="${WATER}" width="${W}" height="${H - WATER}" fill="url(#rip)"/></mask>
    <mask id="m2" maskUnits="userSpaceOnUse" x="0" y="${WATER}" width="${W}" height="${H - WATER}"><rect x="0" y="${WATER}" width="${W}" height="${H - WATER}" fill="url(#fade)"/></mask>
  </defs>
  <line x1="1020" x2="2870" y1="${pts[0][1]}" y2="${pts[0][1]}" stroke="${INK}" stroke-opacity=".45" stroke-width="3" stroke-dasharray="4 12"/>
  <path d="${trace}" stroke="${INK}" stroke-width="6" fill="none" stroke-linejoin="round" stroke-linecap="round"/>
  <circle cx="${ex}" cy="${ey}" r="22" fill="${COIN}" stroke="${INK}" stroke-width="6"/>
  <g mask="url(#m2)"><g mask="url(#m1)"><g transform="translate(0 ${WATER * 1.45}) scale(1 -0.45)">
    <path d="${trace}" stroke="${COIN}" stroke-width="9" fill="none" stroke-linejoin="round"/>
    <circle cx="${ex}" cy="${ey}" r="26" fill="${COIN}"/>
  </g></g></g>
  <line x1="0" x2="${W}" y1="${WATER}" y2="${WATER}" stroke="${EMBER}" stroke-width="5" stroke-dasharray="26 16"/>
</svg>
<div class="tickers">${tickers.map((t) => `<span>${t}</span>`).join("")}</div>
<p class="foot">Perps on Elysium, settled in USDC. No opening fee, no funding.</p>
</body></html>`;

const browser = await chromium.launch();
try {
  for (const [name, html, w, h] of [["styx-avatar.png", avatar, AV, AV], ["styx-banner.png", banner, W, H]]) {
    const page = await browser.newPage({ viewport: { width: w, height: h } });
    await page.setContent(html);
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: join(OUT, name) });
    await page.close();
  }
} finally { await browser.close(); }
console.log(`Wrote ${OUT}/styx-avatar.png and styx-banner.png`);
