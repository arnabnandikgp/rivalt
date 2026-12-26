import { getV03MarginDecoder, getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { compareObservations, sampleWindow } from "../../packages/services/src/funding-cohort.js";
import { fundingObservation } from "@rivalt/sdk/v03-funding";
import { clearingSchema } from "./v03-profile.js";
/** Fork the finalized signed E03 bank and advance an authenticated local Clock deterministically. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import {
  getAddressEncoder,
  getU16Encoder,
  getU32Encoder,
  getProgramDerivedAddress,
  type Address,
  type Instruction,
  type ReadonlyUint8Array,
} from "@solana/kit";
import { buildV03MarketOrder } from "@rivalt/sdk/v03-execution";
import { Keypair } from "@solana/web3.js";
import { FailedTransactionMetadata } from "litesvm";
import {
  forkFundingBank,
  signBankTransaction,
  fundingBankRpc,
} from "./v03-funding-bank.js";
import * as c from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import * as o from "@rivalt/sdk/v03-test-oracle";
import {
  readV03FundingReport,
  nextV03FundingAction,
} from "@rivalt/sdk/v03-funding";
import { fixtureKey, payerKey } from "./harness.js";
import {
  assertInstructionError,
  svmInstructionError,
} from "./instruction-errors.js";

const dir = process.env.RIVALT_RUN_DIR! + "/funding",
  bank = JSON.parse(readFileSync(dir + "/bank.json", "utf8"));
const payer = await payerKey(),
  reporter = await fixtureKey("impact-attestor"),
  oracle = await fixtureKey("funding-oracle"),
  provider = await fixtureKey("funding-firm"),
  governance = await Keypair.fromSeed(
    createHash("sha256").update("rivalt/v0.3/local-only/governance").digest(),
  );
const svm = forkFundingBank(bank),
  clearing = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  testOracle = o.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS;
const bytes = (key: Address) => {
  const a = svm.getAccount(key);
  assert(a.exists, key);
  return Buffer.from(a.data);
};
const fetcher = fundingBankRpc(svm);
const getRisk = () => getV03MarketRiskEntryDecoder(clearingSchema).decode(bytes(bank.risk));
const getAcc = () =>
  c.getFundingAccumulatorDecoder().decode(bytes(bank.accumulator));
const same = () => bank.financial.map(bytes);
const before = same(),
  initial = getRisk(),
  start = initial.nextFundingTime - 60n;
const clock = svm.getClock();
clock.slot = BigInt(bank.slot) + 1n;
const capturedTime = o.getLocalMarkDecoder().decode(bytes(bank.feed)).time;
const firstSample = capturedTime > start + 3n ? capturedTime - start : 3n;
assert(firstSample < 12n, "captured bank is too late for the required funding coverage");
clock.unixTimestamp = start + firstSample;
svm.setClock(clock);
const move = (time: bigint, slots = 1n) => {
  assert(time >= clock.unixTimestamp);
  clock.unixTimestamp = time;
  clock.slot += slots;
  svm.setClock(clock);
};
const checks: {
  label: string;
  cu: number;
  bytes: number;
  keys: number;
  writable: number;
  error: number | null;
}[] = [];
async function send(
  label: string,
  ix: Instruction,
  signers: Keypair[] = [],
  error?: number,
) {
  const financial = same(),
    input = [bank.risk, bank.funding, bank.accumulator].map(bytes);
  const { signed, wire, tx } = await signBankTransaction(
      svm,
      payer,
      [ix],
      signers,
    ),
    outcome = svm.sendTransaction(tx);
  if (error === undefined) {
    assert(
      !(outcome instanceof FailedTransactionMetadata),
      label + " " + outcome.toString(),
    );
  } else {
    assert(outcome instanceof FailedTransactionMetadata, label);
    assertInstructionError(svmInstructionError(outcome), error, label);
    assert.deepEqual(
      [bank.risk, bank.funding, bank.accumulator].map(bytes),
      input,
    );
  }
  assert.deepEqual(same(), financial, label);
  const meta =
    outcome instanceof FailedTransactionMetadata ? outcome.meta() : outcome;
  checks.push({
    label,
    cu: Number(meta.computeUnitsConsumed()),
    bytes: wire.length,
    keys: signed.transaction.message.staticAccountKeys.length,
    writable:
      signed.transaction.message.staticAccountKeys.length -
      signed.transaction.message.header.numReadonlySignedAccounts -
      signed.transaction.message.header.numReadonlyUnsignedAccounts,
    error: error ?? null,
  });
}
const auth = {
  domain: bank.domain,
  market: bank.market,
  marketState: bank.marketState,
  risk: bank.risk,
  funding: bank.funding,
  accumulator: bank.accumulator,
};
const finalize = (epoch: bigint) =>
  c.getFinalizeFundingInstruction({ ...auth, epoch });
const pub = async (mark: bigint) => {
  const f = o.getLocalMarkDecoder().decode(bytes(bank.feed));
  await send(
    "publish fork oracle",
    o.getPublishInstruction({
      authority: oracle,
      feed: bank.feed,
      expected: f.sequence,
      price: mark * 1_000_000n,
      confidence: 0n,
    }),
    [oracle],
  );
  await send(
    "refresh fork oracle",
    c.getRefreshFundingMarkInstruction({ ...auth, feed: bank.feed }),
  );
};
await pub(125n);
const currentPrice = m.getPriceDecoder().decode(bytes(bank.price));
await send(
  "publish fork executable depth",
  m.getPublishInstruction({
    actor: provider,
    book: bank.book,
    price: bank.price,
    expectedEpoch: 1n,
    expectedSequence: currentPrice.sequence,
    anchor: 114n,
  }),
  [provider],
);
// The Clock sysvar can be ahead of RPC's bank context. Only the RPC context is a valid read fence.
const contactBank = {
  async call(method: string, params: unknown[] = []) {
    const response = await fetcher.call(method, params);
    const bankSlot = response.context.slot - 1;
    assert(
      Number((params[1] as { minContextSlot: number }).minContextSlot) <=
        bankSlot,
    );
    return { ...response, context: { slot: bankSlot } };
  },
};
const validReporter = await nextV03FundingAction(
  contactBank,
  bank.domainId,
  bank.id,
  reporter,
);
assert.equal(validReporter.kind, "sample");
const missingGrant = await nextV03FundingAction(
  contactBank,
  bank.domainId,
  bank.id,
  provider,
);
assert.equal(missingGrant.kind, "reporter-unavailable");
for (const t of [firstSample, ...[11n, 20n, 29n, 38n, 47n, 55n].filter(t => t >= firstSample + 5n)]) {
  move(start + t);
  const x = await readV03FundingReport(fetcher, bank.domainId, bank.id);
  assert(x.kind === "ready", x.kind);
  assert.deepEqual(
    [x.report.lots, x.report.bidGross, x.report.askGross],
    [2n, 208n, 228n],
  );
  const action = await nextV03FundingAction(
    fetcher,
    bank.domainId,
    bank.id,
    reporter,
  );
  assert(action.kind === "sample");
  const report = fundingObservation(x);
  const phase = Number((report.time / report.interval) % 2n) as 0 | 1;
  assert.equal(sampleWindow(report, phase), report.time);
  assert(sampleWindow(report, phase === 0 ? 1 : 0) > report.time);
  assert.equal(compareObservations(action.observation, report), "agreed");
  const shifted = fundingObservation({ ...x, report: { ...x.report, bidGross: x.report.bidGross + 1n } });
  assert.equal(compareObservations(action.observation, shifted), "source-disagreement");
  await send("signed negative premium", action.instruction, [reporter]);
  const restart = await nextV03FundingAction(
    fetcher,
    bank.domainId,
    bank.id,
    reporter,
  );
  assert(restart.kind === "waiting" && restart.until === start + t + 5n);
  assert.equal(getAcc().lastRate, -88n * 10n ** 18n);
}
move(start + 59n);
await send("reject one second early", finalize(1n), [], 6032);
const owner = await Keypair.fromSeed(
  createHash("sha256").update("rivalt/v0.3/local-only/custody-owner").digest(),
);
const [margin, record] = bank.financial,
  execution = c.getExecutionRecordDecoder().decode(bytes(record)),
  ma = getV03MarginDecoder(clearingSchema).decode(bytes(margin)),
  maker = bank.maker;
const close = await buildV03MarketOrder(
  "best",
  {
    ...auth,
    ...bank.marketAccounts,
    signer: owner,
    signing: bank.signing,
    ledger: bank.gateway.ledger,
    margin,
    record,
    intent: {
      genesis: c.getOrderSigningDomainDecoder().decode(bytes(bank.signing))
        .genesis,
      schema: clearingSchema,
      signatureVersion: clearingSchema,
      market: bank.id,
      buy: false,
      quantity: 1n,
      allIn: 100n,
      maxFee: 1n,
      expectedMarginSequence: ma.sequence,
      expectedSequence: execution.sequence,
      expectedGeneration: 1n,
      nonce: execution.orderNonce,
      expiryTime: start + 180n,
      expirySlot: clock.slot + 400n,
      candidates: [
        {
          id: maker.makerId,
          authorityEpoch: 1n,
          shapeEpoch: 1n,
          controlEpoch: 1n,
          depthEpoch: 1n,
          exactLots: 0n,
        },
      ],
    },
  },
  {
    nominees: [{ ...maker, id: maker.makerId }],
    pages: [{ market: bank.id, shard: 0, side: "short", index: 0n }],
  },
);
const signedClose = await signBankTransaction(
  svm,
  payer,
  [close],
  [owner],
);
const preview = svm.simulateTransaction(signedClose.tx);
assert(!(preview instanceof FailedTransactionMetadata), preview.toString());
move(start + 60n);
const refusedClose = svm.sendTransaction(signedClose.tx);
assert(refusedClose instanceof FailedTransactionMetadata);
assertInstructionError(
  svmInstructionError(refusedClose),
  6019,
  "JIT12 due funding on enrolled market",
);
assert.deepEqual(same(), before);
const boundaryAction = await nextV03FundingAction(fetcher, bank.domainId, bank.id, reporter);
assert(boundaryAction.kind === "finalize");
await send("negative capped boundary", boundaryAction.instruction);
const afterFinal = await signBankTransaction(
  svm,
  payer,
  [close],
  [owner],
);
const revalidated = svm.simulateTransaction(afterFinal.tx);
assert(
  !(revalidated instanceof FailedTransactionMetadata),
  revalidated.toString(),
);
const capped = getRisk();
assert.equal(capped.fundingIndex - initial.fundingIndex, -20_833_333_333n);
assert.equal(capped.fundingEpoch, 2n);
move(start + 129n);
const marketsOnly = {
  async call(method: string, params: unknown[] = []) {
    assert.equal((params[0] as Address[]).length, 7);
    return fetcher.call(method, params);
  },
};
const early = await nextV03FundingAction(
  marketsOnly,
  bank.domainId,
  bank.id,
  reporter,
);
assert(early.kind === "waiting" && early.until === start + 130n);
await send("degraded refuses before grace", finalize(2n), [], 6032);
move(start + 130n);
const due = await nextV03FundingAction(
  marketsOnly,
  bank.domainId,
  bank.id,
  reporter,
);
assert(due.kind === "finalize");
await send("degraded at exact grace", due.instruction);
assert.equal(getRisk().fundingIndex, capped.fundingIndex);
move(start + 410n);
for (let e = 3n; e <= 6n; e++) {
  await send("bounded catch-up " + e, finalize(e));
  assert.equal(getRisk().nextFundingTime, start + (e + 1n) * 60n);
  assert.equal(getRisk().fundingIndex, capped.fundingIndex);
}
await send("missed epoch replay", finalize(6n), [], 6031);
assert.deepEqual(same(), before);
const pda = async (
  programAddress: Address,
  ...seeds: (string | ReadonlyUint8Array)[]
) => (await getProgramDerivedAddress({ programAddress, seeds }))[0];
const u32 = getU32Encoder(),
  zero = getU16Encoder().encode(bank.domainId),
  pk = getAddressEncoder();
const observations: { refresh: Instruction; feed: Address; id: number }[] = [
  {
    refresh: c.getRefreshFundingMarkInstruction({ ...auth, feed: bank.feed }),
    feed: bank.feed,
    id: bank.id,
  },
];
const firstNew = c.getDomainDecoder().decode(bytes(bank.domain)).nextMarket;
for (let i = 0; i < 9; i++) {
  const id = firstNew + i,
    mid = u32.encode(id),
    market = await pda(clearing, "market", mid),
    marketState = await pda(clearing, "mstate", mid),
    risk = await pda(clearing, "risk_snap", zero, mid),
    funding = await pda(clearing, "fund", mid),
    accumulator = await pda(clearing, "fund_acc", mid),
    feed = await pda(testOracle, "mark", pk.encode(oracle.address), mid);
  const g = {
    governance,
    protocol: bank.protocol,
    domain: bank.domain,
    market,
    marketState,
    risk,
    funding,
    accumulator,
  };
  await send(
    "list measured market",
    c.getListMarketInstruction({ ...g, id, crossEligible: 1 }),
    [governance],
  );
  await send(
    "create measured price source",
    o.getInitializeInstruction({ authority: oracle, feed, market: id }),
    [oracle],
  );
  await send(
    "bind measured price source",
    c.getConfigureMarketInstruction({
      ...g,
      revision: 1n,
      riskFeed: feed,
      initialBps: 1000,
      maintenanceBps: 500,
    }),
    [governance],
  );
  await send(
    "initialize measured risk",
    c.getInitializeLocalRiskInstruction({ ...g, confidenceBps: 100 }),
    [governance],
  );
  await send(
    "initialize measured schedule",
    c.getInitializeFundingInstruction({
      ...g,
      compressed: false,
      impactAtoms: 150n,
      hourlyCapBps: 100,
      maxDeviationBps: 2500,
      universeRevision: 1n,
      makers: [9100],
    }),
    [governance],
  );
  observations.push({
    id,
    feed,
    refresh: c.getRefreshFundingMarkInstruction({ ...g, feed }),
  });
}
for (const x of observations) {
  move(clock.unixTimestamp + 1n);
  const f = o.getLocalMarkDecoder().decode(bytes(x.feed));
  await send(
    "publish observation " + x.id,
    o.getPublishInstruction({
      authority: oracle,
      feed: x.feed,
      expected: f.sequence,
      price: 125_000_000n,
      confidence: 0n,
    }),
    [oracle],
  );
  await send("observe market " + x.id, x.refresh);
}
const measured = checks.filter((x) => x.label.startsWith("observe market "));
assert.equal(measured.length, 10);
assert(
  measured.every(
    (x) =>
      x.keys === measured[0].keys &&
      x.writable === measured[0].writable &&
      x.bytes === measured[0].bytes,
  ),
);
writeFileSync(
  dir + "/svm.json",
  JSON.stringify(
    {
      sourceSlot: bank.slot,
      unchanged: bank.financial.length,
      cappedIncrement: String(capped.fundingIndex - initial.fundingIndex),
      marketObservations: measured,
      checks,
    },
    null,
    2,
  ),
);
