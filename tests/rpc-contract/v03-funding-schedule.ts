/** L13 phase smoke. One LiteSVM bank, a logical hour, and only empty initial market state.
 * Every subsequent oracle update, sample and epoch finalization executes the signed program. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import { performance } from "node:perf_hooks";
import {
  getAddressEncoder,
  getProgramDerivedAddress,
  getU16Encoder,
  getU32Encoder,
  lamports,
  type Address,
  type Instruction,
  type ReadonlyUint8Array,
} from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import * as v from "@rivalt/sdk/v03";
import * as o from "@rivalt/sdk/v03-test-oracle";
import {
  getMarketRiskEntryEncoder,
  getMarketRiskEntryDecoder,
} from "../../packages/sdk/src/generatedV03Cross/index.js";
import { fixtureKey } from "./harness.js";
import { signBankTransaction } from "./v03-funding-bank.js";
import {
  assertInstructionError,
  svmInstructionError,
} from "./instruction-errors.js";

const program = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  oracleProgram = o.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS;
const payer = await fixtureKey("funding-schedule-payer"),
  reporter = await fixtureKey("funding-schedule-reporter"),
  oracle = await fixtureKey("funding-schedule-oracle");
const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
svm.addProgramFromFile(program, process.env.RIVALT_V03_ELF!);
svm.addProgramFromFile(oracleProgram, process.env.RIVALT_V03_ORACLE_ELF!);
svm.airdrop(payer.address, lamports(2_000_000_000n));
const start = 3600n,
  version = 6,
  count = 100,
  zero = getU16Encoder().encode(0);
const pda = (
  ...seeds: Parameters<typeof getProgramDerivedAddress>[0]["seeds"]
) => getProgramDerivedAddress({ programAddress: program, seeds });
const [domain, db] = await pda("domain", zero);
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
put(
  domain,
  v
    .getDomainEncoder()
    .encode({
      version,
      bump: db,
      id: 0,
      mint: payer.address,
      vault: payer.address,
      vaultBump: 0,
      signerBump: 0,
      nextMarket: count,
    }),
);
async function emptyMarket(id: number) {
  const mid = getU32Encoder().encode(id),
    enc = getAddressEncoder();
  const [
    [market, mb],
    [marketState, sb],
    [risk, rb],
    [funding, fb],
    [accumulator, ab],
    [role, kb],
    [feed, ob],
  ] = await Promise.all([
    pda("market", mid),
    pda("mstate", mid),
    pda("risk_snap", zero, mid),
    pda("fund", mid),
    pda("fund_acc", mid),
    pda("role", zero, mid, Uint8Array.of(1), enc.encode(reporter.address)),
    getProgramDerivedAddress({
      programAddress: oracleProgram,
      seeds: ["mark", enc.encode(oracle.address), mid],
    }),
  ]);
  put(
    market,
    v
      .getMarketEncoder()
      .encode({
        version,
        bump: mb,
        domain,
        id,
        crossEligible: 1,
        riskFeed: feed,
        initialBps: 1000,
        maintenanceBps: 500,
      }),
  );
  put(
    marketState,
    v
      .getMarketStateEncoder()
      .encode({ version, bump: sb, market, revision: 1, status: 2 }),
  );
  put(
    risk,
    getMarketRiskEntryEncoder().encode({
      version,
      bump: rb,
      profile: 2,
      domain,
      market,
      marketId: id,
      source: feed,
      sourceSequence: 0,
      publishSlot: 0,
      publishTime: 0,
      price: 0,
      confidence: 0,
      confidenceBps: 100,
      configRevision: 1,
      initialBps: 1000,
      maintenanceBps: 500,
      fundingIndex: 0,
      fundingEpoch: 0,
      nextFundingTime: start + 3600n,
      settlementStatus: 0,
      riskPolicyVersion: 1,
      defaultEpoch: 0,
      sequence: 0,
      crossHolds: 0,
      isolatedDefault: false,
    }),
  );
  put(
    role,
    v
      .getRoleEncoder()
      .encode({
        version,
        bump: kb,
        domain,
        key: reporter.address,
        market: id,
        tag: 1,
        expiry: start + 8000n,
        enabled: 1,
      }),
  );
  put(
    funding,
    v
      .getMarketFundingEncoder()
      .encode({
        version,
        bump: fb,
        market,
        compressed: false,
        impactAtoms: 150,
        hourlyCapBps: 100,
        maxDeviationBps: 2500,
        universeRevision: 1,
        makers: [1],
        boundaryPrice: 0,
        boundaryPublished: 0,
        boundaryAccepted: 0,
        boundarySource: feed,
        boundarySequence: 0,
        latestAccepted: 0,
        latestAcceptedSlot: 0,
      }),
  );
  put(
    accumulator,
    v
      .getFundingAccumulatorEncoder()
      .encode({
        version,
        bump: ab,
        market,
        epoch: 0,
        sequence: 0,
        acceptedAt: 0,
        lastRate: 0,
        integral: 0,
        coverage: 0,
        observedSlot: 0,
        observedTime: 0,
        lastDigest: new Uint8Array(32),
      }),
  );
  put(
    feed,
    o
      .getLocalMarkEncoder()
      .encode({
        version: 1,
        bump: ob,
        authority: oracle.address,
        market: id,
        sequence: 0,
        price: 0,
        confidence: 0,
        slot: 0,
        time: 0,
      }),
    oracleProgram,
  );
  return {
    id,
    domain,
    market,
    marketState,
    risk,
    funding,
    accumulator,
    role,
    feed,
  };
}
const markets = await Promise.all(
  Array.from({ length: count }, (_, i) => emptyMarket(i)),
);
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
    const quote = m.id % 2 === 0 ? [204n, 206n] : [194n, 196n]; // +/-2% premium, 1/8 per hour -> +/-0.25 atom.
    const ix = v.getSamplePremiumInstruction({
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
    });
    await send("sample", ix, [reporter]);
    if (m.id === 0 && round === 0) {
      const before = Buffer.from(data(m.accumulator));
      await send("duplicate", ix, [reporter], 6031);
      assert.deepEqual(Buffer.from(data(m.accumulator)), before);
    }
  }
  largestRoundMs = Math.max(largestRoundMs, performance.now() - roundStart);
}
move(3600);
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
  const emitted = finalized.logs().filter((l) => l.startsWith("Program data: "))
    .map((l) => Buffer.from(l.slice(14), "base64"))
    .filter((raw) => raw.subarray(0, 8).equals(Buffer.from(v.FUNDING_FINALIZED_EVENT_DISCRIMINATOR)));
  assert.equal(emitted.length, 1);
  const outcome = v.getFundingFinalizedEventDecoder().decode(emitted[0]);
  assert.equal(outcome.market, m.id);
  assert.equal(outcome.coverage, missing ? 1830 : 3600);
  assert.equal(outcome.reason, missing ? 1 : 0);
  const risk = getMarketRiskEntryDecoder().decode(data(m.risk));
  assert.equal(risk.fundingEpoch, 1n);
  assert.equal(risk.nextFundingTime, start + 7200n);
  assert.equal(
    risk.fundingIndex,
    missing ? 0n : (m.id % 2 === 0 ? 1n : -1n) * 250_000_000_000n,
  );
  assert.equal(
    v.getFundingAccumulatorDecoder().decode(data(m.accumulator)).sequence,
    0n,
  );
}
const report = {
  runtime: "serial LiteSVM",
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
  process.env.RIVALT_RUN_DIR! + "/funding-schedule.json",
  JSON.stringify(report, null, 2),
);
console.log(JSON.stringify(report));
