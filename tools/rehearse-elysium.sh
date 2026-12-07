#!/usr/bin/env bash
# The whole launch on a private copy of Elysium: nothing reaches the real chain, nothing costs money.
#
#   bash tools/rehearse-elysium.sh
#
# Starts anvil forked from Elysium, makes throwaway keys, then runs tools/deploy-elysium.sh,
# tools/launch-montra.sh (the real Montra factory, on the copy) and a 2 HYPE deposit through
# HypeDeposit. Real deployment records are moved aside first and put back afterwards.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
PORT=${PORT:-8546}
export RPC_URL=http://127.0.0.1:$PORT KEYS=$(mktemp -d) YES=1
SAVED=$(mktemp -d); mv deployments/99901*.json "$SAVED"/ 2> /dev/null || true
anvil --fork-url "${FORK_URL:-https://rpc.elysium.kinetiq.xyz}" --port "$PORT" --silent & ANVIL=$!
cleanup() { kill "$ANVIL" 2> /dev/null || true; rm -f deployments/99901*.json; mv "$SAVED"/* deployments/ 2> /dev/null || true; rm -rf "$KEYS" "$SAVED"; }
trap cleanup EXIT
for _ in $(seq 1 30); do cast chain-id --rpc-url "$RPC_URL" > /dev/null 2>&1 && break; sleep 1; done
bash tools/make-keys.sh > /dev/null
cast rpc anvil_setBalance "$(cast wallet address --private-key "$(cat "$KEYS/deployer.key")")" 0x56BC75E2D63100000 --rpc-url "$RPC_URL" > /dev/null
OWNER=0x00000000000000000000000000000000000Ab0B1
OWNER=$OWNER bash tools/deploy-elysium.sh
if [ -n "${EXTERNAL_COIN:-}" ]; then
  # Someone else launches $STYX on Montra from their own wallet; the exchange then attaches it.
  OUTSIDER=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d  # anvil's second test key
  cast rpc anvil_setBalance "$(cast wallet address --private-key "$OUTSIDER")" 0x56BC75E2D63100000 --rpc-url "$RPC_URL" > /dev/null
  FIRST_BUY=0 COIN_LOGO=https://example.invalid/styx.png forge script script/LaunchMontra.s.sol --rpc-url "$RPC_URL" --private-key "$OUTSIDER" --broadcast > /tmp/styx-outsider.log 2>&1 \
    || { tail -20 /tmp/styx-outsider.log; exit 1; }
  COIN=$(node -p 'require("./deployments/99901-launch.json").coin'); rm -f deployments/99901-launch.json
  echo "== launched by someone else: $COIN"
  OWNER=$OWNER COIN=$COIN bash tools/attach-existing-coin.sh
else
  OWNER=$OWNER COIN_LOGO=https://example.invalid/styx.png FIRST_BUY_HYPE=${FIRST_BUY_HYPE:-10.8} bash tools/launch-montra.sh
fi
EX=$(node -p 'require("./deployments/99901.json").exchange'); HD=$(node -p 'require("./deployments/99901-hype.json").hypeDeposit')
TRADER=0x000000000000000000000000000000000000bEEF
cast rpc anvil_setBalance $TRADER 0x8AC7230489E80000 --rpc-url "$RPC_URL" > /dev/null
cast rpc anvil_impersonateAccount $TRADER --rpc-url "$RPC_URL" > /dev/null
DL=$(( $(cast block --rpc-url "$RPC_URL" -f timestamp) + 300 ))
cast send "$HD" 'deposit(uint24,int24,uint256,uint256)' 3000 60 1000000 $DL --value 2ether --from $TRADER --unlocked --rpc-url "$RPC_URL" > /dev/null
printf '\n== 2 HYPE deposited: %s USDC on the exchange\n== rehearsal passed\n' "$(cast call "$EX" 'balances(address)(uint256)' $TRADER --rpc-url "$RPC_URL" | awk '{printf "%.2f", $1/1e6}')"
