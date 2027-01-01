/** Same signed external funding terms, canonical SPL Token and two clearing banks. */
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
  [145, 146].map((n) => Keypair.fromSeed(new Uint8Array(32).fill(n))),
);
const zero = key(0);
const lean = artifact(
  join(process.argv[3], "top_up_insurance.so"),
  "onchain-lean/audit/top_up_insurance.sha256",
  "top_up_insurance",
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
  signers: (typeof owner)[],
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
  domain?: number;
  market?: number;
  amount?: bigint;
  funded?: bigint;
  sequence?: bigint;
  balance?: bigint;
  source?: bigint;
  slot?: bigint;
  decimals?: number;
  unsigned?: boolean;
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
  const id = o.domain ?? 0,
    mid = o.market ?? 42;
  const dom = Buffer.alloc(2),
    m = Buffer.alloc(4);
  dom.writeUInt16LE(id);
  m.writeUInt32LE(mid);
  const mint = key(44);

  const [domain, db] = await derive("domain", dom);
  const [market, mb] = await derive("market", m);
  const [insuranceAuthority, ab] = await derive("ins_auth", m);
  const [insuranceVault, vb] = await derive(
    "ins_vault",
    m,
    Buffer.from(bytes(mint)),
  );
  const [insurance, ib] = await derive("ins", m);
  const source = key(45);
  const base = c.getTopUpInsuranceInstruction({
    funder: owner,
    domain,
    market,
    insurance,
    mint,
    insuranceAuthority,
    insuranceVault,
    source,
    amount: o.amount ?? 5n,
  });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  if (o.unsigned) accounts[0] = { address: owner.address, role: 0 };
  if (o.ro !== undefined) accounts[o.ro] = { ...accounts[o.ro], role: 0 };
  if (o.alias) {
    const [i, j] = o.alias;
    accounts[j] = { ...accounts[j], address: accounts[i].address };
  }
  if (o.extra !== undefined)
    accounts.push({ address: accounts[o.extra]?.address ?? key(71), role: 0 });
  const ix: Instruction = {
    programAddress: program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([
      Buffer.from(base.data),
      Buffer.alloc(o.suffix ?? 0, 0x41),
    ]).subarray(0, o.prefix),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    const clock = svm.getClock();
    clock.unixTimestamp = 42n;
    clock.slot = o.slot ?? 117n;
    svm.setClock(clock);
    fundLocalWallet(svm, payer.address, lamports(1_000_000_000n));
    fundLocalWallet(svm, owner.address, lamports(2_000_000n));
    function put(i: number, raw: ReadonlyUint8Array) {
      const size = o.size?.[0] === i ? o.size[1] : raw.length;
      const data = Buffer.alloc(size);
      Buffer.from(raw).copy(data);
      if (o.version === i) data[8] = 6;
      if (o.tag === i) data[0] ^= 1;
      if (o.stale === i && i <= 3) data[9] ^= 1;
      const space = BigInt(size);
      svm.setAccount({
        address: base.accounts[i].address,
        programAddress: o.wrongOwner === i ? key(51) : i < 4 ? program : token,
        executable: false,
        data,
        space,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
    put(
      1,
      c.getDomainEncoder().encode({
        version: 7,
        bump: db,
        id,
        mint: o.relation === 1 ? key(52) : mint,
        vault: key(50),
        vaultBump: 254,
        signerBump: 254,
        nextMarket: 77,
      }),
    );
    put(
      2,
      c.getMarketEncoder().encode({
        version: 7,
        bump: mb,
        domain: o.relation === 2 ? key(52) : domain,
        id: mid,
        crossEligible: 0,
        riskFeed: key(60),
        initialBps: 1000,
        maintenanceBps: 500,
      }),
    );
    put(
      3,
      c.getMarketInsuranceEncoder().encode({
        version: 7,
        bump: ib,
        market: o.relation === 3 ? key(52) : market,
        vault: o.relation === 6 ? key(52) : insuranceVault,
        vaultBump: o.stale === 6 ? vb ^ 1 : vb,
        signerBump: o.stale === 5 ? ab ^ 1 : ab,
        funded: o.funded ?? 4n,
        sequence: o.sequence ?? 12n,
      }),
    );
    put(
      4,
      getMintEncoder().encode({
        mintAuthority: null,
        supply: 10_000n,
        decimals: o.decimals ?? 6,
        isInitialized: true,
        freezeAuthority: null,
      }),
    );
    for (const i of [6, 7])
      put(
        i,
        getTokenEncoder().encode({
          mint: o.mint === i ? key(53) : mint,
          owner:
            o.authority === i
              ? key(54)
              : i === 6
                ? insuranceAuthority
                : owner.address,
          amount: i === 6 ? (o.balance ?? 11n) : (o.source ?? 9n),
          delegate: null,
          state: o.state?.[0] === i ? o.state[1] : 1,
          isNative: null,
          delegatedAmount: 0n,
          closeAuthority: null,
        }),
      );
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

const max = (1n << 64n) - 1n,
  cap = 1_000_000_000_000_000n;
await check("surplus");
await check("first", { funded: 0n, balance: 0n, sequence: 1n });
await check("exact", { balance: 4n, source: 5n });
await check("last", {
  sequence: max - 1n,
  balance: max - 5n,
  funded: cap - 5n,
});
await check("full", { amount: cap, funded: 0n, balance: 0n, source: cap });
await check("max-market", { domain: 65535, market: 4294967295 });
await check("zero", { amount: 0n });
await check("empty", { source: 0n });
await check("short", { source: 4n });
await check("deficit", { balance: 3n });
await check("cap", { funded: cap - 4n, balance: cap });
await check("funded-overflow", { funded: max, balance: max });
await check("vault-overflow", { balance: max - 4n });
await check("exhausted", { sequence: max });
await check("decimals", { decimals: 5 });
await check("unsigned", { unsigned: true });
await check("suffix", { suffix: 19 });
for (const amount of [
  1n,
  2n,
  255n,
  256n,
  4294967295n,
  4294967296n,
  cap - 4n,
  cap + 1n,
  max,
])
  await check("amount-" + amount, { amount, source: max });
for (let prefix = 0; prefix < 16; prefix++)
  await check("prefix-" + prefix, { prefix });
for (let count = 0; count < 9; count++)
  await check("accounts-" + count, { count });
for (const i of [1, 2, 3]) {
  await check("version-" + i, { version: i });
  await check("tag-" + i, { tag: i });
}
for (const i of [3, 6, 7]) await check("readonly-" + i, { ro: i });
for (const i of [1, 2, 3, 6]) await check("link-" + i, { relation: i });
for (const i of [1, 2, 3, 5, 6]) await check("bump-" + i, { stale: i });
for (const i of [6, 7]) {
  await check("mint-" + i, { mint: i });
  await check("authority-" + i, { authority: i });
  for (const state of [0, 2])
    await check("state-" + i + "-" + state, { state: [i, state] });
}
for (const [i, n] of [
  [1, 82],
  [2, 83],
  [3, 92],
  [4, 82],
  [6, 165],
  [7, 165],
]) {
  await check("owner-" + i, { wrongOwner: i });
  for (const size of [0, 7, n - 1, n + 1])
    await check("size-" + i + "-" + size, { size: [i, size] });
}
for (let j = 1; j < 9; j++)
  for (let i = 0; i < j; i++)
    await check("alias-" + i + "-" + j, { alias: [i, j] });
for (let extra = 0; extra < 10; extra++)
  await check("extra-" + extra, { extra });
