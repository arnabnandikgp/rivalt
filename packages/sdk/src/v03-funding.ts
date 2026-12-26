import type { TransactionSigner } from "@solana/kit";
import {
  address,
  getAddressDecoder,
  getAddressEncoder,
  getProgramDerivedAddress,
  getU16Encoder,
  getU32Encoder,
  type Address,
  type Decoder,
  type ReadonlyUint8Array,
} from "@solana/kit";
import * as c from "./generatedV03/index.js";
import {
  getV03IsolatedDecoder,
  getV03MarketRiskEntryDecoder,
  riskPageAddress,
  v03RiskPageSize,
} from "./v03-preparation.js";
import * as m from "./generatedV03Maker/index.js";
import { ACCOUNT_CLOCK } from "./funding-publisher.js";
import { readCoherentAccounts } from "./coherent-accounts.js";
import { fundingClock, fundingSnapshotDigest } from "./funding-publisher.js";
import {
  allocatePublishedFundingSide,
  verifyFundingLegs,
  type PublishedFundingCurve,
} from "./funding-impact.js";
import {
  fromBase64,
  hex,
  requireValue,
  rpcInteger,
  type UserRpc,
} from "./wallet-client.js";
import type { LiquidityAccountMap } from "./funding-publisher.js";

// Local deployment only. These limits mirror the clearing core's LOCAL_DEV_RELAXED.
const LOCAL_DEV_RELAXED = {
  oracleSeconds: 600n,
  reportSeconds: 120n,
  reportSlots: 800n,
  quoteSeconds: 120n,
} as const;
const clearing = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const loader = address("BPFLoaderUpgradeab1e11111111111111111111111");
const producers = new Set<Address>([
  m.RIVALT_V03_MAKER_PROGRAM_ADDRESS,
  address("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe"),
]);
const u32 = getU32Encoder(),
  u16 = getU16Encoder(),
  pk = getAddressEncoder();
const pda = async (
  programAddress: Address,
  ...seeds: (string | ReadonlyUint8Array)[]
) => (await getProgramDerivedAddress({ programAddress, seeds }))[0];

function decoded<T>(
  accounts: LiquidityAccountMap,
  key: Address,
  owner: Address,
  tag: ReadonlyUint8Array,
  codec: Decoder<T>,
): T {
  const a = accounts.get(key);
  requireValue(
    a?.owner === owner && !a.executable && a.data[1] === "base64",
    "Missing or foreign funding account",
  );
  const bytes = fromBase64(a.data[0]);
  requireValue(
    hex(bytes.subarray(0, 8)) === hex(tag) &&
      (!("fixedSize" in codec) || bytes.length === codec.fixedSize),
    "Invalid funding account layout",
  );
  return codec.decode(bytes);
}
const minBig = (a: bigint, b: bigint) => (a < b ? a : b);
const fresh = (now: bigint, published: bigint, max: bigint) =>
  published >= 0n && now >= published && now - published <= max;
export function fundingTargetLots(notional: bigint, price: bigint) {
  requireValue(
    notional > 0n &&
      notional <= 10n ** 15n &&
      price > 0n &&
      price <= 10n ** 15n,
    "Invalid impact target or price",
  );
  const lots = (notional * 1_000_000n + price - 1n) / price;
  requireValue(lots <= 100_000_000n, "Unsupported impact lot count");
  return lots;
}

/** Discover addresses first, then price both sides using one coherent bank snapshot.
 * Reports bind the source observation and selected routes. The on-chain market-scoped reporter role
 * remains responsible for complete coverage of the governance-approved maker set. */
