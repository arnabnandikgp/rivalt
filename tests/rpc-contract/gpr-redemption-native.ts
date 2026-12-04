/** Race real funded historical awards on the native scheduler from one audited local snapshot. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import {
  getAddressDecoder,
  getBase58Decoder,
  type Address,
  type AccountMeta,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { signCanonicalInstructions } from "@rivalt/sdk";
import * as v from "@rivalt/sdk/v03";
import { getV03MarginDecoder } from "@rivalt/sdk/v03-preparation";
import { programData } from "../../packages/indexer/src/v03-program-data.js";
import { fixtureKey } from "./harness.js";
import { WireRpc, eventually } from "./wire.js";

const source = process.env.RIVALT_GPR_NATIVE_SOURCE! + "/fills";
const root = process.env.RIVALT_RUN_DIR!;
const json = (path: string) => JSON.parse(readFileSync(path, "utf8"));
const book = json(source + "/native-redemption.json");
const rpc = new WireRpc(process.env.RIVALT_RPC_URL!);
const get = (method: string, params: unknown[] = []) =>
  rpc.call(method, params);
const genesis = await get("getGenesisHash");
assert.notEqual(genesis, book.sourceGenesis);
const addresses = readdirSync(source + "/native-genesis")
  .map((s) => s.replace(/\.json$/, ""))
  .sort();
const capture = async () => {
  const rows = new Map<string, Buffer>();
  for (let i = 0; i < addresses.length; i += 100) {
    const keys = addresses.slice(i, i + 100);
    const result = await get("getMultipleAccounts", [
      keys,
      { encoding: "base64", commitment: "finalized" },
    ]);
    for (const [j, key] of keys.entries()) {
      const account = result.value[j];
      assert(account);
      const original = json(
        source + "/native-genesis/" + key + ".json",
      ).account;
      assert.equal(account.owner, original.owner);
      assert.equal(account.executable, false);
      rows.set(key, Buffer.from(account.data[0], "base64"));
    }
  }
  return rows;
};
const pre = await capture();
assert.equal(pre.size, book.accounts);
for (const [key, data] of pre)
  assert.deepEqual(
    data,
    Buffer.from(
      json(source + "/native-genesis/" + key + ".json").account.data[0],
      "base64",
    ),
  );

const owners = [
  await Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/custody-owner")
      .digest(),
  ),
  await fixtureKey("v03-fok-provider-2"),
];
const submissions = await Promise.all(
  [0, 1, 0].map(async (i, attempt) => {
    const c = book.claims[i] as { accounts: AccountMeta[]; data: string };
    assert.equal(c.accounts[0].address, owners[i].address);
    const signed = await signCanonicalInstructions(
      {
        getLatestBlockhash: async () =>
          (await get("getLatestBlockhash", [{ commitment: "confirmed" }]))
            .value,
      },
      owners[i],
      [
        {
          programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
          accounts: c.accounts,
          data: Buffer.from(c.data, "base64"),
        },
      ],
      {
        computeUnitLimit: 120000 + attempt,
        loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
      },
    );
    const msg = signed.transaction.message;
    assert(msg.version === 0);
    const wire = Buffer.from(signed.transaction.serialize());
    const sig = getBase58Decoder().decode(signed.transaction.signatures[0]);
    writeFileSync(root + "/" + sig + ".wire", wire);
    return {
      owner: i,
      sig,
      wire,
      bytes: signed.wireBytes,
      writable: msg.staticAccountKeys
        .filter((_, idx) => msg.isAccountWritable(idx))
        .map((k) => k.address),
    };
  }),
);
assert.equal(new Set(submissions.map((s) => s.sig)).size, 3);
const common = submissions[0].writable.filter((k) =>
  submissions[1].writable.includes(k),
);
assert.deepEqual(
  [...common].sort(),
  [book.ledger, book.registry, book.generation].sort(),
);
const start = performance.now();
await Promise.all(
  submissions.map(async (row) => {
    const accepted = await get("sendTransaction", [
      row.wire.toString("base64"),
      { encoding: "base64", skipPreflight: true, maxRetries: 0 },
    ]);
    assert.equal(accepted, row.sig);
  }),
);
const status = async (final: boolean) =>
  eventually(
    () =>
      get("getSignatureStatuses", [
        submissions.map((s) => s.sig),
        { searchTransactionHistory: true },
      ]),
    (result) =>
      result.value.every(
        (s: any) =>
          s &&
          (s.confirmationStatus === "finalized" ||
            (!final && s.confirmationStatus === "confirmed")),
      ),
    "native redemption",
    60000,
  );
await status(false);
const confirmedMs = performance.now() - start;
await status(true);
const frames = [];
for (const row of submissions) {
  const tx = await get("getTransaction", [
    row.sig,
    { commitment: "finalized", maxSupportedTransactionVersion: 0 },
  ]);
  assert.equal(tx.transaction.signatures[0], row.sig);
  writeFileSync(root + "/" + row.sig + ".json", JSON.stringify(tx));
  const sequence = (
    await get("getBlock", [
      tx.slot,
      {
        commitment: "finalized",
        transactionDetails: "signatures",
        rewards: false,
        maxSupportedTransactionVersion: 0,
      },
    ])
  ).signatures.indexOf(row.sig);
  assert(sequence >= 0);
  frames.push({ row, tx, sequence });
}
frames.sort((a, b) => a.tx.slot - b.tx.slot || a.sequence - b.sequence);
const event = createHash("sha256")
  .update("event:GprFlatRedeemed")
  .digest()
  .subarray(0, 8);
const winners = new Set<number>();
let reserve = 80,
  failures = 0;
const payouts = [0, 0];
const measurements = [];
const trace = readFileSync(root + "/scheduler.trace", "utf8")
  .trim()
  .split("\n")
  .map((l) => l.split(/\s+/));
for (const { row, tx } of frames) {
  const data = programData(
    tx.meta,
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  ).filter((f) => f.bytes.subarray(0, 8).equals(event));
  if (tx.meta.err) {
    assert.equal(row.owner, 0);
    assert.deepEqual(tx.meta.err.InstructionError[1], { Custom: 6012 });
    assert.equal(data.length, 0);
    assert(winners.has(row.owner));
    failures++;
  } else {
    assert(!winners.has(row.owner) && data.length === 1);
    const b = data[0].bytes;
    assert.equal(b.length, 160);
    assert.equal(
      getAddressDecoder().decode(b.subarray(48, 80)),
      owners[row.owner].address,
    );
    assert.equal(
      getAddressDecoder().decode(b.subarray(80, 112)),
      book.claims[row.owner].accounts[7].address,
    );
    assert.equal(
      getAddressDecoder().decode(b.subarray(112, 144)),
      book.claims[row.owner].accounts[6].address,
    );
    const paid = Number(b.readBigUInt64LE(144));
    assert.equal(paid, 40);
    reserve -= paid;
    assert.equal(Number(b.readBigUInt64LE(152)), reserve);
    payouts[row.owner] += paid;
    winners.add(row.owner);
  }
  assert.equal(reserve + payouts[0] + payouts[1], 80);
  const stages = trace.filter((f) => f[3] === row.sig);
  assert(stages.some((f) => f[1] === "assigned"));
  measurements.push({
    owner: row.owner,
    slot: tx.slot,
    error: tx.meta.err,
    cu: tx.meta.computeUnitsConsumed,
    bytes: row.bytes,
    accounts: tx.transaction.message.accountKeys.length,
    writable: row.writable.length,
    worker: stages.filter((f) => f[1] === "assigned").map((f) => f[4]),
  });
}
assert.deepEqual(
  [winners.size, failures, reserve, ...payouts],
  [2, 1, 0, 40, 40],
);
const post = await capture();
const generation = Buffer.from(pre.get(book.generation)!);
assert.equal(generation.readBigUInt64LE(64), 80n);
assert.equal(generation.readUInt32LE(80), 2);
generation.writeBigUInt64LE(0n, 64);
for (let i = 0; i < 2; i++) {
  assert.equal(generation[84 + i * 81 + 80], 0);
  generation[84 + i * 81 + 80] = 1;
}
assert.deepEqual(post.get(book.generation), generation);
const registry = Buffer.from(pre.get(book.registry)!);
const selected = book.claims.map((c: any) => c.accounts[7].address);
let cleared = 0;
for (let i = 0; i < registry.readUInt32LE(40); i++) {
  const at = 44 + i * 105;
  if (
    selected.includes(
      getAddressDecoder().decode(registry.subarray(at + 64, at + 96)),
    )
  ) {
    assert.equal(registry.readBigUInt64LE(at + 97), 1n);
    registry.writeBigUInt64LE(0n, at + 97);
    cleared++;
  }
}
assert.equal(cleared, 2);
assert.deepEqual(post.get(book.registry), registry);
const ledger = (s: Map<string, Buffer>) =>
  v.getCashLedgerDecoder().decode(s.get(book.ledger)!);
const prior = ledger(pre);
assert.deepEqual(ledger(post), {
  ...prior,
  activeAtoms: prior.activeAtoms + 80n,
  settlementAtoms: prior.settlementAtoms - 80n,
  sequence: prior.sequence + 2n,
});
const changed = new Set([book.ledger, book.registry, book.generation]);
for (const c of book.claims) {
  const key = c.accounts[6].address;
  const codec = getV03MarginDecoder(6);
  const before = codec.decode(pre.get(key)!);
  assert.deepEqual(codec.decode(post.get(key)!), {
    ...before,
    cash: before.cash + 40n,
    sequence: before.sequence + 1n,
  });
  changed.add(key);
}
for (const [k, buf] of pre)
  if (!changed.has(k)) assert.deepEqual(post.get(k), buf);
assert(!changed.has(book.vault));
writeFileSync(
  root + "/redemption-report.json",
  JSON.stringify(
    {
      snapshotAccounts: pre.size,
      sourceDigest: book.dataDigest,
      confirmedMs,
      successful: 2,
      expectedRefusals: 1,
      clientRetries: 0,
      claimed: 80,
      remaining: 0,
      sharedWritable: ["ledger", "registry", "generation"],
      rows: measurements,
    },
    null,
    2,
  ),
);
