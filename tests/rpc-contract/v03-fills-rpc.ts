/** Real JIT and explicit routes across three funded makers and two quote programs. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import {
  address,
  getAddressDecoder,
  getAddressEncoder,
  getProgramDerivedAddress,
  AccountRole,
  type Address,
  type Instruction,
  type ReadonlyUint8Array,
} from "@solana/kit";
import {
  AddressLookupTableAccount,
  AddressLookupTableProgram,
  Keypair,
  PublicKey,
  type TransactionInstruction,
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
  type V03NomineeAccounts,
} from "@rivalt/sdk/v03-execution";
import {
  isolatedPositionShard,
  riskDirectoryPath,
  riskPageAddress,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { verifyDueFunding } from "./v03-funding-boundary-svm.js";
import { fixtureKey, payerKey } from "./harness.js";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { type ExpectedInstructionError } from "./instruction-errors.js";

const parent = process.env.RIVALT_RUN_DIR!,
  dir = parent + "/fills";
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
const lookupTables: AddressLookupTableAccount[] = [];
let changePrice: (() => Promise<void>) | undefined;
const url = process.env.RIVALT_RPC_URL!,
  wsUrl = process.env.RIVALT_WS_URL!;
let secondCpiBudget = 1_400_000;
const shortageLabel = "route second maker CPI exhausts signed compute budget";
const main = await openCanonicalRpcHarness(url, wsUrl, dir, {
  deferFinality: true,
  instructionConformance: () => false,
  computeUnitLimit: (l) =>
    l === shortageLabel
      ? secondCpiBudget
      : l.startsWith("route ")
        ? 1_400_000
        : undefined,
  observeOutcomes: (l) => l === shortageLabel,
  measureComputeBoundary: (l) => l === shortageLabel,
  heapSize: (l) => (l.startsWith("route ") ? 256 * 1024 : undefined),
  lookupTables: (l) => (l.startsWith("route ") ? lookupTables : undefined),
  beforeBroadcast: async (l) => {
    if (l === "route JIT with live reprice") await changePrice!();
  },
});
const aux = await openCanonicalRpcHarness(url, wsUrl, dir + "/reprice", {
  instructionConformance: () => false,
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
      shard = await isolatedPositionShard(position, 0, 16);
    if (used.has(shard)) continue;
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
const occupied = new Set([await isolatedPositionShard(traderPos, 0, 16)]);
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
  at("long", await isolatedPositionShard(traderPos, 0, 16)),
  ...makers.map((m) => at("short", m.shard)),
];
const dirs = new Set<Address>();
const pageKeys = await Promise.all(pages.map(riskPageAddress));
async function prepare(target: RiskPage) {
  const path = await riskDirectoryPath(target);
  const key = await riskPageAddress(target);
  if (!dirs.has(path[0].address)) {
    await h.send("prepare root " + target.shard, [
      v.getPrepareDirectoryRootInstruction({
        payer,
        layout,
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
const amounts = [98n, 99n, 104n];
const shape = {
  mode: 1,
  ttlSlots: 800,
  target: 0n,
  skewStep: 1n,
  skewTick: 0n,
  longCap: 1n,
  shortCap: 1n,
  bidCount: 1,
  askCount: 1,
  bids: [],
  asks: [],
};
const levels = Array.from({ length: 8 }, (_, i) => ({
  endLots: i === 0 ? 1n : 0n,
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
    structural?: bigint;
    fee?: bigint;
    expirySlot?: bigint;
    expiryTime?: bigint;
    genesis?: Uint8Array;
    otherMarkets?: { state: Address; risk: Address }[];
  } = {},
) {
  const nominees = opts.nominees ?? makers;
  const margin = packed ? cross : traderMargin,
    record = packed ? crossRecord : traderRecord;
  const ma = v.getMarginDecoder().decode(await read(margin));
  const r = v.getExecutionRecordDecoder().decode(await read(record));
  const generation = packed
    ? (ma.slots.find((s) => s.market === 0)?.generation ?? 1n)
    : v.getIsolatedDecoder().decode(await read(traderPos)).core.generation;
  const intent = {
    schema: 1,
    signatureVersion: 1,
    genesis:
      opts.genesis ??
      v.getOrderSigningDomainDecoder().decode(await read(signing)).genesis,
    market: 0,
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
  return buildV03MarketOrder(
    exact ? "explicit" : "best",
    {
      signer: owner,
      domain,
      signing,
      market,
      marketState,
      risk,
      layout,
      budget,
      fees,
      ledger,
      margin,
      record,
      intent,
    },
    {
      traderPosition: packed ? undefined : traderPos,
      nominees: nominees as V03NomineeAccounts[],
      otherMarkets: opts.otherMarkets,
      pages: coverage,
    },
  );
}
const kit = (ix: TransactionInstruction): Instruction => ({
  programAddress: ix.programId.address,
  accounts: ix.keys.map((k) => ({
    address: k.pubkey.address,
    role: k.isSigner
      ? k.isWritable
        ? AccountRole.WRITABLE_SIGNER
        : AccountRole.READONLY_SIGNER
      : k.isWritable
        ? AccountRole.WRITABLE
        : AccountRole.READONLY,
  })),
  data: ix.data,
});
async function prepareTable(ix: Instruction) {
  const slot = await rpc.call("getSlot", [{ commitment: "finalized" }]);
  const [create, table] = await AddressLookupTableProgram.createLookupTable({
    authority: payer.publicKey,
    payer: payer.publicKey,
    recentSlot: slot,
  });
  await h.send("create actual account lookup table", [kit(create)]);
  const keys = [
    ...new Set([
      ...ix.accounts!.map((m) => m.address).filter((k) => k !== owner.address),
      cross,
      crossRecord,
    ]),
  ];
  for (let i = 0; i < keys.length; i += 18)
    await h.send("extend lookup table " + i, [
      kit(
        AddressLookupTableProgram.extendLookupTable({
          authority: payer.publicKey,
          payer: payer.publicKey,
          lookupTable: table,
          addresses: keys.slice(i, i + 18).map((k) => new PublicKey(k)),
        }),
      ),
    ]);
  const item = new AddressLookupTableAccount({
    key: table,
    state: AddressLookupTableAccount.deserialize(await read(table.address)),
  });
  assert.equal(item.state.addresses.length, keys.length);
  lookupTables.push(item);
}
const SCALE = 1_000_000n;
const i128 = (b: Buffer, offset: number, signed: boolean) =>
  b.readBigUInt64LE(offset) +
  ((signed ? b.readBigInt64LE(offset + 8) : b.readBigUInt64LE(offset + 8)) <<
    64n);
async function reconcile(label: string) {
  const positions = await Promise.all(
    [traderPos, ...makers.map((m) => m.position)].map(async (key) =>
      v.getIsolatedDecoder().decode(await read(key)),
    ),
  );
  const crossAccount = v.getMarginDecoder().decode(await read(cross)),
    cl = v.getCashLedgerDecoder().decode(await read(ledger)),
    fs = v.getFeeLaneDecoder().decode(await read(fees));
  const mark = v.getMarketRiskEntryDecoder().decode(await read(risk));
  const all = [...positions.map((ip) => ip.core), ...crossAccount.slots];
  const sum = (a: bigint[]) => a.reduce((x, y) => x + y, 0n);
  assert.equal(sum(all.map((l) => l.q)), 0n, label);
  assert.equal(
    sum(
      all.map(
        (l) =>
          l.q * mark.price -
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
      async (k) => v.getMarginDecoder().decode(await read(k)).cash,
    ),
  );
  assert.equal(
    sum(positions.map((p) => p.cash)) + crossAccount.cash + sum(rootCash),
    cl.activeAtoms,
    label,
  );
  assert.equal(cl.feeAtoms, fs.insuranceAtoms + fs.protocolAtoms, label);
  assert.equal(await token(vault), cl.activeAtoms + cl.feeAtoms + 7n, label);
  const members = new Map<
    string,
    { q: bigint; w: bigint; cash: bigint; gen: bigint }
  >();
  const refs = [traderRecord, ...makers.map((m) => m.record)];
  for (const [i, p] of positions.entries()) {
    const r = v.getExecutionRecordDecoder().decode(await read(refs[i]));
    assert.equal(r.indexed, Number(p.core.q !== 0n), label);
    if (!r.indexed) continue;
    const q = p.core.q,
      w =
        p.core.basis -
        p.cash * SCALE -
        p.core.trading -
        p.core.funding -
        p.core.checkpoint;
    const d = (q < 0n ? -q : q) * 1_000_000_000_000n,
      n = q < 0n ? -w : w;
    const tick = n / d - (n % d < 0n ? 1n : 0n);
    const offset = Number(((tick % 64n) + 64n) % 64n);
    assert.equal(r.pageId, (tick - BigInt(offset)) / 64n);
    assert.equal(r.offset, offset);
    assert.equal(r.side, Number(q < 0n));
    const key = await riskPageAddress({
      market: 0,
      side: q < 0n ? "short" : "long",
      shard: r.shard,
      index: r.pageId,
    });
    members.set(key + "/" + offset, {
      q,
      w,
      cash: p.cash,
      gen: r.cohortGeneration,
    });
  }
  for (const key of pageKeys) {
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
        [ex ? 1 : 0, ex?.q ?? 0n, ex?.w ?? 0n, ex?.cash ?? 0n],
        label,
      );
      if (ex) assert.equal(b.readBigUInt64LE(start + 4), ex.gen);
    }
  }
  return {
    q: positions.map((p) => p.core.q),
    cash: positions.map((p) => p.cash),
    fees: cl.feeAtoms,
    packed: crossAccount.slots.map((s) => s.q),
  };
}
try {
  const init = { governance, protocol, market };
  await h.send(
    "configure funded market capacity and fixed primary layout",
    [
      v.getInitializeExposureBudgetInstruction({
        ...init,
        budget,
        maximum: 6n,
        makerStressBps: 200,
      }),
      v.getConfigureRiskLayoutInstruction({
        ...init,
        layout,
        shards: 16,
        tickWidth: 1_000_000_000_000n,
        cohortBaseCap: 20n,
      }),
    ],
    [governance],
  );
  const activate = v.getActivateLocalMarketInstruction({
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
          amount: 600n,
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
        deposit(signer, source.address, margin, 600n),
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
            shape: { ...shape, bids: levels, asks: levels },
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
          amount: 600n,
          baseLimit: 2n,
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
  await prepareTable(best);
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
  const feeState = v.getFeeLaneDecoder().decode(await read(fees));
  assert.deepEqual(
    [feeState.protocolAtoms, feeState.insuranceAtoms, feeState.insuranceCarry],
    [3n, 1n, 0],
  );
  const extras = [
    at("short", await isolatedPositionShard(traderPos, 0, 16)),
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
  const isolatedShard = await isolatedPositionShard(traderPos, 0, 16);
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
  const reversed = v.getIsolatedDecoder().decode(await read(traderPos));
  // Old long basis 98; 293/3 close is rounded down in subatoms. The complement preserves exact route notional.
  assert.equal(reversed.core.trading, 666_666n);
  assert.equal(reversed.core.basis, -195_333_334n);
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
  const others: { state: Address; risk: Address }[] = [];
  await h.send("fund creation of packed risk inputs", [
    getTransferSolInstruction({
      source: payer,
      destination: governance.address,
      amount: 90_000_000n,
    }),
  ]);
  for (let id = 1; id <= 15; id++) {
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
          price: BigInt(100 + id) * SCALE,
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
          initialBps: 1000,
          maintenanceBps: 500,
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
    await h.send(
      "authenticate and attach occupied market " + id,
      [
        v.getRefreshRiskSnapshotInstruction({
          domain,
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
    others.push({ state, risk: input });
    if (id !== 3 && id !== 15) continue;
    const coverage = broad.filter((p) => p.shard === makers[0].shard);
    const scope = { ...onlyA, otherMarkets: others };
    const openPacked = await order(true, 1n, 99n, [1n], true, coverage, scope);
    await prepareTable(openPacked);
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
    tables: lookupTables,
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
  await main.flush();
  writeFileSync(
    dir + "/summary.json",
    serialized({
      stats: main.checks,
      confirmedElapsedMs,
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
} finally {
  try {
    await main.flush();
    await aux.flush();
  } finally {
    main.ws.close();
    aux.ws.close();
  }
}
