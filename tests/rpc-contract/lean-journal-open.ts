/** Signed insurance journal initialization on identical schema-7 clearing banks. */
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
  join(process.argv[3], "journal_open.so"),
  "onchain-lean/audit/journal_open.sha256",
  "journal_open",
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
    assert(meta.logs().includes("Program " + program + " invoke [1]"), label);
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
  limit?: bigint;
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
  occupied?: boolean;
  lowPayer?: bigint;
  prefunded?: bigint;
  rent?: "less" | "short" | "exact" | "one" | "left";
  market?: number;
  domain?: number;
  funded?: bigint;
};
const max = 1_000_000_000_000_000n;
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
  const did = Buffer.alloc(2),
    mid = Buffer.alloc(4);
  did.writeUInt16LE(o.domain ?? 47);
  mid.writeUInt32LE(o.market ?? 961);
  const protocol = await pda("cfg"),
    domain = await pda("domain", did);
  const market = await pda("market", mid),
    insurance = await pda("ins", mid);
  const journal = await pda(
    "ins_journal",
    Buffer.from(bytes(domain.address)),
    mid,
    Buffer.alloc(2),
  );
  const vault = await pda("ins_vault", mid, Buffer.from(bytes(key(43))));
  const authority = await pda("ins_auth", mid);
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
  const dom = record("Domain", 82, domain.bump);
  did.copy(dom, 10);
  Buffer.from(bytes(key(43))).copy(dom, 12);
  const mkt = record("Market", 83, market.bump);
  Buffer.from(bytes(domain.address)).copy(mkt, 10);
  mid.copy(mkt, 42);
  const ins = record("MarketInsurance", 92, insurance.bump);
  Buffer.from(bytes(market.address)).copy(ins, 10);
  Buffer.from(bytes(vault.address)).copy(ins, 42);
  ins[74] = vault.bump;
  ins[75] = authority.bump;
  ins.writeBigUInt64LE(1n, 84);
  ins.writeBigUInt64LE(o.funded ?? 0n, 76);
  const base = c.getInitializeInsuranceJournalInstruction({
    governance: owner,
    protocol: protocol.address,
    domain: domain.address,
    market: market.address,
    insurance: insurance.address,
    journal: journal.address,
    limit: o.limit ?? 3n,
    systemProgram: zero,
  });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  const data = [Buffer.alloc(0), cfg, dom, mkt, ins];
  const index = o.slot ?? 0;
  if (o.size !== undefined) {
    const resized = Buffer.alloc(o.size);
    data[index].copy(resized);
    data[index] = resized;
  }
  if (o.byte !== undefined) data[index][o.byte] ^= 1;
  if (o.wrongKey)
    accounts[index] = { address: key(86), role: accounts[index].role };
  // Include answers for the fields actually read in malformed fixtures.
  // An invalid bump may return no address or a different address.
  const original = accounts.slice();
  if (o.byte !== undefined && index >= 1 && index <= 4) {
    const id = data[3].subarray(42, 46);
    const lines = [
      [Buffer.from("cfg")],
      [Buffer.from("domain"), data[2].subarray(10, 12)],
      [Buffer.from("market"), id],
      [Buffer.from("ins"), id],
    ];
    for (const [j, line] of lines.entries()) {
      const seeds = [...line, data[j + 1].subarray(9, 10)];
      const address = createHash("sha256")
        .update(
          Buffer.concat([
            ...seeds,
            Buffer.from(bytes(program)),
            Buffer.from("ProgramDerivedAddress"),
          ]),
        )
        .digest();
      if (isOffCurveAddress(getAddressDecoder().decode(address)))
        pdas.push({
          seeds: seeds.map((x) => Array.from(x)),
          address: Array.from(address),
        });
    }
  }
  if (data[3].length >= 46 && (o.wrongKey || o.byte !== undefined))
    await pda(
      "ins_journal",
      Buffer.from(bytes(original[2].address)),
      data[3].subarray(42, 46),
      Buffer.alloc(2),
    );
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
  if (o.unsigned) accounts[0] = { address: owner.address, role: 1 };
  if (o.extra !== undefined)
    accounts.push({ address: accounts[o.extra]?.address ?? key(82), role: 0 });
  const ix: Instruction = {
    programAddress: program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([
      Buffer.from(base.data),
      Buffer.alloc(o.suffix ?? 0, 0x23),
    ]).subarray(0, o.prefix),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    const rent = svm.minimumBalanceForRentExemption(204n);
    const amounts = {
      less: rent - 2n,
      short: rent - 1n,
      exact: rent,
      one: rent + 1n,
      left: rent + svm.minimumBalanceForRentExemption(0n),
    };
    fundLocalWallet(svm, payer.address, lamports(1_000_000_000n));
    fundLocalWallet(
      svm,
      owner.address,
      lamports(o.lowPayer ?? (o.rent ? amounts[o.rent] : 1_000_000_000n)),
    );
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
    for (let i = 1; i <= 4; ++i) put(i, data[i]);
    if (o.occupied) put(5, record("InsuranceJournal", 204, journal.bump));
    if (o.prefunded && o.occupied) {
      const old = svm.getAccount(journal.address);
      assert(old.exists);
      svm.setAccount({ ...old, lamports: lamports(o.prefunded) });
    } else if (o.prefunded)
      fundLocalWallet(svm, journal.address, lamports(o.prefunded));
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

for (const limit of [0n, 1n, max - 1n, max, max + 1n, (1n << 64n) - 1n])
  await test("limit-" + limit, { limit });
for (const rent of ["short", "exact", "one", "left"] as const)
  await test("rent-" + rent, { rent });
await test("large-ids", { market: 0xffffffff, domain: 0xffff, funded: max });
await test("zero-ids", { market: 0, domain: 0 });
await test("suffix", { suffix: 24 });
await test("signature", { unsigned: true });
await test("readonly", { readonly: 0 });
await test("readonly-destination", { readonly: 5 });
// Positive balances exercise the separate Transfer, Allocate and Assign path.
await test("occupied", { occupied: true });
await test("occupied-under-rent", { occupied: true, prefunded: 1_686_559n });
await test("low-remainder", { lowPayer: 2n, prefunded: 1_686_559n });
await test("untouched-payer", { lowPayer: 1n, prefunded: 1_686_560n });
await test("drained-payer", { lowPayer: 1n, prefunded: 1_686_559n });
await test("prefunded", { prefunded: 2_000_000n });
await test("over-rent", { prefunded: 1_686_561n });
await test("exact-rent", { prefunded: 1_686_560n });
await test("top-up", { prefunded: 1_686_559n });
await test("one-lamport", { prefunded: 1n });
await test("base-lamports", { prefunded: 650_240n });
await test("payer-exact", { prefunded: 1n, rent: "short" });
await test("payer-short", { prefunded: 1n, rent: "less" });
await test("prefund-bad-address", { prefunded: 1n, slot: 5, wrongKey: true });
await test("payer-left-one", { prefunded: 1n, rent: "exact" });
await test("prefund-rollback", { prefunded: 1n, limit: max + 1n });
await test("prefund-governance", { prefunded: 650_240n, slot: 1, byte: 10 });
await test("prefund-extra", { prefunded: 2_000_000n, extra: 5 });
await test("prefund-readonly", { prefunded: 2_000_000n, readonly: 5 });
for (const [slot, byte] of [
  [1, 10],
  [2, 10],
  [3, 10],
  [3, 42],
  [4, 10],
  [4, 42],
  [4, 74],
  [4, 76],
])
  await test("field-" + slot + "-" + byte, { slot, byte });
for (let slot = 1; slot <= 4; ++slot) {
  for (const byte of [0, 8, 9])
    await test("flip-" + slot + "-" + byte, { slot, byte });
  await test("owner-" + slot, { slot, wrongOwner: true });
  const width = [0, 42, 82, 83, 92][slot];
  for (const size of [7, width - 1, width + 1])
    await test("size-" + slot + "-" + size, { slot, size });
}
for (let slot = 1; slot <= 6; ++slot) {
  await test("address-" + slot, { slot, wrongKey: true });
  for (let prior = 0; prior < slot; ++prior)
    await test("repeat-" + slot + "-" + prior, { slot, prior });
}
for (let count = 0; count < 7; ++count) await test("count-" + count, { count });
for (const prefix of [0, 1, 7, 8, 9, 15])
  await test("prefix-" + prefix, { prefix });
for (let extra = 0; extra <= 7; ++extra)
  await test("extra-" + extra, { extra });
