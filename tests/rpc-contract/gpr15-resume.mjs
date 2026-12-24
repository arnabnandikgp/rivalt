// Cold process. It has a saved original and public ledger reads, no owner or signer.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { getAddressDecoder } from "@solana/kit";
const [, , url, path, program] = process.argv;
assert(/^http:\/\/127\.0\.0\.1:\d+$/.test(url));
const original = JSON.parse(readFileSync(path, "utf8"));
const call = async (method, params = []) => {
  const reply = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method, params }),
  });
  const { result, error } = await reply.json();
  assert(!error);
  return result;
};
assert.equal(await call("getGenesisHash"), original.genesis);
const start = Date.now();
let landed;
do {
  const [s] = (
    await call("getSignatureStatuses", [
      [original.sig],
      { searchTransactionHistory: true },
    ])
  ).value;
  if (s?.confirmationStatus === "finalized") {
    assert.equal(s.err, null);
    landed = s.slot;
    break;
  }
  assert(Date.now() - start < 90000, "original unresolved");
  await new Promise((resolve) => setTimeout(resolve, 300));
} while (true);
const tx = await call("getTransaction", [
  original.sig,
  {
    encoding: "base64",
    maxSupportedTransactionVersion: 1,
    commitment: "finalized",
  },
]);
assert.equal(tx.version, 1);
assert.equal(tx.transaction[0], original.wire);
assert.equal(tx.slot, landed);
const conf = {
  commitment: "finalized",
  encoding: "base64",
  minContextSlot: landed,
};
function data(record) {
  assert.equal(record.owner, program);
  return Buffer.from(record.data[0], "base64");
}
const root = data(
  (await call("getAccountInfo", [original.market, conf])).value,
);
const at = (b, i) => Number(b.readBigUInt64LE(i));
assert.equal(at(root, 0), 140013);
const list = Array.from({ length: at(root, 56) }, (_, i) =>
  getAddressDecoder().decode(root, 1920 + i * 48),
);
assert.equal(new Set(list).size, list.length);
const todo = [];
for (let j = 0; j < list.length; j += 80) {
  const a = await call("getMultipleAccounts", [list.slice(j, j + 80), conf]);
  a.value.forEach((v, k) => {
    const b = data(v);
    assert.equal(at(b, 0), 140014);
    assert.equal(getAddressDecoder().decode(b, 8), original.market);
    assert.equal(at(b, 40), j + k);
    if (at(b, 64) < at(root, 608))
      todo.push([at(b, 64) + 1, j + k, at(b, 72), at(b, 48) / 4]);
  });
}
todo.sort(([e, i], [f, j]) => e - f || i - j);
console.log(JSON.stringify({ landed, todo }));
