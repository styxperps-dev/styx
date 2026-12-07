#!/usr/bin/env bash
# Gives the exchange a coin someone else already launched on Montra, then opens trading and hands the
# exchange to OWNER. Run after tools/deploy-elysium.sh.
#
#   OWNER=0xYourWallet COIN=0xTheCoin bash tools/attach-existing-coin.sh
#
# Loss mining starts empty (anyone can send it $STYX later). Checks first, sends nothing until they pass:
# the coin is a contract with a 1 billion supply, named and ticked as expected, and Uniswap v4 on Elysium
# holds some of it (its Montra pool).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
KEYS=${KEYS:-$HOME/keys/styx-elysium}
RPC_URL=${RPC_URL:-$(tr -d '\r\n' < "$KEYS/rpc-url.txt" 2> /dev/null || echo https://rpc.elysium.kinetiq.xyz)}
: "${OWNER:?set OWNER to your own wallet address}"
: "${COIN:?set COIN to the address of the coin launched on Montra}"
EXPECT_SYMBOL=${EXPECT_SYMBOL:-STYX}
say() { printf '\n== %s\n' "$*"; }
fail() { echo "STOP: $*" >&2; exit 1; }
key() { [ -s "$KEYS/$1.key" ] || fail "$KEYS/$1.key is missing"; cat "$KEYS/$1.key"; }

[[ "$OWNER" =~ ^0x[0-9a-fA-F]{40}$ ]] || fail "OWNER is not an address"
[[ "$COIN" =~ ^0x[0-9a-fA-F]{40}$ ]] || fail "COIN is not an address"
[ "$(cast chain-id --rpc-url "$RPC_URL")" = "99901" ] || fail "the RPC is not Elysium"
[ -s deployments/99901.json ] || fail "deployments/99901.json is missing: deploy the exchange first"
[ ! -s deployments/99901-coin.json ] || fail "deployments/99901-coin.json exists: the exchange already has its coin"
EXCHANGE=$(node -p 'require("./deployments/99901.json").exchange')
DEPLOYER_KEY=$(key deployer)
DEPLOYER=$(cast wallet address --private-key "$DEPLOYER_KEY")
lower() { tr 'A-F' 'a-f'; }
[ "$(cast call "$EXCHANGE" 'owner()(address)' --rpc-url "$RPC_URL" | lower)" = "$(printf '%s' "$DEPLOYER" | lower)" ] \
  || fail "the deployer no longer owns the exchange: the coin must be attached by its owner"

say "checking the coin"
[ "$(cast code "$COIN" --rpc-url "$RPC_URL")" != "0x" ] || fail "no contract at $COIN on Elysium"
NAME=$(cast call "$COIN" 'name()(string)' --rpc-url "$RPC_URL" | tr -d '"')
SYMBOL=$(cast call "$COIN" 'symbol()(string)' --rpc-url "$RPC_URL" | tr -d '"')
SUPPLY=$(cast call "$COIN" 'totalSupply()(uint256)' --rpc-url "$RPC_URL" | awk '{print $1}')
POOLED=$(cast call "$COIN" 'balanceOf(address)(uint256)' 0xE2e105d3F7209A9DA11f83cCf3E7398a753823F1 --rpc-url "$RPC_URL" | awk '{print $1}')
printf '  %s ($%s), supply %s, in the Montra pool %s\n' "$NAME" "$SYMBOL" "$(cast from-wei "$SUPPLY" | cut -d. -f1)" "$(cast from-wei "$POOLED" | cut -d. -f1)"
[ "$SYMBOL" = "$EXPECT_SYMBOL" ] || fail "the ticker is $SYMBOL, not $EXPECT_SYMBOL (set EXPECT_SYMBOL if that is intended)"
node -e "const s=BigInt('$SUPPLY');process.exit(s<=10n**27n&&s>=5n*10n**26n?0:1)" || fail "the supply is not about 1 billion: is this a Montra coin?"
[ "$POOLED" != "0" ] || fail "Uniswap v4 holds none of it: the Montra pool is not there"
if [ -z "${YES:-}" ]; then
  printf '\nAttach %s to the exchange %s, open trading and hand the exchange to %s? Type ATTACH: ' "$COIN" "$EXCHANGE" "$OWNER"
  read -r answer
  [ "$answer" = "ATTACH" ] || fail "stopped, nothing was sent"
fi

say "the exact bytecode of loss mining, staking and the jackpot"
node tools/deployable.mjs --check > /tmp/styx-deployable.log 2>&1 || node tools/deployable.mjs --forge > /tmp/styx-deployable.log 2>&1 \
  || { tail -20 /tmp/styx-deployable.log; exit 1; }

say "giving the coin to the exchange (loss mining starts empty)"
EMPTY_RESERVE=true EXCHANGE=$EXCHANGE COIN=$COIN RESERVE=0 forge script script/AttachCoin.s.sol --rpc-url "$RPC_URL" --private-key "$DEPLOYER_KEY" --broadcast \
  > /tmp/styx-attach.log 2>&1 || { grep -vE 'warning|│|╭|╰|help:' /tmp/styx-attach.log | tail -25; fail "attaching failed; nothing after it was done"; }
[ -s deployments/99901-coin.json ] || fail "no deployments/99901-coin.json: the coin was not attached"

say "opening new positions and handing the exchange to the owner"
cast send "$EXCHANGE" 'unpauseOpens()' --rpc-url "$RPC_URL" --private-key "$DEPLOYER_KEY" > /dev/null
if [ "$(printf '%s' "$OWNER" | lower)" = "$(printf '%s' "$DEPLOYER" | lower)" ]; then
  echo "  OWNER is the deployer: the exchange stays with it, nothing to hand over"
else
  cast send "$EXCHANGE" 'transferOwnership(address)' "$OWNER" --rpc-url "$RPC_URL" --private-key "$DEPLOYER_KEY" > /dev/null
  printf '  pending owner: %s\n' "$(cast call "$EXCHANGE" 'pendingOwner()(address)' --rpc-url "$RPC_URL")"
fi

say "done"
node -e 'const c=require("./deployments/99901-coin.json");for(const k of Object.keys(c))console.log("  "+k.padEnd(10)+c[k])'
