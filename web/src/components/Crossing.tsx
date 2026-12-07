import { useEffect, useRef, useState, type RefObject } from "react";
import { tx } from "../lib/i18n";
import { HL_WS } from "../lib/hl";
import { clockText } from "../lib/jackpot";

/**
 * The front page's picture: one 1000x long on BTC, live, crossing a river.
 *
 * The line between the hero's sky and its water is the position's bust price. The trace is the
 * real price since the position opened, drawn in ink above the water and mirrored in it. When the
 * price touches the water the position drowns; when it has moved +0.1% it has reached the far bank.
 * Either way a new one opens at the price of that moment. Nothing here trades: it is arithmetic on
 * a public price, the same midpoint the exchange settles on.
 */

/** At 1000x a BTC long busts 5.25 bps under its entry. */
const BUST = 0.000525;
/** The far bank: a +0.1% move, about double the margin before the house's cut. */
const TARGET = 0.001;
/** A crossing fills the picture in forty seconds; a longer one is squeezed to fit. */
const SPAN_MS = 40_000;
/** How long a finished crossing stays on screen before the next one opens. */
const HOLD_MS = 2_800;
/** How many finished crossings stay on the picture, faintly, behind the live one. */
const GHOSTS = 8;
/** How much shorter a reflection is than the thing reflected. */
const SQUASH = 0.62;

const INK = "#0a1514", COIN = "#e6cf8f", EMBER = "#f0604d";

type Phase = "afloat" | "drowned" | "crossed";
interface Run { entry: number; started: number; ended: number; phase: Phase; points: { t: number; p: number }[] }
/** A finished crossing, kept as time since it opened and price relative to its entry. */
interface Ghost { phase: Phase; length: number; points: { t: number; r: number }[] }
interface Status { phase: Phase; seconds: number; crossed: number; drowned: number; live: boolean }

