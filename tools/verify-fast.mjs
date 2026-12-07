#!/usr/bin/env node
// Verifies the fast exchange's contracts on Etherscan. They are deployed from the reviewed artifacts in
// deployable/ (raw bytes, not forge's own build), so forge cannot verify them: this sends Etherscan the
// exact compiler input each was built from (deployable/.../<Name>.input.json) and the constructor
// arguments read from the deploy transaction (broadcast/DeployHybrid.s.sol/<chain>/run-latest.json).
//
//   ETHERSCAN_API_KEY=... node tools/verify-fast.mjs
//
// Contracts Etherscan already shows as verified are skipped. Sends no transaction.
import { readFileSync, existsSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { join } from "node:path";

const root = fileURLToPath(new URL("../", import.meta.url));
const key = process.env.ETHERSCAN_API_KEY;
if (!key) throw Error("Set ETHERSCAN_API_KEY");
const chain = Number(process.env.CHAIN_ID ?? 1);
const d = JSON.parse(readFileSync(join(root, `deployments/${chain}.json`), "utf8"));
if (d.executionMode !== "order-bound") { console.log("not a fast deployment: nothing to do"); process.exit(0); }
const runFile = join(root, `broadcast/DeployHybrid.s.sol/${chain}/run-latest.json`);
if (!existsSync(runFile)) throw Error(`missing ${runFile}`);
const created = new Map(JSON.parse(readFileSync(runFile, "utf8")).transactions
  .filter((t) => t.transactionType === "CREATE")
  .map((t) => [t.contractAddress.toLowerCase(), t.transaction.input ?? t.transaction.data]));

// deployment field -> [artifact folder, contract]
const targets = [
  ["oracle", "hybrid", "ExecutionOracle"], ["implementation", "hybrid", "FastExchange"],
  ["bootstrap", "hybrid", "ExchangeBootstrap"], ["emergencyImplementation", "hybrid", "EmergencyExchange"],
  ["upgradeController", "hybrid", "HybridUpgradeController"], ["exchange", "hybrid", "HybridExchangeProxy"],
  ["lens", "", "Lens"], ["gateway", "", "Gateway"], ["batcher", "", "Batcher"], ["deposits", "", "Deposits"],
];
// solc's full version names, as Etherscan wants them.
const SOLC = { "0.8.26": "v0.8.26+commit.8a97fa7a", "0.8.28": "v0.8.28+commit.7893614a", "0.8.30": "v0.8.30+commit.73712a01" };
const API = `https://api.etherscan.io/v2/api?chainid=${chain}`;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const get = async (params) => (await fetch(`${API}&${new URLSearchParams({ ...params, apikey: key })}`)).json();

let failed = 0;
for (const [field, dir, name] of targets) {
  const address = d[field];
  if (!address) continue;
  const base = join(root, "deployable", dir);
  const artifact = JSON.parse(readFileSync(join(base, `${name}.json`), "utf8"));
  const input = readFileSync(join(base, `${name}.input.json`), "utf8");
  const bytecode = (artifact.bytecode.object ?? artifact.bytecode).toLowerCase().replace(/^0x/, "");
  const tx = (created.get(address.toLowerCase()) ?? "").toLowerCase().replace(/^0x/, "");
  if (!tx.startsWith(bytecode)) { console.log(`skip  ${name} ${address}: deploy transaction not found or not these bytes`); failed++; continue; }
  const args = tx.slice(bytecode.length);
  const already = await get({ module: "contract", action: "getsourcecode", address });
  if (already.result?.[0]?.SourceCode) { console.log(`ok    ${name} ${address} (already verified)`); continue; }
  const compiler = SOLC[artifact.solc];
  if (!compiler) { console.log(`skip  ${name}: no full version name known for solc ${artifact.solc}`); failed++; continue; }
  const body = new URLSearchParams({
    apikey: key, module: "contract", action: "verifysourcecode", contractaddress: address,
    sourceCode: input, codeformat: "solidity-standard-json-input", contractname: artifact.contract,
    compilerversion: compiler, constructorArguements: args,
  });
  const sent = await (await fetch(API, { method: "POST", body })).json();
  if (sent.status !== "1") { console.log(`fail  ${name} ${address}: ${sent.result}`); failed++; continue; }
  let result = "";
  for (let i = 0; i < 20; i++) {
    await sleep(6000);
    result = (await get({ module: "contract", action: "checkverifystatus", guid: sent.result })).result ?? "";
    if (!/pending/i.test(result)) break;
  }
  const good = /pass|already verified/i.test(result);
  if (!good) failed++;
  console.log(`${good ? "ok   " : "fail "} ${name} ${address}: ${result}`);
}
// Tell Etherscan the exchange is a proxy, so its page shows FastExchange's functions.
if (d.exchange) {
  const r = await (await fetch(API, { method: "POST", body: new URLSearchParams({ apikey: key, module: "contract", action: "verifyproxycontract", address: d.exchange, expectedimplementation: d.implementation }) })).json();
  console.log(`proxy ${d.exchange}: ${r.result}`);
}
process.exit(failed ? 1 : 0);
