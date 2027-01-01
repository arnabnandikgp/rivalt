/** The recovery-only selector must always refuse on schema-7 local-unified. */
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
  TOKEN_PROGRAM_ADDRESS as token,
} from "@solana-program/token";
import { getResumeIsolatedInstruction } from "../../packages/sdk/src/generatedRecovery/index.js";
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
  join(process.argv[3], "resume_isolated.so"),
  "onchain-lean/audit/resume_isolated.sha256",
  "resume_isolated",
);
// Optional historical control. Its outcomes never enter unified totals.
const recovery = process.argv[4] ? readFileSync(process.argv[4]) : undefined;
if (recovery)
  assert.equal(
    createHash("sha256").update(recovery).digest("hex"),
    "abcaf337bef51725808b1aae563c05a4d07c009c90d3ddb9b785fd9a6b8337f9",
  );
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
  control: boolean,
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
    assert.equal(events.length, failed ? 0 : 1, label);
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
  assert.notEqual(first.error, null, label);
  let historical;
  if (control && recovery) {
    const third = bank(recovery);
    assert.equal(a.latestBlockhash(), third.latestBlockhash());
    assert.deepEqual(images(third), initial);
    historical = run(third);
  }
  console.log(
    JSON.stringify({
      label,
      program: bytes(program),
      accounts: initial,
      now: String(a.getClock().unixTimestamp),
      ix: Array.from(instructionData),
      historical,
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
  count?: number;
  prefix?: number;
  suffix?: number;
  unsigned?: boolean;
  readonly?: boolean;
  epoch?: bigint;
  revision?: bigint;
  lots?: bigint;
  floor?: bigint;
  status?: number;
  shards?: number;
  sequence?: bigint;
  crossHolds?: number;
  settlement?: bigint;
  extra?: boolean;
  control?: boolean;
};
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
const pda = (name: string, ...parts: Buffer[]) =>
  getProgramDerivedAddress({
    programAddress: program,
    seeds: [Buffer.from(name), ...parts],
  });
const id = 8,
  mid = u32(id),
  shard = u16(0),
  did = u16(1),
  now = 55n,
  mint = key(35),
  sourceRoot = key(51);
const [protocol, pb] = await pda("cfg");
const [domain, db] = await pda("domain", did);
const [market, mb] = await pda("market", mid);
const [marketState, sb] = await pda("mstate", mid);
const [risk, rb] = await pda("risk_snap", did, mid);
const [layout, lb] = await pda("risk_layout", mid);
const [ledger, cb] = await pda("cash", did, shard);
const [settlement, tb] = await pda("settle", mid, shard);
const [insurance, ib] = await pda("ins", mid);
const [insuranceVault, vb] = await pda("ins_vault", mid, seed(mint));
const [insuranceAuthority, ab] = await pda("ins_auth", mid);
const [journal, jb] = await pda("ins_journal", seed(domain), mid, shard);
const [margin, gb] = await pda("margin", seed(owner.address), u32(371));
const [position, ob] = await pda("iso", seed(margin), mid, shard);
const [record, eb] = await pda("exec", seed(position));
const [capacity, kb] = await pda("backstop_cap", seed(margin), mid);
const [evidence, xb] = await pda("default_case", seed(domain), mid, u64(1n));
const [source, zb] = await pda("iso", seed(sourceRoot), mid, shard);
const [vault, ub] = await pda("vault", did, shard, seed(mint));
const [vaultAuthority, hb] = await pda("vault_auth", did, shard);
const registers = await Promise.all(
  Array.from(
    { length: 32 },
    async (_, i) => (await pda("recovery_shadow", mid, u16(i)))[0],
  ),
);
const rates = { initialBps: 1000, maintenanceBps: 500 };
const version = 7;
const core = {
  market: id,
  q: 0n,
  basis: 0n,
  checkpoint: 0n,
  trading: 0n,
  funding: 0n,
  generation: 8n,
  reservations: 0n,
  openOrders: 0,
};
const tokenAccount = (authority: Address, amount: bigint) =>
  getTokenEncoder().encode({
    mint,
    owner: authority,
    amount,
    delegate: null,
    state: 1,
    isNative: null,
    delegatedAmount: 0n,
    closeAuthority: null,
  });
async function test(label: string, o: Options = {}) {
  const shards = o.shards ?? 1;
  const base = getResumeIsolatedInstruction({
    governance: owner,
    protocol,
    domain,
    market,
    marketState,
    risk,
    layout,
    ledger,
    settlement,
    insurance,
    insuranceVault,
    journal,
    capacity,
    margin,
    position,
    record,
    epoch: o.epoch ?? 1n,
    revision: o.revision ?? 2n,
    lots: o.lots ?? 1n,
    insuranceFloor: o.floor ?? 2n,
  });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  if (o.unsigned) accounts[0] = { address: owner.address, role: 0 };
  if (o.readonly) accounts[5] = { address: risk, role: 0 };
  for (const address of [
    evidence,
    source,
    vault,
    ...registers.slice(0, shards),
  ])
    accounts.push({ address, role: 0 });
  if (o.extra) accounts.push({ address: risk, role: 0 });
  const ix: Instruction = {
    programAddress: program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([
      Buffer.from(base.data),
      Buffer.alloc(o.suffix ?? 0, 0xa1),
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
    fundLocalWallet(svm, owner.address, lamports(2_000_000n));
    function put(
      address: Address,
      raw: ReadonlyUint8Array,
      programAddress: Address = program,
      size = raw.length,
    ) {
      const data = Buffer.alloc(size);
      Buffer.from(raw).copy(data);
      const space = BigInt(size);
      svm.setAccount({
        address,
        programAddress,
        executable: false,
        data,
        space,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
    put(
      protocol,
      c
        .getProtocolEncoder()
        .encode({ version, bump: pb, governance: owner.address }),
    );
    put(
      domain,
      c.getDomainEncoder().encode({
        version,
        bump: db,
        id: 1,
        mint,
        vault,
        vaultBump: ub,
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
      c
        .getMarketStateEncoder()
        .encode({ version, bump: sb, market, revision: 5n, status: 2 }),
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
        publishSlot: now,
        publishTime: now,
        price: 100000000n,
        confidence: 0n,
        confidenceBps: 1,
        configRevision: 5n,
        ...rates,
        fundingIndex: 0n,
        fundingEpoch: 1n,
        nextFundingTime: now + 3600n,
        settlementStatus: o.status ?? 1,
        riskPolicyVersion: 2n,
        defaultEpoch: 1n,
        sequence: o.sequence ?? 4n,
        crossHolds: o.crossHolds ?? 0,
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
        shards,
        cohortBaseCap: 500n,
      }),
    );
    put(
      ledger,
      c.getCashLedgerEncoder().encode({
        version,
        bump: cb,
        domain,
        shard: 0,
        activeAtoms: 120n,
        feeAtoms: 0n,
        settlementAtoms: 0n,
        sequence: 3n,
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
        poolSubatoms: o.settlement ?? 0n,
        dustSubatoms: 0n,
        sequence: 5n,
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
        funded: 2n,
        sequence: 3n,
      }),
    );
    put(insuranceVault, tokenAccount(insuranceAuthority, 2n), token);
    put(
      journal,
      c.getInsuranceJournalEncoder().encode({
        version,
        bump: jb,
        domain,
        market,
        insurance,
        shard: 0,
        limitAtoms: 500n,
        fundingEpoch: 1n,
        grossDrawn: 0n,
        refundUnits: 0n,
        drawnTotal: 0n,
        refundedTotal: 0n,
        writtenOffUnits: 0n,
        sequence: 2n,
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
        maxAbsBase: 1n,
        reservedBase: 0n,
        stressAtoms: 1n,
        cooldownSeconds: 20n,
        exitAfter: 0n,
        active: 1,
        sequence: 1n,
      }),
    );
    put(
      margin,
      c.getMarginEncoder().encode({
        version,
        bump: gb,
        domain,
        owner: owner.address,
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
      program,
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
        cash: 120n,
        core,
        fundedRemainder: 0n,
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
        indexed: 0,
        side: 0,
        pageId: 0n,
        offset: 0,
        incarnation: 0n,
        cohortGeneration: 0n,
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
        epoch: 1n,
        policyRevision: 2n,
        position: source,
        generation: 7n,
        recordSequence: 3n,
        sourceSequence: 2n,
        fundingEpoch: 1n,
        observedSlot: now - 1n,
        price: 100000000n,
        fundingIndex: 0n,
        q: 1n,
        cash: 100n,
        deficit: 20n * 10n ** 12n,
      }),
    );
    put(
      source,
      c.getIsolatedEncoder().encode({
        version,
        bump: zb,
        margin: sourceRoot,
        subId: 0,
        closed: 0,
        cash: 0n,
        core,
        fundedRemainder: 0n,
      }),
    );
    put(vault, tokenAccount(vaultAuthority, 120n), token);
    registers.slice(0, shards).forEach((address, i) => {
      const data = Buffer.alloc(120);
      data.write("RIVLREG1");
      data.writeUInt32LE(id, 8);
      data.writeUInt16LE(shards, 12);
      data.writeUInt16LE(i, 14);
      data.writeBigUInt64LE(1n, 16);
      data.writeBigUInt64LE(1n, 24);
      put(address, data);
    });
    return svm;
  }
  await compare(
    label,
    ix,
    bank,
    o.unsigned || o.count === 0 ? [] : [owner],
    o.control ?? false,
  );
}

for (const shards of [1, 2, 4, 8, 16, 32])
  await test("registers-" + shards, { shards, control: true });
for (let count = 0; count < 20; count++)
  await test("accounts-" + count, { count });
for (let prefix = 0; prefix < 40; prefix++)
  await test("prefix-" + prefix, { prefix });
await test("unsigned", { unsigned: true });
await test("readonly", { readonly: true });
await test("suffix", { suffix: 29 });
await test("extra-risk", { extra: true });
await test("stale-epoch", { epoch: 0n, control: true });
await test("stale-revision", { revision: 1n, control: true });
await test("two-lot", { lots: 2n, control: true });
await test("three-atom", { floor: 3n, control: true });
await test("other-hold", { crossHolds: 1 });
await test("pool", { settlement: 1n });
await test("escalated", { status: 2 });
const max = (1n << 64n) - 1n;
await test("last-sequence", { sequence: max });
for (const field of ["epoch", "revision", "lots", "floor"])
  await test("max-" + field, { [field]: max });