export async function readV03FundingReport(
  rpc: Pick<UserRpc, "call">,
  domainId: number,
  marketId: number,
  expectedSchema?: number,
) {
  const id = u32.encode(marketId),
    d = u16.encode(domainId);
  const [domain, market, marketState, risk, funding, accumulator] =
    await Promise.all([
      pda(clearing, "domain", d),
      pda(clearing, "market", id),
      pda(clearing, "mstate", id),
      pda(clearing, "risk_snap", d, id),
      pda(clearing, "fund", id),
      pda(clearing, "fund_acc", id),
    ]);
  let fence = 0n;
  const get = async (keys: Address[]) => {
    const unique = [...new Set(keys)];
    const r = await readCoherentAccounts(rpc, unique, "confirmed", fence);
    fence = rpcInteger(r.context.slot);
    return new Map(
      unique.map((k, i) => [k, r.value[i]]),
    ) as LiquidityAccountMap;
  };
  const configuration = (a: LiquidityAccountMap) =>
    decoded(
      a,
      funding,
      clearing,
      c.MARKET_FUNDING_DISCRIMINATOR,
      c.getMarketFundingDecoder(),
    );
  const fixed = [
    domain,
    market,
    marketState,
    risk,
    funding,
    accumulator,
    ACCOUNT_CLOCK,
  ];
  const context = (accounts: LiquidityAccountMap) => {
    const f = configuration(accounts),
      a = decoded(
        accounts,
        accumulator,
        clearing,
        c.FUNDING_ACCUMULATOR_DISCRIMINATOR,
        c.getFundingAccumulatorDecoder(),
      );
    const r = decoded(
      accounts,
      risk,
      clearing,
      c.MARKET_RISK_ENTRY_DISCRIMINATOR,
      getV03MarketRiskEntryDecoder(f.version),
    );
    const marketConfig = decoded(
      accounts,
      market,
      clearing,
      c.MARKET_DISCRIMINATOR,
      c.getMarketDecoder(),
    );
    const state = decoded(
      accounts,
      marketState,
      clearing,
      c.MARKET_STATE_DISCRIMINATOR,
      c.getMarketStateDecoder(),
    );
    const dd = decoded(
      accounts,
      domain,
      clearing,
      c.DOMAIN_DISCRIMINATOR,
      c.getDomainDecoder(),
    );
    requireValue(
      [2, 3, 4, 5, 6, 7].includes(dd.version) &&
        (expectedSchema === undefined || dd.version === expectedSchema) &&
        [a, r, f, marketConfig, state].every((x) => x.version === dd.version) &&
        dd.id === domainId &&
        marketConfig.id === marketId &&
        marketConfig.domain === domain &&
        state.market === market &&
        r.profile === 2 &&
        r.market === market &&
        r.domain === domain &&
        r.marketId === marketId &&
        f.market === market &&
        a.market === market &&
        r.fundingEpoch === a.epoch,
      "Invalid funding market snapshot",
    );

    const { slot, now } = fundingClock(accounts);
    const duration = f.compressed ? 60n : 3600n,
      hold = f.compressed ? 10n : 60n;
    const covered =
      BigInt(a.coverage) +
      (a.sequence ? minBig(hold, r.nextFundingTime - a.acceptedAt) : 0n);
    const markValid =
      f.boundaryPrice > 0n &&
      f.boundaryPublished <= f.boundaryAccepted &&
      f.boundaryAccepted <= r.nextFundingTime &&
      fresh(
        r.nextFundingTime,
        f.boundaryPublished,
        LOCAL_DEV_RELAXED.oracleSeconds,
      );
    const eligibleAt =
      r.nextFundingTime +
      (covered * 5n >= duration * 4n && markValid
        ? 0n
        : f.compressed
          ? 10n
          : 120n);
    const due =
      now >= r.nextFundingTime
        ? {
            kind: "due" as const,
            epoch: a.epoch,
            sequence: a.sequence,
            now,
            eligibleAt,
            domain,
            market,
            marketState,
            risk,
            funding,
            accumulator,
          }
        : undefined;
    return {
      f,
      a,
      r,
      slot,
      now,
      due,
      current:
        r.source === marketConfig.riskFeed &&
        r.sourceSequence > 0n &&
        r.configRevision === state.revision,
    };
  };
  const initial = context(await get(fixed));
  if (initial.due) return initial.due;
  const first = initial.f;
  requireValue(
    first.market === market &&
      first.makers.length > 0 &&
      first.makers.length <= 32 &&
      first.makers.every((n, i) => !i || n > first.makers[i - 1]),
    "Invalid funding universe",
  );
  const registrations = await Promise.all(
    first.makers.map((n) => pda(clearing, "maker", u32.encode(n))),
  );
  const discovery = await get(registrations);
  const reg = (a: LiquidityAccountMap, key: Address) =>
    decoded(
      a,
      key,
      clearing,
      c.MAKER_REGISTRATION_DISCRIMINATOR,
      c.getMakerRegistrationDecoder(),
    );
  const paths = await Promise.all(
    registrations.map(async (registration, i) => {
      const r = reg(discovery, registration),
        n = first.makers[i];
      requireValue(
        r.version === first.version &&
          r.domain === domain &&
          r.id === n &&
          producers.has(r.producer),
        "Unapproved maker program or registration",
      );
      const margin = await pda(
        clearing,
        "margin",
        pk.encode(r.owner),
        u32.encode(n),
      );
      const position = await pda(
        clearing,
        "iso",
        pk.encode(margin),
        id,
        u16.encode(0),
      );
      const book = await pda(
        r.producer,
        "book",
        pk.encode(r.owner),
        pk.encode(position),
      );
      return {
        registration,
        margin,
        position,
        record: await pda(clearing, "exec", pk.encode(position)),
        book,
        price: await pda(r.producer, "price", pk.encode(book)),
        lane: await pda(
          clearing,
          "maker_cap",
          u32.encode(n),
          id,
          u16.encode(0),
        ),
        producer: r.producer,
        programData: r.programData,
        owner: r.owner,
      };
    }),
  );
  const membership = (a: LiquidityAccountMap, key: Address) =>
    decoded(
      a,
      key,
      clearing,
      c.EXECUTION_RECORD_DISCRIMINATOR,
      c.getExecutionRecordDecoder(),
    );
  const pageOf = (r: c.ExecutionRecord) =>
    riskPageAddress({
      market: marketId,
      side: r.side === 0 ? "long" : "short",
      shard: r.shard,
      index: r.pageId,
    });
  const pages: Address[] = [];
  if (first.version >= 4) {
    const observed = await get(paths.map((x) => x.record));
    for (const x of paths) {
      if (!observed.get(x.record)) continue;
      const r = membership(observed, x.record);
      if (r.indexed === 1) pages.push(await pageOf(r));
    }
  }
  const accounts = await get([
    ...fixed,
    ...(first.version >= 4 ? [...paths.map((x) => x.record), ...pages] : []),
    ...paths.flatMap((x) => [
      x.registration,
      x.position,
      x.book,
      x.price,
      x.lane,
      x.producer,
      x.programData,
    ]),
  ]);
  const { f, a, r, slot, now, due, current } = context(accounts);
  if (due) return due;
  if (!current) return { kind: "stale-oracle" as const };
  requireValue(
    f.version === first.version &&
      f.universeRevision === first.universeRevision &&
      f.makers.length === paths.length &&
      f.makers.every((n, i) => n === first.makers[i]),
    "Funding universe changed during discovery",
  );
  if (
    !fresh(now, r.publishTime, LOCAL_DEV_RELAXED.reportSeconds) ||
    !fresh(slot, r.publishSlot, LOCAL_DEV_RELAXED.reportSlots)
  )
    return { kind: "stale-oracle" as const };
  const curves: PublishedFundingCurve[] = [],
    ids: number[] = [];
  const code = new Map<Address, string>();
  for (const [i, k] of paths.entries()) {
    const registration = reg(accounts, k.registration);
    requireValue(
      registration.version === f.version &&
        registration.id === f.makers[i] &&
        registration.owner === k.owner &&
        registration.margin === k.margin &&
        registration.producer === k.producer &&
        registration.programData === k.programData &&
        registration.domain === domain,
      "Changed maker identity",
    );
    if (!registration.active) continue;
    if (!accounts.get(k.lane)) continue;
    const lane = decoded(
      accounts,
      k.lane,
      clearing,
      c.MAKER_LANE_DISCRIMINATOR,
      c.getMakerLaneDecoder(),
    );
    const ip = decoded(
      accounts,
      k.position,
      clearing,
      c.ISOLATED_DISCRIMINATOR,
      getV03IsolatedDecoder(f.version),
    );
    requireValue(
      lane.version === f.version &&
        ip.version === f.version &&
        lane.registration === k.registration &&
        lane.market === marketId &&
        lane.position === k.position &&
        lane.book === k.book &&
        lane.price === k.price &&
        lane.baseLimit >= lane.reservedBase &&
        ip.subId === 0 &&
        ip.margin === k.margin &&
        ip.core.market === marketId,
      "Invalid registered lane",
    );
    // A claim-only maker can settle historical gains after its producer is gone.
    // Only an executable lane contributes quotations to a funding report.
    if (lane.active !== 1 || ip.closed) continue;
    if (!code.has(k.producer)) {
      const program = accounts.get(k.producer),
        data = accounts.get(k.programData);
      requireValue(
        program?.executable &&
          program.owner === loader &&
          data &&
          !data.executable &&
          data.owner === loader &&
          program.data[1] === "base64" &&
          data.data[1] === "base64",
        "Invalid maker loader",
      );
      const prog = fromBase64(program.data[0]),
        bytes = fromBase64(data.data[0]);
      requireValue(
        prog.length === 36 &&
          hex(prog.slice(0, 4)) === "02000000" &&
          getAddressDecoder().decode(prog, 4) === k.programData &&
          bytes.length > 45 &&
          bytes.length <= 1_048_576 &&
          hex(bytes.slice(0, 4)) === "03000000",
        "Invalid maker program data",
      );
      code.set(
        k.producer,
        hex(
          new Uint8Array(
            await crypto.subtle.digest("SHA-256", Uint8Array.from(bytes)),
          ),
        ),
      );
    }
    requireValue(
      code.get(k.producer) === hex(registration.approvedHash),
      "Maker code changed",
    );
    if (f.version >= 4 && (ip.core.q !== 0n || accounts.get(k.record))) {
      const saved = membership(accounts, k.record);
      requireValue(
        saved.version === f.version &&
          saved.domain === domain &&
          saved.financial === k.position &&
          saved.cross === 0 &&
          saved.market === marketId &&
          saved.indexed === Number(ip.core.q !== 0n),
        "Invalid inventory membership",
      );
      if (saved.indexed) {
        const page = accounts.get(await pageOf(saved));
        requireValue(
          page?.owner === clearing &&
            !page.executable &&
            page.data[1] === "base64",
          "Funding inventory page changed during discovery",
        );
        const bytes = fromBase64(page.data[0]);
        requireValue(
          bytes.length === v03RiskPageSize(4) &&
            hex(bytes.subarray(0, 8)) === hex(c.RISK_TICK_PAGE_DISCRIMINATOR),
          "Invalid funding inventory page",
        );
        const header = c.getRiskTickPageDecoder().decode(bytes);
        requireValue(
          header.version === f.version &&
            header.shard === saved.shard &&
            header.market === marketId &&
            header.pageId === saved.pageId &&
            header.side === saved.side &&
            saved.side === Number(ip.core.q < 0n) &&
            saved.offset < 64 &&
            saved.cohortGeneration > 0n,
          "Invalid funding inventory reference",
        );
        const data = new DataView(
          bytes.buffer,
          bytes.byteOffset,
          bytes.byteLength,
        );
        const offset = 41 + 60 * saved.offset;
        // A retired position cannot supply a quote until its frozen receipt has been materialized.
        if (
          header.incarnation !== saved.incarnation ||
          !data.getUint32(offset, true) ||
          data.getBigUint64(offset + 4, true) !== saved.cohortGeneration
        )
          continue;
      }
    }
    const book = decoded(
      accounts,
      k.book,
      k.producer,
      m.BOOK_DISCRIMINATOR,
      m.getBookDecoder(),
    );
    const price = decoded(
      accounts,
      k.price,
      k.producer,
      m.PRICE_DISCRIMINATOR,
      m.getPriceDecoder(),
    );
    requireValue(
      book.version === 1 &&
        price.version === 1 &&
        book.id === registration.id &&
        book.domain === domain &&
        book.market === market &&
        book.owner === k.owner &&
        book.capital === k.position &&
        price.book === k.book,
      "Invalid maker book",
    );
    if (
      !price.sequence ||
      price.structuralEpoch !== book.structuralEpoch ||
      !fresh(slot, price.slot, BigInt(book.shape.ttlSlots)) ||
      !fresh(now, price.time, LOCAL_DEV_RELAXED.quoteSeconds)
    )
      continue;
    requireValue(
      book.shape.bidCount <= 8 && book.shape.askCount <= 8,
      "Invalid route regions",
    );
    curves.push({
      shape: {
        ...book.shape,
        bids: book.shape.bids.slice(0, book.shape.bidCount),
        asks: book.shape.asks.slice(0, book.shape.askCount),
      },
      anchor: price.anchor,
      inventory: ip.core.q,
      baseLimit: lane.baseLimit - lane.reservedBase,
      buyConsumed: lane.consumedAsk,
      sellConsumed: lane.consumedBid,
    });
    ids.push(registration.id);
  }
  const lots = fundingTargetLots(f.impactAtoms, r.price);
  const bid = allocatePublishedFundingSide(curves, lots, 1),
    ask = allocatePublishedFundingSide(curves, lots, 0);
  if (!bid || !ask) return { kind: "insufficient-depth" as const };
  verifyFundingLegs(curves, lots, 1, bid);
  verifyFundingLegs(curves, lots, 0, ask);
  const grossOracle = lots * r.price,
    bound = grossOracle * BigInt(f.maxDeviationBps);
  if (
    bid.gross > ask.gross ||
    [bid, ask].some((side) => {
      const d = side.gross * 1_000_000n - grossOracle;
      return (d < 0n ? -d : d) * 10_000n > bound;
    })
  )
    return { kind: "invalid-spread" as const };
  const snapshot = await fundingSnapshotDigest(fence, accounts);
  const leg = (quantities: readonly bigint[]) =>
    quantities
      .map((n, i) => [ids[i], String(n)] as const)
      .filter(([, n]) => n !== "0");
  const routes = { bid: leg(bid.quantities), ask: leg(ask.quantities) };
  const manifest = JSON.stringify([
    "rivalt/v03/impact/" + f.version,
    hex(snapshot),
    routes,
    bid.gross.toString(),
    ask.gross.toString(),
  ]);
  const report = {
    epoch: a.epoch,
    sequence: a.sequence,
    observedSlot: slot,
    observedTime: now,
    oracleSequence: r.sourceSequence,
    oracleSource: r.source,
    universeRevision: f.universeRevision,
    impactAtoms: f.impactAtoms,
    lots,
    bidDepth: lots,
    askDepth: lots,
    bidGross: bid.gross,
    askGross: ask.gross,
    routeDigest: new Uint8Array(
      await crypto.subtle.digest("SHA-256", new TextEncoder().encode(manifest)),
    ),
  };
  return {
    kind: "ready" as const,
    schema: f.version,
    oraclePrice: r.price,
    interval: f.compressed ? 5n : 30n,
    nextSample: a.sequence ? a.acceptedAt + (f.compressed ? 5n : 30n) : 0n,
    domain,
    market,
    marketState,
    risk,
    funding,
    accumulator,
    report,
    routes,
    manifest,
    inputs: {
      contextSlot: fence,
      accounts,
      inputDigest: snapshot,
      calculation: { kind: "v03-funding-report", manifest },
    },
  };
}

