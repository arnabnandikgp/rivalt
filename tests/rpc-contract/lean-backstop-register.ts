/** Signed backstop registration on identical schema-7 clearing banks. */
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
const [payer, owner, governor] = await Promise.all(
  [153, 154, 155].map((n) => Keypair.fromSeed(new Uint8Array(32).fill(n))),
);
const zero = key(0);
const lean = artifact(
  join(process.argv[3], "BackstopRegister.so"),
  "onchain-lean/audit/backstop_register.sha256",
  "BackstopRegister",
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
        assert.equal(keys[err.accountIndex], keys[indices[1]]);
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
      slot: String(a.getClock().slot),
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
  amount?: bigint;
  lots?: bigint;
  stress?: bigint;
  cooldown?: bigint;
  maximum?: bigint;
  assigned?: bigint;
  budgetSeq?: bigint;
  cash?: bigint;
  sourceSeq?: bigint;
  slots?: number;
  slot?: number;
  prior?: number;
  size?: number;
  byte?: number;
  wrongOwner?: boolean;
  wrongKey?: boolean;
  count?: number;
  prefix?: number;
  suffix?: number;
  unsigned?: number;
  readonly?: number;
  extra?: number;
  second?: number;
  balances?: bigint[];
  occupied?: number;
  funds?: bigint;
  id?: number;
};
const max = (1n << 64n) - 1n;
const cashMax = 1_000_000_000_000_000n;
const lotsMax = 100_000_000n;
const timeMax = (1n << 63n) - 1n;
const pricing = new LiteSVM();
const rent = (n: number) => pricing.minimumBalanceForRentExemption(BigInt(n));
const costs = [1698, 157, 127].map(rent);
const full = costs.reduce((x, y) => x + y);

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
  function id4(n: number) {
    const value = Buffer.alloc(4);
    value.writeUInt32LE(n);
    return value;
  }
  const did = Buffer.from([42, 0]),
    mid = id4(1485);
  const id = o.id ?? 17;
  const wallet = Buffer.from(bytes(owner.address));
  const protocol = await pda("cfg");
  const domain = await pda("domain", did);
  const market = await pda("market", mid);
  const budget = await pda("exposure_cap", mid, Buffer.alloc(2));
  const source = await pda("margin", wallet, id4(16));
  const margin = await pda("margin", wallet, id4(id));
  const root = Buffer.from(bytes(margin.address));
  const position = await pda("iso", root, mid, Buffer.alloc(2));
  const capacity = await pda("backstop_cap", root, mid);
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
  Buffer.from(bytes(governor.address)).copy(cfg, 10);
  const dom = record("Domain", 82, domain.bump);
  did.copy(dom, 10);
  const mkt = record("Market", 83, market.bump);
  Buffer.from(bytes(domain.address)).copy(mkt, 10);
  mid.copy(mkt, 42);
  const cap = record("ExposureBudget", 76, budget.bump);
  Buffer.from(bytes(market.address)).copy(cap, 10);
  cap.writeBigUInt64LE(o.maximum ?? 15n, 42);
  cap.writeUInt16LE(900, 50);
  cap.writeBigUInt64LE(5n, 52);
  cap.writeBigUInt64LE(o.assigned ?? 2n, 60);
  cap.writeBigUInt64LE(o.budgetSeq ?? 17n, 68);
  const n = o.slots ?? 0;
  const src = record("Margin", Math.max(1698, 162 + 96 * n), source.bump);
  Buffer.from(bytes(domain.address)).copy(src, 10);
  wallet.copy(src, 42);
  id4(16).copy(src, 74);
  src.writeBigUInt64LE(o.cash ?? 77n, 83);
  src.writeUInt16LE(2, 99);
  src.writeBigUInt64LE(o.sourceSeq ?? 41n, 101);
  src.writeUInt32LE(n, 150);
  for (let j = 0; j < n; ++j) {
    src.writeUInt32LE(j + 1, 154 + j * 96);
    src.writeBigUInt64LE(5n, 230 + j * 96);
  }
  const base = c.getRegisterBackstopInstruction({
    governance: governor,
    owner,
    protocol: protocol.address,
    domain: domain.address,
    market: market.address,
    budget: budget.address,
    source: source.address,
    margin: margin.address,
    position: position.address,
    capacity: capacity.address,
    id,
    amount: 17n,
    maxAbsBase: 3n,
    stressAtoms: 4n,
    cooldownSeconds: 30n,
  });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  const data = [Buffer.alloc(0), Buffer.alloc(0), cfg, dom, mkt, cap, src];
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
      role: o.readonly === 1 ? 2 : 0,
    };
  if (o.unsigned !== undefined)
    accounts[o.unsigned] = {
      address: accounts[o.unsigned].address,
      role: o.unsigned === 1 ? 1 : 0,
    };
  for (const i of [o.extra, o.second])
    if (i !== undefined)
      accounts.push({ address: accounts[i]?.address ?? key(82), role: 0 });
  const raw = Buffer.from(base.data);
  raw.writeBigUInt64LE(o.amount ?? 17n, 12);
  raw.writeBigUInt64LE(o.lots ?? 3n, 20);
  raw.writeBigUInt64LE(o.stress ?? 4n, 28);
  raw.writeBigInt64LE(o.cooldown ?? 30n, 36);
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
    fundLocalWallet(svm, governor.address, lamports(1_000_000_000n));
    fundLocalWallet(svm, owner.address, lamports(o.funds ?? 1_000_000_000n));
    for (let i = 2; i <= 6; ++i) {
      const d = data[i];
      svm.setAccount({
        address: original[i].address,
        data: d,
        space: BigInt(d.length),
        executable: false,
        programAddress: i === index && o.wrongOwner ? key(32) : program,
        lamports: lamports(rent(d.length)),
      });
    }
    for (let j = 0; j < 3; ++j) {
      const amount = o.balances?.[j] ?? 0n;
      if (amount === 0n) continue;
      const data = o.occupied === j + 7 ? Buffer.from([123]) : Buffer.alloc(0);
      svm.setAccount({
        address: original[7 + j].address,
        data,
        space: BigInt(data.length),
        executable: false,
        programAddress: o.occupied === j + 7 ? program : zero,
        lamports: lamports(amount),
      });
    }
    return svm;
  }
  const signers = [governor, owner].filter((w) =>
    ix.accounts?.some((a) => a.address === w.address && a.role >= 2),
  );
  await compare(label, ix, bank, signers, pdas);
}

