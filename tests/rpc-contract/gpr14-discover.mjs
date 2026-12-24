// A new process has no fixture seeds, keeper cursor or holder list.
import assert from "node:assert/strict";
import { getAddressDecoder } from "@solana/kit";
const [, , url, root] = process.argv;
assert(/^http:\/\/127\.0\.0\.1:\d+$/.test(url));
const response = await fetch(url, {
  method: "POST",
  headers: { "content-type": "application/json" },
  body: JSON.stringify({
    jsonrpc: "2.0",
    id: 1,
    method: "getAccountInfo",
    params: [root, { encoding: "base64", commitment: "confirmed" }],
  }),
});
const data = Buffer.from(
  (await response.json()).result.value.data[0],
  "base64",
);
assert.equal(data.readBigUInt64LE(), 140013n);
const pages = Array.from(
  { length: Number(data.readBigUInt64LE(56)) },
  (_, i) => ({
    i,
    key: getAddressDecoder().decode(data, 1920 + 48 * i),
    flag: data[1952 + 48 * i],
  }),
);
assert.equal(new Set(pages.map((p) => p.key)).size, pages.length);
console.log(JSON.stringify(pages.filter((p) => p.flag === 1)));
