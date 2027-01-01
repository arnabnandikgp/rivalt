/** Signed backstop release on identical schema-7 clearing banks. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import {
  isOffCurveAddress,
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
  join(process.argv[3], "backstop_release.so"),
  "onchain-lean/audit/backstop_release.sha256",
  "backstop_release",
);
type Witness = { seeds: number[][]; address: number[] };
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
  pdas: Witness[],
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
  assert.equal(a.getClock().unixTimestamp, b.getClock().unixTimestamp);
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
      return (err as { err?: () => unknown }).err?.() === 4
        ? "AccountDataTooSmall"
        : svmInstructionError(tx);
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
    assert.deepEqual(calls, [], label);
    if (!failed) assert(events.length >= 1 && events.length <= 3, label);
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
      now: String(a.getClock().unixTimestamp),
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

type Options = {
  now?: bigint;
  exit?: bigint;
  fraction?: bigint;
  units?: bigint;
  amount?: bigint;
  cash?: bigint;
  active?: bigint;
  pool?: bigint;
  assigned?: bigint;
  reserved?: bigint;
  reservations?: bigint;
  orders?: number;
  children?: number;
  shard?: number;
  slots?: number;
  lots?: bigint;
  basis?: bigint;
  checkpoint?: bigint;
  funding?: bigint;
  trading?: bigint;
  wrongOwner?: number;
  wrongKey?: number;
  unsigned?: boolean;
  readonly?: number;
  writableDomain?: boolean;
  count?: number;
  duplicate?: [number, number];
  extra?: number[];
  suffix?: number;
  prefix?: number;
  flip?: [number, number];
  counter?: [number, number];
  width?: [number, number];
};
const signedMax = (1n << 63n) - 1n;
const unsignedMax = (1n << 64n) - 1n;
const scale = 1_000_000_000_000n;
const limit = 1_000_000_000_000_000n;
async function test(label: string, o: Options = {}) {
  const id = Buffer.alloc(4),
    market = Buffer.alloc(4),
    zeroShard = Buffer.alloc(2);
  id.writeUInt32LE(371);
  market.writeUInt32LE(691);
  const did = Buffer.from([3, 0]);
  const raw = (x: Address) => Buffer.from(bytes(x));
  const pdas: Witness[] = [];
  async function derive(i: number, ...seeds: Buffer[]) {
    const [a, b] = await getProgramDerivedAddress({
      programAddress: program,
      seeds,
    });
    if (i >= 6)
      pdas.push({ seeds: seeds.map((p) => Array.from(p)), address: bytes(a) });
    return [o.wrongKey === i ? key(132 + i) : a, b] as const;
  }
  const [margin, mb] = await derive(
    1,
    Buffer.from("margin"),
    raw(owner.address),
    id,
  );
  const [capacity, cb] = await derive(
    2,
    Buffer.from("backstop_cap"),
    raw(margin),
    market,
  );
  const [position, ib] = await derive(
    3,
    Buffer.from("iso"),
    raw(margin),
    market,
    zeroShard,
  );
  const [record, eb] = await derive(4, Buffer.from("exec"), raw(position));
  const [exposure, bb] = await derive(
    5,
    Buffer.from("exposure_cap"),
    market,
    zeroShard,
  );
  const [domain, db] = await derive(7, Buffer.from("domain"), did);
  const [residual, rb] = await derive(
    6,
    Buffer.from("trader_residual"),
    raw(domain),
    raw(owner.address),
    zeroShard,
  );
  const [ledger, lb] = await derive(8, Buffer.from("cash"), did, zeroShard);
  const addresses = [
    owner.address,
    margin,
    capacity,
    position,
    record,
    exposure,
    residual,
    domain,
    ledger,
  ];
  const root = Buffer.alloc(1698);
  Buffer.from(
    c.getMarginEncoder().encode({
      version: 7,
      bump: mb,
      domain,
      owner: owner.address,
      id: 371,
      mode: 0,
      kind: 2,
      homeShard: o.shard ?? 0,
      closed: 0,
      cash: o.cash ?? 700n,
      reserved: 21n,
      children: o.children ?? 1,
      sequence: 4n,
      delegate: key(18),
      delegateExpiry: 42n,
      delegateFlags: 0,
      slots: [],
      liquidationSession: 0n,
    }),
  ).copy(root);
  root.writeUInt32LE(o.slots ?? 0, 150);
  const fraction = o.fraction ?? 0n,
    units = o.units ?? 0n;
  const records = [
    Buffer.alloc(0),
    root,
    Buffer.from(
      c.getBackstopCapacityEncoder().encode({
        version: 7,
        bump: cb,
        margin,
        position,
        market: 691,
        maxAbsBase: 49n,
        reservedBase: o.reserved ?? 0n,
        stressAtoms: 88n,
        cooldownSeconds: 20n,
        exitAfter: o.exit ?? 55n,
        active: 1,
        sequence: 7n,
      }),
    ),
    Buffer.from(
      c.getIsolatedEncoder().encode({
        version: 7,
        bump: ib,
        margin,
        subId: 0,
        closed: 0,
        cash: o.amount ?? 45n,
        core: {
          market: 691,
          q: o.lots ?? 0n,
          basis: o.basis ?? 0n,
          checkpoint: o.checkpoint ?? 0n,
          trading: o.trading ?? 0n,
          funding: o.funding ?? 0n,
          generation: 8n,
          reservations: o.reservations ?? 0n,
          openOrders: o.orders ?? 0,
        },
        fundedRemainder: fraction,
      }),
    ),
    Buffer.from(
      c.getExecutionRecordEncoder().encode({
        version: 7,
        bump: eb,
        financial: position,
        domain,
        cross: 0,
        market: 691,
        shard: 0,
        indexed: 0,
        side: 0,
        pageId: 0n,
        offset: 0,
        incarnation: 0n,
        cohortGeneration: 0n,
        sequence: 7n,
        orderNonce: 4n,
      }),
    ),
    Buffer.from(
      c.getExposureBudgetEncoder().encode({
        version: 7,
        bump: bb,
        market: key(17),
        maximum: 100n,
        makerStressBps: 100,
        riskRevision: 12n,
        assigned: o.assigned ?? 65n,
        sequence: 11n,
      }),
    ),
    Buffer.from(
      c.getTraderResidualBalanceEncoder().encode({
        version: 7,
        bump: rb,
        domain,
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
        bump: lb,
        domain,
        shard: 0,
        activeAtoms: o.active ?? 1000n,
        feeAtoms: 2n,
        settlementAtoms: o.pool ?? 7n,
        sequence: 3n,
      }),
    ),
  ];
  if (o.flip) records[o.flip[0]][o.flip[1]] ^= 1;
  if (o.counter)
    records[o.counter[0]].writeBigUInt64LE(unsignedMax, o.counter[1]);
  function witness(...parts: Buffer[]): Witness[] {
    const addr = createHash("sha256")
      .update(
        Buffer.concat([
          ...parts,
          Buffer.from(bytes(program)),
          Buffer.from("ProgramDerivedAddress"),
        ]),
      )
      .digest();
    if (!isOffCurveAddress(getAddressDecoder().decode(addr))) return [];
    return [
      { seeds: parts.map((p) => Array.from(p)), address: Array.from(addr) },
    ];
  }
  const part = (i: number, start: number, length: number) =>
    records[i].subarray(start, start + length);
  pdas.push(
    ...witness(
      Buffer.from("margin"),
      raw(owner.address),
      part(1, 74, 4),
      part(1, 9, 1),
    ),
    ...witness(
      Buffer.from("backstop_cap"),
      raw(margin),
      part(2, 74, 4),
      part(2, 9, 1),
    ),
    ...witness(
      Buffer.from("iso"),
      raw(margin),
      part(2, 74, 4),
      zeroShard,
      part(3, 9, 1),
    ),
    ...witness(Buffer.from("exec"), raw(position), part(4, 9, 1)),
    ...witness(
      Buffer.from("exposure_cap"),
      part(2, 74, 4),
      zeroShard,
      part(5, 9, 1),
    ),
  );
  if (o.width) {
    const [i, n] = o.width;
    const adjusted = Buffer.alloc(n, 0x7b);
    records[i].copy(adjusted);
    records[i] = adjusted;
  }
  const base = c.getReleaseBackstopInstruction({
    owner,
    margin,
    capacity,
    position,
    record,
    budget: exposure,
  });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  const tail =
    o.extra ??
    (fraction === 0n ? [] : fraction + units < scale ? [6] : [6, 7, 8]);
  for (const i of tail)
    accounts.push({
      address: addresses[i],
      role: i === 7 && !o.writableDomain ? 0 : 1,
    });
  if (o.unsigned) accounts[0] = { address: owner.address, role: 0 };
  if (o.readonly) {
    const slot = accounts.findIndex(
      (x) => x.address === addresses[o.readonly!],
    );
    accounts[slot] = { address: addresses[o.readonly], role: 0 };
  }
  if (o.duplicate) {
    const [i, j] = o.duplicate;
    accounts[i] = { address: accounts[j].address, role: accounts[i].role };
  }
  const ix: Instruction = {
    programAddress: program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([
      Buffer.from(base.data),
      Buffer.alloc(o.suffix ?? 0, 0x31),
    ]).subarray(0, o.prefix),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    const clock = svm.getClock();
    clock.unixTimestamp = o.now ?? 55n;
    clock.slot = 123456n;
    svm.setClock(clock);
    fundLocalWallet(svm, payer.address, lamports(1_000_000_000n));
    fundLocalWallet(svm, owner.address, lamports(2_000_000n));
    for (let i = 1; i < records.length; ++i) {
      const data = records[i],
        space = BigInt(data.length);
      svm.setAccount({
        address: addresses[i],
        programAddress: o.wrongOwner === i ? key(71) : program,
        executable: false,
        data,
        space,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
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

const carry = { fraction: 9n, units: scale - 1n };
await test("at-deadline");
await test("empty", { amount: 0n });
await test("later", { now: 56n });
await test("suffix", { suffix: 11 });
await test("unsigned", { unsigned: true });
await test("zero-residual", { fraction: 1n });
await test("last-residual", { fraction: scale - 1n });
await test("carry", carry);
await test("only-carry", { ...carry, amount: 0n });
await test("exact-carry", { fraction: 1n, units: scale - 1n });
await test("full-fraction", {
  fraction: unsignedMax,
  units: scale - 1n,
  pool: 20_000_000n,
});
await test("no-pool", { ...carry, pool: 0n });
await test("ledger-full", { ...carry, active: limit });
await test("root-full", { ...carry, cash: limit });
await test("root-limit", { ...carry, cash: limit - 46n });
await test("late-limit", { ...carry, cash: limit - 45n });
await test("amount-over", { amount: limit + 1n });
await test("carry-width", { ...carry, units: scale });
await test("carry-high", { ...carry, units: 1n << 64n });
await test("allocation", { assigned: 48n });
await test("return-all", { assigned: 49n });
await test("children", { children: 0 });
await test("shard", { shard: 1 });
await test("shard-fraction", { ...carry, shard: 1 });
await test("base-held", { reserved: 1n });
await test("cash-held", { reservations: 1n });
await test("base-over", { reserved: 100_000_001n });
await test("cash-over", { reservations: limit + 1n });
await test("orders-only", { orders: 1 });
await test("orders-fraction", { ...carry, orders: 1 });
await test("open-long", { lots: 1n, basis: 1_000_000n });
await test("open-short", { lots: -1n, basis: -1_000_000n });
await test("basis", { basis: 1n });
await test("checkpoint", { checkpoint: -1n });
await test("trade-claim", { trading: 1n });
await test("funding-claim", { funding: 1n });
await test("trade-debt", { trading: -1n });
await test("funding-debt", { funding: -1n });
await test("trade-over", { trading: 10n ** 32n + 1n });
await test("market-domain-writable", { ...carry, writableDomain: true });
for (const now of [-signedMax - 1n, -1n, 0n, 54n, signedMax])
  await test("now-" + now, { now });
for (const exit of [-signedMax - 1n, -1n, 0n, 1n, signedMax])
  await test("exit-" + exit, { exit });
for (const count of [0, 1, 2, 3, 4, 5]) await test("short-" + count, { count });
for (const prefix of [0, 1, 7]) await test("prefix-" + prefix, { prefix });
for (let i = 0; i < 6; ++i) await test("alias-" + i, { extra: [i] });
for (const extra of [
  [6, 7, 8],
  [6, 8, 7],
  [7, 6, 8],
  [7, 8, 6],
  [8, 7, 6],
  [8, 6, 7],
  [],
  [6],
  [6, 7],
  [6, 8],
  [7, 8],
  [6, 6],
  [6, 7, 8, 6],
])
  await test("witness-" + extra.join("-"), { ...carry, extra });
for (const i of [1, 2, 3, 5, 6, 8])
  await test("readonly-" + i, { ...carry, readonly: i });
for (const i of [1, 2, 3, 4, 5, 6, 7, 8]) {
  await test("owner-" + i, { ...carry, wrongOwner: i });
  await test("pda-" + i, { ...carry, wrongKey: i });
  if (i <= 5)
    for (let j = 0; j < i; ++j)
      await test("repeat-" + i + "-" + j, { duplicate: [i, j] });
}
for (const [i, offsets] of [
  [1, [0, 8, 9, 42, 74, 78, 79, 82]],
  [2, [0, 8, 9, 10, 42, 74, 118]],
  [3, [0, 8, 9, 10, 42, 44, 53]],
  [4, [0, 8, 9, 10, 42, 74, 75, 81]],
  [5, [0, 8, 9, 10]],
  [6, [0, 8, 10, 42, 74]],
  [7, [0, 8]],
  [8, [0, 8, 10, 42]],
] as const)
  for (const j of offsets)
    await test("field-" + i + "-" + j, { ...carry, flip: [i, j] });
for (const [i, j] of [
  [1, 101],
  [2, 119],
  [3, 129],
  [5, 68],
  [6, 92],
  [8, 68],
])
  await test("counter-" + i, { ...carry, counter: [i, j] });
for (const [i, n] of [
  [1, 162],
  [2, 127],
  [3, 157],
  [4, 124],
  [5, 76],
  [6, 100],
  [7, 82],
  [8, 76],
])
  for (const j of [7, n - 1, n, n + 1])
    await test("size-" + i + "-" + j, { ...carry, width: [i, j] });
await test("slots-16", { slots: 16 });
await test("slots-17-short", { slots: 17 });
await test("slots-17", { ...carry, slots: 17, width: [1, 1794] });

await test("late-allocation", { ...carry, assigned: 48n });
await test("late-child", { ...carry, children: 0 });
await test("zero-principal-root-max", { amount: 0n, cash: limit });
await test("zero-principal-residual", { amount: 0n, fraction: 1n });
await test("oversubscribed", { ...carry, active: limit - 8n });
await test("exact-ledger", { ...carry, active: limit - 9n });
await test("unsettled-pair", { funding: 1n, trading: -1n });
await test("floating", { lots: -7n, basis: -7n * 10n ** 21n, checkpoint: 7n });
await test("invalid-basis", { lots: -7n, basis: 7n * 10n ** 21n });
await test("counter-budget-no-remainder", { counter: [5, 68] });
await test("counter-capacity-no-remainder", { counter: [2, 119] });
await test("counter-unused-ledger", { counter: [8, 68] });
await test("counter-unused-residual", { counter: [6, 92] });
await test("max-lots", { reserved: 100_000_000n });
await test("full-reserved", { reservations: limit });
await test("mature-max", { exit: signedMax, now: signedMax });
