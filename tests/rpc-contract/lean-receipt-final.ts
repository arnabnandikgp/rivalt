/** Same signed collective receipt finalization, canonical SPL Token and two clearing banks. */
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
import {
  getTokenEncoder,
  getMintEncoder,
  TOKEN_PROGRAM_ADDRESS as token,
} from "@solana-program/token";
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
  join(process.argv[3], "ReceiptFinal.so"),
  "onchain-lean/audit/receipt_final.sha256",
  "ReceiptFinal",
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
    assert(calls.length <= 1, label);
    assert(failed ? !events.length : events.length === 1, label);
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
  pool?: bigint;
  refund?: bigint;
  funded?: bigint;
  source?: bigint;
  vault?: bigint;
  limit?: bigint;
  gross?: bigint;
  period?: bigint;
  drawn?: bigint;
  refunded?: bigint;
  written?: bigint;
  exhausted?: number;
  frozen?: number;
  decimals?: number;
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
  const [insuranceAuthority, ab] = await derive("ins_auth", mid);
  const [insuranceVault, vb] = await derive("ins_vault", mid, seed(mint));
  const [insurance, ib] = await derive("ins", mid);
  const [ledger, cb] = await derive("cash", did, shard);
  const [vaultAuthority, hb] = await derive("vault_auth", did, shard);
  const [vault, wb] = await derive("vault", did, shard, seed(mint));
  const [settlement, tb] = await derive("settle", mid, shard);
  const [journal, jb] = await derive("ins_journal", seed(domain), mid, shard);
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
  const base = c.getFinalizeReceiptInstruction({
    domain,
    market,
    insurance,
    mint,
    insuranceAuthority,
    insuranceVault,
    ledger,
    vaultAuthority,
    vault,
    settlement,
    journal,
    receipt,
    progress,
  });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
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
      const i = base.accounts.findIndex((a) => a.address === address);
      const data = Buffer.alloc(o.size?.[0] === i ? o.size[1] : size);
      Buffer.from(raw).copy(data);
      if (o.version === i) data[8] = 6;
      if (o.tweak?.[0] === i) data[o.tweak[1]] ^= 1;
      const space = BigInt(data.length);
      svm.setAccount({
        address,
        programAddress:
          o.wrongOwner === i
            ? key(51)
            : [3, 5, 8].includes(i)
              ? token
              : program,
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
        vault,
        vaultBump: wb,
        signerBump: hb,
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
      insurance,
      c.getMarketInsuranceEncoder().encode({
        version,
        bump: ib,
        market,
        vault: insuranceVault,
        vaultBump: vb,
        signerBump: ab,
        funded: o.funded ?? 99n,
        sequence: seq(2),
      }),
    );
    put(
      mint,
      getMintEncoder().encode({
        mintAuthority: null,
        supply: 10_000n,
        decimals: o.decimals ?? 6,
        isInitialized: true,
        freezeAuthority: null,
      }),
    );
    for (const i of [5, 8])
      put(
        i === 5 ? insuranceVault : vault,
        getTokenEncoder().encode({
          mint,
          owner: i === 5 ? insuranceAuthority : vaultAuthority,
          amount: i === 5 ? (o.source ?? 120n) : (o.vault ?? 300n),
          delegate: null,
          state: o.frozen === i ? 2 : 1,
          isNative: null,
          delegatedAmount: 0n,
          closeAuthority: null,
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
        sequence: seq(6),
      }),
    );
    put(
      settlement,
      c.getSettlementShardEncoder().encode({
        version,
        bump: tb,
        domain,
        market: id,
        shard: 0,
        poolSubatoms: o.pool ?? 17n * U + 5n,
        dustSubatoms: 79n,
        sequence: seq(9),
      }),
    );
    put(
      journal,
      c.getInsuranceJournalEncoder().encode({
        version,
        bump: jb,
        domain,
        market,
        insurance,
        shard: 0,
        limitAtoms: o.limit ?? 500n,
        fundingEpoch: o.period ?? 2n,
        grossDrawn: o.gross ?? 27n,
        refundUnits: o.refund ?? U - 1n,
        drawnTotal: o.drawn ?? 30n,
        refundedTotal: o.refunded ?? 3n,
        writtenOffUnits: o.written ?? 81n * U + 2n,
        sequence: seq(10),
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
    const debt = o.debt ?? (exact ? deficit : positive(-equity) + U - 1n);
    const paid = o.paid ?? debt + equity;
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
        remaining: o.remaining ?? 0,
        signedRemaining: o.signed ?? equity - paid + debt,
        paidUnits: paid,
        writtenOffUnits: debt,
        finalized: o.finalized ?? false,
        sequence: seq(13),
      }),
    );
    return svm;
  }
  await compare(label, ix, bank, pdas);
}
const cap = 10n ** 15n,
  hi = (1n << 128n) - 1n;
