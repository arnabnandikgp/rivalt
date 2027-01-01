/** Signed initialization of market reserves on identical schema-7 clearing banks. */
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
import {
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
const zero = key(0),
  relay = key(211);
const fixture = (name: string) =>
  artifact(
    join(process.argv[3], name + ".so"),
    "onchain-lean/audit/market_reserves.sha256",
    name,
  );
const direct = fixture("market-reserves"),
  caller = fixture("market-reserves-caller");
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
  domain?: number;
  market?: number;
  version?: number;
  bump?: number;
  bind?: number;
  wrongOwner?: number;
  width?: [number, number];
  corrupt?: number;
  bad?: number;
  prefund?: number[];
  occupied?: number;
  payer?: bigint;
  ro?: number;
  unsigned?: boolean;
  alias?: [number, number];
  count?: number;
  prefix?: number;
  suffix?: number;
  extra?: number[];
  nested?: boolean;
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
    m = Buffer.alloc(4),
    lane = Buffer.alloc(2);
  dom.writeUInt16LE(id);
  m.writeUInt32LE(mid);
  const mint = key(44);
  const [protocol, pb] = await derive("cfg");
  const [domain, db] = await derive("domain", dom);
  const [market, mb] = await derive("market", m);
  const [insuranceAuthority] = await derive("ins_auth", m);
  const [insuranceVault] = await derive(
    "ins_vault",
    m,
    Buffer.from(bytes(mint)),
  );
  const [insurance] = await derive("ins", m);
  const [fees] = await derive("fee", m, lane);
  const [settlement] = await derive("settle", m, lane);
  const base = c.getInitializeMarketReservesInstruction({
    governance: owner,
    protocol,
    domain,
    market,
    mint,
    insuranceAuthority,
    insuranceVault,
    insurance,
    fees,
    settlement,
  });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  if (o.bad !== undefined)
    accounts[o.bad] = { ...accounts[o.bad], address: key(89) };
  if (o.ro !== undefined)
    accounts[o.ro] = { ...accounts[o.ro], role: o.ro === 0 ? 2 : 0 };
  if (o.unsigned) accounts[0] = { address: owner.address, role: 1 };
  if (o.alias) {
    const [i, j] = o.alias;
    accounts[j] = { ...accounts[j], address: accounts[i].address };
  }
  for (const i of o.extra ?? [])
    accounts.push({
      address: i < 12 ? accounts[i].address : key(123),
      role: 0,
    });
  if (o.nested) accounts.push({ address: program, role: 0 });
  const ix: Instruction = {
    programAddress: o.nested ? relay : program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([
      Buffer.from(base.data),
      Buffer.alloc(o.suffix ?? 0, 0x31),
    ]).subarray(0, o.prefix),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    if (o.nested) svm.addProgram(relay, caller);
    fundLocalWallet(svm, owner.address, lamports(o.payer ?? 1000000000n));
    fundLocalWallet(svm, payer.address, lamports(1000000000n));
    function put(i: number, address: Address, encoded: ArrayLike<number>) {
      const data = Buffer.alloc(
        o.width?.[0] === i ? o.width[1] : encoded.length,
        0xad,
      );
      Buffer.from(encoded).copy(data);
      if (o.corrupt === i) data[0] ^= 1;
      const space = BigInt(data.length);
      svm.setAccount({
        address,
        data,
        space,
        programAddress:
          o.wrongOwner === i ? key(98) : i === 4 ? token : program,
        executable: false,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
    const version = (i: number) => (o.version === i ? 6 : 7);
    const bump = (i: number, b: number) => (o.bump === i ? b ^ 1 : b);
    put(
      1,
      protocol,
      c.getProtocolEncoder().encode({
        version: version(1),
        bump: bump(1, pb),
        governance: o.bind === 1 ? key(91) : owner.address,
      }),
    );
    put(
      2,
      domain,
      c.getDomainEncoder().encode({
        version: version(2),
        bump: bump(2, db),
        id,
        mint: o.bind === 2 ? key(91) : mint,
        vault: key(80),
        vaultBump: 157,
        signerBump: 154,
        nextMarket: 50,
      }),
    );
    put(
      3,
      market,
      c.getMarketEncoder().encode({
        version: version(3),
        bump: bump(3, mb),
        id: mid,
        domain: o.bind === 3 ? key(91) : domain,
        crossEligible: 1,
        riskFeed: key(45),
        initialBps: 1000,
        maintenanceBps: 500,
      }),
    );
    put(
      4,
      mint,
      getMintEncoder().encode({
        mintAuthority: null,
        supply: 0n,
        decimals: 6,
        isInitialized: true,
        freezeAuthority: null,
      }),
    );
    for (const [i, addr] of [
      insuranceVault,
      insurance,
      fees,
      settlement,
    ].entries()) {
      const balance = BigInt(o.prefund?.[i] ?? 0);
      if (o.occupied === 6 + i) {
        const data = Buffer.alloc([165, 92, 69, 88][i], 0x21),
          space = BigInt(data.length);
        svm.setAccount({
          address: addr,
          data,
          space,
          programAddress: i === 0 ? token : program,
          executable: false,
          lamports: lamports(
            balance || svm.minimumBalanceForRentExemption(space),
          ),
        });
      } else if (balance) fundLocalWallet(svm, addr, lamports(balance));
    }
    return svm;
  }
  await compare(
    label,
    ix,
    bank,
    o.unsigned || o.count === 0 ? [] : [owner],
    pdas,
    12,
  );
}

await check("fresh");
await check("prefunded", { prefund: [1, 1, 1, 1] });
await check("extra", { extra: [12] });
for (let i = 0; i < 12; i++) {
  await check("extra " + i, { extra: [i] });
  if (i > 0) await check("bad " + i, { bad: i });
  if (i >= 1 && i <= 4) {
    await check("wrong owner " + i, { wrongOwner: i });
    await check("long " + i, { width: [i, 150] });
    await check("short " + i, { width: [i, 7] });
    if (i < 4) {
      await check("version " + i, { version: i });
      await check("bind " + i, { bind: i });
      await check("bump " + i, { bump: i });
    }
  }
  if (i === 0 || (i >= 6 && i <= 9)) await check("readonly " + i, { ro: i });
  if (i >= 6 && i <= 9) await check("occupied " + i, { occupied: i });
  for (let j = i + 1; j < 12; j++)
    await check("alias " + i + "/" + j, { alias: [i, j] });
}

const rent = [1488440, 1117600, 1000760, 1097280];
const total = rent.reduce((x, y) => x + y, 0);
for (const delta of [-1, 0, 1, 650239, 650240]) {
  await check("rent " + delta, { payer: BigInt(total + delta) });
}
for (let i = 0; i < 4; i++) {
  const part = rent.slice(0, i + 1).reduce((x, y) => x + y, 0);
  if (i < 3) await check("short " + i + "th rent", { payer: BigInt(part - 1) });
  await check("occupied top-up " + i, {
    prefund: [1, 1, 1, 1],
    occupied: i + 6,
  });
  await check("at " + i + "th rent", {
    prefund: rent.map((n, j) => (j === i ? n : 0)),
  });
}
for (let mask = 0; mask < 16; mask++) {
  const prefund = rent.map((n, i) => (mask & (1 << i) ? n - 1 : 0));
  await check("mix " + mask, { prefund });
}
for (let count = 0; count < 12; count++)
  await check("accounts " + count, { count });
for (let prefix = 0; prefix < 8; prefix++)
  await check("prefix " + prefix, { prefix });
await check("signature", { unsigned: true });
await check("ids", { domain: 65535, market: 4294967295 });
await check("suffix", { suffix: 12 });
await check("nested", { nested: true });
await check("nested invalid", { nested: true, bind: 1 });
await check("nested prefunded", { nested: true, prefund: [1, 1, 1, 1] });
await check("exact unchanged", { payer: 1n, prefund: rent });
await check("surplus unchanged", {
  payer: 1n,
  prefund: rent.map((x) => x + 1),
});
await check("one drained", {
  payer: 1n,
  prefund: rent.map((x, i) => x - (i === 3 ? 1 : 0)),
});
await check("two to one", {
  payer: 2n,
  prefund: rent.map((x, i) => x - (i === 3 ? 1 : 0)),
});
