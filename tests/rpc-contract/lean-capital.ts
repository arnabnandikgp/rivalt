/** Signed maker capital operations on identical schema-7 clearing banks. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import {
  getU32Encoder,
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
const lean = artifact(
  process.argv[3],
  "onchain-lean/program/exit.sha256",
  "exit",
);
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
  [131, 132].map((n) => Keypair.fromSeed(new Uint8Array(32).fill(n))),
);
const domain = key(5),
  zero = key(0),
  max = (1n << 64n) - 1n;
const budget = {
  computeUnitLimit: 1_400_000,
  heapSize: 256 * 1024,
  loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
};
function resize(data: ArrayLike<number>, size: number) {
  const buf = Buffer.alloc(size, 0xa5);
  Buffer.from(data).copy(buf);
  return buf;
}

const fields = [
  "q",
  "basis",
  "checkpoint",
  "trading",
  "funding",
  "reservations",
  "openOrders",
] as const;
type Case = {
  slots?: number;
  due?: (typeof fields)[number];
  at?: number;
  negative?: boolean;
  session?: boolean;
  seq?: bigint;
  epoch?: bigint;
  count?: number;
  suffix?: number;
  readOnly?: 1 | 2;
  noSign?: boolean;
  repeated?: boolean;
  address?: 1 | 2;
  id?: number;
  cash?: bigint;
  held?: bigint;
  children?: number;
  badProgram?: 1 | 2;
  flip?: [1 | 2, number];
  marginId?: number;
};
const cases: [string, Case][] = [
  ["empty", {}],
  ["last counters", { seq: max - 1n, epoch: max - 1n }],
  ["maximum id", { id: 4294967295 }],
  ["margin stored number differs", { marginId: 9 }],
  ["sequence full", { seq: max }],
  ["epoch full", { epoch: max }],
  ["both full", { epoch: max, seq: max }],
  ["held before epoch", { held: 1n, epoch: max }],
  ["cash before sequence", { cash: 1n, seq: max }],
  ["cash", { cash: 1n }],
  ["reserved", { held: 1n }],
  ["child", { children: 1 }],
  ["last child", { children: 65535 }],
  ["not signed", { noSign: true }],
  ["same writable twice", { repeated: true }],
  ["inactive", { flip: [1, 214] }],
  ["registration version", { flip: [1, 8] }],
  ["registration discriminator", { flip: [1, 0] }],
  ["registration owner", { flip: [1, 46] }],
  ["margin link", { flip: [1, 78] }],
  ["domain", { flip: [1, 14] }],
  ["margin version", { flip: [2, 8] }],
  ["margin discriminator", { flip: [2, 0] }],
  ["margin owner", { flip: [2, 42] }],
  ["ordinary margin", { flip: [2, 79] }],
  ["already closed", { flip: [2, 82] }],
  ["trading debt", { slots: 16, due: "trading", at: 15, negative: true }],
  ["funding debt", { slots: 16, due: "funding", at: 15, negative: true }],
];
for (const i of [1, 2] as const)
  cases.push(
    ["wrong address " + i, { address: i }],
    ["read only " + i, { readOnly: i }],
    ["wrong program " + i, { badProgram: i }],
  );
for (const count of [0, 1, 2, 4]) cases.push(["count " + count, { count }]);
for (const suffix of [1, 7, 16, 127])
  cases.push(["suffix " + suffix, { suffix }]);
for (let slots = 0; slots <= 16; slots++) {
  cases.push(
    ["clear " + slots, { slots, seq: BigInt(10 + slots) }],
    ["session " + slots, { slots, session: true }],
  );
  for (const due of fields)
    if (slots > 0)
      cases.push([due + " " + slots, { slots: 16, due, at: slots - 1 }]);
}

for (const [label, o] of cases) {
  const id = o.id ?? 7;
  const rawId = getU32Encoder().encode(id);
  const ownerBytes = getAddressEncoder().encode(owner.address);
  const [canonicalReg, rb] = await getProgramDerivedAddress({
    programAddress: program,
    seeds: ["maker", rawId],
  });
  const [canonicalMargin, mb] = await getProgramDerivedAddress({
    programAddress: program,
    seeds: ["margin", ownerBytes, rawId],
  });
  const registration = o.address === 1 ? key(44) : canonicalReg;
  const margin = o.address === 2 ? key(45) : canonicalMargin;
  const reg = Buffer.from(
    c.getMakerRegistrationEncoder().encode({
      version: 7,
      bump: rb,
      id,
      domain,
      owner: owner.address,
      margin,
      producer: key(61),
      programData: key(62),
      approvedHash: new Uint8Array(32).fill(63),
      authorityEpoch: o.epoch ?? 10n,
      active: 1,
    }),
  );
  const slots = Array.from({ length: o.slots ?? 0 }, (_, i) => ({
    market: 2 * i + 1,
    q: 0n,
    basis: 0n,
    checkpoint: 0n,
    trading: 0n,
    funding: 0n,
    generation: max - BigInt(i),
    reservations: 0n,
    openOrders: 0,
  }));
  if (o.due && o.at !== undefined) {
    if (o.due === "openOrders") slots[o.at].openOrders = 1;
    else slots[o.at][o.due] = o.negative ? -1n : 1n;
  }
  const ma = resize(
    c.getMarginEncoder().encode({
      version: 7,
      bump: mb,
      domain,
      owner: owner.address,
      id: o.marginId ?? id,
      mode: 0,
      kind: 1,
      homeShard: 0,
      closed: 0,
      cash: o.cash ?? 0n,
      reserved: o.held ?? 0n,
      children: o.children ?? 0,
      sequence: o.seq ?? 17n,
      delegate: key(66),
      delegateExpiry: 888n,
      delegateFlags: 8,
      slots,
      liquidationSession: o.session ? 1n : 0n,
    }),
    1698,
  );
  assert.equal(reg.length, 215);
  if (o.flip) {
    const [i, offset] = o.flip;
    (i === 1 ? reg : ma)[offset] ^= 1;
  }
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    for (const a of [owner, payer])
      fundLocalWallet(svm, a.address, lamports(1000000000n));
    for (const [i, address, data] of [
      [1, registration, reg],
      [2, margin, ma],
    ] as const) {
      const space = BigInt(data.length);
      svm.setAccount({
        address,
        programAddress: o.badProgram === i ? key(91) : program,
        executable: false,
        space,
        data,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
    }
    return svm;
  }
  const a = bank(rust),
    b = bank(lean);
  const action = c.getRetireMakerInstruction({ owner, registration, margin });
  const accounts: NonNullable<Instruction["accounts"]>[number][] = [
    ...action.accounts,
  ];
  if (o.count === 4) accounts.push({ address: domain, role: 0 });
  if (o.noSign) accounts[0] = { address: owner.address, role: 0 };
  if (o.readOnly)
    accounts[o.readOnly] = { address: accounts[o.readOnly].address, role: 0 };
  if (o.repeated) accounts[2] = accounts[1];
  const ix: Instruction = {
    programAddress: program,
    accounts: accounts.slice(0, o.count ?? 3),
    data: resize(action.data, 8 + (o.suffix ?? 0)),
  };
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
    o.noSign || o.count === 0 ? [] : [owner],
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
  assert.equal(keys[msg.instructionHeaders[0].programAccountIndex], program);
  const { instructionData, instructionAccountIndices: indices } =
    msg.instructionPayloads[0];
  const {
    numSignerAccounts: sigs,
    numReadonlySignerAccounts: ro,
    numReadonlyNonSignerAccounts: rest,
  } = msg.header;
  function images(svm: LiteSVM) {
    return indices.map((i) => {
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
  const clock = a.getClock();
  const base = a.minimumBalanceForRentExemption(0n);
  const rate = a.minimumBalanceForRentExemption(1n) - base;
  assert.deepEqual(initial, images(b));
  function run(svm: LiteSVM) {
    const tx = svm.sendTransaction(getTransactionDecoder().decode(wire));
    const failed = tx instanceof FailedTransactionMetadata;
    const meta = failed ? tx.meta() : tx;
    const error = failed ? svmInstructionError(tx) : null;
    const cu = Number(meta.computeUnitsConsumed());
    assert(cu > 0 && cu <= budget.computeUnitLimit);
    assert.equal(meta.innerInstructions().flat().length, 0, label);
    assert.equal(
      meta.logs().filter((x) => x.startsWith("Program data: ")).length,
      0,
      label,
    );
    assert.equal(meta.returnData().data().length, 0, label);
    const post = images(svm);
    if (failed) assert.deepEqual(post, initial, label);
    return { cu, error, post };
  }
  const first = run(a),
    second = run(b);
  assert.deepEqual(second.error, first.error, label);
  assert.deepEqual(second.post, first.post, label);
  console.log(
    JSON.stringify({
      label,
      program: bytes(program),
      accounts: initial,
      slot: String(clock.slot),
      time: String(clock.unixTimestamp),
      base: Number(base),
      rate: Number(rate),
      ix: Array.from(instructionData),
      pdas: [
        {
          seeds: [[...Buffer.from("maker")], [...rawId], [rb]],
          address: bytes(canonicalReg),
        },
        {
          seeds: [
            [...Buffer.from("margin")],
            bytes(owner.address),
            [...rawId],
            [mb],
          ],
          address: bytes(canonicalMargin),
        },
      ],
      post: first.post,
      error: first.error,
      rust: first.cu,
      lean: second.cu,
      size: wire.length,
      keys: keys.length,
    }),
  );
}
