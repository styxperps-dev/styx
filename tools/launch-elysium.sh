#!/usr/bin/env bash
# The whole Styx launch on Elysium, in order, from this Mac. Run it again after a failure: every step that
# is already done is skipped.
#
#   OWNER=0xYourWallet SERVER_IP=1.2.3.4 bash tools/launch-elysium.sh               steps 1-4, then stops
#   OWNER=0xYourWallet SERVER_IP=1.2.3.4 COIN=0xTheCoin bash tools/launch-elysium.sh  all of it
#
# The coin is launched on Montra by hand (by whoever holds the launch); without COIN this stops after the
# relayer is up and says so. With COIN it attaches that coin. MONTRA=1 launches it from here instead
# (tools/launch-montra.sh, needs COIN_DESCRIPTION).
#
#   1. checks: keys, the Alchemy RPC, the deployer's HYPE, the coin picture, SSH to the server, Cloudflare
#   2. the exchange and the HYPE deposit contract           tools/deploy-elysium.sh   (asks before sending)
#   3. api.styxperps.online, the Worker in front of the relayer   tools/deploy-edge.sh
#   4. the relayer on the server                             tools/server-install.sh
#   5. $STYX attached to the exchange                        tools/attach-existing-coin.sh (asks for ATTACH)
#   6. the real site on styxperps.online, replacing the demo
#
# Settings (environment):
#   OWNER             your own wallet, the exchange's final owner and the Montra fee recipient      required
#   SERVER_IP         the relayer's server                                                          required
#   COIN_DESCRIPTION  the coin's description on Montra (fixed for good at launch)                   required
#   FIRST_BUY_HYPE    HYPE spent on the loss-mining reserve at launch                                0
#   COIN_LOGO         the coin's picture                         https://styxperps.online/styx-logo.png
#   KEYS              the keys folder                                                ~/keys/styx-elysium
#   RPC_URL           the Elysium RPC                                        the line in $KEYS/rpc-url.txt
set -euo pipefail
cd "$(dirname "$0")/.."
KEYS=${KEYS:-$HOME/keys/styx-elysium}
: "${OWNER:?set OWNER to your own wallet address}"
: "${SERVER_IP:?set SERVER_IP to the address of the relayer server}"
FIRST_BUY_HYPE=${FIRST_BUY_HYPE:-0}
COIN_LOGO=${COIN_LOGO:-https://styxperps.online/styx-logo.png}
RPC_URL=${RPC_URL:-$(tr -d '\r\n' < "$KEYS/rpc-url.txt" 2> /dev/null || true)}
COIN=${COIN:-}
export KEYS RPC_URL OWNER COIN_LOGO FIRST_BUY_HYPE COIN
say() { printf '\n==== %s\n' "$*"; }
fail() { echo "STOP: $*" >&2; exit 1; }

say "1. checks"
[[ "$OWNER" =~ ^0x[0-9a-fA-F]{40}$ ]] || fail "OWNER is not an address"
for k in deployer operator backup-operator price-signer guardian; do [ -s "$KEYS/$k.key" ] || fail "$KEYS/$k.key is missing (bash tools/make-keys.sh)"; done
[ -n "$RPC_URL" ] || fail "no RPC: put the Alchemy URL in $KEYS/rpc-url.txt"
[ "$(cast chain-id --rpc-url "$RPC_URL")" = "99901" ] || fail "the RPC is not Elysium"
DEPLOYER=$(cast wallet address --private-key "$(cat "$KEYS/deployer.key")")
BAL=$(cast balance "$DEPLOYER" --rpc-url "$RPC_URL" --ether)
echo "  deployer $DEPLOYER holds $BAL HYPE"
if [ ! -s deployments/99901.json ]; then
  NEED=$(node -e "console.log((2 * Number('${OPERATOR_HYPE:-0.5}') + 0.05).toFixed(2))")
  node -e "process.exit(Number('$BAL') >= Number('$NEED') ? 0 : 1)" \
    || fail "the deployer needs about $NEED HYPE on Elysium (gas plus ${OPERATOR_HYPE:-0.5} HYPE for each operator)"
fi
if [ -n "${MONTRA:-}" ]; then
  : "${COIN_DESCRIPTION:?set COIN_DESCRIPTION, the description on Montra (fixed at launch)}"
  export COIN_DESCRIPTION
  [ "$(curl -s -o /dev/null -w '%{http_code}' "$COIN_LOGO")" = "200" ] || fail "the coin picture does not open: $COIN_LOGO"
fi
ssh -o BatchMode=yes -o ConnectTimeout=15 "root@$SERVER_IP" true || fail "cannot log in to root@$SERVER_IP with your SSH key"
echo "  SSH to the server works"
npx --yes wrangler@4 whoami 2> /dev/null | grep -qiE 'associated with the email|account id' || fail "not logged in to Cloudflare: npx wrangler login"
echo "  Cloudflare login works"
[ -d relayer/node_modules/viem ] || npm --prefix relayer ci --no-audit --no-fund
[ -d web/node_modules/vite ] || npm --prefix web ci --no-audit --no-fund

say "2. the exchange"
if [ -s deployments/99901.json ]; then echo "  already deployed: $(node -p 'require("./deployments/99901.json").exchange')"
else OPERATOR_HYPE=${OPERATOR_HYPE:-0.5} bash tools/deploy-elysium.sh; fi

say "3. api.styxperps.online"
DASHED=$(printf '%s' "$SERVER_IP" | tr '.' '-')
UPSTREAM=https://styx-api.$DASHED.sslip.io bash tools/deploy-edge.sh

say "4. the relayer on the server"
bash tools/server-install.sh "$SERVER_IP"

say "5. \$STYX"
if [ -s deployments/99901-coin.json ]; then echo "  already attached: $(node -p 'require("./deployments/99901-coin.json").coin')"
elif [ -n "${MONTRA:-}" ]; then bash tools/launch-montra.sh
elif [ -n "$COIN" ]; then bash tools/attach-existing-coin.sh
else
  cat <<WAIT

  The exchange, api.styxperps.online and the relayer are up; new positions stay paused.
  Launch \$STYX on Montra now, then run this same command again with COIN=<its address>.
WAIT
  exit 0
fi
echo "  the relayer learns the coin's contracts (a few seconds of downtime)"
bash tools/server-install.sh "$SERVER_IP"

say "6. the real site"
VITE_PREVIEW=0 VITE_API_URL=https://api.styxperps.online bash tools/deploy-site.sh

say "done"
EXCHANGE=$(node -p 'require("./deployments/99901.json").exchange')
cat <<NEXT
  Site:      https://styxperps.online
  Exchange:  https://elysium.kinetiq.xyz/address/$EXCHANGE
  Coin:      https://elysium.kinetiq.xyz/address/$(node -p 'require("./deployments/99901-coin.json").coin')

Left for you:
  1. Only if OWNER is not the deployer: from OWNER call acceptOwnership() on the exchange.
  2. In Alchemy, allow requests only from $SERVER_IP.
  3. Copy ~/keys/styx-elysium to an offline USB stick.
NEXT
