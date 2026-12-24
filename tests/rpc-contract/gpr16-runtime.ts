import assert from "node:assert/strict";
import { appendFileSync, readFileSync, writeFileSync } from "node:fs";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import { FailedTransactionMetadata } from "litesvm";
import { forkFundingBank, signBankTransaction } from "./v03-funding-bank.js";
import {
  readFinalizedBlock,
  validateBlockChain,
  type FinalizedBlock,
} from "../../packages/indexer/src/finalized-block.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

// Snapshot both cuts independently before the real send. Check all data accounts after landing.
export async function forkCut(
  c: SettlementHarness,
  ix: Instruction,
  missing: Instruction,
) {
  const keys = [
    ...new Set([c.payer.address, ...ix.accounts!.map((a) => a.address)]),
  ];
  const result = await c.main.rpc.call("getMultipleAccounts", [
    keys,
    { commitment: "confirmed", encoding: "base64" },
  ]);
  assert(result.value.every(Boolean));
  const svm = forkFundingBank({ keys, accounts: result.value });
  const clock = svm.getClock();
  clock.slot = BigInt(result.context.slot);
  clock.unixTimestamp = (
    await c.read("SysvarC1ock11111111111111111111111111111111" as Address)
  ).readBigInt64LE(32);
  svm.setClock(clock);
  const writable = ix
    .accounts!.filter((a) => a.role === AccountRole.WRITABLE)
    .map((a) => a.address);
  const data = (key: Address) => {
    const x = svm.getAccount(key);
    assert(x.exists);
    return Buffer.from(x.data);
  };
  const before = writable.map(data);
  const execute = async (ixs: Instruction[]) => {
    const { tx } = await signBankTransaction(svm, c.payer, ixs);
    return svm.sendTransaction(tx);
  };
  for (const list of [[missing], [ix, ix]]) {
    const rejected = await execute(list);
    assert(rejected instanceof FailedTransactionMetadata);
    assert.deepEqual(writable.map(data), before);
  }
  const receipt = await execute([ix]);
  assert(!(receipt instanceof FailedTransactionMetadata), receipt.toString());
  return async () => {
    assert.deepEqual(
      writable.map(data),
      await Promise.all(writable.map(c.read)),
    );
    return {
      cu: Number(receipt.computeUnitsConsumed()),
      writable: writable.length,
      refusals: 2,
    };
  };
}

const chain: FinalizedBlock[] = [];
export async function saveRange(c: SettlementHarness, through?: number) {
  const rpc = c.main.rpc;
  const start = JSON.parse(
    readFileSync(c.dir + "/transaction-0.json", "utf8"),
  ).slot;
  const from = chain.length ? chain[chain.length - 1].slot + 1 : start;
  const last =
    through ?? Number(await rpc.call("getSlot", [{ commitment: "finalized" }]));
  const file = c.dir + "/blocks.jsonl";
  if (!chain.length) writeFileSync(file, "", { flag: "wx" });
  const slots: number[] = await rpc.call("getBlocks", [
    from,
    last,
    { commitment: "finalized" },
  ]);
  for (let i = 0; i < slots.length; i += 12) {
    const group = await Promise.all(
      slots.slice(i, i + 12).map((s) => readFinalizedBlock(rpc, s, 1)),
    );
    for (const b of group) {
      appendFileSync(file, JSON.stringify(b) + "\n");
      chain.push(b);
    }
  }
}

export async function saveChain(c: SettlementHarness) {
  const rpc = c.main.rpc;
  const slot = (i: number) =>
    JSON.parse(readFileSync(c.dir + "/transaction-" + i + ".json", "utf8"))
      .slot;
  const first = slot(0),
    last = slot(c.main.checks.length - 1);
  await saveRange(c, last);
  const start = {
    slot: chain[0].parentSlot,
    blockhash: chain[0].previousBlockhash,
  };
  const end = chain[chain.length - 1];
  assert.equal(chain[0].slot, first);
  assert.equal(end.slot, last);
  validateBlockChain(chain, start, end);
  const found = new Set(chain.flatMap((b) => b.signatures));
  assert(c.main.checks.every((x) => found.has(String(x.signature))));
  return {
    genesis: await rpc.call("getGenesisHash", []),
    schema: 7,
    start,
    blocks: chain.length,
  };
}
