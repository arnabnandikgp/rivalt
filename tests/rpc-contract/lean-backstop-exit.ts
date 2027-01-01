/** Signed backstop exit request on identical schema-7 clearing banks. */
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
  join(process.argv[3], "backstop_exit.so"),
  "onchain-lean/audit/backstop_exit.sha256",
  "backstop_exit",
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
  console.log(
    JSON.stringify({
      label,
      program: bytes(program),
      accounts: initial,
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

type Options = {
  now?: bigint;
  cooldown?: bigint;
  prior?: bigint;
  sequence?: bigint;
  reserved?: bigint;
  stress?: bigint;
  id?: number;
  market?: number;
  slots?: number;
  marginSize?: number;
  capacitySize?: number;
  capacityByte?: number;
  marginByte?: number;
  wrongOwner?: number;
  wrongKey?: number;
  unsigned?: boolean;
  readonly?: boolean;
  count?: number;
  duplicate?: [number, number];
  extra?: number;
  suffix?: number;
  prefix?: number;
};
const signedMax = (1n << 63n) - 1n;
const unsignedMax = (1n << 64n) - 1n;
async function test(label: string, o: Options = {}) {
  const id = Buffer.alloc(4),
    market = Buffer.alloc(4);
  id.writeUInt32LE(o.id ?? 371);
  market.writeUInt32LE(o.market ?? 691);
  const marginSeeds = [
    Buffer.from("margin"),
    Buffer.from(bytes(owner.address)),
    id,
  ];
  const [root, bump] = await getProgramDerivedAddress({
    programAddress: program,
    seeds: marginSeeds,
  });
  const margin = o.wrongKey === 1 ? key(142) : root;
  const seeds = [
    Buffer.from("backstop_cap"),
    Buffer.from(bytes(margin)),
    market,
  ];
  const [source, nonce] = await getProgramDerivedAddress({
    programAddress: program,
    seeds,
  });
  const capacity = o.wrongKey === 2 ? key(141) : source;
  const domain = key(15),
    position = key(16);
  const rootData = Buffer.alloc(1698);
  Buffer.from(
    c.getMarginEncoder().encode({
      version: 7,
      bump,
      domain,
      owner: owner.address,
      id: o.id ?? 371,
      mode: 0,
      kind: 2,
      homeShard: 0,
      closed: 0,
      cash: 700n,
      reserved: 21n,
      children: 1,
      sequence: 4n,
      delegate: key(18),
      delegateExpiry: 42n,
      delegateFlags: 0,
      slots: [],
      liquidationSession: 0n,
    }),
  ).copy(rootData);
  rootData.writeUInt32LE(o.slots ?? 0, 150);
  const capData = Buffer.from(
    c.getBackstopCapacityEncoder().encode({
      version: 7,
      bump: nonce,
      margin,
      position,
      market: o.market ?? 691,
      maxAbsBase: 49n,
      reservedBase: o.reserved ?? 7n,
      stressAtoms: o.stress ?? 88n,
      cooldownSeconds: o.cooldown ?? 20n,
      exitAfter: o.prior ?? 0n,
      active: 1,
      sequence: o.sequence ?? 7n,
    }),
  );
  assert.equal(capData.length, 127);
  if (o.marginByte !== undefined) rootData[o.marginByte] ^= 1;
  if (o.capacityByte !== undefined) capData[o.capacityByte] ^= 1;
  function witness(...parts: Buffer[]): Witness[] {
    const addr = createHash("sha256")
      .update(
        Buffer.concat([
          ...parts,
          Buffer.from(bytes(program)),
          Buffer.from("ProgramDerivedAddress"),
        ]),
      )
      .digest();
    if (!isOffCurveAddress(getAddressDecoder().decode(addr))) return [];
    return [
      { seeds: parts.map((p) => Array.from(p)), address: Array.from(addr) },
    ];
  }
  const pdas = [
    ...witness(
      ...marginSeeds.slice(0, 2),
      rootData.subarray(74, 78),
      rootData.subarray(9, 10),
    ),
    ...witness(
      ...seeds.slice(0, 2),
      capData.subarray(74, 78),
      capData.subarray(9, 10),
    ),
  ];
  const base = c.getRequestBackstopExitInstruction({ owner, margin, capacity });
  const accounts = [...base.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  if (o.unsigned) accounts[0] = { address: owner.address, role: 0 };
  if (o.readonly) accounts[2] = { address: capacity, role: 0 };
  if (o.duplicate) {
    const [i, j] = o.duplicate;
    accounts[i] = { address: accounts[j].address, role: accounts[i].role };
  }
  if (o.extra !== undefined)
    accounts.push({ address: accounts[o.extra]?.address ?? key(78), role: 0 });
  const ix: Instruction = {
    programAddress: program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([
      Buffer.from(base.data),
      Buffer.alloc(o.suffix ?? 0, 0x31),
    ]).subarray(0, o.prefix),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    const clock = svm.getClock();
    clock.unixTimestamp = o.now ?? 55n;
    svm.setClock(clock);
    fundLocalWallet(svm, payer.address, lamports(1_000_000_000n));
    fundLocalWallet(svm, owner.address, lamports(2_000_000n));
    function put(address: Address, raw: Buffer, n: number, slot: number) {
      const data = Buffer.alloc(n, 0x7b);
      raw.copy(data);
      const space = BigInt(n);
      svm.setAccount({
        address,
        programAddress: o.wrongOwner === slot ? key(71) : program,
        executable: false,
        data,
        space,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
    put(margin, rootData, o.marginSize ?? 1698, 1);
    put(capacity, capData, o.capacitySize ?? 127, 2);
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

await test("reserved");
await test("empty", { reserved: 0n, stress: 0n });
await test("extreme-ids", { market: 0xffffffff, id: 0xffffffff });
await test("zero-ids", { market: 0, id: 0 });
await test("suffix", { suffix: 23 });
await test("unsigned", { unsigned: true });
await test("readonly", { readonly: true });
for (const now of [
  -signedMax - 1n,
  -1n,
  0n,
  1n,
  signedMax - 20n,
  signedMax - 19n,
  signedMax,
])
  await test("now-" + now, { now });
for (const cooldown of [
  -signedMax - 1n,
  -1n,
  0n,
  1n,
  signedMax - 55n,
  signedMax - 54n,
  signedMax,
])
  await test("cooldown-" + cooldown, { cooldown });
for (const prior of [-signedMax - 1n, -1n, 1n, 55n, 56n, signedMax])
  await test("previous-" + prior, { prior });
for (const sequence of [0n, 1n, signedMax, unsignedMax - 1n, unsignedMax])
  await test("sequence-" + sequence, { sequence });
await test("priority", { prior: 1n, sequence: unsignedMax });
await test("last", {
  cooldown: signedMax,
  now: 0n,
  sequence: unsignedMax - 1n,
});
for (const count of [0, 1, 2]) await test("short-" + count, { count });
for (const prefix of [0, 1, 7]) await test("prefix-" + prefix, { prefix });
for (const extra of [0, 1, 2, 3]) await test("extra-" + extra, { extra });
for (const slot of [1, 2]) {
  await test("owner-" + slot, { wrongOwner: slot });
  await test("pda-" + slot, { wrongKey: slot });
  for (let j = 0; j < slot; ++j)
    await test("repeat-" + slot + "-" + j, { duplicate: [slot, j] });
}
for (const marginByte of [0, 8, 9, 10, 42, 74, 78, 79, 82])
  await test("margin-" + marginByte, { marginByte });
for (const capacityByte of [0, 8, 9, 10, 42, 74, 118])
  await test("capacity-" + capacityByte, { capacityByte });
for (const marginSize of [7, 8, 161, 162, 1697, 1699])
  await test("root-size-" + marginSize, { marginSize });
for (const capacitySize of [7, 8, 126, 128])
  await test("cap-size-" + capacitySize, { capacitySize });
for (const slots of [1, 15, 16, 17]) await test("slots-" + slots, { slots });
await test("extra-slots", { slots: 17, marginSize: 1794 });
