/** Signed, synthetic recovery journals. No clearing or token writes. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { address, lamports, AccountRole, type Instruction } from "@solana/kit";
import { getCreateAccountInstruction } from "@solana-program/system";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import { fixtureKey } from "./harness.js";
import { signBankTransaction } from "./v03-funding-bank.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { createCounterpartyFixture } from "./v03-counterparty-rpc.js";

const U = 10n ** 12n;
const field = (d: Buffer, at: number) =>
  d.readBigUInt64LE(at) + (d.readBigInt64LE(at + 8) << 64n);
const values = (d: Buffer, at: number, n: number) =>
  Array.from({ length: n }, (_, i) => field(d, at + i * 16));
const hash = (d: Buffer) => createHash("sha256").update(d).digest("hex");
const book = (d: Buffer, n: number) =>
  Buffer.from(d.subarray(256 + 1024 * n, 1280 + 1024 * n));
const report = (d: Buffer) => ({
  header: Array.from(d.subarray(0, 4)),
  totals: values(d, 16, 9),
  effective: Array.from({ length: d[3] === 1 ? 4 : 7 }, (_, i) =>
    values(book(d, d[2]), 128 * i, 8),
  ),
  physical: hash(book(d, 0)),
  digest: hash(d),
});
type Send = Awaited<ReturnType<typeof createCounterpartyFixture>>["send"];

export async function journals(
  payer: SettlementHarness["payer"],
  input: number[],
  rpc?: { c: SettlementHarness; send: Send },
) {
  const programAddress = address(process.env.GPR17_ID!);
  const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgramFromFile(programAddress, "target/gpr17/gpr17_bank.so");
  svm.airdrop(payer.address, lamports(2_000_000_000n));
  const events: (ReturnType<typeof report> & {
    label: string;
    error: number | null;
    svmCU: number;
  })[] = [];
  for (const arm of [1, 2])
    for (const kind of ["cross", "second", "buffer"]) {
      const actor = await fixtureKey("gpr17-" + arm + kind);
      const create = getCreateAccountInstruction({
        payer,
        newAccount: actor,
        lamports: lamports(40_000_000n),
        space: 4096n,
        programAddress,
      });
      const ix = (op: number, params = [0, 0, 0, 0]): Instruction => ({
        programAddress,
        accounts: [
          { address: actor.address, role: AccountRole.WRITABLE_SIGNER },
        ],
        data: Uint8Array.of(op, arm, ...params),
      });
      const data = () => {
        const acc = svm.getAccount(actor.address);
        assert(acc.exists);
        return Buffer.from(acc.data);
      };
      const run = async (tag: string, list: Instruction[], error?: number) => {
        const label = "journal " + (arm === 1 ? "P " : "G ") + kind + " " + tag;
        const { tx } = await signBankTransaction(svm, payer, list, [actor]);
        const before = error ? data() : undefined;
        const receipt = svm.sendTransaction(tx);
        assert.equal(
          receipt instanceof FailedTransactionMetadata,
          !!error,
          label + " " + receipt.toString(),
        );
        const after = data();
        if (before) assert.deepEqual(after, before);
        if (rpc) {
          await rpc.send(label, list, [actor], error);
          assert.deepEqual(Buffer.from(await rpc.c.read(actor.address)), after);
        }
        events.push({
          label,
          error: error ?? null,
          svmCU: Number(
            receipt instanceof FailedTransactionMetadata
              ? receipt.meta().computeUnitsConsumed()
              : receipt.computeUnitsConsumed(),
          ),
          ...report(after),
        });
        return after;
      };
      await run("allocate", [create]);
      const step =
        kind === "second"
          ? ix(2)
          : ix(1, kind === "buffer" ? [33, ...input.slice(1)] : input);
      if (kind === "cross")
        await run("no capacity", [ix(1, [...input.slice(0, 3), 0])], 17003);
      await run("atomic retry", [step, step], 17002);
      const initial = await run("commit", [step]);
      let current = initial;
      if (kind === "second") {
        assert.equal(field(book(initial, initial[2]), 2 * 128 + 64), 18n * U);
        current = await run("overlap", [ix(3)]);
        assert.deepEqual(values(current, 16, 3), [36n * U, 34n * U, 1n]);
        assert.equal(field(book(current, current[2]), 2 * 128 + 64), 16n * U);
        if (arm === 2) {
          assert.deepEqual(book(current, 0), book(initial, 0));
          assert.equal(field(book(current, 0), 2 * 128 + 64), 0n);
          assert.equal(field(book(current, 1), 2 * 128 + 64), 18n * U);
        }
      } else {
        assert.deepEqual(values(initial, 16, 3), [40n * U, 30n * U, 0n]);
        assert.equal(field(book(initial, initial[2]), 2 * 128 + 64), 15n * U);
        assert.equal(field(initial, 128), kind === "cross" ? U : 0n);
      }
      if (arm === 2) {
        const applied = await run("apply", [ix(4)]);
        assert.deepEqual(book(applied, 0), book(current, current[2]));
        await run("no repeat", [ix(4)], 17002);
      }
    }
  return events;
}

if (process.argv[1]?.endsWith("/gpr17-journal.ts")) {
  const results = await journals(
    await fixtureKey("gpr17-payer"),
    [30, 71, 10, 1],
  );
  console.log("signed LiteSVM journal transactions", results.length);
}