await test("fresh");
await test("new-id", { id: 0xffffffff });
await test("same-id", { id: 16 });
await test("suffix", { suffix: 80 });
await test("exact", { amount: 77n, stress: 77n, lots: 13n });
await test("maxima", {
  amount: cashMax,
  stress: cashMax,
  cash: cashMax,
  lots: lotsMax,
  maximum: max,
  assigned: max - lotsMax,
  cooldown: timeMax,
  budgetSeq: max - 1n,
  sourceSeq: max - 1n,
});
await test("small", { amount: 1n, stress: 0n, lots: 1n, cooldown: 1n });
await test("no-cash", { cash: 0n });
await test("cash-cap", { cash: cashMax + 1n });
await test("cash-short", { amount: 78n });
await test("zero-amount", { amount: 0n, stress: 0n });
await test("stress-amount", { stress: 18n });
await test("zero-lots", { lots: 0n });
await test("lots-cap", { lots: lotsMax + 1n, maximum: max });
await test("assigned-full", { assigned: 15n });
await test("one-over", { lots: 14n });
await test("assigned-over", { assigned: max - 2n, maximum: max });
await test("zero-delay", { cooldown: 0n });
await test("past-delay", { cooldown: -1n });
await test("minimum-delay", { cooldown: -timeMax - 1n });
await test("budget-overflow", { budgetSeq: max });
await test("source-overflow", { sourceSeq: max });
await test("stale-and-amount", { assigned: max, amount: 0n });
await test("budget-and-cash", { budgetSeq: max, cash: 16n });
await test("source-and-cash", { sourceSeq: max, cash: 16n });
await test("capacity-and-budget", { assigned: max, budgetSeq: max });
for (const i of [0, 1]) await test("unsigned-" + i, { unsigned: i });
for (const i of [1, 5, 6, 7, 8, 9])
  await test("readonly-" + i, { readonly: i });
for (let count = 0; count < 11; ++count)
  await test("count-" + count, { count });
for (const prefix of [0, 7, 8, 11, 12, 15, 19, 20, 27, 28, 35, 36, 43])
  await test("prefix-" + prefix, { prefix });
for (let i = 0; i <= 11; ++i) await test("extra-" + i, { extra: i });
await test("late-extra", { extra: 11, second: 5 });
await test("short-extra", { prefix: 40, extra: 9 });
for (let i = 2; i <= 6; ++i) {
  const width = [0, 0, 42, 82, 83, 76, 162][i];
  for (const size of [7, width - 1, width, width + 1, 10240])
    await test("size-" + i + "-" + size, { slot: i, size });
  for (const byte of [0, 8, 9, 10])
    await test("field-" + i + "-" + byte, { slot: i, byte });
  await test("owner-" + i, { slot: i, wrongOwner: true });
}
for (let slot = 2; slot <= 10; ++slot) {
  await test("address-" + slot, { slot, wrongKey: true });
  for (let prior = 0; prior < slot; ++prior)
    await test("repeat-" + slot + "-" + prior, { slot, prior });
}
await test("same-signer", { slot: 1, prior: 0 });
await test("market-id", { slot: 4, byte: 42 });
for (const byte of [42, 74, 78, 79, 80, 81, 82, 91, 98, 99, 109, 149, 154])
  await test("source-" + byte, { slot: 6, byte });
for (const slots of [1, 2, 15, 16, 17, 32])
  await test("slots-" + slots, { slots });
await test("truncated-slots", { slot: 6, slots: 16, size: 1697 });
for (const off of [0, 4, 12, 20, 28, 36, 44, 52, 60, 68, 76, 84, 92, 95, 96])
  await test("last-leg-" + off, {
    slot: 6,
    slots: 16,
    byte: 154 + 96 * 15 + off,
  });
for (let i = 0; i < 3; ++i) {
  for (const x of [1n, costs[i] - 1n, costs[i], costs[i] + 1n]) {
    const balances = [0n, 0n, 0n];
    balances[i] = x;
    await test("prefund-" + i + "-" + x, { balances });
  }
  await test("occupied-" + i, { occupied: 7 + i, balances: costs });
  await test("short-" + i, {
    funds: costs.slice(0, i + 1).reduce((x, y) => x + y) - 1n,
  });
}
await test("prefunded", { balances: costs });
await test("topup-all", { balances: [1n, 1n, 1n] });
await test("topup-late", { balances: [1n, 1n, 1n], stress: 18n });
await test("payer-tiny-unchanged", { balances: costs, funds: 1n });
await test("payer-drained", { funds: full });
await test("payer-tiny-partial", { funds: full + 1n });

for (let mix = 0; mix < 27; ++mix) {
  const balances = costs.map(
    (cost, i) => [0n, 1n, cost + 5n][Math.floor(mix / 3 ** i) % 3],
  );
  await test("allocation-" + mix, { balances });
}
