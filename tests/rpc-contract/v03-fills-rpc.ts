import { getV03MarginDecoder, getV03IsolatedDecoder } from "@rivalt/sdk/v03-preparation";
import { discoverUnified } from "../../packages/sdk/src/unified-discovery.js";
import * as unified from "@rivalt/sdk/unified";
import { effectiveMarketFees } from "../../packages/sdk/src/unified-balances.js";
import { buildUnifiedMarketOrder,buildUnifiedActivation,marketFeeCounters,firmPublicationAddress,buildUnifiedSweep } from "@rivalt/sdk/unified-execution";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
/** Real JIT and explicit routes across three funded makers and two quote programs. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import {
  address,
  getAddressDecoder,
  getAddressEncoder,
  getProgramDerivedAddress,
  type Address,
  type Instruction,
  type ReadonlyUint8Array,
} from "@solana/kit";
import {
  Keypair,
} from "@solana/web3.js";
import {
  getCreateAccountInstruction,
  getTransferSolInstruction,
} from "@solana-program/system";
import {
  getInitializeAccount3Instruction,
  getMintToInstruction,
  getTokenDecoder,
  TOKEN_PROGRAM_ADDRESS,
} from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import {
  buildV03MarketOrder,
  shortlistV03,
  withWithdrawalAccounts,
  type V03NomineeAccounts,
} from "@rivalt/sdk/v03-execution";
import {
  prepareIsolatedPages,
  isolatedPositionShard,
  riskDirectoryPath,
  v03RiskPageSize,
  riskPageAddress,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { checkCrossSnapshots } from "./v03-cross-snapshots.js";
import { refreshPortfolioMark, verifyPortfolioFreshness } from "./v03-portfolio-freshness.js";
import { verifyActiveMaintenance } from "./v03-active-maintenance.js";
import { measureNativeSettlement } from "./v03-native-settlement.js";
import { measureNativeFills, type NativeTrader, type FillBurst } from "./v03-native-fills.js";
import { qualifySharedPageRoutes } from "./v03-jit-page-cases.js";
import { verifyIndividualTakeover } from "./v03-individual-takeover-rpc.js";
import { verifyMakerTakeover } from "./v03-maker-takeover-rpc.js";
import { verifyCrossSessions } from "./v03-cross-session.js";
import { verifyDefaultValuation } from "./v03-default-valuation.js";
import { verifyAdl } from "./v03-adl-rpc.js";
import { verifyFrozenMaker } from "./v03-cohort-maker.js";
import { verifyCohortPopulation } from "./v03-cohort-population.js";
import { verifyCollectiveReceipt } from "./v03-collective-rpc.js";
import { verifyCommittedTakeover } from "./v03-committed-takeover-rpc.js";
import { verifyTakeoverCapacity } from "./v03-capacity-takeover-rpc.js";
import { verifyBackstopCapital } from "./v03-backstop-rpc.js";
import { verifyFlatInsurance } from "./v03-flat-insurance-rpc.js";
import { verifyPayoutLimits } from "./v03-payout-limits-rpc.js";
import { verifyCounterpartyLifecycle } from "./v03-counterparty-rpc.js";
import { verifySettlement } from "./v03-settlement-rpc.js";
import { verifyDueFunding } from "./v03-funding-boundary-svm.js";
import { fixtureKey, payerKey } from "./harness.js";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { type ExpectedInstructionError } from "./instruction-errors.js";

const parent = process.env.RIVALT_RUN_DIR!;
const settlementCase = process.env.RIVALT_P06_CASES;
const backstopCase = process.env.RIVALT_P07_CASES;
const backstopDirectories: Record<string, string> = {
  maker: "committed-maker", committed: "committed-backstop", capacity: "individual-capacity",
  pending: "individual-pending", insured: "individual-insurance", individual: "individual", capital: "backstop",
};
const settlementDirectories: Record<string, string> = {
  insured: "flat-insurance", "cross-payment": "cross-payment", limits: "payout-limits",
  golden: "counterparty", "1": "settlement",
};
const cohortCase = process.env.RIVALT_P08_CASE;
const collective = cohortCase === "receipt" || cohortCase === "golden";
const adlCase = process.env.RIVALT_P09_CASE === "pair";
const durableCase = process.env.RIVALT_P11_CASE === "orders";
const crossSessionCase = process.env.RIVALT_P10_CASE === "session";
const valuationCase = process.env.RIVALT_P09_CASE === "valuation";
const dir = parent + "/" + (durableCase ? "durable-orders" : crossSessionCase ? "cross-session" : valuationCase ? "default-valuation" : adlCase ? "emergency-pair" : cohortCase === "maker" ? "cohort-maker" : cohortCase === "population" ? "cohort-population" : cohortCase === "golden" ? "cohort-conservation" : collective ? "cohort-receipt" : backstopDirectories[backstopCase ?? ""] ?? settlementDirectories[settlementCase ?? ""] ?? "fills");
mkdirSync(dir);
mkdirSync(dir + "/reprice");
const local = (name: string) =>
  Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/" + name)
      .digest(),
  );
const payer = await payerKey(),
  governance = await local("governance"),
  owner = await local("custody-owner"),
  mint = (await local("mint")).address;
const { identities } = JSON.parse(
  readFileSync(parent + "/custody.json", "utf8"),
);
const program = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  domain = address(identities.domain),
  vault = address(identities.vault),
  wallet = address(identities.wallet);
const enc = getAddressEncoder(),
  e = (key: Address) => enc.encode(key);
const num = (id: number) => {
    const b = Buffer.alloc(4);
    b.writeUInt32LE(id);
    return b;
  },
  mid = num(0),
  zero = new Uint8Array(2);
const pda = async (p: Address, ...seeds: (string | ReadonlyUint8Array)[]) =>
  (await getProgramDerivedAddress({ programAddress: p, seeds }))[0];
const k = (...s: (string | ReadonlyUint8Array)[]) => pda(program, ...s);
const protocol = await k("cfg"),
  signing = await k("sign", e(domain)),
  market = await k("market", mid),
  marketState = await k("mstate", mid),
  risk = await k("risk_snap", zero, mid),
  layout = await k("risk_layout", mid),
  budget = await k("exposure_cap", mid, zero),
  fees = await k("fee", mid, zero),
  insurance = await k("ins", mid),
  ledger = await k("cash", zero, zero),
  vaultAuthority = await k("vault_auth", zero, zero);
const root = async (authority: Address, id: number) =>
    k("margin", e(authority), num(id)),
  ip = async (margin: Address) => k("iso", e(margin), mid, zero),
  rec = async (fin: Address) => k("exec", e(fin));
const traderMargin = await root(owner.address, 21),
  traderPos = await ip(traderMargin),
  traderRecord = await rec(traderPos),
  cross = await root(owner.address, 22),
  crossRecord = await rec(cross);
const makerCapital = process.env.RIVALT_MAKER_CAPITAL === "1";
const fillTickWidth = makerCapital ? 20_000_000n : 1_000_000_000_000n;
const pageRoute = process.env.RIVALT_V03_PAGE_ROUTE === "1";
const cluster = process.env.RIVALT_V03_CLUSTER === "1";
const riskShards = cluster ? Number(process.env.RIVALT_V03_RISK_SHARDS ?? 32) : 16;
const missingAfterReprice = "route reject newly missing best destination";
let priceTrigger = "route JIT with live reprice";
let changePrice: (() => Promise<void>) | undefined;
const url = process.env.RIVALT_RPC_URL!,
  wsUrl = process.env.RIVALT_WS_URL!;
let secondCpiBudget = 1_400_000;
const shortageLabel = "route second maker CPI exhausts signed compute budget";
const measured = (l: string) =>
  l.startsWith("route ") || l.startsWith("portfolio ");
let interleaved: { label: string; action: () => Promise<void> } | undefined;
const main = await openCanonicalRpcHarness(url, wsUrl, dir, {
  deferFinality: true,
  computeUnitLimit: (l) =>
    l === shortageLabel ? secondCpiBudget : measured(l) ? 1_400_000 : undefined,
  observeOutcomes: (l) => l === shortageLabel || l === missingAfterReprice || l === interleaved?.label,
  measureComputeBoundary: (l) => l === shortageLabel,
  heapSize: (l) => (measured(l) ? 256 * 1024 : undefined),
  beforeBroadcast: async (l) => {
    if (l === priceTrigger) await changePrice!();
    if (l === interleaved?.label) await interleaved.action();
  },
});
const aux = await openCanonicalRpcHarness(url, wsUrl, dir + "/reprice", {
  });
const { h, rpc } = main;
const read = async (key: Address) => {
  const bytes = await h.read(key);
  assert(bytes, key);
  return bytes;
};
const token = async (key: Address) =>
  getTokenDecoder().decode(await read(key)).amount;
const makeMaker = async (index: number, used: Set<number>) => {
  const signer = await fixtureKey("v03-fok-provider-" + index),
    source = await fixtureKey("v03-fok-source-" + index);
  const producer =
    index === 1
      ? address("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe")
      : m.RIVALT_V03_MAKER_PROGRAM_ADDRESS;
  const programData = getAddressDecoder().decode(
    (await read(producer)).subarray(4, 36),
  );
  const approvedHash = createHash("sha256")
    .update(await read(programData))
    .digest();
  for (let id = 100 + index * 100; id < 200 + index * 100; id++) {
    const margin = await root(signer.address, id),
      position = await ip(margin),
      shard = await isolatedPositionShard(position, 0, riskShards, clearingSchema);
    if (!cluster && (pageRoute && index === 2 ? shard !== makers[0].shard : used.has(shard)))
      continue;
    used.add(shard);
    const registration = await k("maker", num(id)),
      lane = await k("maker_cap", num(id), mid, zero),
      record = await rec(position);
    const book = await pda(producer, "book", e(signer.address), e(position)),
      price = await pda(producer, "price", e(book));
    return {
      id,
      signer,
      source,
      producer,
      programData,
      approvedHash,
      margin,
      position,
      shard,
      registration,
      lane,
      record,
      book,
      price,
    };
  }
  throw new RangeError("fixture needs three distinct primary shards");
};
const occupied = new Set([
  await isolatedPositionShard(traderPos, 0, riskShards, clearingSchema),
]);
const makers: Maker[] = [];
for (let i = 0; i < 3; i++) makers.push(await makeMaker(i, occupied));
type Maker = Awaited<ReturnType<typeof makeMaker>>;
const epochs = (m: Maker, exactLots = 0n, structural = 1n) => ({
  id: m.id,
  authorityEpoch: 1n,
  controlEpoch: structural,
  shapeEpoch: structural,
  depthEpoch: structural,
  exactLots,
});
const deposit = (
  signer: Keypair,
  source: Address,
  margin: Address,
  amount: bigint,
) =>
  v.getDepositInstruction({
    owner: signer,
    domain,
    vault,
    vaultAuthority,
    ledger,
    wallet: source,
    mint,
    margin,
    amount,
  });
const at = (side: RiskPage["side"], shard: number): RiskPage => ({
  market: 0,
  shard,
  side,
  index: side === "long" ? -1n : 0n,
});
const pages = [
  at("long", await isolatedPositionShard(traderPos, 0, riskShards, clearingSchema)),
  ...makers.map((m) => at("short", m.shard)),
];
if (makerCapital) pages.push({...pages[1],index:1n});
const dirs = new Set<Address>();
const pageKeys = await Promise.all(pages.map(riskPageAddress));
async function prepare(target: RiskPage) {
  const path = await riskDirectoryPath(target);
  const key = await riskPageAddress(target);
  if (!dirs.has(path[0].address)) {
    await h.send("prepare root " + target.shard, [
      v.getPrepareDirectoryRootInstruction({
        payer,
        layout: await k("risk_layout", num(target.market)),
        node: path[0].address,
        side: target.side === "long" ? 0 : 1,
        shard: target.shard,
      }),
    ]);
    dirs.add(path[0].address);
  }
  const children = path.slice(1).flatMap((n, i) =>
    dirs.has(n.address)
      ? []
      : [
          v.getPrepareDirectoryChildInstruction({
            payer,
            parent: path[i].address,
            node: n.address,
            level: n.level,
            prefix: n.prefix,
          }),
        ],
  );
  for (let i = 0; i < children.length; i += 5)
    await h.send(
      "prepare branch " + target.shard + "/" + i,
      children.slice(i, i + 5),
    );
  for (const n of path) dirs.add(n.address);
  await h.send("prepare destination " + target.shard, [
    v.getPrepareTickPageInstruction({
      payer,
      leaf: path[10].address,
      page: key,
      pageId: target.index,
    }),
  ]);
}
const serialized = (value: unknown) =>
  JSON.stringify(value, (_, v) => (typeof v === "bigint" ? String(v) : v), 2);
const publish = (maker: Maker, expectedSequence: bigint, anchor: bigint) =>
  m.getPublishInstruction(
    {
      actor: maker.signer,
      book: maker.book,
      price: maker.price,
      expectedEpoch: 1n,
      expectedSequence,
      anchor,
    },
    { programAddress: maker.producer },
  );
const amounts = pageRoute ? [98n, 109n, 104n] : [98n, 99n, 104n];
const shape = {
  mode: 1,
  ttlSlots: 800,
  target: 0n,
  skewStep: 1n,
  skewTick: 0n,
  longCap: cluster ? 4000n : 1n,
  shortCap: cluster ? 4000n : 1n,
  bidCount: 1,
  askCount: 1,
  bids: [],
  asks: [],
};
const levels = Array.from({ length: 8 }, (_, i) => ({
  endLots: i === 0 ? (cluster ? 4000n : pageRoute ? 2n : 1n) : 0n,
  offset: 0n,
  slope: 0n,
}));
const tracked = [
  traderMargin,
  traderPos,
  traderRecord,
  cross,
  crossRecord,
  ledger,
  fees,
  vault,
  ...pageKeys,
  ...makers.flatMap((x) => [x.position, x.record, x.lane, x.margin]),
];
const rollback = async (
  label: string,
  ix: Instruction[],
  error: ExpectedInstructionError,
) => {
  const before = await Promise.all(tracked.map(read));
  await h.send(label, ix, [owner], error);
  assert.deepEqual(await Promise.all(tracked.map(read)), before, label);
};
async function order(
  buy: boolean,
  qty: bigint,
  net: bigint,
  exact?: bigint[],
  packed = false,
  coverage: RiskPage[] = pages,
  opts: {
    nominees?: Maker[];
    traderSigner?: Keypair;
    marketId?: number;
    crossMargin?: Address;
    isolatedMargin?: Address;
    isolatedPosition?: Address;
    structural?: bigint;
    fee?: bigint;
    schema?: number;
    signatureVersion?: number;
    expirySlot?: bigint;
    expiryTime?: bigint;
    unwind?: { registration: Address; lane: Address };
    menu?: {kind:"bestOfMenu";grossLimit:bigint;generations:bigint[];vectors:bigint[][]};
    genesis?: Uint8Array;
    otherMarkets?: { state: Address; risk: Address }[];
  } = {},
) {
  const nominees = opts.nominees ?? makers;
  const id = opts.marketId ?? 0,
    bytes = num(id);
  const isolated = opts.isolatedPosition ?? traderPos;
  const margin = packed
      ? (opts.crossMargin ?? cross)
      : (opts.isolatedMargin ?? traderMargin),
    record = await rec(packed ? margin : isolated);
  const ma = getV03MarginDecoder(clearingSchema).decode(await read(margin));
  const r = v.getExecutionRecordDecoder().decode(await read(record));
  const generation = packed
    ? (ma.slots.find((s) => s.market === id)?.generation ?? 1n)
    : getV03IsolatedDecoder(clearingSchema).decode(await read(isolated)).core.generation;
  const intent = {
    schema: opts.schema ?? clearingSchema,
    signatureVersion: opts.signatureVersion ?? clearingSchema,
    genesis:
      opts.genesis ??
      v.getOrderSigningDomainDecoder().decode(await read(signing)).genesis,
    market: id,
    buy,
    quantity: qty,
    allIn: net,
    maxFee: opts.fee ?? 1n,
    expectedMarginSequence: ma.sequence,
    expectedSequence: r.sequence,
    expectedGeneration: generation,
    nonce: r.orderNonce,
    expirySlot:
      opts.expirySlot ??
      BigInt(await rpc.call("getSlot", [{ commitment: "confirmed" }])) + 4000n,
    expiryTime: opts.expiryTime ?? BigInt(Math.floor(Date.now() / 1000)) + 600n,
    candidates: nominees.map((m, i) => epochs(m, exact?.[i], opts.structural)),
  };
  const args={
      signer: opts.traderSigner ?? owner,
      domain,
      signing,
      market: await k("market", bytes),
      marketState: await k("mstate", bytes),
      risk: await k("risk_snap", zero, bytes),
      layout: await k("risk_layout", bytes),
      budget: await k("exposure_cap", bytes, zero),
      fees: await k("fee", bytes, zero),
      ledger,
      margin,
      record,
      intent,
    };
    const coverageAccounts={
      traderPosition: packed ? undefined : isolated,
      nominees: nominees as V03NomineeAccounts[],
      otherMarkets: opts.otherMarkets,
      pages: coverage,
    };
  const policy=exact ? "explicit" : "best";
  if(clearingSchema===7 && (opts.schema!==undefined || opts.signatureVersion!==undefined)){
    const base=await buildUnifiedMarketOrder({kind:policy},{...args,intent:{...intent,schema:7,signatureVersion:7}},coverageAccounts);
    const encoder=exact ? unified.getExecuteRouteInstructionDataEncoder() : unified.getExecuteBestInstructionDataEncoder();
    return {...base,data:encoder.encode({intent})};
  }
  if(clearingSchema===7) return buildUnifiedMarketOrder(opts.unwind ? {kind:"makerUnwind", ...opts.unwind} : opts.menu??{kind:policy},args,coverageAccounts);
  return buildV03MarketOrder(policy,args,coverageAccounts);
}
const insuranceRollover = process.env.RIVALT_V03_INSURANCE_ROLLOVER === "1";
const cohortMakerFunding = process.env.RIVALT_V03_COHORT_MAKER === "1";
const fundingFor = async (id: number) =>
  (insuranceRollover && id === 1) || (cohortMakerFunding && id === 10)
    ? k("fund", num(id))
    : undefined;
const SCALE = quoteUnits.perAtom;
const i128 = (b: Buffer, offset: number, signed: boolean) =>
  b.readBigUInt64LE(offset) +
  ((signed ? b.readBigInt64LE(offset + 8) : b.readBigUInt64LE(offset + 8)) <<
    64n);

// Three live market positions. The earlier packed-slot sweep measures a different workload.
async function activateFundedMarket(
  input: Parameters<typeof v.getActivateLocalMarketInstruction>[0] & {
    market: Address;
  },
) {
  if (clearingSchema !== 7) return v.getActivateLocalMarketInstruction(input);
  const counters = await marketFeeCounters(input.market);
  for (const [shard, counter] of counters.entries()) {
    if (!(await h.read(counter)))
      await h.send("initialize fee counter " + input.market + " " + shard, [
        unified.getInitializeFeeCounterInstruction({
          payer,
          market: input.market,
          counter,
          shard,
        }),
      ]);
  }
  return buildUnifiedActivation(input);
}
async function portfolioCases(reporter: Keypair) {
  const user = await root(owner.address, 23),
    record = await rec(user);
  const base = makers[1],
    markets = await Promise.all(
      [0, 1, 2].map(async (id) => {
        const bytes = num(id),
          market = await k("market", bytes),
          state = await k("mstate", bytes),
          risk = await k("risk_snap", zero, bytes),
          layout = await k("risk_layout", bytes),
          budget = await k("exposure_cap", bytes, zero),
          fees = await k("fee", bytes, zero),
          settlement = await k("settle", bytes, zero),
          insurance = await k("ins", bytes),
          feed = await pda(
            oracle.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
            "mark",
            e(reporter.address),
            bytes,
          );
        const position = await k("iso", e(base.margin), bytes, zero),
          book = await pda(
            base.producer,
            "book",
            e(base.signer.address),
            e(position),
          );
        const maker = {
          ...base,
          position,
          book,
          price: await pda(base.producer, "price", e(book)),
          lane: await k("maker_cap", num(base.id), bytes, zero),
          record: await rec(position),
          shard: await isolatedPositionShard(position, id, 16, clearingSchema),
        };
        return {
          id,
          market,
          state,
          risk,
          funding: await fundingFor(id),
          layout,
          budget,
          fees,
          settlement,
          insurance,
          feed,
          maker,
        };
      }),
    );
  const ma = async () => getV03MarginDecoder(clearingSchema).decode(await read(user));
  const pos = async (address: Address) =>
    getV03IsolatedDecoder(clearingSchema).decode(await read(address));
  const settle = async (id: number) =>
    v.getSettlementShardDecoder().decode(await read(markets[id].settlement));
  const cl = async () => v.getCashLedgerDecoder().decode(await read(ledger));
  await h.send(
    "create dedicated three-market portfolio",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: user,
        id: 23,
        mode: 1,
      }),
      deposit(owner, wallet, user, 63n),
      v.getPrepareCrossRecordInstruction({ payer, margin: user, record }),
    ],
    [owner],
  );
  await h.send(
    "fund two additional maker lanes",
    [
      getTransferSolInstruction({
        source: payer,
        destination: base.signer.address,
        amount: 100_000_000n,
      }),
      getTransferSolInstruction({
        source: payer,
        destination: governance.address,
        amount: 110_000_000n,
      }),
      getMintToInstruction({
        mint,
        token: base.source.address,
        mintAuthority: payer,
        amount: 1201n,
      }),
      deposit(base.signer, base.source.address, base.margin, 1200n),
    ],
    [base.signer],
  );
  const depth = process.env.RIVALT_V03_RESTRICTED_REDUCTIONS === "1" ? 16n : 8n;
  const expanded = levels.map((v, i) => ({ ...v, endLots: i === 0 ? depth : 0n }));
  for (const x of markets.slice(1)) {
    const { id, market, budget, layout, maker, insurance, fees, settlement } =
      x;
    if (id === 2) {
      const insuranceVault = await k("ins_vault", num(id), e(mint)),
        insuranceAuthority = await k("ins_auth", num(id));
      await h.send(
        "seed third market independent insurance",
        [
          v.getInitializeMarketReservesInstruction({
            governance,
            protocol,
            domain,
            market,
            mint,
            insuranceAuthority,
            insuranceVault,
            insurance,
            fees,
            settlement,
          }),
          v.getTopUpInsuranceInstruction({
            funder: base.signer,
            domain,
            market,
            mint,
            insuranceAuthority,
            insuranceVault,
            insurance,
            source: base.source.address,
            amount: 1n,
          }),
        ],
        [governance, base.signer],
      );
    }
    await h.send(
      "configure portfolio market " + id,
      [
        v.getInitializeExposureBudgetInstruction({
          governance,
          protocol,
          market,
          budget,
          maximum: 4n,
          makerStressBps: 200,
        }),
        v.getConfigureRiskLayoutInstruction({
          governance,
          protocol,
          market,
          layout,
          shards: 16,
          tickWidth: 1_000_000_000_000n,
          cohortBaseCap: 20n,
        }),
      ],
      [governance],
    );
    await h.send(
      "publish additional market quote " + id,
      [
        m.getCreateBookInstruction(
          {
            owner: base.signer,
            book: maker.book,
            price: maker.price,
            capital: maker.position,
            domain,
            market,
            id: maker.id,
            shape: {
              ...shape,
              longCap: 8n,
              shortCap: 8n,
              bids: expanded,
              asks: expanded,
            },
            updater: base.signer.address,
            expiry: 1_000_000n,
          },
          { programAddress: base.producer },
        ),
        publish(maker, 0n, BigInt(100 + id)),
      ],
      [base.signer],
    );
    await h.send(
      "commit additional funded capital " + id,
      [
        v.getOpenMakerLaneInstruction({
          governance,
          owner: base.signer,
          protocol,
          registration: base.registration,
          margin: base.margin,
          market,
          budget,
          position: maker.position,
          lane: maker.lane,
          producer: base.producer,
          programData: base.programData,
          book: maker.book,
          price: maker.price,
          amount: 600n,
          baseLimit: 4n,
        }),
        v.getPreparePositionRecordInstruction({
          payer,
          layout,
          margin: base.margin,
          position: maker.position,
          record: maker.record,
        }),
      ],
      [governance, base.signer],
    );
    await h.send(
      "activate additional funded market " + id,
      [
        await activateFundedMarket({
          governance,
          protocol,
          domain,
          market,
          marketState: x.state,
          risk: x.risk,
          insurance,
          fees,
          budget,
          layout,
          revision: v.getMarketStateDecoder().decode(await read(x.state))
            .revision,
        }),
      ],
      [governance],
    );
    const side = id === 1 ? "long" : "short";
    await prepare({
      market: id,
      side,
      shard: maker.shard,
      index: side === "long" ? -1n : 0n,
    });
  }
  const initial = await Promise.all(
    markets.map(async (x) => (await pos(x.maker.position)).core),
  );
  const moveMark = async (id: number, price: bigint) => {
    const x = markets[id],
      src = oracle.getLocalMarkDecoder().decode(await read(x.feed));
    await h.send(
      "publish portfolio mark " + id,
      [
        oracle.getPublishInstruction({
          authority: reporter,
          feed: x.feed,
          expected: src.sequence,
          price: price * 1_000_000n,
          confidence: 0n,
        }),
      ],
      [reporter],
    );
    await h.send("authenticate portfolio mark " + id, [
      refreshPortfolioMark({
        domain,
        funding: x.funding,
        market: x.market,
        marketState: x.state,
        risk: x.risk,
        feed: x.feed,
      }),
    ]);
  };
  const trade = async (id: number, buy: boolean, anchor: bigint) => {
    const x = markets[id],
      side = id === 1 ? "long" : "short";
    const otherMarkets = (await ma()).slots
      .filter((s) => s.market !== id)
      .map((s) => markets[s.market]);
    const ix = await order(
      buy,
      1n,
      buy ? anchor + 1n : anchor - 1n,
      [1n],
      true,
      [
        {
          market: id,
          side,
          shard: x.maker.shard,
          index: side === "long" ? -1n : 0n,
        },
      ],
      {
        marketId: id,
        crossMargin: user,
        nominees: [x.maker],
        structural: id === 0 ? 2n : 1n,
        otherMarkets,
      },
    );
    await h.send("portfolio " + (buy ? "buy " : "sell ") + id, [ix], [owner]);
  };
  const verify = async () => {
    const userState = await ma(),
      led = await cl();
    assert.equal(
      await token(vault),
      led.activeAtoms + led.feeAtoms + led.settlementAtoms + 7n,
    );
    const byMarket = new Map(userState.slots.map((s) => [s.market, s]));
    let sumPool = 0n;
    for (const x of markets) {
      const leg = byMarket.get(x.id),
        maker = (await pos(x.maker.position)).core,
        before = initial[x.id],
        mark = v.getMarketRiskEntryDecoder().decode(await read(x.risk)),
        sb = await settle(x.id);
      const value = (l: typeof maker) =>
        l.q * (mark.price * quoteUnits.perPriceSubatom - mark.fundingIndex) -
        l.basis +
        l.trading +
        l.funding +
        l.checkpoint;
      assert.equal((leg?.q ?? 0n) + maker.q, before.q);
      assert.equal(
        (leg ? value(leg) : 0n) + value(maker) - value(before),
        sb.poolSubatoms,
      );
      sumPool += sb.poolSubatoms + sb.dustSubatoms;
    }
    assert.equal(sumPool, led.settlementAtoms * SCALE);
  };
  const crossDiscovery = process.env.RIVALT_V03_CROSS_CANDIDATES === "1"
    ? checkCrossSnapshots(rpc,main.flush,dir,user,markets) : undefined;
  await trade(0, true, 99n);
  await verify();
  if (crossDiscovery) assert.deepEqual((await crossDiscovery.check("one live leg")).dependencies,[0]);
  await trade(1, false, 101n);
  await verify();
  if (crossDiscovery) assert.deepEqual((await crossDiscovery.check("add ETH short")).dependencies,[0,1]);
  await trade(2, true, 102n);
  await verify();
  assert.deepEqual(
    (await ma()).slots.map((s) => s.q),
    [1n, -1n, 1n],
  );
  assert.equal((await ma()).cash, 60n);
  if (crossDiscovery) {
    for (const [id,price] of [99n,101n,102n].entries()) await moveMark(id,price);
    const atEntry=await crossDiscovery.check("refresh all three legs at entry",true);
    assert.equal(atEntry.kind,"clear");
    assert.equal(atEntry.normalSurplusBps,449000n*SCALE);
    await moveMark(0,79n);
    const dip=await crossDiscovery.check("persistent BTC breach with healthy shared margin");
    assert.equal(dip.kind,"breached-leg");
    assert.deepEqual(dip.hints,[0]);
    assert.equal(dip.normalSurplusBps,259000n*SCALE);
    assert.deepEqual(crossDiscovery.index.affected(1),[user]);
    await moveMark(1,145n);
    const adverse=await crossDiscovery.check("other market turns the portfolio unhealthy");
    assert.equal(adverse.kind,"exact-breach");
    assert.equal(adverse.normalSurplusBps,-203000n*SCALE);
    assert(adverse.hints.includes(0));
  }
  for (const [id, p] of [
    [0, 80n],
    [1, 80n],
    [2, 100n],
  ] as const)
    await moveMark(id, p);
  const withd = (amount: bigint, ids = [0, 1, 2], pools: number[] = []) => {
    const ix = v.getWithdrawInstruction({
      owner,
      domain,
      margin: user,
      ledger,
      mint,
      vaultAuthority,
      vault,
      wallet,
      amount,
    });
    return withWithdrawalAccounts(
      ix,
      ids.map((id) => ({
        ...markets[id],
        settlement: pools.includes(id) ? markets[id].settlement : undefined,
      })),
    );
  };
  const track = [
    user,
    vault,
    wallet,
    ledger,
    ...markets.map((x) => x.settlement),
  ];
  const refuse = async (label: string, ix: Instruction[], err: number) => {
    const before = await Promise.all(track.map(read));
    await h.send("portfolio refuse " + label, ix, [owner], err);
    assert.deepEqual(await Promise.all(track.map(read)), before);
  };
  await verifyPortfolioFreshness(
    rpc,
    dir,
    domain,
    markets,
    withd(1n),
    payer,
    owner,
    reporter,
  );
  await refuse("missing ETH snapshot", [withd(1n, [0, 2])], 6027);
  await refuse("withdrawal above exact capacity", [withd(14n)], 6012);
  const walletBefore = await token(wallet);
  await h.send("portfolio withdraw at dip", [withd(13n)], [owner]);
  assert.equal((await ma()).cash, 47n);
  assert.equal(await token(wallet), walletBefore + 13n);
  assert.deepEqual(
    (await ma()).slots.map((s) => s.basis),
    [99n, -101n, 102n].map((n) => n * SCALE),
  );
  await verify();
  await moveMark(1, 130n);
  await refuse("adverse hedge withdrawal", [withd(1n)], 6012);
  await moveMark(0, 99n);
  await moveMark(1, 110n);
  await moveMark(2, 102n);
  const eth = markets[1].maker;
  await h.send(
    "reprice close for realized ETH debt",
    [publish(eth, 1n, 110n)],
    [eth.signer],
  );
  await trade(1, true, 110n);
  await verify();
  assert.equal((await ma()).slots[1].trading, -9n * SCALE);
  if (crossDiscovery) {
    const flat=await crossDiscovery.check("closed ETH retains nine atoms of debt");
    assert.deepEqual(flat.dependencies,[0,1,2]);
    assert.equal(flat.allocations.has(1),false);
    assert.deepEqual(crossDiscovery.index.affected(1),[user]);
  }
  await refuse("missing realized ETH collection", [withd(1n)], 6027);
  await refuse(
    "late refusal after collection",
    [withd(1n, [0, 1, 2], [1]), withd(999n)],
    6012,
  );
  const pre = await cl();
  await h.send(
    "portfolio collect flat ETH debt and withdraw",
    [withd(1n, [0, 1, 2], [1])],
    [owner],
  );
  await verify();
  assert.equal((await settle(1)).poolSubatoms, 9n * SCALE);
  assert.equal((await ma()).cash, 36n);
  assert.equal((await cl()).activeAtoms, pre.activeAtoms - 10n);
  assert.equal((await ma()).slots[1].trading, 0n);
  if (crossDiscovery) {
    const settled=await crossDiscovery.check("collected flat ETH leaves the dependency set");
    assert.deepEqual(settled.dependencies,[0,2]);
    assert.deepEqual(crossDiscovery.index.affected(1),[]);
  }
  const walletAfter = await token(wallet);
  const isoRoot = await root(owner.address, 24),
    isolated = await ip(isoRoot),
    isoRecord = await rec(isolated);
  const isoPage: RiskPage = {
    market: 0,
    side: "long",
    shard: await isolatedPositionShard(isolated, 0, riskShards, clearingSchema),
    index: 0n,
  };
  const page = await riskPageAddress(isoPage);
  if (!(await h.read(page))) await prepare(isoPage);
  await h.send(
    "fund independent withdrawal example",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: isoRoot,
        id: 24,
        mode: 0,
      }),
      v.getCreateIsolatedPositionInstruction({
        owner,
        margin: isoRoot,
        market,
        position: isolated,
        subId: 0,
      }),
      deposit(owner, wallet, isoRoot, 31n),
      v.getMoveIsolatedCashInstruction({
        owner,
        margin: isoRoot,
        position: isolated,
        amount: 31n,
        toPosition: true,
      }),
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin: isoRoot,
        position: isolated,
        record: isoRecord,
      }),
    ],
    [owner],
  );
  const maker = makers[2],
    published = m.getPriceDecoder().decode(await read(maker.price));
  await h.send(
    "offer independent isolated example at 100",
    [
      m.getPublishInstruction(
        {
          actor: maker.signer,
          book: maker.book,
          price: maker.price,
          expectedEpoch: 2n,
          expectedSequence: published.sequence,
          anchor: 100n,
        },
        { programAddress: maker.producer },
      ),
    ],
    [maker.signer],
  );
  await moveMark(0, 100n);
  const open = await order(
    true,
    1n,
    101n,
    [1n],
    false,
    [isoPage, at("short", maker.shard)],
    {
      nominees: [maker],
      structural: 2n,
      isolatedMargin: isoRoot,
      isolatedPosition: isolated,
    },
  );
  await h.send("portfolio isolated open at 100", [open], [owner]);
  await moveMark(0, 95n);
  const release = (amount: bigint, pages: Address[], signer = owner) =>
    withWithdrawalAccounts(
      v.getReleasePositionCashInstruction({
        owner: signer,
        domain,
        margin: isoRoot,
        position: isolated,
        layout,
        record: isoRecord,
        ledger,
        amount,
      }),
      [{ id: 0, state: marketState, risk }],
      pages,
    );
  const external = (amount: bigint) =>
    v.getWithdrawInstruction({
      owner,
      domain,
      margin: isoRoot,
      ledger,
      mint,
      vaultAuthority,
      vault,
      wallet,
      amount,
    });
  track.push(isolated, isoRoot, isoRecord, page);
  const protectedBefore = await Promise.all(track.map(read));
  await h.send(
    "portfolio refuse foreign isolated owner",
    [release(1n, [page], base.signer)],
    [base.signer],
    "InvalidSeeds",
  );
  assert.deepEqual(await Promise.all(track.map(read)), protectedBefore);
  await refuse(
    "isolated open loss above admission",
    [release(16n, [page])],
    6012,
  );
  await refuse("missing isolated cash-change page", [release(15n, [])], 6022);
  const recBefore = v.getExecutionRecordDecoder().decode(await read(isoRecord));
  const cell = 41 + recBefore.offset * 60;
  const before = Buffer.from(await read(page)),
    initialWallet = await token(wallet);
  await h.send(
    "portfolio isolated release and withdraw 15",
    [release(15n, [page]), external(15n)],
    [owner],
  );
  const after = Buffer.from(await read(page));
  const recAfter = v.getExecutionRecordDecoder().decode(await read(isoRecord));
  assert.deepEqual(
    [
      recAfter.pageId,
      recAfter.offset,
      recAfter.incarnation,
      recAfter.cohortGeneration,
    ],
    [
      recBefore.pageId,
      recBefore.offset,
      recBefore.incarnation,
      recBefore.cohortGeneration,
    ],
  );
  assert.deepEqual(after.subarray(0, cell + 28), before.subarray(0, cell + 28));
  const attributed = clearingSchema >= 4 ? 41 + 64 * 60 + 8 * recBefore.offset : before.length;
  assert.deepEqual(after.subarray(cell + 60, attributed), before.subarray(cell + 60, attributed));
  if (clearingSchema >= 4) {
    assert.equal(before.readBigUInt64LE(attributed) - after.readBigUInt64LE(attributed), 15n);
    assert.deepEqual(after.subarray(attributed + 8), before.subarray(attributed + 8));
  }
  writeFileSync(
    dir + "/same-cell-withdrawal.json",
    JSON.stringify({
      members: before.readUInt32LE(cell),
      offset: recBefore.offset,
      generation: String(recAfter.cohortGeneration),
      unchangedBytes: before.length - 32 - (clearingSchema >= 4 ? 8 : 0),
      amount: "15",
    }),
  );
  assert.equal(
    i128(after, cell + 44, false) - i128(before, cell + 44, false),
    -15n * (clearingSchema >= 3 ? SCALE : 1n),
  );
  assert.equal(
    i128(after, cell + 28, true) - i128(before, cell + 28, true),
    15n * SCALE,
  );
  const dip = await pos(isolated);
  assert.deepEqual(
    [dip.cash, dip.core.basis, dip.core.trading],
    [15n, 100n * SCALE, 0n],
  );
  assert.equal(await token(wallet), initialWallet + 15n);
  await moveMark(0, 100n);
  await h.send(
    "portfolio isolated rebound withdraw 5",
    [release(5n, [page]), external(5n)],
    [owner],
  );
  assert.equal((await pos(isolated)).cash, 10n);
  assert.equal(await token(wallet), initialWallet + 20n);

  const distressed = await root(owner.address, 25),
    distressedRecord = await rec(distressed),
    sol = markets[2];
  await h.send(
    "fund below-IM reduction case",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: distressed,
        id: 25,
        mode: 1,
      }),
      deposit(owner, wallet, distressed, 24n),
      v.getPrepareCrossRecordInstruction({
        payer,
        margin: distressed,
        record: distressedRecord,
      }),
    ],
    [owner],
  );
  const covered: RiskPage[] = [
    { market: 2, side: "short", shard: sol.maker.shard, index: 0n },
  ];
  const distressedOrder = (buy: boolean, lots: bigint, limit: bigint) =>
    order(buy, lots, limit, [lots], true, covered, {
      marketId: 2,
      crossMargin: distressed,
      nominees: [sol.maker],
      structural: 1n,
    });
  const opening = await distressedOrder(true, 2n, 205n);
  await h.send(
    "portfolio open two SOL before adverse mark",
    [opening],
    [owner],
  );
  await moveMark(2, 91n);
  const risky = async () => getV03MarginDecoder(clearingSchema).decode(await read(distressed));
  track.push(
    distressed,
    distressedRecord,
    sol.maker.position,
    sol.maker.lane,
    await riskPageAddress(covered[0]),
  );
  assert.equal((await risky()).cash, 23n);
  await h.send(
    "publish insufficient reduction price",
    [publish(sol.maker, 1n, 85n)],
    [sol.maker.signer],
  );
  await refuse(
    "reduction creating unfunded debt",
    [await distressedOrder(false, 1n, 84n)],
    6026,
  );
  await h.send(
    "publish at adverse mark",
    [publish(sol.maker, 2n, 91n)],
    [sol.maker.signer],
  );
  await h.send(
    "portfolio improve maintenance below IM",
    [await distressedOrder(false, 1n, 90n)],
    [owner],
  );
  const reduced = await risky(),
    solLeg = reduced.slots[0];
  assert.deepEqual(
    [solLeg.q, solLeg.basis, solLeg.trading, reduced.cash],
    [1n, 102n * SCALE, -11n * SCALE, 22n],
  );
  // Face equity changes from 1 to 0 after the fee. Exact maintenance surplus improves
  // from -8.10 to -4.55 while initial margin is still unmet.
  assert.equal(
    reduced.cash * SCALE +
      solLeg.q * 91n * SCALE -
      solLeg.basis +
      solLeg.trading,
    0n,
  );
  const fractional = await root(owner.address, 26),
    fractionRecord = await rec(fractional),
    ethMarket = markets[1];
  const shortPage: RiskPage = {
    market: 1,
    side: "short",
    shard: eth.shard,
    index: 0n,
  };
  await prepare(shortPage);
  await h.send(
    "fund open fractional withdrawal account",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: fractional,
        id: 26,
        mode: 1,
      }),
      deposit(owner, wallet, fractional, 45n),
      v.getPrepareCrossRecordInstruction({
        payer,
        margin: fractional,
        record: fractionRecord,
      }),
    ],
    [owner],
  );
  await moveMark(1, 100n);
  const fractionOrder = (buy: boolean, price: bigint) =>
    order(buy, 1n, price + (buy ? 1n : -1n), [1n], true, [shortPage], {
      marketId: 1,
      crossMargin: fractional,
      nominees: [eth],
      structural: 1n,
    });
  for (const [seq, price, buy] of [
    [2n, 100n, true],
    [3n, 101n, true],
    [4n, 100n, false],
  ] as const) {
    await h.send(
      "publish fractional cost slice " + seq,
      [publish(eth, seq, price)],
      [eth.signer],
    );
    const ix = await fractionOrder(buy, price);
    await h.send("portfolio fractional cost slice " + seq, [ix], [owner]);
  }
  const fractionalState = async () =>
    getV03MarginDecoder(clearingSchema).decode(await read(fractional));
  const slice = (await fractionalState()).slots[0];
  assert.deepEqual(
    [slice.q, slice.basis, slice.trading],
    [
      1n,
      100_500_000n * quoteUnits.perPriceSubatom,
      -500_000n * quoteUnits.perPriceSubatom,
    ],
  );
  const fracWithdraw = (amount: bigint) =>
    withWithdrawalAccounts(
      v.getWithdrawInstruction({
        owner,
        domain,
        margin: fractional,
        ledger,
        mint,
        vaultAuthority,
        vault,
        wallet,
        amount,
      }),
      [
        {
          id: 1,
          state: ethMarket.state,
          risk: ethMarket.risk,
          settlement: ethMarket.settlement,
        },
      ],
    );
  track.push(fractional);
  await refuse(
    "fractional debt and open loss both enter admission",
    [fracWithdraw(31n)],
    6012,
  );
  const claimsBefore = await settle(1),
    ledgerBefore = await cl(),
    walletAtFraction = await token(wallet);
  await h.send(
    "portfolio collect fractional realized debt on open leg",
    [fracWithdraw(30n)],
    [owner],
  );
  const paid = await fractionalState(),
    claimsAfter = await settle(1),
    ledgerAfter = await cl();
  assert.deepEqual(
    [paid.cash, paid.slots[0].q, paid.slots[0].basis, paid.slots[0].trading],
    [11n, 1n, 100_500_000n * quoteUnits.perPriceSubatom, 0n],
  );
  assert.equal(
    claimsAfter.poolSubatoms - claimsBefore.poolSubatoms,
    500_000n * quoteUnits.perPriceSubatom,
  );
  assert.equal(
    claimsAfter.dustSubatoms - claimsBefore.dustSubatoms,
    500_000n * quoteUnits.perPriceSubatom,
  );
  assert.equal(ledgerAfter.settlementAtoms - ledgerBefore.settlementAtoms, 1n);
  assert.equal(ledgerBefore.activeAtoms - ledgerAfter.activeAtoms, 31n);
  assert.equal(await token(wallet), walletAtFraction + 30n);
  return {
    user,
    isolated,
    isoRoot,
    fractional,
    walletBefore,
    walletAfter,
    marketPool: 9n * SCALE,
  };
}

async function captureRiskPages(name: string) {
  if (process.env.RIVALT_V03_RISK_REPLAY !== "1") return;
  await main.flush();
  const response = await rpc.call("getProgramAccounts", [
    program,
    {
      commitment: "finalized",
      encoding: "base64",
      withContext: true,
      filters: [{ dataSize: v03RiskPageSize(clearingSchema) }],
    },
  ]);
  assert(response.value.length > 0);
  writeFileSync(
    dir + "/risk-pages-" + name + ".json",
    JSON.stringify(response),
  );
}

async function effectiveFees() {
  const posted = v.getFeeLaneDecoder().decode(await read(fees));
  if(clearingSchema!==7) return {...posted,pending:0n};
  const counters=await Promise.all((await marketFeeCounters(market)).map(async k => unified.getFeeCounterDecoder().decode(await read(k))));
  return effectiveMarketFees(posted,counters);
}
async function reconcile(label: string) {
  const positions = await Promise.all(
    [traderPos, ...makers.map((m) => m.position)].map(async (key) =>
      getV03IsolatedDecoder(clearingSchema).decode(await read(key)),
    ),
  );
  const crossAccount = getV03MarginDecoder(clearingSchema).decode(await read(cross)),
    cl = v.getCashLedgerDecoder().decode(await read(ledger)),
    fs = await effectiveFees();
  const mark = v.getMarketRiskEntryDecoder().decode(await read(risk));
  const all = [...positions.map((ip) => ip.core), ...crossAccount.slots];
  const sum = (a: bigint[]) => a.reduce((x, y) => x + y, 0n);
  assert.equal(sum(all.map((l) => l.q)), 0n, label);
  assert.equal(
    sum(
      all.map(
        (l) =>
          l.q * mark.price * quoteUnits.perPriceSubatom -
          l.basis +
          l.trading +
          l.funding +
          l.checkpoint -
          l.q * mark.fundingIndex,
      ),
    ),
    0n,
    label,
  );
  const rootCash = await Promise.all(
    [traderMargin, ...makers.map((m) => m.margin)].map(
      async (k) => getV03MarginDecoder(clearingSchema).decode(await read(k)).cash,
    ),
  );
  assert.equal(
    sum(positions.map((p) => p.cash)) + crossAccount.cash + sum(rootCash),
    cl.activeAtoms - fs.pending,
    label,
  );
  assert.equal(cl.feeAtoms + fs.pending, fs.insuranceAtoms + fs.protocolAtoms, label);
  assert.equal(await token(vault), cl.activeAtoms + cl.feeAtoms + 7n, label);
  await checkTickCells(label, positions, [traderRecord, ...makers.map(m => m.record)], pageKeys, fillTickWidth);
  return {
    q: positions.map((p) => p.core.q),
    cash: positions.map((p) => p.cash),
    fees: cl.feeAtoms + fs.pending,
    packed: crossAccount.slots.map((s) => s.q),
  };
}
async function checkTickCells(label: string, positions: Array<ReturnType<ReturnType<typeof getV03IsolatedDecoder>["decode"]>>, refs: Address[], checkedPages: Address[], width: bigint) {
  const members = new Map<
    string,
    { count: number; q: bigint; w: bigint; cash: bigint; gen: bigint }
  >();
  for (const [i, p] of positions.entries()) {
    const r = v.getExecutionRecordDecoder().decode(await read(refs[i]));
    assert.equal(r.indexed, Number(p.core.q !== 0n), label);
    if (!r.indexed) continue;
    const q = p.core.q,
      w =
        p.core.basis -
        (p.cash * SCALE + p.fundedRemainder) -
        p.core.trading -
        p.core.funding -
        p.core.checkpoint;
    const d =
        (q < 0n ? -q : q) * width * quoteUnits.perPriceSubatom,
      n = q < 0n ? -w : w;
    const tick = n / d - (n % d < 0n ? 1n : 0n);
    const offset = Number(((tick % 64n) + 64n) % 64n);
    assert.equal(r.pageId, (tick - BigInt(offset)) / 64n);
    assert.equal(r.offset, offset);
    assert.equal(r.side, Number(q < 0n));
    assert.equal(r.shard, await isolatedPositionShard(r.financial, 0, riskShards, clearingSchema), label);
    const key = await riskPageAddress({
      market: 0,
      side: q < 0n ? "short" : "long",
      shard: r.shard,
      index: r.pageId,
    });
    assert(checkedPages.includes(key), "occupied page absent from the reconciliation set");
    const previous = members.get(key + "/" + offset);
    if (previous) assert.equal(previous.gen, r.cohortGeneration, label);
    members.set(key + "/" + offset, {
      count: (previous?.count ?? 0) + 1,
      q: (previous?.q ?? 0n) + q,
      w: (previous?.w ?? 0n) + w,
      cash: (previous?.cash ?? 0n) + (clearingSchema >= 3 ? p.cash * SCALE + p.fundedRemainder : p.cash),
      gen: r.cohortGeneration,
    });
  }
  for (const key of checkedPages) {
    const b = Buffer.from(await read(key)),
      header = v.getRiskTickPageDecoder().decode(b);
    for (let off = 0; off < 64; off++) {
      const ex = members.get(key + "/" + off);
      const start = 41 + 60 * off;
      assert.equal(Boolean(header.occupied & (1n << BigInt(off))), Boolean(ex));
      assert.deepEqual(
        [
          b.readUInt32LE(start),
          i128(b, start + 12, true),
          i128(b, start + 28, true),
          i128(b, start + 44, false),
        ],
        [ex?.count ?? 0, ex?.q ?? 0n, ex?.w ?? 0n, ex?.cash ?? 0n],
        label,
      );
      if (ex) assert.equal(b.readBigUInt64LE(start + 4), ex.gen);
    }
  }
}

async function nativeOrders() {
  const users: NativeTrader[] = [];
  const matched = process.env.RIVALT_MATCHED_MENUS === "1";
  const quantity = matched ? 6n : 1n;
  const fund = 1001n * quantity;
  const offered = matched ? discoverUnified({
    quantity, buy: true, maxFee: 1n, allInLimit: 625n, grossLimit: 624n,
    makers: makers.map((m, i) => ({ id: m.id, minimum: 1n, maximum: quantity,
      quantityHints: [1n, 2n, 3n, 4n, 5n], executableGross: lots => lots * amounts[i] })),
    admitsTrader: () => true, // Test vectors only. Clearing rechecks both funded parties.
  }) : null;
  if (offered) {
    assert(clearingSchema === 7 && process.env.RIVALT_V03_SCALING !== "1");
    assert.equal(offered.menu.length, 16);
    assert.deepEqual(offered.nominees, makers.map(m => m.id));
  }
  const scaling = process.env.RIVALT_V03_SCALING === "1";
  const width = v.getRiskLayoutDecoder().decode(await read(layout)).tickWidth;
  for (let i = 0; i < 8; i++) {
    const signer = await fixtureKey("native-order-wallet-" + i),
      source = await fixtureKey("native-order-token-" + i);
    const margin = await root(signer.address, 0),
      position = await ip(margin),
      record = await rec(position);
    const shard = await isolatedPositionShard(
      position,
      0,
      riskShards,
      clearingSchema,
    );
    await h.send(
      "native create funded wallet " + i,
      [
        getTransferSolInstruction({
          source: payer,
          destination: signer.address,
          amount: 50000000n,
        }),
        getCreateAccountInstruction({
          payer,
          newAccount: source,
          space: 165n,
          lamports: await h.rent(165),
          programAddress: TOKEN_PROGRAM_ADDRESS,
        }),
        getInitializeAccount3Instruction({
          account: source.address,
          mint,
          owner: signer.address,
        }),
        getMintToInstruction({
          mint,
          token: source.address,
          mintAuthority: payer,
          amount: fund,
        }),
      ],
      [source],
    );
    await h.send(
      "native open and deposit " + i,
      [
        v.getCreateMarginInstruction({
          owner: signer,
          domain,
          margin,
          id: 0,
          mode: 0,
        }),
        v.getCreateIsolatedPositionInstruction({
          owner: signer,
          margin,
          market,
          position,
          subId: 0,
        }),
        deposit(signer, source.address, margin, fund),
        v.getMoveIsolatedCashInstruction({
          owner: signer,
          margin,
          position,
          amount: fund,
          toPosition: true,
        }),
        v.getPreparePositionRecordInstruction({
          payer,
          layout,
          margin,
          position,
          record,
        }),
      ],
      [signer],
    );
    const long = at("long", shard);
    if (!(await h.read(await riskPageAddress(long)))) await prepare(long);
    if (scaling) {
      const positive = { ...long, index: 0n };
      if (!(await h.read(await riskPageAddress(positive)))) await prepare(positive);
    }
    users.push({ signer, margin, position, record, shard });
  }
  for (const maker of makers) {
    const short = at("short", maker.shard);
    if (!(await h.read(await riskPageAddress(short)))) await prepare(short);
  }
  const shift = process.env.RIVALT_VENUE_SHIFT === "1";
  if (shift) {
    assert(matched && process.env.RIVALT_VENUE_FIRM === "1");
    assert(offered!.menu.slice(0, 8).some(v => v[1] === quantity));
  }
  const landed = shift ? [103n, 99n, 104n] : amounts;
  const reprice = async () => {
    const maker = makers[0];
    const old = m.getPriceDecoder().decode(await read(maker.price));
    await h.send("move first ask after all eight signatures", [
      publish(maker, old.sequence, landed[0]),
    ], [maker.signer]);
  };
  const checkedKeys = [...new Set(await Promise.all([...users.flatMap(u=>scaling ? [at("long",u.shard), {...at("long",u.shard),index:0n}] : [at("long",u.shard)]), ...makers.map(m=>at("short",m.shard))].map(riskPageAddress)))];
  const build = async (u: NativeTrader, i: number, kind: FillBurst) => {
    const menu = kind === "menu-8" ? 8 : kind === "menu-16" ? 16 : 0;
    const nominated =
      kind === "jit-three-candidates" || menu
        ? makers
        : [makers[kind === "explicit-three-lanes" ? i % 3 : 0]];
    let traderPages = [at("long", u.shard)];
    if (scaling) {
      const position = getV03IsolatedDecoder(clearingSchema).decode(await read(u.position));
      const membership = v.getExecutionRecordDecoder().decode(await read(u.record));
      const plan = prepareIsolatedPages([{
        market: 0, shard: u.shard, width,
        position: { ...position.core, cash: position.cash, fundedRemainder: position.fundedRemainder },
        oldPage: membership.indexed ? { ...traderPages[0], index: membership.pageId } : undefined,
        delta: [1n, 1n], price: [98_000_000n, 104_000_000n], funding: [0n, 0n], feeCeiling: 1n,
      }], 2, clearingSchema);
      assert(plan.kind === "prepared");
      traderPages = plan.pages;
    }
    return order(
      true,
      quantity,
      matched ? 625n : 105n,
      kind === "jit-three-candidates" || menu ? undefined : [quantity],
      false,
      [...traderPages, ...nominated.map((m) => at("short", m.shard))],
      {
        menu: menu ? { kind: "bestOfMenu", grossLimit: 624n, generations: [0n, 0n, 0n],
          vectors: offered!.menu.slice(0, menu) } : undefined,
        traderSigner: u.signer,
        isolatedMargin: u.margin,
        isolatedPosition: u.position,
        nominees: nominated,
      },
    );
  };
  const renew = async () => {
    for (const [i, maker] of makers.entries()) {
      const old = m.getPriceDecoder().decode(await read(maker.price));
      await h.send(
        "native refresh " + i,
        [publish(maker, old.sequence, amounts[i])],
        [maker.signer],
      );
    }
  };
  const mixed = process.env.RIVALT_V03_NATIVE_MIXED === "1" ? await (await import("./v03-native-mixed.js")).prepareMixed(settlementHarness()) : undefined;
  const before = v.getCashLedgerDecoder().decode(await read(ledger)),
    physical = await token(vault);
  const providerLots = makers.map(() => 0n),
    providerCost = makers.map(() => 0n),
    cost = users.map(() => 0n);
  let wave = 0n;
  const verify = async (kind: FillBurst, winners: number[]) => {
    wave++;
    for (const [i, winner] of winners.entries()) {
      cost[i] += quantity * landed[winner] * SCALE;
      providerLots[winner] += quantity;
      providerCost[winner] += quantity * landed[winner] * SCALE;
      const ip = getV03IsolatedDecoder(clearingSchema).decode(await read(users[i].position));
      assert.deepEqual(
        [ip.core.q, ip.core.basis, ip.core.trading, ip.core.funding, ip.cash],
        [quantity * wave, cost[i], 0n, 0n, fund - wave],
        kind,
      );
    }
    for (const [i, maker] of makers.entries()) {
      const position = getV03IsolatedDecoder(clearingSchema)
        .decode(await read(maker.position));
      assert.deepEqual(
        [
          position.core.q,
          position.core.basis,
          position.core.trading,
          position.core.funding,
          position.cash,
        ],
        [-providerLots[i], -providerCost[i], 0n, 0n, 100000n],
        kind,
      );
    }
    const cl = v.getCashLedgerDecoder().decode(await read(ledger)),
      fees = wave * BigInt(users.length);
    if(clearingSchema===7){
      const counters=await Promise.all((await marketFeeCounters(market)).map(async key=>unified.getFeeCounterDecoder().decode(await read(key))));
      assert.equal(counters.reduce((s,c)=>s+c.pendingAtoms,0n),fees);
      assert.equal(counters.reduce((s,c)=>s+c.pendingFills,0n),fees);
      assert.deepEqual(cl,before);
    }else{
      assert.equal(cl.activeAtoms, before.activeAtoms - fees);
      assert.equal(cl.feeAtoms, before.feeAtoms + fees);
    }
    assert.equal(cl.settlementAtoms, before.settlementAtoms);
    assert.equal(await token(vault), physical);
    const parties = [...users, ...makers];
    const isolated = await Promise.all(parties.map(async party => getV03IsolatedDecoder(clearingSchema).decode(await read(party.position))));
    await checkTickCells(kind, isolated, parties.map(p => p.record), checkedKeys, width);
    if (matched) writeFileSync(dir + "/native/" + kind + "-economics.json", JSON.stringify({
      quantity, allInLimit: 625n, fee: 1n, makerLots: providerLots,
      charged: winners.map(i => landed[i] * quantity + 1n), shifted: shift,
      preview: offered!.best!.allIn, poolDelta: cl.settlementAtoms - before.settlementAtoms,
      makers: makers.map(m => m.id),
    }, (_, value) => typeof value === "bigint" ? String(value) : value));
  };
  if (mixed) {
    await mixed.run(users,(user,i)=>build(user,i,"jit-three-candidates"),renew,()=>verify("jit-three-candidates",users.map(()=>0)));
    return;
  }
  const listingId = v.getDomainDecoder().decode(await read(domain)).nextMarket;
  const newMarket = await k("market", num(listingId)), newState = await k("mstate", num(listingId));
  const listing = process.env.RIVALT_V03_SCALING === "1" ? {
    signer: governance,
    instruction: v.getListMarketInstruction({governance,protocol,domain,market:newMarket,marketState:newState,id:listingId,crossEligible:1}),
    async verify() {
      const created = v.getMarketDecoder().decode(await read(newMarket));
      assert.deepEqual([created.id, created.domain, created.version], [listingId,domain,clearingSchema]);
      assert.equal(v.getDomainDecoder().decode(await read(domain)).nextMarket,listingId+1);
      assert.equal(v.getMarketStateDecoder().decode(await read(newState)).status,0);
    },
  } : undefined;
  await measureNativeFills(
    dir,
    users,
    build,
    renew,
    verify,
    makers.map((m) => [m.lane, m.position, m.record]),
    listing,
    shift ? reprice : undefined,
  );
  if(clearingSchema===7) await qualifyFirmExecution(users[0]);
}

async function qualifyFirmExecution(user: NativeTrader) {
  const slot = BigInt(await rpc.call("getSlot", [{ commitment: "confirmed" }]));
  const noms: Array<Maker & { firmPublication: Address }> = [];
  const publications: Parameters<typeof unified.getPublishBindingInstruction>[0]["terms"][] = [];
  for (const [i, maker] of makers.slice(0, 2).entries()) {
    const publication = await firmPublicationAddress(maker.lane);
    const family = i + 1;
    const side = [{ end: 4000, offset: 0, slope: 0 }];
    const terms = {
      updater: maker.signer.address,
      anchor: BigInt(100 + i),
      expirySlot: slot + 1500n,
      expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 600n,
      terms: {
        family,
        ttlSlots: 800,
        longCap: 4000n,
        shortCap: 4000n,
        bids: side,
        asks: side,
      },
    };
    await h.send(
      "enroll binding family " + family,
      [
        unified.getEnrollBindingInstruction({
          governance,
          owner: maker.signer,
          protocol,
          registration: maker.registration,
          lane: maker.lane,
          publication,
          terms,
        }),
      ],
      [governance, maker.signer],
    );
    publications.push(terms);
    noms.push({ ...maker, firmPublication: publication });
  }
  const coverage = [
    at("long", user.shard),
    ...noms.map((m) => at("short", m.shard)),
  ];
  const options = {
    traderSigner: user.signer,
    isolatedMargin: user.margin,
    isolatedPosition: user.position,
    nominees: noms,
    menu: {
      kind: "bestOfMenu" as const,
      grossLimit: 250n,
      generations: [1n, 1n],
      vectors: [[1n, 1n, 0n]],
    },
  };
  let ix = await order(true, 2n, 250n, undefined, false, coverage, options);
  const pos = async () =>
    getV03IsolatedDecoder(7).decode(await read(user.position));
  const before = await pos();
  const depth = async () =>
    Promise.all(
      noms.map(
        async (m) =>
          v.getMakerLaneDecoder().decode(await read(m.lane)).consumedAsk,
      ),
    );
  const old = await depth();
  const first = noms[0];
  const repr = (who: Keypair, expected: bigint, anchor: bigint) =>
    unified.getRepriceBindingInstruction({
      signer: who,
      publication: first.firmPublication,
      expected,
      anchor,
    });
  await h.send(
    "decline unauthorized firm updater",
    [repr(user.signer, 1n, 96n)],
    [user.signer],
    6014,
  );
  const label = "signed two-family firm settlement";
  interleaved = {
    label,
    action: async () => {
      await aux.h.send(
        "update binding anchor after signing",
        [repr(first.signer, 1n, 99n)],
        [first.signer],
      );
    },
  };
  try {
    await h.send(label, [ix], [user.signer]);
    await main.flush();
  } finally {
    interleaved = undefined;
  }
  assert.equal(main.checks.find((row) => row.label === label)?.error, null);
  const after = await pos();
  assert.deepEqual(
    [
      after.core.q - before.core.q,
      after.cash - before.cash,
      after.core.basis - before.core.basis,
    ],
    [2n, -1n, 200n * SCALE],
  );
  assert.deepEqual(
    await depth(),
    old.map((v) => v + 1n),
  );
  ix = await order(true, 2n, 250n, undefined, false, coverage, options);
  const counters = await marketFeeCounters(market);
  const state = [
    user.record,
    user.position,
    ...noms.flatMap((m) => [m.position, m.record, m.lane, m.firmPublication]),
    ...counters,
  ];
  const snapshot = await Promise.all(state.map(read));
  await h.send(
    "revert firm settlement followed by nonce replay",
    [ix, ix],
    [user.signer],
    6025,
  );
  assert.deepEqual(await Promise.all(state.map(read)), snapshot);
  await h.send(
    "revoke firm generation",
    [
      unified.getRevokeBindingInstruction({
        signer: first.signer,
        publication: first.firmPublication,
        expected: 2n,
      }),
    ],
    [first.signer],
  );
  await h.send("refuse revoked firm generation", [ix], [user.signer], 6014);
  // The same two funded lanes now use a canonical reprice and a still-live binding spline.
  const canonical = makers[0];
  const sequence = m
    .getPriceDecoder()
    .decode(await read(canonical.price)).sequence;
  await h.send(
    "refresh canonical side of mixed menu",
    [publish(canonical, sequence, 100n)],
    [canonical.signer],
  );
  const mixed = {
    ...options,
    nominees: [canonical, noms[1]],
    menu: { ...options.menu, generations: [0n, 1n] },
  };
  const beforeMixed = await pos(),
    mixedDepth = await depth();
  const missingPage = await order(
    true,
    2n,
    250n,
    undefined,
    false,
    coverage.slice(1),
    mixed,
  );
  const mixedSnapshot = await Promise.all(state.map(read));
  await h.send(
    "refuse winning mixed route without trader risk page",
    [missingPage],
    [user.signer],
    6022,
  );
  assert.deepEqual(await Promise.all(state.map(read)), mixedSnapshot);
  await h.send(
    "settle canonical and binding makers atomically",
    [await order(true, 2n, 250n, undefined, false, coverage, mixed)],
    [user.signer],
  );
  const afterMixed = await pos();
  assert.equal(afterMixed.core.q, beforeMixed.core.q + 2n);
  assert.equal(afterMixed.cash, beforeMixed.cash - 1n);
  assert.deepEqual(
    await depth(),
    mixedDepth.map((lots) => lots + 1n),
  );
  const feeAccount = await k("fee", num(0), zero);
  const beforeFold = v.getFeeLaneDecoder().decode(await read(feeAccount));
  const pending = (
    await Promise.all(
      counters.map(
        async (k) =>
          unified.getFeeCounterDecoder().decode(await read(k)).pendingAtoms,
      ),
    )
  ).reduce((s, n) => s + n, 0n);
  const reserve = await k("ins", num(0));
  const sweep = await buildUnifiedSweep({
    domain,
    market,
    ledger,
    fees: feeAccount,
    insurance: reserve,
    mint,
    vault,
    vaultAuthority,
    insuranceAuthority: await k("ins_auth", num(0)),
    insuranceVault: await k("ins_vault", num(0), e(mint)),
  });
  const original = await Promise.all(
    [...counters, feeAccount, reserve, ledger, vault].map(read),
  );
  const invalid = { ...sweep, accounts: sweep.accounts.slice(0, -1) };
  await h.send("refuse incomplete fee counter fold", [invalid], [], 6013);
  assert.deepEqual(
    await Promise.all(
      [...counters, feeAccount, reserve, ledger, vault].map(read),
    ),
    original,
  );
  await h.send("fold and transfer insurance across four counters", [sweep]);
  const afterFold = v.getFeeLaneDecoder().decode(await read(feeAccount));
  const insuranceDelta = (pending + BigInt(beforeFold.insuranceCarry)) / 4n;
  assert.equal(
    afterFold.protocolAtoms - beforeFold.protocolAtoms,
    pending - insuranceDelta,
  );
  for (const key of counters)
    assert.equal(
      unified.getFeeCounterDecoder().decode(await read(key)).pendingAtoms,
      0n,
    );
  if (process.env.RIVALT_VENUE_FIRM === "1") {
    // Replacing the revoked publication advances its generation without
    // giving the maker extra depth or changing balances.
    const ledgerBefore = await Promise.all([ledger, vault, first.lane, first.position].map(read));
    const publication = first.firmPublication;
    const decode = async () => unified.getBindingPublicationDecoder().decode(await read(publication));
    const old = await decode();
    assert(!old.active);
    const update = unified.getPublishBindingInstruction({
      owner: first.signer, registration: first.registration, lane: first.lane, publication,
      expected: old.sequence, terms: publications[0],
    });
    await h.send("replace revoked binding", [update], [first.signer]);
    const now = await decode();
    assert.deepEqual([now.active, now.generation, now.sequence, now.anchor],
      [true, old.generation + 1n, old.sequence + 1n, 100n]);
    assert.deepEqual(await Promise.all([ledger, vault, first.lane, first.position].map(read)), ledgerBefore);
    await main.flush();
    await aux.flush();
    writeFileSync(dir + "/firm.json", serialized({
      stats: main.checks, updates: aux.checks, generation: now.generation, sequence: now.sequence,
    }), { flag: "wx" });
  }
}

async function preparePortfolioInputs(reporter: Keypair) {
  await h.send("fund creation of packed risk inputs", [
    getTransferSolInstruction({
      source: payer,
      destination: governance.address,
      amount: 90_000_000n,
    }),
  ]);
  return async (id: number) => {
    const bytes = num(id),
      other = await k("market", bytes),
      state = await k("mstate", bytes),
      input = await k("risk_snap", zero, bytes);
    const feed = await pda(
      oracle.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
      "mark",
      e(reporter.address),
      bytes,
    );
    const revision = v
      .getMarketStateDecoder()
      .decode(await read(state)).revision;
    await h.send(
      "configure and publish occupied market " + id,
      [
        oracle.getInitializeInstruction({
          authority: reporter,
          feed,
          market: id,
        }),
        oracle.getPublishInstruction({
          authority: reporter,
          feed,
          expected: 0n,
          price: BigInt(100 + id) * 1_000_000n,
          confidence: 0n,
        }),
        v.getConfigureMarketInstruction({
          governance,
          protocol,
          domain,
          market: other,
          marketState: state,
          revision,
          riskFeed: feed,
          initialBps: process.env.RIVALT_V03_ADL === "1" && (id === 6 || id === 7 || id === 9) ? 30 : 1000,
          maintenanceBps: process.env.RIVALT_V03_ADL === "1" && (id === 6 || id === 7 || id === 9) ? 15 : 500,
        }),
        v.getInitializeLocalRiskInstruction({
          governance,
          protocol,
          domain,
          market: other,
          marketState: state,
          risk: input,
          confidenceBps: 100,
        }),
      ],
      [reporter, governance],
    );
    const funding = await fundingFor(id);
    if (funding) {
      await h.send("configure hourly funding before first market observation " + id, [
        v.getInitializeFundingInstruction({
          governance, protocol, domain, market: other, marketState: state,
          risk: input, funding, accumulator: await k("fund_acc", bytes),
          compressed: false, impactAtoms: id === 10 ? 100n : 150n, hourlyCapBps: 100,
          maxDeviationBps: 2500, universeRevision: 1n, makers: [makers[id === 10 ? 0 : 1].id],
        }),
      ], [governance]);
    }
    await h.send(
      "authenticate and attach occupied market " + id,
      [
        refreshPortfolioMark({
          domain, funding,
          market: other,
          marketState: state,
          risk: input,
          feed,
        }),
        v.getAttachCrossMarketInstruction({
          owner,
          margin: cross,
          market: other,
        }),
      ],
      [owner],
    );
    return {state,input};
  };
}

async function run() {
  const init = { governance, protocol, market };
  await h.send(
    "configure funded market capacity and fixed primary layout",
    [
      v.getInitializeExposureBudgetInstruction({
        ...init,
        budget,
        maximum: cluster ? 6000n : 6n,
        makerStressBps: 200,
      }),
      v.getConfigureRiskLayoutInstruction({
        ...init,
        layout,
        shards: riskShards,
        tickWidth: pageRoute ? 10_937_500n : fillTickWidth,
        cohortBaseCap: cluster ? 1000n : 20n,
      }),
    ],
    [governance],
  );
  const activate = await activateFundedMarket({
    ...init,
    domain,
    marketState,
    risk,
    insurance,
    fees,
    budget,
    layout,
    revision: 5n,
  });
  await h.send(
    "refuse activation without assigned capital",
    [activate],
    [governance],
    6011,
  );
  for (const [i, maker] of makers.entries()) {
    const {
      signer,
      source,
      margin,
      position,
      lane,
      producer,
      programData,
      book,
      price,
      registration,
      record,
      id,
      approvedHash,
    } = maker;
    const capital = makerCapital ? (i === 0 ? 2000n : 100n) : cluster ? 100_000n : 600n;
    await h.send(
      "provision provider wallet " + i,
      [
        getTransferSolInstruction({
          source: payer,
          destination: signer.address,
          amount: 100_000_000n,
        }),
        getCreateAccountInstruction({
          payer,
          newAccount: source,
          lamports: await h.rent(165),
          space: 165n,
          programAddress: TOKEN_PROGRAM_ADDRESS,
        }),
        getInitializeAccount3Instruction({
          account: source.address,
          mint,
          owner: signer.address,
        }),
        getMintToInstruction({
          mint,
          token: source.address,
          mintAuthority: payer,
          amount: capital,
        }),
      ],
      [source],
    );
    await h.send(
      "enroll and deposit provider " + i,
      [
        v.getRegisterMakerInstruction({
          governance,
          owner: signer,
          protocol,
          domain,
          margin,
          registration,
          producer,
          programData,
          id,
          approvedHash,
        }),
        deposit(signer, source.address, margin, capital),
      ],
      [signer, governance],
    );
    await h.send(
      "price provider " + i,
      [
        m.getCreateBookInstruction(
          {
            owner: signer,
            book,
            price,
            capital: position,
            domain,
            market,
            id,
            shape: {
              ...shape,
              // The funding sample needs firm, uncrossed two-sided depth.
              bids: process.env.RIVALT_V03_NATIVE_MIXED === "1"
                ? levels.map(level => level.endLots ? { ...level, offset: amounts[i] - 97n } : level)
                : levels,
              asks: levels,
            },
            updater: signer.address,
            expiry: 1_000_000n,
          },
          { programAddress: producer },
        ),
        publish(maker, 0n, amounts[i]),
      ],
      [signer],
    );
    await h.send(
      "fund independent lane and order record " + i,
      [
        v.getOpenMakerLaneInstruction({
          governance,
          owner: signer,
          protocol,
          registration,
          margin,
          market,
          budget,
          position,
          lane,
          producer,
          programData,
          book,
          price,
          amount: capital,
          baseLimit: cluster ? 2000n : 2n,
        }),
        v.getPreparePositionRecordInstruction({
          payer,
          layout,
          margin,
          position,
          record,
        }),
      ],
      [governance, signer],
    );
  }
  await h.send("activate funded ordinary market", [activate], [governance]);
  await h.send(
    "create and allocate isolated trader",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: traderMargin,
        id: 21,
        mode: 0,
      }),
      v.getCreateIsolatedPositionInstruction({
        owner,
        margin: traderMargin,
        market,
        position: traderPos,
        subId: 0,
      }),
      deposit(owner, wallet, traderMargin, 1000n),
      v.getMoveIsolatedCashInstruction({
        owner,
        margin: traderMargin,
        position: traderPos,
        amount: 1000n,
        toPosition: true,
      }),
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin: traderMargin,
        position: traderPos,
        record: traderRecord,
      }),
    ],
    [owner],
  );
  await h.send(
    "fund new cross trader with no occupied slots",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: cross,
        id: 22,
        mode: 1,
      }),
      deposit(owner, wallet, cross, 300n),
      v.getPrepareCrossRecordInstruction({
        payer,
        margin: cross,
        record: crossRecord,
      }),
    ],
    [owner],
  );
  if (makerCapital) {
    await (await import("./maker-capital.js")).verifyMakerCapital(settlementHarness(), pages, reconcile);
    await main.flush();
    writeFileSync(dir + "/summary.json", serialized({ stats: main.checks }), { flag: "wx" });
    return;
  }
  if (process.env.RIVALT_V03_NATIVE_ORDERS === "1") {
    assert(cluster);
    if (process.env.RIVALT_PACKED_ADL === "1") {
      assert(clearingSchema === 7 && process.env.RIVALT_V03_ADL === "1");
      const attach = await preparePortfolioInputs(await fixtureKey("timed-mark-reporter"));
      await attach(6);
      await verifyAdl(settlementHarness(), true);
      return;
    }
    const mode = process.env.RIVALT_V03_NATIVE_SETTLEMENT;
    if (mode) await measureNativeSettlement(settlementHarness(), mode);
    else await nativeOrders();
    return;
  }
  if (cluster) {
    const nominated = makers[0];
    const ix = await order(true, 1n, 99n, [1n], false, [], {
      nominees: [nominated],
    });
    const probeIx = await order(true, 1n, 100n, [1n], false, [], {
      nominees: [makers[1]],
    });
    await main.flush();
    const clock = address("SysvarC1ock11111111111111111111111111111111");
    const keys = [
      ...new Set([
        ...ix.accounts!.map((m) => m.address),
        ...probeIx.accounts!.map((m) => m.address),
        payer.address,
        clock,
        mint,
        vault,
        wallet,
        layout,
      ]),
    ];
    const snapshot = await rpc.call("getMultipleAccounts", [
      keys,
      { encoding: "base64", commitment: "finalized" },
    ]);
    assert(snapshot.value.every(Boolean));
    const provider = ({
      id,
      registration,
      lane,
      position,
      record,
      producer,
      programData,
      book,
      price,
      shard,
    }: Maker) => ({
      id,
      registration,
      lane,
      position,
      record,
      producer,
      programData,
      book,
      price,
      shard,
    });
    writeFileSync(
      dir + "/cluster-bank.json",
      serialized({
        keys,
        accounts: snapshot.value,
        slot: snapshot.context.slot,
        domain,
        signing,
        market,
        marketState,
        risk,
        layout,
        budget,
        fees,
        ledger,
        vault,
        mint,
        vaultAuthority,
        clock,
        shards: riskShards,
        probe: {
          traderMargin,
          traderPos,
          traderRecord,
          maker: provider(makers[1]),
        },
        maker: provider(nominated),
      }),
    );
    return;
  }
  if (pageRoute) {
    const width = 10_937_500n;
    const position = {
      q: 0n,
      basis: 0n,
      trading: 0n,
      funding: 0n,
      checkpoint: 0n,
      cash: 600n,
    };
    const common = {
      market: 0,
      width,
      funding: [0n, 0n] as const,
      price: [97_000_000n, 109_000_000n] as const,
    };
    const plan = prepareIsolatedPages(
      [
        {
          ...common,
          shard: pages[0].shard,
          position: { ...position, cash: 1000n },
          delta: [1n, 2n],
          feeCeiling: 1n,
        },
        ...makers.map((m) => ({
          ...common,
          shard: m.shard,
          position,
          delta: [-1n, 0n] as const,
          feeCeiling: 0n,
        })),
      ],
      8,
      clearingSchema,
    );
    assert(plan.kind === "prepared");
    for (const page of plan.pages) await prepare(page);
    await qualifySharedPageRoutes({
      dir,
      main,
      rpc,
      payer,
      owner,
      makers,
      trader: traderPos,
      pages: plan.pages,
      tracked: [
        traderMargin,
        traderPos,
        traderRecord,
        fees,
        ledger,
        vault,
        ...makers.flatMap((x) => [x.position, x.record, x.lane, x.margin]),
        ...(await Promise.all(plan.pages.map(riskPageAddress))),
      ],
      read,
      prepare,
      captureRiskPages,
      async checkMaintenance(positions, tracked) {
        if (process.env.RIVALT_V03_CHECK_MAINTENANCE !== "1") return;
        for (const index of [-1024n, 4096n])
          await prepare({ ...plan.pages[0], index });
        const reporter = await fixtureKey("timed-mark-reporter");
        const feed = await pda(
          oracle.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
          "mark",
          e(reporter.address),
          mid,
        );
        await verifyActiveMaintenance({
          main,
          dir,
          read,
          governance,
          owner,
          protocol,
          domain,
          market,
          marketState,
          risk,
          layout,
          reporter,
          feed,
          positions,
          tracked: [...tracked, ...dirs],
        });
      },
      order: (buy, qty, net, exact, coverage, which) =>
        order(buy, qty, net, exact, false, coverage, {
          nominees: which.map((i) => makers[i]),
        }),
      onReprice(label, sequence) {
        priceTrigger = label;
        changePrice = async () => {
          await aux.h.send(
            "signed price update C " + sequence,
            [publish(makers[2], sequence, 97n)],
            [makers[2].signer],
          );
        };
      },
      resetPrice: async () => {
        await aux.h.send(
          "restore simulated quote C",
          [publish(makers[2], 2n, 104n)],
          [makers[2].signer],
        );
      },
    });
    return;
  }
  for (const target of pages) await prepare(target);
  const chosen = shortlistV03(
    makers.map((m, i) => ({ id: m.id, quantity: 1n, gross: amounts[i] })),
    true,
    2n,
  );
  assert.deepEqual(
    chosen,
    makers.map((m) => m.id),
  );
  const initial = await reconcile("before first fill");
  assert.equal(initial.fees, 0n);
  const best = await order(true, 2n, 201n);
  if (process.argv[3] === "--capture-c14") {
    assert.equal(clearingSchema, 7);
    assert.equal(makers.length, 3);
    assert.equal(pages.length, 4);
    assert.equal(initial.fees, 0n);
    const instructions = {
      best,
      explicit: await order(true, 2n, 201n, [1n, 1n, 0n]),
      explicitAC: await order(true, 2n, 201n, [1n, 0n, 1n]),
      explicitBC: await order(true, 2n, 201n, [0n, 1n, 1n]),
      expired: await order(true, 2n, 201n, undefined, false, pages, { expirySlot: 0n }),
      foreign: await order(true, 2n, 201n, undefined, false, pages, { genesis: new Uint8Array(32) }),
      price: await order(true, 2n, 195n),
      fee: await order(true, 2n, 201n, undefined, false, pages, { fee: 0n }),
      page: await order(true, 2n, 201n, undefined, false,
        pages.filter((page) => page.shard !== makers[0].shard)),
    };
    await main.flush();
    const clock = address("SysvarC1ock11111111111111111111111111111111");
    const keys = [...new Set([
      ...Object.values(instructions).flatMap((ix) => ix.accounts!.map((meta) => meta.address)),
      payer.address, clock, mint, wallet, vault, ledger,
    ])];
    const snapshot = await rpc.call("getMultipleAccounts", [
      keys, { encoding: "base64", commitment: "finalized" },
    ]);
    assert(snapshot.value.every(Boolean));
    // Only public synthetic account data and unsigned instructions enter this fixture.
    const orders = Object.fromEntries(Object.entries(instructions).map(([name, ix]) =>
      [name, { programAddress: ix.programAddress,
        accounts: ix.accounts!.map(({address, role}) => ({address, role})),
        data: Buffer.from(ix.data!).toString("base64") }]));
    writeFileSync(dir + "/orders-bank.json", JSON.stringify({
      keys, accounts: snapshot.value, clock, orders, payer: payer.address, owner: owner.address,
    }));
    return;
  }
  for (const binding of [
    { schema: clearingSchema === 1 ? 2 : 1 },
    { signatureVersion: clearingSchema === 1 ? 2 : 1 },
  ]) {
    await rollback(
      "route refuse foreign " + Object.keys(binding)[0],
      [await order(true, 2n, 201n, undefined, false, pages, binding)],
      6025,
    );
  }
  await rollback(
    "route refuse missing page even with inferior executable pair",
    [
      await order(
        true,
        2n,
        201n,
        undefined,
        false,
        pages.filter((p) => p.shard !== makers[0].shard),
      ),
    ],
    6022,
  );
  await rollback(
    "route refuse signed charge too high",
    [await order(true, 2n, 195n)],
    6026,
  );
  await rollback(
    "route revert both legs after final instruction failure",
    [best, best],
    6025,
  );
  await main.flush();
  const atomicIndex = main.checks.findIndex(
    (c) => c.label === "route revert both legs after final instruction failure",
  );
  const atomicSim = JSON.parse(
    readFileSync(dir + "/simulation-" + atomicIndex + ".json", "utf8"),
  ).value;
  const prefix = "Program " + makers[1].producer + " consumed ";
  const report = atomicSim.logs.find((l: string) => l.startsWith(prefix));
  const matched = report
    ?.slice(prefix.length)
    .match(/^(\d+) of (\d+) compute units/);
  assert(matched);
  secondCpiBudget =
    1_400_000 - Number(matched[2]) + Math.floor(Number(matched[1]) / 2);
  const preFault = await Promise.all(tracked.map(read));
  await h.send(shortageLabel, [best], [owner]);
  await main.flush();
  const faultIndex = main.checks.findIndex((c) => c.label === shortageLabel);
  const injected = JSON.parse(
    readFileSync(dir + "/transaction-" + faultIndex + ".json", "utf8"),
  ).meta;
  assert(
    injected.err &&
      injected.logMessages.some((l: string) =>
        l.startsWith("Program " + makers[1].producer + " failed:"),
      ),
    JSON.stringify(injected),
  );
  assert.deepEqual(await Promise.all(tracked.map(read)), preFault);
  await rollback(
    "route refuse zero fee ceiling",
    [await order(true, 2n, 201n, undefined, false, pages, { fee: 0n })],
    6026,
  );
  await rollback(
    "route refuse expired order",
    [await order(true, 2n, 201n, undefined, false, pages, { expirySlot: 0n })],
    6025,
  );
  await rollback(
    "route refuse foreign genesis",
    [
      await order(true, 2n, 201n, undefined, false, pages, {
        genesis: new Uint8Array(32),
      }),
    ],
    6025,
  );
  const foreign = {
    ...best,
    accounts: best.accounts!.map((meta) =>
      meta.address === makers[1].registration
        ? { ...meta, address: protocol }
        : meta,
    ),
  };
  await rollback("route refuse substituted registration", [foreign], 6014);
  changePrice = async () => {
    await aux.h.send(
      "price-only update after original wallet simulation",
      [publish(makers[2], 1n, 97n)],
      [makers[2].signer],
    );
  };
  const start = performance.now();
  await h.send("route JIT with live reprice", [best], [owner]);
  const open = await reconcile("after reprice and commit");
  await captureRiskPages("open");
  assert.deepEqual(open.q, [2n, -1n, 0n, -1n]);
  assert.deepEqual(open.cash, [999n, 600n, 600n, 600n]);
  assert.equal(open.fees, 1n);
  await rollback("route reject replayed sequence and nonce", [best], 6025);
  const explicit = await order(false, 2n, 194n, [1n, 0n, 1n]);
  await h.send(
    "route explicit close with exact signed legs",
    [explicit],
    [owner],
  );
  const flat = await reconcile("after explicit close");
  assert.deepEqual(flat.q, [0n, 0n, 0n, 0n]);
  assert.equal(flat.cash[0], 998n);
  const crossPages = pages.slice(1);
  const crossIx = await order(true, 1n, 101n, undefined, true, crossPages);
  await h.send("route cross first fill attaches market", [crossIx], [owner]);
  const packed = await reconcile("after first cross fill");
  assert.deepEqual(packed.q, [0n, 0n, -1n, 0n]);
  assert.deepEqual(packed.packed, [1n]);
  await h.send(
    "route cross explicit close",
    [await order(false, 1n, 98n, [0n, 1n, 0n], true, crossPages)],
    [owner],
  );
  const end = await reconcile("after cross close");
  assert.deepEqual(end.packed, [0n]);
  assert.equal(end.fees, 4n);
  const feeState = await effectiveFees();
  assert.deepEqual(
    [feeState.protocolAtoms, feeState.insuranceAtoms, feeState.insuranceCarry],
    [3n, 1n, 0],
  );
  const extras = [
    at("short", await isolatedPositionShard(traderPos, 0, riskShards, clearingSchema)),
    ...makers.map((m) => at("long", m.shard)),
  ];
  for (const p of extras) {
    await prepare(p);
    const key = await riskPageAddress(p);
    pageKeys.push(key);
    tracked.push(key);
  }
  const broad = [...pages, ...extras];
  // A structural change expands depth but cannot replenish consumed lots.
  const widened = levels.map((l, i) => ({ ...l, endLots: i === 0 ? 8n : 0n }));
  for (const [i, maker] of makers.entries()) {
    const controller = await k("maker_ctrl", e(maker.position));
    await h.send(
      "expand provider shape " + i,
      [
        v.getManageMakerLaneInstruction({
          owner: maker.signer,
          registration: maker.registration,
          lane: maker.lane,
          controller,
          producer: maker.producer,
          programData: maker.programData,
          book: maker.book,
          expectedEpoch: 1n,
          expectedDepth: 1n,
          ...shape,
          longCap: 8n,
          shortCap: 8n,
          asks: widened,
          bids: widened,
          updater: maker.signer.address,
          expiry: 1_000_000n,
        }),
      ],
      [maker.signer],
    );
    await h.send(
      "publish widened shape " + i,
      [
        m.getPublishInstruction(
          {
            actor: maker.signer,
            book: maker.book,
            price: maker.price,
            expectedEpoch: 2n,
            expectedSequence: i === 2 ? 2n : 1n,
            anchor: i === 2 ? 97n : amounts[i],
          },
          { programAddress: maker.producer },
        ),
      ],
      [maker.signer],
    );
  }
  await rollback(
    "route refuse obsolete structural epochs",
    [await order(true, 1n, 101n, undefined, false, broad)],
    6026,
  );
  const isolatedShard = await isolatedPositionShard(
    traderPos,
    0,
    16,
    clearingSchema,
  );
  const onlyA = { structural: 2n, nominees: [makers[0]] };
  const aPages = broad.filter(
    (p) => p.shard === isolatedShard || p.shard === makers[0].shard,
  );
  await h.send(
    "route one listed maker despite cheaper unlisted C",
    [await order(true, 1n, 99n, undefined, false, aPages, onlyA)],
    [owner],
  );
  assert.deepEqual((await reconcile("one listed provider")).q, [
    1n,
    -1n,
    0n,
    0n,
  ]);
  await h.send(
    "route increase to maker base cap",
    [await order(true, 1n, 99n, undefined, false, aPages, onlyA)],
    [owner],
  );
  assert.deepEqual((await reconcile("increase")).q, [2n, -2n, 0n, 0n]);
  await rollback(
    "route refuse beyond funded capital lane cap",
    [await order(true, 1n, 99n, undefined, false, aPages, onlyA)],
    6026,
  );
  await h.send(
    "route partial close",
    [
      await order(false, 1n, 98n, [0n, 1n, 0n], false, broad, {
        structural: 2n,
      }),
    ],
    [owner],
  );
  assert.deepEqual((await reconcile("partial close")).q, [1n, -2n, 1n, 0n]);
  await h.send(
    "route weighted two-maker reversal",
    [
      await order(false, 3n, 292n, [2n, 0n, 1n], false, broad, {
        structural: 2n,
      }),
    ],
    [owner],
  );
  const reversal = await reconcile("nonintegral weighted reversal");
  assert.deepEqual(reversal.q, [-2n, 0n, 1n, 1n]);
  const reversed = getV03IsolatedDecoder(clearingSchema).decode(await read(traderPos));
  // Old long basis 98; 293/3 close is rounded down in subatoms. The complement preserves exact route notional.
  assert.equal(reversed.core.trading, 666_666n * quoteUnits.perPriceSubatom);
  assert.equal(reversed.core.basis, -195_333_334n * quoteUnits.perPriceSubatom);
  await h.send(
    "route buy to close short",
    [
      await order(true, 2n, 197n, [0n, 1n, 1n], false, broad, {
        structural: 2n,
      }),
    ],
    [owner],
  );
  const closed = await reconcile(
    "all physical exposure transferred and closed",
  );
  assert.deepEqual(closed.q, [0n, 0n, 0n, 0n]);
  const reporter = await fixtureKey("timed-mark-reporter");
  const attach = await preparePortfolioInputs(reporter);
  const others: { state: Address; risk: Address }[] = [];
  for (let id = 1; id <= 15; id++) {
    const {state,input} = await attach(id);
    others.push({ state, risk: input });
    if (id !== 3 && id !== 15) continue;
    const coverage = broad.filter((p) => p.shard === makers[0].shard);
    const scope = { ...onlyA, otherMarkets: others };
    const openPacked = await order(true, 1n, 99n, [1n], true, coverage, scope);
    const incomplete = await order(true, 1n, 99n, [1n], true, coverage, {
      ...onlyA,
      otherMarkets: others.slice(1),
    });
    await rollback(
      "route reject incomplete " + (id + 1) + "-slot portfolio",
      [incomplete],
      6027,
    );
    await h.send(
      "route open one of " + (id + 1) + " occupied cross slots",
      [openPacked],
      [owner],
    );
    const active = await reconcile("packed margin checks every occupied row");
    assert.equal(active.packed.length, id + 1);
    assert.equal(active.packed[0], 1n);
    await h.send(
      "route close one of " + (id + 1) + " occupied cross slots",
      [await order(false, 1n, 97n, [1n], true, coverage, scope)],
      [owner],
    );
    assert((await reconcile("packed close")).packed.every((q) => q === 0n));
  }
  const final = await reconcile("final allocations and claims");
  const deadline = v
    .getMarketRiskEntryDecoder()
    .decode(await read(risk)).nextFundingTime;
  const boundaryOrder = await order(true, 1n, 99n, [1n], false, aPages, {
    ...onlyA,
    expiryTime: deadline + 120n,
  });
  await verifyDueFunding({
    dir,
    rpc,
    order: boundaryOrder,
    payer,
    owner,
    reporter,
    provider: makers[0].signer,
    feed: await pda(
      oracle.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
      "mark",
      e(reporter.address),
      mid,
    ),
    risk,
    price: makers[0].price,
    book: makers[0].book,
    market,
    domain,
    marketState,
    producer: makers[0].producer,
    programData: makers[0].programData,
  });

  const confirmedElapsedMs = performance.now() - start;
  const portfolio = await portfolioCases(reporter);
  await captureRiskPages("end");
  await main.flush();
  writeFileSync(
    dir + "/summary.json",
    serialized({
      stats: main.checks,
      confirmedElapsedMs,
      portfolio,
      makers: makers.map((m) => m.id),
      trader: traderPos,
      cross,
      marks: [98, 99, 97],
      open,
      flat,
      end,
      closed,
      final,
      reversal,
    }),
  );
}
async function submitAcrossTransition(
  label: string, action: () => Promise<void>, submit: () => Promise<void>, expectedError = 6025,
) {
  interleaved = { label, action };
  try {
    await submit();
    await main.flush();
  } finally {
    interleaved = undefined;
  }
  const check = main.checks.find(row => row.label === label);
  assert(check);
  assert.equal(check.simulationError, null);
  const error = check.error as { InstructionError?: [number, { Custom: number }] } | null;
  assert.equal(error?.InstructionError?.[1]?.Custom, expectedError);
  assert.deepEqual(check.signatureWsError, check.error);
}
function settlementHarness() {
  return {
    h, read, root, k, num, zero, e, pda, domain, ledger, owner, payer, mint,
    wallet, vault, vaultAuthority, makers, order, prepare, dirs,
    moveDeposit: deposit, token, rec, main, dir, serialized, mid, layout, risk, marketState,
    governance, protocol, publish, shape, levels, submitAcrossTransition, activateFundedMarket,
  };
}
export type SettlementHarness = ReturnType<typeof settlementHarness>;
try {
  if (durableCase) await (await import("./v03-durable-orders.js")).verifyDurableOrders(settlementHarness());
  else if (crossSessionCase) await verifyCrossSessions(settlementHarness());
  else if (valuationCase) await verifyDefaultValuation(settlementHarness());
  else if (adlCase) await verifyAdl(settlementHarness());
  else if (cohortCase === "maker") await verifyFrozenMaker(settlementHarness());
  else if (cohortCase === "population") await verifyCohortPopulation(settlementHarness());
  else if (collective) await verifyCollectiveReceipt(settlementHarness(), cohortCase === "golden");
  else if (backstopCase === "maker") await verifyMakerTakeover(settlementHarness());
  else if (backstopCase === "committed") await verifyCommittedTakeover(settlementHarness());
  else if (backstopCase === "capacity") await verifyTakeoverCapacity(settlementHarness());
  else if (backstopCase === "pending" || backstopCase === "insured") await verifyIndividualTakeover(settlementHarness(), backstopCase);
  else if (backstopCase === "individual") await verifyIndividualTakeover(settlementHarness());
  else if (backstopCase === "capital") await verifyBackstopCapital(settlementHarness());
  else if (settlementCase === "insured") await verifyFlatInsurance(settlementHarness());
  else if (settlementCase === "cross-payment") await verifySettlement(settlementHarness(), true);
  else if (settlementCase === "limits") await verifyPayoutLimits(settlementHarness());
  else if (settlementCase === "golden") await verifyCounterpartyLifecycle(settlementHarness());
  else if (process.env.RIVALT_P06_CASES === "1") await verifySettlement(settlementHarness());
  else await run();
} finally {
  try {
    await main.flush();
    await aux.flush();
  } finally {
    main.ws.close();
    aux.ws.close();
  }
}
