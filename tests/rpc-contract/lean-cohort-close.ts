/** Same signed cohort liquidation with two allocation calls, canonical SPL Token and two clearing banks. */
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
const [payer, owner] = await Promise.all(
  [153, 154].map((n) => Keypair.fromSeed(new Uint8Array(32).fill(n))),
);
const zero = key(0);
const lean = artifact(
  join(process.argv[3], "CohortClose.so"),
  "onchain-lean/audit/cohort_close.sha256",
  "CohortClose",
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
    ix.accounts?.length && ix.accounts[0].role & 2 ? [owner] : [],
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
    assert(calls.length <= 7, label);
    assert(failed ? events.length <= 2 : events.length === 2, label);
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
      rate: Number(
        a.minimumBalanceForRentExemption(1n) -
          a.minimumBalanceForRentExemption(0n),
      ),
      base: Number(a.minimumBalanceForRentExemption(0n)),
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
  receiver?: bigint;
  balance?: bigint;
  fraction?: bigint;
  receiverPrice?: bigint;
  checkpoint?: bigint;
  funding?: bigint;
  trading?: bigint;
  policyRevision?: bigint;
  receiverSequence?: bigint;
  epoch?: bigint;
  pageCash?: bigint;
  generation?: bigint;
  notice?: bigint;
  maxLots?: bigint;
  reservedBase?: bigint;
  stress?: bigint;
  oldGeneration?: bigint;
  sameReceiver?: boolean;
  orders?: boolean;
  reservations?: bigint;
  existing?: number;
  prefund?: [bigint, bigint];
  unsigned?: boolean;
  payer?: bigint;
  status?: number;
  slots?: bigint;
  age?: bigint;
  revision?: bigint;
  expiredFunding?: boolean;
  state?: number;
  badSource?: boolean;
  shards?: number;
  shardId?: number;
  originSide?: number;
  originOffset?: number;
  incarnation?: bigint;
  badPage?: number;
  skipPage?: number;
  reverse?: boolean;
  pageCap?: bigint;
  volume?: bigint;
  corruptedOld?: boolean;
  width?: bigint;
  price?: bigint;
  index?: bigint;
  memberW?: bigint;
  cash?: bigint;
  cellGen?: bigint;
  members?: number;
  tick?: bigint;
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

  const [marketState, sb] = await derive("mstate", mid);
  const [risk, rb] = await derive("risk_snap", did, mid);
  const [layout, lb] = await derive("risk_layout", mid);
  const [margin, gb] = await derive("margin", seed(key(19)), u32(371));
  const [position, ob] = await derive("iso", seed(margin), mid, shard);
  const [record, eb] = await derive("exec", seed(position));
  const [capacity, kb] = await derive("backstop_cap", seed(margin), mid);
  const seq = (i: number) => (o.exhausted === i ? max : BigInt(i + 3));

  const q = o.q ?? 2n,
    tick = o.tick ?? 24n,
    width = o.width ?? 4_000_000n;
  const location = (q: bigint, k: bigint) => ({
    side: Number(q < 0n),
    pageId: k >> 6n,
    offset: Number(k & 63n),
  });
  const home = location(q, tick);
  const generation = o.generation ?? 19n;
  const index = o.index ?? 2n * U;
  const price = o.price ?? 100_000_000n;
  const riskShard = o.shardId ?? 0;
  const pages = new Map<Address, Buffer>();
  type Loc = ReturnType<typeof location>;
  async function page({ side, pageId }: Loc, zone = 0) {
    const [address, bump] = await derive(
      "tick",
      mid,
      Buffer.of(side),
      u16(zone),
      u64(BigInt.asUintN(64, pageId)),
    );
    if (!pages.has(address)) {
      const raw = Buffer.alloc(4393);
      raw.set(
        c.getRiskTickPageEncoder().encode({
          version,
          bump,
          market: id,
          side,
          shard: zone,
          pageId,
          incarnation: 1n,
          occupied: 0n,
        }),
      );
      pages.set(address, raw);
    }
    return address;
  }
  function cell(
    buf: Buffer,
    offset: number,
    count: number,
    gen: bigint,
    qty: bigint,
    w: bigint,
    cash: bigint,
    active: bigint,
  ) {
    const at = 41 + offset * 60;
    if (count)
      buf.writeBigUInt64LE(
        buf.readBigUInt64LE(33) | (1n << BigInt(offset)),
        33,
      );
    buf.writeUInt32LE(count, at);
    buf.writeBigUInt64LE(gen, at + 4);
    for (const [i, n] of [
      [12, qty],
      [28, w],
      [44, cash],
    ] as const) {
      const v = BigInt.asUintN(128, n);
      buf.writeBigUInt64LE(v & max, at + i);
      buf.writeBigUInt64LE(v >> 64n, at + i + 8);
    }
    buf.writeBigUInt64LE(active, 3881 + 8 * offset);
  }
  const source = await page(home, riskShard);
  const whole = o.pageCash ?? 4n;
  cell(
    pages.get(source)!,
    home.offset,
    o.members ?? 2,
    o.cellGen ?? generation,
    q,
    o.memberW ?? q * ((2n * tick + 1n) * width * 500000n),
    o.cash ?? whole * U,
    whole,
  );
  const cash = o.balance ?? 60n,
    fraction = o.fraction ?? 0n;
  const old = o.receiver ?? 0n;
  const core = {
    market: id,
    q: old,
    basis: old * (o.receiverPrice ?? 100n * U),
    checkpoint: o.checkpoint ?? 0n,
    trading: o.trading ?? 0n,
    funding: o.funding ?? 0n,
    generation: seq(17),
    reservations: o.reservations ?? (o.orders ? 1n : 0n),
    openOrders: o.orders ? 1 : 0,
  };
  const w =
    core.basis -
    cash * U -
    fraction -
    core.trading -
    core.funding -
    core.checkpoint;
  const at = (qty: bigint, cost: bigint) => {
    if (!qty || !width || o.orders) return location(0n, 0n);
    const numer = qty < 0n ? -cost : cost,
      den = (qty < 0n ? -qty : qty) * width * 1000000n;
    return location(qty, numer / den - (numer % den < 0n ? 1n : 0n));
  };
  const prior = at(old, w);
  const after = at(old + q, w + q * (price * 1_000_000n - index));
  if (old && !o.orders) {
    const addr = await page(prior),
      buf = pages.get(addr)!;
    if (source !== addr || prior.offset !== home.offset)
      cell(
        buf,
        prior.offset,
        1,
        3n,
        old,
        o.corruptedOld ? w - 1n : w,
        cash * U + fraction,
        cash,
      );
  }
  if (!o.orders && old + q) {
    const addr = await page(after),
      dest = pages.get(addr)!;
    if (!dest.readUInt32LE(41 + after.offset * 60) && (o.volume ?? 0n))
      cell(dest, after.offset, 1, 9n, o.volume!, o.volume! * 50n * U, U, 1n);
  }
  const origin = {
    sourcePage: o.badSource ? key(144) : source,
    riskShard,
    side: o.originSide ?? home.side,
    pageId: home.pageId,
    offset: o.originOffset ?? home.offset,
    incarnation: o.incarnation ?? 1n,
    generation,
  };
  const [receipt] = await derive(
    "receipt",
    seed(domain),
    seed(origin.sourcePage),
    Buffer.of(origin.offset),
    u64(origin.incarnation),
    u64(generation),
  );
  const [progress] = await derive("receipt_settle", seed(receipt));
  const base = c.getLiquidateCohortInstruction({
    payer: owner,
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
    marketState,
    risk,
    layout,
    receiver: margin,
    receiverPosition: position,
    receiverRecord: record,
    capacity,
    receipt,
    progress,
    origin,
    policyRevision: o.policyRevision ?? 2n,
    receiverSequence: o.receiverSequence ?? 7n,
  });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  const keys = Array.from(pages.keys());
  if (o.reverse) keys.reverse();
  for (const [i, k] of keys.entries()) {
    if (o.skipPage !== i)
      accounts.push({ address: o.badPage === i ? key(112) : k, role: 1 });
  }
  if (o.unsigned) accounts[0] = { address: owner.address, role: 1 };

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

    fundLocalWallet(svm, owner.address, lamports(o.payer ?? 10_000_000n));
    function put(address: Address, raw: ReadonlyUint8Array, size = raw.length) {
      const i = pages.has(address)
        ? 23 + keys.indexOf(address)
        : base.accounts.findIndex((a) => a.address === address);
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
            : [4, 6, 9].includes(i)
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
        sequence: seq(3),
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
          state: o.frozen === i + 1 ? 2 : 1,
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
        sequence: seq(7),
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
        sequence: seq(10),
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
        sequence: seq(11),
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
        price,
        confidence: 0n,
        confidenceBps: 1,
        configRevision: o.revision ?? 5n,
        ...rates,
        fundingIndex: index,
        fundingEpoch: o.epoch ?? 2n,
        nextFundingTime: o.expiredFunding ? now : now + 3600n,
        settlementStatus: o.state ?? 0,
        riskPolicyVersion: 2n,
        defaultEpoch: 1n,
        sequence: 4n,
        crossHolds: 0,
        isolatedDefault: false,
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
        shards: o.shards ?? 1,
        cohortBaseCap: o.pageCap ?? 500n,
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
        sequence: seq(16),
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
        indexed: o.sameReceiver ? 1 : o.orders ? 2 : old ? 1 : 0,
        ...(o.sameReceiver ? home : prior),
        incarnation: o.sameReceiver || (!o.orders && old) ? 1n : 0n,
        cohortGeneration: o.sameReceiver
          ? generation
          : !o.orders && old
            ? (o.oldGeneration ?? 3n)
            : 0n,
        sequence: o.exhausted === 18 ? max : 7n,
        orderNonce: o.exhausted === 108 ? max : 4n,
      }),
    );
    put(
      capacity,
      c.getBackstopCapacityEncoder().encode({
        version,
        bump: kb,
        margin,
        position,
        market: id,
        maxAbsBase: o.maxLots ?? 300n,
        reservedBase: o.reservedBase ?? 1n,
        stressAtoms: o.stress ?? 2n,
        cooldownSeconds: 60n,
        exitAfter: o.notice ?? 0n,
        active: 1,
        sequence: 1n,
      }),
    );
    for (const [key, raw] of pages) put(key, raw);
    [receipt, progress].forEach((addr, k) => {
      const amount = o.prefund?.[k];
      if (amount) fundLocalWallet(svm, addr, lamports(amount));
      if (o.existing === 20 + k) put(addr, Buffer.alloc(k ? 103 : 370));
    });
    return svm;
  }
  await compare(label, ix, bank, pdas);
}

