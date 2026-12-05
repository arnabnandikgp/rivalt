import { fundLocalWallet } from "./local-sol.js";
/** Measure the signed packet and declared writable cost of candidate destinations
 * on a system transfer. No route instruction or scheduler is modeled here.
 */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { AccountRole, getTransactionDecoder, lamports } from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { getTransferSolInstruction } from "@solana-program/system";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import { signCanonicalInstructions } from "@rivalt/sdk";
import {
  prepareIsolatedPages,
  riskPageAddress,
  type IsolatedBounds,
} from "@rivalt/sdk/v03-preparation";

const actor = (id: string) =>
  Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/page-probe/" + id)
      .digest(),
  );
const payer = await actor("payer"),
  recipient = await actor("recipient");
const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
fundLocalWallet(svm, payer.address, lamports(50_000_000n));
fundLocalWallet(svm, recipient.address, lamports(1_000_000n));
const sample = (
  shard: number,
  delta: readonly [bigint, bigint],
): IsolatedBounds => ({
  market: 0,
  shard,
  width: 25_000n,
  delta,
  price: [1_000_000n, 1_000_000n],
  funding: [0n, 0n],
  feeCeiling: 0n,
  position: {
    q: 0n,
    basis: 0n,
    checkpoint: 0n,
    trading: 0n,
    funding: 0n,
    cash: 1n,
  },
});
const trader = sample(0, [2n, 2n]);
const cases: [string, IsolatedBounds[]][] = [
  ["carrier", []],
  [
    "explicit two makers",
    [trader, sample(1, [-1n, -1n]), sample(2, [-1n, -1n])],
  ],
  [
    "two candidates dispersed",
    [trader, ...[1, 2].map((shard) => sample(shard, [-2n, 0n]))],
  ],
  [
    "three candidates clustered",
    [trader, ...[0, 0, 0].map((shard) => sample(shard, [-2n, 0n]))],
  ],
  [
    "three candidates dispersed",
    [trader, ...[1, 2, 3].map((shard) => sample(shard, [-2n, 0n]))],
  ],
];
const rows = [];
for (const [name, participants] of cases) {
  const plan = prepareIsolatedPages(participants, 64);
  assert(plan.kind === "prepared");
  const addresses = await Promise.all(plan.pages.map(riskPageAddress));
  assert.equal(new Set(addresses).size, addresses.length);
  const transfer = getTransferSolInstruction({
    source: payer,
    destination: recipient.address,
    amount: 1n,
  });
  const instruction = {
    ...transfer,
    accounts: [
      ...transfer.accounts!,
      ...addresses.map((address) => ({ address, role: AccountRole.WRITABLE })),
    ],
  };
  svm.expireBlockhash();
  const { transaction, wireBytes } = await signCanonicalInstructions(
    {
      async getLatestBlockhash() {
        return {
          blockhash: svm.latestBlockhash(),
          lastValidBlockHeight: 1_000_000n,
        };
      },
    },
    payer,
    [instruction],
    { computeUnitLimit: 100_000, loadedAccountsDataSizeLimit: 8 * 1024 * 1024 },
  );
  const outcome = svm.sendTransaction(
    getTransactionDecoder().decode(transaction.serialize()),
  );
  assert(!(outcome instanceof FailedTransactionMetadata));
  const keys = transaction.message.staticAccountKeys;
  rows.push({
    name,
    pages: addresses.length,
    signedBytes: wireBytes,
    accounts: keys.length,
    writable: keys.filter((_, i) => transaction.message.isAccountWritable(i))
      .length,
    systemTransferCU: Number(outcome.computeUnitsConsumed()),
  });
}
assert.deepEqual(
  rows.map((row) => row.pages),
  [0, 3, 5, 3, 7],
);
console.log(JSON.stringify(rows, null, 2));
