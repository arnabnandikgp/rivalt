/** Signed LiteSVM only. No money, active risk directory or RPC dependency. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import {
  getAddressEncoder,
  getBase58Decoder,
  getTransactionDecoder,
  lamports,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import { signCanonicalInstructions } from "../../packages/sdk/src/canonical-transport.js";
import { svmInstructionError } from "../../tests/rpc-contract/instruction-errors.js";
const elf = "directory/target/deploy/rivalt_gpr2_directory.so";
const hash = (s: string) =>
  createHash("sha256")
    .update("local registry " + s)
    .digest();
const id = (s: string) => getBase58Decoder().decode(hash(s)) as Address;
const bytes = (a: Address) => Buffer.from(getAddressEncoder().encode(a));
const pid = id("pid"),
  page = id("page"),
  payer = await Keypair.fromSeed(hash("payer"));
const system = "11111111111111111111111111111111" as Address;
const numbers = Array.from({ length: 64 }, (_, i) => i);
const keys = [...numbers, 64].map((i) => id("member" + i));
const images: Buffer[] = [],
  expect: Buffer[] = [];
async function run(kind: number) {
  const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgramFromFile(pid, elf);
  function put(address: Address, data: Buffer, programAddress = pid) {
    svm.setAccount({
      address,
      data,
      programAddress,
      executable: false,
      lamports: lamports(2_000_000_000n),
      space: BigInt(data.length),
    });
  }
  const raw = (a: Address) => {
    const b = svm.getAccount(a);
    assert(b.exists);
    return Buffer.from(b.data);
  };
  put(payer.address, Buffer.alloc(0), system);
  const body = Buffer.alloc(16 + (kind === 2 ? 32 + 64 * 56 : 64 * 40));
  body[0] = kind;
  put(page, body);
  const s = Buffer.concat([
    bytes(page),
    bytes(payer.address),
    Buffer.alloc(16),
  ]);
  const base = 2 ** 32;
  s.writeBigUInt64LE(BigInt(base), 64);
  s[72] = 255;
  for (const key of keys) put(key, s);
  const live = new Map<number, number>();
  const observations: { op: string; cu: number; err: number; bytes: number }[] =
    [];
  const generation = (rev: number) => {
    const b = Buffer.alloc(8);
    b.writeBigUInt64LE(BigInt(base + rev));
    return b;
  };
  const ix = (i: number, op: number, rev: number): Instruction => ({
    programAddress: pid,
    data: Uint8Array.of(op, ...generation(rev)),
    accounts: [
      { address: page, role: op === 2 ? 0 : 1 },
      { address: keys[i], role: op === 2 ? 0 : 1 },
      { address: payer.address, role: 2 },
    ],
  });
  async function send(
    i: number,
    op: number,
    rev: number,
    err = 0,
    rollback = false,
  ) {
    const before = [page, keys[i]].map(raw);
    svm.expireBlockhash();
    const ins = ix(i, op, rev);
    const { transaction, wireBytes } = await signCanonicalInstructions(
      {
        async getLatestBlockhash() {
          return {
            blockhash: svm.latestBlockhash(),
            lastValidBlockHeight: 1_000_000n,
          };
        },
      },
      payer,
      rollback ? [ins, ins] : [ins],
      {
        computeUnitLimit: 200000,
        loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
      },
      [],
    );
    assert.equal(transaction.version, 1);
    const result = svm.sendTransaction(
      getTransactionDecoder().decode(transaction.serialize()),
    );
    const bad = result instanceof FailedTransactionMetadata;
    if (bad && !err) console.error(kind, i, op, result.meta().logs());
    assert.deepEqual(
      bad ? svmInstructionError(result) : null,
      err ? { Custom: err } : null,
    );
    const cu = Number((bad ? result.meta() : result).computeUnitsConsumed());
    observations.push({
      op: ["join", "remove", "lookup"][op],
      cu,
      err,
      bytes: wireBytes,
    });
    if (err || op === 2) assert.deepEqual([page, keys[i]].map(raw), before);
    else if (op === 0) live.set(i, base + rev);
    else live.delete(i);
    const after = raw(keys[i]);
    assert.equal(after[72] !== 255, live.has(i));
    if (live.has(i))
      assert.equal(after.readBigUInt64LE(64), BigInt(live.get(i)!));
    const image = raw(page);
    assert.equal(image[1], live.size);
    images.push(image);
    // Keeper expectation comes only from successful lifecycle operations.
    const cells = Array.from(live, ([n, g]) => {
      const cell = Buffer.alloc(40);
      bytes(keys[n]).copy(cell);
      cell.writeBigUInt64LE(BigInt(g), 32);
      return cell;
    });
    expect.push(Buffer.concat(cells.sort(Buffer.compare)));
  }
  for (const i of numbers) await send(i, 0, 0);
  await send(3, 2, -base, 3);
  await send(64, 0, 0, 6);
  await send(0, 0, 0, 4);
  for (const i of numbers) await send(i, 2, 0);
  await send(3, 1, 0, 3, true);
  const order = numbers.map((i) => (i * 23 + 7) % 64);
  for (const i of order) await send(i, 1, 0);
  await send(0, 0, 0, 3);
  for (const i of order) await send(i, 0, 1);
  await send(0, 1, 0, 3);
  for (const i of numbers) await send(i, 2, 1);
  const groups = ["join", "remove", "lookup"].map((op) => {
    const group = observations.filter((x) => x.op === op && !x.err);
    const cu = group.map((x) => x.cu).sort((a, b) => a - b);
    const pct = (p: number) => cu[Math.ceil(p * cu.length) - 1];
    return {
      op,
      n: cu.length,
      bytes: group[0].bytes,
      median: pct(0.5),
      p95: pct(0.95),
      max: pct(1),
    };
  });
  return {
    layout: ["slot", "sorted", "sokoban"][kind],
    length: body.length,
    groups,
    observations,
  };
}
const tables = [];
for (const kind of [0, 1, 2]) tables.push(await run(kind));
const recovered = execFileSync(
  "directory/target/debug/rivalt-gpr2-directory",
  [],
  { input: Buffer.concat(images), maxBuffer: 8 * 1024 * 1024 },
);
assert.deepEqual(recovered, Buffer.concat(expect));
const report = {
  program: pid,
  sha256: createHash("sha256").update(readFileSync(elf)).digest("hex"),
  images: images.length,
  tables,
};
console.log(report.program, report.sha256, report.images);
for (const data of tables) console.log(data.layout, data.length, data.groups);
writeFileSync("directory/target/report.json", JSON.stringify(report) + "\n");
