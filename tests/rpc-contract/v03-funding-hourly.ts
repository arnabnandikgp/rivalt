import { getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { clearingSchema } from "./v03-profile.js";
/** FU03/FU05/FU08. Start from a funded maker book before governance enrolls its market. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { Keypair } from "@solana/web3.js";
import type { Address, Instruction } from "@solana/kit";
import { FailedTransactionMetadata } from "litesvm";
import * as c from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import * as o from "@rivalt/sdk/v03-test-oracle";
import {
  readV03FundingReport,
  nextV03FundingAction,
} from "@rivalt/sdk/v03-funding";
import {
  forkFundingBank,
  signBankTransaction,
  fundingBankRpc,
} from "./v03-funding-bank.js";
import { fixtureKey, payerKey } from "./harness.js";
import {
  assertInstructionError,
  svmInstructionError,
} from "./instruction-errors.js";

const outage = process.env.RIVALT_VENUE_OUTAGE === "1";
const dir = process.env.RIVALT_RUN_DIR! + "/funding",
  bank = JSON.parse(readFileSync(dir + "/pending.json", "utf8"));
const svm = forkFundingBank(bank),
  rpc = fundingBankRpc(svm);
const payer = await payerKey(),
  reporter = await fixtureKey("impact-attestor"),
  oracle = await fixtureKey("funding-oracle"),
  provider = await fixtureKey("funding-firm");
const governance = await Keypair.fromSeed(
  createHash("sha256").update("rivalt/v0.3/local-only/governance").digest(),
);
const bytes = (k: Address) => {
  const a = svm.getAccount(k);
  assert(a.exists, k);
  return Buffer.from(a.data);
};
const {
  market,
  domain,
  marketState,
  risk,
  funding,
  accumulator,
  role,
  feed,
  book,
  price,
  protocol,
} = bank;
const accounts = { domain, market, marketState, risk, funding, accumulator };
const clock = svm.getClock();
const capturedEnd = BigInt(
  JSON.parse(readFileSync(dir + "/summary.json", "utf8")).deadline,
);
const start = capturedEnd + 3600n - (capturedEnd % 3600n);
clock.unixTimestamp = start;
clock.slot = BigInt(bank.slot) + 1n;
svm.setClock(clock);
const advance = (time: bigint, slots = 1n) => {
  assert(time >= clock.unixTimestamp);
  clock.unixTimestamp = time;
  clock.slot += slots;
  svm.setClock(clock);
};
const before = bank.financial.map(bytes);
let accepted = 0,
  refused = 0;
async function send(
  ix: Instruction,
  signers: Keypair[] = [],
  expected?: number,
) {
  const { tx } = await signBankTransaction(svm, payer, [ix], signers);
  const state =
    expected === undefined
      ? undefined
      : [risk, funding, accumulator].map(bytes);
  const result = svm.sendTransaction(tx);
  if (expected !== undefined) {
    assert(result instanceof FailedTransactionMetadata);
    assertInstructionError(
      svmInstructionError(result),
      expected,
      "hourly funding",
    );
    assert.deepEqual([risk, funding, accumulator].map(bytes), state);
    refused++;
  } else {
    assert(!(result instanceof FailedTransactionMetadata), result.toString());
    accepted++;
  }
  return result;
}
const enroll = c.getInitializeFundingInstruction({
  ...accounts,
  protocol,
  governance,
  compressed: false,
  impactAtoms: 150n,
  hourlyCapBps: 100,
  maxDeviationBps: 2500,
  universeRevision: 1n,
  makers: [bank.maker.makerId],
});
if (process.env.RIVALT_V03_DISABLED_REPORTER_ELF) {
  const disabled = forkFundingBank(
    bank,
    process.env.RIVALT_V03_DISABLED_REPORTER_ELF,
  );
  disabled.setClock(clock);
  const { tx } = await signBankTransaction(
    disabled,
    payer,
    [enroll],
    [governance],
  );
  const prior = disabled.getAccount(risk);
  const result = disabled.sendTransaction(tx);
  assert(result instanceof FailedTransactionMetadata);
  assertInstructionError(
    svmInstructionError(result),
    6000,
    "reporter disabled in matching schema",
  );
  assert.deepEqual(disabled.getAccount(risk), prior);
  assert(
    !disabled.getAccount(funding).exists &&
      !disabled.getAccount(accumulator).exists,
  );
}
await send(enroll, [governance]);
await send(
  c.getUpdateRoleInstruction({
    governance,
    protocol,
    domain,
    role,
    expiry: start + (outage ? 40000n : 15000n),
  }),
  [governance],
);
const rp = () => getV03MarketRiskEntryDecoder(clearingSchema).decode(bytes(risk));
const fa = () => c.getFundingAccumulatorDecoder().decode(bytes(accumulator));
const publish = async () => {
  await send(
    o.getPublishInstruction({
      authority: oracle,
      feed,
      expected: o.getLocalMarkDecoder().decode(bytes(feed)).sequence,
      price: 100_000_000n,
      confidence: 0n,
    }),
    [oracle],
  );
  await send(c.getRefreshFundingMarkInstruction({ ...accounts, feed }));
  await send(
    m.getPublishInstruction({
      actor: provider,
      book,
      price,
      expectedEpoch: 1n,
      expectedSequence: m.getPriceDecoder().decode(bytes(price)).sequence,
      anchor: 124n,
    }),
    [provider],
  );
};
await publish();
await send(
  c.getActivateLocalMarketInstruction({
    ...bank.marketAccounts,
    ...accounts,
    governance,
    protocol,
    revision: 2n,
  }),
  [governance],
);
async function observe() {
  const x = await readV03FundingReport(rpc, bank.domainId, bank.id);
  assert(x.kind === "ready", x.kind);
  assert.deepEqual([x.report.bidGross, x.report.askGross], [228n, 248n]);
  return c.getSamplePremiumInstruction({
    ...accounts,
    ...x.report,
    reporter,
    role,
  });
}
const final = (epoch: bigint) =>
  c.getFinalizeFundingInstruction({ ...accounts, epoch });
const age = await observe();
advance(start + 120n, 800n);
await send(age, [reporter]);
assert.equal(fa().acceptedAt, start + 120n);
assert.equal(fa().coverage, 0);
await publish();
const seconds = await observe();
advance(start + 241n, 800n);
await send(seconds, [reporter], 6030);
await publish();
const slots = await observe();
advance(start + 361n, 801n);
await send(slots, [reporter], 6030);
advance(start + 3719n);
await send(final(0n), [], 6032);
advance(start + 3720n);
await send(final(0n));
assert.equal(rp().fundingIndex, 0n);
const outcomes: {
  epoch: number;
  coverage: number;
  increment: string;
  reason: number;
}[] = [];
async function sustained(epoch: number, last: number, first = 120) {
  const base = start + BigInt(epoch * 3600),
    end = base + 3600n,
    previous = rp().fundingIndex;
  for (let t = first; t <= last; t += 30) {
    advance(base + BigInt(t));
    await publish();
    await send(await observe(), [reporter]);
  }
  const coverage = Math.min(last + 60, 3600) - first;
  assert.equal(fa().coverage, last - first);
  advance(end);
  const action = await nextV03FundingAction(
    rpc,
    bank.domainId,
    bank.id,
    reporter,
  );
  const missing = last < 3000;
  if (missing || coverage < 2880) {
    assert(action.kind === "waiting" && action.until === end + 120n);
    advance(end + 119n);
    await send(final(BigInt(epoch)), [], 6032);
    advance(end + 120n);
  } else assert(action.kind === "finalize");
  await finish(epoch, coverage, coverage < 2880 ? 1 : missing ? 2 : 0, previous);
}
async function finish(epoch: number, coverage: number, reason: number, previous: bigint) {
  const action = await nextV03FundingAction(rpc, bank.domainId, bank.id, reporter);
  assert(action.kind === "finalize");
  assert.equal(action.epoch, BigInt(epoch));
  const result = await send(action.instruction);
  assert(!(result instanceof FailedTransactionMetadata));
  const events = result
    .logs()
    .filter((x) => x.startsWith("Program data: "))
    .map((x) => Buffer.from(x.slice(14), "base64"))
    .filter((x) =>
      x
        .subarray(0, 8)
        .equals(Buffer.from(c.FUNDING_FINALIZED_EVENT_DISCRIMINATOR)),
    );
  assert.equal(events.length, 1);
  const event = c.getFundingFinalizedEventDecoder().decode(events[0]);
  assert.equal(event.coverage, coverage);
  assert.equal(event.reason, reason);
  assert.equal(event.epoch, BigInt(epoch));
  assert.equal(event.previous, previous);
  assert.equal(rp().fundingEpoch, BigInt(epoch + 1));
  const change = rp().fundingIndex - previous;
  assert.equal(change, reason === 0 ? 1_000_000_000_000n : 0n);
  assert.equal(event.increment, change);
  outcomes.push({
    epoch,
    coverage,
    increment: String(change),
    reason: event.reason,
  });
}
await sustained(1, 2970);
await sustained(2, 3570);
if (outage) {
  // No publication or sample for two full hours. A late keeper must advance
  // one epoch at a time and still respect the last epoch's grace period.
  const resume = start + 5n * 3600n, previous = rp().fundingIndex;
  advance(resume + 119n, 18_300n);
  await finish(3, 0, 1, previous);
  const waiting = await nextV03FundingAction(rpc, bank.domainId, bank.id, reporter);
  assert(waiting.kind === "waiting" && waiting.until === resume + 120n);
  await send(final(4n), [], 6032);
  advance(resume + 120n);
  await finish(4, 0, 1, previous);
  await send(final(4n), [], 6031);
  await sustained(5, 3570);
  await sustained(6, 3571, 721);
  await sustained(7, 3570, 720);
  assert.equal(rp().fundingIndex, 3_000_000_000_000n);
}
assert.deepEqual(bank.financial.map(bytes), before);
writeFileSync(
  dir + "/hourly.json",
  JSON.stringify(
    {
      accepted,
      refused,
      unchanged: before.length,
      ageSeconds: 120,
      ageSlots: 800,
      outcomes,
    },
    null,
    2,
  ),
);
