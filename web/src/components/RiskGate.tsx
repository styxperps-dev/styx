import { useEffect, useRef, useState } from "react";
import { tx } from "../lib/i18n";
import { PREVIEW } from "../lib/mode";

// Shown once per browser before the first real trade: what can go wrong, in plain words.
// Not shown in practice mode, where no money moves.
const KEY = "styx:risk-ack:v1";

function acknowledged(): boolean {
  try {
    return window.localStorage.getItem(KEY) === "1";
  } catch {
    return false;
  }
}

export function RiskGate() {
  // The live exchange is upgradeable; this does not wait for the relayer to report it.
  const upgradeable = true;
  // ?risk-check opens it in practice mode too, to look at it before the real launch.
  const [open, setOpen] = useState(() => (!PREVIEW && !acknowledged()) || (typeof location !== "undefined" && location.search.includes("risk-check")));
  const [agreed, setAgreed] = useState(false);
  const box = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (open) box.current?.querySelector<HTMLInputElement>("input")?.focus();
  }, [open]);

  if (!open) return null;

  const accept = () => {
    try {
      window.localStorage.setItem(KEY, "1");
    } catch {
      // Storage can be off; the notice then comes back on the next visit.
    }
    setOpen(false);
  };

  const points: [string, string][] = [
    [tx("Orders are filled a moment later, or not at all."), tx("Nothing fills when you click. The exchange's relayer fills your order shortly after at the live price. An order, a close or a payout can fail to go through.")],
    [tx("You will most likely lose your collateral."), tx("At 500x to 1,000x, a move of 0.1% to 0.2% against you liquidates the position and the whole collateral is gone.")],
    [tx("Winnings may wait, or never be paid."), tx("Winnings are paid from what the house holds. When it holds too little, the rest waits in a payout queue, paid oldest first as traders' losses come in. It may take a long time, or never happen.")],
    [tx("Fees are taken from every result."), tx("2% of your profit when you win, 2% of your loss when you lose.")],
    [tx("Prices come from Hyperliquid, signed by the exchange."), tx("Fills and liquidations use Hyperliquid prices signed by the exchange's price signer. Prices can gap between your click and the fill.")],
    [
      tx("The operators have powers over the exchange."),
      upgradeable
        ? tx("The owner can change market limits, operators and the fee recipient, and can upgrade the exchange's code. The guardian can stop new positions or retire a market.")
        : tx("The owner can change market limits, operators and the fee recipient. The guardian can stop new positions or retire a market."),
    ],
    [tx("No outside audit."), tx("No outside firm has audited the contracts. A fault in a contract, the price feed or a key can cause loss of funds.")],
    [tx("Loss rewards depend on the reserve."), tx("Loss rewards are paid in $STYX from a reserve that can be empty. $STYX can fall to nothing; a reward is not a refund.")],
    [tx("It may not be legal where you are."), tx("Leveraged derivatives are restricted or banned in many countries.")],
  ];

  return (
    <div className="scrim risk-scrim">
      <div className="dialog wide risk-gate" role="dialog" aria-modal="true" aria-labelledby="risk-gate-title" ref={box}>
        <div className="dialog-head">
          <h2 id="risk-gate-title">{tx("Before you trade")}</h2>
        </div>
        <div className="dialog-body">
          <ul className="risk-list">
            {points.map(([head, body]) => (
              <li key={head}>
                <strong>{head}</strong> {body}
              </li>
            ))}
          </ul>
          <label className="risk-agree">
            <input type="checkbox" checked={agreed} onChange={(e) => setAgreed(e.target.checked)} />
            <span>{tx("I understand I can lose everything I deposit, and that a payout is not guaranteed.")}</span>
          </label>
          <button className="primary risk-go" disabled={!agreed} onClick={accept}>
            {tx("Start trading")}
          </button>
        </div>
      </div>
    </div>
  );
}
