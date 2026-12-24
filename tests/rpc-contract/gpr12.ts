/** Disposable GPR12 bank only. No signer or indexer attests to completeness. */
import assert from "node:assert/strict";
import { getAddressDecoder, type Address, type Instruction } from "@solana/kit";
import { getV03MarginDecoder } from "@rivalt/sdk/v03-preparation";
import { FailedTransactionMetadata } from "litesvm";
import { forkFundingBank, signBankTransaction } from "./v03-funding-bank.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function discover(
  c: SettlementHarness,
  id: number,
  pages: Address[],
) {
  const keys: Address[] = [];
  const counts = [];
  const position = (m: Address) => c.k("iso", c.e(m), c.num(id), c.zero);
  for (const addr of pages) {
    const page = Buffer.from(await c.read(addr));
    const start = page.length - 201;
    assert.equal(page[start + 192], 0, "overflow requires a full search");
    let found = 0;
    for (let i = start; i < start + 192; i += 32) {
      const slot = page.subarray(i, i + 32);
      if (!slot.some((x) => x)) continue;
      const margin = getAddressDecoder().decode(slot);
      const root = getV03MarginDecoder(7).decode(await c.read(margin));
      const ip = await position(margin);
      keys.push(margin, ip, await c.rec(ip));
      if (root.id !== 33) {
        const sibling = await position(await c.root(root.owner, 33));
        keys.push(sibling);
        if (await c.h.read(sibling)) keys.push(await c.rec(sibling));
      }
      found++;
    }
    counts.push(found);
  }
  return { keys, counts, count: counts.reduce((a, b) => a + b, 0) };
}

export async function fork(c: SettlementHarness, ix: Instruction) {
  const all = [
    ...new Set([c.payer.address, ...ix.accounts!.map((a) => a.address)]),
  ];
  const batch = await c.main.rpc.call("getMultipleAccounts", [
    all,
    { encoding: "base64", commitment: "confirmed" },
  ]);
  const keys = all.filter(
    (_, i) => batch.value[i] && !batch.value[i].executable,
  );
  const accounts = keys.map((k) => batch.value[all.indexOf(k)]);
  const svm = forkFundingBank({ keys, accounts });
  const clock = svm.getClock();
  clock.slot = BigInt(batch.context.slot);
  clock.unixTimestamp = BigInt(
    await c.main.rpc.call("getBlockTime", [batch.context.slot]),
  );
  svm.setClock(clock);
  const financial = keys.filter((k) => k !== c.payer.address);
  const snapshot = () =>
    financial.map((k) => {
      const a = svm.getAccount(k);
      assert(a.exists);
      return Buffer.from(a.data);
    });
  const before = snapshot();
  const run = async (ixs: Instruction[]) =>
    svm.sendTransaction(
      (await signBankTransaction(svm, c.payer, ixs, [c.owner])).tx,
    );
  const rollback = await run([ix, ix]);
  assert(rollback instanceof FailedTransactionMetadata);
  assert(rollback.toString().includes("6034"), rollback.toString());
  assert.deepEqual(snapshot(), before);
  const result = await run([ix]);
  assert(!(result instanceof FailedTransactionMetadata), result.toString());
  const expected = snapshot();
  return async () => {
    const post = await c.main.rpc.call("getMultipleAccounts", [
      financial,
      { encoding: "base64", commitment: "confirmed" },
    ]);
    const actual = financial.map((_, i) =>
      Buffer.from(post.value[i].data[0], "base64"),
    );
    assert.deepEqual(actual, expected);
    return {
      accounts: financial.length,
      changed: expected.filter((b, i) => !b.equals(before[i])).length,
      rollback: 6034,
      cu: String(result.computeUnitsConsumed()),
    };
  };
}
