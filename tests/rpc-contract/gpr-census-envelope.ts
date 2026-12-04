/** Signed inline-account packet probe for frozen census reads. The one-lamport
 * transfer measures the envelope. No clearing instruction runs in this probe. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { AccountRole, getTransactionDecoder, lamports } from "@solana/kit";
import { getTransferSolInstruction } from "@solana-program/system";
import { Keypair } from "@solana/web3.js";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import { signCanonicalInstructions } from "@rivalt/sdk";

const key = (name: string) => Keypair.fromSeed(
  createHash("sha256").update("rivalt/gpr/local/envelope/" + name).digest(),
);
const payer = await key("payer");
const cursor = await key("cursor");
const inputs = await Promise.all(Array.from({ length: 68 }, (_, i) => key(String(i))));
const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
svm.airdrop(payer.address, lamports(50_000_000n));
for (const actor of [cursor, ...inputs]) {
  svm.airdrop(actor.address, lamports(1_000_000n));
}
const transfer = getTransferSolInstruction({ source: payer, destination: cursor.address, amount: 1n });
const rows = [];
for (const count of [1, 4, 8, 12, 16, 20, 24, 25, 26, 28, 32, 48, 56, 57, 58, 59, 60, 64]) {
  // Four fixed read-only accounts represent market, authenticated inputs, page
  // and registry head. The transfer recipient stands in for the writable cursor.
  const instruction = {
    ...transfer,
    accounts: [
      ...transfer.accounts!,
      ...inputs.slice(0, count + 4).map(({ address }) => ({ address, role: AccountRole.READONLY })),
    ],
  };
  svm.expireBlockhash();
  const { transaction, v0Bytes, wireBytes } = await signCanonicalInstructions(
    {
      async getLatestBlockhash() {
        return { blockhash: svm.latestBlockhash(), lastValidBlockHeight: 1_000_000n };
      },
    },
    payer,
    [instruction],
    { computeUnitLimit: 100_000, loadedAccountsDataSizeLimit: 8 * 1024 * 1024 },
  );
  const keys = transaction.message.staticAccountKeys;
  const result = svm.sendTransaction(getTransactionDecoder().decode(transaction.serialize()));
  const failed = result instanceof FailedTransactionMetadata;
  if (failed) assert.equal(result.err(), 13, "expected LiteSVM SanitizeFailure");
  rows.push({
    rowAccounts: count, v0Bytes, signedBytes: wireBytes, version: transaction.version,
    staticAccounts: keys.length,
    writable: keys.filter((_, i) => transaction.message.isAccountWritable(i)).length,
    outcome: failed ? "SanitizeFailure" : "signed carrier executed",
  });
}
assert(rows.some(r => r.version === 0 && r.outcome === "signed carrier executed"));
assert(rows.some(r => r.version === 1 && r.outcome === "signed carrier executed"));
assert(rows.some(r => r.outcome === "SanitizeFailure"));
console.log(JSON.stringify({
  runtime: "LiteSVM 1.6.1, signature and blockhash checks", addressing: "inline, no ALT",
  instruction: "one-lamport system transfer with four fixed read-only witnesses and variable read-only row accounts",
  rows,
}, null, 2));
