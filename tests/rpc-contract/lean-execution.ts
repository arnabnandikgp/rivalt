/** Signed C14 order comparison. Start both implementations from one synthetic bank. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import {
  address, lamports, getCompiledTransactionMessageDecoder, getTransactionDecoder,
  type Address, type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { FailedTransactionMetadata, LiteSVM } from "litesvm";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { getV03IsolatedDecoder } from "@rivalt/sdk/v03-preparation";
import * as v from "@rivalt/sdk/unified";
import { payerKey } from "./harness.js";
import { svmInstructionError } from "./instruction-errors.js";

type Order = Omit<Instruction, "data"> & { data: string };
interface Snapshot {
  payer: Address;
  owner: Address;
  keys: Address[];
  accounts: {data: [string, "base64"]; owner: Address; executable: boolean; lamports: number}[];
  clock: Address;
  orders: Record<string, Order>;
}

const [rust, file, test] = process.argv.slice(2);
const bank: Snapshot = JSON.parse(readFileSync(file, "utf8"));
const program = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const producers = [
  address("HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU"),
  address("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe"),
];
const payer = await payerKey();
const owner = await Keypair.fromSeed(createHash("sha256").update("rivalt/v0.3/local-only/custody-owner").digest());
assert.equal(bank.payer, payer.address, "Prepare and replay the bank with the same .local/keys/payer.json");
assert.equal(bank.owner, owner.address);
const slots = bank.orders.best.accounts!.map(({address}) => address);
assert.equal(slots.length, 38);
assert.equal(new Set(slots).size, 38);
assert.equal(bank.keys.length, bank.accounts.length);
assert.equal(new Set(bank.keys).size, bank.accounts.length);
for (const k of slots) assert(bank.keys.includes(k));
assert.deepEqual([slots[16], slots[24]], producers);

function artifact(path: string, name: string, manifest = "rust.sha256") {
  const bytes = readFileSync(path);
  const digest = createHash("sha256").update(bytes).digest("hex");
  const hashes = readFileSync(join("onchain-lean/pilots", manifest), "utf8").split("\n");
  assert(hashes.includes(digest + "  " + name + ".so"), name + " digest mismatch");
  return bytes;
}
const control = artifact(join(rust, "rivalt_v03_clearing.so"), "rivalt_v03_clearing");
const pilot = artifact(test, "Fill", "c14/elf.sha256");
const makers = ["maker-a", "maker-b"].map(name => artifact(join(rust, name + ".so"), name));

type Change = [slot: number, offset: number, value: number];
interface Scenario {
  name: string;
  order?: string;
  changes?: Change[];
  twice?: boolean;
  error?: number;
}
function populate(code: Uint8Array, changes: Change[] = []) {
  const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgram(program, code);
  for (const [i, k] of producers.entries()) svm.addProgram(k, makers[i]);
  for (const [i, k] of bank.keys.entries()) {
    const a = bank.accounts[i];
    const data = Buffer.from(a.data[0], "base64");
    for (const [slot, offset, value] of changes) {
      if (slots[slot] === k) data.writeBigUInt64LE(BigInt(value), offset);
    }
    if (k === bank.clock) {
      const clock = svm.getClock();
      clock.slot = data.readBigUInt64LE(0);
      clock.unixTimestamp = data.readBigInt64LE(32);
      svm.setClock(clock);
    } else {
      svm.setAccount({address: k, data, executable: a.executable, space: BigInt(data.length),
        programAddress: a.owner, lamports: lamports(BigInt(a.lamports))});
    }
  }
  return svm;
}

const profile = {computeUnitLimit: 1_400_000, heapSize: 256 * 1024, loadedAccountsDataSizeLimit: 32 * 1024 * 1024};
async function sign(svm: LiteSVM, row: Scenario, computeUnitLimit = profile.computeUnitLimit) {
  const {data, ...order} = bank.orders[row.order ?? "best"];
  const payload = Buffer.from(data, "base64");
  assert.equal(payload.length, 256);
  const ix: Instruction = {...order, data: payload};
  assert.equal(ix.programAddress, program);
  const signed = await signCanonicalInstructions({
    async getLatestBlockhash() { return {blockhash: svm.latestBlockhash(), lastValidBlockHeight: 999999n}; }
  }, payer, row.twice ? [ix, ix] : [ix], {...profile, computeUnitLimit}, [owner]);
  const wire = signed.transaction.serialize();
  const tx = getTransactionDecoder().decode(wire);
  const keys = getCompiledTransactionMessageDecoder().decode(tx.messageBytes).staticAccounts;
  assert(signed.transaction.version === 1 && wire.length <= 4096 && keys.length <= 64);
  return {wire, keys, computeUnitLimit};
}

function run(svm: LiteSVM, signed: Awaited<ReturnType<typeof sign>>, fault = false) {
  const out = svm.sendTransaction(getTransactionDecoder().decode(signed.wire));
  const failed = out instanceof FailedTransactionMetadata;
  const meta = failed ? out.meta() : out;
  const calls = meta.innerInstructions().flatMap((group, index) => group.map(inner => {
    const ix = inner.instruction();
    return {index, producer: signed.keys[ix.programIdIndex()], keys: [...ix.accounts()].map(i => signed.keys[i]),
      bytes: Buffer.from(ix.data()).toString("hex")};
  }));
  const logs = meta.logs();
  const observations = logs.filter(line => line.startsWith("Program data: ") ||
    producers.some(p => line.startsWith("Program " + p + " invoke [")));
  assert(!logs.some(line => /log truncated|stack frame|heap allocation/i.test(line)));
  const cu = Number(meta.computeUnitsConsumed());
  assert(cu > 0 && cu <= signed.computeUnitLimit);
  let error: unknown = null;
  let index = -1;
  if (failed) {
    const e = out.err();
    assert(typeof e === "object" && "err" in e && "index" in e);
    index = e.index;
    error = fault ? e.err() : svmInstructionError(out);
  }
  const result = meta.returnData();
  return {logs, cu, trace: {error, index, calls, observations,
    producer: Buffer.from(result.programId()).toString("hex"), reply: Buffer.from(result.data()).toString("hex")}};
}

// Compare the entire public fixture including unused pages, mint, token accounts,
// collateral ledger, owner and payer. Only the payer may lose fees on failure.
function snapshot(svm: LiteSVM) {
  return bank.keys.map(k => {
    const a = svm.getAccount(k);
    assert(a.exists, k);
    return {key: k, owner: a.programAddress, executable: a.executable,
      lamports: a.lamports, data: Buffer.from(a.data).toString("base64")};
  });
}
type State = ReturnType<typeof snapshot>;
function raw(state: State, slot: number) {
  return Buffer.from(state[bank.keys.indexOf(slots[slot])].data, "base64");
}
function stable(before: State, after: State, changed: number[]) {
  const allowed = new Set(changed.map(i => slots[i]));
  for (const [i, a] of after.entries()) {
    const b = before[i];
    if (a.key === bank.payer) assert(a.lamports < b.lamports);
    if (allowed.has(a.key)) assert.notEqual(a.data, b.data, "missing write for " + a.key);
    assert.deepEqual(a, {...b, data: allowed.has(a.key) ? a.data : b.data,
      lamports: a.key === bank.payer ? a.lamports : b.lamports}, "unexpected change to " + a.key);
  }
}

const scale = 10n ** 12n;
function i128(data: Buffer, at: number) {
  return data.readBigUInt64LE(at) + (data.readBigInt64LE(at + 8) << 64n);
}
// Enumerate pairs in tie order. The tested capacity rows that still execute
// admit one lot per chosen book. Explicit keeps the signed pair even when the third book improves.
function reconcile(before: State, after: State, order = "best") {
  const prices = [19, 27, 33].map(i => raw(before, i).readBigUInt64LE(58));
  const pairs = [[0, 1], [0, 2], [1, 2]];
  const cost = ([i, j]: number[]) => prices[i] + prices[j];
  const pair = order === "best" ? pairs.reduce((a, b) => cost(a) <= cost(b) ? a : b) :
    pairs[["explicit", "explicitAC", "explicitBC"].indexOf(order)];
  const gross = cost(pair);
  const fee = (gross * 2n + 9999n) / 10000n;
  assert(gross + fee <= 201n && fee === 1n);
  const f = v.getFeeCounterDecoder().decode(raw(after, 8));
  assert.deepEqual([f.pendingAtoms, f.pendingFills], [fee, 1n]);
  const expected = [8, 9, 10, 11, 34];
  let net = 0n, basis = 0n, cash = fee;
  for (const [i, pos] of [11, 14, 22, 30].entries()) {
    const trader = i === 0;
    const moved = trader || pair.includes(i - 1);
    const q = trader ? 2n : moved ? -1n : 0n;
    const paid = trader ? gross : q * prices[i - 1];
    const p = getV03IsolatedDecoder(7).decode(raw(after, pos));
    const r = v.getExecutionRecordDecoder().decode(raw(after, trader ? 10 : pos + 1));
    assert.deepEqual([p.core.q, p.core.basis, p.cash, p.fundedRemainder, r.indexed],
      [q, paid * scale, trader ? 1000n - fee : 600n, 0n, Number(moved)]);
    net += p.core.q;
    basis += p.core.basis;
    cash += p.cash;
    if (!moved) continue;
    if (!trader) expected.push(pos - 1, pos, pos + 1, 34 + i);
    const page = raw(after, 34 + i);
    const header = v.getRiskTickPageDecoder().decode(page);
    const off = trader ? 63 : 0;
    const start = 41 + 60 * off;
    assert.deepEqual([r.financial, r.offset, r.side, r.pageId, r.shard, header.occupied],
      [slots[pos], off, trader ? 0 : 1, trader ? -1n : 0n, header.shard, 1n << BigInt(off)]);
    assert.deepEqual([page.readUInt32LE(start), page.readBigUInt64LE(start + 4),
      i128(page, start + 12), i128(page, start + 28), i128(page, start + 44),
      page.readBigUInt64LE(41 + 60 * 64 + off * 8)],
      [1, r.cohortGeneration, q, (paid - p.cash) * scale, p.cash * scale, p.cash]);
  }
  assert.deepEqual([net, basis, cash], [0n, 0n, 2800n]);
  stable(before, after, expected);
  return pair;
}

type Outcome = ReturnType<typeof run>;
function callsFor(result: Outcome, pair: number[], secondFailed = false) {
  const {calls, observations} = result.trace;
  assert.equal(calls.length, 2);
  const books = [18, 26, 32];
  pair.forEach((m, i) => {
    const book = books[m];
    const call = calls[i];
    assert.deepEqual([call.index, call.producer, call.keys, call.bytes.length],
      [0, producers[m % 2], [slots[book], slots[book + 1]], 284]);
    assert.equal(observations[i], "Program " + call.producer + " invoke [2]");
  });
  assert.deepEqual(observations.slice(2).map(line => Buffer.from(line.slice(14), "base64").length),
    secondFailed ? [] : [163, 163, 163, 141, 141, 141, 341, 375]);
}

// The two implementations reach B at different CU counts. Calibrate
// independently and require an actual B failure and complete rollback.
async function insufficient(code: Uint8Array, result: Outcome, row: Scenario) {
  const prefix = "Program " + producers[1] + " consumed ";
  const match = result.logs.find(l => l.startsWith(prefix))?.slice(prefix.length).match(/^(\d+) of (\d+) compute units/);
  assert(match);
  const budget = profile.computeUnitLimit - Number(match[2]) + Math.floor(Number(match[1]) / 2);
  const svm = populate(code);
  const before = snapshot(svm);
  const signed = await sign(svm, row, budget);
  const failure = run(svm, signed, true);
  assert.equal(failure.trace.index, 0);
  assert.equal(failure.trace.error, 39); // LiteSVM 1.6.1 ProgramFailedToComplete
  assert.equal(failure.cu, budget);
  assert(failure.logs.includes("Program " + producers[0] + " success"));
  assert(failure.logs.some(l => l.startsWith("Program " + producers[1] + " failed:")));
  callsFor(failure, [0, 1], true);
  assert.deepEqual(failure.trace.calls, result.trace.calls);
  stable(before, snapshot(svm), []);
  console.log("second-CPI", budget, failure.cu, failure.trace.error);
}

const scenarios: Scenario[] = [
  {name: "best"},
  {name: "explicit", order: "explicit"},
  {name: "reprice-AC", changes: [[33, 58, 97], [33, 50, 2]]},
  {name: "explicit-AB", order: "explicit", changes: [[33, 58, 97], [33, 50, 2]]},
  {name: "reprice-BC", changes: [[33, 58, 97], [19, 58, 104]]},
  {name: "explicit-AC", order: "explicitAC", changes: [[33, 58, 102]]},
  {name: "explicit-BC", order: "explicitBC", changes: [[33, 58, 101]]},
  {name: "tie", changes: [[33, 58, 99]]},
  {name: "base-1", changes: [[13, 150, 1]]},
  {name: "base-2", changes: [[13, 150, 2]], error: 6026},
  {name: "trader-held", changes: [[11, 137, 978]], error: 6012},
  {name: "trader-over", changes: [[11, 137, 979]], error: 6026},
  {name: "maker-held", changes: [[14, 137, 588]], error: 6012},
  {name: "maker-over", changes: [[14, 137, 589]], error: 6026},
  {name: "explicit-over", order: "explicit", changes: [[14, 137, 589]], error: 6026},
  {name: "net-201", changes: [[27, 58, 102]]},
  {name: "net-202", changes: [[27, 58, 103]], error: 6026},
  {name: "fee", order: "fee", error: 6026},
  {name: "price", order: "price", error: 6026},
  {name: "page", order: "page", error: 6022},
  {name: "expired", order: "expired", error: 6025},
  {name: "foreign", order: "foreign", error: 6025},
  {name: "explicit-late", order: "explicit", twice: true, error: 6025},
  {name: "late", twice: true, error: 6025},
];

async function compare(row: Scenario, print: boolean) {
  const a = populate(control, row.changes), b = populate(pilot, row.changes);
  const signed = await sign(a, row);
  const before = snapshot(a);
  assert.deepEqual(before, snapshot(b));
  const rustResult = run(a, signed);
  const leanResult = run(b, signed);
  const trace = rustResult.trace;
  const after = snapshot(a);
  assert.deepEqual(trace, leanResult.trace, row.name + " trace");
  assert.deepEqual(after, snapshot(b), row.name + " poststate");
  assert.deepEqual(trace.error, row.error ? {Custom: row.error} : null, row.name);
  assert.equal(trace.index, row.twice ? 1 : row.error ? 0 : -1);
  if (row.error) {
    stable(before, after, []);
    if (row.twice) callsFor(rustResult, [0, 1]);
    else assert.deepEqual([trace.calls, trace.observations], [[], []]);
  } else {
    callsFor(rustResult, reconcile(before, after, row.order));
  }
  if (print) console.log(row.name, signed.wire.length, signed.keys.length, row.error ?? "ok",
    rustResult.cu, leanResult.cu, trace.calls.length, trace.observations.length - trace.calls.length);
  if (row.name === "best" || row.name === "explicit") {
    await insufficient(control, rustResult, row);
    await insufficient(pilot, leanResult, row);
  }
  return [rustResult.cu, leanResult.cu];
}

const priceA = Number(process.argv[5]);
if (process.argv.length === 5) {
  for (const row of scenarios) await compare(row, true);
} else {
  assert(Number.isInteger(priceA) && priceA >= 97 && priceA <= 104);
  for (const order of ["best", "explicit", "explicitAC", "explicitBC"]) {
    let count = 0;
    const bounds = [[Infinity, 0], [Infinity, 0]];
    for (let b = 97; b <= 104; b++) for (let c = 97; c <= 104; c++) {
      const gross = order === "best" ? Math.min(priceA + b, priceA + c, b + c) :
        order === "explicitAC" ? priceA + c : order === "explicitBC" ? b + c : priceA + b;
      const error = gross + 1 <= 201 ? undefined : 6026;
      const cu = await compare({order, name: [order, priceA, b, c].join("/"), error,
        changes: [[19, 58, priceA], [27, 58, b], [33, 58, c]]}, false);
      if (error === undefined) count++;
      for (const [i, n] of cu.entries()) {
        bounds[i] = [Math.min(n, bounds[i][0]), Math.max(n, bounds[i][1])];
      }
    }
    console.log("grid", order, priceA, count, 64 - count, ...bounds.flat());
  }
}