const cases: Record<string, Options> = {
  mixed: {},
  noPrior: { refund: 0n },
  exactDebt: { index: 4n * U },
  exactCredit: { index: 0n },
  single: { q: 1n, members: 1, paid: 0n, debt: 0n },
  short: { q: -2n },
  shortLoss: { q: -2n, index: 0n },
  shortGain: { q: -2n, index: 4n * U },
  shortEdge: { q: -2n, index: 3n * U },
  negativeTick: { tick: -3n, index: 110n * U },
  historic: { period: 13n, gross: 500n },
  smallLoss: { index: 4n * U, memberW: 192n * U + 1n, refund: 0n },
  smallCarry: { index: 4n * U, memberW: 192n * U + 1n, refund: 1n },
  depleted: { debt: 4n * U },
  overDebt: { debt: 4n * U + 1n },
  signedDebt: { debt: -1n },
  signedPayout: { paid: -1n },
  missing: { remaining: 1 },
  outstanding: { signed: 1n },
  incomplete: { remaining: 1, signed: -1n },
  mismatch: { paid: 1n },
  finalized: { finalized: true },
  stale: { cellGen: 0n },
  empty: { members: 0 },
  many: { members: 3 },
  badPrice: { price: 100n * U + 1n },
  outside: { memberW: 192n * U - 1n },
  notBreached: { tick: 23n },
  badWidth: { width: 0n },
  wrongDraw: { draw: 3n },
  badDeficit: { deficit: 3n * U },
  badClaim: { claim: 5n * U },
  badReserve: { reserve: 3n * U },
  badEquity: { equity: 1n },
  cashCap: { cash: (cap + 1n) * U },
  noPool: { before: 0n, cash: 0n },
  poolCap: { before: cap * U },
  negativeBefore: { before: -1n },
  excessCarry: { refund: U },
  badPrior: { refund: hi },
  limitHit: { funded: cap },
  highAmount: { source: max - 4n },
  overflowToken: { source: max },
  noFunds: { vault: 0n },
  missingSettlement: { settled: 3n },
  debitLast: { settled: 4n },
  maxBudget: { gross: max, limit: max },
  noInsurance: {
    index: 0n,
    decimals: 5,
    exhausted: 2,
    funded: max,
    source: 0n,
  },
  lowPhysical: { source: 0n },
  excessVault: { vault: max },
  highPool: { pool: cap * U - 4n * U },
  maxPool: { pool: cap * U },
  invalidPool: { pool: hi },
  highRefund: { refunded: hi - 4n },
  badRefund: { refunded: hi },
  fullWrite: { written: hi - U + 1n },
  badWrite: { written: hi },
  fullDrawn: { drawn: hi },
  badLimit: { active: cap, vault: max },
  decimal: { decimals: 5 },
  frozen5: { frozen: 5 },
  frozen8: { frozen: 8 },
  noCall: { index: 4n * U, decimals: 5, frozen: 5 },
  positive: { index: 0n, exhausted: 10 },
  earlySequence: { exhausted: 2 },
  high: {
    width: 4n * U * 10000000n,
    price: 100n * U * 10000000n,
    index: 2n * U * 10000000n,
    paid: 1n,
    debt: 1n,
    settled: 50000000n,
    vault: 50000400n,
    cash: 50000000n * U,
    before: 0n,
  },
  trailing: { suffix: 22 },
  extra: { extra: 1 },
};
for (const [label, o] of Object.entries(cases)) await check(label, o);
for (let i = 0; i < 14; i++) {
  await check("count-" + i, { count: i });
  for (let j = 0; j < i; j++)
    await check("repeat-" + i + "-" + j, { alias: [j, i] });
}
for (let i = 0; i < 8; i++) await check("prefix-" + i, { prefix: i });
for (const i of [2, 5, 6, 8, 9, 10, 13])
  await check("readonly-" + i, { ro: i });
for (const i of [2, 6, 9, 10, 13])
  await check("sequence-" + i, { exhausted: i });
for (const [i, n] of [
  [0, 82],
  [1, 83],
  [2, 92],
  [6, 76],
  [9, 88],
  [10, 204],
  [12, 370],
  [13, 103],
]) {
  await check("version-" + i, { version: i });
  await check("owner-" + i, { wrongOwner: i });
  await check("tag-" + i, { tweak: [i, 0] });
  await check("bump-" + i, { tweak: [i, 9] });
  await check("short-" + i, { size: [i, n - 1] });
  await check("extension-" + i, { size: [i, n + 25] });
}
for (const [i, offset] of [
  [0, 12],
  [0, 44],
  [0, 76],
  [0, 77],
  [1, 10],
  [2, 10],
  [2, 42],
  [2, 74],
  [2, 75],
  [6, 10],
  [6, 42],
  [9, 10],
  [9, 42],
  [9, 46],
  [10, 10],
  [10, 42],
  [10, 74],
  [10, 106],
  [12, 10],
  [12, 42],
  [12, 46],
  [12, 89],
  [12, 90],
  [12, 98],
  [13, 10],
]) {
  await check("field-" + i + "-" + offset, { tweak: [i, offset] });
}
for (const k of [0n, 1n, U - 1n, U, U + 1n, 2n * U - 1n, 4n * U - 1n, 4n * U]) {
  for (const v of [0n, 1n, U - 1n])
    await check("carry-" + k + "-" + v, { debt: k, refund: v });
}
