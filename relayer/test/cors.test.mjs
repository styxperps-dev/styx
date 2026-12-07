import test from "node:test";
import assert from "node:assert/strict";
import { corsFor } from "../src/server.mjs";
test("both Styx domains get one valid CORS origin, with cache variation", () => {
  const allowed = "https://styxperps.online, https://www.styxperps.online";
  for (const origin of allowed.split(", ")) assert.deepEqual(corsFor(allowed, origin), { vary: "Origin", "access-control-allow-origin": origin });
  for (const origin of [undefined, "null", "https://styxperps.online.evil.test", "http://styxperps.online", "https://evil.test"]) assert.deepEqual(corsFor(allowed, origin), { vary: "Origin" });
});
test("single-origin and public CORS configurations remain supported", () => {
  assert.equal(corsFor("https://styxperps.online", "https://styxperps.online")["access-control-allow-origin"], "https://styxperps.online");
  assert.deepEqual(corsFor("*", "https://any.test"), { "access-control-allow-origin": "*" });
});
