/**
 * Styx's explainer cards for X, in the site's look: the title in inscriptional capitals on mist,
 * a waterline, the facts on the dark water below it. 1280 x 853, written at twice that size.
 *
 *   node tools/build-x-cards.mjs [out-dir]      default brand/x/cards
 */
import { mkdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { chromium } from "../web/node_modules/playwright/index.mjs";

const ROOT = new URL("..", import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1");
// RESERVE is the share of the supply the launch buys for loss mining, in percent. The launch is
// planned with none (loss mining starts empty): that set goes to cards. RESERVE=10 builds the set
// for a launch that buys about 10% into cards-10, and so on.
const PCT = Number(process.env.RESERVE ?? "0");
if (!(PCT >= 0 && PCT < 100)) throw new Error("RESERVE is a percentage, 0 to 99");
const ZERO = PCT === 0;
const MILLIONS = `~${Math.round(PCT * 10)}M`;
const OUT = process.argv[2] ?? join(ROOT, "brand", "x", ZERO ? "cards" : `cards-${PCT}`);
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

const refracted = (d, w, h, c0, c1, shift, above, below, id) => `<svg viewBox="0 0 ${w} ${h}" xmlns="http://www.w3.org/2000/svg">
<defs><clipPath id="${id}a"><rect x="-60" width="${w + 120}" height="${c0}"/></clipPath><clipPath id="${id}b"><rect x="-60" y="${c1}" width="${w + 120}" height="${h - c1}"/></clipPath></defs>
<path fill="${above}" fill-rule="evenodd" d="${d}" clip-path="url(#${id}a)"/><g clip-path="url(#${id}b)"><path fill="${below}" fill-rule="evenodd" d="${d}" transform="translate(${shift} 0)"/></g></svg>`;

const ARROW = `<svg class="arrow" viewBox="0 0 48 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 12h40m-10-9 10 9-10 9"/></svg>`;
const BACK = `<svg class="arrow" viewBox="0 0 48 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M45 12H5m10-9L5 12l10 9"/></svg>`;
const CHECK = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="m5 12 4 4L19 6"/></svg>`;
const WATER = 372;

const page = (body, { foot = "", mark = false } = {}) => `<!doctype html><html><head><style>
@font-face { font-family: Castoro; src: url(data:font/woff2;base64,${font("castoro-titling-latin-400-normal.woff2")}) format("woff2"); }
@font-face { font-family: "Geist Mono"; src: url(data:font/woff2;base64,${font("geist-mono-latin-wght-normal.woff2")}) format("woff2"); font-weight: 100 900; }
@font-face { font-family: Archivo; src: url(data:font/woff2;base64,${font("archivo-latin-wdth-wght-normal.woff2")}) format("woff2"); font-weight: 100 900; }
* { margin: 0; box-sizing: border-box; }
body { width: 1280px; height: 853px; position: relative; overflow: hidden; font-family: Archivo, sans-serif; color: #ece7da; -webkit-font-smoothing: antialiased;
  background: linear-gradient(to bottom, #0e1d1b ${WATER}px, #0a1514 700px); }
.sky { position: absolute; left: 0; right: 0; top: 0; height: ${WATER}px;
  background: radial-gradient(circle at 84% 30%, rgba(255,255,255,.55) 0, rgba(255,255,255,.22) 8%, rgba(255,255,255,0) 26%), linear-gradient(to bottom, #a7b7af 0%, #c4cfc7 55%, #e2e7de 100%); }
.waterline { position: absolute; left: 0; right: 0; top: ${WATER}px; border-top: 2px dashed #f0604d; }
.ripple { position: absolute; left: 0; right: 0; top: ${WATER + 2}px; height: 60px; background: repeating-linear-gradient(to bottom, rgba(76,215,182,.09) 0 1px, transparent 1px 6px);
  -webkit-mask-image: linear-gradient(#000, transparent); }
.word { position: absolute; left: 64px; top: 52px; height: 34px; width: ${34 * WW / WH}px; }
.bigmark { position: absolute; right: 90px; top: 70px; width: 300px; height: 300px; }
h1 { position: absolute; left: 62px; top: 118px; width: 1100px; font: 400 66px/1.04 Castoro; letter-spacing: .012em; color: #0a1514; }
.sub { position: absolute; left: 64px; top: ${WATER - 64}px; font: 600 25px/1.3 Archivo; color: #2a3834; }
.area { position: absolute; left: 64px; right: 64px; top: ${WATER + 58}px; }
.row { display: flex; align-items: center; gap: 24px; }
.row + .row, .row + div, .bar + .row, .bar + .box { margin-top: 24px !important; }
.box { border: 1.5px solid #26403c; background: rgba(15, 31, 29, .9); border-radius: 3px; padding: 28px 30px; font: 650 29px/1.22 Archivo; color: #ece7da; }
.box.coin { border-color: #e6cf8f; color: #e6cf8f; background: rgba(230, 207, 143, .07); }
.box small { display: block; margin-top: 6px; font: 500 17px/1.35 Archivo; color: #a4aea7; }
.box.coin small { color: #cdb87e; }
.box.big { font: 400 46px/1 Castoro; letter-spacing: .02em; }
.chip { border: 1px solid #26403c; border-radius: 3px; padding: 16px 20px; font: 600 21px/1.25 Archivo; color: #a4aea7; }
.arrow { flex: none; align-self: center; width: 46px; height: 24px; color: #e6cf8f; }
.foot { position: absolute; left: 64px; bottom: 44px; width: 1000px; font: 500 17px/1.45 Archivo; color: #7c8882; }
.num { display: inline-grid; place-items: center; width: 40px; height: 40px; border: 1.5px solid #e6cf8f; border-radius: 50%; color: #e6cf8f; font: 600 19px Archivo; flex: none; }
.check { display: flex; align-items: center; gap: 14px; font: 600 24px Archivo; color: #ece7da; }
.check svg { width: 26px; height: 26px; color: #4cd7b6; }
.bar { display: flex; height: 74px; border: 1.5px solid #26403c; border-radius: 3px; overflow: hidden; font: 400 34px Castoro; }
.bar div { display: grid; place-items: center; }
.ghlink { display: flex; align-items: center; gap: 26px; padding: 30px 36px; border: 1.5px solid #e6cf8f; border-radius: 4px; background: rgba(230,207,143,.07); color: #ece7da; font: 400 46px "Geist Mono", monospace; letter-spacing: -.01em; }
.ghlink svg { width: 64px; height: 64px; color: #e6cf8f; flex: none; }
.ghlink b { color: #e6cf8f; font-weight: 500; }
</style></head><body>
<div class="sky"></div><div class="waterline"></div><div class="ripple"></div>
<div class="word">${refracted(WORD, WW, WH, WC0, WC1, WS, "#0a1514", "#0a1514", "w")}</div>
${mark ? `<div class="bigmark">${refracted(MARK, 160, 160, MC0, MC1, MS, "#0a1514", "#0a1514", "k")}</div>` : ""}
${body}
${foot ? `<p class="foot">${foot}</p>` : ""}
</body></html>`;

const cards = [
  ["00-live", page(`<h1>Styx is live<br>on Elysium.</h1><p class="sub">Up to 1000x. Prices from Hyperliquid. Settled in USDC.</p>
    <div class="area"><div class="row" style="align-items:stretch">${[
      ["Cross the markets", "Crypto, stocks and gold, long or short"],
      ["Deposit USDC or HYPE", "Pay straight in HYPE, no detour"],
      ["Lose a trade, earn $STYX", "Plus a ticket for the hourly Obol Jackpot"],
      ["Stake $STYX", "Half of every exchange fee, in USDC"],
    ].map(([t, s], i) => `<div class="box${i === 0 ? " coin" : ""}" style="flex:1">${t}<small>${s}</small></div>`).join("")}</div></div>`,
    { foot: "Leverage this high usually ends in liquidation. Read the docs before you trade." })],
  ["01-stake", page(`<h1>Stake $STYX.<br>Earn USDC.</h1><p class="sub">The house's earnings, shared with whoever stakes.</p>
    <div class="area"><div class="row" style="align-items:stretch">
      <div style="display:grid;gap:16px;width:440px"><div class="box">50% of every exchange fee</div><div class="box">Vault cash above its $5M cap</div></div>
      ${ARROW}<div class="box coin" style="flex:1;display:grid;place-items:center;text-align:center;font-size:36px">USDC rewards<small>streamed over 24 hours</small></div></div>
      <div class="row" style="margin-top:20px"><div class="chip">No lockup. No cooldown.</div><div class="chip">Claim to balance, withdraw as USDC</div></div></div>`)],
  ["02-supply", page(`<h1>1 billion.<br>Fixed supply.</h1><p class="sub">$STYX launches on Montra, Elysium's launchpad.</p>
    <div class="area">${ZERO
      ? `<div class="bar"><div style="flex:1;color:#0a1514;background:#e6cf8f">100% in the pool</div></div>
      <div class="row" style="margin-top:20px;align-items:stretch"><div class="box coin" style="width:360px">All of it<small>Montra's pool against HYPE. The liquidity is locked for good.</small></div>
      <div class="box" style="flex:1">Loss rewards<small>A separate reserve that starts empty. Anyone can add $STYX to it, any time.</small></div></div></div>`
      : `<div class="bar"><div style="width:${Math.max(PCT, 9)}%;color:#0a1514;background:#e6cf8f">~${PCT}%</div><div style="flex:1;color:#ece7da">~${100 - PCT}%</div></div>
      <div class="row" style="margin-top:20px;align-items:stretch"><div class="box coin" style="width:360px">${MILLIONS}<small>Loss rewards, bought in the launch transaction itself</small></div>
      <div class="box" style="flex:1">The rest<small>Montra's pool against HYPE. The liquidity is locked for good.</small></div></div></div>`}`,
    { foot: "No team allocation. Nothing is minted after the launch." })],
  ["03-rate", page(`<h1>The reward rate<br>declines.</h1><p class="sub">As losses add up.</p>
    <div class="area"><div class="bar" style="width:700px"><div style="width:50%;background:#e6cf8f"></div><div style="flex:1"></div></div>
      <div class="box" style="width:700px;margin-top:20px">About half of the reserve is out after $5M of trading losses.</div></div>`,
    { foot: "Not tied to market cap. Rewards do not erase a trading loss.", mark: true })],
  ["04-loss", page(`<h1>Loss rewards,<br>explained.</h1><p class="sub">Existing tokens. No new minting.</p>
    <div class="area"><div class="row"><div class="box coin big" style="width:380px">${ZERO ? "Reserve" : MILLIONS}<small>${ZERO ? "Starts empty, topped up over time" : "$STYX reserve"}</small></div>${ARROW}<div class="box" style="width:380px;text-align:center">Losing trades</div></div>
      <div class="row" style="margin-top:20px"><div class="chip">Lose a trade, earn $STYX</div><div class="chip">${ZERO ? "Rewards start once it holds $STYX" : "Paid from the reserve, it shrinks over time"}</div><div class="chip">Every lost dollar is also an Obol Jackpot ticket</div></div></div>`)],
  ["05-balance", page(`<h1>Balance ≠<br>available cash.</h1><p class="sub">Queued winnings become withdrawable once paid.</p>
    <div class="area"><div class="row"><div class="box coin" style="width:380px;text-align:center;font-size:32px">Available USDC</div>${BACK}<div class="box" style="width:380px;text-align:center;font-size:32px">Queued winnings</div></div>
      <div class="box" style="width:860px;margin-top:20px;font-size:22px">Paid in order as new losses come in. Your margin is never queued, only profit.</div></div>`)],
  ["06-exit", page(`<h1>Plan your exit.</h1><p class="sub">Take profit. Stop loss. Close manually.</p>
    <div class="area"><div class="row">${["Take profit", "Stop loss", "Close all"].map((t, i) => `<div class="box${i === 0 ? " coin" : ""}" style="flex:1;text-align:center;padding:52px 20px;font-size:34px">${t}</div>`).join("")}</div></div>`,
    { foot: "Stops are not guaranteed during fast moves or outages. Liquidation takes the full margin." })],
  ["07-winners", page(`<h1>How winners<br>get paid.</h1><p class="sub">The river takes from losers and pays winners.</p>
    <div class="area"><div class="row"><div class="box" style="flex:1;text-align:center">Trading losses</div>${ARROW}<div class="box coin" style="flex:1;text-align:center">The vault</div>${ARROW}<div class="box" style="flex:1;text-align:center">Winning traders</div></div>
      <div class="row" style="margin-top:26px"><span style="font:600 25px Archivo">Unpaid profit: first in, first out.</span><span class="num">1</span><span class="num">2</span><span class="num">3</span></div></div>`,
    { foot: "If the vault is short, profit waits in line for the next losses." })],
  ["08-oneclick", page(`<h1>Fewer wallet<br>popups.</h1><p class="sub">Turn on one-click trading.</p>
    <div class="area"><div class="row">${["Connect wallet", "Deposit USDC or HYPE", "One-click on"].map((t, i) => `<div class="box${i === 1 ? " coin" : ""}" style="flex:1;display:flex;align-items:center;gap:16px"><span class="num">${i + 1}</span>${t}</div>`).join("")}</div>
      <div style="display:grid;gap:14px;margin-top:26px"><div class="check">${CHECK}No gas to trade or withdraw: we pay it</div><div class="check">${CHECK}A deposit is one USDC transfer, or pay with HYPE</div></div></div>`)],
  ["09-prices", page(`<h1>Where prices<br>come from.</h1><p class="sub">Quoted off-chain. Verified on-chain.</p>
    <div class="area"><div class="row"><div class="box" style="flex:1">Hyperliquid order books<small>the mid of best bid and ask</small></div>${ARROW}<div class="box coin" style="flex:1">Styx-signed price<small>one signature per update</small></div>${ARROW}<div class="box" style="flex:1">Elysium verification<small>checked by the contract</small></div></div>
      <div class="row" style="margin-top:20px"><div class="chip" style="flex:1">Prices and order submission: <b style="color:#ece7da">Styx services</b></div><div class="chip" style="flex:1">Balances, positions, settlement: <b style="color:#e6cf8f">Elysium</b></div></div></div>`)],
  ["10-know", page(`<h1>Know what<br>you're using.</h1><p class="sub">Read the docs before you trade.</p>
    <div class="area"><div class="row" style="align-items:flex-start"><div style="display:grid;gap:12px;width:560px">${["Custom referral links", "Emergency pause", "Recovery withdrawals", "Contract migration support"].map((t) => `<div class="chip" style="color:#ece7da">${t}</div>`).join("")}</div>
      <div style="display:grid;gap:14px;width:420px"><div class="box coin">Upgradeable exchange</div><div class="box">No outside audit</div></div></div></div>`, { mark: true })],
  ["11-github", page(`<h1>Styx is<br>open source.</h1><p class="sub">Contracts, relayer and site. MIT license.</p>
    <div class="area"><div class="ghlink"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="m8 7-5 5 5 5M16 7l5 5-5 5M13.5 4l-3 16"/></svg><span>github.com/<b>styxperps-dev/styx</b></span></div>
      <div class="row" style="margin-top:22px">${["Exchange and vault", "Loss rewards and jackpot", "Relayer", "Every Elysium address"].map((t) => `<div class="chip">${t}</div>`).join("")}</div></div>`,
    { foot: "No outside audit yet. Read the code, then decide." })],
];

const browser = await chromium.launch();
try {
  for (const [name, html] of cards) {
    const p = await browser.newPage({ viewport: { width: 1280, height: 853 }, deviceScaleFactor: 2 });
    await p.setContent(html);
    await p.evaluate(() => document.fonts.ready);
    await p.screenshot({ path: join(OUT, `${name}.png`) });
    await p.close();
  }
} finally { await browser.close(); }
console.log(`Wrote ${cards.length} cards to ${OUT}`);
