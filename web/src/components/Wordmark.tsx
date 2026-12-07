import { useId } from "react";
import { tx } from "../lib/i18n";
import { BRAND } from "../lib/mode";

/**
 * The wordmark: a coin, then STYX in inscriptional capitals, all of it standing in water.
 * Everything below the waterline is drawn a little to the side, the way a stick looks broken where
 * it enters a river. The waterline is the brand's one device: on the exchange it is the bust price.
 */
export function Wordmark({ height = 18, title = BRAND }: { height?: number; title?: string }) {
  return <Refracted d={WORDMARK_PATH} box={WORDMARK_SIZE} cut={WORDMARK_CUT} shift={WORDMARK_SHIFT} className="wordmark" height={height} label={tx(title)} />;
}

/** The square mark: the coin in the water, on its own. */
export function Mark({ size = 24, title = BRAND }: { size?: number; title?: string }) {
  return <Refracted d={MARK_PATH} box={[160, 160]} cut={MARK_CUT} shift={MARK_SHIFT} className="mark" height={size} label={tx(title)} />;
}

function Refracted({ d, box, cut, shift, className, height, label }: { d: string; box: readonly [number, number]; cut: readonly [number, number]; shift: number; className: string; height: number; label: string }) {
  const id = useId().replace(/:/g, "");
  const [w, h] = box;
  return (
    <svg className={className} viewBox={`0 0 ${w} ${h}`} height={height} width={height * w / h} role="img" aria-label={label} fill="currentColor">
      <defs>
        <clipPath id={`${id}a`}><rect x="-40" y="0" width={w + 80} height={cut[0]} /></clipPath>
        <clipPath id={`${id}b`}><rect x="-40" y={cut[1]} width={w + 80} height={h - cut[1]} /></clipPath>
      </defs>
      <path fillRule="evenodd" d={d} clipPath={`url(#${id}a)`} />
      <g clipPath={`url(#${id}b)`}><path fillRule="evenodd" d={d} transform={`translate(${shift} 0)`} /></g>
    </svg>
  );
}

/** The same drawing on a canvas (share cards): above the waterline as it is, below it shifted. */
export function drawWordmark(ctx: Pick<CanvasRenderingContext2D, "save" | "restore" | "beginPath" | "rect" | "clip" | "translate" | "fill">): void {
  const path = new Path2D(WORDMARK_PATH);
  const [w, h] = WORDMARK_SIZE;
  ctx.save(); ctx.beginPath(); ctx.rect(-40, 0, w + 80, WORDMARK_CUT[0]); ctx.clip(); ctx.fill(path, "evenodd"); ctx.restore();
  ctx.save(); ctx.beginPath(); ctx.rect(-40, WORDMARK_CUT[1], w + 80, h - WORDMARK_CUT[1]); ctx.clip(); ctx.translate(WORDMARK_SHIFT, 0); ctx.fill(path, "evenodd"); ctx.restore();
}

/** Width over height of the wordmark. */
export const WORDMARK_RATIO = 3.3312;
export const BRAND_ACCENT = "#e6cf8f";

/** The coin in a 160 x 160 box, before the water bends it. */
export const MARK_PATH = "M18 80A62 62 0 1 1 142 80A62 62 0 1 1 18 80Z";
/** Where the water is in the mark (the gap between these two heights), and how far it moves what is under it. */
export const MARK_CUT: [number, number] = [96, 103];
export const MARK_SHIFT = 15;

