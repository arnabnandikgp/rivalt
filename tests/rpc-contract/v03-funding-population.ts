import {getV03MarginDecoder, getV03IsolatedDecoder, getV03MarketRiskEntryDecoder} from "@rivalt/sdk/v03-preparation";
/** L02: grow one actual funded bank by signing every deposit and opening fill. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import {
  getAddressEncoder,
  getProgramDerivedAddress,
  getU32Encoder,
  lamports,
  type Address,
  type Instruction,
  type ReadonlyUint8Array,
} from "@solana/kit";
import { AddressLookupTableAccount, Keypair, PublicKey } from "@solana/web3.js";
import { getMintToInstruction, getTokenDecoder } from "@solana-program/token";
import { FailedTransactionMetadata } from "litesvm";
import * as c from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import * as o from "@rivalt/sdk/v03-test-oracle";
import { readV03FundingReport } from "@rivalt/sdk/v03-funding";
import { buildV03MarketOrder } from "@rivalt/sdk/v03-execution";
import {
  forkFundingBank,
  signBankTransaction,
  fundingBankRpc,
} from "./v03-funding-bank.js";
import { fixtureKey, payerKey } from "./harness.js";

const dir = process.env.RIVALT_RUN_DIR! + "/funding",
  b = JSON.parse(readFileSync(dir + "/bank.json", "utf8"));
const limit = Number(process.argv[2] ?? 10000);
assert([1, 100, 10000].includes(limit));
const svm = forkFundingBank(b),
  rpc = fundingBankRpc(svm),
  payer = await payerKey(),
  provider = await fixtureKey("funding-firm"),
  reporter = await fixtureKey("impact-attestor"),
  oracle = await fixtureKey("funding-oracle"),
  owner = await Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/custody-owner")
      .digest(),
  );
const bytes = (k: Address) => {
  const a = svm.getAccount(k);
  assert(a.exists, k);
  return Buffer.from(a.data);
};
const pk = getAddressEncoder(),
  pda = async (...seeds: (string | ReadonlyUint8Array)[]) =>
    (
      await getProgramDerivedAddress({
        programAddress: c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
        seeds,
      })
    )[0];
const maker = b.maker,
  gate = b.gateway,
  acct = b.marketAccounts,
  auth = {
    domain: b.domain,
    market: b.market,
    marketState: b.marketState,
    risk: b.risk,
    funding: b.funding,
    accumulator: b.accumulator,
  };
const old = c.getOrderSigningDomainDecoder().decode(bytes(b.signing));
const risk = () => getV03MarketRiskEntryDecoder(old.version).decode(bytes(b.risk));
const original = JSON.parse(readFileSync(dir + "/summary.json", "utf8")),
  users: Address[] = [original.trader],
  records: Address[] = [b.financial[1]];
const table = new AddressLookupTableAccount({
  key: new PublicKey(b.table),
  state: AddressLookupTableAccount.deserialize(bytes(b.table)),
});
const clock = svm.getClock();
clock.slot = BigInt(b.slot) + 1n;
clock.unixTimestamp = risk().nextFundingTime - 56n;
svm.setClock(clock);
const measured: {
  traders: number;
  kind: string;
  cu: number;
  bytes: number;
  keys: number;
  writable: number;
  loadedBytes: number | null;
}[] = [];
async function submit(
  ix: Instruction[],
  signers: Keypair[] = [],
  useTable = false,
  kind?: string,
) {
  const { tx, signed, wire } = await signBankTransaction(
    svm,
    payer,
    ix,
    signers,
    useTable ? [table] : [],
  );
  const result = svm.sendTransaction(tx);
  assert(
    !(result instanceof FailedTransactionMetadata),
    result instanceof FailedTransactionMetadata ? result.toString() : "",
  );
  if (kind) {
    const { staticAccountKeys, header } = signed.transaction.message;
    const loaded = result.toString().match(/loaded_accounts_data_size: (\d+)/);
    measured.push({
      traders: users.length,
      kind,
      cu: Number(result.computeUnitsConsumed()),
      bytes: wire.length,
      keys: staticAccountKeys.length,
      writable:
        staticAccountKeys.length -
        header.numReadonlySignedAccounts -
        header.numReadonlyUnsignedAccounts,
      loadedBytes: loaded ? Number(loaded[1]) : null,
    });
  }
}
// Rent is local SOL. Every collateral atom originates from an actual signed mint, SPL deposit and ledger allocation.
svm.airdrop(owner.address, lamports(500_000_000_000n));
svm.airdrop(payer.address, lamports(500_000_000_000n));
await submit([
  getMintToInstruction({
    mint: gate.mint,
    token: gate.wallet,
    mintAuthority: payer,
    amount: BigInt(100 * limit),
  }),
]);
const ctrl = await pda("maker_ctrl", pk.encode(maker.position));
const base = m.getBookDecoder().decode(bytes(maker.book));
const expanded = Array.from({ length: 8 }, (_, i) => ({
  endLots: i === 0 ? 20000n : 0n,
  offset: 0n,
  slope: 0n,
}));
await submit(
  [
    c.getManageMakerLaneInstruction({
      owner: provider,
      registration: maker.registration,
      lane: maker.lane,
      controller: ctrl,
      producer: maker.producer,
      programData: maker.programData,
      book: maker.book,
      expectedEpoch: base.structuralEpoch,
      expectedDepth: 1n,
      ...base.shape,
      bids: expanded,
      asks: expanded,
      bidCount: 1,
      askCount: 1,
      updater: provider.address,
      expiry: clock.slot + 20_000n,
    }),
  ],
  [provider],
);
const publish = async () =>
  submit(
    [
      m.getPublishInstruction({
        actor: provider,
        book: maker.book,
        price: maker.price,
        expectedEpoch: 2n,
        expectedSequence: m.getPriceDecoder().decode(bytes(maker.price))
          .sequence,
        anchor: 101n,
      }),
    ],
    [provider],
  );
await publish();
const makeMark = async () => {
  const seq = o.getLocalMarkDecoder().decode(bytes(b.feed)).sequence;
  await submit(
    [
      o.getPublishInstruction({
        authority: oracle,
        feed: b.feed,
        expected: seq,
        price: 100_000_000n,
        confidence: 0n,
      }),
    ],
    [oracle],
  );
  await submit(
    [c.getRefreshFundingMarkInstruction({ ...auth, feed: b.feed })],
    [],
    false,
    "refresh",
  );
};
const footprintAccounts = () => [
    ...users,
    ...records,
    maker.position,
    maker.record,
    maker.lane,
    acct.pageKey,
    gate.ledger,
    gate.vault,
  ];
const footprint = () => {
  const digest = createHash("sha256");
  for (const key of footprintAccounts()) digest.update(bytes(key));
  return digest.digest("hex");
};
const totals = () => {
  let q = 0n,
    cash = 0n,
    claim = 0n;
  const r = risk(),
    scale = 10n ** 12n;
  const value = (s: {
    q: bigint;
    basis: bigint;
    trading: bigint;
    funding: bigint;
    checkpoint: bigint;
  }) =>
    s.q * (r.price * 1_000_000n - r.fundingIndex) -
    s.basis +
    s.trading +
    s.funding +
    s.checkpoint;
  for (const key of users) {
    const a = getV03MarginDecoder(old.version).decode(bytes(key));
    assert.equal(a.slots.length, 1);
    assert.equal(a.slots[0].market, b.id);
    assert.equal(a.slots[0].q === 1n || a.slots[0].q === -1n, true);
    q += a.slots[0].q;
    cash += a.cash;
    claim += value(a.slots[0]);
  }
  const ip = getV03IsolatedDecoder(old.version).decode(bytes(maker.position));
  q += ip.core.q;
  claim += value(ip.core);
  cash += ip.cash;
  const sb = c.getSettlementShardDecoder().decode(bytes(b.financial.at(-1))),
    cl = c.getCashLedgerDecoder().decode(bytes(gate.ledger)),
    spl = getTokenDecoder().decode(bytes(gate.vault));
  assert.equal(q, 0n);
  assert.equal(claim, sb.poolSubatoms);
  assert.equal(cl.settlementAtoms * scale, sb.poolSubatoms + sb.dustSubatoms);
  assert(spl.amount >= cl.activeAtoms + cl.feeAtoms + cl.settlementAtoms);
  return {
    cash,
    active: cl.activeAtoms,
    surplus: spl.amount - cl.activeAtoms - cl.feeAtoms - cl.settlementAtoms,
    makers: Number(ip.core.q !== 0n),
  };
};
const initial = totals(),
  setupStart = performance.now(),
  profiles: unknown[] = [];
async function qualify() {
  const old = risk(),
    end = old.nextFundingTime,
    start = end - 60n,
    stamp = footprint(),
    balance = totals();
  const now = clock.unixTimestamp;
  assert(now <= start + 8n);
  await makeMark();
  await publish();
  for (const t of [8n, 17n, 26n, 35n, 44n, 53n]) {
    clock.slot += 1n;
    clock.unixTimestamp = start + t;
    svm.setClock(clock);
    const x = await readV03FundingReport(rpc, 0, b.id);
    assert(x.kind === "ready", x.kind);
    await submit(
      [
        c.getSamplePremiumInstruction({
          ...auth,
          reporter,
          role: b.role,
          ...x.report,
        }),
      ],
      [reporter],
      false,
      t === 8n ? "sample" : undefined,
    );
  }
  clock.slot += 1n;
  clock.unixTimestamp = end;
  svm.setClock(clock);
  await submit(
    [c.getFinalizeFundingInstruction({ ...auth, epoch: old.fundingEpoch })],
    [],
    false,
    "finalize",
  );
  assert.equal(risk().fundingIndex - old.fundingIndex, 2_083_333_333n);
  assert.equal(footprint(), stamp);
  const after = totals();
  assert.deepEqual(after, balance);
  assert.equal(after.active - after.cash, initial.active - initial.cash);
  assert.equal(after.surplus, initial.surplus);
  profiles.push({
    traderPositions: users.length,
    activeMakerPositions: balance.makers,
    accountsCompared: footprintAccounts().length,
    setupAndCheckMs: performance.now() - setupStart,
  });
  writeFileSync(
    dir + "/population-" + limit + ".json",
    JSON.stringify(
      { profiles, measured, validatedTraders: users.length },
      null,
      2,
    ),
  );
}
await qualify();
const fixed = {
  signer: owner,
  domain: b.domain,
  signing: b.signing,
  market: b.market,
  marketState: b.marketState,
  risk: b.risk,
  layout: acct.layout,
  budget: acct.budget,
  fees: acct.fees,
  ledger: gate.ledger,
};
const nominee = { ...maker, id: maker.makerId };
const coverage = [
  { market: b.id, shard: 0, side: "short" as const, index: 0n },
];
for (let count = 2; count <= limit; count++) {
  const id = 20000 + count,
    margin = await pda(
      "margin",
      pk.encode(owner.address),
      getU32Encoder().encode(id),
    ),
    record = await pda("exec", pk.encode(margin));
  await submit(
    [
      c.getCreateMarginInstruction({
        owner,
        domain: b.domain,
        margin,
        id,
        mode: 1,
      }),
      c.getDepositInstruction({
        ...gate,
        owner,
        domain: b.domain,
        margin,
        amount: 100n,
      }),
      c.getPrepareCrossRecordInstruction({ payer, margin, record }),
    ],
    [owner],
  );
  const buy = count % 2 === 1;
  const intent = {
    schema: old.version,
    signatureVersion: old.signatureVersion,
    genesis: old.genesis,
    market: b.id,
    buy,
    quantity: 1n,
    allIn: buy ? 102n : 100n,
    maxFee: 1n,
    expectedMarginSequence: 2n,
    expectedSequence: 1n,
    expectedGeneration: 1n,
    nonce: 0n,
    expirySlot: clock.slot + 4000n,
    expiryTime: clock.unixTimestamp + 600n,
    candidates: [
      {
        id: maker.makerId,
        authorityEpoch: 1n,
        shapeEpoch: 2n,
        controlEpoch: 2n,
        depthEpoch: 2n,
        exactLots: 1n,
      },
    ],
  };
  const ix = await buildV03MarketOrder(
    "explicit",
    { ...fixed, margin, record, intent },
    { nominees: [nominee], pages: coverage },
  );
  await submit([ix], [owner], true);
  users.push(margin);
  records.push(record);
  if (count === 100 || count === 10000) await qualify();
  if (!(count % 1000)) console.log(count + " funded trader positions");
}
