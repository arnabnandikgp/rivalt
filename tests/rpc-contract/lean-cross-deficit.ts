/** Cross-session deficit recording on paired schema-7 local-unified banks. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import {
  type ReadonlyUint8Array,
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
import { signCanonicalInstructions } from "@rivalt/sdk";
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
const rust = artifact(
  join(process.argv[2], "rivalt_v03_clearing.so"),
  "onchain-lean/pilots/rust.sha256",
  "rivalt_v03_clearing",
);
const program = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const key = (n: number) =>
  getAddressDecoder().decode(new Uint8Array(32).fill(n));
const bytes = (a: Address) => Array.from(getAddressEncoder().encode(a));
const [payer, owner] = await Promise.all(
  [145, 146].map((n) => Keypair.fromSeed(new Uint8Array(32).fill(n))),
);
const zero = key(0);
// An explicit Rust baseline supports model development before the comparison
// ELF exists. Paired runs require both pinned hashes and the same signed bytes.
const lean =
  process.argv[3] === "--rust-only"
    ? undefined
    : artifact(
        join(process.argv[3], "cross_deficit.so"),
        "onchain-lean/audit/cross_deficit.sha256",
        "cross_deficit",
      );
type Derivation = { seeds: number[][]; address: number[] };
const budget = {
  computeUnitLimit: 1_400_000,
  heapSize: 256 * 1024,
  loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
};

async function compare(
  label: string,
  ix: Instruction,
  bank: (elf: Buffer) => LiteSVM,
  signers: (typeof owner)[],
  pdas: Derivation[],
) {
  const a = bank(rust);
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
    signers,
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
  const target = keys[msg.instructionHeaders[0].programAccountIndex];
  assert.equal(target, program);
  const b = lean && bank(lean);
  const { instructionData, instructionAccountIndices: indices } =
    msg.instructionPayloads[0];
  const {
    numSignerAccounts: sigs,
    numReadonlySignerAccounts: ro,
    numReadonlyNonSignerAccounts: rest,
  } = msg.header;
  const slots = indices;
  function images(svm: LiteSVM) {
    return slots.map((i) => {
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
  if (b) {
    assert.equal(a.latestBlockhash(), b.latestBlockhash());
    assert.equal(a.getClock().slot, b.getClock().slot);
    assert.deepEqual(initial, images(b));
  }
  function run(svm: LiteSVM) {
    const tx = svm.sendTransaction(getTransactionDecoder().decode(wire));
    const failed = tx instanceof FailedTransactionMetadata;
    const meta = failed ? tx.meta() : tx;
    function failure(tx: FailedTransactionMetadata) {
      const err = tx.err();
      if (typeof err === "object" && "accountIndex" in err) {
        assert.equal(
          err.constructor.name,
          "TransactionErrorInsufficientFundsForRent",
        );
        assert.equal(keys[err.accountIndex], keys[indices[0]]);
        return "InsufficientFundsForRent";
      }
      const kind = (err as { err?: () => unknown }).err?.();
      if (kind === 4) return "AccountDataTooSmall";
      if (kind === 9) return "UninitializedAccount";
      if (kind === 6) return "IncorrectProgramId";
      return svmInstructionError(tx);
    }
    const error = failed ? failure(tx) : null;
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
    assert(meta.logs().includes("Program " + program + " invoke [1]"), label);
    const events = meta
      .logs()
      .filter((x) => x.startsWith("Program data: "))
      .map((x) => Array.from(Buffer.from(x.slice(14), "base64")));
    assert.equal(calls.length, 0, label);
    if (!failed) assert(events.length >= 2, label);
    assert.equal(meta.returnData().data().length, 0, label);
    const post = images(svm);
    if (failed) assert.deepEqual(post, initial, label);
    return { cu, error, post, calls, events };
  }
  const first = run(a);
  let comparisonUnits: number | undefined;
  if (b) {
    const second = run(b);
    assert.deepEqual(second.error, first.error, label);
    assert.deepEqual(second.calls, first.calls, label);
    assert.deepEqual(second.events, first.events, label);
    assert.deepEqual(second.post, first.post, label);
    assert.equal(a.getBalance(payer.address), b.getBalance(payer.address));
    comparisonUnits = second.cu;
  }
  console.log(
    JSON.stringify({
      label,
      program: bytes(program),
      accounts: initial,
      now: String(a.getClock().unixTimestamp),
      rate: Number(
        a.minimumBalanceForRentExemption(1n) -
          a.minimumBalanceForRentExemption(0n),
      ),
      base: Number(a.minimumBalanceForRentExemption(0n)),
      slot: String(a.getClock().slot),
      ix: Array.from(instructionData),
      pdas,
      post: first.post,
      calls: first.calls,
      events: first.events,
      error: first.error,
      rust: first.cu,
      lean: comparisonUnits,
      size: wire.length,
      keys: keys.length,
    }),
  );
}

const u16 = (v: number) => {
  const b = Buffer.alloc(2);
  b.writeUInt16LE(v);
  return b;
};
const u32 = (v: number) => {
  const b = Buffer.alloc(4);
  b.writeUInt32LE(v);
  return b;
};
const u64 = (v: bigint) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(v);
  return b;
};
const seed = (a: Address) => Buffer.from(bytes(a));
const did = u16(1),
  version = 7,
  mint = key(35),
  now = 5000n;
const U = 10n ** 12n,
  max = (1n << 64n) - 1n;
type Leg = {
  q?: bigint;
  basis?: bigint;
  checkpoint?: bigint;
  trading?: bigint;
  funding?: bigint;
  reservations?: bigint;
  orders?: number;
  index?: bigint;
  price?: bigint;
  state?: number;
  status?: number;
  holds?: number;
  sequence?: bigint;
  policy?: bigint;
  epoch?: bigint;
  isolated?: boolean;
  slotLag?: bigint;
  age?: bigint;
  due?: boolean;
  profile?: number;
  mm?: number;
  market?: number;
  readonly?: boolean;
};
type Options = {
  cash?: bigint;
  reserved?: bigint;
  legs?: Leg[];
  held?: number[];
  reverse?: boolean;
  step?: bigint;
  staleStep?: boolean;
  sequence?: bigint;
  staleMargin?: boolean;
  session?: bigint;
  completed?: boolean;
  active?: bigint;
  count?: number;
  mutation?: [number, number];
  length?: [number, number];
  readonly?: number;
  wrongOwner?: number;
  address?: number;
  writable?: number;
  prefix?: number;
  suffix?: number;
  alias?: [number, number];
  extra?: boolean;
  domainCopies?: number;
};
async function check(label: string, o: Options = {}) {
  const pdas: Derivation[] = [];
  async function derive(tag: string, ...extra: Buffer[]) {
    const seeds = [Buffer.from(tag), ...extra];
    const [addr, bump] = await getProgramDerivedAddress({
      programAddress: program,
      seeds,
    });
    pdas.push({
      seeds: [...seeds.map((b) => Array.from(b)), [bump]],
      address: bytes(addr),
    });
    return [addr, bump] as const;
  }

  const [domain, db] = await derive("domain", did);
  const [margin, gb] = await derive("margin", seed(key(19)), u32(371));
  const id = o.session ?? 6n,
    step = o.step ?? 3n,
    sequence = o.sequence ?? 9n;
  const [session, sb] = await derive("liq_session", seed(margin), u64(id));
  const base = c.getRecordCrossDeficitInstruction({
    domain,
    margin,
    session,
    step: o.staleStep ? step - 1n : step,
    marginSequence: o.staleMargin ? sequence - 1n : sequence,
  });
  const legs = o.legs ?? [{}];
  const slots = legs.map((l, i) => {
    const q = l.q ?? 1n;
    return {
      market: l.market ?? 10 + i * 2,
      q,
      basis: l.basis ?? (q > 0n ? 102n : 98n) * q * U,
      checkpoint: l.checkpoint ?? 0n,
      trading: l.trading ?? 0n,
      funding: l.funding ?? 0n,
      generation: 7n,
      reservations: l.reservations ?? 0n,
      openOrders: l.orders ?? 0,
    };
  });
  const rows: {
    address: Address;
    raw: ReadonlyUint8Array;
    size: number;
    role: 0 | 1;
  }[] = [];
  const put = (
    address: Address,
    raw: ReadonlyUint8Array,
    role: 0 | 1,
    size = raw.length,
  ) => rows.push({ address, raw, role, size });
  put(
    domain,
    c.getDomainEncoder().encode({
      version,
      bump: db,
      id: 1,
      mint,
      vault: key(42),
      vaultBump: 211,
      signerBump: 214,
      nextMarket: 45,
    }),
    0,
  );
  put(
    margin,
    c.getMarginEncoder().encode({
      version,
      bump: gb,
      domain,
      owner: key(19),
      id: 371,
      mode: 1,
      kind: 0,
      homeShard: 0,
      closed: 0,
      cash: o.cash ?? 1n,
      reserved: o.reserved ?? 0n,
      children: 0,
      sequence,
      delegate: zero,
      delegateExpiry: 0n,
      delegateFlags: 0,
      slots,
      liquidationSession: o.active ?? id,
    }),
    1,
    Math.max(1698, 162 + 96 * legs.length),
  );
  put(
    session,
    c.getPortfolioLiquidationEncoder().encode({
      version,
      bump: sb,
      domain,
      margin,
      id,
      startedSlot: 4810n,
      step,
      completed: o.completed ?? false,
      heldMarkets: o.held ?? [],
    }),
    1,
    167,
  );
  const seen = new Set<number>();
  for (const [i, l] of legs.entries()) {
    const marketId = slots[i].market;
    if (seen.has(marketId)) continue;
    seen.add(marketId);
    const mid = u32(marketId);
    const [market] = await derive("market", mid);
    const [marketState, stb] = await derive("mstate", mid);
    const [risk, rb] = await derive("risk_snap", did, mid);
    put(
      marketState,
      c.getMarketStateEncoder().encode({
        version,
        bump: stb,
        market,
        revision: 5n,
        status: l.state ?? 2,
      }),
      0,
    );
    put(
      risk,
      c.getMarketRiskEntryEncoder().encode({
        version,
        bump: rb,
        profile: l.profile ?? 1,
        domain,
        market,
        marketId,
        source: key(13),
        sourceSequence: 3n,
        publishSlot: now - (l.slotLag ?? 0n),
        publishTime: now - (l.age ?? 0n),
        price: l.price ?? 100000000n,
        confidence: 0n,
        confidenceBps: 1,
        configRevision: 5n,
        initialBps: 1000,
        maintenanceBps: l.mm ?? 500,
        fundingIndex: l.index ?? 0n,
        fundingEpoch: 1n,
        nextFundingTime: l.due ? now : now + 3600n,
        settlementStatus: l.status ?? 0,
        riskPolicyVersion: l.policy ?? 2n,
        defaultEpoch: l.epoch ?? (l.status ? 1n : 0n),
        sequence: l.sequence ?? 4n,
        crossHolds: l.holds ?? 0,
        isolatedDefault: l.isolated ?? false,
      }),
      l.readonly ? 0 : 1,
    );
  }
  if (o.extra) put(key(99), Buffer.alloc(8), 0);
  const metas = rows.map((r, i) => ({
    address: o.address === i ? key(41) : r.address,
    role:
      o.readonly === i
        ? (0 as const)
        : o.writable === i
          ? (1 as const)
          : r.role,
  }));
  for (let i = 0; i < (o.domainCopies ?? 0); i++) metas.push(metas[0]);
  if (o.alias)
    metas[o.alias[0]] = {
      ...metas[o.alias[0]],
      address: metas[o.alias[1]].address,
    };
  if (o.reverse) metas.splice(3, metas.length - 3, ...metas.slice(3).reverse());
  const payload = Buffer.concat([
    Buffer.from(base.data),
    Buffer.alloc(o.suffix ?? 0, 119),
  ]);
  const ix: Instruction = {
    programAddress: program,
    accounts: metas.slice(0, o.count),
    data: payload.subarray(0, o.prefix),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    const clock = svm.getClock();
    clock.unixTimestamp = now;
    clock.slot = now;
    svm.setClock(clock);
    fundLocalWallet(svm, payer.address, lamports(1_000_000_000n));
    fundLocalWallet(svm, owner.address, lamports(8_000_000n));
    for (const [i, r] of rows.entries()) {
      const data = Buffer.alloc(
        o.length?.[0] === i ? o.length[1] : r.size,
        0xab,
      );
      Buffer.from(r.raw).copy(data);
      if (o.mutation?.[0] === i) data[o.mutation[1]] ^= 1;
      const space = BigInt(data.length);
      svm.setAccount({
        address: o.address === i ? key(41) : r.address,
        programAddress: o.wrongOwner === i ? key(70) : program,
        executable: false,
        data,
        space,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
    return svm;
  }
  await compare(label, ix, bank, [], pdas);
}
const flat: Leg = { q: 0n, trading: -3n * U };
const gain: Leg = { q: 0n, trading: U, readonly: true };
const pending: Leg = { status: 1, holds: 3, isolated: true };
const recovered: Leg = { status: 2, epoch: 2n, isolated: true };
const others = Array.from({ length: 16 }, (_, i) => 2 * i + 1);
const widths = [82, 1698, 167, 51, 243];
const examples: Record<string, Options> = {
  long: {},
  short: { legs: [{ q: -1n }] },
  flat: { legs: [flat] },
  funding: { legs: [{ q: 0n, funding: -2n * U }] },
  lastAtom: { legs: [{ q: 0n, trading: -U - 1n }] },
  solvent: { cash: 3n },
  exactZero: { cash: 2n },
  discountOnly: {
    cash: 1n,
    legs: [flat, { ...gain, status: 1, trading: 2n * U }],
  },
  two: { legs: [{}, flat] },
  three: { legs: [flat, pending, recovered], reverse: true },
  unpaidGain: {
    legs: [
      { basis: 96n * U, trading: -2n * U },
      { ...flat, trading: -6n * U },
    ],
  },
  paidGain: { legs: [{ basis: 96n * U }, { ...flat, trading: -6n * U }] },
  restrictedGain: { legs: [flat, { ...gain, status: 2 }] },
  reservations: { legs: [{ orders: 1, reservations: 1n }], reserved: 1n },
  intervening: {
    legs: [
      { q: 3n, checkpoint: 3n, index: -1n },
      { q: -4n, index: 9n },
    ],
    reverse: true,
  },
  order: { held: [2, 11, 13, 99], legs: [flat, pending, {}, {}] },
  prior: { held: [10], legs: [{ ...pending, readonly: true }, flat] },
  allHeld: { held: [10] },
  pending: { legs: [pending] },
  recovery: { legs: [recovered] },
  full: { held: others },
  noRoom: { held: others.slice(0, 15), legs: [{}, flat] },
  finalSpace: { held: others.slice(0, 15) },
  clockEdge: { legs: [{ slotLag: 4000n, age: 600n }] },
  current: { legs: [{ profile: 2, state: 1 }] },
  empty: { legs: [] },
  width16: { legs: Array.from({ length: 16 }, () => flat), reverse: true },
  mixed16: {
    legs: Array.from({ length: 16 }, (_, i) => (i % 2 ? gain : flat)),
    reverse: true,
  },
  width17: { legs: Array.from({ length: 17 }, () => flat) },
  unsorted: { legs: [{ market: 20 }, flat] },
  duplicate: { legs: [flat, { market: 10 }] },
  lateMissing: { legs: [{}, flat], count: 6 },
  staleStep: { staleStep: true },
  staleMargin: { staleMargin: true },
  stepLimit: { step: max },
  marginLimit: { sequence: max },
  lastStep: { step: max - 1n, sequence: max - 1n },
  inactive: { active: 0n },
  zeroId: { session: 0n },
  completed: { completed: true },
  anotherCase: { active: 7n },
  immutable: { readonly: 4 },
  unused: { extra: true },
  extraDomain: { domainCopies: 1 },
  repeatedDomain: { domainCopies: 2 },
  writable: { writable: 3 },
  noCash: { cash: 0n },
  cashLimit: { cash: 10n ** 15n + 1n },
  tooReserved: { reserved: 1n, cash: 0n, legs: [{ reservations: 1n }] },
  reservationMismatch: { reserved: 1n },
  reservationOverflow: { legs: [{ reservations: max }, { reservations: 1n }] },
  suffix: { suffix: 2 },
  sessionShort: { length: [2, 103] },
  marginShort: { length: [1, 258] },
  laterReadonly: { legs: [{}, { ...flat, readonly: true }] },
  laterExtra: { legs: [{}, {}], extra: true },
  riskLimit: { legs: [{ sequence: max }] },
  holdLimit: { legs: [{ holds: 4294967295 }] },
  epochLimit: { legs: [{ epoch: max }] },
  revisionLimit: { legs: [{ policy: max }] },
  preserved: { legs: [{ ...pending, epoch: max, policy: max }] },
  lastCounters: {
    legs: [
      {
        holds: 4294967294,
        epoch: max - 1n,
        sequence: max - 1n,
        policy: max - 1n,
      },
    ],
  },
  lateCounter: { legs: [{}, { sequence: max }] },
  expired: { legs: [{ due: true }] },
  stale: { legs: [{ age: 601n }] },
  future: { legs: [{ age: -1n }] },
  slotStale: { legs: [{ slotLag: 4001n }] },
  slotFuture: { legs: [{ slotLag: -1n }] },
  price: { legs: [{ price: 0n }] },
  priceLimit: { legs: [{ price: 10n ** 15n + 1n }] },
  limit: {
    legs: [
      {
        q: -100000000n,
        price: 10n ** 15n,
        index: -(10n ** 21n),
        funding: -(10n ** 31n),
      },
    ],
  },
  staleCredit: { legs: [flat, { ...gain, age: 601n }] },
  index: { legs: [{ index: 10n ** 21n + 1n }] },
  badProfile: { legs: [{ profile: 0 }] },
  policy: { legs: [{ policy: 0n }] },
  epoch: { legs: [{ status: 1, epoch: 0n }] },
  status: { legs: [{ status: 3 }] },
  maintenance: { legs: [{ mm: 1001 }] },
  zeroSequence: { legs: [{ sequence: 0n }] },
  lots: { legs: [{ q: 100000001n }] },
  basis: { legs: [{ basis: 100n * U + 1n }] },
  checkpoint: { legs: [{ q: 2n, checkpoint: 1n }] },
  coefficient: { legs: [{ funding: -(10n ** 32n) - 1n }] },
  fundingLimit: { legs: [{ index: 1n, funding: -(10n ** 32n) }] },
  tradingLimit: { legs: [{ trading: -(10n ** 32n) }] },
  lateLoss: { legs: [flat, { trading: -(10n ** 32n) }] },
  lastClaim: {
    legs: [{ ...flat, trading: -(10n ** 32n), funding: -(10n ** 32n) }],
  },
};
for (const [label, opts] of Object.entries(examples)) await check(label, opts);
for (let count = 0; count < 5; count++)
  await check("count-" + count, { count });
for (const prefix of [0, 7, 8, 15, 16, 23])
  await check("prefix-" + prefix, { prefix });
for (let i = 0; i < 5; i++) {
  for (const j of [0, 8, 9])
    await check("field-" + i + "-" + j, { mutation: [i, j] });
  await check("owner-" + i, { wrongOwner: i });
  await check("short-" + i, { length: [i, 7] });
  await check("long-" + i, { length: [i, widths[i] + 1] });
  await check("address-" + i, { address: i });
}
for (const i of [1, 2]) await check("read-" + i, { readonly: i });
for (const [i, j] of [
  [1, 10],
  [1, 42],
  [1, 78],
  [1, 79],
  [1, 80],
  [1, 82],
  [2, 10],
  [2, 42],
  [2, 74],
  [2, 98],
  [3, 10],
  [3, 42],
  [4, 11],
  [4, 43],
  [4, 75],
  [4, 242],
])
  await check("relation-" + i + "-" + j, { mutation: [i, j] });
for (const [i, j] of [
  [1, 0],
  [2, 1],
  [2, 0],
  [3, 0],
  [3, 1],
  [4, 2],
  [4, 3],
])
  await check("alias-" + i + "-" + j, { alias: [i, j] });
