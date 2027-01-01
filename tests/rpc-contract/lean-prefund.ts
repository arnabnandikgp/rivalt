/** Signed fresh, prefunded and occupied fee counters on identical schema-7 clearing banks. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import {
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
const zero = key(0),
  relay = key(211);
const fixture = (name: string) =>
  artifact(
    join(process.argv[3], name + ".so"),
    "onchain-lean/audit/prefund.sha256",
    name,
  );
const direct = fixture("prefund"),
  caller = fixture("fee-open-caller");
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
  innerCount: number,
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
  assert(target === program || target === relay);
  const height = target === program ? 1 : 2;
  const b = bank(direct);
  assert.equal(a.latestBlockhash(), b.latestBlockhash());
  const { instructionData, instructionAccountIndices: indices } =
    msg.instructionPayloads[0];
  const {
    numSignerAccounts: sigs,
    numReadonlySignerAccounts: ro,
    numReadonlyNonSignerAccounts: rest,
  } = msg.header;
  if (height === 2) {
    assert.equal(indices.length, innerCount + 1);
    assert.equal(keys[indices[innerCount]], program);
  }
  const slots = height === 2 ? indices.slice(0, innerCount) : indices;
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
      const kind = (err as { err?: () => unknown }).err?.();
      if (kind === 4) return "AccountDataTooSmall";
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
    assert.deepEqual(
      calls.slice(0, height - 1),
      height === 1
        ? []
        : [
            {
              program: bytes(program),
              accounts: initial.map((a) => a.address),
              data: Array.from(instructionData),
            },
          ],
      label,
    );
    assert(
      meta.logs().includes("Program " + program + " invoke [" + height + "]"),
      label,
    );
    const events = meta
      .logs()
      .filter((x) => x.startsWith("Program data: "))
      .map((x) => Array.from(Buffer.from(x.slice(14), "base64")));
    assert.deepEqual(events, [], label);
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
      height,
      time: String(a.getClock().unixTimestamp),
      rate: Number(
        a.minimumBalanceForRentExemption(1n) -
          a.minimumBalanceForRentExemption(0n),
      ),
      base: Number(a.minimumBalanceForRentExemption(0n)),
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
  shard?: number;
  prefund?:
    | "fresh"
    | "one"
    | "base"
    | "under"
    | "exact"
    | "above"
    | "over"
    | "existing"
    | "occupied";
  market?: number;
  version?: number;
  corrupt?: number;
  badCounter?: boolean;
  wrongOwner?: boolean;
  wrongSystem?: boolean;
  width?: number;
  count?: number;
  extra?: number[];
  duplicate?: [number, number];
  ro?: 0 | 2;
  unsigned?: boolean;
  prefix?: number;
  suffix?: number;
  rent?: "short" | "exact" | "one" | "below" | "left";
  nested?: boolean;
  payerBalance?: bigint;
};

async function check(label: string, o: Options = {}) {
  const shard = o.shard ?? 0;
  const id = o.market ?? 42;
  const idbuf = Buffer.alloc(4);
  idbuf.writeUInt32LE(id);
  const mid = [Buffer.from("market"), idbuf];
  const [market, bump] = await getProgramDerivedAddress({
    programAddress: program,
    seeds: mid,
  });
  const seeds = [
    Buffer.from("fee_counter"),
    Buffer.from(bytes(market)),
    Buffer.from([shard]),
  ];
  const [dst, nonce] = await getProgramDerivedAddress({
    programAddress: program,
    seeds,
  });
  const pdas = [
    {
      seeds: [...mid.map((v) => Array.from(v)), [bump]],
      address: bytes(market),
    },
    {
      seeds: [...seeds.map((v) => Array.from(v)), [nonce]],
      address: bytes(dst),
    },
  ];
  const data = Buffer.alloc(o.width ?? 83, 0x9d);
  Buffer.from(
    c.getMarketEncoder().encode({
      version: o.version ?? 7,
      bump,
      domain: key(33),
      id,
      crossEligible: 1,
      riskFeed: key(44),
      initialBps: 1000,
      maintenanceBps: 500,
    }),
  ).copy(data);
  if (o.corrupt !== undefined) data[o.corrupt] ^= 1;
  const baseIx = c.getInitializeFeeCounterInstruction({
    payer: owner,
    market,
    counter: o.badCounter ? key(58) : dst,
    shard,
    systemProgram: o.wrongSystem ? key(80) : zero,
  });
  const accounts = [...baseIx.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  if (o.ro !== undefined)
    accounts[o.ro] = {
      address: accounts[o.ro].address,
      role: o.ro === 0 ? 2 : 0,
    };
  if (o.unsigned) accounts[0] = { address: owner.address, role: 1 };
  if (o.duplicate) {
    const [from, to] = o.duplicate;
    accounts[to] = { ...accounts[to], address: accounts[from].address };
  }
  for (const i of o.extra ?? [])
    accounts.push({ address: i < 4 ? accounts[i].address : key(115), role: 0 });
  if (o.nested) accounts.push({ address: program, role: 0 });
  const ix: Instruction = {
    programAddress: o.nested ? relay : program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([
      Buffer.from(baseIx.data),
      Buffer.alloc(o.suffix ?? 0, 0x31),
    ]).subarray(0, o.prefix),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    if (o.nested) svm.addProgram(relay, caller);
    const rent = svm.minimumBalanceForRentExemption(59n);
    const base = svm.minimumBalanceForRentExemption(0n);
    const current = {
      fresh: 0n,
      one: 1n,
      base,
      under: rent - 1n,
      exact: rent,
      above: rent + 1n,
      over: 1500000n,
      existing: rent,
      occupied: 1n,
    }[o.prefund ?? "one"];
    const charge = current < rent ? rent - current : 0n;
    const values = {
      short: charge - 1n,
      exact: charge,
      one: charge + 1n,
      below: charge + base - 1n,
      left: charge + base,
    };
    fundLocalWallet(
      svm,
      owner.address,
      lamports(o.payerBalance ?? (o.rent ? values[o.rent] : 1000000000n)),
    );
    fundLocalWallet(svm, payer.address, lamports(1000000000n));
    const space = BigInt(data.length);
    svm.setAccount({
      address: market,
      programAddress: o.wrongOwner ? key(77) : program,
      executable: false,
      space,
      data,
      lamports: lamports(svm.minimumBalanceForRentExemption(space)),
    });
    if (o.prefund === "existing" || o.prefund === "occupied") {
      const prior = Buffer.alloc(59);
      Buffer.from("0fc91fd0989e6c1e", "hex").copy(prior);
      prior[8] = 7;
      prior[9] = nonce;
      prior[10] = shard;
      Buffer.from(bytes(market)).copy(prior, 11);
      prior.writeBigUInt64LE(43n, 43);
      prior.writeBigUInt64LE(4n, 51);
      svm.setAccount({
        address: dst,
        programAddress: program,
        executable: false,
        space: 59n,
        data: prior,
        lamports: lamports(current),
      });
    } else if (current > 0n) {
      fundLocalWallet(svm, dst, lamports(current));
    }
    return svm;
  }
  await compare(
    label,
    ix,
    bank,
    o.unsigned || o.count === 0 ? [] : [owner],
    pdas,
    4,
  );
}

for (const prefund of [
  "fresh",
  "one",
  "base",
  "under",
  "exact",
  "above",
  "over",
  "existing",
  "occupied",
] as const) {
  await check(prefund, { prefund });
  await check(prefund + " nested", { prefund, nested: true });
  await check(prefund + " late", { prefund, shard: 4 });
}
for (const prefund of ["fresh", "one", "base", "under"] as const) {
  for (const rent of ["exact", "one", "below", "left"] as const)
    await check(prefund + " pay " + rent, { prefund, rent });
}
for (const prefund of ["exact", "above", "over"] as const)
  await check(prefund + " unchanged", { prefund, payerBalance: 1n });
{
  for (let shard = 0; shard < 256; shard++)
    await check("shard " + shard, { shard });
  for (const shard of [0, 1, 2, 3, 4, 255]) {
    await check("max market " + shard, {
      shard,
      market: 0xffffffff,
      suffix: 7,
    });
    await check("nested " + shard, { shard, nested: true });
  }
  for (let count = 0; count < 4; count++)
    await check("short accounts " + count, { count });
  for (let prefix = 0; prefix < 9; prefix++)
    await check("short data " + prefix, { prefix });
  for (let i = 0; i < 4; i++) {
    for (let j = i + 1; j < 4; j++)
      await check("alias " + i + "/" + j, { duplicate: [i, j] });
    await check("alias extra " + i, { extra: [i] });
    await check("late alias " + i, { extra: [4, i] });
  }
  for (const rent of ["short", "exact", "one", "below", "left"] as const)
    await check("rent " + rent, { rent });
  for (const corrupt of [0, 7, 9, 42, 45])
    await check("market byte " + corrupt, { corrupt });
  await check("zero market", { market: 0 });
  await check("suffix", { suffix: 500 });
  await check("surplus", { extra: [4] });
  await check("repeated surplus", { extra: [4, 4] });
  await check("maximum slots", { extra: Array(251).fill(4) });
  await check("last writable alias", { extra: [...Array(250).fill(4), 2] });
  for (const width of [0, 7, 8, 82, 83, 84, 100, 1000])
    await check("market width " + width, { width });
  await check("bad version", { version: 6 });
  await check("bad owner", { wrongOwner: true });
  await check("bad counter", { badCounter: true });
  await check("bad System", { wrongSystem: true });
  await check("read-only payer", { ro: 0 });
  await check("read-only counter", { ro: 2 });
  await check("unsigned payer", { unsigned: true });
  await check("version before surplus", { version: 6, extra: [2] });
  await check("surplus before shard", { shard: 4, extra: [4] });
  await check("alias before shard", { shard: 4, extra: [2] });
  await check("seeds before shard", { shard: 4, badCounter: true });
  await check("payment before shard", { shard: 4, rent: "short" });
}