export function Crossing({ water, paused }: { water: RefObject<HTMLElement | null>; paused: boolean }) {
  const canvas = useRef<HTMLCanvasElement>(null);
  const halted = useRef(paused);
  halted.current = paused;
  const [status, setStatus] = useState<Status>({ phase: "afloat", seconds: 0, crossed: 0, drowned: 0, live: false });

  useEffect(() => {
    const el = canvas.current;
    const host = el?.offsetParent as HTMLElement | null;
    const ctx = el?.getContext("2d");
    if (!el || !host || !ctx) return;
    const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
    const mirror = document.createElement("canvas");
    const mctx = mirror.getContext("2d");

    let run: Run | null = null;
    const ghosts: Ghost[] = [];
    const retire = (old: Run) => {
      if (old.phase === "afloat") return;
      ghosts.push({ phase: old.phase, length: old.ended - old.started, points: old.points.map((point) => ({ t: point.t - old.started, r: point.p / old.entry - 1 })) });
      if (ghosts.length > GHOSTS) ghosts.shift();
    };
    let price = 0, live = false, lastLive = -1e9, crossed = 0, drowned = 0;
    const open = (p: number, now: number): Run => ({ entry: p, started: now, ended: 0, phase: "afloat", points: [{ t: now, p }] });

    const tick = (p: number, fromFeed: boolean) => {
      const now = performance.now();
      if (fromFeed) lastLive = now;
      if (halted.current) return;
      price = p;
      // A change of source is a change of price level: the position in progress means nothing any more.
      if (fromFeed !== live || !run) { live = fromFeed; ghosts.length = 0; run = open(p, now); return; }
      if (run.phase !== "afloat") return;
      const last = run.points[run.points.length - 1];
      if (now - last.t >= 110) run.points.push({ t: now, p }); else last.p = p;
      if (run.points.length > 900) run.points = run.points.filter((_, i, all) => i % 2 === 0 || i > all.length - 120);
      if (p <= run.entry * (1 - BUST)) { run.phase = "drowned"; run.ended = now; drowned++; }
      else if (p >= run.entry * (1 + TARGET)) { run.phase = "crossed"; run.ended = now; crossed++; }
    };

    // The real price: Hyperliquid's best bid and ask, as the exchange itself reads them.
    let socket: WebSocket | null = null, gone = false, tries = 0, again = 0;
    const connect = () => {
      if (gone) return;
      try { socket = new WebSocket(HL_WS); } catch { return; }
      const current = socket;
      current.onopen = () => current.send(JSON.stringify({ method: "subscribe", subscription: { type: "bbo", coin: "BTC" } }));
      current.onmessage = (event) => {
        try {
          const message = JSON.parse(String(event.data));
          if (message.channel !== "bbo" || !message.data) return;
          const [bid, ask] = message.data.bbo ?? [];
          const b = Number(bid?.px), a = Number(ask?.px);
          if (b > 0 && a > 0) tick((a + b) / 2, true);
        } catch { /* A message this cannot read is not a price. */ }
      };
      current.onclose = () => { if (!gone && tries++ < 6) again = window.setTimeout(connect, 4_000); };
    };
    connect();
    // Without it (offline, or the feed quiet for a while): a seeded walk of about the same restlessness, and the page says so.
    let seed = 11, walk = 60_000;
    const rand = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
    const walker = window.setInterval(() => {
      if (performance.now() - lastLive < 4_000) return;
      walk *= 1 + (rand() + rand() + rand() - 1.5) * 0.00011;
      tick(walk, false);
    }, 250);

    const report = window.setInterval(() => {
      if (!run || halted.current) return;
      const until = run.phase === "afloat" ? performance.now() : run.ended;
      setStatus({ phase: run.phase, seconds: Math.floor((until - run.started) / 1000), crossed, drowned, live });
    }, 250);

    let frame = 0;
    const draw = (now: number) => {
      frame = requestAnimationFrame(draw);
      const W = host.clientWidth, H = host.clientHeight, waterY = water.current?.offsetTop ?? H * 0.6;
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      if (el.width !== Math.round(W * dpr) || el.height !== Math.round(H * dpr)) {
        el.width = mirror.width = Math.round(W * dpr);
        el.height = mirror.height = Math.round(H * dpr);
      }
      if (halted.current && run) return;
      if (run && run.phase !== "afloat" && now - run.ended > HOLD_MS && price > 0) { retire(run); run = open(price, now); }
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, W, H);
      const pad = Math.max(24, W * 0.05);
      const x0 = W >= 980 ? W * 0.5 : pad, x1 = W - pad - 14;
      // The scale: pixels between the water and the entry price, as tall as the sky has room for.
      const room = W >= 980 ? waterY - 210 : 250;
      const RISE = Math.min(128, Math.max(56, room / (1 + TARGET / BUST)));
      const entryY = waterY - RISE, farY = entryY - RISE * (TARGET / BUST);

      // The bust price: the water's edge, the whole width of the page.
      ctx.save();
      ctx.strokeStyle = EMBER; ctx.lineWidth = 1.5; ctx.setLineDash([10, 6]);
      ctx.beginPath(); ctx.moveTo(0, waterY); ctx.lineTo(W, waterY); ctx.stroke();
      ctx.restore();
      // The three prices are named beside the picture where there is room, above their lines where there is not.
      const wide = W >= 980;
      ctx.font = '500 11px "Archivo Variable", Arial, sans-serif';
      ctx.textAlign = wide ? "right" : "left";
      const name = (text: string, y: number) => ctx.fillText(text, wide ? x0 - 12 : x0, wide ? y + 4 : y - 7);
      ctx.fillStyle = EMBER; name(tx("bust"), wide ? waterY - 11 : waterY + 24);

      // Entry and the far bank, the two prices a crossing is measured against.
      const dotted = (y: number, alpha: number, text: string) => {
        ctx.save();
        ctx.globalAlpha = alpha; ctx.strokeStyle = INK; ctx.lineWidth = 1; ctx.setLineDash([2, 5]);
        ctx.beginPath(); ctx.moveTo(x0, y); ctx.lineTo(x1 + 14, y); ctx.stroke();
        ctx.globalAlpha = Math.min(1, alpha + 0.3); ctx.fillStyle = INK; name(text, y);
        ctx.restore();
      };
      dotted(entryY, 0.5, tx("entry"));
      dotted(farY, run?.phase === "crossed" ? 0.9 : 0.32, "+0.1%");
      if (!run) return;

      // Earlier crossings, faintly: each from the same bank, ending where it ended.
      ctx.save();
      ctx.beginPath(); ctx.rect(0, 0, W, waterY + 1); ctx.clip();
      ctx.strokeStyle = INK; ctx.lineWidth = 1.2; ctx.lineJoin = "round";
      ghosts.forEach((ghost, i) => {
        const stretch = Math.max(SPAN_MS, ghost.length);
        ctx.globalAlpha = 0.07 + 0.11 * (i + 1) / ghosts.length;
        ctx.beginPath();
        ghost.points.forEach((point, j) => {
          const gx = x0 + (x1 - x0) * point.t / stretch, gy = Math.min(waterY, Math.max(farY, entryY - point.r / BUST * RISE));
          if (j) ctx.lineTo(gx, gy); else ctx.moveTo(gx, gy);
        });
        ctx.stroke();
        const gx = x0 + (x1 - x0) * ghost.length / stretch;
        ctx.globalAlpha = 0.5;
        ctx.fillStyle = ghost.phase === "drowned" ? EMBER : INK;
        ctx.beginPath(); ctx.arc(gx, ghost.phase === "drowned" ? waterY - 1 : farY, 2.5, 0, Math.PI * 2); ctx.fill();
      });
      ctx.restore();

      const end = run.phase === "afloat" ? now : run.ended;
      const span = Math.max(SPAN_MS, end - run.started);
      const xOf = (t: number) => x0 + (x1 - x0) * (t - run!.started) / span;
      const yOf = (p: number) => Math.min(waterY, Math.max(farY - 16, entryY - (p / run!.entry - 1) / BUST * RISE));
      const path = (c: CanvasRenderingContext2D) => {
        c.beginPath();
        run!.points.forEach((point, i) => (i ? c.lineTo(xOf(point.t), yOf(point.p)) : c.moveTo(xOf(point.t), yOf(point.p))));
      };
      const tip = run.points[run.points.length - 1];
      const cx = xOf(run.phase === "afloat" ? now : tip.t), cy = yOf(tip.p);
      const since = now - run.ended, sunk = run.phase === "drowned";

      // Above the water: ink.
      ctx.save();
      ctx.beginPath(); ctx.rect(0, 0, W, waterY); ctx.clip();
      ctx.globalAlpha = sunk ? 0.4 : 1;
      ctx.strokeStyle = INK; ctx.lineWidth = 2; ctx.lineJoin = "round"; ctx.lineCap = "round";
      path(ctx); if (run.phase === "afloat") ctx.lineTo(cx, cy); ctx.stroke();
      ctx.restore();
      if (!sunk) {
        if (run.phase === "crossed" && !still) {
          const k = Math.min(1, since / 900);
          ctx.save(); ctx.globalAlpha = 1 - k; ctx.strokeStyle = INK; ctx.lineWidth = 1.5;
          ctx.beginPath(); ctx.arc(cx, cy, 9 + k * 26, 0, Math.PI * 2); ctx.stroke(); ctx.restore();
        }
        ctx.fillStyle = COIN; ctx.strokeStyle = INK; ctx.lineWidth = 2;
        ctx.beginPath(); ctx.arc(cx, cy, 9, 0, Math.PI * 2); ctx.fill(); ctx.stroke();
      }

      // In the water: the same things in the coin's colour, upside down, shortened and broken by ripples.
      if (mctx) {
        mctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        mctx.clearRect(0, 0, W, H);
        if (!sunk) {
          mctx.strokeStyle = COIN; mctx.lineWidth = 3; mctx.lineJoin = "round"; mctx.lineCap = "round";
          path(mctx); if (run.phase === "afloat") mctx.lineTo(cx, cy); mctx.stroke();
          mctx.fillStyle = COIN; mctx.beginPath(); mctx.arc(cx, cy, 10, 0, Math.PI * 2); mctx.fill();
        }
        const depth = (waterY - farY + 30) * SQUASH;
        const drift = still ? 0 : now * 0.012;
        for (let y = 0; y < depth; y += 2) {
          if ((y + drift) % 11 < 3 && y > 6) continue;
          const k = y / depth;
          const dx = still ? 0 : Math.sin(y * 0.13 + now * 0.0021) * (0.6 + k * 7);
          const sy = waterY - (y + 2) / SQUASH;
          ctx.globalAlpha = 0.9 * (1 - k) ** 1.5;
          ctx.drawImage(mirror, 0, sy * dpr, W * dpr, 2 / SQUASH * dpr, dx, waterY + y, W, 2);
        }
        ctx.globalAlpha = 1;
      }

      // A drowned position: the coin goes under where it touched, and the water closes over it.
      if (sunk) {
        const k = still ? 1 : Math.min(1, since / HOLD_MS);
        ctx.save();
        ctx.globalAlpha = (1 - k) * 0.9; ctx.fillStyle = COIN;
        ctx.beginPath(); ctx.ellipse(cx, waterY + 8 + k * 120, 9, 9 * (1 - k * 0.5), 0, 0, Math.PI * 2); ctx.fill();
        ctx.strokeStyle = COIN; ctx.lineWidth = 1.2;
        for (let i = 0; i < 3; i++) {
          const r = 12 + k * 150 - i * 26;
          if (r <= 0) continue;
          ctx.globalAlpha = (1 - k) * (0.75 - i * 0.2);
          ctx.beginPath(); ctx.ellipse(cx, waterY + 5, r, r * 0.17, 0, 0, Math.PI * 2); ctx.stroke();
        }
        ctx.restore();
      }
    };
    frame = requestAnimationFrame(draw);

    return () => {
      gone = true;
      cancelAnimationFrame(frame);
      clearInterval(walker); clearInterval(report); clearTimeout(again);
      socket?.close();
    };
  }, [water]);

  const clock = clockText(status.seconds);
  return <>
    <div className="river-scene" aria-hidden="true"><canvas ref={canvas} /></div>
    <div className="river-status">
      <p className="river-live"><i className={status.live ? "on" : ""} />{tx(status.live ? "Live: a 1000x long on BTC" : "Demo: a 1000x long on a simulated price")}</p>
      <p className={`river-phase ${status.phase}`}>{status.phase === "afloat" ? tx("Afloat {0}", [clock]) : status.phase === "drowned" ? tx("Drowned after {0}", [clock]) : tx("Crossed in {0}: BTC moved +0.1%", [clock])}</p>
      <p className="river-note">{tx("The water is the bust price: {0} below entry.", ["0.05%"])} {tx("The far bank is +0.1%: about double the margin, before the house's cut.")}</p>
      <p className="river-note">{tx("Crossed {0}, drowned {1} since you opened this page.", [status.crossed, status.drowned])}</p>
    </div>
  </>;
}
