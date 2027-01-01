/** Same signed fee sweep, canonical SPL Token and two clearing banks. */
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
const payer = await Keypair.fromSeed(new Uint8Array(32).fill(147));
const zero = key(0);
const lean = artifact(
  join(process.argv[3], "SweepFees.so"),
  "onchain-lean/audit/sweep_fees.sha256",
  "SweepFees",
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
    assert(failed ? events.length <= 1 : events.length === 2, label);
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
  id?: number;
  mid?: number;
  funded?: bigint;
  physical?: bigint;
  vault?: bigint;
  balance?: bigint;
  active?: bigint;
  settlement?: bigint;
  prior?: bigint;
  protocol?: bigint;
  carry?: number;
  amounts?: bigint[];
  fills?: bigint[];
  order?: number[];
  seq?: [bigint, bigint, bigint];
  decimals?: number;
  ro?: number;
  wrongOwner?: number;
  version?: number;
  tag?: number;
  size?: [number, number];
  stale?: number;
  relation?: number;
  mint?: number;
  authority?: number;
  state?: [number, number];
  alias?: [number, number];
  count?: number;
  prefix?: number;
  suffix?: number;
  shard?: [number, number];
  extra?: number;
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
  const id = o.id ?? 42,
    mid = o.mid ?? 81;
  const dom = Buffer.alloc(2),
    m = Buffer.alloc(4),
    shard = Buffer.alloc(2);
  dom.writeUInt16LE(id);
  m.writeUInt32LE(mid);
  const mint = key(44),
    currency = Buffer.from(bytes(mint));
  const [domain, db] = await derive("domain", dom);
  const [market, mb] = await derive("market", m);
  const [insuranceAuthority, ab] = await derive("ins_auth", m);
  const [insuranceVault, vb] = await derive("ins_vault", m, currency);
  const [insurance, ib] = await derive("ins", m);
  const [ledger, lb] = await derive("cash", dom, shard);
  const [vaultAuthority, xb] = await derive("vault_auth", dom, shard);
  const [vault, wb] = await derive("vault", dom, shard, currency);
  const [fees, fb] = await derive("fee", m, shard);
  const counters: Awaited<ReturnType<typeof derive>>[] = [];
  for (let j = 0; j < 4; j++)
    counters.push(
      await derive("fee_counter", Buffer.from(bytes(market)), Buffer.of(j)),
    );
  const base = c.getSweepFeesInstruction({
    domain,
    market,
    insurance,
    mint,
    insuranceAuthority,
    insuranceVault,
    ledger,
    vaultAuthority,
    vault,
    fees,
  });
  const inputs = [
    ...base.accounts,
    ...counters.map(([address]) => ({ address, role: 1 as const })),
  ];
  const accounts = [
    ...base.accounts,
    ...(o.order ?? [0, 1, 2, 3]).map((j) => inputs[11 + j]),
  ] as NonNullable<Instruction["accounts"]>[number][];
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
    fundLocalWallet(svm, payer.address, lamports(1_000_000_000n));
    function put(i: number, raw: ReadonlyUint8Array) {
      const size = o.size?.[0] === i ? o.size[1] : raw.length;
      const data = Buffer.alloc(size);
      Buffer.from(raw).copy(data);
      if (o.version === i) data[8] = 6;
      if (o.tag === i) data[0] ^= 1;
      if (o.stale === i) data[9] ^= 1;
      const space = BigInt(size);
      svm.setAccount({
        address: inputs[i].address,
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
    const [is, ls, fs] = o.seq ?? [13n, 14n, 15n];
    put(
      0,
      c.getDomainEncoder().encode({
        version: 7,
        bump: db,
        id,
        mint: o.relation === 0 ? key(52) : mint,
        vault: o.relation === 8 ? key(52) : vault,
        vaultBump: o.stale === 8 ? wb ^ 1 : wb,
        signerBump: o.stale === 7 ? xb ^ 1 : xb,
        nextMarket: 51,
      }),
    );
    put(
      1,
      c.getMarketEncoder().encode({
        version: 7,
        bump: mb,
        domain: o.relation === 1 ? key(52) : domain,
        id: mid,
        crossEligible: 0,
        riskFeed: key(60),
        initialBps: 1000,
        maintenanceBps: 500,
      }),
    );
    put(
      2,
      c.getMarketInsuranceEncoder().encode({
        version: 7,
        bump: ib,
        market: o.relation === 2 ? key(52) : market,
        vault: o.relation === 5 ? key(52) : insuranceVault,
        vaultBump: o.stale === 5 ? vb ^ 1 : vb,
        signerBump: o.stale === 4 ? ab ^ 1 : ab,
        funded: o.funded ?? 99n,
        sequence: is,
      }),
    );
    put(
      3,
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
        i,
        getTokenEncoder().encode({
          mint: o.mint === i ? key(53) : mint,
          owner:
            o.authority === i
              ? key(54)
              : i === 5
                ? insuranceAuthority
                : vaultAuthority,
          amount: i === 5 ? (o.physical ?? 120n) : (o.vault ?? 300n),
          delegate: null,
          state: o.state?.[0] === i ? o.state[1] : 1,
          isNative: null,
          delegatedAmount: 0n,
          closeAuthority: null,
        }),
      );
    put(
      6,
      c.getCashLedgerEncoder().encode({
        version: 7,
        bump: lb,
        domain: o.relation === 6 ? key(52) : domain,
        shard: o.shard?.[0] === 6 ? o.shard[1] : 0,
        activeAtoms: o.active ?? 100n,
        feeAtoms: o.balance ?? 41n,
        settlementAtoms: o.settlement ?? 50n,
        sequence: ls,
      }),
    );
    put(
      9,
      c.getFeeLaneEncoder().encode({
        version: 7,
        bump: fb,
        market: o.relation === 9 ? key(52) : market,
        shard: o.shard?.[0] === 9 ? o.shard[1] : 0,
        protocolAtoms: o.protocol ?? 20n,
        insuranceAtoms: o.prior ?? 5n,
        insuranceCarry: o.carry ?? 2,
        sequence: fs,
      }),
    );
    const amounts = o.amounts ?? [1n, 0n, 3n, 7n];
    for (let j = 0; j < 4; j++) {
      put(
        11 + j,
        c.getFeeCounterEncoder().encode({
          version: 7,
          bump: counters[j][1],
          shard: o.shard?.[0] === 11 + j ? o.shard[1] : j,
          market: o.relation === 11 + j ? key(52) : market,
          pendingAtoms: amounts[j],
          pendingFills: o.fills?.[j] ?? (amounts[j] === 0n ? 0n : 1n),
        }),
      );
    }
    return svm;
  }
  await compare(label, ix, bank, pdas);
}

const max = (1n << 64n) - 1n,
  cap = 1_000_000_000_000_000n;
const none = [0n, 0n, 0n, 0n];
await check("mixed");
for (let carry = 0; carry < 4; carry++)
  for (let n = 0; n <= 8; n++)
    await check("carry-" + carry + "-" + n, {
      carry,
      amounts: [0n, 0n, 0n, BigInt(n)],
      prior: 0n,
    });
function permutations(xs: number[]): number[][] {
  return xs.length === 0
    ? [[]]
    : xs.flatMap((i) =>
        permutations(xs.filter((k) => k !== i)).map((t) => [i, ...t]),
      );
}
for (const order of permutations([0, 1, 2, 3]))
  await check("order-" + order.join(""), { order });
await check("prior-only", { amounts: none });
await check("exact", {
  active: 11n,
  balance: 5n,
  settlement: 0n,
  vault: 16n,
  funded: 0n,
  physical: 0n,
});
await check("ids", { id: 65535, mid: 4294967295 });
await check("all-active", {
  active: cap,
  balance: 0n,
  settlement: 0n,
  vault: cap,
  amounts: [cap, 0n, 0n, 0n],
  prior: 0n,
  carry: 0,
});
await check("all-insurance", {
  active: 0n,
  balance: cap,
  settlement: 0n,
  vault: cap,
  amounts: none,
  prior: cap,
  physical: 0n,
  funded: 0n,
});
await check("dust-short", { active: 10n });
await check("allocation-over", { active: cap - 90n, vault: cap + 1n });
await check("empty-carry-invalid", { amounts: none, carry: 4 });
await check("empty-prior-invalid", { amounts: none, prior: 0n, carry: 4 });
await check("carry-invalid", { carry: 255 });
await check("sum-over", { amounts: [max, 0n, 1n, 0n] });
await check("pending-over", { amounts: [0n, cap + 1n, 0n, 0n] });
await check("protocol-over", { protocol: max - 7n });
await check("protocol-fits", { protocol: max - 8n });
await check("insurance-over", { prior: max - 2n });
await check("insurance-short", { prior: 50n });
await check("backing-short", { vault: 190n });
await check("reserve-short", { physical: 98n });
await check("funded-over", { funded: cap - 7n, physical: cap });
await check("funded-exact", { funded: cap - 8n, physical: cap });
await check("physical-over", { physical: max - 7n });
await check("physical-exact", { physical: max - 8n });
await check("wrong-decimals", { decimals: 5 });
await check("trailing", { suffix: 19 });
for (let mask = 0; mask < 8; mask++)
  await check("sequence-" + mask, {
    seq: [
      mask & 1 ? max : max - 1n,
      mask & 2 ? max : max - 1n,
      mask & 4 ? max : max - 1n,
    ],
  });
for (const i of [5, 8]) {
  await check("frozen-" + i, { state: [i, 2] });
  await check("uninitialized-" + i, { state: [i, 0] });
  await check("mint-" + i, { mint: i });
  await check("authority-" + i, { authority: i });
}
for (let i = 0; i < 8; i++) await check("prefix-" + i, { prefix: i });
for (let i = 0; i < 15; i++) await check("count-" + i, { count: i });
await check("trailing-key", { extra: 1 });
for (const i of [0, 1, 2, 6, 9, 11, 12, 13, 14]) {
  await check("tag-" + i, { tag: i });
  await check("schema-" + i, { version: i });
  await check("size-" + i, { size: [i, 10] });
  await check("owner-" + i, { wrongOwner: i });
  await check("long-" + i, { size: [i, 144] });
  await check("bump-" + i, { stale: i });
}
for (const i of [2, 5, 6, 8, 9, 11, 12, 13, 14])
  await check("read-only-" + i, { ro: i });
for (const i of [0, 1, 2, 5, 6, 8, 9, 11])
  await check("relation-" + i, { relation: i });
for (const i of [4, 5, 7, 8]) await check("derived-" + i, { stale: i });
for (const i of [6, 9, 11, 12, 13, 14])
  await check("shard-" + i, { shard: [i, 4] });
await check("missing-fill", { fills: [0n] });
await check("extra-fill", { fills: [1n, 1n] });
await check("fills-exceed", { fills: [2n] });
for (let i = 1; i < 15; i++)
  for (let j = 0; j < i; j++)
    await check("repeat-" + i + "-" + j, { alias: [j, i] });
