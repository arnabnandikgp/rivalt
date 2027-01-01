/** Signed capital and firm publication operations on identical schema-7 clearing banks. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import {
  address,
  getU32Encoder,
  getAddressDecoder,
  getAddressEncoder,
  getCompiledTransactionMessageDecoder,
  getProgramDerivedAddress,
  getTransactionDecoder,
  lamports,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { FailedTransactionMetadata, LiteSVM } from "litesvm";
import * as c from "@rivalt/sdk/unified";
import { maker, signCanonicalInstructions } from "@rivalt/sdk";
import { fundLocalWallet } from "./local-sol.js";
import { svmInstructionError } from "./instruction-errors.js";

function artifact(path: string, table: string, name: string) {
  const code = readFileSync(path);
  const hash = createHash("sha256").update(code).digest("hex");
  assert(
    readFileSync(table, "utf8")
      .split("\n")
      .includes(hash + "  " + name + ".so"),
    name,
  );
  return code;
}
const firm = process.argv[4] === "--firm";
const enroll = process.argv[4] === "--enroll";
const replace = process.argv[4] === "--replace";
const laneEnd = process.argv[4] === "--lane";
const register = process.argv[4] === "--producer";
const opening = process.argv[4] === "--opening";
const control = process.argv[4] === "--control";
const needsGov = register || enroll || opening;
const adjust = process.argv[4] === "--adjust";
const binary = adjust
  ? "adjust"
  : control
    ? "control"
    : opening
      ? "opening"
      : register
        ? "producer"
        : laneEnd
          ? "lane"
          : enroll
            ? "enroll"
            : replace
              ? "replace"
              : firm
                ? "firm"
                : "exit";
const lean = artifact(
  process.argv[3],
  "onchain-lean/program/" + binary + ".sha256",
  binary,
);
const rust = artifact(
  join(process.argv[2], "rivalt_v03_clearing.so"),
  "onchain-lean/pilots/rust.sha256",
  "rivalt_v03_clearing",
);
const program = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const key = (n: number) =>
  getAddressDecoder().decode(new Uint8Array(32).fill(n));
const bytes = (a: Address) => Array.from(getAddressEncoder().encode(a));
const [payer, owner, updater, other] = await Promise.all(
  [131, 132, 133, 134].map((n) => Keypair.fromSeed(new Uint8Array(32).fill(n))),
);
const domain = key(5),
  zero = key(0),
  max = (1n << 64n) - 1n;
const budget = {
  computeUnitLimit: 1_400_000,
  heapSize: 256 * 1024,
  loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
};
function resize(data: ArrayLike<number>, size: number) {
  const buf = Buffer.alloc(size, 0xa5);
  Buffer.from(data).copy(buf);
  return buf;
}

type Options = {
  count?: number;
  noSign?: boolean;
  readOnly?: 1 | 2;
  badProgram?: number;
  noGov?: boolean;
  sharedSigner?: boolean;
  rent?: "short" | "exact" | "low" | "base" | "firstShort" | "firstOnly";
  producer?: { id: Address; elf: Buffer; linked: Address; data?: Buffer };
};
async function compare(
  label: string,
  actor: typeof owner,
  ix: Instruction,
  o: Options,
  records: [number, Address, Buffer][],
  pdas: { seeds: number[][]; address: number[] }[],
  now?: { slot: bigint; time: bigint },
) {
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    if (o.producer) {
      const { id, elf, linked, data } = o.producer;
      svm.addProgram(id, elf);
      if (data) {
        const info = svm.getAccount(linked);
        assert(info.exists);
        const space = BigInt(data.length);
        svm.setAccount({
          address: linked,
          programAddress:
            o.badProgram === (opening ? 10 : 7) ? key(91) : info.programAddress,
          executable: false,
          space,
          data,
          lamports: lamports(svm.minimumBalanceForRentExemption(space)),
        });
      }
    }
    const marginRent = svm.minimumBalanceForRentExemption(
      opening ? 157n : 1698n,
    );
    const rent = opening
      ? marginRent + svm.minimumBalanceForRentExemption(191n)
      : register
        ? marginRent + svm.minimumBalanceForRentExemption(215n)
        : svm.minimumBalanceForRentExemption(1750n);
    const balances = {
      firstShort: marginRent - 1n,
      firstOnly: marginRent,
      short: rent - 1n,
      exact: rent,
      low: rent + 1n,
      base: rent + svm.minimumBalanceForRentExemption(0n),
    };
    fundLocalWallet(
      svm,
      actor.address,
      lamports(o.rent ? balances[o.rent] : 1000000000n),
    );
    for (const a of needsGov ? [payer, other] : [payer])
      fundLocalWallet(svm, a.address, lamports(1000000000n));
    if (now) {
      const clock = svm.getClock();
      clock.slot = now.slot;
      clock.unixTimestamp = now.time;
      svm.setClock(clock);
    }
    for (const [i, address, data] of records) {
      const space = BigInt(data.length);
      svm.setAccount({
        address,
        programAddress:
          o.badProgram === i
            ? key(91)
            : (opening && (i === 11 || i === 12)) || (control && i === 6)
              ? o.producer!.id
              : program,
        executable: false,
        space,
        data,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
    return svm;
  }
  const a = bank(rust),
    b = bank(lean);
  const signed = await signCanonicalInstructions(
    {
      async getLatestBlockhash() {
        return {
          blockhash: a.latestBlockhash(),
          lastValidBlockHeight: 999999n,
        };
      },
    },
    payer,
    [ix],
    budget,
    [
      ...(needsGov && !o.noGov && !o.sharedSigner && o.count !== 0
        ? [other]
        : []),
      ...(o.noSign || (o.count ?? 7) < (needsGov ? 2 : 1) ? [] : [actor]),
    ],
  );
  const wire = signed.transaction.serialize();
  const msg = getCompiledTransactionMessageDecoder().decode(
    getTransactionDecoder().decode(wire).messageBytes,
  );
  assert(
    msg.version === 1 &&
      msg.numInstructions === 1 &&
      wire.length <= 4096 &&
      msg.numStaticAccounts <= 64,
  );
  const keys = msg.staticAccounts;
  assert.equal(keys[msg.instructionHeaders[0].programAccountIndex], program);
  const { instructionData, instructionAccountIndices: indices } =
    msg.instructionPayloads[0];
  const {
    numSignerAccounts: sigs,
    numReadonlySignerAccounts: ro,
    numReadonlyNonSignerAccounts: rest,
  } = msg.header;
  function images(svm: LiteSVM) {
    return indices.map((i) => {
      const q = svm.getAccount(keys[i]),
        signer = i < sigs;
      return {
        address: bytes(keys[i]),
        program: bytes(q.exists ? q.programAddress : zero),
        signer,
        writable: signer ? i < sigs - ro : i < keys.length - rest,
        executable: q.exists && q.executable,
        lamports: String(q.exists ? q.lamports : 0n),
        data: q.exists ? Array.from(q.data) : [],
      };
    });
  }
  const initial = images(a);
  const clock = a.getClock();
  const base = a.minimumBalanceForRentExemption(0n);
  const rate = a.minimumBalanceForRentExemption(1n) - base;
  assert.deepEqual(initial, images(b));
  function run(svm: LiteSVM) {
    const tx = svm.sendTransaction(getTransactionDecoder().decode(wire));
    const failed = tx instanceof FailedTransactionMetadata;
    const meta = failed ? tx.meta() : tx;
    function transactionError(failure: FailedTransactionMetadata) {
      const err = failure.err();
      if (typeof err === "object" && "accountIndex" in err) {
        assert.equal(
          err.constructor.name,
          "TransactionErrorInsufficientFundsForRent",
        );
        assert.equal(keys[err.accountIndex], actor.address);
        return "InsufficientFundsForRent";
      }
      return svmInstructionError(failure);
    }
    const error = failed ? transactionError(tx) : null;
    const calls = meta
      .innerInstructions()
      .flat()
      .map((inner) => {
        const ins = inner.instruction();
        return {
          program: bytes(keys[ins.programIdIndex()]),
          accounts: Array.from(ins.accounts(), (i) => bytes(keys[i])),
          data: Array.from(ins.data()),
        };
      });
    const cu = Number(meta.computeUnitsConsumed());
    assert(cu > 0 && cu <= budget.computeUnitLimit);
    if (!needsGov && !control) assert.equal(calls.length, 0, label);
    const events = meta
      .logs()
      .filter((x) => x.startsWith("Program data: "))
      .map((x) => Array.from(Buffer.from(x.slice(14), "base64")));
    if (!adjust && !laneEnd && !opening && !control)
      assert.equal(events.length, 0, label);
    assert.equal(meta.returnData().data().length, 0, label);
    const post = images(svm);
    if (failed) assert.deepEqual(post, initial, label);
    return { cu, error, post, calls, events };
  }
  const first = run(a),
    second = run(b);
  assert.deepEqual(second.error, first.error, label);
  assert.deepEqual(second.calls, first.calls, label);
  assert.deepEqual(second.events, first.events, label);
  assert.deepEqual(second.post, first.post, label);
  console.log(
    JSON.stringify({
      label,
      program: bytes(program),
      accounts: initial,
      slot: String(clock.slot),
      time: String(clock.unixTimestamp),
      base: Number(base),
      rate: Number(rate),
      ix: Array.from(instructionData),
      pdas,
      post: first.post,
      calls: first.calls,
      events: first.events,
      error: first.error,
      rust: first.cu,
      lean: second.cu,
      size: wire.length,
      keys: keys.length,
    }),
  );
}

const ids = [
  address("HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU"),
  address("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe"),
];

if (adjust) {
  const unit = 10n ** 12n,
    limit = 10n ** 15n,
    now = 10000n;
  const id = Uint8Array.of(7, 0, 0, 0),
    mid = Uint8Array.of(2, 0, 0, 0),
    shard = new Uint8Array(2),
    did = Uint8Array.of(3, 0);
  const pk = (k: Address) => Uint8Array.from(bytes(k));
  const pdas: { seeds: number[][]; address: number[] }[] = [];
  async function derive(label: string, ...parts: Uint8Array[]) {
    const seeds = [Buffer.from(label), ...parts];
    const pair = await getProgramDerivedAddress({
      programAddress: program,
      seeds,
    });
    pdas.push({
      seeds: [...seeds.map((s) => [...s]), [pair[1]]],
      address: bytes(pair[0]),
    });
    return pair;
  }
  const [d, db] = await derive("domain", did),
    [budgetKey, bb] = await derive("exposure_cap", mid, shard),
    [registration, rb] = await derive("maker", id),
    [margin, mb] = await derive("margin", pk(owner.address), id),
    [lane, lb] = await derive("maker_cap", id, mid, shard),
    [position, pb] = await derive("iso", pk(margin), mid, shard),
    [layout, xb] = await derive("risk_layout", mid),
    [record, eb] = await derive("exec", pk(position)),
    [market] = await derive("market", mid),
    [state, sb] = await derive("mstate", mid),
    [risk, kb] = await derive("risk_snap", did, mid),
    [ledger, cb] = await derive("cash", did, shard),
    [pool, tb] = await derive("settle", mid, shard);
  const fixed = pdas.length;
  type Test = Options & {
    into?: boolean;
    q?: bigint;
    trade?: bigint;
    funding?: bigint;
    index?: bigint;
    checkpoint?: bigint;
    price?: bigint;
    amount?: bigint;
    cash?: bigint;
    free?: bigint;
    fraction?: bigint;
    width?: bigint;
    initial?: number;
    stress?: number;
    orders?: number;
    held?: bigint;
    lots?: bigint;
    reserved?: bigint;
    slots?: number;
    session?: boolean;
    badSlot?: number;
    marginSeq?: bigint;
    laneSeq?: bigint;
    recSeq?: bigint;
    generation?: bigint;
    expectedMargin?: bigint;
    expectedRecord?: bigint;
    cap?: bigint;
    neighbor?: boolean;
    ledgerSeq?: bigint;
    poolSeq?: bigint;
    active?: bigint;
    dust?: bigint;
    resources?: bigint;
    age?: bigint;
    lag?: bigint;
    overdue?: boolean;
    config?: bigint;
    status?: number;
    suffix?: number;
    length?: number;
    bool?: number;
    flip?: [number, number];
    readonlyIndex?: number;
    omit?: number;
    extra?: number;
    duplicate?: [number, number];
    reverse?: boolean;
  };
  const small = { trade: -1n, fraction: 1n };
  const placed = { q: 1n, cash: 80n, amount: 61n };
  const moved = { ...placed, trade: -unit - 2n, fraction: 1n };
  const cases: [string, Test][] = [
    ["top up", { into: true }],
    ["release", {}],
    ["zero top up", { into: true, amount: 0n }],
    ["zero release", { amount: 0n }],
    ["empty root", { into: true, free: 0n }],
    ["exact root", { into: true, free: 5n }],
    ["release all", { amount: 50n }],
    ["cash short", { amount: 51n }],
    ["root cap", { free: limit - 5n }],
    ["root overflow", { free: limit - 4n }],
    ["lane cap", { into: true, cash: limit - 5n }],
    ["lane cap plus remainder", { into: true, cash: limit - 5n, fraction: 1n }],
    ["fraction above scale", { fraction: unit }],
    ["source at cap with remainder", { cash: limit, fraction: 1n }],
    ["full width", { amount: max }],
    ["top up full width", { amount: max, into: true }],
    ["tail covered", small],
    ["tail overdrawn", { trade: -2n, fraction: 1n }],
    ["tail excess", { trade: -1n, fraction: unit - 1n }],
    ["whole paid", { trade: -unit, fraction: unit - 1n }],
    ["whole plus covered", { trade: -unit - 1n, fraction: 1n }],
    ["whole plus excess", { trade: -unit - 1n, fraction: 2n }],
    ["whole plus short", { trade: -unit - 1n }],
    [
      "wide debt",
      { cash: limit, trade: -100000000n * unit - 1n, active: 100000001n },
    ],
    ["debt at capacity", { trade: -45n * unit }],
    ["debt after capacity", { trade: -45n * unit - 1n }],
    ["net claim", { trade: 3n, funding: -1n }],
    ["offset profit", { trade: -2n, funding: 5n }],
    ["both owed", { trade: -2n, funding: -3n, fraction: 4n }],
    ["zero net", { trade: 2n, funding: -2n }],
    ["gain unspendable", { cash: 4n, trade: 100n * unit }],
    ["debt unchanged on deposit", { ...small, into: true }],
    ["ledger exact", { trade: -unit, active: 1n }],
    ["ledger short", { trade: -unit, active: 0n }],
    ["empty active tail", { ...small, active: 0n }],
    ["ledger excess", { ...small, active: limit }],
    ["ledger exhausted", { ...small, ledgerSeq: max }],
    ["shard exhausted", { ...small, poolSeq: max }],
    ["pool overflow", { ...small, resources: (1n << 128n) - 1n }],
    ["dust overflow", { trade: -1n, dust: (1n << 128n) - 1n }],
    ["full root slots", { slots: 16 }],
    ["full root session", { slots: 16, session: true }],
    ["root session", { session: true }],
    ["stale root", { expectedMargin: 0n }],
    ["stale record", { expectedRecord: 0n }],
    ["root counter", { marginSeq: max }],
    ["record counter", { recSeq: max }],
    ["lane counter", { laneSeq: max }],
    ["last root update", { marginSeq: max - 1n }],
    ["late root", { ...small, marginSeq: max }],
    ["late lane", { ...small, laneSeq: max }],
    ["claim sequence", { ...small, recSeq: max }],
    ["pending flat", { orders: 1, held: 45n }],
    ["pending short", { orders: 1, held: 46n }],
    ["pending open", { orders: 2, q: -2n, held: 3n }],
    ["orphan reservation", { held: 1n }],
    ["headroom exact", { q: 1n, reserved: 6n }],
    ["headroom short", { q: -1n, reserved: 7n }],
    ["reserved excess", { reserved: 8n }],
    ["stress excess", { stress: 10001 }],
    ["stress exact", { q: 1n, cash: 16n }],
    ["stress short", { q: 1n, cash: 15n }],
    [
      "separate ceilings",
      { q: 1n, price: 100000001n, cash: 17n, fraction: unit - 1n },
    ],
    ["separate funded", { q: 1n, price: 100000001n, cash: 18n }],
    [
      "exact marked loss",
      { q: 1n, price: 99999999n, cash: 16n, fraction: 1000000n },
    ],
    [
      "marked loss short",
      { q: 1n, price: 99999999n, cash: 16n, fraction: 999999n },
    ],
    ["large gain", { q: 1n, price: 200000000n, cash: 26n }],
    ["max age", { age: 600n, lag: 4000n }],
    ["time stale", { age: 601n }],
    ["slot stale", { lag: 4001n }],
    ["funding overdue", { overdue: true }],
    ["config changed", { config: 4n }],
    ["default hold", { status: 1 }],
    ["missing market state", { omit: 9 }],
    ["missing snapshot", { omit: 10 }],
    ["missing ledger", { ...small, omit: 11 }],
    ["missing pool", { ...small, omit: 12 }],
    ["unused ledger", { extra: 11 }],
    ["late surplus", { ...small, extra: 1 }],
    ["duplicate risk", { extra: 10 }],
    ["duplicate writable", { extra: 4 }],
    ["missing signer", { noSign: true }],
    ["reversed settlement", { ...small, reverse: true }],
    ["suffix", { suffix: 19 }],
    ["invalid flag", { bool: 2 }],
    ["missing old page", { ...placed, omit: 13 }],
    ["missing next page", { ...moved, omit: 14 }],
    ["stale generation", { ...moved, generation: 3n }],
    ["same tick", { q: 1n, width: 100000000n, neighbor: true }],
    ["neighbor", { ...moved, neighbor: true }],
    ["insufficient cap", { q: 2n, cap: 1n }],
  ];
  for (const q of [1n, -1n])
    for (const into of [true, false]) {
      const base = { q, into, cash: 80n, free: 100n, amount: 61n };
      cases.push(
        ["direction " + q + " " + into, base],
        ["page order " + q + " " + into, { ...base, reverse: true }],
        [
          "funded change " + q + " " + into,
          {
            ...base,
            checkpoint: q * 5n,
            index: 7n,
            trade: -unit,
            fraction: 3n,
          },
        ],
        [
          "mark change " + q + " " + into,
          {
            ...base,
            price: 101000000n,
            neighbor: true,
            trade: unit + 1n,
            index: -5n,
          },
        ],
        [
          "small tick " + q + " " + into,
          { ...base, width: 1n, fraction: unit - 1n },
        ],
      );
    }
  for (let i = 0; i < 16; i++)
    cases.push(["occupied slot " + i, { slots: 16, badSlot: i }]);
  for (let i = 0; i < 9; i++) cases.push(["prefix " + i, { count: i }]);
  for (let i = 8; i < 33; i++) cases.push(["data " + i, { length: i }]);
  for (const i of [3, 4, 5, 8, 11, 12, 13, 14])
    cases.push(["read only " + i, { ...moved, readonlyIndex: i }]);
  for (const i of [1, 2, 3, 4, 5, 6, 7, 8])
    cases.push(["wrong owner " + i, { badProgram: i }]);
  for (const [i, j] of [
    [2, 46],
    [2, 78],
    [2, 214],
    [3, 78],
    [3, 80],
    [3, 91],
    [4, 10],
    [4, 46],
    [4, 190],
    [5, 10],
    [5, 42],
    [5, 44],
    [5, 53],
    [8, 74],
    [8, 75],
    [8, 81],
  ] as const)
    cases.push(["binding " + i + " " + j, { flip: [i, j] }]);
  for (const i of [3, 4, 5, 8])
    cases.push(["repeat " + i, { duplicate: [i, 0] }]);

  for (const [label, o] of cases) {
    pdas.length = fixed;
    const q = o.q ?? 0n,
      cash = o.cash ?? 50n,
      fraction = o.fraction ?? 0n,
      amount = o.amount ?? 5n,
      into = o.into ?? false;
    const index = o.index ?? 0n,
      width = o.width ?? 1000000n,
      orders = o.orders ?? 0;
    const empty = {
      market: 2,
      q: 0n,
      basis: 0n,
      checkpoint: 0n,
      trading: 0n,
      funding: 0n,
      generation: 15n,
      reservations: 0n,
      openOrders: 0,
    };
    const core = {
      ...empty,
      q,
      basis: q * 100n * unit,
      checkpoint: o.checkpoint ?? 0n,
      trading: o.trade ?? 0n,
      funding: o.funding ?? 0n,
      reservations: o.held ?? 0n,
      openOrders: orders,
    };
    const realized = core.trading + core.funding + core.checkpoint - q * index;
    const loss = into || realized >= 0n ? 0n : -realized,
      tail = loss % unit,
      used = tail < fraction ? tail : fraction;
    const debit = (loss - used + unit - 1n) / unit;
    const accounts = [
      owner.address,
      d,
      registration,
      margin,
      lane,
      position,
      budgetKey,
      layout,
      record,
      state,
      risk,
      ledger,
      pool,
    ];
    const data = [
      Buffer.alloc(0),
      Buffer.from(
        c.getDomainEncoder().encode({
          version: 7,
          bump: db,
          id: 3,
          mint: key(24),
          vault: key(26),
          vaultBump: 21,
          signerBump: 19,
          nextMarket: 4,
        }),
      ),
      Buffer.from(
        c.getMakerRegistrationEncoder().encode({
          version: 7,
          bump: rb,
          id: 7,
          domain: d,
          owner: owner.address,
          margin,
          producer: ids[0],
          programData: key(62),
          approvedHash: new Uint8Array(32).fill(63),
          authorityEpoch: 10n,
          active: 1,
        }),
      ),
      resize(
        c.getMarginEncoder().encode({
          version: 7,
          bump: mb,
          domain: d,
          owner: owner.address,
          id: 7,
          mode: 0,
          kind: 1,
          homeShard: 0,
          closed: 0,
          cash: o.free ?? 10n,
          reserved: 0n,
          children: 2,
          sequence: o.marginSeq ?? 17n,
          delegate: key(66),
          delegateExpiry: 888n,
          delegateFlags: 8,
          slots: Array.from({ length: o.slots ?? 0 }, (_, i) => ({
            ...empty,
            market: i + 1,
            trading: o.badSlot === i ? 1n : 0n,
          })),
          liquidationSession: o.session ? 1n : 0n,
        }),
        1698,
      ),
      Buffer.from(
        c.getMakerLaneEncoder().encode({
          version: 7,
          bump: lb,
          registration,
          market: 2,
          position,
          book: key(22),
          price: key(23),
          baseLimit: o.lots ?? 7n,
          reservedBase: o.reserved ?? 0n,
          depthEpoch: 14n,
          sequence: o.laneSeq ?? 28n,
          consumedBid: 2n,
          consumedAsk: 1n,
          active: 1,
        }),
      ),
      Buffer.from(
        c.getIsolatedEncoder().encode({
          version: 7,
          bump: pb,
          margin,
          subId: 0,
          closed: 0,
          cash,
          core,
          fundedRemainder: fraction,
        }),
      ),
      Buffer.from(
        c.getExposureBudgetEncoder().encode({
          version: 7,
          bump: bb,
          market,
          maximum: 30n,
          makerStressBps: o.stress ?? 100,
          riskRevision: 12n,
          assigned: 21n,
          sequence: 11n,
        }),
      ),
      Buffer.from(
        c.getRiskLayoutEncoder().encode({
          version: 7,
          bump: xb,
          domain: d,
          market: 2,
          tickWidth: width,
          shards: 8,
          cohortBaseCap: o.cap ?? 500n,
        }),
      ),
      Buffer.alloc(0),
      Buffer.from(
        c
          .getMarketStateEncoder()
          .encode({ version: 7, bump: sb, market, revision: 5n, status: 2 }),
      ),
      Buffer.from(
        c.getMarketRiskEntryEncoder().encode({
          version: 7,
          bump: kb,
          profile: 1,
          domain: d,
          market,
          marketId: 2,
          source: key(37),
          sourceSequence: 3n,
          publishSlot: now - (o.lag ?? 0n),
          publishTime: now - (o.age ?? 0n),
          price: o.price ?? 100000000n,
          confidence: 0n,
          confidenceBps: 1,
          configRevision: o.config ?? 5n,
          initialBps: o.initial ?? 1000,
          maintenanceBps: 500,
          fundingIndex: index,
          fundingEpoch: 1n,
          nextFundingTime: now + (o.overdue ? 0n : 3600n),
          settlementStatus: o.status ?? 0,
          riskPolicyVersion: 1n,
          defaultEpoch: o.status ? 1n : 0n,
          sequence: 4n,
          crossHolds: 0,
          isolatedDefault: false,
        }),
      ),
      Buffer.from(
        c.getCashLedgerEncoder().encode({
          version: 7,
          bump: cb,
          domain: d,
          shard: 0,
          activeAtoms: o.active ?? 500n,
          feeAtoms: 7n,
          settlementAtoms: 200n,
          sequence: o.ledgerSeq ?? 1n,
        }),
      ),
      Buffer.from(
        c.getSettlementShardEncoder().encode({
          version: 7,
          bump: tb,
          domain: d,
          market: 2,
          shard: 0,
          poolSubatoms: o.resources ?? 7n,
          dustSubatoms: o.dust ?? 9n,
          sequence: o.poolSeq ?? 5n,
        }),
      ),
    ];
    const pages: Address[] = [];
    let location = {
      indexed: orders ? 2 : 0,
      side: 0,
      pageId: 0n,
      offset: 0,
      incarnation: 0n,
      cohortGeneration: 0n,
    };
    if (q !== 0n && !orders) {
      const side = Number(q < 0n);
      const coord = (weight: bigint) => {
        const divide = (x: bigint, y: bigint) => x / y - (x % y < 0n ? 1n : 0n);
        const tick = divide(
          side ? -weight : weight,
          (side ? -q : q) * width * 1000000n,
        );
        const pageId = divide(tick, 64n);
        return { pageId, offset: Number(tick - 64n * pageId) };
      };
      const weight =
        core.basis -
        cash * unit -
        fraction -
        core.trading -
        core.funding -
        core.checkpoint;
      const old = coord(weight);
      const next = coord(
        into
          ? weight - amount * unit
          : core.basis -
              (cash - debit - amount) * unit -
              (fraction - used) -
              (realized + loss) -
              q * index,
      );
      location = {
        indexed: 1,
        side,
        ...old,
        incarnation: 1n,
        cohortGeneration: o.generation ?? 2n,
      };
      for (const loc of [old, next]) {
        const pageBytes = Buffer.alloc(8);
        pageBytes.writeBigInt64LE(loc.pageId);
        const [addr, bump] = await derive(
          "tick",
          mid,
          Uint8Array.of(side),
          shard,
          pageBytes,
        );
        if (pages.includes(addr)) continue;
        const present = loc.pageId === old.pageId;
        const page = Buffer.alloc(4393);
        page.set(
          c.getRiskTickPageEncoder().encode({
            version: 7,
            bump,
            market: 2,
            side,
            shard: 0,
            pageId: loc.pageId,
            incarnation: 1n,
            occupied: present ? 1n << BigInt(old.offset) : 0n,
          }),
        );
        if (present) {
          const start = 41 + 60 * old.offset,
            count = o.neighbor ? 2n : 1n;
          page.writeUInt32LE(Number(count), start);
          page.writeBigUInt64LE(2n, start + 4);
          for (const [off, x] of [
            [12, q],
            [28, weight],
            [44, cash * unit + fraction],
          ] as const) {
            const v = BigInt.asUintN(128, count * x);
            page.writeBigUInt64LE(v & max, start + off);
            page.writeBigUInt64LE(v >> 64n, start + off + 8);
          }
          page.writeBigUInt64LE(count * cash, 3881 + old.offset * 8);
        }
        pages.push(addr);
        accounts.push(addr);
        data.push(page);
      }
    }
    data[8] = Buffer.from(
      c.getExecutionRecordEncoder().encode({
        version: 7,
        bump: eb,
        financial: position,
        domain: d,
        cross: 0,
        market: 2,
        shard: 0,
        ...location,
        sequence: o.recSeq ?? 11n,
        orderNonce: 4n,
      }),
    );
    if (o.flip) data[o.flip[0]][o.flip[1]] ^= 1;
    const ix = c.getAdjustMakerCapitalInstruction({
      owner,
      domain: d,
      registration,
      margin,
      lane,
      position,
      budget: budgetKey,
      layout,
      record,
      amount,
      toLane: into,
      expectedMarginSequence: o.expectedMargin ?? o.marginSeq ?? 17n,
      expectedRecordSequence: o.expectedRecord ?? o.recSeq ?? 11n,
    });
    const metas: NonNullable<Instruction["accounts"]>[number][] = [
      ...ix.accounts,
    ];
    const extra = [
      ...(into ? [] : [9, 10]),
      ...(loss > 0n ? [11, 12] : []),
      ...pages.map((_, i) => 13 + i),
    ];
    if (o.reverse) extra.reverse();
    if (o.extra !== undefined) extra.push(o.extra);
    for (const i of extra)
      if (o.omit !== i)
        metas.push({ address: accounts[i], role: i >= 11 ? 1 : 0 });
    if (o.noSign) metas[0] = { address: owner.address, role: 0 };
    if (o.duplicate)
      metas[o.duplicate[0]] = { address: accounts[o.duplicate[1]], role: 1 };
    if (o.readonlyIndex !== undefined) {
      const i = metas.findIndex(
        (x) => x.address === accounts[o.readonlyIndex!],
      );
      assert(i >= 0, label);
      metas[i] = { address: metas[i].address, role: 0 };
    }
    const payload = Buffer.alloc(o.length ?? 33 + (o.suffix ?? 0), 0x51);
    Buffer.from(ix.data).copy(payload);
    if (o.bool !== undefined) payload[16] = o.bool;
    await compare(
      "adjust " + label,
      owner,
      { ...ix, data: payload, accounts: metas.slice(0, o.count) },
      o,
      data.slice(1).map((v, i) => [i + 1, accounts[i + 1], v]),
      pdas,
      { slot: now, time: now },
    );
  }
} else if (opening || control) {
  type Opening = Options & {
    len?: number;
    flip?: [number, number];
    wrong?: number;
    real?: boolean;
    ro?: number;
    rw?: number;
    repeatAt?: [number, number];
    cash?: bigint;
    amount?: bigint;
    lots?: bigint;
    children?: number;
    limit?: bigint;
    used?: bigint;
    seq?: bigint;
    budgetSeq?: bigint;
    priceSeq?: bigint;
    session?: bigint;
    slots?: number;
    codeSize?: number;
  };
  const cap = 1000000000000000n;
  const cases: [string, Opening][] = [
    ["normal", {}],
    ["one atom", { cash: 1n, amount: 1n, lots: 1n }],
    ["full producer", { real: true }],
    ["changed full producer", { real: true, flip: [3, 205] }],
    ["short metadata", { codeSize: 45 }],
    ["shortest code", { codeSize: 46 }],
    ["maximum cash", { cash: cap, amount: cap }],
    ["root above cap", { cash: cap + 1n }],
    ["no funding", { cash: 0n }],
    ["zero amount", { amount: 0n }],
    ["excess amount", { amount: 11n }],
    ["maximum word", { amount: max }],
    ["exact capacity", { used: 23n }],
    ["no capacity", { used: 30n }],
    ["over cap", { used: 31n }],
    ["zero lots", { lots: 0n }],
    ["maximum lots", { lots: 100000000n, limit: max }],
    ["excess lots", { lots: 100000001n, limit: max }],
    ["lot word", { lots: max, limit: max }],
    ["last lot", { used: max - 7n, limit: max }],
    ["capacity addition overflow", { used: max - 6n, limit: max }],
    ["last child", { children: 65534 }],
    ["children full", { children: 65535 }],
    ["margin last increment", { seq: max - 1n }],
    ["margin exhausted", { seq: max }],
    ["budget last increment", { budgetSeq: max - 1n }],
    ["budget exhausted", { budgetSeq: max }],
    ["unpublished price", { priceSeq: 0n }],
    ["last price sequence", { priceSeq: max }],
    ["session field", { session: 1n }],
    ["full slots", { slots: 16 }],
    ["full with session", { slots: 16, session: 1n }],
    ["governance unsigned", { noGov: true }],
    ["owner unsigned", { noSign: true }],
    ["shared signer", { sharedSigner: true }],
    ["shared destinations", { repeatAt: [8, 7] }],
    ["same code", { repeatAt: [10, 9] }],
    ["same publications", { repeatAt: [12, 11] }],
    ["wrong System", { repeatAt: [13, 2] }],
  ];
  for (const rent of [
    "firstShort",
    "firstOnly",
    "short",
    "exact",
    "low",
    "base",
  ] as const)
    cases.push(["rent " + rent, { rent }]);
  for (const ro of [1, 4, 6, 7, 8]) cases.push(["read-only " + ro, { ro }]);
  for (const rw of [11, 12]) cases.push(["writable " + rw, { rw }]);
  for (const badProgram of [2, 3, 4, 5, 6, 10, 11, 12])
    cases.push(["owner " + badProgram, { badProgram }]);
  for (const wrong of [7, 8, 9, 10, 11, 12])
    cases.push(["wrong key " + wrong, { wrong }]);
  for (const count of [0, 1, 2, 7, 8, 9, 10, 11, 12, 13, 15])
    cases.push(["count " + count, { count }]);
  for (const len of [8, 15, 16, 23, 24, 25])
    cases.push(["width " + len, { len }]);
  for (const [i, fields] of [
    [2, [10]],
    [3, [10, 14, 46, 78, 110, 142, 174, 214]],
    [4, [10, 42, 78, 79, 82]],
    [5, [10, 42]],
    [6, [10]],
    [11, [10, 42, 74, 106, 138, 182]],
    [12, [10, 42]],
  ] as const)
    for (const off of [0, 8, 9, ...fields])
      cases.push(["byte " + i + " " + off, { flip: [i, off] }]);
  const ladder = Array.from({ length: 8 }, (_, i) => ({
    endLots: i === 0 ? 10n : 0n,
    offset: 0n,
    slope: 0n,
  }));
  const shape = {
    mode: 1,
    ttlSlots: 100,
    target: 0n,
    skewStep: 1n,
    skewTick: 0n,
    longCap: 10n,
    shortCap: 10n,
    bidCount: 1,
    askCount: 1,
    bids: ladder,
    asks: ladder,
  };

  for (const [i, producer] of ids.entries()) {
    const name = i === 0 ? "maker-a" : "maker-b";
    const elf = artifact(
      join(process.argv[2], name + ".so"),
      "onchain-lean/pilots/rust.sha256",
      name,
    );
    const original = new LiteSVM();
    original.addProgram(producer, elf);
    const header = original.getAccount(producer);
    assert(header.exists);
    const linked = getAddressDecoder().decode(header.data.subarray(4, 36));
    const code = original.getAccount(linked);
    assert(code.exists);

    const id = 7,
      marketId = 2,
      idWord = Uint8Array.of(id, 0, 0, 0),
      marketWord = Uint8Array.of(marketId, 0, 0, 0),
      sub = Uint8Array.of(0, 0);
    const pdas: { seeds: number[][]; address: number[]; program: number[] }[] =
      [];
    const addr = (a: Address) => Uint8Array.from(bytes(a));
    async function derive(
      programAddress: Address,
      label: string,
      ...parts: Uint8Array[]
    ) {
      const seeds = [Buffer.from(label), ...parts];
      const pair = await getProgramDerivedAddress({ programAddress, seeds });
      pdas.push({
        program: bytes(programAddress),
        seeds: [...seeds.map((x) => [...x]), [pair[1]]],
        address: bytes(pair[0]),
      });
      return pair;
    }
    const [protocol, cb] = await derive(program, "cfg"),
      [registration, rb] = await derive(program, "maker", idWord),
      [margin, mb] = await derive(
        program,
        "margin",
        addr(owner.address),
        idWord,
      ),
      [market, kb] = await derive(program, "market", marketWord),
      [capAccount, bb] = await derive(program, "exposure_cap", marketWord, sub),
      [position] = await derive(program, "iso", addr(margin), marketWord, sub),
      [lane, lb] = await derive(program, "maker_cap", idWord, marketWord, sub),
      [book, hb] = await derive(
        producer,
        "book",
        addr(owner.address),
        addr(position),
      ),
      [price, pb] = await derive(producer, "price", addr(book));
    if (control) {
      type Control = Options & {
        len?: number;
        ro?: number;
        rw?: number;
        wrong?: number;
        alias?: [number, number];
        flip?: [number, number];
        bookSize?: number;
        seq?: bigint;
        depth?: bigint;
        epoch?: bigint;
        reserved?: bigint;
        expectedDepth?: bigint;
        expectedEpoch?: bigint;
        slot?: bigint;
        expiry?: bigint;
        remove?: boolean;
        mode?: number;
        ttl?: number;
        full?: boolean;
        consumed?: bigint;
        stale?: boolean;
      };
      const controls: [string, Control][] = [
        ["rotate", {}],
        ["disable", { mode: 0 }],
        ["both ladders", { full: true }],
        ["remove updater", { remove: true }],
        ["expiry without updater", { remove: true, expiry: 1n }],
        ["first valid expiry", { expiry: 32n }],
        ["expire now", { expiry: 31n }],
        ["expired", { expiry: 30n }],
        ["last expiry", { slot: max - 1n, expiry: max }],
        ["last slot", { slot: max, expiry: max }],
        ["last without updater", { slot: max, remove: true }],
        ["bad mode", { mode: 2 }],
        ["short ttl", { ttl: 0 }],
        ["max ttl", { ttl: 800 }],
        ["over ttl", { ttl: 801 }],
        ["one reserved", { reserved: 1n }],
        ["fully reserved", { reserved: 7n }],
        ["fully consumed", { consumed: 7n }],
        ["stale epoch", { expectedEpoch: 4n }],
        ["stale depth", { expectedDepth: 13n }],
        ["replay", { stale: true }],
        ["last epoch", { epoch: max - 1n }],
        ["full epoch", { epoch: max }],
        ["last depth", { depth: max - 1n }],
        ["full depth", { depth: max }],
        ["last sequence", { seq: max - 1n }],
        ["full sequence", { seq: max }],
        ["stale before shape", { expectedEpoch: 4n, mode: 2 }],
        ["reservation before expiry", { reserved: 1n, expiry: 31n }],
        ["missing owner", { noSign: true }],
        ["short book", { bookSize: 618 }],
        ["extended book", { bookSize: 620 }],
      ];
      for (const len of [
        8, 15, 16, 23, 24, 452, 453, 484, 485, 492, 493, 494, 512,
      ])
        controls.push(["width " + len, { len }]);
      for (const ro of [2, 6]) controls.push(["read only " + ro, { ro }]);
      for (const rw of [0, 1, 3]) controls.push(["writable " + rw, { rw }]);
      for (const wrong of [1, 2, 3, 4, 5, 6])
        controls.push(["wrong " + wrong, { wrong }]);
      for (const count of [0, 1, 2, 3, 4, 5, 6, 8])
        controls.push(["count " + count, { count }]);
      for (const badProgram of [1, 2, 6])
        controls.push(["program " + badProgram, { badProgram }]);
      for (const [dest, src] of [
        [3, 0],
        [4, 1],
        [5, 4],
        [6, 2],
      ])
        controls.push(["repeat " + dest, { alias: [dest, src] }]);
      for (const [j, offsets] of [
        [1, [10, 14, 46, 110, 142, 174, 205, 214]],
        [2, [10, 42, 46, 78, 190]],
        [6, [10, 42, 74, 106, 138, 182]],
      ] as const)
        for (const offset of [0, 8, 9, ...offsets])
          controls.push(["byte " + j + " " + offset, { flip: [j, offset] }]);
      const [controller] = await derive(program, "maker_ctrl", addr(position));
      const eight = Array.from({ length: 8 }, (_, j) => ({
        endLots: BigInt(j + 1),
        offset: BigInt(j),
        slope: 0n,
      }));
      for (const [test, t] of controls) {
        const epoch = t.epoch ?? 5n,
          depth = t.depth ?? 14n;
        const records: [number, Address, Buffer][] = [
          [
            1,
            registration,
            Buffer.from(
              c.getMakerRegistrationEncoder().encode({
                version: 7,
                bump: rb,
                id,
                domain,
                owner: owner.address,
                margin,
                producer,
                programData: linked,
                approvedHash: createHash("sha256").update(code.data).digest(),
                authorityEpoch: 1n,
                active: 1,
              }),
            ),
          ],
          [
            2,
            lane,
            Buffer.from(
              c.getMakerLaneEncoder().encode({
                version: 7,
                bump: lb,
                registration,
                market: marketId,
                position,
                book,
                price,
                baseLimit: 7n,
                reservedBase: t.reserved ?? 0n,
                depthEpoch: depth,
                sequence: t.seq ?? 28n,
                consumedBid: t.consumed ?? 2n,
                consumedAsk: 1n,
                active: 1,
              }),
            ),
          ],
          [
            6,
            book,
            resize(
              maker.getBookEncoder().encode({
                version: 1,
                bump: hb,
                owner: owner.address,
                domain,
                market,
                capital: position,
                id,
                updater: other.address,
                expirySlot: 60n,
                structuralEpoch: epoch,
                shape,
              }),
              t.bookSize ?? 619,
            ),
          ],
        ];
        if (t.flip)
          records.find((x) => x[0] === t.flip![0])![2][t.flip[1]] ^= 1;
        const action = c.getManageMakerLaneInstruction({
          owner,
          registration,
          lane,
          controller,
          producer,
          programData: linked,
          book,
          expectedEpoch: t.stale ? epoch - 1n : (t.expectedEpoch ?? epoch),
          expectedDepth: t.stale ? depth - 1n : (t.expectedDepth ?? depth),
          ...shape,
          mode: t.mode === 2 ? 3 : (t.mode ?? 3),
          ttlSlots: t.ttl ?? 120,
          target: -1n,
          ...(t.full
            ? { bids: eight, asks: eight, bidCount: 8, askCount: 8 }
            : {}),
          updater: t.remove ? zero : updater.address,
          expiry: t.expiry ?? (t.remove ? 0n : 90n),
        });
        const accounts: NonNullable<Instruction["accounts"]>[number][] = [
          ...action.accounts,
        ];
        if (t.noSign) accounts[0] = { address: owner.address, role: 0 };
        if (t.ro !== undefined)
          accounts[t.ro] = { address: accounts[t.ro].address, role: 0 };
        if (t.rw !== undefined)
          accounts[t.rw] = {
            address: accounts[t.rw].address,
            role: t.rw === 0 ? 3 : 1,
          };
        if (t.alias) accounts[t.alias[0]] = accounts[t.alias[1]];
        if (t.wrong !== undefined) {
          const address = key(32 + t.wrong);
          accounts[t.wrong] = { address, role: accounts[t.wrong].role };
          const rec = records.find((x) => x[0] === t.wrong);
          if (rec) rec[1] = address;
        }
        if (t.count === 8) accounts.push({ address: key(93), role: 0 });
        const data = resize(action.data, t.len ?? action.data.length);
        // The public SDK rejects unsupported modes before signing.
        if (t.mode === 2) data[24] = t.mode;
        await compare(
          "control " + name + " " + test,
          owner,
          {
            programAddress: program,
            accounts: accounts.slice(0, t.count ?? 7),
            data,
          },
          { ...t, producer: { id: producer, elf, linked } },
          records,
          pdas,
          { slot: t.slot ?? 31n, time: 3n },
        );
      }
      continue;
    }
    for (const [test, t] of cases) {
      const data = Buffer.from(
        t.real ? code.data : code.data.subarray(0, t.codeSize ?? 96),
      );
      const governance = t.sharedSigner ? owner : other;
      const records: [number, Address, Buffer][] = [
        [
          2,
          protocol,
          Buffer.from(
            c
              .getProtocolEncoder()
              .encode({ version: 7, bump: cb, governance: governance.address }),
          ),
        ],
        [
          3,
          registration,
          Buffer.from(
            c.getMakerRegistrationEncoder().encode({
              version: 7,
              bump: rb,
              id,
              domain,
              owner: owner.address,
              margin,
              producer,
              programData: linked,
              approvedHash: createHash("sha256").update(data).digest(),
              authorityEpoch: 1n,
              active: 1,
            }),
          ),
        ],
        [
          4,
          margin,
          resize(
            c.getMarginEncoder().encode({
              version: 7,
              bump: mb,
              domain,
              owner: owner.address,
              id,
              mode: 0,
              kind: 1,
              homeShard: 0,
              closed: 0,
              cash: t.cash ?? 10n,
              reserved: 0n,
              children: t.children ?? 2,
              sequence: t.seq ?? 17n,
              delegate: key(66),
              delegateExpiry: 888n,
              delegateFlags: 8,
              slots: Array.from({ length: t.slots ?? 0 }, (_, j) => ({
                market: 2 * j + 1,
                q: 0n,
                basis: 0n,
                checkpoint: 0n,
                trading: 0n,
                funding: 0n,
                generation: 1n,
                reservations: 0n,
                openOrders: 0,
              })),
              liquidationSession: t.session ?? 0n,
            }),
            1698,
          ),
        ],
        [
          5,
          market,
          Buffer.from(
            c.getMarketEncoder().encode({
              version: 7,
              bump: kb,
              domain,
              id: marketId,
              crossEligible: 1,
              riskFeed: key(31),
              initialBps: 1000,
              maintenanceBps: 500,
            }),
          ),
        ],
        [
          6,
          capAccount,
          Buffer.from(
            c.getExposureBudgetEncoder().encode({
              version: 7,
              bump: bb,
              market,
              maximum: t.limit ?? 30n,
              makerStressBps: 100,
              riskRevision: 12n,
              assigned: t.used ?? 21n,
              sequence: t.budgetSeq ?? 11n,
            }),
          ),
        ],
        [
          11,
          book,
          Buffer.from(
            maker.getBookEncoder().encode({
              version: 1,
              bump: hb,
              owner: owner.address,
              domain,
              market,
              capital: position,
              id,
              updater: zero,
              expirySlot: 0n,
              structuralEpoch: 5n,
              shape,
            }),
          ),
        ],
        [
          12,
          price,
          Buffer.from(
            maker.getPriceEncoder().encode({
              version: 1,
              bump: pb,
              book,
              structuralEpoch: 5n,
              sequence: t.priceSeq ?? 1n,
              anchor: 500n,
              slot: 30n,
              time: 2n,
            }),
          ),
        ],
      ];
      if (t.flip) records.find((x) => x[0] === t.flip![0])![2][t.flip[1]] ^= 1;
      const action = c.getOpenMakerLaneInstruction({
        governance,
        owner,
        protocol,
        registration,
        margin,
        market,
        budget: capAccount,
        position,
        lane,
        producer,
        programData: linked,
        book,
        price,
        amount: t.amount ?? 6n,
        baseLimit: t.lots ?? 7n,
      });
      const accounts: NonNullable<Instruction["accounts"]>[number][] = [
        ...action.accounts,
      ];
      if (t.noGov) accounts[0] = { address: other.address, role: 0 };
      if (t.noSign) accounts[1] = { address: owner.address, role: 1 };
      if (t.ro !== undefined)
        accounts[t.ro] = {
          address: accounts[t.ro].address,
          role: t.ro === 1 ? 2 : 0,
        };
      if (t.rw !== undefined)
        accounts[t.rw] = { address: accounts[t.rw].address, role: 1 };
      if (t.repeatAt) accounts[t.repeatAt[0]] = accounts[t.repeatAt[1]];
      if (t.wrong !== undefined) {
        const address = key(32 + t.wrong);
        accounts[t.wrong] = { address, role: accounts[t.wrong].role };
        const rec = records.find((x) => x[0] === t.wrong);
        if (rec) rec[1] = address;
      }
      if (t.count === 15) accounts.push({ address: key(93), role: 0 });
      await compare(
        "open " + name + " " + test,
        owner,
        {
          programAddress: program,
          accounts: accounts.slice(0, t.count ?? 14),
          data: resize(action.data, t.len ?? action.data.length),
        },
        {
          ...t,
          producer: {
            id: producer,
            elf,
            linked,
            data: t.real ? undefined : data,
          },
        },
        records,
        pdas,
        { slot: 31n, time: 3n },
      );
    }
  }
} else if (register) {
  type Registration = Options & {
    len?: number;
    id?: number;
    readOnlyAt?: number;
    flip?: [number, number];
    wrong?: number;
    wrongDigest?: boolean;
    real?: boolean;
    tag?: number;
    size?: number;
    governance?: Address;
    repeatAt?: [number, number];
  };
  const cases: [string, Registration][] = [
    ["full loader account", { real: true }],
    ["minimum", { size: 46 }],
    ["one signer for governance and owner", { sharedSigner: true, size: 46 }],
    ["domain repeats protocol", { repeatAt: [3, 2] }],
    ["one destination for both records", { repeatAt: [5, 4] }],
    ["producer repeats protocol", { repeatAt: [6, 2] }],
    ["ProgramData repeats producer", { repeatAt: [7, 6] }],
    ["System repeats protocol", { repeatAt: [8, 2] }],
    ["zero id", { id: 0 }],
    ["maximum id", { id: 4294967295 }],
    ["incorrect digest", { wrongDigest: true }],
    ["incorrect full digest", { real: true, wrongDigest: true }],
    ["wrong linked key", { wrong: 7 }],
    ["wrong loader", { badProgram: 7 }],
    ["short loader data", { size: 45 }],
    ["unrecognized tag", { tag: 2 }],
    ["unsigned governance", { noGov: true }],
    ["unsigned payer", { noSign: true }],
    ["other governance", { governance: owner.address }],
    ["payload suffix", { len: 68 }],
    ...Array.from({ length: 9 }, (_, count): [string, Registration] => [
      "count " + count,
      { count },
    ]),
    ["surplus", { count: 10 }],
  ];
  for (const rent of [
    "firstShort",
    "firstOnly",
    "short",
    "exact",
    "low",
    "base",
  ] as const)
    cases.push(["rent " + rent, { rent }]);
  for (const readOnlyAt of [1, 4, 5])
    cases.push(["read only " + readOnlyAt, { readOnlyAt }]);
  for (const i of [2, 3]) {
    cases.push(["owner " + i, { badProgram: i }]);
    for (const off of [0, 8, 9, 10])
      cases.push(["byte " + i + " " + off, { flip: [i, off] }]);
  }
  for (const wrong of [4, 5]) cases.push(["destination " + wrong, { wrong }]);
  for (const len of [8, 11, 12, 13, 32, 43, 44, 45])
    cases.push(["width " + len, { len }]);
  for (const [i, producer] of ids.entries()) {
    const name = i === 0 ? "maker-a" : "maker-b";
    const elf = artifact(
      join(process.argv[2], name + ".so"),
      "onchain-lean/pilots/rust.sha256",
      name,
    );
    const original = new LiteSVM();
    original.addProgram(producer, elf);
    const header = original.getAccount(producer);
    assert(header.exists);
    const linked = getAddressDecoder().decode(header.data.subarray(4, 36));
    const code = original.getAccount(linked);
    assert(code.exists);
    for (const [test, t] of cases) {
      const id = t.id ?? 7;
      const rawId = Uint8Array.from(getU32Encoder().encode(id));
      const pdas: { seeds: number[][]; address: number[] }[] = [];
      async function derive(label: string, ...parts: Uint8Array[]) {
        const seeds = [Buffer.from(label), ...parts];
        const pair = await getProgramDerivedAddress({
          programAddress: program,
          seeds,
        });
        pdas.push({
          seeds: [...seeds.map((x) => [...x]), [pair[1]]],
          address: bytes(pair[0]),
        });
        return pair;
      }
      const [protocol, cb] = await derive("cfg"),
        [d, db] = await derive("domain", Uint8Array.of(3, 0)),
        [margin] = await derive(
          "margin",
          Uint8Array.from(bytes(owner.address)),
          rawId,
        ),
        [registration] = await derive("maker", rawId);
      const cfg = Buffer.from(
        c.getProtocolEncoder().encode({
          version: 7,
          bump: cb,
          governance: t.sharedSigner
            ? owner.address
            : (t.governance ?? other.address),
        }),
      );
      const dom = Buffer.from(
        c.getDomainEncoder().encode({
          version: 7,
          bump: db,
          id: 3,
          mint: key(24),
          vault: key(26),
          vaultBump: 21,
          signerBump: 19,
          nextMarket: 4,
        }),
      );
      const data = Buffer.from(
        t.real ? code.data : code.data.subarray(0, t.size ?? 96),
      );
      if (t.tag !== undefined) data[0] = t.tag;
      const approvedHash = createHash("sha256").update(data).digest();
      if (t.wrongDigest) approvedHash[31] ^= 1;
      const action = c.getRegisterMakerInstruction({
        governance: t.sharedSigner ? owner : other,
        owner,
        protocol,
        domain: d,
        margin,
        registration,
        producer,
        programData: linked,
        id,
        approvedHash,
      });
      const accounts: NonNullable<Instruction["accounts"]>[number][] = [
        ...action.accounts,
      ];
      if (t.noGov) accounts[0] = { address: other.address, role: 0 };
      if (t.noSign) accounts[1] = { address: owner.address, role: 1 };
      if (t.repeatAt) accounts[t.repeatAt[0]] = accounts[t.repeatAt[1]];
      if (t.wrong !== undefined)
        accounts[t.wrong] = {
          address: key(32 + t.wrong),
          role: accounts[t.wrong].role,
        };
      if (t.readOnlyAt !== undefined)
        accounts[t.readOnlyAt] = {
          address: accounts[t.readOnlyAt].address,
          role: t.readOnlyAt === 1 ? 2 : 0,
        };
      if (t.count === 10) accounts.push({ address: key(42), role: 0 });
      if (t.flip) (t.flip[0] === 2 ? cfg : dom)[t.flip[1]] ^= 1;
      const ix: Instruction = {
        programAddress: program,
        accounts: accounts.slice(0, t.count ?? 9),
        data: resize(action.data, t.len ?? action.data.length),
      };
      await compare(
        "producer " + name + " " + test,
        owner,
        ix,
        {
          ...t,
          producer: {
            id: producer,
            elf,
            linked,
            data: t.real ? undefined : data,
          },
        },
        [
          [2, protocol, cfg],
          [3, d, dom],
        ],
        pdas,
      );
    }
  }
} else if (laneEnd) {
  const id = Uint8Array.of(7, 0, 0, 0),
    market = Uint8Array.of(2, 0, 0, 0),
    shard = new Uint8Array(2),
    did = Uint8Array.of(3, 0);
  const pk = (a: Address) => Uint8Array.from(bytes(a));
  const pdas: { seeds: number[][]; address: number[] }[] = [];
  async function derive(label: string, ...parts: Uint8Array[]) {
    const seeds = [Buffer.from(label), ...parts];
    const pair = await getProgramDerivedAddress({
      programAddress: program,
      seeds,
    });
    pdas.push({
      seeds: [...seeds.map((p) => [...p]), [pair[1]]],
      address: bytes(pair[0]),
    });
    return pair;
  }
  const [d, db] = await derive("domain", did),
    [budgetKey, bb] = await derive("exposure_cap", market, shard),
    [registration, rb] = await derive("maker", id),
    [margin, mb] = await derive("margin", pk(owner.address), id),
    [lane, lb] = await derive("maker_cap", id, market, shard),
    [position, pb] = await derive("iso", pk(margin), market, shard),
    [residual, ub] = await derive(
      "trader_residual",
      pk(d),
      pk(owner.address),
      shard,
    ),
    [ledger, cb] = await derive("cash", did, shard);
  const addresses = [
    owner.address,
    budgetKey,
    registration,
    margin,
    lane,
    position,
    residual,
    d,
    ledger,
  ];
  const scale = 1_000_000_000_000n,
    limit = 1_000_000_000_000_000n;
  type Exit = Options & {
    active?: number;
    children?: number;
    amount?: bigint;
    cash?: bigint;
    assigned?: bigint;
    slots?: number;
    session?: boolean;
    trade?: bigint;
    funding?: bigint;
    fraction?: bigint;
    units?: bigint;
    pool?: bigint;
    activeAtoms?: bigint;
    home?: number;
    extra?: number[];
    readonlyIndex?: number;
    writableDomain?: boolean;
    suffix?: number;
    alternate?: number;
    flip?: [number, number];
    overflow?: [number, number];
    duplicate?: boolean;
  };
  const carry = { fraction: 1n, units: scale - 1n };
  const cases: [string, Exit][] = [
    ["active", {}],
    ["claim only", { active: 2 }],
    ["empty", { amount: 0n }],
    ["empty claim only", { active: 2, amount: 0n }],
    ["claim only residual", { active: 2, amount: 0n, ...carry }],
    ["no child", { children: 0 }],
    ["last child", { children: 65535 }],
    ["second release", { active: 2, assigned: 0n }],
    ["budget short", { assigned: 6n }],
    ["exact budget", { assigned: 7n }],
    ["cash limit", { cash: limit - 25n }],
    ["cash excess", { cash: limit - 24n }],
    ["after carry", { ...carry, cash: limit - 25n }],
    ["excess credit", { ...carry, cash: limit }],
    ["retained", { fraction: 1n }],
    ["last retained", { fraction: scale - 1n }],
    ["exact atom", { ...carry }],
    ["full atom", { fraction: scale }],
    ["several atoms", { fraction: 3n * scale + 7n, units: scale - 2n }],
    ["full width", { fraction: max, units: scale - 1n, pool: 20_000_000n }],
    ["no backing", { ...carry, pool: 0n }],
    ["exact backing", { ...carry, pool: 1n }],
    ["ledger limit", { ...carry, activeAtoms: limit - 9n }],
    ["excess allocation", { ...carry, activeAtoms: limit - 8n }],
    ["overflow allocation", { ...carry, activeAtoms: max }],
    ["prior whole", { ...carry, units: scale }],
    ["prior wide", { ...carry, units: 1n << 64n }],
    ["prior negative encoding", { ...carry, units: 1n << 127n }],
    ["wrong home", { ...carry, home: 1 }],
    ["no fraction alternate shard", { home: 1 }],
    ["missing owner", { ...carry, extra: [] }],
    ["missing domain", { ...carry, extra: [6, 8] }],
    ["missing ledger", { ...carry, extra: [7, 6] }],
    ["domain writable", { ...carry, writableDomain: true }],
    ["surplus", { extra: [6] }],
    ["surplus after residual", { fraction: 1n, extra: [6, 7] }],
    ["duplicate residual", { ...carry, extra: [6, 6, 7, 8] }],
    ["duplicate position", { duplicate: true }],
    ["unsigned", { noSign: true }],
    ["inactive", { active: 0 }],
    ["unknown state", { active: 3 }],
    ["trading", { trade: 25n }],
    ["funding", { trade: 0n, funding: 1n }],
    ["trading debt", { trade: -1n, funding: 100n }],
    ["funding debt", { trade: 1n, funding: -1n }],
    ["both claims", { trade: 1n, funding: 1n }],
    ["wide claim", { trade: 1n << 64n }],
    ["largest claim", { trade: (1n << 127n) - 1n }],
    ["lowest funding", { funding: -(1n << 127n) }],
    ["no claims", { trade: 0n, funding: 0n }],
    ["suffix", { suffix: 17, ...carry }],
  ];
  for (const extra of [
    [6, 7, 8],
    [6, 8, 7],
    [7, 6, 8],
    [7, 8, 6],
    [8, 6, 7],
    [8, 7, 6],
  ])
    cases.push(["order " + extra.join("-"), { ...carry, extra }]);
  for (let slots = 0; slots <= 16; slots++)
    cases.push(
      ["populated " + slots, { slots, ...carry }],
      ["session " + slots, { session: true, slots, ...carry }],
    );
  for (let count = 0; count < 6; count++)
    cases.push(["count " + count, { count }]);
  for (let i = 1; i <= 8; i++) {
    cases.push(
      ["wrong program " + i, { ...carry, badProgram: i }],
      ["wrong key " + i, { ...carry, alternate: i }],
    );
    if (i !== 2 && i !== 7)
      cases.push(["readonly " + i, { ...carry, readonlyIndex: i }]);
  }
  for (const [i, offsets] of [
    [1, [0, 8]],
    [2, [0, 8, 46, 78, 214]],
    [3, [0, 8, 10, 42, 79, 82]],
    [4, [0, 8, 10, 46, 150]],
    [5, [0, 8, 10, 44, 53, 57, 65, 73, 81, 89, 137, 145]],
    [6, [0, 8, 10, 42, 74]],
    [7, [0, 8, 10]],
    [8, [0, 8, 10, 42]],
  ] as const)
    for (const off of offsets)
      cases.push(["field " + i + "-" + off, { ...carry, flip: [i, off] }]);
  for (const [i, off] of [
    [1, 68],
    [3, 101],
    [4, 158],
    [4, 166],
    [5, 129],
    [6, 92],
    [8, 68],
  ])
    cases.push([
      "last sequence " + i + "-" + off,
      { ...carry, overflow: [i, off] },
    ]);
  for (const keep of [false, true])
    for (const [name, o] of cases) {
      const core = {
        market: 2,
        q: 0n,
        basis: 0n,
        checkpoint: 0n,
        trading: o.trade ?? (keep ? 1n : 0n),
        funding: o.funding ?? 0n,
        generation: 15n,
        reservations: 0n,
        openOrders: 0,
      };
      const fraction = o.fraction ?? 0n,
        units = o.units ?? 0n;
      const records = [
        Buffer.alloc(0),
        Buffer.from(
          c.getExposureBudgetEncoder().encode({
            version: 7,
            bump: bb,
            market: key(91),
            maximum: 30n,
            makerStressBps: 100,
            riskRevision: 12n,
            assigned: o.assigned ?? 21n,
            sequence: 11n,
          }),
        ),
        Buffer.from(
          c.getMakerRegistrationEncoder().encode({
            version: 7,
            bump: rb,
            id: 7,
            domain: d,
            owner: owner.address,
            margin,
            producer: key(61),
            programData: key(62),
            approvedHash: new Uint8Array(32).fill(63),
            authorityEpoch: 10n,
            active: 1,
          }),
        ),
        resize(
          c.getMarginEncoder().encode({
            version: 7,
            bump: mb,
            domain: d,
            owner: owner.address,
            id: 7,
            mode: 0,
            kind: 1,
            homeShard: o.home ?? 0,
            closed: 0,
            cash: o.cash ?? 10n,
            reserved: 1n,
            children: o.children ?? 2,
            sequence: 17n,
            delegate: key(66),
            delegateExpiry: 888n,
            delegateFlags: 8,
            slots: Array.from({ length: o.slots ?? 0 }, (_, i) => ({
              ...core,
              market: 2 * i + 1,
              q: 5n,
            })),
            liquidationSession: o.session ? 1n : 0n,
          }),
          1698,
        ),
        Buffer.from(
          c.getMakerLaneEncoder().encode({
            version: 7,
            bump: lb,
            registration,
            market: 2,
            position,
            book: key(22),
            price: key(23),
            baseLimit: o.active === 2 ? 0n : 7n,
            reservedBase: 0n,
            depthEpoch: 14n,
            sequence: 28n,
            consumedBid: 2n,
            consumedAsk: 1n,
            active: o.active ?? 1,
          }),
        ),
        Buffer.from(
          c.getIsolatedEncoder().encode({
            version: 7,
            bump: pb,
            margin,
            subId: 0,
            closed: 0,
            cash: o.amount ?? 25n,
            core,
            fundedRemainder: fraction,
          }),
        ),
        Buffer.from(
          c.getTraderResidualBalanceEncoder().encode({
            version: 7,
            bump: ub,
            domain: d,
            owner: owner.address,
            shard: 0,
            units,
            sequence: 9n,
          }),
        ),
        Buffer.from(
          c.getDomainEncoder().encode({
            version: 7,
            bump: db,
            id: 3,
            mint: key(24),
            vault: key(26),
            vaultBump: 21,
            signerBump: 19,
            nextMarket: 4,
          }),
        ),
        Buffer.from(
          c.getCashLedgerEncoder().encode({
            version: 7,
            bump: cb,
            domain: d,
            shard: 0,
            activeAtoms: o.activeAtoms ?? 500n,
            feeAtoms: 2n,
            settlementAtoms: o.pool ?? 7n,
            sequence: 3n,
          }),
        ),
      ];
      if (o.flip) records[o.flip[0]][o.flip[1]] ^= 1;
      if (o.overflow)
        records[o.overflow[0]].writeBigUInt64LE(max, o.overflow[1]);
      const common = {
        owner,
        budget: budgetKey,
        registration,
        margin,
        lane,
        position,
      };
      const action = keep
        ? c.getReleaseFlatMakerCapitalInstruction(common)
        : c.getRetireMakerLaneInstruction(common);
      const accounts: NonNullable<Instruction["accounts"]>[number][] = [
        ...action.accounts,
      ];
      const extra =
        o.extra ??
        (fraction === 0n ? [] : fraction + units < scale ? [6] : [6, 7, 8]);
      for (const i of extra)
        accounts.push({
          address: addresses[i],
          role: i === 7 && !o.writableDomain ? 0 : 1,
        });
      if (o.noSign) accounts[0] = { address: owner.address, role: 0 };
      if (o.duplicate) accounts[5] = accounts[4];
      if (o.readonlyIndex)
        accounts[o.readonlyIndex] = {
          address: addresses[o.readonlyIndex],
          role: 0,
        };
      const at = (i: number) => (o.alternate === i ? key(92) : addresses[i]);
      if (o.alternate)
        accounts[o.alternate] = {
          address: at(o.alternate),
          role: accounts[o.alternate].role,
        };
      await compare(
        (keep ? "release " : "retire ") + name,
        owner,
        {
          programAddress: program,
          accounts: accounts.slice(0, o.count ?? accounts.length),
          data: resize(action.data, 8 + (o.suffix ?? 0)),
        },
        o,
        records.slice(1).map((data, i) => [i + 1, at(i + 1), data]),
        pdas,
        { slot: 98765n, time: 500n },
      );
    }
} else if (enroll || replace) {
  const rawId = Uint8Array.of(7, 0, 0, 0),
    market = Uint8Array.of(2, 0, 0, 0);
  const pda = (...seeds: (string | Uint8Array)[]) =>
    getProgramDerivedAddress({ programAddress: program, seeds });
  const [registration, rb] = await pda("maker", rawId),
    [lane, lb] = await pda("maker_cap", rawId, market, new Uint8Array(2)),
    [protocol, cb] = await pda("cfg"),
    [bound, bump] = await pda("firm", Uint8Array.from(bytes(lane)));
  const pdas = [
    {
      seeds: [[...Buffer.from("maker")], [...rawId], [rb]],
      address: bytes(registration),
    },
    {
      seeds: [
        [...Buffer.from("maker_cap")],
        [...rawId],
        [...market],
        [0, 0],
        [lb],
      ],
      address: bytes(lane),
    },
    {
      seeds: [[...Buffer.from("firm")], bytes(lane), [bump]],
      address: bytes(bound),
    },
    ...(enroll
      ? [{ seeds: [[...Buffer.from("cfg")], [cb]], address: bytes(protocol) }]
      : []),
  ];
  const hi = (1n << 63n) - 1n,
    lo = -(1n << 63n),
    n = enroll ? 7 : 4,
    prefix = enroll ? 8 : 16;
  type Test = Options & {
    bids?: number;
    asks?: number;
    anchor?: bigint;
    ttl?: number;
    kind?: number;
    long?: bigint;
    short?: bigint;
    edge?: Partial<{ end: number; offset: number; slope: number }>;
    side?: "bid" | "ask";
    gen?: bigint;
    seq?: bigint;
    expected?: bigint;
    inactive?: boolean;
    largeBook?: boolean;
    depth?: bigint;
    slot?: bigint;
    time?: bigint;
    end?: bigint;
    until?: bigint;
    flip?: [number, number];
    wrong?: boolean;
    len?: number;
    readonlyBook?: boolean;
    readonlyOwner?: boolean;
  };
  for (const family of [1, 2]) {
    const edge = BigInt(4 + 2 * (family - 1));
    const tests: [string, Test][] = [
      ["ordinary", {}],
      ["ask only", { bids: 0 }],
      ["bid only", { asks: 0 }],
      ["no sides", { bids: 0, asks: 0 }],
      ["shrink to one", { bids: 0, asks: 1 }],
      ["asymmetric", { bids: 64, asks: 9 }],
      [
        "single anchor",
        {
          bids: 1,
          asks: 0,
          side: "bid",
          edge: { offset: 999999999, slope: 0 },
          anchor: 1000000000n,
        },
      ],
      [
        "no anchor",
        {
          bids: 1,
          asks: 0,
          side: "bid",
          edge: { offset: 1000000000, slope: 0 },
          anchor: 1000000000n,
        },
      ],
      [
        "zero offset",
        {
          bids: 1,
          asks: 0,
          side: "bid",
          edge: { offset: 0, slope: 0 },
          anchor: 1n,
        },
      ],
      ["short counter", { len: prefix + 1 }],
      ["truncated bid length", { len: prefix + 77 }],
      ["at floor", { anchor: 1n + edge }],
      ["below floor", { anchor: edge }],
      ["at ceiling", { anchor: 1000000000n - edge }],
      ["above ceiling", { anchor: 1000000001n - edge }],
      ["zero", { anchor: 0n }],
      ["max anchor", { anchor: max }],
      ["zero inventory", { long: 0n, short: 0n }],
      ["max caps", { long: 100000000n, short: 100000000n }],
      ["long beyond", { long: 100000001n }],
      ["short beyond", { short: max }],
      ["first ttl", { ttl: 1 }],
      ["no ttl", { ttl: 0 }],
      ["too long", { ttl: 801 }],
      ["unknown kind", { kind: 3 }],
      ["kind zero", { kind: 0 }],
      ["max depth epoch", { depth: max }],
      ["empty depth epoch", { depth: 0n }],
      ["both limits", { end: 301n, until: 301n }],
      ["slot equality", { end: 300n }],
      ["time equality", { until: 300n }],
      ["slot past", { end: 299n }],
      ["time past", { until: 299n }],
      ["first time", { time: lo, until: lo + 1n }],
      ["negative", { time: -1n, until: 0n }],
      ["negative equality", { time: -1n, until: -1n }],
      ["last instant", { slot: max - 1n, end: max, time: hi - 1n, until: hi }],
      ["last slot", { slot: max, end: max }],
      ["last time", { time: hi, until: hi }],
      ["no owner signature", { noSign: true }],
      ["read only publication", { readonlyBook: true }],
      ["wrong address", { wrong: true }],
      ["suffix", { len: prefix + 83 + 48 + 17 }],
    ];
    for (const side of ["bid", "ask"] as const) {
      const one = side === "bid" ? { bids: 1 } : { asks: 1 };
      for (const end of [0, 1, 100000000, 100000001])
        tests.push([
          side + " end " + end,
          { side, ...one, edge: { end, slope: 0 } },
        ]);
      tests.push(
        [side + " repeated end", { side, edge: { end: 3 } }],
        [side + " regressing offset", { side, edge: { offset: 0 } }],
        [
          side + " equal offset",
          { side, edge: { offset: 1 + 2 * (family - 1) } },
        ],
        [
          side + " high slope one lot",
          { side, edge: { end: 4, slope: 0xffffffff } },
        ],
        [
          side + " extreme spread",
          {
            side,
            edge: { end: 100000000, slope: 0xffffffff, offset: 0xffffffff },
          },
        ],
        [
          side + " final region invalid",
          { side, bids: 64, asks: 64, edge: { end: 189 } },
        ],
        [side + " 65", { [side + "s"]: 65 }],
      );
    }
    for (const size of [1, 7, 8, 9, 15, 16, 17, 31, 32, 33, 55, 56, 57, 63, 64])
      tests.push(["size " + size, { bids: size, asks: size }]);
    for (const len of new Set([
      8,
      prefix,
      prefix + 55,
      prefix + 78,
      prefix + 79,
      prefix + 105,
      prefix + 130,
    ]))
      tests.push(["width " + len, { len }]);
    for (const count of [0, 1, n - 1, n + 1])
      tests.push(["count " + count, { count }]);
    const regIndex = enroll ? 3 : 1;
    for (const [i, offsets] of [
      [regIndex, [0, 8, 10, 46, 214]],
      [regIndex + 1, [0, 8, 10, 42, 190]],
      enroll ? ([2, [0, 8, 10]] as const) : ([3, [0, 8, 42]] as const),
    ] as const) {
      tests.push(["program " + i, { badProgram: i }]);
      for (const off of offsets)
        tests.push(["field " + i + " " + off, { flip: [i, off] }]);
    }
    if (enroll) {
      tests.push(
        ["no governance signature", { noGov: true }],
        ["owner readonly", { readonlyOwner: true }],
      );
      for (const rent of ["short", "exact", "low", "base"] as const)
        tests.push(["rent " + rent, { rent }]);
    } else
      tests.push(
        ["reactivate", { inactive: true }],
        ["shrink full book", { largeBook: true, bids: 0, asks: 1 }],
        ["stale", { expected: 0n }],
        ["next counters", { gen: max - 1n, seq: max - 1n }],
        ["generation full", { gen: max }],
        ["sequence full", { seq: max }],
        ["stale before overflow", { gen: max, expected: 0n }],
        ["expiry before overflow", { seq: max, end: 300n }],
      );
    for (const [name, t] of tests) {
      const publication = t.wrong ? key(91) : bound;
      const cfg = Buffer.from(
        c
          .getProtocolEncoder()
          .encode({ version: 7, bump: cb, governance: other.address }),
      );
      const reg = Buffer.from(
        c.getMakerRegistrationEncoder().encode({
          version: 7,
          bump: rb,
          id: 7,
          domain,
          owner: owner.address,
          margin: key(60),
          producer: key(61),
          programData: key(62),
          approvedHash: new Uint8Array(32).fill(63),
          authorityEpoch: 10n,
          active: 1,
        }),
      );
      const ln = Buffer.from(
        c.getMakerLaneEncoder().encode({
          version: 7,
          bump: lb,
          registration,
          market: 2,
          position: key(65),
          book: key(66),
          price: key(67),
          baseLimit: 200n,
          reservedBase: 9n,
          depthEpoch: t.depth ?? 11n,
          sequence: 10n,
          consumedBid: 13n,
          consumedAsk: 15n,
          active: 1,
        }),
      );
      const seq = t.seq ?? 3n;
      const old = Array.from({ length: t.largeBook ? 64 : 1 }, (_, i) => ({
        end: 5 + i,
        offset: 2,
        slope: 0,
      }));
      const pub = resize(
        c.getBindingPublicationEncoder().encode({
          version: 7,
          bump,
          lane,
          owner: owner.address,
          updater: other.address,
          generation: t.gen ?? 4n,
          sequence: seq,
          depthEpoch: 6n,
          anchor: 700n,
          minAnchor: 3n,
          maxAnchor: 999999998n,
          slot: 120n,
          time: 130n,
          expirySlot: 210n,
          expiryTime: 220n,
          active: !t.inactive,
          terms: {
            family: 1,
            ttlSlots: 100,
            longCap: 100n,
            shortCap: 100n,
            bids: old,
            asks: old,
          },
        }),
        1750,
      );
      const regions = (side: string, length = 2) =>
        Array.from({ length }, (_, i) => ({
          end: (i + 1) * 3,
          offset: 1 + 3 * i,
          slope: family - 1,
          ...(i === length - 1 && t.side === side ? t.edge : {}),
        }));
      const terms = {
        updater: updater.address,
        anchor: t.anchor ?? 500n,
        expirySlot: t.end ?? 400n,
        expiryTime: t.until ?? 500n,
        terms: {
          family: t.kind ?? family,
          ttlSlots: t.ttl ?? 800,
          longCap: t.long ?? 200n,
          shortCap: t.short ?? 200n,
          bids: regions("bid", t.bids),
          asks: regions("ask", t.asks),
        },
      };
      const action = enroll
        ? c.getEnrollBindingInstruction({
            governance: other,
            owner,
            protocol,
            registration,
            lane,
            publication,
            terms,
          })
        : c.getPublishBindingInstruction({
            owner,
            registration,
            lane,
            publication,
            expected: t.expected ?? seq,
            terms,
          });
      const records: [number, Address, Buffer][] = enroll
        ? [
            [2, protocol, cfg],
            [3, registration, reg],
            [4, lane, ln],
          ]
        : [
            [1, registration, reg],
            [2, lane, ln],
            [3, publication, pub],
          ];
      if (t.flip) {
        const [i, pos] = t.flip;
        records.find(([idx]) => idx === i)![2][pos] ^= 1;
      }
      const accounts: NonNullable<Instruction["accounts"]>[number][] = [
        ...action.accounts,
      ];
      if (t.count === n + 1) accounts.push({ address: domain, role: 0 });
      if (t.noGov) accounts[0] = { address: other.address, role: 0 };
      if (t.noSign)
        accounts[enroll ? 1 : 0] = {
          address: owner.address,
          role: enroll ? 1 : 0,
        };
      if (t.readonlyOwner) accounts[1] = { address: owner.address, role: 2 };
      if (t.readonlyBook)
        accounts[regIndex + 2] = { address: publication, role: 0 };
      const ix: Instruction = {
        programAddress: program,
        accounts: accounts.slice(0, t.count ?? n),
        data: resize(action.data, t.len ?? action.data.length),
      };
      await compare(
        binary + " " + family + " " + name,
        owner,
        ix,
        t,
        records,
        pdas,
        { slot: t.slot ?? 300n, time: t.time ?? 300n },
      );
    }
  }
} else if (!firm) {
  const fields = [
    "q",
    "basis",
    "checkpoint",
    "trading",
    "funding",
    "reservations",
    "openOrders",
  ] as const;
  type Case = {
    slots?: number;
    due?: (typeof fields)[number];
    at?: number;
    negative?: boolean;
    session?: boolean;
    seq?: bigint;
    epoch?: bigint;
    count?: number;
    suffix?: number;
    readOnly?: 1 | 2;
    noSign?: boolean;
    repeated?: boolean;
    address?: 1 | 2;
    id?: number;
    cash?: bigint;
    held?: bigint;
    children?: number;
    badProgram?: 1 | 2;
    flip?: [1 | 2, number];
    marginId?: number;
  };
  const cases: [string, Case][] = [
    ["empty", {}],
    ["last counters", { seq: max - 1n, epoch: max - 1n }],
    ["maximum id", { id: 4294967295 }],
    ["margin stored number differs", { marginId: 9 }],
    ["sequence full", { seq: max }],
    ["epoch full", { epoch: max }],
    ["both full", { epoch: max, seq: max }],
    ["held before epoch", { held: 1n, epoch: max }],
    ["cash before sequence", { cash: 1n, seq: max }],
    ["cash", { cash: 1n }],
    ["reserved", { held: 1n }],
    ["child", { children: 1 }],
    ["last child", { children: 65535 }],
    ["not signed", { noSign: true }],
    ["same writable twice", { repeated: true }],
    ["inactive", { flip: [1, 214] }],
    ["registration version", { flip: [1, 8] }],
    ["registration discriminator", { flip: [1, 0] }],
    ["registration owner", { flip: [1, 46] }],
    ["margin link", { flip: [1, 78] }],
    ["domain", { flip: [1, 14] }],
    ["margin version", { flip: [2, 8] }],
    ["margin discriminator", { flip: [2, 0] }],
    ["margin owner", { flip: [2, 42] }],
    ["ordinary margin", { flip: [2, 79] }],
    ["already closed", { flip: [2, 82] }],
    ["trading debt", { slots: 16, due: "trading", at: 15, negative: true }],
    ["funding debt", { slots: 16, due: "funding", at: 15, negative: true }],
  ];
  for (const i of [1, 2] as const)
    cases.push(
      ["wrong address " + i, { address: i }],
      ["read only " + i, { readOnly: i }],
      ["wrong program " + i, { badProgram: i }],
    );
  for (const count of [0, 1, 2, 4]) cases.push(["count " + count, { count }]);
  for (const suffix of [1, 7, 16, 127])
    cases.push(["suffix " + suffix, { suffix }]);
  for (let slots = 0; slots <= 16; slots++) {
    cases.push(
      ["clear " + slots, { slots, seq: BigInt(10 + slots) }],
      ["session " + slots, { slots, session: true }],
    );
    for (const due of fields)
      if (slots > 0)
        cases.push([due + " " + slots, { slots: 16, due, at: slots - 1 }]);
  }

  for (const [label, o] of cases) {
    const id = o.id ?? 7;
    const rawId = getU32Encoder().encode(id);
    const ownerBytes = getAddressEncoder().encode(owner.address);
    const [canonicalReg, rb] = await getProgramDerivedAddress({
      programAddress: program,
      seeds: ["maker", rawId],
    });
    const [canonicalMargin, mb] = await getProgramDerivedAddress({
      programAddress: program,
      seeds: ["margin", ownerBytes, rawId],
    });
    const registration = o.address === 1 ? key(44) : canonicalReg;
    const margin = o.address === 2 ? key(45) : canonicalMargin;
    const reg = Buffer.from(
      c.getMakerRegistrationEncoder().encode({
        version: 7,
        bump: rb,
        id,
        domain,
        owner: owner.address,
        margin,
        producer: key(61),
        programData: key(62),
        approvedHash: new Uint8Array(32).fill(63),
        authorityEpoch: o.epoch ?? 10n,
        active: 1,
      }),
    );
    const slots = Array.from({ length: o.slots ?? 0 }, (_, i) => ({
      market: 2 * i + 1,
      q: 0n,
      basis: 0n,
      checkpoint: 0n,
      trading: 0n,
      funding: 0n,
      generation: max - BigInt(i),
      reservations: 0n,
      openOrders: 0,
    }));
    if (o.due && o.at !== undefined) {
      if (o.due === "openOrders") slots[o.at].openOrders = 1;
      else slots[o.at][o.due] = o.negative ? -1n : 1n;
    }
    const ma = resize(
      c.getMarginEncoder().encode({
        version: 7,
        bump: mb,
        domain,
        owner: owner.address,
        id: o.marginId ?? id,
        mode: 0,
        kind: 1,
        homeShard: 0,
        closed: 0,
        cash: o.cash ?? 0n,
        reserved: o.held ?? 0n,
        children: o.children ?? 0,
        sequence: o.seq ?? 17n,
        delegate: key(66),
        delegateExpiry: 888n,
        delegateFlags: 8,
        slots,
        liquidationSession: o.session ? 1n : 0n,
      }),
      1698,
    );
    assert.equal(reg.length, 215);
    if (o.flip) {
      const [i, offset] = o.flip;
      (i === 1 ? reg : ma)[offset] ^= 1;
    }
    const action = c.getRetireMakerInstruction({ owner, registration, margin });
    const accounts: NonNullable<Instruction["accounts"]>[number][] = [
      ...action.accounts,
    ];
    if (o.count === 4) accounts.push({ address: domain, role: 0 });
    if (o.noSign) accounts[0] = { address: owner.address, role: 0 };
    if (o.readOnly)
      accounts[o.readOnly] = { address: accounts[o.readOnly].address, role: 0 };
    if (o.repeated) accounts[2] = accounts[1];
    const ix: Instruction = {
      programAddress: program,
      accounts: accounts.slice(0, o.count ?? 3),
      data: resize(action.data, 8 + (o.suffix ?? 0)),
    };
    await compare(
      label,
      owner,
      ix,
      o,
      [
        [1, registration, reg],
        [2, margin, ma],
      ],
      [
        {
          seeds: [[...Buffer.from("maker")], [...rawId], [rb]],
          address: bytes(canonicalReg),
        },
        {
          seeds: [
            [...Buffer.from("margin")],
            bytes(owner.address),
            [...rawId],
            [mb],
          ],
          address: bytes(canonicalMargin),
        },
      ],
    );
  }
} else {
  const lane = key(37);
  const [bound, bump] = await getProgramDerivedAddress({
    programAddress: program,
    seeds: ["firm", getAddressEncoder().encode(lane)],
  });
  const hi = (1n << 63n) - 1n,
    lo = -(1n << 63n);
  type Test = Options & {
    actor?: typeof owner;
    seq?: bigint;
    expected?: bigint;
    gen?: bigint;
    slot?: bigint;
    time?: bigint;
    end?: bigint;
    until?: bigint;
    anchor?: bigint;
    inactive?: boolean;
    wrong?: boolean;
    flip?: number;
    len?: number;
    full?: boolean;
    repeat?: boolean;
  };
  for (const price of [false, true]) {
    const width = price ? 24 : 16;
    const tests: [string, Test][] = [
      ["owner", {}],
      ["updater", { actor: updater }],
      ["unrelated", { actor: other }],
      ["inactive", { inactive: true }],
      ["wrong sequence", { expected: 2n }],
      ["next counters", { gen: max - 1n, seq: max - 1n }],
      ["sequence full", { seq: max }],
      ["generation full", { gen: max }],
      ["both full", { gen: max, seq: max }],
      ["inactive before overflow", { gen: max, seq: max, inactive: true }],
      ["wrong sequence before overflow", { seq: max, expected: 0n }],
      ["one before", { slot: 399n, time: 499n }],
      ["slot limit", { slot: 400n }],
      ["slot expired", { slot: 401n }],
      ["time limit", { time: 500n }],
      ["time expired", { time: 501n }],
      ["expired both", { slot: max, time: hi }],
      ["first time", { time: lo, until: lo + 1n }],
      ["negative equality", { time: -1n, until: -1n }],
      ["negative to zero", { time: -1n, until: 0n }],
      ["last instant", { slot: max - 1n, end: max, time: hi - 1n, until: hi }],
      ["slot saturated", { slot: max, end: max }],
      ["last time", { time: hi, until: hi }],
      ["no signature", { noSign: true }],
      ["read only", { readOnly: 1 }],
      ["wrong program", { badProgram: 1 }],
      ["wrong address", { wrong: true }],
      ["version", { flip: 8 }],
      ["tag", { flip: 0 }],
      ["duplicate", { repeat: true }],
      ["full capacity", { full: true }],
    ];
    for (const len of [8, 9, 15, width - 1, width + 1, width + 111])
      if (!tests.some(([, t]) => t.len === len))
        tests.push(["width " + len, { len }]);
    for (const count of [0, 1, 3]) tests.push(["count " + count, { count }]);
    if (price)
      for (const anchor of [
        0n,
        1n,
        2n,
        3n,
        4n,
        999999997n,
        999999998n,
        999999999n,
        1000000000n,
        max,
      ])
        tests.push(["anchor " + anchor, { anchor }]);
    for (const family of [1, 2])
      for (const [name, t] of tests) {
        const actor = t.actor ?? owner;
        const sequence = t.seq ?? 3n;
        const publication = t.wrong ? key(96) : bound;
        const slope = family - 1;
        const regions = Array.from({ length: t.full ? 64 : 1 }, (_, i) => ({
          end: (i + 1) * 3,
          offset: 1 + 3 * i,
          slope,
        }));
        const edge = BigInt(regions.at(-1)!.offset + 2 * slope);
        const body = c.getBindingPublicationEncoder().encode({
          version: 7,
          bump,
          lane,
          owner: owner.address,
          updater: updater.address,
          generation: t.gen ?? 5n,
          sequence,
          depthEpoch: 11n,
          anchor: 500n,
          minAnchor: 1n + edge,
          maxAnchor: 1000000000n - edge,
          slot: 250n,
          time: 260n,
          expirySlot: t.end ?? 400n,
          expiryTime: t.until ?? 500n,
          active: !t.inactive,
          terms: {
            family,
            ttlSlots: 800,
            longCap: 200n,
            shortCap: 200n,
            bids: regions,
            asks: regions,
          },
        });
        if (t.full) assert.equal(body.length, 1750);
        const data = resize(body, 1750);
        if (t.flip !== undefined) data[t.flip] ^= 1;
        const common = {
          signer: actor,
          publication,
          expected: t.expected ?? sequence,
        };
        const action = price
          ? c.getRepriceBindingInstruction({
              ...common,
              anchor: t.anchor ?? 499n,
            })
          : c.getRevokeBindingInstruction(common);
        const accounts: NonNullable<Instruction["accounts"]>[number][] = [
          ...action.accounts,
        ];
        if (t.count === 3) accounts.push({ address: domain, role: 0 });
        if (t.noSign) accounts[0] = { address: actor.address, role: 0 };
        if (t.readOnly) accounts[1] = { address: publication, role: 0 };
        if (t.repeat) accounts[1] = { address: actor.address, role: 1 };
        const ix: Instruction = {
          programAddress: program,
          accounts: accounts.slice(0, t.count ?? 2),
          data: resize(action.data, t.len ?? width),
        };
        await compare(
          (price ? "reprice " : "revoke ") + family + " " + name,
          actor,
          ix,
          t,
          [[1, publication, data]],
          [
            {
              seeds: [[...Buffer.from("firm")], bytes(lane), [bump]],
              address: bytes(bound),
            },
          ],
          { slot: t.slot ?? 300n, time: t.time ?? 300n },
        );
      }
  }
}
