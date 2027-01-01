/** Signed exposure budget revision on identical schema-7 clearing banks. */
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
  [151, 152].map((n) => Keypair.fromSeed(new Uint8Array(32).fill(n))),
);
const zero = key(0);
const lean = artifact(
  join(process.argv[3], "BudgetChange.so"),
  "onchain-lean/audit/budget_change.sha256",
  "BudgetChange",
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
    assert(
      meta.logs().includes("Program " + program + " invoke [" + 1 + "]"),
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
  cap?: bigint;
  stress?: number;
  slot?: number;
  prior?: number;
  size?: number;
  byte?: number;
  wrongOwner?: boolean;
  wrongKey?: boolean;
  count?: number;
  prefix?: number;
  suffix?: number;
  unsigned?: boolean;
  readonly?: number;
  extra?: number;
  held?: bigint;
  revision?: bigint;
  seq?: bigint;
  expected?: bigint;
  oldCap?: bigint;
  market?: number;
  second?: number;
};
const max = (1n << 64n) - 1n;
async function test(label: string, o: Options = {}) {
  const pdas: Witness[] = [];
  async function pda(name: string, ...parts: Buffer[]) {
    const seeds = [Buffer.from(name), ...parts];
    const [address, bump] = await getProgramDerivedAddress({
      programAddress: program,
      seeds,
    });
    pdas.push({
      seeds: [...seeds.map((x) => Array.from(x)), [bump]],
      address: bytes(address),
    });
    return { address, bump };
  }
  const mid = Buffer.alloc(4);
  mid.writeUInt32LE(o.market ?? 961);
  const protocol = await pda("cfg");
  const market = await pda("market", mid);
  const target = await pda("exposure_cap", mid, Buffer.alloc(2));
  function record(name: string, length: number, bump: number) {
    const data = Buffer.alloc(length);
    createHash("sha256")
      .update("account:" + name)
      .digest()
      .copy(data, 0, 0, 8);
    data[8] = 7;
    data[9] = bump;
    return data;
  }
  const cfg = record("Protocol", 42, protocol.bump);
  Buffer.from(bytes(owner.address)).copy(cfg, 10);
  const mkt = record("Market", 83, market.bump);
  Buffer.from(bytes(key(43))).copy(mkt, 10);
  mid.copy(mkt, 42);
  const budgetRow = record("ExposureBudget", 76, target.bump);
  Buffer.from(bytes(market.address)).copy(budgetRow, 10);
  budgetRow.writeBigUInt64LE(o.oldCap ?? max, 42);
  budgetRow.writeUInt16LE(900, 50);
  budgetRow.writeBigUInt64LE(o.revision ?? 5n, 52);
  budgetRow.writeBigUInt64LE(o.held ?? 2n, 60);
  budgetRow.writeBigUInt64LE(o.seq ?? 17n, 68);
  const base = c.getConfigureExposureBudgetInstruction({
    governance: owner,
    protocol: protocol.address,
    market: market.address,
    budget: target.address,
    expectedRevision: 5n,
    maximum: 3n,
    makerStressBps: 1200,
  });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  const data = [Buffer.alloc(0), cfg, mkt, budgetRow];
  const index = o.slot ?? 0;
  if (o.size !== undefined) {
    const resized = Buffer.alloc(o.size, 0xab);
    data[index].copy(resized);
    data[index] = resized;
  }
  if (o.byte !== undefined) data[index][o.byte] ^= 1;
  if (o.wrongKey)
    accounts[index] = { address: key(86), role: accounts[index].role };
  const original = accounts.slice();
  if (o.prior !== undefined)
    accounts[index] = {
      address: accounts[o.prior].address,
      role: accounts[index].role,
    };
  if (o.readonly !== undefined)
    accounts[o.readonly] = {
      address: accounts[o.readonly].address,
      role: o.readonly === 0 ? 2 : 0,
    };
  if (o.unsigned) accounts[0] = { address: owner.address, role: 0 };
  if (o.extra !== undefined)
    accounts.push({ address: accounts[o.extra]?.address ?? key(82), role: 0 });
  if (o.second !== undefined)
    accounts.push({ address: accounts[o.second].address, role: 0 });
  // Serialize boundary values at their exact on-chain widths, including
  // out-of-range stress values the normal SDK rejects before signing.
  const raw = Buffer.from(base.data);
  raw.writeBigUInt64LE(o.expected ?? o.revision ?? 5n, 8);
  raw.writeBigUInt64LE(o.cap ?? 3n, 16);
  raw.writeUInt16LE(o.stress ?? 1200, 24);
  const ix: Instruction = {
    programAddress: program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([raw, Buffer.alloc(o.suffix ?? 0, 0x23)]).subarray(
      0,
      o.prefix,
    ),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    fundLocalWallet(svm, payer.address, lamports(1_000_000_000n));
    fundLocalWallet(svm, owner.address, lamports(1_000_000_000n));
    function put(i: number, d: Buffer) {
      const space = BigInt(d.length);
      svm.setAccount({
        address: original[i].address,
        data: d,
        space,
        executable: false,
        programAddress: i === index && o.wrongOwner ? key(32) : program,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
    for (let i = 1; i <= 3; ++i) put(i, data[i]);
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

for (const held of [0n, 2n, max])
  for (const cap of [0n, 1n, 2n, 3n, max - 1n, max])
    for (const stress of [0, 10000, 10001, 65535])
      await test("terms-" + held + "-" + cap + "-" + stress, {
        held,
        cap,
        stress,
      });
for (const revision of [0n, 1n, max - 1n, max])
  for (const seq of [0n, 1n, max - 1n, max])
    await test("revision-" + revision + "-" + seq, { revision, seq });
await test("stale", { expected: 4n });
await test("future", { expected: 6n });
await test("stale-and-overflow", { revision: max, expected: 0n, seq: max });
await test("too-small-and-overflow", { seq: max, cap: 1n });
await test("invalid-stress-and-overflow", { revision: max, stress: 10001 });
await test("increase", { oldCap: 2n, cap: max });
await test("no-change", { oldCap: 3n, cap: 3n, stress: 900 });
await test("high-id", { market: 0xffffffff });
await test("zero-id", { market: 0 });
await test("suffix", { suffix: 32 });
await test("signature", { unsigned: true });
await test("readonly", { readonly: 3 });
for (const [slot, byte] of [
  [1, 10],
  [2, 10],
  [2, 42],
  [3, 10],
  [3, 41],
])
  await test("field-" + slot + "-" + byte, { slot, byte });
for (let slot = 1; slot <= 3; ++slot) {
  for (const byte of [0, 8, 9])
    await test("flip-" + slot + "-" + byte, { slot, byte });
  await test("owner-" + slot, { slot, wrongOwner: true });
  const width = [0, 42, 83, 76][slot];
  for (const size of [7, width - 1, width + 1, 1024, 10240])
    await test("size-" + slot + "-" + size, { slot, size });
  await test("address-" + slot, { slot, wrongKey: true });
  for (let prior = 0; prior < slot; ++prior)
    await test("repeat-" + slot + "-" + prior, { slot, prior });
}
for (let count = 0; count < 4; ++count) await test("count-" + count, { count });
for (const prefix of [0, 1, 7, 8, 9, 15, 16, 23, 24, 25])
  await test("prefix-" + prefix, { prefix });
for (let extra = 0; extra <= 4; ++extra)
  await test("extra-" + extra, { extra });
for (const second of [0, 3])
  await test("extra-pair-" + second, { extra: 4, second });
await test("truncated-and-extra", { extra: 3, prefix: 25 });
await test("invalid-and-extra", { extra: 4, cap: 0n });
await test("bad-version-and-invalid", { slot: 2, byte: 8, stress: 65535 });
await test("bad-binding-and-truncated", { slot: 1, byte: 10, prefix: 8 });
