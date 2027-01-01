/** Emergency ADL permit on paired schema-7 local-unified banks. */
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
const lean = artifact(
  join(process.argv[3], "adl_permit.so"),
  "onchain-lean/audit/adl_permit.sha256",
  "adl_permit",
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
  const b = bank(lean);
  assert.equal(a.latestBlockhash(), b.latestBlockhash());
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
  assert.equal(a.getClock().slot, b.getClock().slot);
  assert.deepEqual(initial, images(b));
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
    assert(calls.length <= 3, label);
    assert.equal(
      events.length,
      failed && error !== "InsufficientFundsForRent" ? 0 : 1,
      label,
    );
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
  assert.equal(a.getBalance(payer.address), b.getBalance(payer.address));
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
      lean: second.cu,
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
const id = 8,
  mid = u32(id),
  did = u16(1),
  shard = u16(0),
  version = 7,
  mint = key(35),
  now = 5000n;
const U = 10n ** 12n,
  max = (1n << 64n) - 1n;
const rates = { initialBps: 1000, maintenanceBps: 500 };
type Options = {
  nonce?: bigint;
  keeper?: Address;
  digest?: number;
  expiresAt?: bigint;
  named?: Address;
  q?: bigint;
  basis?: bigint;
  trading?: bigint;
  checkpoint?: bigint;
  funding?: bigint;
  cash?: bigint;
  fraction?: bigint;
  index?: bigint;
  price?: bigint;
  generation?: bigint;
  orders?: boolean;
  group?: boolean;
  duplicate?: boolean;
  extra?: number;
  missing?: boolean;
  writable?: boolean;
  mutation?: [number, number];
  wrongOwner?: number;
  length?: [number, number];
  role?: number;
  alias?: [number, number];
  unsigned?: boolean;
  ro?: number;
  count?: number;
  prefix?: number;
  suffix?: number;
  option?: number;
  goodUntil?: bigint;
  payer?: bigint;
  prefund?: bigint;
  used?: boolean;
  address?: number;
  age?: bigint;
  slots?: bigint;
  scenario?: "pending" | "unrestricted" | "recovery";
  expiredFunding?: boolean;
  revision?: bigint;
  epoch?: bigint;
  history?: bigint;
  deficit?: bigint;
  historicalQ?: bigint;
  width?: bigint;
  prior?: [number, bigint];
  previous?: number;
  status?: number;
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
  const [market, mb] = await derive("market", mid);
  const [marketState, sb] = await derive("mstate", mid);
  const [risk, rb] = await derive("risk_snap", did, mid);
  const [layout, lb] = await derive("risk_layout", mid);
  const [margin, gb] = await derive("margin", seed(key(19)), u32(371));
  const [position, ob] = await derive("iso", seed(margin), mid, shard);
  const [record, eb] = await derive("exec", seed(position));
  const [role, roleB] = await derive(
    "role",
    did,
    mid,
    Buffer.from([2]),
    seed(owner.address),
  );
  const epoch = o.epoch ?? 1n,
    nonce = o.nonce ?? 17n;
  const [evidence, xb] = await derive(
    "default_case",
    seed(domain),
    mid,
    u64(epoch),
  );
  const [authorization] = await derive(
    "adl_auth",
    seed(evidence),
    seed(role),
    u64(nonce),
  );
  const base = c.getAuthorizeEmergencyAdlInstruction({
    guardian: owner,
    domain,
    market,
    marketState,
    role,
    risk,
    evidence,
    margin,
    position,
    layout,
    record,
    authorization,
    nonce,
    keeper: o.keeper ?? key(103),
    expiresAt: o.expiresAt ?? now + 10n,
    namedBackstop: o.named ?? null,
    reportDigest: new Uint8Array(32).fill(o.digest ?? 18),
  });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  const q = o.q ?? 1n,
    cash = o.cash ?? 1n,
    width = o.width ?? 1_000_000n,
    fraction = o.fraction ?? 0n;
  const core = {
    market: id,
    q,
    basis: o.basis ?? (q > 0n ? 102n : 98n) * q * U,
    checkpoint: o.checkpoint ?? 0n,
    trading: o.trading ?? 0n,
    funding: o.funding ?? 0n,
    generation: o.generation ?? 7n,
    reservations: o.orders ? 1n : 0n,
    openOrders: o.orders ? 1 : 0,
  };
  const weight =
    core.basis -
    cash * U -
    fraction -
    core.trading -
    core.funding -
    core.checkpoint;
  const div = (a: bigint, b: bigint) => a / b - (a % b < 0n ? 1n : 0n);
  const side = Number(q < 0n);
  const tick =
    !q || !width
      ? 0n
      : div(side ? -weight : weight, (side ? -q : q) * width * 1_000_000n);
  const pageId = BigInt.asIntN(64, div(tick, 64n)),
    offset = Number(BigInt.asUintN(6, tick));
  const [page, bump] = await derive(
    "tick",
    mid,
    Buffer.from([side]),
    shard,
    u64(BigInt.asUintN(64, pageId)),
  );
  if (!o.orders && !o.missing)
    accounts.push({ address: page, role: o.writable ? 1 : 0 });
  if (o.duplicate) accounts.push({ address: page, role: 0 });
  if (o.extra !== undefined)
    accounts.push({ address: accounts[o.extra]?.address ?? key(100), role: 0 });
  if (o.unsigned) accounts[0] = { address: owner.address, role: 1 };
  if (o.ro !== undefined)
    accounts[o.ro] = {
      address: accounts[o.ro].address,
      role: o.ro === 0 ? 2 : 0,
    };
  if (o.alias)
    accounts[o.alias[0]] = {
      ...accounts[o.alias[0]],
      address: accounts[o.alias[1]].address,
    };
  if (o.address !== undefined)
    accounts[o.address] = { ...accounts[o.address], address: key(41) };
  const payload = Buffer.concat([
    Buffer.from(base.data),
    Buffer.alloc(o.suffix ?? 0, 0x55),
  ]);
  if (o.option !== undefined) payload[88] = o.option;
  const ix: Instruction = {
    programAddress: program,
    accounts: accounts.slice(0, o.count),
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
    fundLocalWallet(svm, owner.address, lamports(o.payer ?? 8_000_000n));
    function put(address: Address, raw: ReadonlyUint8Array, size = raw.length) {
      const i =
        address === page
          ? 13
          : base.accounts.findIndex((a) => a.address === address);
      const data = Buffer.alloc(o.length?.[0] === i ? o.length[1] : size);
      Buffer.from(raw).copy(data);
      if (o.mutation?.[0] === i) data[o.mutation[1]] ^= 1;
      const space = BigInt(data.length);
      svm.setAccount({
        address: o.address === i && i !== 11 ? key(41) : address,
        programAddress: o.wrongOwner === i ? key(70) : program,
        executable: false,
        data,
        space,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
    if (o.prefund) fundLocalWallet(svm, authorization, lamports(o.prefund));
    if (o.used) put(authorization, Buffer.alloc(208));
    put(
      role,
      c.getRoleEncoder().encode({
        version,
        bump: roleB,
        domain,
        key: owner.address,
        market: id,
        tag: o.role ?? 2,
        expiry: o.goodUntil ?? now + 60n,
        enabled: 1,
      }),
    );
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
        nextMarket: 9,
      }),
    );
    put(
      market,
      c.getMarketEncoder().encode({
        version,
        bump: mb,
        domain,
        id,
        crossEligible: 0,
        riskFeed: key(13),
        ...rates,
      }),
    );
    put(
      marketState,
      c.getMarketStateEncoder().encode({
        version,
        bump: sb,
        market,
        revision: 5n,
        status: o.status ?? 2,
      }),
    );
    put(
      risk,
      c.getMarketRiskEntryEncoder().encode({
        version,
        bump: rb,
        profile: 1,
        domain,
        market,
        marketId: id,
        source: key(13),
        sourceSequence: 3n,
        publishSlot: now - (o.slots ?? 0n),
        publishTime: now - (o.age ?? 0n),
        price: o.price ?? 100000000n,
        confidence: 0n,
        confidenceBps: 1,
        configRevision: o.revision ?? 5n,
        ...rates,
        fundingIndex: o.index ?? 0n,
        fundingEpoch: 1n,
        nextFundingTime: o.expiredFunding ? now : now + 3600n,
        settlementStatus:
          o.scenario === "recovery" ? 2 : o.scenario === "unrestricted" ? 0 : 1,
        riskPolicyVersion: 2n,
        defaultEpoch: epoch,
        sequence: 4n,
        crossHolds: 0,
        isolatedDefault: true,
      }),
    );
    put(
      layout,
      c.getRiskLayoutEncoder().encode({
        version,
        bump: lb,
        domain,
        market: id,
        tickWidth: width,
        shards: 1,
        cohortBaseCap: 500n,
      }),
    );
    put(
      margin,
      c.getMarginEncoder().encode({
        version,
        bump: gb,
        domain,
        owner: key(19),
        id: 371,
        mode: 0,
        kind: 2,
        homeShard: 0,
        closed: 0,
        cash: 0n,
        reserved: 0n,
        children: 1,
        sequence: 3n,
        delegate: zero,
        delegateExpiry: 0n,
        delegateFlags: 0,
        slots: [],
        liquidationSession: 0n,
      }),

      1698,
    );
    put(
      position,
      c.getIsolatedEncoder().encode({
        version,
        bump: ob,
        margin,
        subId: 0,
        closed: 0,
        cash,
        core,
        fundedRemainder: fraction,
      }),
    );
    put(
      record,
      c.getExecutionRecordEncoder().encode({
        version,
        bump: eb,
        financial: position,
        domain,
        cross: 0,
        market: id,
        shard: 0,
        indexed: o.orders ? 2 : 1,
        side,
        pageId,
        offset,
        incarnation: o.orders ? 0n : 1n,
        cohortGeneration: o.orders ? 0n : 3n,
        sequence: 7n,
        orderNonce: 4n,
      }),
    );
    put(
      evidence,
      c.getDefaultCaseEncoder().encode({
        version,
        bump: xb,
        domain,
        market: id,
        epoch,
        policyRevision: 2n,
        position,
        generation: o.history ?? 7n,
        recordSequence: 3n,
        sourceSequence: 2n,
        fundingEpoch: 1n,
        observedSlot: now - 1n,
        price: 100000000n,
        fundingIndex: 0n,
        q: o.historicalQ ?? 1n,
        cash: 100n,
        deficit: o.deficit ?? 20n * U,
      }),
    );

    const buf = Buffer.alloc(4393);
    buf.set(
      c.getRiskTickPageEncoder().encode({
        version,
        bump,
        market: id,
        side,
        shard: 0,
        pageId,
        incarnation: 1n,
        occupied: 1n << BigInt(offset),
      }),
    );
    const at = 41 + offset * 60,
      k = o.group ? 2n : 1n;
    buf.writeUInt32LE(o.previous ?? Number(k), at);
    buf.writeBigUInt64LE(3n, at + 4);
    for (const [i, value] of [
      [12, q],
      [28, weight],
      [44, cash * U + fraction],
    ] as const) {
      const v = BigInt.asUintN(
        128,
        o.prior?.[0] === i ? o.prior[1] : k * value,
      );
      buf.writeBigUInt64LE(v & max, at + i);
      buf.writeBigUInt64LE(v >> 64n, at + i + 8);
    }
    buf.writeBigUInt64LE(BigInt.asUintN(64, cash * k), 3881 + 8 * offset);
    put(page, buf);
    return svm;
  }
  await compare(
    label,
    ix,
    bank,
    o.unsigned || o.count === 0 ? [] : [owner],
    pdas,
  );
}

const budgetBank = new LiteSVM();
const rent = budgetBank.minimumBalanceForRentExemption(208n);
const examples: Record<string, Options> = {
  long: {},
  stateSuffix: { length: [3, 55] },
  stateSuffixInactive: { length: [3, 55], mutation: [3, 8] },
  snapshotSuffix: { length: [5, 247] },
  snapshotSuffixInactive: { length: [5, 247], mutation: [5, 213] },
  isolatedSuffix: { length: [8, 161] },
  isolatedSuffixGeneration: { length: [8, 161], mutation: [8, 129] },
  executionSuffix: { length: [10, 128] },
  executionSuffixCohort: { length: [10, 128], mutation: [10, 100] },
  short: { q: -2n },
  named: { named: key(80), nonce: max },
  individual: { orders: true, named: key(82) },
  halt: { status: 3 },
  tiny: { fraction: U - 1n },
  partial: { q: 2n, trading: U, funding: -U, checkpoint: 2n, index: -1n },
  group: { group: true },
  writable: { writable: true },
  boundary: { age: 600n, slots: 4000n, expiresAt: now + 60n },
  suffix: { suffix: 4 },
  prefunded: { prefund: 1n },
  paid: { prefund: rent },
  surplus: { prefund: rent + 1n },
  lowPage: { q: -1n, trading: -150n * U },
  limit: { q: -1n, orders: true, trading: -(10n ** 32n) },
  large: { q: 100000000n, index: 10n ** 21n, cash: 10n ** 15n, orders: true },
  empty: { payer: rent },
  small: { payer: rent - 1n },
  floor: { payer: rent + budgetBank.minimumBalanceForRentExemption(0n) - 1n },
  occupied: { used: true },
  unsigned: { unsigned: true },
  readonly: { ro: 0 },
  locked: { ro: 11 },
  keeper: { keeper: zero },
  digest: { digest: 0 },
  expires: { expiresAt: now },
  late: { expiresAt: now + 61n },
  expired: { goodUntil: -1n },
  negative: { expiresAt: -1n },
  flat: { q: 0n },
  historical: { historicalQ: 0n },
  solvent: { price: 101000000n },
  survivor: { index: -U - 1n },
  generation: { generation: 8n },
  debt: { deficit: 0n },
  invalidDebt: { deficit: -1n },
  role: { role: 1 },
  epoch: { epoch: 0n },
  active: { scenario: "unrestricted" },
  recovery: { scenario: "recovery" },
  inactive: { status: 1 },
  due: { expiredFunding: true },
  config: { revision: 4n },
  stale: { age: 601n },
  future: { age: -1n },
  lag: { slots: 4001n },
  early: { slots: -1n },
  zeroPrice: { price: 0n },
  highPrice: { price: 10n ** 15n + 1n },
  highIndex: { index: 10n ** 21n + 1n },
  lowIndex: { index: -(10n ** 21n) - 1n },
  remainder: { fraction: U },
  cash: { cash: 10n ** 15n, fraction: 1n },
  lot: { q: 100000001n },
  basis: { basis: 102n * U + 1n },
  checkpoint: { q: 2n, checkpoint: 1n },
  coefficient: { trading: -(10n ** 32n) - 1n },
  noPage: { missing: true },
  wrongPage: { address: 13 },
  extra: { extra: 99 },
  duplicate: { duplicate: true },
  individualExtra: { orders: true, extra: 99 },
  repeat: { extra: 0 },
  noWidth: { width: 0n },
  underflow: { prior: [44, U - 1n] },
  retired: { mutation: [13, 41 + 60 * 37 + 4] },
  emptyCell: { previous: 0 },
  badWhole: { mutation: [13, 3881 + 8 * 37] },
  badLots: { prior: [12, -1n] },
  badWeight: { prior: [28, 100n * U] },
  residual: { previous: 2 },
  invalidOption: { option: 2 },
  individualIndex: { orders: true, mutation: [10, 92] },
  individualRecord: { orders: true, mutation: [8, 145] },
};
for (const [label, opts] of Object.entries(examples)) await check(label, opts);
for (let count = 0; count < 13; count++)
  await check("count-" + count, { count });
for (const prefix of [0, 7, 8, 15, 16, 47, 55, 87, 88, 89, 120, 121])
  await check("prefix-" + prefix, { prefix, named: key(78) });
for (let i = 1; i <= 10; i++) {
  for (const j of [0, 8, 9])
    await check("field-" + i + "-" + j, { mutation: [i, j] });
  await check("owner-" + i, { wrongOwner: i });
  await check("short-" + i, { length: [i, 7] });
  await check("address-" + i, { address: i });
}
for (const [i, j] of [
  [2, 10],
  [3, 10],
  [4, 42],
  [4, 74],
  [4, 87],
  [5, 11],
  [5, 43],
  [5, 75],
  [6, 10],
  [6, 42],
  [6, 46],
  [6, 54],
  [6, 62],
  [7, 78],
  [7, 80],
  [7, 82],
  [8, 10],
  [8, 44],
  [8, 53],
  [9, 42],
  [10, 10],
  [10, 42],
  [10, 74],
  [10, 75],
  [10, 79],
  [10, 81],
  [10, 82],
  [10, 83],
  [10, 91],
  [10, 92],
  [10, 100],
  [13, 0],
  [13, 8],
  [13, 9],
  [13, 17],
  [13, 25],
])
  await check("relation-" + i + "-" + j, { mutation: [i, j] });
for (const [i, j] of [
  [1, 0],
  [2, 1],
  [9, 2],
  [11, 0],
  [11, 1],
  [11, 8],
  [12, 11],
  [12, 5],
  [13, 8],
])
  await check("alias-" + i + "-" + j, { alias: [i, j] });
for (const i of [11, 12]) await check("address-" + i, { address: i });
