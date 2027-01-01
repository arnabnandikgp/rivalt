/** Replay the same signed cohort member settlement on both local clearing banks. */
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
const payer = await Keypair.fromSeed(new Uint8Array(32).fill(153));
const zero = key(0);
const lean = artifact(
  join(process.argv[3], "ReceiptMaterial.so"),
  "onchain-lean/audit/receipt_material.sha256",
  "ReceiptMaterial",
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
    [],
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
    assert(!calls.length, label);
    assert(failed ? !events.length : events.length === 2, label);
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
      slot: String(a.getClock().slot),
      now: String(a.getClock().unixTimestamp),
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
  q?: bigint;
  width?: bigint;
  price?: bigint;
  index?: bigint;
  memberW?: bigint;
  paid?: bigint;
  debt?: bigint;
  signed?: bigint;
  remaining?: number;
  finalized?: boolean;
  exhausted?: number;
  cash?: bigint;
  before?: bigint;
  cellGen?: bigint;
  members?: number;
  tick?: bigint;
  draw?: bigint;
  claim?: bigint;
  reserve?: bigint;
  deficit?: bigint;
  equity?: bigint;
  version?: number;
  wrongOwner?: number;
  tweak?: [number, number];
  size?: [number, number];
  ro?: number;
  count?: number;
  alias?: [number, number];
  prefix?: number;
  suffix?: number;
  extra?: number;
  active?: bigint;
  fees?: bigint;
  settled?: bigint;
  kind?: number;
  ownerCash?: bigint;
  lots?: bigint;
  basis?: bigint;
  checkpoint?: bigint;
  trading?: bigint;
  funding?: bigint;
  funded?: bigint;
  fraction?: bigint;
  rollover?: bigint;
  reserved?: bigint;
  openOrders?: number;
  witness?: boolean;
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
  const [ledger, cb] = await derive("cash", did, shard);
  const [margin, gb] = await derive("margin", seed(key(19)), u32(371));
  const [position, ob] = await derive("iso", seed(margin), mid, shard);
  const [record, eb] = await derive("exec", seed(position));
  const [residual, ab] = await derive(
    "trader_residual",
    seed(domain),
    seed(key(19)),
    shard,
  );
  const seq = (i: number) => (o.exhausted === i ? max : BigInt(i + 3));

  const tick = o.tick ?? 24n;
  const pageId = tick >> 6n;
  const offset = Number(tick & 63n);
  const q = o.q ?? 2n;
  const sourcePage = key(137);
  const generation = 19n,
    incarnation = 1n;
  const [receipt, rb] = await derive(
    "receipt",
    seed(domain),
    seed(sourcePage),
    Buffer.from([offset]),
    u64(incarnation),
    u64(generation),
  );
  const [progress, pb] = await derive("receipt_settle", seed(receipt));
  const base = c.getMaterializeReceiptInstruction({
    domain,
    market,
    margin,
    position,
    record,
    ledger,
    receipt,
    progress,
  });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  const kind = o.kind ?? 0;
  if (o.witness ?? kind === 0) accounts.push({ address: residual, role: 1 });
  if (o.ro !== undefined) accounts[o.ro] = { ...accounts[o.ro], role: 0 };
  if (o.alias) {
    const [i, j] = o.alias;
    accounts[j] = { ...accounts[j], address: accounts[i].address };
  }
  for (let i = 0; i < (o.extra ?? 0); i++)
    accounts.push({ address: key(72 + i), role: 0 });
  const ix: Instruction = {
    programAddress: program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([
      Buffer.from(base.data),
      Buffer.alloc(o.suffix ?? 0, 65),
    ]).subarray(0, o.prefix),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    const clock = svm.getClock();
    clock.unixTimestamp = now;
    clock.slot = now;
    svm.setClock(clock);
    fundLocalWallet(svm, payer.address, lamports(1_000_000_000n));

    function put(address: Address, raw: ReadonlyUint8Array, size = raw.length) {
      const i =
        address === residual
          ? 8
          : base.accounts.findIndex((a) => a.address === address);
      const data = Buffer.alloc(o.size?.[0] === i ? o.size[1] : size);
      Buffer.from(raw).copy(data);
      if (o.version === i) data[8] = 6;
      if (o.tweak?.[0] === i) data[o.tweak[1]] ^= 1;
      const space = BigInt(data.length);
      svm.setAccount({
        address,
        programAddress: o.wrongOwner === i ? key(51) : program,
        executable: false,
        data,
        space,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
    put(
      domain,
      c.getDomainEncoder().encode({
        version,
        bump: db,
        id: 1,
        mint,
        vault: key(173),
        vaultBump: 23,
        signerBump: 251,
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
    const lots = o.lots ?? (q < 0n ? -1n : 1n);
    const core = {
      market: id,
      q: lots,
      basis: o.basis ?? (lots < 0n ? 95n : 99n) * U * lots,
      checkpoint: o.checkpoint ?? 0n,
      trading: o.trading ?? 0n,
      funding: o.funding ?? 0n,
      generation: seq(3),
      reservations: o.reserved ?? 0n,
      openOrders: o.openOrders ?? 0,
    };
    put(
      margin,
      c.getMarginEncoder().encode({
        version,
        bump: gb,
        domain,
        owner: key(19),
        id: 371,
        mode: 0,
        kind,
        homeShard: 0,
        closed: 0,
        cash: o.ownerCash ?? 1n,
        reserved: 0n,
        children: 1,
        sequence: seq(2),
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
        cash: o.funded ?? 2n,
        core,
        fundedRemainder: o.fraction ?? 0n,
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
        shard: 1,
        indexed: 1,
        side: q < 0n ? 1 : 0,
        pageId,
        offset,
        incarnation,
        cohortGeneration: generation,
        sequence: seq(4),
        orderNonce: seq(41),
      }),
    );

    put(
      residual,
      c.getTraderResidualBalanceEncoder().encode({
        version,
        bump: ab,
        domain,
        owner: key(19),
        shard: 0,
        units: o.rollover ?? 1n,
        sequence: seq(8),
      }),
    );
    put(
      ledger,
      c.getCashLedgerEncoder().encode({
        version,
        bump: cb,
        domain,
        shard: 0,
        activeAtoms: o.active ?? 100n,
        feeAtoms: o.fees ?? 41n,
        settlementAtoms: o.settled ?? 50n,
        sequence: seq(5),
      }),
    );
    const width = o.width ?? 4n * U;
    const price = o.price ?? 100n * U;
    const fundingIndex = o.index ?? 2n * U;
    const lower = width * tick,
      upper = lower + width;
    const mark = price - fundingIndex;
    const w = o.memberW ?? q * (lower + width / 2n);
    const equity = q * mark - w;
    const [top, bottom] =
      q > 0n
        ? [q * (mark - lower), q * (mark - upper)]
        : [q * (mark - upper), q * (mark - lower)];
    const exact = top <= 0n || bottom >= 0n;
    const positive = (v: bigint) => (v > 0n ? v : 0n);
    const deficit = exact ? positive(-equity) : -bottom;
    const claim = exact
      ? positive(equity)
      : top < equity + deficit
        ? top
        : equity + deficit;
    const draw = (deficit + U - 1n) / U;
    const refund = draw * U - (exact ? deficit : 0n);
    const debt = o.debt ?? 0n,
      paid = o.paid ?? 0n;
    put(
      receipt,
      c.getLiquidationReceiptEncoder().encode({
        version,
        bump: rb,
        domain,
        market: id,
        origin: {
          sourcePage,
          riskShard: 1,
          side: q < 0n ? 1 : 0,
          pageId,
          offset,
          incarnation,
          generation,
        },
        receiver: key(89),
        width,
        price,
        fundingIndex,
        ...rates,
        fundingEpoch: 2n,
        policyRevision: 1n,
        slot: 4991n,
        cell: {
          members: o.members ?? 2,
          generation: o.cellGen ?? generation,
          q,
          w,
          cash: o.cash ?? 4n * U,
        },
        activeAtoms: 4n,
        poolBefore: o.before ?? 30n * U,
        drawAtoms: o.draw ?? draw,
        claimBound: o.claim ?? claim,
        refundBound: o.reserve ?? refund,
        equity: o.equity ?? equity,
        deficitBound: o.deficit ?? deficit,
      }),
    );
    put(
      progress,
      c.getLiquidationSettlementEncoder().encode({
        version,
        bump: pb,
        receipt,
        remaining: o.remaining ?? o.members ?? 2,
        signedRemaining: o.signed ?? equity - paid + debt,
        paidUnits: paid,
        writtenOffUnits: debt,
        finalized: o.finalized ?? false,
        sequence: seq(7),
      }),
    );
    return svm;
  }
  await compare(label, ix, bank, pdas);
}

const cap = 10n ** 15n,
  hi = (1n << 128n) - 1n;
const cases: Record<string, Options> = {
  trader: {},
  maker: { kind: 1 },
  backstop: { kind: 2 },
  crossKind: { kind: 3 },
  traderFraction: { fraction: 1n },
  makerFraction: { kind: 1, fraction: 1n },
  backstopFraction: { kind: 2, fraction: U - 1n },
  loss: { basis: 101n * U },
  tinyLoss: { basis: 100n * U, funding: -1n },
  zero: { basis: 100n * U },
  tinyGain: { basis: 100n * U, funding: 1n },
  carry: { basis: 100n * U, funding: 1n, rollover: U - 1n },
  short: { q: -2n },
  shortLoss: { q: -2n, basis: -97n * U },
  shortZero: { q: -2n, basis: -96n * U },
  shortMaker: { q: -2n, kind: 1, fraction: 11n },
  wrongSide: { lots: -1n },
  wrongShort: { q: -2n, lots: 1n },
  exactDebt: { index: 4n * U },
  exactCredit: { index: 0n },
  shortDebt: { q: -2n, index: 0n },
  shortGain: { q: -2n, index: 4n * U },
  low: { basis: 98n * U },
  belowLow: { basis: 98n * U, funding: 1n },
  atHigh: { basis: 102n * U },
  belowHigh: { basis: 102n * U, funding: 1n },
  shortLow: { q: -2n, basis: -94n * U },
  shortBelowLow: { q: -2n, basis: -94n * U, funding: -1n },
  shortHigh: { q: -2n, basis: -98n * U },
  shortBelowHigh: { q: -2n, basis: -98n * U, funding: -1n },
  negativeTick: { tick: -3n, index: 110n * U, funded: 110n, basis: 99n * U },
  single: { q: 1n, members: 1, memberW: 97n * U },
  last: { remaining: 1, debt: U },
  lastMismatch: { remaining: 1 },
  lastLoss: { remaining: 1, paid: U, basis: 101n * U },
  finalized: { finalized: true },
  settled: { remaining: 0 },
  paidCap: { members: 3, q: 3n, remaining: 2, paid: 6n * U },
  debtCap: { members: 3, q: 3n, remaining: 2, debt: 6n * U, basis: 101n * U },
  tooSoon: { paid: 1n },
  badSigned: { signed: 1n },
  badCell: { cellGen: 0n },
  badWidth: { width: 0n },
  badReserve: { reserve: 1n },
  badDraw: { draw: 1n },
  badPrice: { price: 100n * U + 1n },
  badSnapshot: { index: -4n * U - 1n },
  flat: { lots: 0n },
  reserved: { reserved: 1n },
  openOrderCount: { openOrders: 1 },
  invalidFlat: { lots: 0n, basis: 1n },
  badLots: { lots: 100000001n },
  quantum: { basis: 99n * U + 1n },
  invalidCheckpoint: { lots: 2n, checkpoint: 1n },
  validCheckpoint: { lots: 2n, checkpoint: 2n },
  invalidCoefficient: { trading: 10n ** 32n + 1n },
  cancelled: { trading: 10n ** 32n, funding: -(10n ** 32n) },
  badFraction: { fraction: U },
  cashOver: { funded: cap + 1n },
  highFunded: { funded: cap, fraction: 1n },
  priorCap: { rollover: U },
  priorOverflow: { rollover: hi },
  noResidual: { witness: false },
  wrongResidual: { witness: false, extra: 1 },
  unexpectedResidual: { kind: 1, witness: true },
  extra: { extra: 1 },
  suffix: { suffix: 22 },
  marginLimit: { ownerCash: cap - 1n },
  marginOverflow: { ownerCash: cap },
  keepFull: { kind: 2, ownerCash: cap },
  ledgerLimit: { active: cap - 91n },
  ledgerOverflow: { active: cap - 90n },
  feeSumOverflow: { fees: max },
  debitLast: { settled: 1n },
  noFunds: { settled: 0n },
  lossWithoutFunds: { basis: 101n * U, settled: 0n },
  high: {
    width: 4n * U * 10000000n,
    price: 100n * U * 10000000n,
    index: 2n * U * 10000000n,
    basis: 97n * U * 10000000n,
    funded: 0n,
    settled: 50000000n,
  },
};
for (const [label, o] of Object.entries(cases)) await check(label, o);
for (let i = 0; i < 9; i++) {
  await check("count-" + i, { count: i });
  for (let j = 0; j < i; j++)
    await check("repeat-" + i + "-" + j, { alias: [j, i] });
}
for (let i = 0; i < 8; i++) await check("prefix-" + i, { prefix: i });
for (const i of [2, 3, 4, 5, 7, 8]) await check("readonly-" + i, { ro: i });
for (const i of [2, 3, 4, 5, 7, 8, 41])
  await check("sequence-" + i, { exhausted: i });
for (const [i, n] of [
  [0, 82],
  [1, 83],
  [2, 162],
  [3, 157],
  [4, 124],
  [5, 76],
  [6, 370],
  [7, 103],
  [8, 100],
]) {
  await check("version-" + i, { version: i });
  await check("owner-" + i, { wrongOwner: i });
  await check("tag-" + i, { tweak: [i, 0] });
  await check("bump-" + i, { tweak: [i, 9] });
  await check("short-" + i, { size: [i, n - 1] });
  await check("extension-" + i, { size: [i, n + 25] });
}
for (const [i, offset] of [
  [1, 10],
  [2, 10],
  [2, 42],
  [2, 74],
  [2, 78],
  [2, 80],
  [2, 82],
  [2, 153],
  [3, 10],
  [3, 42],
  [3, 44],
  [3, 53],
  [4, 10],
  [4, 42],
  [4, 74],
  [4, 75],
  [4, 79],
  [4, 81],
  [4, 82],
  [4, 83],
  [4, 91],
  [4, 92],
  [4, 100],
  [5, 10],
  [5, 42],
  [6, 10],
  [6, 42],
  [6, 46],
  [6, 89],
  [6, 90],
  [6, 98],
  [7, 10],
  [7, 94],
  [8, 10],
  [8, 42],
  [8, 74],
]) {
  await check("field-" + i + "-" + offset, { tweak: [i, offset] });
}
for (const k of [0n, 1n, U - 1n, U, U + 1n, 2n * U - 1n, 2n * U]) {
  for (const v of [0n, 1n, U - 1n])
    await check("carry-" + k + "-" + v, {
      basis: 100n * U,
      funding: k,
      rollover: v,
    });
}
