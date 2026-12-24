/** Signed GPR13 local journal. All keys and balances belong to one disposable genesis. */
import { execFileSync } from "node:child_process";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import {
  AccountRole as Role,
  address,
  lamports,
  getAddressDecoder,
  getBase58Decoder,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { getCreateAccountInstruction } from "@solana-program/system";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { Rpc } from "../../packages/indexer/src/rpc.js";
import { fixtureKey } from "./harness.js";
import { signBankTransaction } from "./v03-funding-bank.js";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";

const dir = process.env.RIVALT_RUN_DIR!,
  url = process.env.RIVALT_RPC_URL!;
assert(/^http:\/\/127\.0\.0\.1:\d+$/.test(url));
const rpc = new Rpc(url),
  tag = process.argv[2],
  [size, out] = tag.split("-").map(Number);
assert(size >= 120 && size <= 10000 && size % 4 === 0 && out <= size);
const file = dir + "/" + tag;
const programAddress = address(process.env.GPR13_ID!),
  payer = await Keypair.fromSecretKey(
    Uint8Array.from(JSON.parse(readFileSync(dir + "/payer.json", "utf8"))),
  );
const root = await fixtureKey("gpr13-root" + tag),
  keeper = await fixtureKey("gpr13-independent-keeper");
const save = (x: unknown) =>
  JSON.stringify(x, (_, v) => (typeof v === "bigint" ? String(v) : v));
const hash = (data: Buffer) => createHash("sha256").update(data).digest("hex");
const wait = (n: number) => new Promise((r) => setTimeout(r, n));
const u64 = (n: number) => {
  const b = Buffer.alloc(8);
  b.writeBigInt64LE(BigInt(n));
  return b;
};
const u16 = (n: number) => {
  const b = Buffer.alloc(2);
  b.writeUInt16LE(n);
  return b;
};
const numberAt = (b: Buffer, i: number) => Number(b.readBigUInt64LE(i));
const read = (k: Address) => ({ address: k, role: Role.READONLY_SIGNER });
const page = (k: Address) => ({ address: k, role: Role.WRITABLE });
const addr = (k: Keypair) => ({
  address: k.address,
  role: Role.WRITABLE_SIGNER,
});
const rent = BigInt(
  await rpc.call("getMinimumBalanceForRentExemption", [9600]),
);
const create = (k: Keypair) =>
  getCreateAccountInstruction({
    payer,
    newAccount: k,
    lamports: lamports(rent),
    space: 9600n,
    programAddress,
  });
const ledger = async () =>
  await rpc.call("getAccountInfo", [
    root.address,
    { encoding: "base64", commitment: "confirmed" },
  ]);
const state = async () => Buffer.from((await ledger()).value.data[0], "base64");
const describe = (b: Buffer) =>
  Array.from({ length: numberAt(b, 56) }, (_, i) => ({
    i,
    key: getAddressDecoder().decode(b, 640 + 35 * i),
    flag: b[672 + 35 * i],
  }));
function ix(
  actor: Keypair,
  op: number,
  rev: number,
  pg: ReturnType<typeof describe> = [],
  payload = Buffer.alloc(0),
): Instruction {
  return {
    programAddress,
    accounts: [
      read(actor.address),
      op === 0 ? addr(root) : page(root.address),
      ...pg.map((x) => page(x.key)),
    ],
    data: Buffer.concat([
      Buffer.from([op]),
      ...([0, 2].includes(op) ? [] : [u64(rev)]),
      ...pg.map((p) => u16(p.i)),
      payload,
    ]),
  };
}
type Offer = { ixs: Instruction[]; signers: Keypair[]; err?: number };
const records: {
  label: string;
  sig: string;
  slot: number;
  cu: number;
  bytes: number;
  keys: number;
  err: number;
  ms: number;
}[] = [];
const raw: string[] = [];
let nonce = 0;
async function burst(label: string, offers: Offer[]) {
  if (offers.length === 0) return;
  const block = (
    await rpc.call("getLatestBlockhash", [{ commitment: "confirmed" }])
  ).value;
  const txs = await Promise.all(
    offers.map(async (o) => {
      const signed = await signCanonicalInstructions(
        { getLatestBlockhash: async () => block },
        payer,
        o.ixs,
        {
          computeUnitLimit: 1399999 - (nonce++ % 50000),
          heapSize: 256 * 1024,
          loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
        },
        o.signers,
      );
      assert.equal(signed.transaction.version, 1);
      const wire = Buffer.from(signed.transaction.serialize());
      raw.push(wire.toString("base64"));
      return {
        sig: getBase58Decoder().decode(signed.transaction.signatures[0]),
        wire,
        err: o.err ?? 0,
      };
    }),
  );
  const started = Date.now();
  for (let j = 0; j < txs.length; j += 20)
    await Promise.all(
      txs.slice(j, j + 20).map(async (tx) => {
        assert.equal(
          await rpc.call("sendTransaction", [
            tx.wire.toString("base64"),
            { encoding: "base64", skipPreflight: true, maxRetries: 10 },
          ]),
          tx.sig,
        );
      }),
    );
  for (let j = 0; j < txs.length; j += 160) {
    const part = txs.slice(j, j + 160);
    while (true) {
      const s = (
        await rpc.call("getSignatureStatuses", [part.map((t) => t.sig)])
      ).value;
      if (s.every((x: any) => x && x.confirmationStatus !== "processed")) break;
      assert(Date.now() - started < 90000, label + " confirmation");
      await wait(80);
    }
  }
  const ms = Date.now() - started;
  for (let j = 0; j < txs.length; j += 20)
    await Promise.all(
      txs.slice(j, j + 20).map(async (tx) => {
        const r = await rpc.call("getTransaction", [
          tx.sig,
          {
            encoding: "json",
            maxSupportedTransactionVersion: 1,
            commitment: "confirmed",
          },
        ]);
        assert.equal(r.version, 1);
        assert.equal(r.transaction.signatures[0], tx.sig);
        const actual =
          r.meta.err?.InstructionError?.[1]?.Custom ?? (r.meta.err ? -1 : 0);
        assert.equal(
          actual,
          tx.err,
          save({
            label,
            actual,
            expected: tx.err,
            logs: r.meta.logMessages.slice(-5),
          }),
        );
        records.push({
          label,
          sig: tx.sig,
          slot: r.slot,
          cu: r.meta.computeUnitsConsumed,
          bytes: tx.wire.length,
          keys: r.transaction.message.accountKeys.length,
          err: actual,
          ms,
        });
      }),
    );
  console.log(label, txs.length, ms);
}
const one = (
  label: string,
  action: Instruction,
  who: Keypair = payer,
  err?: number,
) =>
  burst(label, [{ ixs: [action], signers: who === payer ? [] : [who], err }]);
const quote = async (price: number, index: number, peer = 1000) => {
  const s = await state();
  await one(
    "snapshot",
    ix(
      payer,
      2,
      0,
      [],
      Buffer.concat([price, index, peer, numberAt(s, 80)].map(u64)),
    ),
  );
};
const N = Math.ceil(size / 40);
function pack(k: number) {
  // Paired economic inputs only. The program derives every current and proposed amount.
  const changed = 2 * k + 1 < out;
  const q = changed ? (k % 17 === 16 ? 0 : [1, 2, 4][k % 3]) : 1;
  const kind =
    changed && k > 2 && q ? (k % 13 === 0 ? 2 : k % 19 === 0 ? 1 : 0) : 0;
  const shared = changed && k % 6 === 0 && 2 * k + 3 < out;
  const p = changed ? 96000 + ((k * 137) % 8000) : 100000,
    cp = changed ? ((k * 17) % 1000) - 500 : 0;
  const trade = changed ? (q ? ((k * 41) % 3000) - 1500 : -4000) : 0;
  const funding = changed ? (q ? ((k * 59) % 2000) - 1000 : 0) : 0;
  const long =
    (kind ? 210 : k % 4 === 3 ? 58 : 12) * q +
    (q ? 0 : 30) +
    (2 * k < out ? 1 : 0);
  const b = Buffer.alloc(24);
  b[0] = q;
  b[1] = kind;
  b[2] = Number(shared);
  b.writeUInt32LE(p, 4);
  [cp, trade, funding].forEach((x, i) => b.writeInt16LE(x, 8 + i * 2));
  [
    long,
    120 * Math.max(1, q),
    changed ? (k * 97) % 1000 : 0,
    changed ? (k * 61) % 1000 : 0,
    changed ? (k * 359) % 5000 : 0,
  ].forEach((x, i) => b.writeUInt16LE(x, 14 + i * 2));
  if (tag === "120-0") {
    b[1] = Number(k === 0);
    b.writeUInt16LE(k === 0 ? 32 : 12, 14);
    b.writeUInt16LE(1, 16);
  }
  return b;
}
await burst("init", [
  {
    ixs: [
      create(root),
      ix(payer, 0, 0, [], Buffer.concat([size, 11, 7].map(u64))),
    ],
    signers: [root],
  },
]);
const registrations: Offer[] = [];
for (let i = 0; i < N; i++) {
  const k = await fixtureKey("gpr13" + tag + "-page-" + i);
  const data = Buffer.concat(
    Array.from({ length: Math.min(20, size / 2 - 20 * i) }, (_, j) =>
      pack(20 * i + j),
    ),
  );
  const init = ix(payer, 1, 0, [{ key: k.address, i, flag: 0 }], data);
  registrations.push({
    ixs: [
      create(k),
      { ...init, accounts: [read(payer.address), page(root.address), addr(k)] },
    ],
    signers: [k],
  });
}
await burst("register", registrations);
assert.equal(numberAt(await state(), 48), N);
const views = async () => {
  const b = await state();
  return { rev: numberAt(b, 80), pages: describe(b), b };
};
const allPages = async () => {
  const out: Buffer[] = [];
  const s = await views();
  for (let i = 0; i < N; i += 75) {
    const a = await rpc.call("getMultipleAccounts", [
      s.pages.slice(i, i + 75).map((x) => x.key),
      { encoding: "base64", commitment: "confirmed" },
    ]);
    for (const row of a.value) {
      assert.equal(row.owner, programAddress);
      out.push(Buffer.from(row.data[0], "base64"));
    }
  }
  return out;
};
const initial = await allPages();
const digest = (ps: Buffer[]) =>
  hash(Buffer.concat(ps.map((p) => p.subarray(256))));
const projected: Buffer[][] = [];
const stages: string[] = [];
const lite: any[] = [];
const trace: number[][] = [];
async function mutation(kind: number, row: number, amount: number, pageNo = 0) {
  const s = await views(),
    k = s.pages[pageNo];
  const buf = Buffer.from(
    (
      await rpc.call("getAccountInfo", [
        k.key,
        { encoding: "base64", commitment: "confirmed" },
      ])
    ).value.data[0],
    "base64",
  );
  const ver = numberAt(buf, 56);
  await one(
    ["place", "cancel", "expire", "release", "deposit", "replace", "reduce"][
      kind
    ],
    ix(
      payer,
      4,
      s.rev,
      [k],
      Buffer.concat([Buffer.from([row, kind, amount]), u64(ver)]),
    ),
  );
  const after = await state();
  trace.push([
    kind,
    row,
    pageNo,
    ver,
    numberAt(after, 144),
    numberAt(after, 152),
  ]);
}
async function step(
  op: number,
  label: string,
  limit = N,
  who = keeper,
  recovered?: ReturnType<typeof describe>,
) {
  const s = await views();
  const work = (recovered ?? s.pages)
    .filter((x) => x.flag === (op === 3 ? 1 : op === 5 ? 2 : 3))
    .slice(0, limit);
  if (!work.length) return;
  const width = op === 5 ? 1 : op === 3 ? 2 : 4;
  const batch = [];
  for (let i = 0; i < work.length; i += width)
    batch.push({
      ixs: [ix(who, op, s.rev, work.slice(i, i + width))],
      signers: who === payer ? [] : [who],
    });
  await burst(label, batch);
}
async function fork(action: Instruction) {
  const batch = await rpc.call("getMultipleAccounts", [
    [payer.address, root.address],
    { encoding: "base64", commitment: "confirmed" },
  ]);
  const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgramFromFile(programAddress, "target/gpr13/gpr13_bank.so");
  const clock = svm.getClock();
  clock.slot = BigInt(batch.context.slot);
  svm.setClock(clock);
  for (const [i, k] of [payer.address, root.address].entries()) {
    const row = batch.value[i],
      data = Buffer.from(row.data[0], "base64");
    svm.setAccount({
      address: k,
      programAddress: address(row.owner),
      lamports: lamports(BigInt(row.lamports)),
      data,
      space: BigInt(data.length),
      executable: false,
    });
  }
  const current = () => {
    const a = svm.getAccount(root.address);
    assert(a.exists);
    return Buffer.from(a.data);
  };
  const before = current();
  const rollback = svm.sendTransaction(
    (await signBankTransaction(svm, payer, [action, action], [keeper])).tx,
  );
  assert(
    rollback instanceof FailedTransactionMetadata &&
      rollback.toString().includes("13006"),
    rollback.toString(),
  );
  assert.deepEqual(current(), before);
  const success = svm.sendTransaction(
    (await signBankTransaction(svm, payer, [action], [keeper])).tx,
  );
  assert(!(success instanceof FailedTransactionMetadata), success.toString());
  const expected = current();
  return async () => {
    const b = await state();
    assert.deepEqual(b, expected);
    lite.push({
      rollback: 13006,
      cu: Number(success.computeUnitsConsumed()),
      hash: hash(b),
    });
  };
}
async function finalize() {
  const end = Date.now();
  for (let i = 0; i < records.length; i += 180) {
    const sigs = records.slice(i, i + 180).map((x) => x.sig);
    while (true) {
      const st = (
        await rpc.call("getSignatureStatuses", [
          sigs,
          { searchTransactionHistory: true },
        ])
      ).value;
      if (
        st.every(
          (s: any, j: number) =>
            s?.confirmationStatus === "finalized" &&
            (s.err?.InstructionError?.[1]?.Custom ?? 0) === records[i + j].err,
        )
      )
        break;
      assert(Date.now() - end < 90000);
      await wait(350);
    }
  }
  assert.equal(new Set(records.map((x) => x.sig)).size, records.length);
  writeFileSync(file + "-messages.txt", raw.join("\n"));
}
if (tag === "120-0") {
  const observations = [];
  for (const [price, label, code] of [
    [102100, "one lot short", 13011],
    [70000, "weak survivor", 13012],
    [65000, "maker deficit", 13014],
    [100000, "recovered", 13010],
  ] as const) {
    await quote(price, 0);
    if (code !== 13014) await step(3, "read " + label);
    const s = await views();
    const saved = await allPages();
    await one(
      label,
      ix(keeper, code === 13014 ? 3 : 5, s.rev, [s.pages[0]]),
      keeper,
      code,
    );
    assert.deepEqual(s.b, await state());
    const after = await allPages();
    assert.deepEqual(saved, after);
    assert.equal(digest(after), digest(initial));
    assert.equal(numberAt(s.b, 64), 1);
    assert.equal(numberAt(s.b, 152), 0);
    const field = (j: number) => Number(s.b.readBigInt64LE(j) / 1000000000000n);
    observations.push({
      price,
      code,
      gross: field(288),
      gap: field(304),
      collected: field(320),
      quantities: [336, 352, 368, 384].map((j) => numberAt(s.b, j)),
      hash: hash(s.b),
    });
  }
  await finalize();
  writeFileSync(
    file + "-holds.json",
    save({ observations, records, digest: digest(initial) }),
  );
  console.log("finalized holds", tag, records.length);
  process.exit(0);
}
if (size === 500 && (out === 500 || out === 0)) {
  await quote(out === 0 ? 87990 : 100000, 0);
  await step(3, "ordinary review");
  const solvent = await views();
  await one(
    out === 0 ? "insurance sufficient" : "no deficit",
    ix(keeper, 5, solvent.rev, [solvent.pages[0]]),
    keeper,
    13010,
  );
  if (out === 500) {
    await quote(70000, 1000, -2000);
    const peer = await views();
    await one(
      "peer debit",
      ix(keeper, 3, peer.rev, [peer.pages[0]]),
      keeper,
      13014,
    );
  }
}
await quote(70000, 1000);
const first = await views();
await step(3, "first scan", 2, payer);
await one(
  "wrong page",
  ix(keeper, 3, first.rev, [{ ...first.pages[1], i: 2 }]),
  keeper,
  13004,
);
await one("premature", ix(keeper, 6, first.rev), keeper, 13008);
await one(
  "duplicate review",
  ix(keeper, 3, first.rev, [first.pages[0]]),
  keeper,
  13008,
);
await one(
  "authority",
  ix(keeper, 2, 0, [], Buffer.concat([71000, 1000, 1000, 1].map(u64))),
  keeper,
  13002,
);
await quote(70000, 1000, 2000);
await one("stale", ix(keeper, 3, first.rev, [first.pages[2]]), keeper, 13007);
await step(3, "restart", 2, payer);
await mutation(0, 1, 2);
const discovered = JSON.parse(
  execFileSync(
    process.execPath,
    ["tests/rpc-contract/gpr13-discover.mjs", url, root.address],
    { encoding: "utf8" },
  ),
);
assert.deepEqual(
  discovered,
  first.pages.filter((p) => p.i !== 1),
);
await step(3, "review while reserved", N, keeper, discovered);
await one(
  "reserve blocks",
  ix(keeper, 5, first.rev + 1, [first.pages[0]]),
  keeper,
  13009,
);
await mutation(5, 1, 1);
await mutation(1, 1, 0);
await mutation(0, 1, 2);
await mutation(2, 1, 0);
await mutation(3, 1, 1);
await mutation(4, 0, 1);
await mutation(6, 0, 0);
await step(3, "coalesced recheck");
await step(5, "speculative", 1);
await mutation(4, 2, 1, N - 1);
await one("stale plan", ix(keeper, 6, first.rev + 1), keeper, 13008);
// Optional native liveness control. Change every page during a review.
// Then force four misses at a separately submitted final instruction.
const activity: number[][] = [];
if (process.env.GPR13_CHURN === "1") {
  assert.equal(tag, "10000-10000");
  await quote(70000, 1000, 2000);
  const s = await views();
  const images = await allPages();
  const racers: Offer[] = [],
    cancellations: Offer[] = [];
  for (const p of s.pages) {
    const buf = images[p.i],
      seq = numberAt(buf, 56);
    let j = 1;
    while (buf.readBigInt64LE(256 + 224 * j) === 0n) j += 2;
    const edit = (kind: number, version: number): Offer => ({
      ixs: [
        ix(
          payer,
          4,
          s.rev,
          [p],
          Buffer.concat([Buffer.from([j, kind, 1]), u64(version)]),
        ),
      ],
      signers: [],
    });
    const scan: Offer = { ixs: [ix(keeper, 3, s.rev, [p])], signers: [keeper] };
    racers.push(...(p.i % 2 ? [edit(0, seq), scan] : [scan, edit(0, seq)]));
    cancellations.push(edit(1, seq + 1));
  }
  await burst("competing", racers);
  const outstanding = numberAt(await state(), 144);
  await step(3, "race repair");
  await one(
    "race reservations",
    ix(keeper, 5, s.rev, [s.pages[0]]),
    keeper,
    13009,
  );
  await burst("clear active", cancellations);
  assert.equal(numberAt(await state(), 144), N);
  activity.push([outstanding, N]);
  for (let round = 0; round < 4; round++) {
    await step(3, "late repair");
    await step(5, "late plan");
    assert.equal(numberAt(await state(), 152), N);
    await mutation(0, 3, 1);
    const changed = await state();
    assert.equal(numberAt(changed, 152), 0);
    assert.equal(numberAt(changed, 144), 1);
    await one("missed seal", ix(keeper, 6, s.rev), keeper, 13008);
    await mutation(1, 3, 0);
    activity.push([N, numberAt(changed, 152), numberAt(changed, 144)]);
  }
}
for (let generation = 1; generation <= 2; generation++) {
  if (generation === 2) await quote(24000, -500, 3000);
  await step(3, "scan " + generation);
  const clean = await views();
  assert.equal(numberAt(clean.b, 144), 0);
  await step(5, "plan " + generation);
  const ready = await views();
  assert.equal(numberAt(ready.b, 152), N);
  const close = ix(keeper, 6, ready.rev);
  const compare = await fork(close);
  await burst("rollback " + generation, [
    { ixs: [close, close], signers: [keeper], err: 13006 },
  ]);
  assert.deepEqual(await state(), ready.b);
  await one("seal " + generation, close, keeper);
  await compare();
  stages.push((await state()).toString("base64"));
  await one("repeat " + generation, close, keeper, 13006);
  await step(7, "project " + generation);
  assert.equal(numberAt(await state(), 64), 3);
  const snap = await allPages();
  projected.push(snap);
}
await finalize();
writeFileSync(
  file + "-native.json",
  save({
    size,
    out,
    programAddress,
    root: root.address,
    rent,
    trace,
    activity,
    discovered: discovered.length,
    lite,
    stages,
    records,
    digests: [initial, ...projected].map(digest),
    initial: initial.map((b) => b.toString("base64")),
    projected: projected.map((ps) => ps.map((b) => b.toString("base64"))),
  }),
);
console.log("finalized", tag, records.length);
