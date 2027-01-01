/** Same signed flat-default settlement, canonical SPL Token and two clearing banks. */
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
  join(process.argv[3], "FlatDefault.so"),
  "onchain-lean/audit/flat_default.sha256",
  "FlatDefault",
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
    assert(calls.length <= 2, label);
    assert(
      failed ? !events.length : events.length === 1 && calls.length >= 1,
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
  trading?: bigint;
  funding?: bigint;
  q?: bigint;
  basis?: bigint;
  checkpoint?: bigint;
  cash?: bigint;
  fraction?: bigint;
  reservations?: bigint;
  openOrders?: number;
  status?: number;
  epoch?: bigint;
  height?: bigint;
  period?: bigint;
  statusRisk?: number;
  revision?: bigint;
  original?: bigint;
  price?: bigint;
  index?: bigint;
  slots?: bigint;
  age?: bigint;
  expiredFunding?: boolean;
  different?: boolean;
  indexed?: number;
  incarnation?: bigint;
  cohort?: bigint;
  generation?: bigint;
  record?: bigint;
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
  funded?: bigint;
  source?: bigint;
  vault?: bigint;
  active?: bigint;
  fees?: bigint;
  settled?: bigint;
  pool?: bigint;
  refund?: bigint;
  limit?: bigint;
  gross?: bigint;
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
  const [marketState, sb] = await derive("mstate", mid);
  const [risk, rb] = await derive("risk_snap", did, mid);
  const [layout, lb] = await derive("risk_layout", mid);
  const [margin, gb] = await derive("margin", seed(key(19)), u32(371));
  const [position, ob] = await derive("iso", seed(margin), mid, shard);
  const [record, eb] = await derive("exec", seed(position));

  const epoch = o.epoch ?? 8n;
  const [evidence, xb] = await derive(
    "default_case",
    seed(domain),
    mid,
    u64(epoch),
  );
  const [insuranceAuthority, ab] = await derive("ins_auth", mid);
  const [insuranceVault, vb] = await derive("ins_vault", mid, seed(mint));
  const [insurance, ib] = await derive("ins", mid);
  const [ledger, cb] = await derive("cash", did, shard);
  const [vaultAuthority, hb] = await derive("vault_auth", did, shard);
  const [vault, wb] = await derive("vault", did, shard, seed(mint));
  const [settlement, tb] = await derive("settle", mid, shard);
  const [journal, jb] = await derive("ins_journal", seed(domain), mid, shard);
  const seq = (i: number) => (o.exhausted === i ? max : BigInt(i + 3));
  const base = c.getInsureFlatDefaultInstruction({
    domain,
    market,
    marketState,
    risk,
    margin,
    position,
    layout,
    record,
    insurance,
    mint,
    insuranceAuthority,
    insuranceVault,
    ledger,
    vaultAuthority,
    vault,
    settlement,
    journal,
    evidence,
    epoch,
    generation: o.generation ?? 7n,
    recordSequence: o.record ?? seq(7),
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
            : [9, 11, 14].includes(i)
              ? token
              : program,
        executable: false,
        data,
        space,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
    const core = {
      market: id,
      q: o.q ?? 0n,
      basis: o.basis ?? 0n,
      checkpoint: o.checkpoint ?? 0n,
      trading: o.trading ?? -4n * U + 1n,
      funding: o.funding ?? 0n,
      generation: 7n,
      reservations: o.reservations ?? 0n,
      openOrders: o.openOrders ?? 0,
    };
    const cash = o.cash ?? 0n,
      fraction = o.fraction ?? 0n;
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
        configRevision: 5n,
        ...rates,
        fundingIndex: o.index ?? 0n,
        fundingEpoch: o.height ?? 2n,
        nextFundingTime: o.expiredFunding ? now : now + 3600n,
        settlementStatus: o.statusRisk ?? 1,
        riskPolicyVersion: o.revision ?? 2n,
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
        tickWidth: 1000000n,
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
        sequence: seq(4),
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
        indexed: o.indexed ?? 0,
        side: 0,
        pageId: 1n,
        offset: 7,
        incarnation: o.incarnation ?? 0n,
        cohortGeneration: o.cohort ?? 0n,
        sequence: seq(7),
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
        policyRevision: o.original ?? 2n,
        position: o.different ? key(97) : position,
        generation: 4n,
        recordSequence: 3n,
        sourceSequence: 2n,
        fundingEpoch: 1n,
        observedSlot: now - 1n,
        price: 100000000n,
        fundingIndex: 0n,
        q: 1n,
        cash: 100n,
        deficit: 20n * U,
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
        sequence: seq(8),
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
    for (const i of [11, 14])
      put(
        i === 11 ? insuranceVault : vault,
        getTokenEncoder().encode({
          mint,
          owner: i === 11 ? insuranceAuthority : vaultAuthority,
          amount: i === 11 ? (o.source ?? 120n) : (o.vault ?? 300n),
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
        sequence: seq(12),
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
        sequence: seq(15),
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
        sequence: seq(16),
      }),
    );
    return svm;
  }
  await compare(label, ix, bank, pdas);
}
const cap = 10n ** 15n,
  hi = (1n << 128n) - 1n;
const cases: Record<string, Options> = {
  refund: {},
  exact: { trading: -4n * U },
  noRefund: { refund: 0n },
  carry: { trading: -1n, refund: 2n },
  zeroNet: { trading: -1n, refund: 1n },
  different: { different: true },
  trailing: { suffix: 39 },
  staged: { indexed: 2 },
  pendingOrders: { openOrders: 3 },
  paused: { status: 4 },
  recovery: { statusRisk: 2, revision: 3n },
  rollover: { period: 1n, limit: 4n, gross: 4n },
  boundary: { slots: 4000n, age: 600n },
  exhaustedGross: { limit: 31n },
  fullyFunded: { funded: 4n, source: 4n },
  high: { trading: -(1n << 64n), funded: cap, source: cap, limit: cap },
  large: {
    trading: -cap * U,
    funded: cap,
    source: cap,
    limit: cap,
    gross: 0n,
    vault: 0n,
    active: 0n,
    fees: 0n,
    settled: 0n,
    pool: 0n,
    refund: 0n,
  },
  signed: { trading: 10n ** 32n - 1n, funding: -(10n ** 32n) },
  overflow: { trading: -(10n ** 32n) - 1n },
  highDrawn: { drawn: hi - 4n, refunded: hi - 1n, written: hi - 4n * U + 1n },
  badDrawn: { drawn: hi - 3n },
  badRefunded: { refunded: hi },
  badWritten: { written: hi - 4n * U + 2n },
  late: { vault: cap, active: cap - 91n },
  tooHigh: { trading: -cap * U - 1n },
  tooMuch: { funded: cap + 1n, source: cap + 1n },
  regressed: { period: 3n },
  invalidRollover: { period: 1n, limit: 4n, gross: 5n },
  malformedLimit: { limit: cap + 1n },
  tooLow: { limit: 30n },
  shortFunded: { funded: 3n },
  shortSource: { source: 98n },
  shortVault: { vault: 190n },
  prior: { refund: U },
  tooWide: { pool: hi },
  tooWideRefund: { refund: hi },
  capPool: { pool: 300n * U, refund: 0n },
  overPool: { pool: 300n * U, refund: 1n },
  reserveCap: { pool: (cap - 3n) * U, refund: 0n, vault: cap },
  overVault: { vault: max - 3n },
  cash: { cash: 1n },
  invalidCash: { cash: cap, fraction: 1n },
  rem: { fraction: 1n },
  badRem: { fraction: U },
  position: { q: 1n },
  basis: { basis: 1n },
  checkpoint: { checkpoint: 1n },
  reserves: { reservations: 1n },
  zero: { trading: 0n },
  positive: { trading: 1n },
  unrestricted: { statusRisk: 0 },
  wrongRevision: { revision: 3n },
  incrementOverflow: { statusRisk: 2, revision: 0n, original: max },
  old: { age: 601n },
  future: { age: -1n },
  oldSlot: { slots: 4001n },
  futureSlot: { slots: -1n },
  expired: { expiredFunding: true },
  epoch: { epoch: 0n },
  notLive: { status: 1 },
  generation: { generation: 8n },
  record: { record: 6n },
  indexed: { indexed: 1 },
  staleStaged: { indexed: 2, cohort: 1n },
  inactive: { indexed: 2, incarnation: 1n },
  price: { price: 0n },
  index: { index: 10n ** 21n + 1n },
  decimals: { decimals: 5 },
  frozen11: { frozen: 11 },
  frozen14: { frozen: 14 },
  extra: { extra: 1 },
};
for (const [name, opts] of Object.entries(cases)) await check(name, opts);
for (const k of [22n, 44n, 64n, 86n, 89n])
  for (const diff of [-1n, 0n, 1n]) {
    const face = (1n << k) + diff;
    for (const residue of [0n, (face % U) - 1n, face % U])
      await check("limb-" + k + "-" + diff + "-" + residue, {
        trading: -face,
        refund: residue,
        source: cap,
        funded: cap,
        limit: cap,
      });
  }
for (let i = 0; i < 19; i++) await check("count-" + i, { count: i });
for (let i = 0; i < 32; i++) await check("prefix-" + i, { prefix: i });
for (const i of [4, 5, 7, 8, 11, 12, 14, 15, 16]) {
  await check("ro-" + i, { ro: i });
  if (i !== 5 && i !== 11 && i !== 14)
    await check("exhausted-" + i, { exhausted: i });
}
for (const i of [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 14, 15, 16, 17]) {
  await check("owner-" + i, { wrongOwner: i });
  await check("short-" + i, { size: [i, 6] });
  if (![9, 11, 14].includes(i)) {
    await check("version-" + i, { version: i });
    await check("tag-" + i, { tweak: [i, 0] });
    await check("bump-" + i, { tweak: [i, 9] });
  }
}
for (const [i, j] of [
  [0, 12],
  [0, 44],
  [0, 76],
  [0, 77],
  [1, 10],
  [2, 10],
  [3, 11],
  [3, 43],
  [3, 75],
  [3, 169],
  [3, 222],
  [4, 10],
  [4, 78],
  [4, 80],
  [4, 82],
  [5, 10],
  [5, 53],
  [5, 44],
  [6, 10],
  [6, 42],
  [7, 42],
  [7, 10],
  [7, 74],
  [7, 75],
  [7, 79],
  [8, 10],
  [8, 42],
  [8, 74],
  [8, 75],
  [11, 0],
  [11, 32],
  [11, 108],
  [12, 10],
  [12, 42],
  [14, 0],
  [14, 32],
  [14, 108],
  [15, 10],
  [15, 42],
  [15, 46],
  [16, 10],
  [16, 42],
  [16, 74],
  [16, 106],
  [17, 10],
  [17, 42],
  [17, 46],
])
  await check("field-" + i + "-" + j, { tweak: [i, j] });
for (let i = 1; i < 19; i++)
  for (let j = 0; j < i; j++)
    await check("repeat-" + i + "-" + j, { alias: [j, i] });