/** The wordmark's outline (even-odd), before the water bends it: the coin, then S T Y X. */
export const WORDMARK_PATH = "M0 80A50 50 0 1 1 100 80A50 50 0 1 1 0 80ZM140.2 129.6Q140 125 139.9 119.5Q139.9 114 139.4 108Q140.2 107.8 140.8 107.8Q141.4 107.8 142.2 107.8Q143.7 117.6 150.2 122.6Q156.8 127.7 165.2 127.7Q174.1 127.7 178.8 122.6Q183.5 117.4 183.5 109.3Q183.5 102.8 180.8 98.3Q178.1 93.8 173.3 90.2Q168.5 86.5 162.5 82.8Q156.9 79.2 151.7 75.3Q146.5 71.3 143.2 66.2Q139.9 61 139.9 53.7Q139.9 46.2 143.7 40.4Q147.5 34.7 154.1 31.5Q160.8 28.3 169.2 28.3Q171.8 28.3 173.9 28.6Q175.9 28.9 178.6 29.1Q181.4 29.4 183.1 29.6Q184.8 29.7 186.2 29.7Q186.5 29.7 187.2 29.7Q187.9 29.7 188.9 29.6L190.1 49.9Q189.2 50 188.6 50.1Q187.9 50.2 187.2 50.2Q186.5 45.6 184.7 42Q182.9 38.4 180.6 36.4Q178.2 34.3 174.6 33.3Q171.1 32.3 167.6 32.3Q160.2 32.3 155.3 36.7Q150.3 41 150.3 49Q150.3 54.9 153 59.1Q155.8 63.3 160.3 66.8Q164.9 70.3 170.6 74.1Q176.2 77.6 181.5 81.9Q186.8 86.1 190.2 91.6Q193.5 97.1 193.5 105Q193.5 112 190.4 118.1Q187.2 124.1 180.8 127.9Q174.4 131.7 164.5 131.7Q162.3 131.7 159.7 131.4Q157 131.1 151.9 130.6Q147.6 130 145.1 129.8Q142.6 129.6 140.2 129.6M248 130.1Q247.9 128.7 248 127.3Q253.2 126.9 255.4 126.4Q257.6 126 258.1 124.3Q258.6 122.7 258.6 119L258.6 34.1L240.4 34.1Q234.7 34.1 231.8 35.4Q229 36.7 227.4 39.9Q225.8 43.2 224.1 49.3Q222.8 49.5 221.4 49.3Q222.1 44.3 222.7 39.1Q223.3 33.9 223.7 29.6Q230.4 29.9 239.9 29.9Q249.3 30 264.5 30Q279.9 30 289.2 29.9Q298.5 29.9 305.2 29.6Q305.5 33.7 306.1 39Q306.7 44.3 307.2 49.3Q305.7 49.5 304.4 49.3Q302.5 43.2 300.9 39.9Q299.4 36.6 296.6 35.4Q293.8 34.1 288.1 34.1L270 34.1L270 117.7Q270 122 270.5 123.9Q271 125.9 273.3 126.4Q275.5 126.9 280.6 127.3Q280.8 128.7 280.6 130.1Q278.5 130.1 275.4 130.1Q272.3 130 269.3 129.9Q266.3 129.9 264.3 129.9Q261.3 129.9 256.3 130Q251.3 130.1 248 130.1M398.3 43.9L374.5 86.2L374.5 117.7Q374.5 122 375 123.9Q375.5 125.9 377.7 126.4Q380 126.9 385.3 127.3Q385.5 128.7 385.3 130.1Q383.2 130.1 380 130.1Q376.9 130 373.8 129.9Q370.7 129.9 368.7 129.9Q366.7 129.9 363.7 129.9Q360.6 130 357.4 130.1Q354.3 130.1 352.1 130.1Q352 128.7 352.1 127.3Q357.4 126.9 359.6 126.4Q361.9 125.9 362.4 124.3Q363 122.7 363 119L363 87.2L338.5 43.2Q336 38.4 334.5 36.4Q333 34.3 330.9 33.6Q328.8 32.9 324.5 32.6Q324.4 31.1 324.5 29.7Q328.2 29.7 332.6 29.9Q337 30 340.8 30Q344.1 30 348.2 29.9Q352.3 29.7 356 29.7Q356.1 31.1 356 32.6Q351.6 32.7 349.7 33.4Q347.8 34 347.8 35.6Q347.8 36.9 349.8 40.4L372.2 80.9L394.5 40.4Q395.5 38.7 396 37.7Q396.5 36.6 396.5 35.9Q396.5 34.3 394.3 33.6Q392 33 386.9 32.6Q386.8 31.1 386.9 29.7Q389.5 29.7 393.8 29.9Q398.1 30 400.6 30Q403.9 30 407.1 29.9Q410.4 29.7 413.5 29.7Q413.7 31.1 413.5 32.6Q409.2 32.9 406.9 33.6Q404.6 34.3 402.9 36.6Q401.2 38.9 398.3 43.9M486.2 130.1Q486 128.7 486.2 127.3Q490.7 127 492.7 126.4Q494.7 125.7 494.7 124.4Q494.7 123.3 492.7 120L471.6 84.9L448.8 119.7Q447.8 121.1 447.2 122.3Q446.7 123.4 446.7 124.1Q446.7 125.6 449 126.2Q451.3 126.9 456.1 127.3Q456.3 128.7 456.1 130.1Q454.7 130.1 451.5 130.1Q448.3 130 445 129.9Q441.8 129.9 440.4 129.9Q437.1 129.9 433.7 130Q430.2 130.1 427.8 130.1Q427.6 128.7 427.8 127.3Q432.4 126.9 434.9 126.1Q437.5 125.3 439.7 122.9Q441.8 120.6 445.1 115.7L468.7 80.2L446.2 43.2Q443.5 38.6 441.5 36.4Q439.5 34.3 437.1 33.6Q434.7 32.9 430.4 32.6Q430.2 31.1 430.4 29.7Q434.1 29.7 438.6 29.9Q443.1 30 446.8 30Q450.3 30 455.3 29.9Q460.3 29.7 463.6 29.7Q463.7 31.1 463.6 32.6Q459.1 32.9 457.3 33.5Q455.5 34.1 455.5 35.4Q455.5 36.7 457.4 39.9L476 70.6L495.9 40.2Q497.9 37.2 497.9 35.7Q497.9 34.1 495.7 33.6Q493.6 33.1 489 32.6Q488.9 31.1 489 29.7Q490.6 29.7 493.7 29.8Q496.7 29.9 499.8 29.9Q502.9 30 504.3 30Q507.6 30 511.3 29.9Q515.1 29.7 516.9 29.7Q517.1 31.1 516.9 32.6Q512.6 32.9 509.9 33.7Q507.2 34.6 504.9 36.9Q502.6 39.2 499.5 44L478.7 75.1L503.9 116.7Q506.8 121.4 508.6 123.5Q510.5 125.6 513 126.2Q515.5 126.9 519.8 127.3Q519.9 128.7 519.8 130.1Q515.9 130.1 511.6 130Q507.3 129.9 503.3 129.9Q500 129.9 494.8 130Q489.6 130.1 486.2 130.1";
export const WORDMARK_SIZE: [number, number] = [533, 160];
export const WORDMARK_CUT: [number, number] = [93, 98];
export const WORDMARK_SHIFT = 10;
