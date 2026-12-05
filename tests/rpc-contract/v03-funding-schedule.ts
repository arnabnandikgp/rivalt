import { fundLocalWallet } from "./local-sol.js";
/** L13 phase smoke. One LiteSVM bank, a logical hour, and only empty initial market state.
 * Every subsequent oracle update, sample and epoch finalization executes the signed program. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import { performance } from "node:perf_hooks";
import {
  lamports,
  type Address,
  type Instruction,
  type ReadonlyUint8Array,
} from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import * as v from "@rivalt/sdk/v03";
import * as o from "@rivalt/sdk/v03-test-oracle";
import { getMarketRiskEntryDecoder } from "../../packages/sdk/src/generatedV03Cross/index.js";
import { scheduleFixture } from "./v03-funding-schedule-fixture.js";
import { signBankTransaction } from "./v03-funding-bank.js";
import {
  assertInstructionError,
  svmInstructionError,
} from "./instruction-errors.js";

const program = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  oracleProgram = o.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS;
const start = 3600n;
const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
svm.addProgramFromFile(program, process.env.RIVALT_V03_ELF!);
svm.addProgramFromFile(oracleProgram, process.env.RIVALT_V03_ORACLE_ELF!);
function put(
  key: Address,
  bytes: ReadonlyUint8Array,
  owner: Address = program,
) {
  svm.setAccount({
    address: key,
    programAddress: owner,
    executable: false,
    data: Buffer.from(bytes),
    space: BigInt(bytes.length),
    lamports: lamports(
      svm.minimumBalanceForRentExemption(BigInt(bytes.length)),
    ),
  });
}
function data(key: Address) {
  const a = svm.getAccount(key);
  assert(a.exists);
  return a.data;
}
const bounds = process.argv.includes("--report-bounds");
const { payer, reporter, oracle, markets } = await scheduleFixture(start, put, bounds ? 4 : 100);
const count = markets.length;
fundLocalWallet(svm, payer.address, lamports(2_000_000_000n));
const costs = new Map<
  string,
  {
    count: number;
    maxCu: number;
    maxBytes: number;
    maxAccounts: number;
    maxWritable: number;
  }
>();
async function send(
  kind: string,
  ix: Instruction,
  signers: Keypair[] = [],
  failure?: number,
) {
  const { tx, wire, signed } = await signBankTransaction(
    svm,
    payer,
    [ix],
    signers,
  );
  const result = svm.sendTransaction(tx);
  if (failure !== undefined) {
    assert(result instanceof FailedTransactionMetadata, kind);
    assertInstructionError(svmInstructionError(result), failure, kind);
    return;
  }
  assert(
    !(result instanceof FailedTransactionMetadata),
    kind + " " + result.toString(),
  );
  const msg = signed.transaction.message;
  const n = msg.staticAccountKeys.length,
    writable =
      n -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts;
  const old = costs.get(kind) ?? {
    count: 0,
    maxCu: 0,
    maxBytes: 0,
    maxAccounts: 0,
    maxWritable: 0,
  };
  old.count++;
  old.maxCu = Math.max(old.maxCu, Number(result.computeUnitsConsumed()));
  old.maxBytes = Math.max(old.maxBytes, wire.length);
  old.maxAccounts = Math.max(old.maxAccounts, n);
  old.maxWritable = Math.max(old.maxWritable, writable);
  costs.set(kind, old);
  return result;
}
const clock = svm.getClock();
function move(seconds: number) {
  clock.unixTimestamp = start + BigInt(seconds);
  clock.slot = 10000n + BigInt(seconds) * 2n;
  svm.setClock(clock);
}
const elapsed = performance.now(),
  cpuStart = process.cpuUsage();
let largestRoundMs = 0;
for (let round = 0; round < 120; round++) {
  move(round * 30);
  const roundStart = performance.now();
  for (const m of markets) {
    if (round % 4 === 0) {
      await send(
        "publish",
        o.getPublishInstruction({
          authority: oracle,
          feed: m.feed,
          expected: BigInt(round / 4),
          price: 100_000_000n,
          confidence: 0n,
        }),
        [oracle],
      );
      await send("refresh", v.getRefreshFundingMarkInstruction(m));
    }
    if (m.id === count - 1 && round >= 60) continue; // Deliberately miss half of one market's observations.
    const quote = bounds
      ? [[250n,250n], [150n,150n], [200n,200n], [250n,250n]][m.id]
      : (m.id % 2 === 0 ? [204n, 206n] : [194n, 196n]);
    const report = {
      ...m,
      reporter,
      epoch: 0n,
      sequence: BigInt(round),
      observedSlot: clock.slot,
      observedTime: clock.unixTimestamp,
      oracleSequence: BigInt(Math.floor(round / 4) + 1),
      oracleSource: m.feed,
      universeRevision: 1n,
      impactAtoms: 150n,
      lots: 2n,
      bidDepth: 2n,
      askDepth: 2n,
      bidGross: quote[0],
      askGross: quote[1],
      routeDigest: createHash("sha256")
        .update(m.market + "/" + round)
        .digest(),
    };
    const ix = v.getSamplePremiumInstruction(report);
    if (bounds && round === 0 && m.id === 0) {
      const before = Buffer.from(data(m.accumulator));
      const authenticated = Buffer.from(data(m.risk));
      await send("exceeds configured deviation", v.getSamplePremiumInstruction({
        ...report, bidGross: 251n, askGross: 251n,
      }), [reporter], 6029);
      assert.deepEqual(Buffer.from(data(m.accumulator)), before);
      assert.deepEqual(Buffer.from(data(m.risk)), authenticated);
    }
    const beforeMark = bounds ? Buffer.from(data(m.risk)) : undefined;
    await send("sample", ix, [reporter]);
    if (beforeMark) assert.deepEqual(Buffer.from(data(m.risk)), beforeMark);
    if (m.id === 0 && round === 0) {
      const before = Buffer.from(data(m.accumulator));
      await send("duplicate", ix, [reporter], 6031);
      assert.deepEqual(Buffer.from(data(m.accumulator)), before);
    }
  }
  largestRoundMs = Math.max(largestRoundMs, performance.now() - roundStart);
}
move(3600);
const finalIndices: string[] = [];
for (const m of markets) {
  const acc = v.getFundingAccumulatorDecoder().decode(data(m.accumulator));
  const missing = m.id === count - 1;
  assert.equal(acc.sequence, missing ? 60n : 120n);
  assert.equal(acc.coverage, missing ? 1770 : 3570);
  const ix = v.getFinalizeFundingInstruction({ ...m, epoch: 0n });
  if (missing) {
    await send("early sparse finalize", ix, [], 6032);
    assert.equal(
      getMarketRiskEntryDecoder().decode(data(m.risk)).fundingEpoch,
      0n,
    );
    move(3720);
  }
  const finalized = await send("finalize", ix);
  assert(finalized);
  const emitted = finalized
    .logs()
    .filter((l) => l.startsWith("Program data: "))
    .map((l) => Buffer.from(l.slice(14), "base64"))
    .filter((raw) =>
      raw
        .subarray(0, 8)
        .equals(Buffer.from(v.FUNDING_FINALIZED_EVENT_DISCRIMINATOR)),
    );
  assert.equal(emitted.length, 1);
  const outcome = v.getFundingFinalizedEventDecoder().decode(emitted[0]);
  assert.equal(outcome.market, m.id);
  assert.equal(outcome.coverage, missing ? 1830 : 3600);
  assert.equal(outcome.reason, missing ? 1 : 0);
  const risk = getMarketRiskEntryDecoder().decode(data(m.risk));
  assert.equal(risk.price, 100_000_000n);
  finalIndices.push(String(risk.fundingIndex));
  assert.equal(risk.fundingEpoch, 1n);
  assert.equal(risk.nextFundingTime, start + 7200n);
  assert.equal(
    risk.fundingIndex,
    bounds ? [1_000_000_000_000n, -1_000_000_000_000n, 0n, 0n][m.id]
      : missing ? 0n : (m.id % 2 === 0 ? 1n : -1n) * 250_000_000_000n,
  );
  assert.equal(
    v.getFundingAccumulatorDecoder().decode(data(m.accumulator)).sequence,
    0n,
  );
}
const report = {
  runtime: "serial LiteSVM",
  ...(bounds ? { finalIndices, maxDeviationBps: 2500, hourlyCapBps: 100 } : {}),
  markets: count,
  intervalSeconds: 30,
  logicalSeconds: 3600,
  intentionallyMissed: 60,
  coveredSeconds: 3600,
  sparseCoveredSeconds: 1830,
  largestRoundMs,
  wallMs: performance.now() - elapsed,
  cpuMicros: process.cpuUsage(cpuStart),
  instructions: Object.fromEntries(costs),
};
writeFileSync(
  process.env.RIVALT_RUN_DIR! + (bounds ? "/funding-report-bounds.json" : "/funding-schedule.json"),
  JSON.stringify(report, null, 2),
);
console.log(JSON.stringify(report));
