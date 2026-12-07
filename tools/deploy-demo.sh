#!/usr/bin/env bash
# Puts the demo on the real address: styxperps.online in preview mode, with play money ($10,000 kept
# in the visitor's browser), live Hyperliquid prices and no relayer or contracts behind it.
# Later `npm run deploy:site` (after the exchange is deployed) replaces it with the real exchange.
#
#   bash tools/deploy-demo.sh
#
# Needs Node 22 or newer and a Cloudflare login on this Mac (the script asks for one if missing).
set -euo pipefail
cd "$(dirname "$0")/.."

major=$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)
[ "$major" -ge 22 ] || { echo "Node 22 or newer is needed (you have $(node -v 2>/dev/null || echo none)): https://nodejs.org" >&2; exit 1; }

if [ ! -d web/node_modules/vite ]; then
  echo "== installing the site's packages (once, about a minute)"
  npm --prefix web ci --no-audit --no-fund
fi

echo "== Cloudflare login"
if ! npx --yes wrangler@4 whoami 2>/dev/null | grep -qiE 'associated with the email|account id|logged in'; then
  echo "  a browser window opens: press Allow"
  npx --yes wrangler@4 login
fi

echo "== building the demo and publishing it to styxperps.online"
VITE_PREVIEW=1 VITE_API_URL= bash tools/deploy-site.sh

echo
echo "Done. Open https://styxperps.online (a fresh domain can take a few minutes to answer everywhere)."