const cap = 10n ** 15n,
  hi = (1n << 128n) - 1n;
const cases: Record<string, Options> = {
  long: {},
  short: { q: -2n },
  exactGain: { index: 0n },
  exactLoss: { index: 4n * U },
  shortGain: { index: 4n * U, q: -2n },
  shortLoss: { index: 0n, q: -2n },
  old: { receiver: 1n },
  close: { receiver: -2n },
  flip: { receiver: -1n },
  shortFlip: { receiver: 1n, q: -2n },
  reduce: { receiver: -3n },
  closingGain: { receiver: -3n, receiverPrice: 101n * U },
  closingLoss: { receiver: 3n, q: -2n, receiverPrice: 101n * U },
  fractionalClose: {
    receiver: 3n,
    q: -2n,
    receiverPrice: 100n * U + 1_000_000n,
    checkpoint: 3n,
  },
  fractionalCash: { fraction: U - 1n },
  maxFraction: { cash: 6n * U - 2n },
  oneExtraSubatom: { cash: 6n * U - 1n },
  wholeTooHigh: { pageCash: 6n, cash: 6n * U - 1n },
  duplicatePageRead: { receiver: 1n, reverse: true },
  negativeTick: { tick: -2n, index: 106n * U },
  negativeShort: { tick: -2n, index: 106n * U, q: -2n },
  pageBoundary: { tick: 64n, index: -158n * U },
  lastOffset: { tick: 63n, index: -154n * U },
  low: { memberW: 192n * U },
  below: { memberW: 192n * U - 1n },
  high: { memberW: 200n * U },
  nearHigh: { memberW: 200n * U - 1n },
  shortLow: { q: -2n, memberW: -192n * U },
  shortHigh: { q: -2n, memberW: -200n * U },
  maintenance: { index: -U },
  aboveMaintenance: { index: -U - 1n },
  shortMaintenance: { q: -2n, index: 5n * U },
  shortAboveMaintenance: { q: -2n, index: 5n * U + 1n },
  nonIntegralDraw: { index: 4n * U + 1n },
  noDraw: { index: 0n, funded: 0n, limit: 0n },
  oneMember: { q: 1n, members: 1 },
  group: {
    q: 500n,
    members: 500,
    balance: 10000n,
    maxLots: 502n,
    pool: 2000n * U,
    source: 2100n,
    funded: 2000n,
    vault: 50000n,
    limit: 2500n,
  },
  orders: { orders: true },
  reservedOnly: { reservations: 1n },
  noNotice: { notice: now + 1n },
  noticeDue: { notice: now },
  invalidNotice: { notice: -1n },
  capacity: { maxLots: 3n },
  tooMany: { maxLots: 2n },
  reserved: { reservedBase: 301n },
  stress: { stress: 41n },
  unfunded: { balance: 0n },
  floor: { balance: 22n },
  underFloor: { balance: 21n, fraction: U - 1n },
  offsetByGain: { balance: 21n, trading: 2n * U },
  lateMargin: { exhausted: 16 },
  lateNonce: { exhausted: 108 },
  latePosition: { receiver: -1n, exhausted: 17 },
  receiverSeq: { exhausted: 18, receiverSequence: max },
  badPolicy: { policyRevision: 1n },
  badSequence: { receiverSequence: 6n },
  badEpoch: { state: 1 },
  stopped: { status: 1 },
  reduced: { status: 3 },
  revision: { revision: 6n },
  slots: { slots: 4001n },
  age: { age: 601n },
  clockEdge: { age: 600n, slots: 4000n },
  funding: { expiredFunding: true },
  zeroPrice: { price: 0n },
  badIndex: { index: 10n ** 21n + 1n },
  widthZero: { width: 0n },
  zeroGen: { generation: 0n },
  stale: { cellGen: 18n },
  empty: { members: 0 },
  genMax: { generation: max },
  detached: { sameReceiver: true },
  badSource: { badSource: true },
  badLayout: { originOffset: 64 },
  badSide: { originSide: 2 },
  badIncarnation: { incarnation: 2n },
  badShard: { shardId: 1 },
  sourceElsewhere: { shardId: 1, shards: 2 },
  reversed: { shardId: 1, shards: 2, reverse: true },
  oldGeneration: { receiver: 1n, oldGeneration: 4n },
  damagedOld: { receiver: 1n, corruptedOld: true },
  pageFull: { pageCap: 1n },
  sharedDestination: { volume: 2n },
  missing: { skipPage: 0 },
  missingDst: { shardId: 1, shards: 2, skipPage: 1 },
  readOnly: { ro: 23 },
  unknown: { extra: 1 },
  active: { active: 3n },
  activeCap: { active: cap, fees: 0n, settled: 0n, vault: cap },
  poolCap: { pool: cap * U },
  needPool: { cash: 0n, pageCash: 0n, pool: 4n * U - 1n },
  noInsurance: { funded: 3n },
  atInsurance: { funded: 4n },
  custody: { vault: 190n },
  capLimit: { limit: 30n },
  exactLimit: { limit: 31n },
  epochRoll: { limit: 27n, epoch: 3n },
  futureBudget: { period: 3n },
  excessGross: { gross: 501n },
  sourceShort: { source: 98n },
  tooManyTokens: { vault: max },
  refund: { refund: U },
  drawTotal: { drawn: hi },
  badMint: { decimals: 7 },
  frozenSource: { frozen: 6 },
  frozenDest: { frozen: 9 },
  noTransfer: { index: 0n, frozen: 6 },
  unsigned: { unsigned: true },
  noRent: { payer: 1000n },
  prefund: { prefund: [1n, 1n] },
  fullyFunded: { prefund: [10_000_000n, 10_000_000n] },
  existing: { existing: 20 },
  existingSecond: { existing: 21 },
  suffix: { suffix: 9 },
};
for (const [label, o] of Object.entries(cases)) await check(label, o);
for (const i of [3, 7, 10, 11]) await check("exhausted-" + i, { exhausted: i });
for (const i of [3, 6, 7, 9, 10, 11, 16, 17, 18, 20, 21])
  await check("readonly-" + i, { ro: i });
for (const i of [1, 2, 3, 7, 10, 11, 13, 14, 15, 16, 17, 18, 19, 23]) {
  await check("version-" + i, { version: i });
  await check("owner-" + i, { wrongOwner: i });
  await check("shape-" + i, { size: [i, 10] });
  await check("bump-" + i, { tweak: [i, 9] });
}
for (const k of [0, 7, 8, 30, 66, 68, 83])
  await check("prefix-" + k, { prefix: k });
for (const i of [0, 1, 10, 21, 22, 23]) await check("count-" + i, { count: i });
for (const i of [13, 14, 15, 16, 17, 18, 19, 23])
  await check("key-" + i, { tweak: [i, 10] });
for (let i = 1; i <= 23; i++)
  for (let j = i + 1; j <= 23; j++)
    await check("alias-" + i + "-" + j, { alias: [i, j] });
