#!/usr/bin/env bash
# Deploys the whole exchange to Elysium (chain 99901) in one go, from the keys tools/make-keys.sh made.
# The coin is not made here: it is launched on Montra afterwards with tools/launch-montra.sh.
#
#   OWNER=0xYourWallet bash tools/deploy-elysium.sh
#
# Settings (environment):
#   OWNER              your own wallet or Safe: it can change limits, markets and the price signer   required
#   RPC_URL            an Elysium RPC                                         https://rpc.elysium.kinetiq.xyz
#   DEV_RECIPIENT      receives the team's half of the fees                                          OWNER
#   OPERATOR_HYPE      HYPE sent from the deployer to the operator and to the backup operator, each  0.5
#   CAP_BTC, CAP_ETH, LISTINGS, MIN_MARGIN, MIN_NOTIONAL, ...  passed on to script/Deploy.s.sol (see its header)
#   KEYS               the keys folder                                                               ~/keys/styx-elysium
#   YES=1              do not stop to ask before sending (for scripts; leave it off by hand)
#   FAST=1             (default) the fast exchange behind an upgradeable proxy, as on the reference exchange;
#                      FAST=0: the original exchange alone. Either way it is deployments/99901.json.
#   SLOW=1             wait for each transaction before sending the next
#
# Steps: check the exact bytecode, ask, deploy the exchange (forge simulates all of it before it sends
# anything), HypeDeposit (deposits paid in HYPE), fund the operators. New positions stay paused until
# the coin is attached and the owner calls unpauseOpens().
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
KEYS=${KEYS:-$HOME/keys/styx-elysium}
: "${OWNER:?set OWNER to your own wallet address (MetaMask, hardware wallet or Safe)}"
RPC_URL=${RPC_URL:-https://rpc.elysium.kinetiq.xyz}
DEV_RECIPIENT=${DEV_RECIPIENT:-$OWNER}
OPERATOR_HYPE=${OPERATOR_HYPE:-0.5}
say() { printf '\n== %s\n' "$*"; }
key() { [ -s "$KEYS/$1.key" ] || { echo "$KEYS/$1.key is missing: run tools/make-keys.sh first" >&2; exit 1; }; cat "$KEYS/$1.key"; }
addr() { cast wallet address --private-key "$(key "$1")"; }

command -v forge > /dev/null || { echo "forge is missing: install Foundry first" >&2; exit 1; }
[[ "$OWNER" =~ ^0x[0-9a-fA-F]{40}$ ]] || { echo "OWNER is not an address" >&2; exit 1; }
CHAIN=$(cast chain-id --rpc-url "$RPC_URL")
[ "$CHAIN" = "99901" ] || { echo "RPC_URL is chain $CHAIN, not Elysium (99901)" >&2; exit 1; }
if [ -s deployments/99901.json ] && [ -z "${REDEPLOY:-}" ]; then
  echo "deployments/99901.json exists: the exchange is already deployed. Move that file away (or REDEPLOY=1) to deploy a new one." >&2; exit 1
fi

DEPLOYER=$(addr deployer)
export PRICE_SIGNER=$(addr price-signer) OPERATOR=$(addr operator) BACKUP_OPERATOR=$(addr backup-operator) GUARDIAN=$(addr guardian)
export DEV_RECIPIENT
FINAL_OWNER=$OWNER
# The coin is attached by the Exchange's owner. With WITH_COIN the deployer stays owner until the coin
# is in place, then hands the role to OWNER in the same run.
unset WITH_COIN
# The deployer stays owner until the coin is attached (tools/launch-montra.sh hands it over then).
unset OWNER
lc() { printf '%s' "$1" | tr 'A-F' 'a-f'; }
[ "$(lc "$FINAL_OWNER")" != "$(lc "$DEPLOYER")" ] || { echo "OWNER must be your own wallet, not the deployer key" >&2; exit 1; }

say "who is who"
printf '  %-16s %s\n' deployer "$DEPLOYER" owner "$FINAL_OWNER" "dev recipient" "$DEV_RECIPIENT" operator "$OPERATOR" "backup operator" "$BACKUP_OPERATOR" "price signer" "$PRICE_SIGNER" guardian "$GUARDIAN"
BAL=$(cast balance "$DEPLOYER" --rpc-url "$RPC_URL" --ether)
GAS=$(cast gas-price --rpc-url "$RPC_URL")
printf '  deployer balance %s HYPE, gas price %s gwei\n' "$BAL" "$(cast from-wei "$GAS" gwei)"

FAST=${FAST:-1}
HYB=(env FOUNDRY_PROFILE=fast FOUNDRY_OUT=out-hybrid FOUNDRY_CACHE_PATH=cache-hybrid)
say "the exact bytecode that will be deployed"
# Built once ahead (tools/launch.sh prep); rebuilt here only if a source changed since (a few minutes).
if node tools/deployable.mjs --check > /tmp/styx-deployable.log 2>&1; then echo "  ready"; else
  echo "  building it (a few minutes; tools/launch.sh prep does this ahead of time)"
  node tools/deployable.mjs --forge > /tmp/styx-deployable.log 2>&1 || { tail -20 /tmp/styx-deployable.log; exit 1; }
fi
if [ "$FAST" = "1" ]; then
  if "${HYB[@]}" node tools/deployable.mjs --hybrid --check > /tmp/styx-deployable-fast.log 2>&1; then echo "  fast exchange ready"; else
    echo "  building the fast exchange (a few minutes)"
    "${HYB[@]}" node tools/deployable.mjs --hybrid --forge > /tmp/styx-deployable-fast.log 2>&1 || { tail -20 /tmp/styx-deployable-fast.log; exit 1; }
  fi
fi
# Measured on a mainnet fork: about 20M gas for the original exchange, 46M with the fast one and the coin.
printf '  cost: about %s HYPE of gas at the current price, plus %s HYPE to each operator\n' \
  "$(node -e "console.log(((\"$FAST\"===\"1\"?40e6:20e6)*Number('$GAS')/1e18).toFixed(4))")" "$OPERATOR_HYPE"

if [ -z "${YES:-}" ]; then
  printf '\nType DEPLOY to send these transactions to Elysium: '
  read -r answer
  [ "$answer" = "DEPLOY" ] || { echo "Stopped. Nothing was sent."; exit 1; }
fi

# Verification runs afterwards (tools/verify-all.sh). VERIFY stays empty here; SLOW=1 brings --slow back.
VERIFY=()
[ -z "${SLOW:-}" ] || VERIFY=(--slow)

say "deploying the exchange"
forge script script/Deploy.s.sol --rpc-url "$RPC_URL" --private-key "$(key deployer)" --broadcast ${VERIFY[@]+"${VERIFY[@]}"} 2>&1 \
  | grep -vE 'warning|│|╭|╰|help:' | grep -E 'Exchange|Oracle|Sessions|Lens|Gateway|Batcher|Pricing|ONCHAIN|Error|error' | sed 's/^/  /'
[ -s deployments/99901.json ] || { echo "No deployments/99901.json: the deploy did not complete." >&2; exit 1; }
EXCHANGE=$(node -p 'require("./deployments/99901.json").exchange')

if [ "$FAST" = "1" ]; then
  say "deploying the fast exchange (upgradeable proxy, no execution wait)"
  HYBRID_CHAIN_ID=99901 HYBRID_FORGE_MATCH=false HYBRID_DEPLOYER="$DEPLOYER" HYBRID_OWNER="$DEPLOYER" HYBRID_UPGRADE_OWNER="$FINAL_OWNER" HYBRID_GUARDIAN="$GUARDIAN" \
    HYBRID_FEE_RECIPIENT="$DEV_RECIPIENT" forge script script/DeployHybrid.s.sol --rpc-url "$RPC_URL" --private-key "$(key deployer)" \
    --broadcast ${VERIFY[@]+"${VERIFY[@]}"} > /tmp/styx-hybrid.log 2>&1 || { grep -vE 'warning|│|╭|╰|help:' /tmp/styx-hybrid.log | tail -25; exit 1; }
  grep -E 'ONCHAIN|Error' /tmp/styx-hybrid.log | sed 's/^/  /'
  [ -s deployments/99901-hybrid-candidate.json ] || { echo "No deployments/99901-hybrid-candidate.json: the fast exchange was not deployed." >&2; exit 1; }
  say "listing the markets on the fast exchange"
  forge script script/ConfigureHybrid.s.sol --sig "configure()" --rpc-url "$RPC_URL" --private-key "$(key deployer)" \
    --broadcast ${VERIFY[@]+"${VERIFY[@]}"} > /tmp/styx-configure.log 2>&1 || { grep -vE 'warning|│|╭|╰|help:' /tmp/styx-configure.log | tail -25; exit 1; }
  grep -E 'ONCHAIN|Error' /tmp/styx-configure.log | sed 's/^/  /'
  # The fast exchange becomes the deployment; the original one is kept on record beside it.
  node -e '
    const fs = require("fs");
    const base = JSON.parse(fs.readFileSync("deployments/99901.json"));
    const fast = JSON.parse(fs.readFileSync("deployments/99901-hybrid-candidate.json"));
    fs.writeFileSync("deployments/99901-base.json", JSON.stringify(base, null, 2) + "\n");
    const out = { ...fast, oracleContract: "ExecutionOracle", baseExchange: base.exchange };
    fs.writeFileSync("deployments/99901.json", JSON.stringify(out, null, 2) + "\n");'
  EXCHANGE=$(node -p 'require("./deployments/99901.json").exchange')
  printf '  fast exchange %s (original %s kept in deployments/99901-base.json)\n' "$EXCHANGE" "$(node -p 'require("./deployments/99901-base.json").exchange')"
else
say "deploying Deposits (a deposit address per wallet)"
EXCHANGE=$EXCHANGE forge script script/DeployDeposits.s.sol --rpc-url "$RPC_URL" --private-key "$(key deployer)" --broadcast ${VERIFY[@]+"${VERIFY[@]}"} 2>&1 \
  | grep -E 'Deposits|ONCHAIN|Error|error' | grep -vE 'warning|help:' | sed 's/^/  /'
fi

say "deploying HypeDeposit (deposits paid in HYPE, sold for USDC in Uniswap's pool)"
EXCHANGE=$EXCHANGE forge script script/DeployHypeDeposit.s.sol --rpc-url "$RPC_URL" --private-key "$(key deployer)" --broadcast ${VERIFY[@]+"${VERIFY[@]}"} 2>&1 \
  | grep -E 'HypeDeposit|ONCHAIN|Error|error' | grep -vE 'warning|help:' | sed 's/^/  /'
[ -s deployments/99901-hype.json ] || { echo "No deployments/99901-hype.json: HypeDeposit was not deployed." >&2; exit 1; }

say "gas money for the operators"
# Both sent at once (consecutive nonces), then both waited for.
N=$(cast nonce "$DEPLOYER" --block pending --rpc-url "$RPC_URL")
HASHES=()
for who in "$OPERATOR" "$BACKUP_OPERATOR"; do
  HASHES+=("$(cast send "$who" --value "${OPERATOR_HYPE}ether" --nonce "$N" --async --rpc-url "$RPC_URL" --private-key "$(key deployer)")")
  N=$((N + 1))
done
for h in "${HASHES[@]}"; do cast receipt "$h" status --rpc-url "$RPC_URL" > /dev/null; done
for who in "$OPERATOR" "$BACKUP_OPERATOR"; do
  printf '  %s now holds %s HYPE\n' "$who" "$(cast balance "$who" --rpc-url "$RPC_URL" --ether)"
done

say "done"
node -e 'const fs=require("fs");const d=require("./deployments/99901.json");for(const k of ["exchange","deposits","oracle","sessions","lens","gateway","batcher","pricing"])console.log("  "+k.padEnd(10)+d[k]);if(fs.existsSync("./deployments/99901-hype.json"))console.log("  hypeDeposit "+require("./deployments/99901-hype.json").hypeDeposit);if(fs.existsSync("./deployments/99901-coin.json")){const c=require("./deployments/99901-coin.json");for(const k of Object.keys(c))console.log("  "+k.padEnd(10)+c[k])}'
cat <<NEXT

Next:
  1. git add deployments/ && git commit -m "Elysium deployment"
  2. Put the relayer on its server:  CHAIN_ID=99901 RPC_URL=$RPC_URL bash tools/server-install.sh <server ip>
  3. Launch the coin on Montra and attach it (positions stay paused until then):
       OWNER=$FINAL_OWNER COIN_LOGO=https://... FIRST_BUY_HYPE=11 bash tools/launch-montra.sh
  4. Publish the live site:          npm run deploy:site
  Contracts on the explorer: https://elysium.kinetiq.xyz/address/$EXCHANGE
NEXT
