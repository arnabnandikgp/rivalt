/** Signed GPR15 local journal. All keys and balances belong to one disposable genesis. */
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
import {
  getTransferSolInstruction,
  getCreateAccountInstruction,
} from "@solana-program/system";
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
assert(size >= 120 && size <= 25000 && size % 4 === 0 && out <= size);
const file = dir + "/" + tag;
const programAddress = address(process.env.GPR15_ID!),
  payer = await Keypair.fromSecretKey(
    Uint8Array.from(JSON.parse(readFileSync(dir + "/payer.json", "utf8"))),
  );
const root = await fixtureKey("gpr15-root" + tag),
  keeper = await fixtureKey("gpr15-independent-keeper");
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
const mode = process.env.GPR15_MODE ?? "normal";
assert(
  [
    "normal",
    "rolling",
    "workers",
    "serial",
    "live",
    "stair",
    "route",
    "active",
    "early",
  ].includes(mode),
);
const rootRent = BigInt(
  await rpc.call("getMinimumBalanceForRentExemption", [32768]),
);
const rent = BigInt(
  await rpc.call("getMinimumBalanceForRentExemption", [9600]),
);
const create = (k: Keypair) =>
  getCreateAccountInstruction({
    payer,
    newAccount: k,
    lamports: lamports(k === root ? rootRent : rent),
    space: k === root ? 32768n : 9600n,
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
    key: getAddressDecoder().decode(b, 1920 + 48 * i),
    flag: b[1952 + 48 * i],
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
      op === 0
        ? addr(root)
        : [11, 12].includes(op) && mode !== "serial"
          ? { address: root.address, role: Role.READONLY }
          : page(root.address),
      ...pg.map((x) => page(x.key)),
    ],
    data: Buffer.concat([
      Buffer.from([op]),
      ...([0, 2, 15].includes(op) ? [] : [u64(rev)]),
      ...pg.map((p) => u16(p.i)),
      payload,
    ]),
  };
}
type Offer = {
  ixs: Instruction[];
  signers: Keypair[];
  fee?: Keypair;
  err?: number;
};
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
        o.fee ?? payer,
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
  if (label === "interrupted") {
    writeFileSync(
      file + "-original.json",
      save({
        genesis: await rpc.call("getGenesisHash", []),
        sig: txs[0].sig,
        wire: txs[0].wire.toString("base64"),
        market: root.address,
      }),
    );
  }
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
const stairs = Array.from({ length: 32 }, (_, i) =>
  Math.round(80000 * 0.92 ** i),
);
const extra: Record<string, unknown> = {};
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
  if (mode === "stair") {
    const cash = k % 32 === 0 ? 12000 : 100000 - stairs[k % 32] - 20;
    b.writeUInt16LE(Math.floor(cash / 1000), 14);
    b.writeUInt16LE(cash % 1000, 18);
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
  const k = await fixtureKey("gpr15" + tag + "-page-" + i);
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
  hash(
    Buffer.concat(
      ps.map((p) => Buffer.concat([p.subarray(256, 9216), Buffer.alloc(384)])),
    ),
  );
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
    [
      "place",
      "cancel",
      "expire",
      "release",
      "deposit",
      "replace",
      "reduce",
      "transfer",
      "insurance",
      "credit",
    ][kind],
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
    .filter((x) => x.flag === 1)
    .slice(0, limit);
  if (!work.length) return;
  const width = 2;
  const batch = [];
  for (let i = 0; i < work.length; i += width)
    batch.push({
      ixs: [ix(who, op, s.rev, work.slice(i, i + width))],
      signers: who === payer ? [] : [who],
    });
  await burst(label, batch);
}
async function fork(actions: Instruction[], keys: Address[]) {
  const all = [payer.address, root.address, ...keys];
  const batch = await rpc.call("getMultipleAccounts", [
    all,
    { encoding: "base64", commitment: "confirmed" },
  ]);
  const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgramFromFile(programAddress, "target/gpr15/gpr15_bank.so");
  const clock = svm.getClock();
  clock.slot = BigInt(batch.context.slot);
  svm.setClock(clock);
  for (const [i, k] of all.entries()) {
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
  const current = () =>
    all.slice(1).map((key) => {
      const a = svm.getAccount(key);
      assert(a.exists);
      return Buffer.from(a.data);
    });
  const before = current();
  const rollback = svm.sendTransaction(
    (
      await signBankTransaction(
        svm,
        payer,
        [...actions, actions.at(-1)!],
        [keeper],
      )
    ).tx,
  );
  assert(
    rollback instanceof FailedTransactionMetadata &&
      rollback.toString().includes("14006"),
    rollback.toString(),
  );
  assert.deepEqual(current(), before);
  const success = svm.sendTransaction(
    (await signBankTransaction(svm, payer, actions, [keeper])).tx,
  );
  assert(!(success instanceof FailedTransactionMetadata), success.toString());
  const expected = current();
  return async () => {
    const b = await state();
    const read = await rpc.call("getMultipleAccounts", [
      all.slice(1),
      { encoding: "base64", commitment: "confirmed" },
    ]);
    assert.deepEqual(
      read.value.map((x: any) => Buffer.from(x.data[0], "base64")),
      expected,
    );
    assert.deepEqual(b, expected[0]);
    lite.push({
      compared: expected.length,
      rollback: 14006,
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
async function normalize(e: number, indices: number[], label: string) {
  const s = await views(),
    txs: Offer[] = [];
  for (let j = 0; j < indices.length; j += 3) {
    const list = indices.slice(j, j + 3).map((i) => s.pages[i]);
    txs.push({ ixs: [ix(keeper, 7, s.rev, list, u64(e))], signers: [keeper] });
  }
  await burst(label, txs);
}
const snapshots: string[] = [];
const activity: number[][] = [];
async function commit(e: number) {
  const s = await views();
  const dirty = s.pages.filter((x) => x.flag === 1);
  assert(dirty.length <= 1);
  const close = ix(keeper, 6, s.rev);
  const actions = dirty.length ? [ix(keeper, 3, s.rev, dirty), close] : [close];
  const compare = await fork(
    actions,
    dirty.map((x) => x.key),
  );
  await burst("rollback " + e, [
    { ixs: [...actions, close], signers: [keeper], err: 14006 },
  ]);
  assert.deepEqual(await state(), s.b);
  await burst("seal " + e, [{ ixs: actions, signers: [keeper] }]);
  await compare();
  const after = await state();
  assert.equal(numberAt(after, 608), e);
  assert.equal(numberAt(after, 64), 2);
  assert.equal(numberAt(after, 640 + 320 * ((e - 1) % 4) + 288), 0);
  stages.push(after.toString("base64"));
  await one("repeat " + e, close, keeper, 14006);
}
const indices = Array.from({ length: N }, (_, i) => i);
const finishGeneration = async (e: number, skip: number[] = []) => {
  await normalize(
    e,
    indices.filter((i) => !skip.includes(i)).reverse(),
    "normalize " + e,
  );
  const s = await views();
  assert.equal(numberAt(s.b, 640 + 320 * ((e - 1) % 4) + 288), N);
  snapshots.push(s.b.toString("base64"));
  projected.push(await allPages());
};
async function saveRun(discovered: number) {
  await finalize();
  writeFileSync(
    file + "-native.json",
    save({
      size,
      out,
      mode,
      programAddress,
      root: root.address,
      rent,
      rootRent,
      trace,
      activity,
      extra,
      discovered,
      lite,
      stages,
      snapshots,
      records,
      digests: [initial, ...projected].map(digest),
      initial: initial.map((b) => b.toString("base64")),
      projected: projected.map((ps) => ps.map((b) => b.toString("base64"))),
    }),
  );
  console.log("finalized", tag, mode, records.length);
}

if (mode === "stair") {
  assert.equal(tag, "500-0");
  for (let e = 1; e <= 32; e++) {
    await quote(stairs[e - 1], 0);
    await step(3, "scan " + e);
    if (e > 4) {
      const h = await views();
      if (e === 5 || e === 17 || e === 32) {
        await one("history full", ix(keeper, 6, h.rev), keeper, 14016);
        assert.deepEqual(await state(), h.b);
      }
      await finishGeneration(e - 4);
    }
    await commit(e);
  }
  for (let e = 29; e <= 32; e++) await finishGeneration(e);
  await saveRun(0);
  process.exit(0);
}
if (size === 500 && (out === 500 || out === 0)) {
  await quote(out === 0 ? 87990 : 100000, 0);
  await step(3, "ordinary review");
  const solvent = await views();
  await one(
    out === 0 ? "insurance sufficient" : "no deficit",
    ix(keeper, 6, solvent.rev),
    keeper,
    14010,
  );
  if (out === 500) {
    await quote(70000, 1000, -2000);
    const peer = await views();
    await one(
      "peer debit",
      ix(keeper, 3, peer.rev, [peer.pages[0]]),
      keeper,
      14014,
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
  14004,
);
await one("premature", ix(keeper, 6, first.rev), keeper, 14008);
await one(
  "duplicate review",
  ix(keeper, 3, first.rev, [first.pages[0]]),
  keeper,
  14008,
);
await one(
  "authority",
  ix(keeper, 2, 0, [], Buffer.concat([71000, 1000, 1000, 1].map(u64))),
  keeper,
  14002,
);
await quote(70000, 1000, 2000);
await one("stale", ix(keeper, 3, first.rev, [first.pages[2]]), keeper, 14007);
await step(3, "restart", 2, payer);
await mutation(0, 1, 2);
const discovered = JSON.parse(
  execFileSync(
    process.execPath,
    ["tests/rpc-contract/gpr14-discover.mjs", url, root.address],
    { encoding: "utf8" },
  ),
);
assert.deepEqual(
  discovered,
  first.pages.filter((p) => p.i !== 1),
);
await step(3, "review while reserved", N, keeper, discovered);
await one("reserve blocks", ix(keeper, 6, first.rev + 1), keeper, 14009);
await mutation(5, 1, 1);
await mutation(1, 1, 0);
await mutation(0, 1, 2);
await mutation(2, 1, 0);
await mutation(3, 1, 1);
await mutation(4, 0, 1);
await mutation(6, 0, 0);
await step(3, "coalesced recheck");

await mutation(4, 2, 1, N - 1);
await one("stale plan", ix(keeper, 6, first.rev + 1), keeper, 14008);
// Optional native liveness control. Change every page during a review.
// Then force four misses at a separately submitted final instruction.

if (mode === "active") {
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
  await one("race reservations", ix(keeper, 6, s.rev), keeper, 14009);
  await burst("clear active", cancellations);
  assert.equal(numberAt(await state(), 144), N);
  activity.push([outstanding, N]);
  for (let round = 0; round < 4; round++) {
    await step(3, "late repair");

    assert.equal(numberAt(await state(), 144), 0);
    await mutation(0, 3, 1);
    const changed = await state();
    assert.equal(numberAt(changed, 152), 0);
    assert.equal(numberAt(changed, 144), 1);
    await one("missed seal", ix(keeper, 6, s.rev), keeper, 14008);
    await mutation(1, 3, 0);
    activity.push([N, numberAt(changed, 152), numberAt(changed, 144)]);
  }
}
if (mode === "live") {
  const h = await views();
  // Prove that crossing a classification boundary cannot retain review work.
  const open = (lo: number, hi: number, rev: number) =>
    ix(payer, 15, 0, [], Buffer.concat([lo, 1000, 2000, rev, hi].map(u64)));
  await one("wide", open(50000, 110000, h.rev));
  let v = await views();
  await one("boundary", ix(keeper, 3, v.rev, [v.pages[0]]), keeper, 14021);
  assert.deepEqual(await state(), v.b);
  const extended = process.env.GPR15_EXTENDED === "1";
  const width = extended ? 10000 : out === 0 ? 500 : 1;
  const rounds = extended ? 20 : 5;
  if (extended) {
    await one("pre-funding", open(60000, 80000, v.rev));
    await step(3, "old index", 8);
    const old = await views();
    await quote(70000, 999, 2000);
    v = await views();
    assert.equal(numberAt(v.b, 144), N);
    await one(
      "old funding",
      ix(keeper, 3, old.rev, [old.pages[8]]),
      keeper,
      14007,
    );
  }
  const start = 70000 - width;
  await one("interval", open(start, 70000 + width, v.rev));
  const replace = async (px: number, err?: number) => {
    const u = await views();
    const slide = ix(payer, 14, u.rev, [], u64(px));
    await one(err ? "outside" : "move", slide, payer, err);
    const b = await state();
    if (err) assert.deepEqual(b, u.b);
    else {
      assert.equal(numberAt(b, 144), numberAt(u.b, 144));
      assert.equal(numberAt(b, 88), numberAt(u.b, 88));
    }
    const totals = [288, 304, 320].map((off) =>
      ((b.readBigInt64LE(off + 8) << 64n) + b.readBigUInt64LE(off)).toString(),
    );
    return [numberAt(b, 144), px, numberAt(b, 80), ...(extended ? totals : [])];
  };
  const data = [];
  for (let j = 0; j < rounds; j++) {
    await step(3, "band scan", Math.ceil(N / rounds));
    data.push(await replace(j % 2 ? start : 70000 + width));
    if (j === 1) {
      await mutation(0, 3, 1);
      await mutation(1, 3, 0);
    }
  }
  await step(3, "band scan");
  await replace(extended ? 81000 : 71000, 14021);
  data.push(await replace(70000));
  extra.moves = data;
}
await commit(1);
let s1 = await views();
await one(
  "untouched writer",
  ix(
    payer,
    4,
    s1.rev,
    [s1.pages[0]],
    Buffer.concat([
      Buffer.from([0, 4, 1]),
      u64(mode === "active" ? 18 : mode === "live" ? 10 : 8),
    ]),
  ),
  payer,
  14016,
);
const slice = (
  actor: Keypair,
  rev: number,
  i: number,
  e: number,
  first: number,
  count: number,
) =>
  ix(
    actor,
    11,
    rev,
    [s1.pages[i]],
    Buffer.concat([u64(e), Buffer.from([first, count])]),
  );
const agents: Keypair[] = [];
async function readRisk(label: string, price = 24000) {
  const s = await views();
  const before = await state();
  await burst(
    label,
    s.pages.map((p, j) => {
      const fee = agents[j % agents.length];
      return { ixs: [ix(fee, 12, s.rev, [p])], signers: [], fee };
    }),
  );
  assert.deepEqual(before, await state());
  const ps = await allPages();
  return ps.map((p) => {
    assert.equal(numberAt(p, 9512), s.rev);
    assert.equal(numberAt(p, 9520), 1);
    assert.equal(numberAt(p, 9528), numberAt(p, 56));
    assert.equal(numberAt(p, 9536), price * 1e9);
    return numberAt(p, 9504);
  });
}

if (mode === "workers" || mode === "serial") {
  const width = Number(process.env.GPR15_KEEPERS ?? 4);
  assert([1, 2, 4, 8].includes(width));
  extra.width = width;
  for (let j = 0; j < width; j++)
    agents.push(await fixtureKey("agent-" + tag + "-" + j));
  await burst(
    "fund keepers",
    agents.map((k) => ({
      ixs: [
        getTransferSolInstruction({
          source: payer,
          destination: k.address,
          amount: 100000000n,
        }),
      ],
      signers: [],
    })),
  );
  if (process.env.GPR15_REBOUND === "1") {
    await quote(200000, 2000, 3000);
    extra.rebound = await readRisk("rebound pending", 200000);
    s1 = await views();
  }
  const first = slice(agents[0], s1.rev, 0, 1, 8, 1);
  await burst("interrupted", [{ ixs: [first], fee: agents[0], signers: [] }]);
  const resumed = JSON.parse(
    execFileSync(
      process.execPath,
      [
        "tests/rpc-contract/gpr15-resume.mjs",
        url,
        file + "-original.json",
        programAddress,
      ],
      { encoding: "utf8" },
    ),
  );
  const todo: number[][] = resumed.todo;
  assert.equal(todo.length, N);
  assert.deepEqual(todo[0], [1, 0, 256, 10]);
  assert.equal(
    resumed.landed,
    records.find((x) => x.label === "interrupted")!.slot,
  );
  extra.resumed = [resumed.landed, todo.length, todo[0][2]];
  await one(
    "duplicate group",
    slice(keeper, s1.rev, 0, 1, 8, 1),
    keeper,
    14016,
  );
  await one("future group", slice(keeper, s1.rev, 0, 2, 0, 1), keeper, 14016);
  // Leave one partially updated page, and one inactive page, for G2.
  const tasks = todo.slice(1, -1).map(([e, i, mask, count]) => {
    assert.equal(mask, 0);
    const fee = agents[i % width];
    return { fee, signers: [], ixs: [slice(fee, s1.rev, i, e, 0, count)] };
  });
  await burst("background", tasks);
  assert.deepEqual(await state(), s1.b);
  const ps = await allPages();
  assert.equal(numberAt(ps[0], 72), 256);
  assert.equal(numberAt(ps.at(-1)!, 72), 0);
  for (let j = 1; j < N - 1; j++)
    assert.equal(numberAt(ps[j], 72), (1 << (numberAt(ps[j], 48) / 4)) - 1);
  // Finish disjoint partial prefixes and compare their economic bytes after final folding.
  extra.intermediate = digest(ps);
}
if (mode === "route" || mode === "rolling") {
  assert.equal(tag, "500-500");
  const route = (code: number, seq: number) =>
    ix(
      payer,
      10,
      s1.rev,
      [s1.pages[0]],
      Buffer.concat([Buffer.from([code]), u64(seq)]),
    );
  await one("raw route", route(1, 8), payer, 14016);
  const unit = Number(process.env.GPR15_GROUPS ?? 1);
  assert([0, 1, 2, 4, 5, 10].includes(unit));
  const width = unit || 1;
  const first = Math.min(8, 10 - width);
  extra.unit = unit;
  const pair = slice(keeper, s1.rev, 0, 1, first, width);
  const before = await allPages();
  await burst("touch rollback", [
    { ixs: [pair, route(1, 8)], signers: [keeper], err: 14007 },
  ]);
  assert.deepEqual(await state(), s1.b);
  assert.deepEqual(await allPages(), before);
  if (!unit) await one("preapply", pair, keeper);
  const observed = [];
  const moves = [1, 1, 0, 2, 1, 1, 0];
  const positions = [1, 2, 1, -1, 0, 1, 0];
  for (let j = 0; j < moves.length; j++) {
    const action = route(moves[j], 9 + j);
    if (!j)
      await burst("touch buy", [
        unit
          ? { ixs: [pair, action], signers: [keeper] }
          : { ixs: [action], signers: [] },
      ]);
    else
      await one(
        ["", "increase", "reduce route", "reverse", "cover", "buy", "sell"][j],
        action,
      );
    const ps = await allPages(),
      p = ps[0];
    assert.deepEqual(ps.slice(1), before.slice(1));
    assert.equal(numberAt(p, 72), ((1 << width) - 1) << first);
    assert.equal(numberAt(await state(), 256), (j + 1) * 1e12);
    observed.push(
      [32, 33].map((k, side) => {
        const a = 256 + 224 * k;
        const q = p.readBigInt64LE(a);
        assert.equal(q, BigInt(positions[j] * (1 - 2 * side)));
        return [
          q,
          p.readBigInt64LE(a + 16),
          p.readBigInt64LE(a + 64),
          p.readBigInt64LE(a + 80),
          p.readBigInt64LE(240 + side * 8),
        ];
      }),
    );
  }
  extra.observed = observed;
  // The earlier group cannot be charged twice. Only the remaining groups are materialized.
  await normalize(1, [0], "finish page");
  if (process.env.GPR15_ORDERS === "1") {
    // One continuing long on the updated page. Other pages have not applied G1.
    await mutation(0, 6, 1);
    await mutation(5, 6, 2);
    const snapshot = await allPages();
    const saved = await state();
    const release = ix(
      payer,
      4,
      s1.rev,
      [s1.pages[0]],
      Buffer.concat([Buffer.from([6, 3, 1]), u64(numberAt(snapshot[0], 56))]),
    );
    await one("reserved release", release, payer, 14009);
    assert.deepEqual(await state(), saved);
    assert.deepEqual(await allPages(), snapshot);
    assert.deepEqual(snapshot.slice(1), before.slice(1));
    await mutation(1, 6, 0);
    await mutation(0, 6, 1);
    await mutation(2, 6, 0);
    extra.orders = true;
  }
  await mutation(4, 32, 2);
  await mutation(3, 32, 2);
  await mutation(9, 5, 1);
  if (mode === "rolling") {
    // G1 gains remain locked except for the already tested flat prior credit.
    // No reopened inventory survives the next priority selection.
    const begin = await views();
    await one(
      "interval",
      ix(
        payer,
        15,
        0,
        [],
        Buffer.concat([23999, -500, 3000, begin.rev, 24001].map(u64)),
      ),
    );
    const revision = await views();
    const test = ix(keeper, 3, revision.rev, [revision.pages[1]]);
    await step(3, "rolling scan", 4);
    await one("move", ix(payer, 14, revision.rev, [], u64(24000)));
    await one("obsolete review", test, keeper, 14007);
    await mutation(4, 32, 1);
    const prior = await views();
    await step(3, "rolling scan");
    // Final mark changes in the commit transaction itself.
    const move = ix(payer, 14, prior.rev, [], u64(24001));
    const close = ix(keeper, 6, prior.rev + 1);
    const expected = await fork([move, close], []);
    const checkpoint = await state();
    await burst("rollback 2", [
      { ixs: [move, close, close], signers: [keeper], err: 14006 },
    ]);
    assert.deepEqual(checkpoint, await state());
    await burst("seal 2", [{ ixs: [move, close], signers: [keeper] }]);
    await expected();
    stages.push((await state()).toString("base64"));
    await one("repeat 2", close, keeper, 14006);
  }
  await finishGeneration(1, [0]);
  if (mode === "rolling") await finishGeneration(2);
  await saveRun(discovered.length);
  process.exit(0);
}

if (mode === "early") await finishGeneration(1);
await quote(24000, -500, 3000);
if (agents.length) {
  extra.risk = await readRisk("risk virtual");
  await step(3, "scan 2");
  await finishGeneration(1);
  // Applying the remaining groups invalidates the previous page sequence witness.
  assert.notEqual(
    numberAt(projected[0][0], 9528),
    numberAt(projected[0][0], 56),
  );
  assert.deepEqual(await readRisk("risk physical"), extra.risk);
  if (extra.rebound) {
    await quote(200000, 2000, 3000);
    assert.deepEqual(await readRisk("rebound physical", 200000), extra.rebound);
    await quote(24000, -500, 3000);
    await step(3, "restore scan");
  }
  await commit(2);
  await finishGeneration(2);
  await saveRun(discovered.length);
  process.exit(0);
}

await step(3, "scan 2");
await commit(2);
const last = await views();
await one(
  "out of order",
  ix(keeper, 7, last.rev, [last.pages[1]], u64(mode === "early" ? 3 : 2)),
  keeper,
  14016,
);
if (mode !== "early") await finishGeneration(1);
await one(
  "duplicate projection",
  ix(keeper, 7, last.rev, [last.pages[0]], u64(1)),
  keeper,
  14016,
);
await finishGeneration(2);

await saveRun(discovered.length);
