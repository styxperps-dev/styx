#!/usr/bin/env bash
# Launches the coin on Montra and gives it to the exchange, after tools/deploy-elysium.sh.
#
#   OWNER=0xYourWallet COIN_LOGO=https://.../logo.png FIRST_BUY_HYPE=11 bash tools/launch-montra.sh
#
# What happens, in this order:
#   1. A dry run of the launch on a copy of the chain: it shows how much coin the first buy gets.
#   2. You type LAUNCH. Montra creates the coin (tier 22: paired with HYPE, 3% fee on every trade, 60 s anti-snipe)
#      and, in the same transaction, the deployer buys the loss-mining reserve before anyone else can.
#      Name, ticker, picture, description and links are fixed from then on.
#   3. script/AttachCoin.s.sol: loss mining, staking and the jackpot are created, the whole first buy
#      goes into loss mining, and the coin is attached to the exchange.
#   4. New positions open, and the exchange is handed to OWNER (it accepts with acceptOwnership).
#
# Settings (environment):
#   OWNER             your own wallet or Safe, the exchange's final owner                     required
#   COIN_LOGO         https or ipfs link to the coin's picture (cannot be added later)        required
#   FIRST_BUY_HYPE    HYPE spent on the reserve; about 10.8 buys 20% of the supply (Nov 2026)  required
#                     0 = no first buy: loss mining starts empty and pays nothing until coin is sent to it
#   COIN_NAME, COIN_SYMBOL, COIN_DESCRIPTION, COIN_WEBSITE, COIN_TWITTER, COIN_TELEGRAM       Styx, STYX, "", ...
#   FEE_RECIPIENT     who the creator's share of Montra's fee goes to                         OWNER
#   SLIPPAGE_BPS      how much less coin than the dry run the first buy may get               100 (1%)
#   RPC_URL           an Elysium RPC                                         https://rpc.elysium.kinetiq.xyz
#   KEYS              the keys folder                                                         ~/keys/styx-elysium
#   YES=1             do not stop to ask
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
KEYS=${KEYS:-$HOME/keys/styx-elysium}
RPC_URL=${RPC_URL:-https://rpc.elysium.kinetiq.xyz}
: "${OWNER:?set OWNER to your own wallet address}"
: "${COIN_LOGO:?set COIN_LOGO to a link to the coin picture: it cannot be added after the launch}"
: "${FIRST_BUY_HYPE:?set FIRST_BUY_HYPE: the HYPE spent on the loss-mining reserve (about 10.8 for 20% of the supply)}"
SLIPPAGE_BPS=${SLIPPAGE_BPS:-100}
say() { printf '\n== %s\n' "$*"; }
key() { [ -s "$KEYS/$1.key" ] || { echo "$KEYS/$1.key is missing: run tools/make-keys.sh first" >&2; exit 1; }; cat "$KEYS/$1.key"; }

command -v forge > /dev/null || { echo "forge is missing: install Foundry first" >&2; exit 1; }
[[ "$OWNER" =~ ^0x[0-9a-fA-F]{40}$ ]] || { echo "OWNER is not an address" >&2; exit 1; }
[ "$(cast chain-id --rpc-url "$RPC_URL")" = "99901" ] || { echo "RPC_URL is not Elysium (99901)" >&2; exit 1; }
[ -s deployments/99901.json ] || { echo "deployments/99901.json is missing: run tools/deploy-elysium.sh first" >&2; exit 1; }
[ ! -s deployments/99901-coin.json ] || { echo "deployments/99901-coin.json exists: the exchange already has its coin" >&2; exit 1; }
EXCHANGE=$(node -p 'require("./deployments/99901.json").exchange')
DEPLOYER_KEY=$(key deployer)
DEPLOYER=$(cast wallet address --private-key "$DEPLOYER_KEY")
[ "$(cast call "$EXCHANGE" 'owner()(address)' --rpc-url "$RPC_URL" | tr 'A-F' 'a-f')" = "$(printf '%s' "$DEPLOYER" | tr 'A-F' 'a-f')" ] \
  || { echo "The deployer no longer owns the exchange: the coin must be attached by its owner" >&2; exit 1; }
export FIRST_BUY=$(cast to-wei "$FIRST_BUY_HYPE") COIN_LOGO FEE_RECIPIENT=${FEE_RECIPIENT:-$OWNER}
export COIN_NAME=${COIN_NAME:-Styx} COIN_SYMBOL=${COIN_SYMBOL:-STYX}
export COIN_WEBSITE=${COIN_WEBSITE:-https://styxperps.online} COIN_TWITTER=${COIN_TWITTER:-https://x.com/Styx_perps}
export COIN_DESCRIPTION=${COIN_DESCRIPTION:-}

say "dry run of the launch (nothing is sent)"
MIN_OUT=1 forge script script/LaunchMontra.s.sol --rpc-url "$RPC_URL" --private-key "$DEPLOYER_KEY" > /tmp/styx-montra-dry.log 2>&1 \
  || { grep -vE 'warning|│|╭|╰|help:' /tmp/styx-montra-dry.log | tail -20; exit 1; }
printf '  coin        %s ($%s), picture %s\n' "$COIN_NAME" "$COIN_SYMBOL" "$COIN_LOGO"
printf '  links       %s  %s\n  description %s\n' "$COIN_WEBSITE" "$COIN_TWITTER" "${COIN_DESCRIPTION:-(none)}"
if [ "$FIRST_BUY" = "0" ]; then
  export MIN_OUT=0
  printf '  first buy   none: loss mining starts empty and pays nothing until coin is sent to it\n'
else
  BOUGHT=$(grep -oE 'Bought, coin wei +[0-9]+' /tmp/styx-montra-dry.log | awk '{print $NF}')
  [ -n "$BOUGHT" ] || { echo "The dry run did not report the first buy" >&2; exit 1; }
  export MIN_OUT=$(node -e "console.log((BigInt('$BOUGHT') * BigInt(10000 - $SLIPPAGE_BPS) / 10000n).toString())")
  printf '  first buy   %s HYPE -> about %s coin (%s%% of the supply), at least %s\n' "$FIRST_BUY_HYPE" \
    "$(cast from-wei "$BOUGHT" | cut -d. -f1)" "$(node -e "console.log((Number(BigInt('$BOUGHT') * 10000n / (10n**27n)) / 100).toFixed(2))")" "$(cast from-wei "$MIN_OUT" | cut -d. -f1)"
fi
pips() { grep -oE "$1 +[0-9]+" /tmp/styx-montra-dry.log | awk '{print $NF}' | head -1; }
TOTAL=$(pips 'fee, pips of 1,000,000'); PROTO=$(pips "Montra's part, pips"); LP=$(pips "pool's part, pips")
printf '  fee         %s%% of every trade: %s%% to %s and %s%% to Montra; once the coin has grown, %s%% of it goes to the pool instead\n' \
  "$(node -e "console.log($TOTAL/1e4)")" "$(node -e "console.log(($TOTAL-$PROTO)/1e4)")" "$FEE_RECIPIENT" "$(node -e "console.log($PROTO/1e4)")" \
  "$(node -e "console.log($LP/1e4)")"
printf '  deployer    %s holds %s HYPE\n' "$DEPLOYER" "$(cast balance "$DEPLOYER" --rpc-url "$RPC_URL" --ether)"
if [ -z "${YES:-}" ]; then
  printf '\nName, ticker, picture and links cannot be changed after this. Type LAUNCH to launch on Montra: '
  read -r answer
  [ "$answer" = "LAUNCH" ] || { echo "Stopped. Nothing was sent."; exit 1; }
fi

say "launching on Montra"
forge script script/LaunchMontra.s.sol --rpc-url "$RPC_URL" --private-key "$DEPLOYER_KEY" --broadcast > /tmp/styx-montra.log 2>&1 \
  || { grep -vE 'warning|│|╭|╰|help:' /tmp/styx-montra.log | tail -20; exit 1; }
[ -s deployments/99901-launch.json ] || { echo "No deployments/99901-launch.json: the launch did not complete" >&2; exit 1; }
COIN=$(node -p 'require("./deployments/99901-launch.json").coin')
if [ "$FIRST_BUY" = "0" ]; then RESERVE=0; else
  RESERVE=$(cast call "$COIN" 'balanceOf(address)(uint256)' "$DEPLOYER" --rpc-url "$RPC_URL" | awk '{print $1}')
fi
printf '  $%s: %s\n  reserve bought: %s coin\n' "$COIN_SYMBOL" "$COIN" "$(cast from-wei "$RESERVE" | cut -d. -f1)"

say "the exact bytecode of loss mining, staking and the jackpot"
node tools/deployable.mjs --check > /tmp/styx-deployable.log 2>&1 || node tools/deployable.mjs --forge > /tmp/styx-deployable.log 2>&1 \
  || { tail -20 /tmp/styx-deployable.log; exit 1; }

say "giving the coin to the exchange (the whole first buy goes to loss mining)"
EMPTY_RESERVE=$([ "$RESERVE" = "0" ] && echo true || echo false) EXCHANGE=$EXCHANGE COIN=$COIN RESERVE=$RESERVE forge script script/AttachCoin.s.sol --rpc-url "$RPC_URL" --private-key "$DEPLOYER_KEY" --broadcast \
  > /tmp/styx-attach.log 2>&1 || { grep -vE 'warning|│|╭|╰|help:' /tmp/styx-attach.log | tail -25; echo "The coin is launched ($COIN); attaching it failed. Fix and run AttachCoin with COIN=$COIN RESERVE=$RESERVE." >&2; exit 1; }
[ -s deployments/99901-coin.json ] || { echo "No deployments/99901-coin.json: the coin was not attached" >&2; exit 1; }

say "opening new positions and handing the exchange to the owner"
cast send "$EXCHANGE" 'unpauseOpens()' --rpc-url "$RPC_URL" --private-key "$DEPLOYER_KEY" > /dev/null
cast send "$EXCHANGE" 'transferOwnership(address)' "$OWNER" --rpc-url "$RPC_URL" --private-key "$DEPLOYER_KEY" > /dev/null
printf '  pending owner: %s\n' "$(cast call "$EXCHANGE" 'pendingOwner()(address)' --rpc-url "$RPC_URL")"

say "done"
node -e 'const c=require("./deployments/99901-coin.json");for(const k of Object.keys(c))console.log("  "+k.padEnd(10)+c[k])'
cat <<NEXT

Next:
  1. From the OWNER wallet, call acceptOwnership() on the exchange:
       https://elysium.kinetiq.xyz/address/$EXCHANGE
  2. git add deployments/ && git commit -m "Coin launched on Montra"
NEXT