/** One restart-safe keeper decision. Persist the signed transaction and reconcile its
 * finalized result using the existing sender. A retry re-reads the canonical epoch and sequence. */
export async function nextV03FundingAction(
  rpc: Pick<UserRpc, "call">,
  domainId: number,
  marketId: number,
  reporter: TransactionSigner,
  expectedSchema?: number,
) {
  const x = await readV03FundingReport(rpc, domainId, marketId, expectedSchema);
  if (x.kind === "due") {
    if (x.now < x.eligibleAt)
      return { kind: "waiting" as const, until: x.eligibleAt };
    return {
      kind: "finalize" as const,
      epoch: x.epoch,
      sequence: x.sequence,
      accumulator: x.accumulator,
      instruction: c.getFinalizeFundingInstruction({ ...x, epoch: x.epoch }),
    };
  }
  if (x.kind !== "ready") return x;
  if (x.report.observedTime < x.nextSample)
    return { kind: "waiting" as const, until: x.nextSample };
  const [role, bump] = await getProgramDerivedAddress({
    programAddress: clearing,
    seeds: [
      "role",
      u16.encode(domainId),
      u32.encode(marketId),
      Uint8Array.of(1),
      pk.encode(reporter.address),
    ],
  });
  const grant = await readCoherentAccounts(
    rpc,
    [role],
    "confirmed",
    x.inputs.contextSlot,
  );
  if (!grant.value[0]) return { kind: "reporter-unavailable" as const };
  const auth = decoded(
    new Map([[role, grant.value[0]]]),
    role,
    clearing,
    c.ROLE_DISCRIMINATOR,
    c.getRoleDecoder(),
  );
  if (
    auth.version !== x.schema ||
    auth.bump !== bump ||
    auth.domain !== x.domain ||
    auth.market !== marketId ||
    auth.tag !== 1 ||
    auth.key !== reporter.address ||
    auth.enabled !== 1 ||
    auth.expiry <= x.report.observedTime
  )
    return { kind: "reporter-unavailable" as const };
  return {
    kind: "sample" as const,
    epoch: x.report.epoch,
    sequence: x.report.sequence,
    accumulator: x.accumulator,
    inputs: x.inputs,
    instruction: c.getSamplePremiumInstruction({
      ...x,
      ...x.report,
      role,
      reporter,
    }),
    manifest: x.manifest,
    observation: fundingObservation(x),
  };
}
/** Compare economics across independent reads, excluding the RPC context
 * slot, local clock and snapshot digest, which can differ between banks. */
export function fundingObservation(x: Extract<Awaited<ReturnType<typeof readV03FundingReport>>, {kind:"ready"}>) {
  const r = x.report;
  const values = [x.schema, x.domain, x.market, r.epoch, r.sequence, r.universeRevision,
    r.oracleSource, r.oracleSequence, x.oraclePrice, r.impactAtoms, r.lots, r.bidGross, r.askGross,
    x.interval, JSON.stringify(x.routes)];
  return {
    time: r.observedTime, slot: r.observedSlot, interval: x.interval,
    source: r.oracleSource, economics: JSON.stringify(values.map(String)),
  };
}
